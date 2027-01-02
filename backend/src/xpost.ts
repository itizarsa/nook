import { Clock, Effect, Redacted } from "effect"
import { Bindings } from "./bindings.ts"
import { clean, decode, type Preview } from "./preview.ts"
import { Store } from "./Store.ts"

const timeoutMs = 6000

/** The post's id when the URL is a post on X. */
export const postId = (url: URL): string | undefined => {
  const host = url.hostname.replace(/^(www\.|mobile\.)/, "")
  return host === "x.com" || host === "twitter.com" ? url.pathname.match(/\/status\/(\d+)/)?.[1] : undefined
}

/** A post's title: its first sentence (or line), cut at a word boundary under 80 characters. */
export const postTitle = (text: string): string => {
  const line = text.split("\n").map((l) => l.trim()).find((l) => l !== "") ?? ""
  const sentence = line.match(/^.+?[.!?…](?=\s|$)/)?.[0] ?? line
  if (sentence.length < 80) return sentence
  const head = sentence.slice(0, 79)
  const space = head.lastIndexOf(" ")
  return `${(space > 0 ? head.slice(0, space) : head).replace(/[\s,;:.-]+$/, "")}…`
}

interface Oembed {
  readonly author_name?: string
  readonly author_url?: string
  readonly html?: string
}

/** An X oEmbed reply as a preview: its text in `description` and `text`, the author kept out of the title. */
export const parseOembed = (data: Oembed): Preview => {
  const html = data.html?.match(/<p[^>]*>([\s\S]*?)<\/p>/i)?.[1]
  const text = html === undefined ? "" : decode(html.replace(/\s*<br\s*\/?>\s*?/gi, "\n").replace(/<[^>]+>/g, ""))
    .split("\n").map((l) => l.replace(/\s+/g, " ").trim()).join("\n").replace(/\n{3,}/g, "\n\n").trim()
  const author = clean(data.author_name)
  return {
    title: text === "" ? author : postTitle(text),
    description: text === "" ? undefined : text,
    text: text === "" ? undefined : text,
    siteName: "X",
    author,
    handle: data.author_url?.match(/^https?:\/\/[^/]+\/(\w+)\/?$/)?.[1]
  }
}

/** The "…" X ends a cut post with, and any picture or link address it puts after that. */
const cutEnd = /…(?:\s*(?:https:\/\/t\.co\/\w+|pic\.(?:twitter|x)\.com\/\w+))*$/

/**
 * Whether oEmbed cut the post. X allows 280 units and counts most non-Latin characters as two, so a Japanese post is
 * cut near 140 characters. A short post that just ends in "…" is whole.
 */
export const isCut = (text: string): boolean =>
  cutEnd.test(text) && [...text].reduce((n, c) => n + (c.codePointAt(0)! > 0x10ff && c !== "…" ? 2 : 1), 0) > 240

/** Whether `whole` is the full text of the post that `cut` starts. Links are left out: oEmbed shows their t.co form. */
const continues = (whole: string, cut: string) => {
  const plain = (s: string) => s.replace(/https?:\/\/\S+/g, "").replace(/\s+/g, " ").trim()
  return plain(whole).startsWith(plain(cut.replace(cutEnd, "")))
}

interface Note {
  readonly text?: string
  readonly entities?: {
    readonly urls?: ReadonlyArray<{ readonly url?: string; readonly expanded_url?: string }> | null
  } | null
}

/** A long post's text from the X API, with t.co links replaced by the addresses they stand for. */
export const parseNote = (body: { readonly data?: { readonly note_tweet?: Note; readonly note_post?: Note } }): string | undefined => {
  const note = body.data?.note_tweet ?? body.data?.note_post
  if (note?.text === undefined) return undefined
  let text = note.text
  for (const { url, expanded_url } of note.entities?.urls ?? []) {
    if (url && expanded_url) text = text.replaceAll(url, () => expanded_url)
  }
  text = decode(text).trim()
  return text === "" ? undefined : text
}

// X's guide names the long text `note_tweet`, its OpenAPI file `note_post`. A refused request (400) returns no post,
// so trying the second name costs nothing.
const noteFields = ["tweet.fields=note_tweet", "post.fields=note_post"]

/** The whole text from the paid X API. Undefined without a token, past the daily cap, or when X has no longer text. */
const fetchNote = Effect.fn("fetchNote")(function*(id: string) {
  const { x } = yield* Bindings
  const { token } = x
  if (token === undefined) return undefined
  const day = new Date(yield* Clock.currentTimeMillis).toISOString().slice(0, 10)
  if (!(yield* (yield* Store).reserve("x_api", day, x.dailyCap))) {
    yield* Effect.logWarning(`X API: daily cap of ${x.dailyCap} calls reached`)
    return undefined
  }
  // Only the text: X bills an expanded author or picture on top of the post.
  const result = yield* Effect.promise(async () => {
    try {
      const signal = AbortSignal.timeout(timeoutMs)
      let status = 0
      for (const fields of noteFields) {
        const res = await fetch(`${x.apiOrigin}/2/tweets/${id}?${fields}`, {
          signal,
          redirect: "manual",
          headers: { authorization: `Bearer ${Redacted.value(token)}` }
        })
        if (res.ok) return { text: parseNote(await res.json()) }
        await res.body?.cancel()
        status = res.status
        if (status !== 400) break
      }
      return { failed: `status ${status}` }
    } catch {
      return { failed: "no answer" }
    }
  })
  if (result.failed !== undefined) yield* Effect.logWarning(`X API: ${result.failed}`)
  return result.text
})

/**
 * X serves no Open Graph tags to plain fetches. Its free oEmbed endpoint gives the author and the text, which it cuts
 * at about 280 characters; only a cut post goes on to the paid API. `known` is whole text already stored for this
 * post, which is kept rather than paid for again.
 */
export const fetchPost = Effect.fn("fetchPost")(function*(url: URL, id: string, known: string | undefined) {
  const { x } = yield* Bindings
  const post = yield* Effect.promise(async (): Promise<Preview> => {
    try {
      const res = await fetch(`${x.oembedOrigin}/oembed?omit_script=1&dnt=1&url=${encodeURIComponent(url.href)}`, {
        signal: AbortSignal.timeout(timeoutMs)
      })
      return res.ok ? parseOembed(await res.json<Oembed>()) : {}
    } catch {
      return {}
    }
  })
  if (post.text === undefined || !isCut(post.text)) return post
  const text = known !== undefined && continues(known, post.text) ? known : (yield* fetchNote(id)) ?? known
  return text === undefined ? { ...post, textState: "partial" as const } : { ...post, text, title: postTitle(text) }
})
