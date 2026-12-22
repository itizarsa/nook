import { Clock, Effect } from "effect"
import { BadRequest, type Item, NotFound } from "./domain.ts"
import { Ntfy } from "./Ntfy.ts"
import { Store } from "./Store.ts"

/** Creates an Inbox item (agent captures and questions). */
export const create = Effect.fn("create")(function*(fields: Pick<Item, "kind" | "title" | "body" | "meta" | "quadrant">) {
  const store = yield* Store
  const now = yield* Clock.currentTimeMillis
  const item: Item = {
    id: crypto.randomUUID(),
    ...fields,
    doneAt: null,
    inboxAt: now,
    createdAt: now,
    updatedAt: now,
    deletedAt: null
  }
  return (yield* store.putItem(item, { force: true })).row
})

export const ask = Effect.fn("ask")(function*(input: {
  readonly question: string
  readonly choices: ReadonlyArray<string>
  readonly recommended?: number | undefined
  readonly context?: string | undefined
  readonly agent: string
}) {
  const item = yield* create({
    kind: "question",
    title: input.question,
    body: input.context ?? "",
    quadrant: null,
    meta: {
      agent: input.agent,
      choices: input.choices,
      recommended: input.recommended ?? 0,
      ...(input.context === undefined ? {} : { context: input.context })
    }
  })
  yield* (yield* Ntfy).question(item)
  return item
})

export const answer = Effect.fn("answer")(function*(id: string, input: { readonly choice?: number; readonly text?: string }) {
  const store = yield* Store
  const item = yield* store.getItem(id)
  if (item.kind !== "question" || item.deletedAt !== null) {
    return yield* new NotFound({ message: `question ${id} not found` })
  }
  const choices = (item.meta.choices ?? []) as ReadonlyArray<string>
  if (input.choice === undefined && input.text === undefined) {
    return yield* new BadRequest({ message: "give a choice or text" })
  }
  if (input.choice !== undefined && (input.choice < 0 || input.choice >= choices.length)) {
    return yield* new BadRequest({ message: `choice must be between 0 and ${choices.length - 1}` })
  }
  const now = yield* Clock.currentTimeMillis
  const updated: Item = {
    ...item,
    meta: { ...item.meta, answer: { ...input, at: now } },
    updatedAt: Math.max(now, item.updatedAt + 1)
  }
  return (yield* store.putItem(updated, { force: true })).row
})
