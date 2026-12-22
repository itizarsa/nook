/** Verifies the Cloudflare Access JWT (`Cf-Access-Jwt-Assertion`) that Access adds to every admitted request. */

export interface AccessConfig {
  /** `https://<team>.cloudflareaccess.com`: the JWT issuer and where the signing keys live. */
  readonly teamDomain: string
  /** The Access application's AUD tag. */
  readonly aud: string
  readonly ownerEmail: string
  /** Client id of the `nook-apps` service token (the JWT's `common_name`). */
  readonly serviceClientId: string
  /** Dev and tests only: a fixed JWKS used instead of fetching the team's certs. */
  readonly devJwks?: string | undefined
}

export type Identity = { readonly kind: "user"; readonly email: string } | { readonly kind: "service"; readonly clientId: string }

type Jwk = JsonWebKey & { kid?: string }

const KEYS_TTL_MS = 60 * 60 * 1000
const REFETCH_MIN_MS = 60 * 1000

// Per isolate: the team keys rotate rarely, so fetch them at most hourly, or sooner (once a minute at most) on an unknown kid.
let cache: { url: string; keys: Map<string, CryptoKey>; at: number } | undefined

const importKeys = async (jwks: { keys?: Jwk[] }) => {
  const keys = new Map<string, CryptoKey>()
  for (const jwk of jwks.keys ?? []) {
    if (jwk.kid === undefined || jwk.kty !== "RSA") continue
    keys.set(jwk.kid, await crypto.subtle.importKey("jwk", jwk, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["verify"]))
  }
  return keys
}

const devKeys = new Map<string, Promise<Map<string, CryptoKey>>>()

const keyFor = async (config: AccessConfig, kid: string): Promise<CryptoKey | undefined> => {
  if (config.devJwks !== undefined && config.devJwks !== "") {
    let keys = devKeys.get(config.devJwks)
    if (keys === undefined) devKeys.set(config.devJwks, (keys = importKeys(JSON.parse(config.devJwks))))
    return (await keys).get(kid)
  }
  const url = `${config.teamDomain}/cdn-cgi/access/certs`
  const now = Date.now()
  const fresh = cache !== undefined && cache.url === url
  if (fresh && now - cache!.at < KEYS_TTL_MS && (cache!.keys.has(kid) || now - cache!.at < REFETCH_MIN_MS)) {
    return cache!.keys.get(kid)
  }
  const res = await fetch(url)
  if (!res.ok) throw new Error(`Access certs: HTTP ${res.status}`)
  cache = { url, keys: await importKeys(await res.json()), at: now }
  return cache.keys.get(kid)
}

const decodeJson = (part: string): any => {
  const b64 = part.replace(/-/g, "+").replace(/_/g, "/")
  return JSON.parse(new TextDecoder().decode(Uint8Array.from(atob(b64), (c) => c.charCodeAt(0))))
}

const base64UrlBytes = (part: string) =>
  Uint8Array.from(atob(part.replace(/-/g, "+").replace(/_/g, "/")), (c) => c.charCodeAt(0))

/** The identity in a valid Access JWT for this app, or undefined. Throws only when the keys can't be fetched. */
export const verifyAccessJwt = async (token: string, config: AccessConfig): Promise<Identity | undefined> => {
  const parts = token.split(".")
  if (parts.length !== 3) return undefined
  const [h, p, s] = parts as [string, string, string]
  let header: any, payload: any, signature: Uint8Array
  try {
    header = decodeJson(h)
    payload = decodeJson(p)
    signature = base64UrlBytes(s)
  } catch {
    return undefined
  }
  if (header?.alg !== "RS256" || typeof header.kid !== "string") return undefined
  const key = await keyFor(config, header.kid)
  if (key === undefined) return undefined
  const signed = new TextEncoder().encode(`${h}.${p}`)
  if (!(await crypto.subtle.verify("RSASSA-PKCS1-v1_5", key, signature, signed))) return undefined

  const now = Date.now() / 1000
  const auds: unknown[] = Array.isArray(payload.aud) ? payload.aud : [payload.aud]
  if (payload.iss !== config.teamDomain || !auds.includes(config.aud)) return undefined
  if (typeof payload.exp !== "number" || payload.exp <= now) return undefined
  if (typeof payload.nbf === "number" && payload.nbf > now + 60) return undefined

  if (typeof payload.email === "string" && payload.email.toLowerCase() === config.ownerEmail.toLowerCase()) {
    return { kind: "user", email: payload.email }
  }
  if (typeof payload.common_name === "string" && payload.common_name === config.serviceClientId) {
    return { kind: "service", clientId: payload.common_name }
  }
  return undefined
}
