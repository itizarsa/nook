import { D1Client } from "@effect/sql-d1"
import { env } from "cloudflare:workers"
import { Layer, Scheduler } from "effect"
import { HttpRouter, HttpServer } from "effect/http"
import type { Env } from "../alchemy.run.ts"
import { Auth, Bindings, RestRoutes } from "./http.ts"
import { McpRoutes } from "./mcp.ts"
import { Ntfy } from "./Ntfy.ts"
import { Store } from "./Store.ts"

const bindings = env as unknown as Env

const Services = Store.layer.pipe(
  Layer.provideMerge(D1Client.layer({ db: bindings.DB })),
  Layer.merge(Ntfy.layer({ topic: bindings.NTFY_TOPIC ?? "", server: bindings.NTFY_URL ?? "https://ntfy.sh" })),
  Layer.merge(Layer.succeed(Bindings, Bindings.of({ token: bindings.NOOK_TOKEN, media: bindings.MEDIA })))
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

export default { fetch: (request: Request) => handler(request) }
