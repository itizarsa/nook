# Nook backend

Cloudflare Worker (Effect) serving the REST API and MCP server in [docs/api.md](../docs/api.md), on D1 and R2. Infrastructure is [alchemy.run.ts](alchemy.run.ts) (Alchemy v2).

Needs Bun and Node 24+.

```sh
bun install
```

## Dev

```sh
echo 'NOOK_TOKEN=dev-token' > .env   # NTFY_TOPIC=... to try push
bun run dev                          # alchemy dev: workerd + local D1/R2 at http://localhost:1337
curl -H 'Authorization: Bearer dev-token' localhost:1337/v1/changes
```

`alchemy dev` runs everything locally (state in `.alchemy/`); it needs no Cloudflare account. Don't run `alchemy deploy` from an agent.

MCP is at `/mcp` (Streamable HTTP, same bearer token).

## Tests

```sh
bun run typecheck
bun run test
```

The tests are end to end: `test/setup.ts` starts two `alchemy dev` stages (one with `NTFY_TOPIC` set, one without) in their own `.alchemy/test-*` dirs, plus a local server that captures ntfy posts, then hits the Workers over HTTP.

## Layout

- `src/worker.ts`: entry; wires bindings into the Effect layers.
- `src/http.ts`: REST routes and bearer auth. `src/mcp.ts`: MCP tools.
- `src/Store.ts`: D1 queries. Every write bumps one counter (`seq`), which is the `/v1/changes` cursor; links are rewritten in the same batch.
- `migrations/`: D1 SQL migrations, applied by Alchemy.
