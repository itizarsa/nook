import type { R2Bucket } from "@cloudflare/workers-types"
import { Context, type Redacted } from "effect"
import type { AccessConfig } from "./access.ts"

export interface XConfig {
  /** X API bearer token. Without one, posts that oEmbed cuts off stay cut. */
  readonly token: Redacted.Redacted<string> | undefined
  /** Paid API calls allowed per UTC day. */
  readonly dailyCap: number
  readonly oembedOrigin: string
  readonly apiOrigin: string
}

/** Worker bindings the routes read directly. */
export class Bindings extends Context.Service<Bindings, {
  readonly access: AccessConfig
  readonly media: R2Bucket
  readonly x: XConfig
}>()("nook/Bindings") {}
