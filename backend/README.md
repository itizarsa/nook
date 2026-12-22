# Nook backend

Cloudflare Worker (Effect) serving the REST API and MCP server in [docs/api.md](../docs/api.md), on D1 and R2. Infrastructure is [alchemy.run.ts](alchemy.run.ts) (Alchemy v2).

Needs Bun and Node 24+.

```sh
bun install
```

## Dev

```sh
bun run dev                          # alchemy dev: workerd + local D1/R2 at http://localhost:1337
```

`alchemy dev` runs everything locally (state in `.alchemy/`); it needs no Cloudflare account. Don't run `alchemy deploy` from an agent.

Auth is Cloudflare Access (see [docs/api.md](../docs/api.md#auth)): the Worker accepts only a valid `Cf-Access-Jwt-Assertion`. Deployed, Access signs it; under `alchemy dev` there is no Access, so the stack binds the fixed dev key in [dev/accessKey.ts](dev/accessKey.ts) instead, and requests need a JWT signed with it (`accessJwt()` in [test/client.ts](test/client.ts)). Deploys never bind that key.

Deployed: `https://nook.arshath.me`, behind the Access app, the reusable "Allow owner" policy and the `nook-apps` service token, all in [alchemy.run.ts](alchemy.run.ts). MCP is at `/mcp` (Streamable HTTP, same auth).

## Tests

```sh
bun run typecheck
bun run test
```

The tests are end to end: `test/setup.ts` starts an `alchemy dev` stage in its own `.alchemy/test-*` dir, then hits the Worker over HTTP.

## Layout

- `src/worker.ts`: entry; wires bindings into the Effect layers.
- `src/http.ts`: REST routes and the Access auth middleware. `src/access.ts`: Access JWT verification. `src/mcp.ts`: MCP tools.
- `src/Store.ts`: D1 queries. Every write bumps one counter (`seq`), which is the `/v1/changes` cursor; links are rewritten in the same batch.
- `migrations/`: D1 SQL migrations, applied by Alchemy.
