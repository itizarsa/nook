import { Clock, Effect, Layer, Schema } from "effect"
import { McpProtocol, McpServer, Tool, Toolkit } from "effect/ai"
import { Bindings } from "./bindings.ts"
import { Item, NotFound, Quadrant } from "./domain.ts"
import { cleanLinkItem } from "./links.ts"
import { withPreview } from "./preview.ts"
import { Store } from "./Store.ts"

const IdResult = Schema.Struct({ id: Schema.String })
const Failure = Schema.Struct({ error: Schema.String, message: Schema.String })

const Capture = Tool.make("capture", {
  description: "Capture a note, task, link or text into the owner's Inbox.",
  parameters: Schema.Struct({
    kind: Schema.Literals(["note", "task", "link", "text"]),
    title: Schema.String,
    body: Schema.optionalKey(Schema.String),
    url: Schema.optionalKey(Schema.String),
    quadrant: Schema.optionalKey(Quadrant),
    tags: Schema.optionalKey(Schema.Array(Schema.String))
  }),
  success: IdResult
})

const Search = Tool.make("search", {
  description: "Search item titles, bodies and saved post text, newest first.",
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

const Delete = Tool.make("delete", {
  description: "Delete an item (moves it to the trash, like deleting in the apps).",
  parameters: Schema.Struct({ id: Schema.String }),
  success: IdResult,
  failure: Failure
}).annotate(Tool.Destructive, true).annotate(Tool.Idempotent, true)

// Without hints every tool reads as destructive, so clients would ask before a search.
const NookTools = Toolkit.make(
  Capture.annotate(Tool.Destructive, false),
  Search.annotate(Tool.Readonly, true),
  GetItem.annotate(Tool.Readonly, true),
  ListInbox.annotate(Tool.Readonly, true),
  Delete
)

/** Creates an Inbox item for an agent capture. */
const create = Effect.fn("create")(function*(fields: Pick<Item, "kind" | "title" | "body" | "meta" | "quadrant">) {
  const store = yield* Store
  const now = yield* Clock.currentTimeMillis
  const item: Item = {
    id: crypto.randomUUID(),
    ...cleanLinkItem(fields),
    doneAt: null,
    inboxAt: now,
    createdAt: now,
    updatedAt: now,
    deletedAt: null
  }
  return (yield* store.putItem(yield* withPreview(item), { force: true })).row
})

/** Tags as stored in `meta.tags`: no `#`, trimmed, no empties or repeats. */
const cleanTags = (tags: ReadonlyArray<string>) =>
  [...new Set(tags.map((t) => t.trim().replace(/^#+/, "").trim()).filter((t) => t !== ""))]

const notFound = (e: NotFound) => Effect.fail({ error: "not_found", message: e.message })

const ToolHandlers = NookTools.toLayer(Effect.gen(function*() {
  const store = yield* Store
  const services = yield* Effect.context<Store | Bindings>()
  return NookTools.of({
    capture: ({ kind, title, body, url, quadrant, tags }) =>
      create({
        kind,
        title,
        body: body ?? "",
        meta: {
          ...(kind === "link" && url !== undefined ? { url } : {}),
          ...(tags !== undefined && cleanTags(tags).length > 0 ? { tags: cleanTags(tags) } : {})
        },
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
    list_inbox: () => Effect.map(store.inbox, (items) => ({ items })),
    delete: Effect.fn(function*({ id }) {
      const item = yield* store.getItem(id).pipe(Effect.catchTag("NotFound", notFound))
      if (item.deletedAt !== null) return { id }
      const now = yield* Clock.currentTimeMillis
      yield* store.putItem({ ...item, deletedAt: now, updatedAt: now }, { force: true })
      return { id }
    })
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
