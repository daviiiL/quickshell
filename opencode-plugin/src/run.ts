import { execFile } from "node:child_process"
import { existsSync, readdirSync, statSync } from "node:fs"
import path from "node:path"

export interface RunResult {
  readonly code: number
  readonly stdout: string
  readonly stderr: string
}

export interface RunOptions {
  readonly signal?: AbortSignal
  readonly timeoutMs?: number
  readonly killGraceMs?: number
  readonly label?: string
}

export type Run = (file: string, args: readonly string[], options?: RunOptions) => Promise<RunResult>

export const DEFAULT_TIMEOUT_MS = 5000
export const KILL_GRACE_MS = 1000

type Env = Record<string, string | undefined>

interface Child {
  kill(signal: NodeJS.Signals): boolean
  unref(): void
  readonly stdout?: { destroy(): unknown } | null
  readonly stderr?: { destroy(): unknown } | null
}

type Start = (
  file: string,
  args: string[],
  options: { maxBuffer: number; encoding: "utf8"; env: Env },
  done: (error: Error | null, stdout: string, stderr: string) => void,
) => Child

export function niriEnv(env: Env = process.env): Env {
  try {
    if (env.NIRI_SOCKET && existsSync(env.NIRI_SOCKET)) return env
    const dir = env.XDG_RUNTIME_DIR
    if (!dir) return env
    const newest = readdirSync(dir)
      .filter((name) => /^niri\..*\.sock$/.test(name))
      .map((name) => path.join(dir, name))
      .sort((a, b) => statSync(b).mtimeMs - statSync(a).mtimeMs)[0]
    return newest ? { ...env, NIRI_SOCKET: newest } : env
  } catch {
    return env
  }
}

export const createRun = (start: Start = execFile as Start): Run => (file, args, options = {}) =>
  new Promise((resolve, reject) => {
    const timeoutMs = options.timeoutMs ?? DEFAULT_TIMEOUT_MS
    const label = options.label ?? file
    let settled = false
    let stopped: Error | undefined
    let killer: NodeJS.Timeout | undefined

    const settle = (complete: () => void) => {
      if (settled) return
      settled = true
      clearTimeout(timer)
      clearTimeout(killer)
      options.signal?.removeEventListener("abort", cancel)
      complete()
    }

    const child = start(
      file,
      [...args],
      { maxBuffer: 16 * 1024 * 1024, encoding: "utf8", env: file === "niri" ? niriEnv() : process.env },
      (error, stdout, stderr) =>
        settle(() => {
          if (stopped) return reject(stopped)
          if (!error) return resolve({ code: 0, stdout, stderr })
          const failure = error as Error & { code?: string | number | null; signal?: string | null }
          if (failure.code === "ENOENT")
            return reject(new Error(`${file} is not installed, or not on the PATH of the OpenCode server`))
          if (typeof failure.code === "number") return resolve({ code: failure.code, stdout, stderr })
          const reason = typeof failure.code === "string" && /^[A-Z0-9_]+$/.test(failure.code) ? failure.code : undefined
          const signal = typeof failure.signal === "string" && /^SIG[A-Z0-9]+$/.test(failure.signal) ? failure.signal : undefined
          reject(new Error(`${label} failed${signal ? `: ended by ${signal}` : reason ? `: ${reason}` : ""}`))
        }),
    )

    const stop = (reason: Error) => {
      if (settled || stopped) return
      stopped = reason
      child.kill("SIGTERM")
      killer = setTimeout(() => {
        child.kill("SIGKILL")
        child.stdout?.destroy()
        child.stderr?.destroy()
        child.unref()
        settle(() => reject(reason))
      }, options.killGraceMs ?? KILL_GRACE_MS)
    }

    const cancel = () => stop(new Error(`${label} was cancelled`))
    const timer = setTimeout(() => stop(new Error(`${label} timed out after ${timeoutMs} ms`)), timeoutMs)
    if (options.signal?.aborted) cancel()
    else options.signal?.addEventListener("abort", cancel, { once: true })
  })

export const run: Run = createRun()
