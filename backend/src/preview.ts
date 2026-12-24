import { Clock, Effect } from "effect"
import type { Item } from "./domain.ts"

export interface Preview {
  readonly title?: string | undefined
  readonly description?: string | undefined
  readonly image?: string | undefined
  readonly siteName?: string | undefined
}

const userAgent = "Mozilla/5.0 (compatible; NookPreview/1.0; +https://nook.arshath.me)"
const maxBytes = 512 * 1024

const entities: Record<string, string> = { amp: "&", lt: "<", gt: ">", quot: "\"", apos: "'", nbsp: " " }
const decode = (s: string) =>
  s.replace(/&(#x[0-9a-f]+|#\d+|\w+);/gi, (m, e: string) => {
    if (e[0] === "#") {
      const n = e[1] === "x" || e[1] === "X" ? parseInt(e.slice(2), 16) : parseInt(e.slice(1), 10)
      return Number.isFinite(n) ? String.fromCodePoint(n) : m
    }
    return entities[e.toLowerCase()] ?? m
  })
const clean = (s: string | undefined) => {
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

/** X serves no Open Graph tags to plain fetches; its oEmbed endpoint gives the post's text and author. */
const fetchX = async (url: URL, signal: AbortSignal): Promise<Preview> => {
  const res = await fetch(`https://publish.twitter.com/oembed?omit_script=1&dnt=1&url=${encodeURIComponent(url.href)}`, { signal })
  if (!res.ok) return {}
  const data = await res.json<{ author_name?: string; html?: string }>()
  const text = clean(data.html?.match(/<p[^>]*>([\s\S]*?)<\/p>/i)?.[1]?.replace(/<br\s*\/?>/gi, "\n").replace(/<[^>]+>/g, ""))
  const author = clean(data.author_name)
  const short = text !== undefined && text.length > 100 ? `${text.slice(0, 99)}…` : text
  return {
    title: author !== undefined && short !== undefined ? `${author}: ${short}` : author ?? short,
    description: text,
    siteName: "X"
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

/** Best-effort page preview; never fails, and gives up after `timeoutMs`. */
export const fetchPreview = (raw: string, timeoutMs = 6000): Effect.Effect<Preview> =>
  Effect.promise(async () => {
    let url: URL
    try {
      url = new URL(raw)
    } catch {
      return {}
    }
    if (url.protocol !== "http:" && url.protocol !== "https:") return {}
    const signal = AbortSignal.timeout(timeoutMs)
    const host = url.hostname.replace(/^(www\.|mobile\.)/, "")
    const isX = (host === "x.com" || host === "twitter.com") && /\/status\/\d+/.test(url.pathname)
    try {
      return await (isX ? fetchX(url, signal) : fetchHtml(url, signal))
    } catch {
      return {}
    }
  })

/**
 * Fills a link item's preview once: `meta.description`, `meta.image`, `meta.siteName`, and the title when the
 * client left it as the bare URL. `meta.previewAt` marks the attempt so it is never fetched again.
 */
export const withPreview = Effect.fn("withPreview")(function*(item: Item) {
  const url = item.meta.url
  if (item.kind !== "link" || item.deletedAt !== null || typeof url !== "string" || item.meta.previewAt !== undefined) {
    return item
  }
  const p = yield* fetchPreview(url)
  const meta: Record<string, unknown> = { ...item.meta, previewAt: yield* Clock.currentTimeMillis }
  if (p.description !== undefined) meta.description = p.description
  if (p.image !== undefined) meta.image = p.image
  if (p.siteName !== undefined) meta.siteName = p.siteName
  const bare = item.title.trim() === "" || item.title.trim() === url
  return { ...item, title: bare && p.title !== undefined ? p.title : item.title, meta }
})
