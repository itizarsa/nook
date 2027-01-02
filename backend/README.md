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

`alchemy dev` runs everything locally (state in `.alchemy/`); it needs no Cloudflare account.  Prod deploys: see AGENTS.md.

Auth is Cloudflare Access (see [docs/api.md](../docs/api.md#auth)): the Worker accepts only a valid `Cf-Access-Jwt-Assertion`. Deployed, Access signs it; under `alchemy dev` there is no Access, so the stack binds the fixed dev key in [dev/accessKey.ts](dev/accessKey.ts) instead, and requests need a JWT signed with it (`accessJwt()` in [test/client.ts](test/client.ts)). Deploys never bind that key.

Deployed: `https://nook.arshath.me`, behind the Access app, the reusable "Allow owner" policy and the `nook-apps` service token, all in [alchemy.run.ts](alchemy.run.ts). MCP is at `/mcp` (Streamable HTTP, same auth).

### X API token

Long X posts need the paid X API ([docs/api.md](../docs/api.md)); without a token they keep their first 280 characters. Put `X_BEARER_TOKEN=…` in `backend/.env` (git-ignored) or the shell before deploying, and Alchemy binds it as a Worker secret. **Every deploy needs it**: one without the token removes it from the Worker, and prints a warning. `X_DAILY_CAP` changes the 50 paid calls allowed per UTC day, which D1 counts in `usage`.

## Tests

```sh
bun run typecheck
bun run test
```

The tests are end to end: `test/setup.ts` starts an `alchemy dev` stage in its own `.alchemy/test-*` dir, then hits the Worker over HTTP. A second stage runs without an X token, and `test/xpost.test.ts` stands in for X.

## Layout

- `src/worker.ts`: entry; wires bindings into the Effect layers.
- `src/http.ts`: REST routes and the Access auth middleware. `src/access.ts`: Access JWT verification. `src/mcp.ts`: MCP tools.
- `src/Store.ts`: D1 queries. Every write bumps one counter (`seq`), which is the `/v1/changes` cursor; links are rewritten in the same batch.
- `src/preview.ts`: link previews, and the fields an app's write can't erase. `src/xpost.ts`: X posts, through oEmbed then the X API.
- `migrations/`: D1 SQL migrations, applied by Alchemy.
