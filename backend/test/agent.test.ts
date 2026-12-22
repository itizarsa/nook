import { expect, inject, test } from "vitest"
import { api, mcpSession } from "./client.ts"

const ntfyPosts = async (): Promise<Array<{ path: string; headers: Record<string, string>; body: string }>> =>
  (await fetch(inject("ntfyUrl"))).json<any>()

test("ask, see it in the inbox and changes, wait, answer over REST, wait returns the answer", async () => {
  const mcp = await mcpSession()
  const { cursor } = await (await api("/v1/changes")).json<any>()
  const question = `Ship it? ${crypto.randomUUID()}`

  const { id } = await mcp.call("ask", {
    question,
    choices: ["Ship", "Hold"],
    recommended: 0,
    context: "CI is green",
    agent: "claude"
  })

  const inbox = await mcp.call("list_inbox")
  expect(inbox.items[0]).toMatchObject({
    id,
    kind: "question",
    title: question,
    meta: { agent: "claude", choices: ["Ship", "Hold"], recommended: 0, context: "CI is green" }
  })
  const changes = await (await api(`/v1/changes?since=${cursor}`)).json<any>()
  expect(changes.items.map((i: any) => i.id)).toContain(id)

  const started = Date.now()
  expect(await mcp.call("wait_for_answer", { id, timeoutSec: 2 })).toEqual({ status: "waiting" })
  expect(Date.now() - started).toBeGreaterThanOrEqual(1000)

  // Answer while an agent is waiting: the pending call returns it.
  const waiting = mcp.call("wait_for_answer", { id, timeoutSec: 10 })
  await new Promise((r) => setTimeout(r, 1500))
  const answered = await api(`/v1/questions/${id}/answer`, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body: JSON.stringify({ choice: 0, text: "go" })
  })
  expect(answered.status).toBe(200)
  const item = await answered.json<any>()
  expect(item.meta.answer).toMatchObject({ choice: 0, text: "go" })

  expect(await waiting).toEqual({ status: "answered", answer: item.meta.answer })
  expect(await mcp.call("wait_for_answer", { id })).toEqual({ status: "answered", answer: item.meta.answer })

  const posts = (await ntfyPosts()).filter((p) => p.body === question)
  expect(posts).toHaveLength(1)
  expect(posts[0]).toMatchObject({ path: "/nook-test" })
  expect(posts[0]!.headers.click).toBe(`nook://item/${id}`)
})

test("answer validation", async () => {
  const mcp = await mcpSession()
  const { id } = await mcp.call("ask", { question: "Pick", choices: ["a"], agent: "codex" })
  const post = (path: string, body: unknown) =>
    api(path, { method: "POST", headers: { "content-type": "application/json" }, body: JSON.stringify(body) })
  expect((await post(`/v1/questions/${id}/answer`, {})).status).toBe(400)
  expect((await post(`/v1/questions/${id}/answer`, { choice: 3 })).status).toBe(400)
  expect((await post(`/v1/questions/${crypto.randomUUID()}/answer`, { choice: 0 })).status).toBe(404)
  expect((await post(`/v1/questions/${id}/answer`, { text: "free text" })).status).toBe(200)
})

test("capture lands in the inbox", async () => {
  const mcp = await mcpSession()
  const { id } = await mcp.call("capture", { kind: "link", title: "Effect docs", url: "https://effect.website" })
  const { items } = await mcp.call("list_inbox")
  expect(items.find((i: any) => i.id === id)).toMatchObject({ kind: "link", meta: { url: "https://effect.website" } })
  const task = await mcp.call("capture", { kind: "task", title: "Pay rent", quadrant: "do" })
  expect(await mcp.call("get_item", { id: task.id })).toMatchObject({ kind: "task", quadrant: "do", backlinks: [] })
})

test("no ntfy post when NTFY_TOPIC is unset", async () => {
  const mcp = await mcpSession(inject("quietUrl"))
  const question = `Quiet? ${crypto.randomUUID()}`
  await mcp.call("ask", { question, choices: ["yes"], agent: "claude" })
  expect((await ntfyPosts()).filter((p) => p.body === question)).toEqual([])
})
