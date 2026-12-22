import { inject } from "vitest"
import { TOKEN } from "./setup.ts"

export const auth = { authorization: `Bearer ${TOKEN}` }

export const api = (path: string, init: RequestInit = {}, base = inject("url")) =>
  fetch(`${base}${path}`, { ...init, headers: { ...auth, ...init.headers } })

export const putJson = (path: string, body: unknown) =>
  api(path, { method: "PUT", headers: { "content-type": "application/json" }, body: JSON.stringify(body) })

export const newItem = (fields: Record<string, unknown> = {}) => {
  const now = Date.now()
  return {
    id: crypto.randomUUID(),
    kind: "note",
    title: "Untitled",
    body: "",
    meta: {},
    quadrant: null,
    doneAt: null,
    inboxAt: null,
    createdAt: now,
    updatedAt: now,
    deletedAt: null,
    ...fields
  }
}

/** Minimal MCP Streamable HTTP client: one session, JSON-RPC over POST. */
export const mcpSession = async (base = inject("url")) => {
  let id = 0
  let session: string | null = null
  const post = async (message: Record<string, unknown>) => {
    const res = await fetch(`${base}/mcp`, {
      method: "POST",
      headers: {
        ...auth,
        "content-type": "application/json",
        accept: "application/json, text/event-stream",
        ...(session ? { "mcp-session-id": session, "mcp-protocol-version": "2025-06-18" } : {})
      },
      body: JSON.stringify({ jsonrpc: "2.0", ...message })
    })
    session ??= res.headers.get("mcp-session-id")
    const text = await res.text()
    if (text === "") return { status: res.status, body: null }
    // Responses may arrive as plain JSON or as one SSE `data:` event.
    const json = res.headers.get("content-type")?.includes("text/event-stream")
      ? text.split("\n").filter((l) => l.startsWith("data:")).map((l) => JSON.parse(l.slice(5))).at(-1)
      : JSON.parse(text)
    return { status: res.status, body: json }
  }
  const init = await post({
    id: ++id,
    method: "initialize",
    params: { protocolVersion: "2025-06-18", capabilities: {}, clientInfo: { name: "nook-test", version: "1" } }
  })
  if (init.status !== 200) throw new Error(`initialize failed: ${init.status} ${JSON.stringify(init.body)}`)
  await post({ method: "notifications/initialized" })
  return {
    post,
    /** Calls a tool and returns its structured result; throws on tool errors. */
    call: async (name: string, args: Record<string, unknown> = {}): Promise<any> => {
      const { body } = await post({ id: ++id, method: "tools/call", params: { name, arguments: args } })
      if (body.error || body.result.isError) throw new Error(JSON.stringify(body))
      return body.result.structuredContent
    }
  }
}
