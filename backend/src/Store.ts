import { D1Client } from "@effect/sql-d1"
import { Context, Effect, Layer } from "effect"
import type { Block, Item, Link } from "./domain.ts"
import { mentionedIds, NotFound } from "./domain.ts"

type Row = Record<string, unknown>

export type PutResult<A> = { readonly _tag: "Stored"; readonly row: A } | { readonly _tag: "Conflict"; readonly row: A }

const toItem = (r: Row): Item => ({
  id: r.id as string,
  kind: r.kind as Item["kind"],
  title: r.title as string,
  body: r.body as string,
  meta: JSON.parse(r.meta as string),
  quadrant: (r.quadrant as Item["quadrant"]) ?? null,
  doneAt: (r.doneAt as number | null) ?? null,
  inboxAt: (r.inboxAt as number | null) ?? null,
  createdAt: r.createdAt as number,
  updatedAt: r.updatedAt as number,
  deletedAt: (r.deletedAt as number | null) ?? null
})

const toBlock = (r: Row): Block => ({
  id: r.id as string,
  date: r.date as string,
  startMin: r.startMin as number,
  endMin: r.endMin as number,
  itemId: (r.itemId as string | null) ?? null,
  title: r.title as string,
  updatedAt: r.updatedAt as number,
  deletedAt: (r.deletedAt as number | null) ?? null
})

const toLink = (r: Row): Link => ({ fromId: r.fromId as string, toId: r.toId as string, createdAt: r.createdAt as number })

const itemCols = "id, kind, title, body, meta, quadrant, doneAt, inboxAt, createdAt, updatedAt, deletedAt"

export class Store extends Context.Service<Store, {
  /** Last write wins on `updatedAt`; `force` skips the check for server-side edits. */
  putItem(item: Item, options?: { readonly force?: boolean }): Effect.Effect<PutResult<Item>>
  putBlock(block: Block): Effect.Effect<PutResult<Block>>
  getItem(id: string): Effect.Effect<Item, NotFound>
  backlinks(id: string): Effect.Effect<ReadonlyArray<{ id: string; title: string }>>
  changes(since: number): Effect.Effect<{ items: Array<Item>; blocks: Array<Block>; links: Array<Link>; cursor: number }>
  search(query: string): Effect.Effect<Array<Item>>
  inbox: Effect.Effect<Array<Item>>
  /** Counts one use of a paid `metric` on `day`, unless that would pass `cap`. False means don't spend. */
  reserve(metric: string, day: string, cap: number): Effect.Effect<boolean>
}>()("nook/Store") {
  static readonly layer = Layer.effect(
    Store,
    Effect.gen(function*() {
      const sql = yield* D1Client.D1Client

      const putItem = Effect.fn("Store.putItem")(function*(item: Item, options?: { readonly force?: boolean }) {
        const guard = options?.force ? sql`1 = 1` : sql`excluded.updatedAt >= items.updatedAt`
        // Links are rewritten only when this batch's upsert won, which is when the row carries the new seq.
        const won = sql`(SELECT seq FROM items WHERE id = ${item.id}) = (SELECT n FROM seq)`
        const toIds = item.deletedAt === null ? mentionedIds(item.body) : []
        const [, upserted] = yield* sql.batch([
          sql`UPDATE seq SET n = n + 1`,
          sql`INSERT INTO items (${sql.literal(itemCols)}, seq)
            VALUES (${item.id}, ${item.kind}, ${item.title}, ${item.body}, ${JSON.stringify(item.meta)},
              ${item.quadrant}, ${item.doneAt}, ${item.inboxAt}, ${item.createdAt}, ${item.updatedAt},
              ${item.deletedAt}, (SELECT n FROM seq))
            ON CONFLICT (id) DO UPDATE SET kind = excluded.kind, title = excluded.title, body = excluded.body,
              meta = excluded.meta, quadrant = excluded.quadrant, doneAt = excluded.doneAt, inboxAt = excluded.inboxAt,
              createdAt = excluded.createdAt, updatedAt = excluded.updatedAt, deletedAt = excluded.deletedAt,
              seq = excluded.seq
            WHERE ${guard}
            RETURNING ${sql.literal(itemCols)}`,
          toIds.length === 0
            ? sql`DELETE FROM links WHERE fromId = ${item.id} AND ${won}`
            : sql`DELETE FROM links WHERE fromId = ${item.id} AND toId NOT IN ${sql.in(toIds)} AND ${won}`,
          ...toIds.map((toId) =>
            sql`INSERT OR IGNORE INTO links (fromId, toId, createdAt)
              SELECT ${item.id}, ${toId}, ${item.updatedAt} WHERE ${won}`
          )
        ]).pipe(Effect.orDie)
        if (upserted.length > 0) return { _tag: "Stored" as const, row: toItem(upserted[0] as Row) }
        const stored = yield* sql`SELECT ${sql.literal(itemCols)} FROM items WHERE id = ${item.id}`.pipe(Effect.orDie)
        return { _tag: "Conflict" as const, row: toItem(stored[0] as Row) }
      })

      const putBlock = Effect.fn("Store.putBlock")(function*(block: Block) {
        const [, upserted] = yield* sql.batch([
          sql`UPDATE seq SET n = n + 1`,
          sql`INSERT INTO blocks (id, date, startMin, endMin, itemId, title, updatedAt, deletedAt, seq)
            VALUES (${block.id}, ${block.date}, ${block.startMin}, ${block.endMin}, ${block.itemId}, ${block.title},
              ${block.updatedAt}, ${block.deletedAt}, (SELECT n FROM seq))
            ON CONFLICT (id) DO UPDATE SET date = excluded.date, startMin = excluded.startMin,
              endMin = excluded.endMin, itemId = excluded.itemId, title = excluded.title,
              updatedAt = excluded.updatedAt, deletedAt = excluded.deletedAt, seq = excluded.seq
            WHERE excluded.updatedAt >= blocks.updatedAt
            RETURNING *`
        ]).pipe(Effect.orDie)
        if (upserted.length > 0) return { _tag: "Stored" as const, row: toBlock(upserted[0] as Row) }
        const stored = yield* sql`SELECT * FROM blocks WHERE id = ${block.id}`.pipe(Effect.orDie)
        return { _tag: "Conflict" as const, row: toBlock(stored[0] as Row) }
      })

      const getItem = Effect.fn("Store.getItem")(function*(id: string) {
        const rows = yield* sql`SELECT ${sql.literal(itemCols)} FROM items WHERE id = ${id}`.pipe(Effect.orDie)
        if (rows.length === 0) return yield* new NotFound({ message: `item ${id} not found` })
        return toItem(rows[0] as Row)
      })

      const backlinks = (id: string) =>
        sql<{ id: string; title: string }>`SELECT items.id, items.title FROM links
          JOIN items ON items.id = links.fromId
          WHERE links.toId = ${id} AND items.deletedAt IS NULL
          ORDER BY links.createdAt DESC`.pipe(Effect.orDie)

      const changes = Effect.fn("Store.changes")(function*(since: number) {
        const [items, blocks] = yield* sql.batch([
          sql`SELECT ${sql.literal(itemCols)}, seq FROM items WHERE seq > ${since} ORDER BY seq`,
          sql`SELECT * FROM blocks WHERE seq > ${since} ORDER BY seq`
        ]).pipe(Effect.orDie)
        // A changed item's links come back as its full current set, so clients replace them.
        const links = since === 0
          ? yield* sql`SELECT * FROM links`.pipe(Effect.orDie)
          : yield* sql`SELECT links.* FROM links JOIN items ON items.id = links.fromId WHERE items.seq > ${since}`
            .pipe(Effect.orDie)
        const cursor = Math.max(since, ...[...items, ...blocks].map((r) => (r as Row).seq as number))
        return {
          items: items.map((r) => toItem(r as Row)),
          blocks: blocks.map((r) => toBlock(r as Row)),
          links: links.map((r) => toLink(r as Row)),
          cursor
        }
      })

      const search = Effect.fn("Store.search")(function*(query: string) {
        const pattern = `%${query.replace(/[\\%_]/g, (c) => `\\${c}`)}%`
        const rows = yield* sql`SELECT ${sql.literal(itemCols)} FROM items
          WHERE deletedAt IS NULL AND (title LIKE ${pattern} ESCAPE '\\' OR body LIKE ${pattern} ESCAPE '\\'
            OR json_extract(meta, '$.text') LIKE ${pattern} ESCAPE '\\')
          ORDER BY createdAt DESC LIMIT 50`.pipe(Effect.orDie)
        return rows.map((r) => toItem(r as Row))
      })

      const inbox = sql`SELECT ${sql.literal(itemCols)} FROM items
        WHERE inboxAt IS NOT NULL AND deletedAt IS NULL ORDER BY inboxAt DESC`.pipe(
        Effect.map((rows) => rows.map((r) => toItem(r as Row))),
        Effect.orDie
      )

      // One statement, so calls at the same moment can't both take the last one.
      const reserve = Effect.fn("Store.reserve")(function*(metric: string, day: string, cap: number) {
        const rows = yield* sql`INSERT INTO usage (day, metric, n) SELECT ${day}, ${metric}, 1 WHERE ${cap} > 0
          ON CONFLICT (day, metric) DO UPDATE SET n = n + 1 WHERE n < ${cap}
          RETURNING n`.pipe(Effect.orDie)
        return rows.length > 0
      })

      return Store.of({ putItem, putBlock, getItem, backlinks, changes, search, inbox, reserve })
    })
  )
}
