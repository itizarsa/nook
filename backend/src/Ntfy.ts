import { Context, Effect, Layer } from "effect"
import type { Item } from "./domain.ts"

/** Posts question alerts to ntfy. A no-op when no topic is configured. */
export class Ntfy extends Context.Service<Ntfy, {
  question(item: Item): Effect.Effect<void>
}>()("nook/Ntfy") {
  static readonly layer = (options: { readonly topic: string; readonly server: string }) =>
    Layer.succeed(
      Ntfy,
      Ntfy.of({
        question: (item) =>
          options.topic === ""
            ? Effect.void
            : Effect.tryPromise(() =>
              fetch(`${options.server.replace(/\/$/, "")}/${encodeURIComponent(options.topic)}`, {
                method: "POST",
                headers: { Title: `${String(item.meta.agent ?? "Agent")} asks`, Click: `nook://item/${item.id}` },
                body: item.title
              })
            ).pipe(Effect.asVoid, Effect.catch((e) => Effect.logWarning("ntfy failed", e)))
      })
    )
}
