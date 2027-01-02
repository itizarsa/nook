import { createServer, type Server } from "node:http"
import { afterAll, beforeAll, beforeEach, describe, expect, inject, test } from "vitest"
import { isCut, parseNote, parseOembed, postTitle } from "../src/xpost.ts"
import { api, mcpSession, newItem, putJson } from "./client.ts"
import { xDailyCap, xPort } from "./setup.ts"

const whole = `Label the jars before you fill them. ${"Then write the date on each lid. ".repeat(20)}The quince went last.`
const cut = `${whole.slice(0, 280)}…`
const short = "Short posts arrive whole. No need to ask twice."

/** What the stand-in for X answers. Tests change it; `beforeEach` puts it back. */
const defaults = { text: cut, oembed: 200, api: 200, refuseOldName: false }
let x = { ...defaults }
let oembedCalls = 0
const apiCalls: Array<{ url: string; authorization: string | undefined }> = []
/** Paid calls over the whole file, which the cap counts. */
let paid = 0

let server: Server
beforeAll(async () => {
  server = createServer((req, res) => {
    const json = (status: number, body: unknown) => res.writeHead(status, { "content-type": "application/json" }).end(JSON.stringify(body))
    if (req.url!.startsWith("/oembed?")) {
      oembedCalls++
      return json(x.oembed, { author_name: "Mara Lindqvist", author_url: "https://twitter.com/maralindqvist", html: `<blockquote><p lang="en">${x.text}</p></blockquote>` })
    }
    apiCalls.push({ url: req.url!, authorization: req.headers.authorization })
    if (x.refuseOldName && req.url!.includes("note_tweet")) return json(400, { title: "Invalid Request" })
    paid++
    json(x.api, x.api === 200 ? { data: { id: "1", text: cut, [x.refuseOldName ? "note_post" : "note_tweet"]: { text: whole } } } : {})
  })
  await new Promise<void>((r) => server.listen(xPort, "127.0.0.1", r))
})
afterAll(() => server.close())
beforeEach(() => {
  x = { ...defaults }
  oembedCalls = 0
  apiCalls.length = 0
})

let n = 1000
const post = () => {
  const url = `https://x.com/maralindqvist/status/${n++}`
  return newItem({ kind: "link", title: url, meta: { url } })
}
const put = async (item: { id: string }, base?: string) => {
  const res = await putJson(`/v1/items/${item.id}`, item, base)
  expect(res.status).toBe(200)
  return res.json<any>()
}

// In order: the paid calls here add up to the cap the last test meets.
describe("saving an X post", () => {
  test("text that oEmbed gives whole is stored without a paid call", async () => {
    x.text = short
    const stored = await put(post())
    expect(stored.title).toBe("Short posts arrive whole.")
    expect(stored.body).toBe("")
    expect(stored.meta).toMatchObject({ text: short, author: "Mara Lindqvist", handle: "maralindqvist" })
    expect(stored.meta.textState).toBeUndefined()
    expect(apiCalls).toEqual([])
  })

  test("cut text comes whole from the X API, asked for the text alone, and is searchable", async () => {
    const item = post()
    const stored = await put(item)
    expect(stored.title).toBe("Label the jars before you fill them.")
    expect(stored.body).toBe("")
    expect(stored.meta.text).toBe(whole)
    expect(stored.meta.textState).toBeUndefined()
    const id = (item.meta as { url: string }).url.split("/").at(-1)
    expect(apiCalls).toEqual([{ url: `/2/tweets/${id}?tweet.fields=note_tweet`, authorization: "Bearer stub" }])

    const { items } = await (await api("/v1/search?q=quince%20went")).json<any>()
    expect(items.map((i: any) => i.id)).toEqual([item.id])
  })

  test("without a token the post keeps its start, marked partial", async () => {
    const stored = await put(post(), inject("urlNoToken"))
    expect(stored.meta).toMatchObject({ text: cut, textState: "partial" })
    expect(stored.title).toBe("Label the jars before you fill them.")
    expect(apiCalls).toEqual([])
  })

  test("writes from an app that lacks the server's fields, or has old ones, don't undo them", async () => {
    const item = post()
    const stored = await put(item)
    expect(stored.meta.text).toBe(whole)
    apiCalls.length = 0

    const { url, previewAt } = stored.meta
    const old = await put({ ...stored, title: "Jars", meta: { url, previewAt, tags: ["kitchen"] }, updatedAt: stored.updatedAt + 1 })
    expect(old.title).toBe("Jars")
    expect(old.meta).toEqual({ ...stored.meta, tags: ["kitchen"] })

    const stale = await put({ ...old, meta: { ...old.meta, text: cut, textState: "partial" }, updatedAt: old.updatedAt + 1 })
    expect(stale.meta).toEqual(old.meta)
    expect(oembedCalls).toBe(1)

    // Never saw the preview at all: fetched again, and the whole text it has isn't paid for twice.
    const offline = await put({ ...stale, meta: { url }, updatedAt: stale.updatedAt + 1 })
    expect(offline.meta).toMatchObject({ text: whole, author: "Mara Lindqvist" })
    expect(offline.meta.textState).toBeUndefined()
    // X down during a refresh loses nothing either.
    x.oembed = 500
    const down = await put({ ...offline, title: url, meta: { url }, updatedAt: offline.updatedAt + 1 })
    expect(down.meta.text).toBe(whole)
    expect(down.title).toBe("Label the jars before you fill them.")
    expect(apiCalls).toEqual([])
  })

  test("an outdated write is refused without fetching", async () => {
    x.text = short
    const stored = await put(post())
    const res = await putJson(`/v1/items/${stored.id}`, { ...stored, meta: { url: stored.meta.url }, updatedAt: stored.updatedAt - 1 })
    expect(res.status).toBe(409)
    expect(oembedCalls).toBe(1)
  })

  test("a new address drops the old post's text", async () => {
    x.text = short
    const stored = await put(post())
    x.oembed = 404
    const url = "https://x.com/teookafor/status/5"
    const moved = await put({ ...stored, meta: { url }, updatedAt: stored.updatedAt + 1 })
    expect(moved.meta).toEqual({ url, previewAt: expect.any(Number) })
  })

  test("falls back to X's other field name when the first is refused", async () => {
    x.refuseOldName = true
    expect((await put(post())).meta.text).toBe(whole)
    expect(apiCalls.map((c) => c.url.split("?")[1])).toEqual(["tweet.fields=note_tweet", "post.fields=note_post"])
  })

  test("a failing API leaves the start of the post", async () => {
    x.api = 402
    expect((await put(post())).meta).toMatchObject({ text: cut, textState: "partial" })
    expect(apiCalls).toHaveLength(1)
  })

  test("past the daily cap nothing more is paid for, over REST or MCP", async () => {
    expect(paid).toBe(xDailyCap)
    expect((await put(post())).meta).toMatchObject({ text: cut, textState: "partial" })
    const mcp = await mcpSession()
    const url = `https://x.com/maralindqvist/status/${n++}`
    const { id } = await mcp.call("capture", { kind: "link", title: url, url })
    expect((await mcp.call("get_item", { id })).meta).toMatchObject({ text: cut, textState: "partial" })
    expect(apiCalls).toEqual([])
  })
})

describe("reading X's replies", () => {
  const oembed = (text: string) => ({
    author_name: "Mara Lindqvist",
    author_url: "https://twitter.com/maralindqvist",
    html: `<blockquote class="twitter-tweet"><p lang="en" dir="ltr">${text}</p>&mdash; Mara Lindqvist (@maralindqvist) <a href="https://twitter.com/x">December 28, 2026</a></blockquote>`
  })

  test("keeps the whole text with its line breaks, and the author out of the title", () => {
    const long = "Most surprises I&#39;ve chased came down to the fourth one. ".repeat(4).trim()
    const p = parseOembed(oembed(`Five checks before you trust a benchmark.<br><br>1. Same machine.<br>2. <a href="https://t.co/a">Warm</a> the cache.<br><br>${long}`))
    const text = `Five checks before you trust a benchmark.\n\n1. Same machine.\n2. Warm the cache.\n\n${long.replaceAll("&#39;", "'")}`
    expect(p).toEqual({
      title: "Five checks before you trust a benchmark.",
      description: text,
      text,
      siteName: "X",
      author: "Mara Lindqvist",
      handle: "maralindqvist"
    })
  })

  test("a post without text is titled by its author", () => {
    expect(parseOembed({ author_name: "Teo Okafor" })).toMatchObject({ title: "Teo Okafor", description: undefined })
  })

  test.each([
    ["Short and whole", "Short and whole"],
    ["One. Two.", "One."],
    ["Version 2.5 is out today! Try it", "Version 2.5 is out today!"],
    ["\nFirst line\nsecond line", "First line"],
    [`${"word ".repeat(30)}`, `${"word ".repeat(15).trim()}…`],
    ["x".repeat(120), `${"x".repeat(79)}…`]
  ])("title of %j", (text, title) => {
    expect(postTitle(text)).toBe(title)
  })

  test.each([
    [`${"word ".repeat(55)}end…`, true],
    [`${"word ".repeat(55)}end… https://t.co/AbC123 pic.twitter.com/xyz`, true],
    [`${"漢字".repeat(70)}…`, true],
    ["Wait for it…", false],
    [`${"word ".repeat(55)}end.`, false]
  ])("isCut(%j) is %s", (text, cut) => {
    expect(isCut(text)).toBe(cut)
  })

  test("a long post reads under either name X gives it, with its links whole", () => {
    const note = {
      text: "Tea &amp; notes: https://t.co/aaaaaaaaaa",
      entities: { urls: [{ url: "https://t.co/aaaaaaaaaa", expanded_url: "https://tea.example/$&" }] }
    }
    expect(parseNote({ data: { note_tweet: note } })).toBe("Tea & notes: https://tea.example/$&")
    expect(parseNote({ data: { note_post: note } })).toBe("Tea & notes: https://tea.example/$&")
    expect(parseNote({ data: {} })).toBeUndefined()
    expect(parseNote({})).toBeUndefined()
  })
})
