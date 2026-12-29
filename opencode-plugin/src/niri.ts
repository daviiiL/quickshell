import { identifier, withOutput } from "./sanitize.ts"

export interface Entry {
  readonly name: string
  readonly description: string
}

export const EXCLUDED_COMMANDS: readonly string[] = [
  "action",
  "event-stream",
  "request-error",
  "help",
  "windows",
  "workspaces",
  "outputs",
]

export const INTERACTIVE_COMMANDS: readonly string[] = ["pick-window", "pick-color"]

export function parseSection(help: string, heading: string): Entry[] {
  const entries: { name: string; description: string }[] = []
  let inside = false
  for (const line of help.split("\n")) {
    if (/^\S/.test(line)) {
      inside = line.trim() === heading
      continue
    }
    if (!inside) continue
    const entry = /^ {2}(\S+)(?:\s{2,}(.*))?$/.exec(line)
    if (entry) {
      entries.push({ name: entry[1], description: entry[2]?.trim() ?? "" })
      continue
    }
    const last = entries[entries.length - 1]
    if (last && last.description === "" && line.trim() !== "") last.description = line.trim()
  }
  return entries.filter((entry) => entry.name !== "help" && identifier(entry.name))
}

export const parseActions = (help: string): Entry[] => parseSection(help, "Actions:")

export const parseCommands = (help: string): Entry[] =>
  parseSection(help, "Commands:").filter((entry) => !EXCLUDED_COMMANDS.includes(entry.name))

export function windowIdFlag(actionHelp: string): string | undefined {
  return /^\s+(--(?:window-)?id) <[A-Z_]+>/m.exec(actionHelp)?.[1]
}

export function flagValue(args: readonly string[], flag: string): string | undefined {
  for (let index = 0; index < args.length; index++) {
    if (args[index] === "--") return undefined
    if (args[index] === flag) return args[index + 1]
    if (args[index].startsWith(`${flag}=`)) return args[index].slice(flag.length + 1)
  }
  return undefined
}

export const parseOutputChanges = (help: string): string[] => parseSection(help, "Actions:").map((entry) => entry.name)

export function asksForHelp(args: readonly string[]): boolean {
  for (const arg of args) {
    if (arg === "--") return false
    if (arg === "--help" || arg === "-h") return true
  }
  return false
}

export function failure(stderr: string, stdout: string): string {
  const text = (stderr.trim() || stdout.trim()).replace(/\n\s*\n/g, "\n")
  if (/niri socket|NIRI_SOCKET/i.test(text))
    return "niri is not running, or the OpenCode server cannot reach its IPC socket (NIRI_SOCKET)."
  return withOutput("niri rejected the request.", text.split("\n").slice(0, 6).join(" "))
}

interface Mode {
  readonly width: number
  readonly height: number
  readonly refresh_rate: number
  readonly is_preferred: boolean
}

export function compactOutput(output: Record<string, unknown>, modes: boolean): Record<string, unknown> {
  if (modes) return output
  const { modes: all, current_mode: index, ...rest } = output as {
    modes?: readonly Mode[]
    current_mode?: number | null
  } & Record<string, unknown>
  return {
    ...rest,
    current_mode: typeof index === "number" ? (all?.[index] ?? null) : null,
    mode_count: all?.length ?? 0,
  }
}
