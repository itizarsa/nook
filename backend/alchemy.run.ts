import * as Cloudflare from "@alchemy.run/cloudflare"
import * as Alchemy from "alchemy"
import * as State from "alchemy/State"
import * as Config from "effect/Config"
import * as Effect from "effect/Effect"
import * as Redacted from "effect/Redacted"

export const Db = Cloudflare.D1.Database("Db", { migrations: "./migrations" })
export const Media = Cloudflare.R2.Bucket("Media")

export const Api = Cloudflare.Worker("Api", {
  main: "./src/worker.ts",
  compatibility: { flags: ["nodejs_compat"], date: "2026-11-20" },
  dev: { port: Number(process.env.NOOK_DEV_PORT ?? 1337) },
  env: {
    DB: Db,
    MEDIA: Media,
    NOOK_TOKEN: Config.Redacted("NOOK_TOKEN"),
    // Optional: an empty topic turns ntfy push off.
    NTFY_TOPIC: Config.Redacted("NTFY_TOPIC").pipe(Config.withDefault(Redacted.make(""))),
    // ntfy server; tests point it at a local capture server.
    NTFY_URL: Config.String("NTFY_URL").pipe(Config.withDefault("https://ntfy.sh")),
  },
})

export type Env = Cloudflare.InferEnv<typeof Api>

export default Alchemy.Stack(
  "nook",
  { providers: Cloudflare.providers(), state: State.localState() },
  Effect.gen(function* () {
    const api = yield* Api
    return { url: api.url }
  }),
)
