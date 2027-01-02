import { Effect, Layer, Schema } from "effect"
import { HttpRouter, HttpServerRequest, HttpServerResponse } from "effect/http"
import { verifyAccessJwt } from "./access.ts"
import { Bindings } from "./bindings.ts"
import { BadRequest, Block, Item, NotFound } from "./domain.ts"
import { cleanLinkItem } from "./links.ts"
import { keepServerFields, withPreview } from "./preview.ts"
import { Store } from "./Store.ts"

const error = (status: number, code: string, message: string) =>
  HttpServerResponse.jsonUnsafe({ error: code, message }, { status })

const unauthorized = error(401, "unauthorized", "missing or invalid Cloudflare Access token")

/** Cloudflare Access JWT check on every route (`/v1/*` and `/mcp`). */
export const Auth = HttpRouter.middleware(
  Effect.gen(function*() {
    const { access } = yield* Bindings
    return (httpEffect) =>
      Effect.gen(function*() {
        const request = yield* HttpServerRequest.HttpServerRequest
        const jwt = request.headers["cf-access-jwt-assertion"] ?? ""
        if (jwt === "") return unauthorized
        const identity = yield* Effect.tryPromise(() => verifyAccessJwt(jwt, access)).pipe(Effect.orDie)
        return identity === undefined ? unauthorized : yield* httpEffect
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
      const store = yield* Store
      const stored = yield* store.getItem(item.id).pipe(Effect.catchTag("NotFound", () => Effect.succeed(undefined)))
      // An outdated write loses to the stored row, so don't fetch (or pay) for it.
      if (stored !== undefined && item.updatedAt < stored.updatedAt) return putResult(yield* store.putItem(item))
      // Only a link the server hasn't seen is cleaned; stored links are never rewritten.
      const merged = stored === undefined ? cleanLinkItem(item) : keepServerFields(item, stored)
      return putResult(yield* store.putItem(yield* withPreview(merged)))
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

  return Layer.mergeAll(Changes, PutItem, PutBlock, Search, UploadMedia, GetMedia)
}))
