import { type ChildProcess, spawn } from "node:child_process"
import { rmSync } from "node:fs"
import type { TestProject } from "vitest/node"

export const TOKEN = "test-token"

declare module "vitest" {
  export interface ProvidedContext {
    url: string
  }
}

/** Starts `alchemy dev` in its own runtime dir and waits until the Worker answers. */
const startWorker = async (name: string, port: number) => {
  const dir = `.alchemy/test-${name}`
  rmSync(dir, { recursive: true, force: true })
  const child = spawn("node_modules/.bin/alchemy", ["dev", "--no-input", "--stage", `test_${name}`, "--env-file", "/dev/null"], {
    detached: true,
    stdio: ["ignore", "pipe", "pipe"],
    env: { ...process.env, ALCHEMY_DIR: dir, NOOK_DEV_PORT: String(port), NOOK_TOKEN: TOKEN }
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
  const main = await startWorker("main", 18787)
  project.provide("url", main.url)

  return async () => {
    stop(main.child)
  }
}
