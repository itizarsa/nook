import { D1Client } from "@effect/sql-d1"
import { env } from "cloudflare:workers"
import { Layer, Redacted, Scheduler } from "effect"
import { HttpRouter, HttpServer } from "effect/http"
import type { Env } from "../alchemy.run.ts"
import { Bindings } from "./bindings.ts"
import { Auth, RestRoutes } from "./http.ts"
import { withLegacyMcp } from "./legacyMcp.ts"
import { McpRoutes } from "./mcp.ts"
import { Store } from "./Store.ts"

const bindings = env as unknown as Env

const Services = Store.layer.pipe(
  Layer.provideMerge(D1Client.layer({ db: bindings.DB })),
  Layer.merge(Layer.succeed(Bindings, Bindings.of({
    media: bindings.MEDIA,
    access: {
      teamDomain: bindings.ACCESS_TEAM_DOMAIN,
      aud: bindings.ACCESS_AUD,
      ownerEmail: bindings.OWNER_EMAIL,
      serviceClientId: bindings.ACCESS_SERVICE_CLIENT_ID,
      devJwks: bindings.ACCESS_DEV_JWKS
    },
    x: {
      token: bindings.X_BEARER_TOKEN ? Redacted.make(bindings.X_BEARER_TOKEN) : undefined,
      dailyCap: bindings.X_DAILY_CAP,
      oembedOrigin: bindings.X_DEV_ORIGIN ?? "https://publish.twitter.com",
      apiOrigin: bindings.X_DEV_ORIGIN ?? "https://api.x.com"
    }
  })))
)

// The MCP server runs as a long-lived fiber shared by requests; Workers need the sync scheduler for that.
const SyncScheduler = Layer.succeed(Scheduler.Scheduler, new Scheduler.MixedScheduler("sync"))

const App = Layer.mergeAll(RestRoutes, McpRoutes, Auth).pipe(
  Layer.provide(Services),
  Layer.provide(HttpServer.layerServices),
  Layer.provideMerge(SyncScheduler)
)

// Built once at module scope, as HttpRouter.toWebHandler requires on Workers.
const { handler } = HttpRouter.toWebHandler(App, { disableLogger: true })

// The apps' OAuth redirect: pass the code and state on to the app's own scheme, which ends the iPhone's
// sign-in sheet and reopens the Mac app. Access still guards it: the browser has just signed in there.
const oauthCallback = (request: Request) => {
  const target = `nook://oauth/callback${new URL(request.url).search}`
  const html = `<!doctype html><meta charset="utf-8"><title>Nook</title>` +
    `<body style="font:15px system-ui;text-align:center;padding-top:20vh">` +
    `<a href="${target.replaceAll("&", "&amp;").replaceAll('"', "&quot;")}">Return to Nook</a>`
  return new Response(html, { status: 302, headers: { location: target, "content-type": "text/html; charset=utf-8", "cache-control": "no-store" } })
}

const fetch = withLegacyMcp((request) =>
  new URL(request.url).pathname === "/oauth/callback" && request.method === "GET" ? Promise.resolve(oauthCallback(request)) : handler(request))

export default { fetch }
