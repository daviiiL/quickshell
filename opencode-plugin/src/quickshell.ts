import { realpathSync } from "node:fs"
import path from "node:path"
import { LIMITS, identifier, quoted, withOutput } from "./sanitize.ts"

export interface IpcArgument {
  readonly name: string
  readonly type: string
}

export interface IpcFunction {
  readonly name: string
  readonly args: readonly IpcArgument[]
  readonly returns: string
}

export interface IpcTarget {
  readonly target: string
  readonly functions: readonly IpcFunction[]
}

export function parseTargets(text: string): IpcTarget[] {
  const targets: { target: string; functions: IpcFunction[] }[] = []
  let current: { target: string; functions: IpcFunction[] } | undefined
  for (const line of text.split("\n")) {
    const target = /^target (\S+)\s*$/.exec(line)
    if (target) {
      current = identifier(target[1]) ? { target: target[1], functions: [] } : undefined
      if (current) targets.push(current)
      continue
    }
    const fn = /^\s+function (\w+)\((.*)\): (\S+)\s*$/.exec(line)
    if (!fn || !current || !identifier(fn[1])) continue
    current.functions.push({
      name: fn[1],
      args: fn[2]
        .split(",")
        .map((part) => part.trim())
        .filter((part) => part !== "")
        .map((part, index) => {
          const [name, type] = part.split(":").map((piece) => piece.trim())
          return {
            name: identifier(name) ? name : `arg${index + 1}`,
            type: type !== undefined && identifier(type) ? type : "unknown",
          }
        }),
      returns: identifier(fn[3]) ? fn[3] : "unknown",
    })
  }
  for (const entry of targets) entry.functions.sort((a, b) => a.name.localeCompare(b.name))
  return targets.sort((a, b) => a.target.localeCompare(b.target))
}

export function signature(target: string, fn: IpcFunction): string {
  return `${target}.${fn.name}(${fn.args.map((arg) => `${arg.name}: ${arg.type}`).join(", ")}): ${fn.returns}`
}

export function parseValue(stdout: string): unknown {
  const text = stdout.replace(/\n$/, "")
  if (text === "") return null
  try {
    return JSON.parse(text)
  } catch {
    return text
  }
}

export function callFailure(stdout: string): string | undefined {
  const text = stdout.trim()
  const fixed = /^(Target not found\.|Function not found\.|(?:Target|Function) required to send message\.)/.exec(text)
  if (fixed) return fixed[1]
  const count = /^Too (many|few) arguments provided(?: \((\d{1,4}) required but (\d{1,4}) were provided\.\))?/.exec(text)
  if (!count) return undefined
  return count[2] === undefined
    ? `Too ${count[1]} arguments provided.`
    : `Too ${count[1]} arguments provided (${count[2]} required but ${count[3]} were provided.)`
}

export function parseInstances(stdout: string): string[] {
  try {
    const list: unknown = JSON.parse(stdout)
    if (!Array.isArray(list)) return []
    return list
      .map((entry) => (entry as { config_path?: unknown } | null)?.config_path)
      .filter((entry): entry is string => typeof entry === "string" && entry !== "")
  } catch {
    return []
  }
}

const canonical = (file: string): string => {
  try {
    return realpathSync(file)
  } catch {
    return path.resolve(file)
  }
}

export function pickInstance(configPaths: readonly string[], derived: string): string | undefined {
  const wanted = canonical(derived)
  const own = configPaths.find((entry) => [canonical(entry), canonical(path.dirname(entry))].includes(wanted))
  return own ?? (configPaths.length === 1 ? configPaths[0] : undefined)
}

export const unreachable = (text: string): boolean => /No running instances|Could not (find|open) /i.test(text)

export function failure(stderr: string, stdout: string, tried?: string): string {
  const text = stderr.trim() || stdout.trim()
  const where = tried ? ` at ${quoted(tried, LIMITS.text)}` : ""
  if (/No running instances/i.test(text))
    return `Quickshell is not running (no live instance of the shell config${where}), so its IPC is unavailable.`
  if (/Could not (find|open) .*config/i.test(text))
    return `Quickshell could not find the shell config to talk to${where || " (no path was given)"}.`
  return withOutput("Quickshell IPC failed.", text.split("\n").slice(0, 4).join(" "))
}
