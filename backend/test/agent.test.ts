import { expect, inject, test } from "vitest"
import { auth, mcpSession } from "./client.ts"

test("capture lands in the inbox", async () => {
  const mcp = await mcpSession()
  const { id } = await mcp.call("capture", { kind: "link", title: "Effect docs", url: "https://effect.website" })
  const { items } = await mcp.call("list_inbox")
  expect(items.find((i: any) => i.id === id)).toMatchObject({ kind: "link", meta: { url: "https://effect.website" } })
  const task = await mcp.call("capture", { kind: "task", title: "Pay rent", quadrant: "do" })
  expect(await mcp.call("get_item", { id: task.id })).toMatchObject({ kind: "task", quadrant: "do", backlinks: [] })
})

test("capture stores tags in meta.tags", async () => {
  const mcp = await mcpSession()
  const { id } = await mcp.call("capture", { kind: "note", title: "Tagged", tags: ["#java", " git ", "java", ""] })
  expect((await mcp.call("get_item", { id })).meta).toEqual({ tags: ["java", "git"] })
  const link = await mcp.call("capture", { kind: "link", title: "x", url: "https://example.com", tags: ["reading"] })
  expect((await mcp.call("get_item", { id: link.id })).meta).toMatchObject({ url: "https://example.com", tags: ["reading"] })
})

test("a pre-2026 client works without MCP-Protocol-Version", async () => {
  const post = async (message: Record<string, unknown>, headers: Record<string, string> = auth) =>
    fetch(`${inject("url")}/mcp`, {
      method: "POST",
      headers: { ...headers, "content-type": "application/json", accept: "application/json, text/event-stream" },
      body: JSON.stringify({ jsonrpc: "2.0", ...message })
    })
  const body = async (res: Response) => {
    const text = await res.text()
    return res.headers.get("content-type")?.includes("text/event-stream")
      ? text.split("\n").filter((l) => l.startsWith("data:")).map((l) => JSON.parse(l.slice(5))).at(-1)
      : JSON.parse(text)
  }
  const init = { id: 1, method: "initialize", params: { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "old", version: "1" } } }

  expect((await post(init, {})).status).toBe(401)
  const res = await post(init)
  expect(res.headers.get("mcp-session-id")).toBeNull()
  expect((await body(res)).result).toMatchObject({ protocolVersion: "2025-06-18", serverInfo: { name: "nook" } })
  expect((await post({ method: "notifications/initialized" })).status).toBe(202)
  // After initialize, the SDK sends the version it negotiated.
  const negotiated = { ...auth, "mcp-protocol-version": "2025-06-18" }
  const tools = (await body(await post({ id: 2, method: "tools/list" }, negotiated))).result.tools.map((t: any) => t.name)
  expect(tools).toContain("capture")
  const call = await body(await post({ id: 3, method: "tools/call", params: { name: "search", arguments: { query: "x" } } }))
  expect(call.result.isError).toBeFalsy()
})

test("delete moves an item to the trash", async () => {
  const mcp = await mcpSession()
  const { id } = await mcp.call("capture", { kind: "note", title: "Delete me" })
  expect(await mcp.call("delete", { id })).toEqual({ id })
  expect((await mcp.call("get_item", { id })).deletedAt).toEqual(expect.any(Number))
  expect((await mcp.call("list_inbox")).items.find((i: any) => i.id === id)).toBeUndefined()
  expect(await mcp.call("delete", { id })).toEqual({ id }) // again: no change
  await expect(mcp.call("delete", { id: "missing" })).rejects.toThrow(/not_found/)

  const { body } = await mcp.post({ id: 99, method: "tools/list" })
  const hints = Object.fromEntries(body.result.tools.map((t: any) => [t.name, t.annotations]))
  expect(hints.delete).toMatchObject({ destructiveHint: true })
  expect(hints.search).toMatchObject({ readOnlyHint: true })
  expect(hints.capture).toMatchObject({ destructiveHint: false })
})
