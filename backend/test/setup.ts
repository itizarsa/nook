import { type ChildProcess, spawn } from "node:child_process"
import { rmSync } from "node:fs"
import { createServer } from "node:http"
import type { AddressInfo } from "node:net"
import type { TestProject } from "vitest/node"

export const TOKEN = "test-token"

declare module "vitest" {
  export interface ProvidedContext {
    url: string
    quietUrl: string
    ntfyUrl: string
  }
}

/** Starts `alchemy dev` in its own runtime dir and waits until the Worker answers. */
const startWorker = async (name: string, port: number, env: Record<string, string>) => {
  const dir = `.alchemy/test-${name}`
  rmSync(dir, { recursive: true, force: true })
  const child = spawn("node_modules/.bin/alchemy", ["dev", "--no-input", "--stage", `test_${name}`, "--env-file", "/dev/null"], {
    detached: true,
    stdio: ["ignore", "pipe", "pipe"],
    env: { ...process.env, ALCHEMY_DIR: dir, NOOK_DEV_PORT: String(port), NOOK_TOKEN: TOKEN, ...env }
  })
  let log = ""
  child.stdout!.on("data", (d) => (log += d))
  child.stderr!.on("data", (d) => (log += d))
  const url = `http://localhost:${port}`
  for (let i = 0; i < 240; i++) {
    if (child.exitCode !== null) break
    const status = await fetch(`${url}/v1/changes`).then((r) => r.status, () => 0)
    if (status === 401) return { url, child }
    await new Promise((r) => setTimeout(r, 500))
  }
  stop(child)
  throw new Error(`alchemy dev (${name}) did not start:\n${log}`)
}

const stop = (child: ChildProcess) => {
  try {
    process.kill(-child.pid!, "SIGTERM")
  } catch {}
}

export default async function setup(project: TestProject) {
  // Captures ntfy posts; tests read them back from GET /requests.
  const posts: Array<{ path: string; headers: Record<string, unknown>; body: string }> = []
  const ntfy = createServer((req, res) => {
    if (req.method === "GET") return res.end(JSON.stringify(posts))
    let body = ""
    req.on("data", (d) => (body += d))
    req.on("end", () => {
      posts.push({ path: req.url ?? "", headers: req.headers, body })
      res.end("{}")
    })
  })
  await new Promise<void>((r) => ntfy.listen(0, "127.0.0.1", r))
  const ntfyUrl = `http://127.0.0.1:${(ntfy.address() as AddressInfo).port}`

  const [main, quiet] = await Promise.all([
    startWorker("main", 18787, { NTFY_TOPIC: "nook-test", NTFY_URL: ntfyUrl }),
    startWorker("quiet", 18788, { NTFY_URL: ntfyUrl })
  ])
  project.provide("url", main.url)
  project.provide("quietUrl", quiet.url)
  project.provide("ntfyUrl", ntfyUrl)

  return async () => {
    stop(main.child)
    stop(quiet.child)
    ntfy.close()
  }
}
