import { createServer, type Server } from "node:http"
import type { AddressInfo } from "node:net"
import { afterAll, beforeAll, describe, expect, test } from "vitest"
import { parseOembed, postTitle } from "../src/preview.ts"
import { newItem, putJson } from "./client.ts"

const page = `<!doctype html><html><head>
<title>Fallback title</title>
<meta property="og:title" content="Refurnish &amp; friends">
<meta name="description" content="Plain description">
<meta property="og:description" content="Turns old furniture into new.">
<meta property="og:image" content="/card.png">
<meta property="og:site_name" content="GitHub">
</head><body>hi</body></html>`

let server: Server
let base = ""

beforeAll(async () => {
  server = createServer((req, res) => {
    if (req.url === "/repo") return res.writeHead(200, { "content-type": "text/html; charset=utf-8" }).end(page)
    if (req.url === "/plain") return res.writeHead(200, { "content-type": "text/html" }).end("<title>Just a title</title>")
    res.writeHead(404).end()
  })
  await new Promise<void>((r) => server.listen(0, "127.0.0.1", r))
  base = `http://127.0.0.1:${(server.address() as AddressInfo).port}`
})
afterAll(() => server.close())

describe("link previews", () => {
  test("a link saved with its URL as title gets the page's title, description, image and site", async () => {
    const url = `${base}/repo`
    const item = newItem({ kind: "link", title: url, meta: { url, siteName: "127.0.0.1" } })
    const res = await putJson(`/v1/items/${item.id}`, item)
    expect(res.status).toBe(200)
    const stored = await res.json<any>()
    expect(stored.title).toBe("Refurnish & friends")
    expect(stored.meta).toMatchObject({
      url,
      description: "Turns old furniture into new.",
      image: `${base}/card.png`,
      siteName: "GitHub"
    })
    expect(typeof stored.meta.previewAt).toBe("number")
  })

  test("keeps a title the person typed, and fetches only once", async () => {
    const url = `${base}/plain`
    const item = newItem({ kind: "link", title: "Mine", meta: { url } })
    const first = await (await putJson(`/v1/items/${item.id}`, item)).json<any>()
    expect(first.title).toBe("Mine")
    expect(first.meta.previewAt).toBeTypeOf("number")

    const again = { ...first, title: url, updatedAt: first.updatedAt + 1 }
    const second = await (await putJson(`/v1/items/${item.id}`, again)).json<any>()
    expect(second.title).toBe(url)
    expect(second.meta.previewAt).toBe(first.meta.previewAt)
  })

  test("an unreachable page still stores the link, marked as tried", async () => {
    const url = `${base}/missing`
    const item = newItem({ kind: "link", title: url, meta: { url } })
    const stored = await (await putJson(`/v1/items/${item.id}`, item)).json<any>()
    expect(stored.title).toBe(url)
    expect(stored.meta.previewAt).toBeTypeOf("number")
    expect(stored.meta.description).toBeUndefined()
  })
})

describe("X posts", () => {
  const oembed = (text: string) => ({
    author_name: "Mara Lindqvist",
    author_url: "https://twitter.com/maralindqvist",
    html: `<blockquote class="twitter-tweet"><p lang="en" dir="ltr">${text}</p>&mdash; Mara Lindqvist (@maralindqvist) <a href="https://twitter.com/x">December 28, 2026</a></blockquote>`
  })

  test("keeps the whole text with its line breaks, and the author out of the title", () => {
    const long = "Most surprises I&#39;ve chased came down to the fourth one. ".repeat(4).trim()
    const p = parseOembed(oembed(`Five checks before you trust a benchmark.<br><br>1. Same machine.<br>2. <a href="https://t.co/a">Warm</a> the cache.<br><br>${long}`))
    expect(p).toEqual({
      title: "Five checks before you trust a benchmark.",
      description: `Five checks before you trust a benchmark.\n\n1. Same machine.\n2. Warm the cache.\n\n${long.replaceAll("&#39;", "'")}`,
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
})
