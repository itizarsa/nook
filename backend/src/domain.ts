import { Schema } from "effect"

export const Id = Schema.String.check(Schema.isUUID(4))
const Millis = Schema.Int
const Meta = Schema.Record(Schema.String, Schema.Unknown)

export const Kind = Schema.Literals(["note", "task", "link", "image", "video", "text", "question"])
export const Quadrant = Schema.Literals(["do", "plan", "delegate", "drop"])

export const Item = Schema.Struct({
  id: Id,
  kind: Kind,
  title: Schema.String,
  body: Schema.String,
  meta: Meta,
  quadrant: Schema.NullOr(Quadrant),
  doneAt: Schema.NullOr(Millis),
  inboxAt: Schema.NullOr(Millis),
  createdAt: Millis,
  updatedAt: Millis,
  deletedAt: Schema.NullOr(Millis)
})
export type Item = typeof Item.Type

export const Block = Schema.Struct({
  id: Id,
  date: Schema.String.check(Schema.isPattern(/^\d{4}-\d{2}-\d{2}$/)),
  startMin: Schema.Int,
  endMin: Schema.Int,
  itemId: Schema.NullOr(Id),
  title: Schema.String,
  updatedAt: Millis,
  deletedAt: Schema.NullOr(Millis)
})
export type Block = typeof Block.Type

export interface Link {
  readonly fromId: string
  readonly toId: string
  readonly createdAt: number
}

export const Answer = Schema.Struct({
  choice: Schema.optionalKey(Schema.Int),
  text: Schema.optionalKey(Schema.String)
})

const mention = /@\[[^\]]*\]\(nook:\/\/item\/([0-9a-f-]{36})\)/g

/** Ids mentioned as `@[title](nook://item/<id>)` in a body, deduplicated. */
export const mentionedIds = (body: string): Array<string> =>
  [...new Set(Array.from(body.matchAll(mention), (m) => m[1]!))]

export class NotFound extends Schema.TaggedError<NotFound>()("NotFound", {
  message: Schema.String
}) {}

export class BadRequest extends Schema.TaggedError<BadRequest>()("BadRequest", {
  message: Schema.String
}) {}
