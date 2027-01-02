import { inject } from "vitest"
import { devAccess } from "../dev/accessKey.ts"

const b64url = (bytes: Uint8Array) => Buffer.from(bytes).toString("base64url")

/** Signs an Access-style RS256 JWT with the dev key; claims override the valid defaults. */
export const accessJwt = async (claims: Record<string, unknown> = {}, jwk: JsonWebKey = devAccess.privateJwk) => {
  const now = Math.floor(Date.now() / 1000)
  const payload = { iss: devAccess.teamDomain, aud: [devAccess.aud], email: devAccess.ownerEmail, iat: now, exp: now + 3600, ...claims }
  const enc = (o: unknown) => b64url(new TextEncoder().encode(JSON.stringify(o)))
  const signed = `${enc({ alg: "RS256", kid: devAccess.privateJwk.kid, typ: "JWT" })}.${enc(payload)}`
  const key = await crypto.subtle.importKey("jwk", jwk, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"])
  return `${signed}.${b64url(new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(signed))))}`
}

/** A valid owner JWT, as Access forwards it after a Google login. */
export const auth = { "cf-access-jwt-assertion": await accessJwt() }

export const api = (path: string, init: RequestInit = {}, base = inject("url")) =>
  fetch(`${base}${path}`, { ...init, headers: { ...auth, ...init.headers } })

export const putJson = (path: string, body: unknown, base = inject("url")) =>
  api(path, { method: "PUT", headers: { "content-type": "application/json" }, body: JSON.stringify(body) }, base)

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

/** Minimal sessionless MCP client (protocol 2026-07-28): every POST carries its own version metadata. */
export const mcpSession = async (headers: Record<string, string> = auth, base = inject("url")) => {
  let id = 0
  const version = "2026-07-28"
  const post = async (message: Record<string, any>) => {
    const params = {
      ...(message.params ?? {}),
      _meta: {
        "io.modelcontextprotocol/protocolVersion": version,
        "io.modelcontextprotocol/clientCapabilities": {},
        "io.modelcontextprotocol/clientInfo": { name: "nook-test", version: "1" }
      }
    }
    const res = await fetch(`${base}/mcp`, {
      method: "POST",
      headers: {
        ...headers,
        "content-type": "application/json",
        accept: "application/json, text/event-stream",
        "mcp-protocol-version": version,
        "mcp-method": message.method,
        ...(typeof params.name === "string" ? { "mcp-name": params.name } : {})
      },
      body: JSON.stringify({ jsonrpc: "2.0", ...message, params })
    })
    const text = await res.text()
    if (text === "") return { status: res.status, body: null }
    // Responses may arrive as plain JSON or as one SSE `data:` event.
    const json = res.headers.get("content-type")?.includes("text/event-stream")
      ? text.split("\n").filter((l) => l.startsWith("data:")).map((l) => JSON.parse(l.slice(5))).at(-1)
      : JSON.parse(text)
    return { status: res.status, body: json }
  }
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
