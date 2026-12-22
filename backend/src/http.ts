import type { R2Bucket } from "@cloudflare/workers-types"
import { Context, Effect, Layer, Schema } from "effect"
import { HttpRouter, HttpServerRequest, HttpServerResponse } from "effect/http"
import { Answer, BadRequest, Block, Item, NotFound } from "./domain.ts"
import { answer } from "./questions.ts"
import { Store } from "./Store.ts"

/** Worker bindings the HTTP layer reads directly. */
export class Bindings extends Context.Service<Bindings, {
  readonly token: string
  readonly media: R2Bucket
}>()("nook/Bindings") {}

const error = (status: number, code: string, message: string) =>
  HttpServerResponse.jsonUnsafe({ error: code, message }, { status })

const unauthorized = error(401, "unauthorized", "missing or wrong bearer token")

const tokensMatch = (given: string, expected: string) => {
  const a = new TextEncoder().encode(given)
  const b = new TextEncoder().encode(expected)
  return expected !== "" && a.byteLength === b.byteLength && crypto.subtle.timingSafeEqual(a, b)
}

/** Bearer auth on every route (`/v1/*` and `/mcp`). */
export const Auth = HttpRouter.middleware(
  Effect.gen(function*() {
    const { token } = yield* Bindings
    return (httpEffect) =>
      Effect.gen(function*() {
        const request = yield* HttpServerRequest.HttpServerRequest
        const header = request.headers["authorization"] ?? ""
        return tokensMatch(header, `Bearer ${token}`) ? yield* httpEffect : unauthorized
      })
  }),
  { global: true }
)

/** Maps domain and decode errors to the contract's `{ error, message }` bodies. */
const handleErrors = <E, R>(effect: Effect.Effect<HttpServerResponse.HttpServerResponse, E, R>) =>
  effect.pipe(
    Effect.catch((e: unknown) => {
      if (e instanceof NotFound) return Effect.succeed(error(404, "not_found", e.message))
      if (e instanceof BadRequest) return Effect.succeed(error(400, "bad_request", e.message))
      if (Schema.isSchemaError(e)) return Effect.succeed(error(400, "bad_request", e.message))
      return Effect.die(e)
    })
  )

const pathId = Effect.map(HttpRouter.params, (p) => p.id ?? "")

const decodeBody = <A>(schema: Schema.ConstraintDecoder<A, never>) =>
  HttpServerRequest.schemaBodyJson(schema).pipe(
    Effect.catchTag("HttpServerError", (e) => new BadRequest({ message: e.message }))
  )

const sameId = (bodyId: string, id: string) =>
  bodyId === id ? Effect.void : new BadRequest({ message: "body id does not match the path" })

const putResult = <A>(result: { readonly _tag: "Stored" | "Conflict"; readonly row: A }) =>
  HttpServerResponse.jsonUnsafe(result.row, { status: result._tag === "Stored" ? 200 : 409 })

/** Routes, with Store and Bindings captured once when the layer is built. */
export const RestRoutes = Layer.unwrap(Effect.gen(function*() {
  const services = yield* Effect.context<Store | Bindings>()
  const handle = <E, R extends Store | Bindings | HttpRouter.Provided>(
    effect: Effect.Effect<HttpServerResponse.HttpServerResponse, E, R>
  ) => handleErrors(effect).pipe(Effect.provide(services))

  const Changes = HttpRouter.add(
    "GET",
    "/v1/changes",
    handle(Effect.gen(function*() {
      const params = yield* HttpServerRequest.ParsedSearchParams
      const raw = params.since
      const since = typeof raw === "string" && raw !== "" ? Number(raw) : 0
      if (!Number.isSafeInteger(since) || since < 0) return yield* new BadRequest({ message: "bad cursor" })
      const changes = yield* (yield* Store).changes(since)
      return HttpServerResponse.jsonUnsafe({ ...changes, cursor: String(changes.cursor) })
    }))
  )

  const PutItem = HttpRouter.add(
    "PUT",
    "/v1/items/:id",
    handle(Effect.gen(function*() {
      const item = yield* decodeBody(Item)
      yield* sameId(item.id, yield* pathId)
      return putResult(yield* (yield* Store).putItem(item))
    }))
  )

  const PutBlock = HttpRouter.add(
    "PUT",
    "/v1/blocks/:id",
    handle(Effect.gen(function*() {
      const block = yield* decodeBody(Block)
      yield* sameId(block.id, yield* pathId)
      return putResult(yield* (yield* Store).putBlock(block))
    }))
  )

  const Search = HttpRouter.add(
    "GET",
    "/v1/search",
    handle(Effect.gen(function*() {
      const params = yield* HttpServerRequest.ParsedSearchParams
      const q = typeof params.q === "string" ? params.q.trim() : ""
      if (q === "") return yield* new BadRequest({ message: "q is required" })
      return HttpServerResponse.jsonUnsafe({ items: yield* (yield* Store).search(q) })
    }))
  )

  const UploadMedia = HttpRouter.add(
    "POST",
    "/v1/media",
    handle(Effect.gen(function*() {
      const request = yield* HttpServerRequest.HttpServerRequest
      const mime = request.headers["content-type"] ?? ""
      if (mime === "") return yield* new BadRequest({ message: "Content-Type is required" })
      const bytes = yield* request.arrayBuffer.pipe(Effect.orDie)
      const mediaKey = crypto.randomUUID()
      const { media } = yield* Bindings
      yield* Effect.promise(() => media.put(mediaKey, bytes, { httpMetadata: { contentType: mime } }))
      return HttpServerResponse.jsonUnsafe({ mediaKey, bytes: bytes.byteLength, mime })
    }))
  )

  const GetMedia = HttpRouter.add(
    "GET",
    "/v1/media/:id",
    handle(Effect.gen(function*() {
      const key = yield* pathId
      const { media } = yield* Bindings
      const object = yield* Effect.promise(() => media.get(key))
      if (object === null) return yield* new NotFound({ message: `media ${key} not found` })
      const bytes = new Uint8Array(yield* Effect.promise(() => object.arrayBuffer()))
      return HttpServerResponse.uint8Array(bytes, {
        contentType: object.httpMetadata?.contentType ?? "application/octet-stream"
      })
    }))
  )

  const AnswerQuestion = HttpRouter.add(
    "POST",
    "/v1/questions/:id/answer",
    handle(Effect.gen(function*() {
      const input = yield* decodeBody(Answer)
      return HttpServerResponse.jsonUnsafe(yield* answer(yield* pathId, input))
    }))
  )

  return Layer.mergeAll(Changes, PutItem, PutBlock, Search, UploadMedia, GetMedia, AnswerQuestion)
}))
