import type { D1Database, R2Bucket } from "@cloudflare/workers-types"
import * as Cloudflare from "@alchemy.run/cloudflare"
import * as Alchemy from "alchemy"
import * as State from "alchemy/State"
import * as Config from "effect/Config"
import * as Effect from "effect/Effect"
import * as Option from "effect/Option"
import { devAccess } from "./dev/accessKey.ts"

export const Db = Cloudflare.D1.Database("Db", { migrations: "./migrations" })
export const Media = Cloudflare.R2.Bucket("Media")

const ACCOUNT_ID = "9e844c5a52252b9b8acf442810977400"
const DOMAIN = "nook.arshath.me"
const TEAM_DOMAIN = "https://arshath.cloudflareaccess.com"
const OWNER_EMAIL = "accounts@arshath.me"
/** Zero Trust Google identity provider. */
const GOOGLE_IDP = "33f9378a-3dce-44b4-8d5e-85354897c2a8"
/** Reusable "Allow owner" policy (email accounts@arshath.me), shared with ledger; not managed here. */
const ALLOW_OWNER_POLICY = "fac63b5a-20e6-4d64-983d-eb7a5dd4f4fb"

/** Worker bindings. ACCESS_DEV_JWKS and X_DEV_ORIGIN are bound only under `alchemy dev`. */
export interface Env {
  readonly DB: D1Database
  readonly MEDIA: R2Bucket
  readonly ACCESS_TEAM_DOMAIN: string
  readonly ACCESS_AUD: string
  readonly OWNER_EMAIL: string
  readonly ACCESS_SERVICE_CLIENT_ID: string
  readonly ACCESS_DEV_JWKS?: string
  /** Secret. Without it, X posts that the free endpoint cuts off stay cut. */
  readonly X_BEARER_TOKEN?: string
  /** Paid X API calls allowed per UTC day. */
  readonly X_DAILY_CAP: number
  /** Stands in for X's two hosts in the tests. */
  readonly X_DEV_ORIGIN?: string
}

const worker = (env: Record<string, unknown>, deployed: boolean) =>
  Cloudflare.Worker("Api", {
    main: "./src/worker.ts",
    compatibility: { flags: ["nodejs_compat"], date: "2026-11-20" },
    dev: { port: Number(process.env.NOOK_DEV_PORT ?? 1337) },
    ...(deployed ? { domain: DOMAIN, workersDev: false } : {}),
    env: { DB: Db, MEDIA: Media, ...env }
  })

export default Alchemy.Stack(
  "nook",
  {
    providers: Cloudflare.providers(),
    // `alchemy dev` (and the tests) keep local state; deploys share the Cloudflare store.
    state: process.env.ALCHEMY_DEV === "true" ? State.localState() : Cloudflare.state({ accountId: ACCOUNT_ID })
  },
  Effect.gen(function* () {
    // From the shell (AGENTS.md reads it from the Keychain) or backend/.env. A deploy without it would remove it from
    // the Worker, so prod refuses to deploy unless NOOK_WITHOUT_X=1 says that's meant.
    const xToken = yield* Config.option(Config.Redacted("X_BEARER_TOKEN"))
    const x = {
      X_DAILY_CAP: yield* Config.Int("X_DAILY_CAP").pipe(Config.withDefault(50)),
      ...(Option.isSome(xToken) ? { X_BEARER_TOKEN: xToken.value } : {})
    }
    if (yield* Alchemy.ALCHEMY_DEV) {
      const xOrigin = yield* Config.option(Config.String("X_DEV_ORIGIN"))
      const api = yield* worker({
        ACCESS_TEAM_DOMAIN: devAccess.teamDomain,
        ACCESS_AUD: devAccess.aud,
        OWNER_EMAIL: devAccess.ownerEmail,
        ACCESS_SERVICE_CLIENT_ID: devAccess.serviceClientId,
        ACCESS_DEV_JWKS: JSON.stringify({ keys: [devAccess.publicJwk] }),
        ...x,
        ...(Option.isSome(xOrigin) ? { X_DEV_ORIGIN: xOrigin.value } : {})
      }, false)
      return { url: api.url }
    }

    if (Option.isNone(xToken) && process.env.NOOK_WITHOUT_X !== "1") {
      return yield* Effect.die("X_BEARER_TOKEN is not set; deploying would remove it (set NOOK_WITHOUT_X=1 to deploy without it)")
    }

    const appsToken = yield* Cloudflare.Access.ServiceToken("AppsToken", { name: "nook-apps", duration: "8760h" })
    const appsPolicy = yield* Cloudflare.Access.Policy("AppsPolicy", {
      name: "Nook apps service token",
      decision: "non_identity",
      include: [{ serviceToken: appsToken.serviceTokenId }]
    })
    const access = yield* Cloudflare.Access.Application("Access", {
      type: "self_hosted",
      name: "Nook",
      domain: DOMAIN,
      sessionDuration: "730h",
      allowedIdps: [GOOGLE_IDP],
      autoRedirectToIdentity: true,
      appLauncherVisible: false,
      httpOnlyCookieAttribute: true,
      policies: [ALLOW_OWNER_POLICY, appsPolicy],
      // Managed OAuth: MCP clients get a 401 pointing at Access's OAuth metadata and log in through Google.
      // MCP clients redirect to localhost/loopback, Executor to its hosted callback. The Apple apps use
      // https://<DOMAIN>/oauth/callback, which bounces to nook:// (an https redirect names the app on the
      // consent page; nook:// showed "null"); nook://oauth/callback stays for installs not yet updated.
      oauthConfiguration: {
        enabled: true,
        grant: { accessTokenLifetime: "15m", sessionDuration: "336h" },
        dynamicClientRegistration: {
          enabled: true,
          allowAnyOnLocalhost: true,
          allowAnyOnLoopback: true,
          allowedUris: ["nook://oauth/callback", `https://${DOMAIN}/oauth/callback`, "https://executor.sh/api/oauth/callback"]
        }
      }
    })
    const api = yield* worker({
      ACCESS_TEAM_DOMAIN: TEAM_DOMAIN,
      ACCESS_AUD: access.aud,
      OWNER_EMAIL,
      ACCESS_SERVICE_CLIENT_ID: appsToken.clientId,
      ...x
    }, true)
    return { url: api.url, aud: access.aud, appsClientId: appsToken.clientId }
  }),
)
