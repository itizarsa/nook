import { Clock, Effect } from "effect"
import type { Item } from "./domain.ts"
import { cleanLink } from "./links.ts"
import { fetchPost, postId, postTitle } from "./xpost.ts"

export interface Preview {
  readonly title?: string | undefined
  readonly description?: string | undefined
  readonly image?: string | undefined
  readonly siteName?: string | undefined
  /** An X post's author: display name, and account without the `@`. */
  readonly author?: string | undefined
  readonly handle?: string | undefined
  /** An X post's text, and "partial" when only its start could be had. */
  readonly text?: string | undefined
  readonly textState?: "partial" | undefined
}

const userAgent = "Mozilla/5.0 (compatible; NookPreview/1.0; +https://nook.arshath.me)"
const maxBytes = 512 * 1024

const entities: Record<string, string> = { amp: "&", lt: "<", gt: ">", quot: "\"", apos: "'", nbsp: " " }
export const decode = (s: string) =>
  s.replace(/&(#x[0-9a-f]+|#\d+|\w+);/gi, (m, e: string) => {
    if (e[0] === "#") {
      const n = e[1] === "x" || e[1] === "X" ? parseInt(e.slice(2), 16) : parseInt(e.slice(1), 10)
      return Number.isFinite(n) ? String.fromCodePoint(n) : m
    }
    return entities[e.toLowerCase()] ?? m
  })
export const clean = (s: string | undefined) => {
  const t = s === undefined ? "" : decode(s).replace(/\s+/g, " ").trim()
  return t === "" ? undefined : t
}

const attr = (tag: string, name: string) =>
  tag.match(new RegExp(`\\s${name}\\s*=\\s*(?:"([^"]*)"|'([^']*)'|([^\\s>]+))`, "i"))?.slice(1).find((v) => v !== undefined)

/** Open Graph, Twitter card and plain `<title>`/description tags from a page's head. */
export const parseHtml = (html: string, base: string): Preview => {
  const tags = new Map<string, string>()
  for (const [tag] of html.matchAll(/<meta\b[^>]*>/gi)) {
    const key = (attr(tag, "property") ?? attr(tag, "name"))?.toLowerCase()
    const content = attr(tag, "content")
    if (key !== undefined && content !== undefined && !tags.has(key)) tags.set(key, content)
  }
  const pick = (...keys: Array<string>) => clean(keys.map((k) => tags.get(k)).find((v) => v !== undefined && v.trim() !== ""))
  const image = pick("og:image:secure_url", "og:image", "og:image:url", "twitter:image", "twitter:image:src")
  let imageURL: string | undefined
  try {
    imageURL = image === undefined ? undefined : new URL(image, base).href
  } catch {}
  return {
    title: pick("og:title", "twitter:title") ?? clean(html.match(/<title[^>]*>([^<]*)<\/title>/i)?.[1]),
    description: pick("og:description", "twitter:description", "description"),
    image: imageURL?.startsWith("http") ? imageURL : undefined,
    siteName: pick("og:site_name")
  }
}

const fetchHtml = async (url: URL, signal: AbortSignal): Promise<Preview> => {
  const res = await fetch(url.href, { signal, redirect: "follow", headers: { "user-agent": userAgent, accept: "text/html,*/*;q=0.5" } })
  if (!res.ok || !(res.headers.get("content-type") ?? "").includes("html") || res.body === null) {
    await res.body?.cancel()
    return {}
  }
  // Only the head matters: read up to maxBytes, then drop the rest.
  const reader = res.body.getReader()
  const chunks: Array<Uint8Array> = []
  let size = 0
  while (size < maxBytes) {
    const { done, value } = await reader.read()
    if (done) break
    chunks.push(value)
    size += value.byteLength
  }
  await reader.cancel()
  const html = new TextDecoder().decode(Buffer.concat(chunks))
  return parseHtml(html, res.url || url.href)
}

/** Best-effort page preview; never fails, and gives up after `timeoutMs`. `known`: see `fetchPost`. */
const fetchPreview = Effect.fn("fetchPreview")(function*(raw: string, known: string | undefined, timeoutMs = 6000) {
  const none: Preview = {}
  if (!URL.canParse(raw)) return none
  const url = new URL(raw)
  if (url.protocol !== "http:" && url.protocol !== "https:") return none
  const id = postId(url)
  if (id !== undefined) return yield* fetchPost(url, id, known)
  return yield* Effect.promise(() => fetchHtml(url, AbortSignal.timeout(timeoutMs)).catch(() => none))
})

/** What the server fills in on a link. Apps only read these. */
const serverFields = ["previewAt", "description", "image", "siteName", "author", "handle", "text", "textState"]

/**
 * Puts a stored link's server fields back on an app's write of it. Apps write whole items, so one that hasn't synced
 * yet, or predates a field, would otherwise erase it. A new address starts clean, and a write without `previewAt`
 * still asks for a fresh fetch.
 */
export const keepServerFields = (item: Item, stored: Item | undefined): Item => {
  const url = item.meta.url
  const before = stored?.meta.url
  if (stored === undefined || item.kind !== "link" || typeof url !== "string" || typeof before !== "string") return item
  if (cleanLink(url) !== cleanLink(before)) return item
  const meta: Record<string, unknown> = { ...item.meta }
  // Whole text has no `textState`; a stale "partial" must not come back with it.
  if (stored.meta.text !== undefined) delete meta.textState
  for (const key of serverFields) {
    if (stored.meta[key] !== undefined && (key !== "previewAt" || meta.previewAt !== undefined)) meta[key] = stored.meta[key]
  }
  return { ...item, meta }
}

/**
 * Fills a link item's preview once: the fields in `serverFields` that the page gives, and the title when the client
 * left it as the bare URL. `meta.previewAt` marks the attempt so it is never fetched again.
 */
export const withPreview = Effect.fn("withPreview")(function*(item: Item) {
  const url = item.meta.url
  if (item.kind !== "link" || item.deletedAt !== null || typeof url !== "string" || item.meta.previewAt !== undefined) {
    return item
  }
  const { text, textState } = item.meta
  const p = yield* fetchPreview(url, typeof text === "string" && textState === undefined ? text : undefined)
  const meta: Record<string, unknown> = { ...item.meta, previewAt: yield* Clock.currentTimeMillis }
  if (p.text !== undefined) delete meta.textState
  for (const key of ["description", "image", "siteName", "author", "handle", "text", "textState"] as const) {
    if (p[key] !== undefined) meta[key] = p[key]
  }
  const bare = item.title.trim() === "" || item.title.trim() === url
  // A failed refetch can still title the link from the text it already has.
  const title = p.title ?? (typeof meta.text === "string" ? postTitle(meta.text) : undefined)
  return { ...item, title: bare && title !== undefined ? title : item.title, meta }
})
