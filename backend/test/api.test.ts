import { describe, expect, inject, test } from "vitest"
import { devAccess } from "../dev/accessKey.ts"
import { accessJwt, api, mcpSession, newItem, putJson } from "./client.ts"

describe("auth", () => {
  const get = (path: string, headers: Record<string, string>) => fetch(`${inject("url")}${path}`, { headers })
  const mcpList = async (headers: Record<string, string>) => {
    const { status, body } = await (await mcpSession(headers)).post({ id: 1, method: "tools/list" })
    return { status, body }
  }
  const jwt = (token: string) => ({ "cf-access-jwt-assertion": token })

  test("rejects a missing, forged, wrong-audience, wrong-issuer, expired or foreign-identity JWT", async () => {
    const now = Math.floor(Date.now() / 1000)
    const { privateKey } = await crypto.subtle.generateKey(
      { name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" },
      true,
      ["sign"]
    ) as CryptoKeyPair
    const otherKey = await crypto.subtle.exportKey("jwk", privateKey) as JsonWebKey
    const bad: Record<string, Record<string, string>> = {
      none: {},
      bearer: { authorization: "Bearer test-token" },
      garbage: jwt("not.a.jwt"),
      badSignature: jwt(await accessJwt({}, otherKey)),
      wrongAud: jwt(await accessJwt({ aud: ["someone-else"] })),
      wrongIss: jwt(await accessJwt({ iss: "https://evil.cloudflareaccess.com" })),
      expired: jwt(await accessJwt({ exp: now - 10 })),
      otherUser: jwt(await accessJwt({ email: "someone@example.com" })),
      otherServiceToken: jwt(await accessJwt({ email: undefined, common_name: "other.access" }))
    }
    for (const [name, headers] of Object.entries(bad)) {
      for (const path of ["/v1/changes", "/v1/search?q=x"]) {
        const res = await get(path, headers)
        expect([name, path, res.status]).toEqual([name, path, 401])
        expect(await res.json<any>()).toMatchObject({ error: "unauthorized" })
      }
      expect([name, (await mcpList(headers)).status]).toEqual([name, 401])
    }
  })

  test("accepts the owner's JWT and the apps service token's JWT on /v1 and /mcp", async () => {
    const user = jwt(await accessJwt())
    const service = jwt(await accessJwt({ email: undefined, sub: "", common_name: devAccess.serviceClientId }))
    for (const headers of [user, service]) {
      const res = await get("/v1/changes", headers)
      expect(res.status).toBe(200)
      expect(await res.json<any>()).toHaveProperty("cursor")
      const mcp = await mcpList(headers)
      expect(mcp.status).toBe(200)
      expect(mcp.body.result.tools.map((t: any) => t.name).sort()).toEqual(["capture", "delete", "get_item", "list_inbox", "search"])
    }
  })
})

describe("items", () => {
  test("create, update, reject an older write with the stored row, soft delete", async () => {
    const item = newItem({ kind: "task", title: "Draft", quadrant: "do", updatedAt: 1000 })
    const created = await putJson(`/v1/items/${item.id}`, item)
    expect(created.status).toBe(200)
    expect(await created.json<any>()).toEqual(item)

    const updated = { ...item, title: "Final", updatedAt: 2000 }
    expect(await (await putJson(`/v1/items/${item.id}`, updated)).json<any>()).toEqual(updated)

    const stale = await putJson(`/v1/items/${item.id}`, { ...item, title: "Stale", updatedAt: 1500 })
    expect(stale.status).toBe(409)
    expect(await stale.json<any>()).toEqual(updated)

    const deleted = { ...updated, deletedAt: 3000, updatedAt: 3000 }
    expect((await putJson(`/v1/items/${item.id}`, deleted)).status).toBe(200)
    const { items } = await (await api("/v1/changes")).json<any>()
    expect(items.find((i: any) => i.id === item.id)).toEqual(deleted)
  })

  test("treats left-out nullable fields as null, as Swift's Codable sends them", async () => {
    const { quadrant, doneAt, deletedAt, ...item } = newItem({ title: "From the phone", inboxAt: 1000 })
    const res = await putJson(`/v1/items/${item.id}`, item)
    expect(res.status).toBe(200)
    expect(await res.json<any>()).toEqual({ ...item, quadrant: null, doneAt: null, deletedAt: null })
  })

  test("rejects invalid bodies and mismatched ids", async () => {
    const item = newItem()
    expect((await putJson(`/v1/items/${crypto.randomUUID()}`, item)).status).toBe(400)
    const bad = await putJson(`/v1/items/${item.id}`, { ...item, kind: "nope" })
    expect(bad.status).toBe(400)
    expect(await bad.json<any>()).toMatchObject({ error: "bad_request" })
  })

  test("blocks follow the same last-write-wins rule", async () => {
    const block = {
      id: crypto.randomUUID(),
      date: "2026-12-22",
      startMin: 540,
      endMin: 600,
      itemId: null,
      title: "Focus",
      updatedAt: 2000,
      deletedAt: null
    }
    expect(await (await putJson(`/v1/blocks/${block.id}`, block)).json<any>()).toEqual(block)
    const stale = await putJson(`/v1/blocks/${block.id}`, { ...block, title: "Old", updatedAt: 1000 })
    expect(stale.status).toBe(409)
    expect(await stale.json<any>()).toEqual(block)
  })
})

describe("changes", () => {
  test("returns only rows changed after the cursor", async () => {
    const before = newItem({ title: "before" })
    await putJson(`/v1/items/${before.id}`, before)
    const { cursor } = await (await api("/v1/changes")).json<any>()
    expect(typeof cursor).toBe("string")

    const after = newItem({ title: "after" })
    await putJson(`/v1/items/${after.id}`, after)
    const block = { id: crypto.randomUUID(), date: "2026-12-23", startMin: 60, endMin: 90, itemId: after.id, title: "b", updatedAt: 1, deletedAt: null }
    await putJson(`/v1/blocks/${block.id}`, block)

    const page = await (await api(`/v1/changes?since=${encodeURIComponent(cursor)}`)).json<any>()
    const ids = page.items.map((i: any) => i.id)
    expect(ids).toContain(after.id)
    expect(ids).not.toContain(before.id)
    expect(page.blocks.map((b: any) => b.id)).toContain(block.id)

    const next = await (await api(`/v1/changes?since=${encodeURIComponent(page.cursor)}`)).json<any>()
    expect(next.items.map((i: any) => i.id)).not.toContain(after.id)
  })
})

describe("links", () => {
  test("mentions in a body become links and backlinks; editing the body updates them", async () => {
    const target = newItem({ title: "Target" })
    await putJson(`/v1/items/${target.id}`, target)
    const other = newItem({ title: "Other" })
    await putJson(`/v1/items/${other.id}`, other)
    const source = newItem({
      title: "Source",
      body: `see @[Target](nook://item/${target.id}) and @[Other](nook://item/${other.id})`
    })
    const { cursor } = await (await api("/v1/changes")).json<any>()
    await putJson(`/v1/items/${source.id}`, source)

    const page = await (await api(`/v1/changes?since=${cursor}`)).json<any>()
    expect(page.links.filter((l: any) => l.fromId === source.id).map((l: any) => l.toId).sort())
      .toEqual([target.id, other.id].sort())

    const mcp = await mcpSession()
    expect((await mcp.call("get_item", { id: target.id })).backlinks).toEqual([{ id: source.id, title: "Source" }])

    // Dropping a mention removes that link.
    await putJson(`/v1/items/${source.id}`, { ...source, body: `@[Target](nook://item/${target.id})`, updatedAt: source.updatedAt + 1 })
    expect((await mcp.call("get_item", { id: other.id })).backlinks).toEqual([])
    expect((await mcp.call("get_item", { id: target.id })).backlinks).toHaveLength(1)
  })
})

describe("media", () => {
  test("upload then download returns the same bytes and type", async () => {
    const bytes = crypto.getRandomValues(new Uint8Array(64 * 1024))
    const up = await api("/v1/media", { method: "POST", headers: { "content-type": "image/png" }, body: bytes })
    expect(up.status).toBe(200)
    const meta = await up.json<any>()
    expect(meta).toMatchObject({ bytes: bytes.byteLength, mime: "image/png" })

    const down = await api(`/v1/media/${meta.mediaKey}`)
    expect(down.status).toBe(200)
    expect(down.headers.get("content-type")).toBe("image/png")
    expect(new Uint8Array(await down.arrayBuffer())).toEqual(bytes)

    expect((await api(`/v1/media/${crypto.randomUUID()}`)).status).toBe(404)
  })
})

describe("search", () => {
  test("matches title and body, newest first, skips deleted", async () => {
    const word = `zebra${crypto.randomUUID().slice(0, 8)}`
    const older = newItem({ title: `${word} title`, createdAt: 1000 })
    const newer = newItem({ title: "plain", body: `body has ${word}`, createdAt: 2000 })
    const gone = newItem({ title: word, deletedAt: 5 })
    for (const item of [older, newer, gone]) await putJson(`/v1/items/${item.id}`, item)

    const { items } = await (await api(`/v1/search?q=${word}`)).json<any>()
    expect(items.map((i: any) => i.id)).toEqual([newer.id, older.id])

    const mcp = await mcpSession()
    expect(await mcp.call("search", { query: word })).toEqual({
      items: [{ id: newer.id, kind: "note", title: "plain" }, { id: older.id, kind: "note", title: `${word} title` }]
    })
  })
})

test("the OAuth callback bounces to the app", async () => {
  const res = await fetch(`${inject("url")}/oauth/callback?code=abc&state=xyz`, { redirect: "manual" })
  expect(res.status).toBe(302)
  expect(res.headers.get("location")).toBe("nook://oauth/callback?code=abc&state=xyz")
})
