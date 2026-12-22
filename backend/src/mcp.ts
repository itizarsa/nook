import { Effect, Layer, Schema } from "effect"
import { McpProtocol, McpServer, Tool, Toolkit } from "effect/ai"
import { Item, NotFound, Quadrant } from "./domain.ts"
import { Ntfy } from "./Ntfy.ts"
import { ask, create } from "./questions.ts"
import { Store } from "./Store.ts"

const IdResult = Schema.Struct({ id: Schema.String })
const Failure = Schema.Struct({ error: Schema.String, message: Schema.String })

const Ask = Tool.make("ask", {
  description: "Ask the owner a question. It lands in their Nook Inbox; call wait_for_answer with the returned id.",
  parameters: Schema.Struct({
    question: Schema.String,
    choices: Schema.Array(Schema.String),
    recommended: Schema.optionalKey(Schema.Int),
    context: Schema.optionalKey(Schema.String),
    agent: Schema.String
  }),
  success: IdResult
})

const WaitForAnswer = Tool.make("wait_for_answer", {
  description: "Wait up to timeoutSec (default 30, max 50) for the owner's answer. Call again while status is waiting.",
  parameters: Schema.Struct({ id: Schema.String, timeoutSec: Schema.optionalKey(Schema.Number) }),
  success: Schema.Union([
    Schema.Struct({ status: Schema.Literal("answered"), answer: Schema.Unknown }),
    Schema.Struct({ status: Schema.Literal("waiting") })
  ]),
  failure: Failure
})

const Capture = Tool.make("capture", {
  description: "Capture a note, task, link or text into the owner's Inbox.",
  parameters: Schema.Struct({
    kind: Schema.Literals(["note", "task", "link", "text"]),
    title: Schema.String,
    body: Schema.optionalKey(Schema.String),
    url: Schema.optionalKey(Schema.String),
    quadrant: Schema.optionalKey(Quadrant)
  }),
  success: IdResult
})

const Search = Tool.make("search", {
  description: "Search item titles and bodies, newest first.",
  parameters: Schema.Struct({ query: Schema.String }),
  success: Schema.Struct({
    items: Schema.Array(Schema.Struct({ id: Schema.String, kind: Schema.String, title: Schema.String }))
  })
})

const GetItem = Tool.make("get_item", {
  description: "Get an item with its backlinks.",
  parameters: Schema.Struct({ id: Schema.String }),
  success: Schema.Struct({
    ...Item.fields,
    backlinks: Schema.Array(Schema.Struct({ id: Schema.String, title: Schema.String }))
  }),
  failure: Failure
})

const ListInbox = Tool.make("list_inbox", {
  description: "List the items in the Inbox, newest first.",
  success: Schema.Struct({ items: Schema.Array(Item) })
})

const NookTools = Toolkit.make(Ask, WaitForAnswer, Capture, Search, GetItem, ListInbox)

const notFound = (e: NotFound) => Effect.fail({ error: "not_found", message: e.message })

const ToolHandlers = NookTools.toLayer(Effect.gen(function*() {
  const store = yield* Store
  const services = yield* Effect.context<Store | Ntfy>()
  return NookTools.of({
    ask: (input) => ask(input).pipe(Effect.map((item) => ({ id: item.id })), Effect.provide(services)),
    wait_for_answer: Effect.fn(function*({ id, timeoutSec }) {
      const deadline = Date.now() + Math.min(Math.max(timeoutSec ?? 30, 0), 50) * 1000
      while (true) {
        const item = yield* store.getItem(id).pipe(Effect.catchTag("NotFound", notFound))
        const answer = item.meta.answer
        if (answer !== undefined) return { status: "answered" as const, answer }
        if (Date.now() + 1000 > deadline) return { status: "waiting" as const }
        yield* Effect.sleep("1 second")
      }
    }),
    capture: ({ kind, title, body, url, quadrant }) =>
      create({
        kind,
        title,
        body: body ?? "",
        meta: kind === "link" && url !== undefined ? { url } : {},
        quadrant: kind === "task" ? quadrant ?? null : null
      }).pipe(Effect.map((item) => ({ id: item.id })), Effect.provide(services)),
    search: ({ query }) =>
      Effect.map(store.search(query), (items) => ({
        items: items.map(({ id, kind, title }) => ({ id, kind, title }))
      })),
    get_item: Effect.fn(function*({ id }) {
      const item = yield* store.getItem(id).pipe(Effect.catchTag("NotFound", notFound))
      return { ...item, backlinks: [...(yield* store.backlinks(id))] }
    }),
    list_inbox: () => Effect.map(store.inbox, (items) => ({ items }))
  })
}))

// Request-scoped and sessionless: Workers spread requests across isolates, so in-memory
// sessions (pre-2026-07-28 protocols) would be forgotten between calls.
export const McpRoutes = McpServer.layerHttpRequestScoped({
  name: "nook",
  version: "0.1.0",
  path: "/mcp",
  protocols: [McpProtocol.v2026_07_28],
  registrations: McpServer.toolkit(NookTools).pipe(Layer.provide(ToolHandlers))
})
