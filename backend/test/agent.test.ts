import { expect, test } from "vitest"
import { mcpSession } from "./client.ts"

test("capture lands in the inbox", async () => {
  const mcp = await mcpSession()
  const { id } = await mcp.call("capture", { kind: "link", title: "Effect docs", url: "https://effect.website" })
  const { items } = await mcp.call("list_inbox")
  expect(items.find((i: any) => i.id === id)).toMatchObject({ kind: "link", meta: { url: "https://effect.website" } })
  const task = await mcp.call("capture", { kind: "task", title: "Pay rent", quadrant: "do" })
  expect(await mcp.call("get_item", { id: task.id })).toMatchObject({ kind: "task", quadrant: "do", backlinks: [] })
})
