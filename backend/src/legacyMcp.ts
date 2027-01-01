// The MCP server speaks only the sessionless 2026-07-28 protocol, which needs MCP-Protocol-Version on
// every request. Older clients (the TypeScript SDK that Executor uses) send `initialize` without it, then
// their own older version, and get a 400. This shim serves them statelessly: it answers `initialize` itself, with no session id,
// acknowledges notifications, and forwards everything else in 2026-07-28 form.

const VERSION = "2026-07-28"
const LEGACY = ["2025-11-25", "2025-06-18", "2025-03-26"]

type Handler = (request: Request) => Promise<Response>
type Message = { jsonrpc: "2.0"; id?: string | number; method?: string; params?: Record<string, unknown> }

const forward = (handler: Handler, request: Request, message: Message) => {
  const params = {
    ...message.params,
    _meta: {
      ...(message.params?._meta as object | undefined),
      "io.modelcontextprotocol/protocolVersion": VERSION,
      "io.modelcontextprotocol/clientCapabilities": {},
      "io.modelcontextprotocol/clientInfo": { name: "legacy-mcp-client", version: "1" }
    }
  }
  const headers = new Headers(request.headers)
  headers.set("content-type", "application/json")
  headers.set("accept", "application/json, text/event-stream")
  headers.set("mcp-protocol-version", VERSION)
  headers.set("mcp-method", message.method ?? "")
  const name = message.params?.name
  if (typeof name === "string") headers.set("mcp-name", name)
  return handler(new Request(request.url, { method: "POST", headers, body: JSON.stringify({ ...message, params }) }))
}

export const withLegacyMcp = (handler: Handler): Handler => async (request) => {
  const url = new URL(request.url)
  if (url.pathname !== "/mcp" || request.headers.get("mcp-protocol-version") === VERSION) return handler(request)
  // Legacy clients may open a GET stream for server messages; there are none to send.
  if (request.method === "GET") return new Response(null, { status: 405, headers: { allow: "POST" } })
  if (request.method !== "POST") return handler(request)

  let message: Message
  try {
    message = await request.clone().json()
  } catch {
    return handler(request)
  }
  if (Array.isArray(message) || typeof message !== "object" || message === null) return handler(request)
  if (message.id === undefined) return new Response(null, { status: 202 })

  if (message.method === "initialize") {
    // Go through the server once, so auth still decides who gets in.
    const probe = await forward(handler, request, { jsonrpc: "2.0", id: message.id, method: "tools/list" })
    if (!probe.ok) return probe
    const asked = message.params?.protocolVersion
    return Response.json({
      jsonrpc: "2.0",
      id: message.id,
      result: {
        protocolVersion: typeof asked === "string" && LEGACY.includes(asked) ? asked : LEGACY[0],
        capabilities: { tools: { listChanged: false } },
        serverInfo: { name: "nook", version: "0.1.0" }
      }
    })
  }
  if (message.method === "ping") return Response.json({ jsonrpc: "2.0", id: message.id, result: {} })
  return forward(handler, request, message)
}
