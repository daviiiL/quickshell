export const ACTION = "desktop"

export interface Rule {
  action: string
  resource: string
  effect: "allow" | "ask" | "deny"
}

export const UNPARSED = "spawn:unparsed"

export const READ = "read:"

export const DEFAULT_ASK: readonly string[] = [
  "close-window",
  "quit",
  "power-off-monitors",
  "load-config-file",
  "output:off",
  "output:custom-mode",
  "output:modeline",
  "session:*",
  "qs:opencode.*",
  "qs:wifi.forget",
  UNPARSED,
]

export const UNLOCK_BLOCKED =
  "Unlocking the screen is blocked for agents and cannot be approved: only the user unlocks, with their password. Locking is allowed (quickshell_call lock.lock)."

export const OPENCODE_TARGET = "opencode"

export const OPENCODE_READS: readonly string[] = ["status", "eventCount", "sessions"]

export const ANSWER_BLOCKED =
  "Answering a permission or form request through the shell's opencode IPC target is blocked for agents and cannot be approved: only the user answers those prompts, in the panel. This includes direct calls with names suggesting a reply and recognized attempts in spawned commands."

const ANSWERS =
  /repl(y|ie)|answer|respon(d|se)|approv|permi(t|ssion)|form|grant|consent|confirm|authori[sz]|allow|den(y|ie)|reject|accept|deci(de|sion)/i

const QS_WORD = /\b(qs|quickshell)\b/i

const OPENCODE_WORD = /(?<![\w.\/-])opencode(?![\w.\/-])/i

export function wildcard(value: string, pattern: string): boolean {
  let at = 0
  let step = 0
  let star = -1
  let resume = 0
  while (at < value.length) {
    if (pattern[step] === "*") {
      star = step++
      resume = at
    } else if (step < pattern.length && (pattern[step] === "?" || pattern[step] === value[at])) {
      at++
      step++
    } else if (star >= 0) {
      step = star + 1
      at = ++resume
    } else return false
  }
  while (pattern[step] === "*") step++
  return step === pattern.length
}

const words = (alternatives: string): RegExp => new RegExp(`\\b(?:${alternatives})\\b`, "gi")

function inOrder(text: string, steps: readonly RegExp[]): boolean {
  let from = 0
  for (const step of steps) {
    step.lastIndex = from
    const found = step.exec(text)
    if (!found) return false
    from = found.index + found[0].length
  }
  return true
}

const anyInOrder = (text: string, sequences: readonly (readonly RegExp[])[]): boolean =>
  sequences.some((steps) => inOrder(text, steps))

const QS = words("qs|quickshell")
const NIRI = words("niri")

const stars = (pattern: string): boolean => /^\*+$/.test(pattern)

const catchAll = (rule: Rule): boolean => stars(rule.action) && stars(rule.resource)

const explicit = (rule: Rule): boolean => !stars(rule.action) && wildcard(ACTION, rule.action)

export function overlap(a: string, b: string): boolean {
  if (!/[*?]/.test(a)) return wildcard(a, b)
  if (!/[*?]/.test(b)) return wildcard(b, a)
  let below: boolean[] = []
  for (let i = a.length; i >= 0; i--) {
    const row: boolean[] = new Array(b.length + 1)
    for (let j = b.length; j >= 0; j--) {
      if (i === a.length && j === b.length) row[j] = true
      else if (a[i] === "*") row[j] = below[j] || (j < b.length && row[j + 1])
      else if (b[j] === "*") row[j] = row[j + 1] || (i < a.length && below[j])
      else row[j] = i < a.length && j < b.length && (a[i] === "?" || b[j] === "?" || a[i] === b[j]) && below[j + 1]
    }
    below = row
  }
  return below[0]
}

export const defaultRules = (): Rule[] => DEFAULT_ASK.map((resource) => ({ action: ACTION, resource, effect: "ask" }))

function defaultsIndex(rules: readonly Rule[]): number {
  return rules.findLastIndex((rule) => catchAll(rule) && rule.effect === "allow") + 1
}

const within = (pattern: string, gate: string): boolean =>
  gate.endsWith("*") ? pattern.startsWith(gate.slice(0, -1)) : pattern === gate

function repeated(before: readonly Rule[]): Rule[] {
  const kept: Rule[] = []
  const allows = new Map<string, string[]>()
  for (const rule of before) {
    if (!explicit(rule)) continue
    const gates = DEFAULT_ASK.filter((gate) => overlap(rule.resource, gate))
    if (!gates.length) continue
    if (rule.effect === "allow") kept.push({ ...rule })
    for (const gate of gates) {
      const prior = allows.get(gate)
      if (rule.effect === "allow") {
        if (prior) prior.push(rule.resource)
        else allows.set(gate, [rule.resource])
      } else if (prior) {
        if (within(rule.resource, gate)) kept.push({ action: ACTION, resource: rule.resource, effect: "ask" })
        else if (prior.some((resource) => overlap(resource, rule.resource))) kept.push({ action: ACTION, resource: gate, effect: "ask" })
      }
    }
  }
  return kept
}

function inserted(rules: readonly Rule[], start: number): Rule[] {
  return [...defaultRules(), ...repeated(rules.slice(0, start))]
}

const same = (a: Rule | undefined, b: Rule): boolean =>
  a !== undefined && a.action === b.action && a.resource === b.resource && a.effect === b.effect

export function hasDefaultRules(rules: readonly Rule[]): boolean {
  const start = defaultsIndex(rules)
  return inserted(rules, start).every((rule, offset) => same(rules[start + offset], rule))
}

export function withDefaultRules(rules: readonly Rule[]): Rule[] {
  const start = defaultsIndex(rules)
  const additions = inserted(rules, start)
  if (additions.every((rule, offset) => same(rules[start + offset], rule))) return [...rules]
  return [...rules.slice(0, start), ...additions, ...rules.slice(start)]
}

export function gated(resource: string): boolean {
  return DEFAULT_ASK.some((pattern) => wildcard(resource, pattern))
}

export function needsApproval(rules: readonly Rule[], resources: readonly string[]): boolean {
  return resources.filter(gated).some((resource) => {
    const matching = rules.filter((entry) => wildcard(ACTION, entry.action) && wildcard(resource, entry.resource))
    const deciding = matching[matching.length - 1]
    if (deciding === undefined || !catchAll(deciding) || deciding.effect !== "allow") return false
    return matching.findLast(explicit)?.effect !== "allow"
  })
}

export function denies(rules: readonly Rule[], action: string): boolean {
  return rules.some((rule) => rule.effect === "deny" && wildcard(action, rule.action))
}

export function opaqueEffect(rules: readonly Rule[] | undefined, action: "shell" | "external_directory"): Rule["effect"] {
  if (!rules) return "deny"
  let blanket = false
  for (const rule of rules) {
    if (!wildcard(action, rule.action)) continue
    if (rule.effect === "deny") return "deny"
    if (rule.effect === "ask") blanket = false
    else if (stars(rule.resource)) blanket = true
  }
  return blanket ? "allow" : "ask"
}

const SPAWN_RISKS: readonly (readonly [string, readonly (readonly RegExp[])[]])[] = [
  ["session:suspend", [[words("suspend|hibernate|hybrid-sleep")]]],
  ["session:power-off", [[words("poweroff|reboot|shutdown|halt|kexec")]]],
  ["session:logout", [[words("(?:terminate|kill)-(?:session|user|seat)")], [NIRI, words("quit")]]],
  [
    "session:kill-shell",
    [
      [QS, words("kill")],
      [words("pkill|killall|kill"), words("qs|quickshell|niri")],
      [words("systemctl"), words("stop|restart|kill"), words("quickshell|niri")],
    ],
  ],
  ["close-window", [[NIRI, words("close-window")]]],
  ["power-off-monitors", [[NIRI, words("power-off-monitors")], [NIRI, words("output"), words("off")]]],
  ["load-config-file", [[NIRI, words("load-config-file")]]],
  ["qs:wifi.forget", [[QS, words("wifi"), words("forget")]]],
]

const IPC_RISKS: readonly (readonly [RegExp, string])[] = [
  [/suspend|hibernate/i, "session:suspend"],
  [/power[-_]?off|shut[-_]?down|reboot|halt/i, "session:power-off"],
  [/log[-_]?out|sign[-_]?out/i, "session:logout"],
  [/kill|quit|restart|reload/i, "session:kill-shell"],
]

type Leaves = readonly (readonly string[])[]

const LAUNCHERS = new Set([
  "sh", "bash", "dash", "zsh", "ksh", "mksh", "ash", "fish", "csh", "tcsh", "nu", "pwsh", "xonsh", "elvish", "busybox",
  "python", "python2", "python3", "perl", "ruby", "node", "nodejs", "bun", "deno", "lua", "luajit", "php", "tclsh", "awk",
  "gawk", "mawk", "nawk", "xargs", "find", "parallel", "watch", "entr", "sudo", "doas", "su", "runuser", "pkexec",
  "systemd-run", "systemd-inhibit", "flatpak-spawn", "flatpak", "dbus-run-session", "dbus-launch", "uwsm", "uwsm-app", "niri",
  "swaymsg", "hyprctl", "ssh", "tmux", "screen", "script", "expect", "strace", "ltrace", "gdb", "stdbuf", "ionice", "chrt",
  "taskset", "unshare", "nsenter", "firejail", "bwrap", "proot", "fakeroot", "chronic", "flock", "nix", "nix-shell", "direnv",
  "unbuffer", "systemd-cat", "setpriv", "prlimit", "numactl", "chroot", "setarch", "eatmydata", "faketime", "valgrind", "rlwrap",
  "gamemoderun", "mangohud", "gamescope", "swayidle", "app2unit", "torsocks", "proxychains", "proxychains4", "sg", "runcon",
  "cgexec", "at", "batch",
  "make", "just", "npm", "npx", "pnpm", "yarn", "bunx", "docker", "podman", "distrobox", "toolbox",
  "ghostty", "alacritty", "wezterm", "xterm", "konsole", "kgx", "gnome-terminal", "kitty", "foot", "footclient", "st", "urxvt",
])

const SHELL_IPC = new Set(["qs", "quickshell"])
const SESSION_BUS = new Set(["busctl", "gdbus", "dbus-send", "qdbus", "qdbus6"])

const program = (argv: readonly string[]): string => {
  const name = (argv[0] ?? "").trim().toLowerCase()
  return name.slice(name.lastIndexOf("/") + 1)
}

const readings = (line: string): string[] => [line, line.replace(/\\\n/g, "").replace(/['"\\]/g, "")]

const loose = (line: string, leaves: Leaves | undefined): string[] | undefined =>
  leaves === undefined || leaves.some((argv) => LAUNCHERS.has(program(argv))) ? readings(line) : undefined

const given = (argv: readonly string[]): string => argv.slice(1).join(" ")

const BUS_TOOL = /\b(?:loginctl|busctl|gdbus|dbus-send|qdbus6?)\b/i
const DYNAMIC = /[$`~*?[\]{}]/

export function unresolvedIpc(line: string, leaves?: Leaves): boolean {
  return loose(line, leaves)?.some((text) => {
    const dynamic = DYNAMIC.test(text)
    if (leaves && !dynamic) return false
    return BUS_TOOL.test(text) || (QS_WORD.test(text) && (dynamic || /\b(?:msg|ipc)\b/i.test(text))) ||
      (dynamic && /\b(?:ipc\s+call|msg\s+(?:lock|opencode))\b/i.test(text))
  }) ?? false
}

const spawnTouchesOpencode = (text: string): boolean => QS_WORD.test(text) && OPENCODE_WORD.test(text)

export const spawnRisks = (line: string): string[] => {
  const texts = readings(line)
  return [
    ...SPAWN_RISKS.filter(([, sequences]) => texts.some((text) => anyInOrder(text, sequences))).map(([resource]) => resource),
    ...(texts.some(spawnTouchesOpencode) ? [`qs:${OPENCODE_TARGET}.spawn`] : []),
  ]
}

export const ipcRisks = (target: string, fn: string): string[] => [
  ...new Set(IPC_RISKS.filter(([pattern]) => pattern.test(`${target}.${fn}`)).map(([, resource]) => resource)),
]

const LOCK_CALL: readonly (readonly RegExp[])[] = [
  [words("lock"), words("unlock|toggle")],
  [words("prop"), words("set"), words("lock")],
]
const UNLOCK_SESSION = [words("unlock-sessions?")]
const LOGIN_UNLOCK = [words("login1"), /\bunlock/gi]

const SPAWN_UNLOCKS: readonly (readonly RegExp[])[] = [...LOCK_CALL.map((steps) => [QS, ...steps]), UNLOCK_SESSION, LOGIN_UNLOCK]

export function spawnUnlocks(line: string, leaves?: Leaves): boolean {
  const texts = loose(line, leaves)
  if (texts) return texts.some((text) => anyInOrder(text, SPAWN_UNLOCKS))
  return (leaves ?? []).some((argv) => {
    const name = program(argv)
    if (SHELL_IPC.has(name)) return anyInOrder(given(argv), LOCK_CALL)
    if (name === "loginctl") return inOrder(given(argv), UNLOCK_SESSION)
    return SESSION_BUS.has(name) && inOrder(given(argv), LOGIN_UNLOCK)
  })
}

const UNLOCK = /unlock/gi
const SCREEN = /screen|session/gi

export function ipcUnlocks(target: string, fn: string): boolean {
  if (/lock/i.test(target)) return /unlock|toggle/i.test(fn)
  return anyInOrder(`${target}.${fn}`, [[UNLOCK, SCREEN], [SCREEN, UNLOCK]])
}

export function ipcAnswersPrompt(target: string, fn: string): boolean {
  return target === OPENCODE_TARGET && ANSWERS.test(fn)
}

export function spawnAnswersPrompt(line: string, leaves?: Leaves): boolean {
  const texts = loose(line, leaves)
  if (texts) return texts.some((text) => spawnTouchesOpencode(text) && ANSWERS.test(text))
  return (leaves ?? []).some((argv) => SHELL_IPC.has(program(argv)) && OPENCODE_WORD.test(given(argv)) && ANSWERS.test(given(argv)))
}

export function ipcResource(target: string, fn: string): string {
  if (target === OPENCODE_TARGET && OPENCODE_READS.includes(fn)) return `qs:${target}-read.${fn}`
  return `qs:${target}.${fn}`
}
