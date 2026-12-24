import { createServer, type Server } from "node:http"
import type { AddressInfo } from "node:net"
import { afterAll, beforeAll, describe, expect, test } from "vitest"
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
