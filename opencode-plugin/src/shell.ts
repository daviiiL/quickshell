export const OPAQUE = "(desktop-spawn-opaque)"

export interface Scan {
  readonly commands: readonly string[]
  readonly directories: readonly string[]
  readonly unparsed: readonly string[]
  readonly compound: boolean
  readonly leaves?: readonly (readonly string[])[]
}

interface Word {
  readonly value: string
  readonly start: number
  readonly end: number
  readonly bare: boolean
  readonly expansion?: "home" | "unknown"
}

interface Command {
  readonly words: readonly Word[]
  readonly end: number
}

interface Sink {
  readonly commands: string[]
  readonly directories: string[]
  readonly leaves: string[][]
  opaque?: Opaque
  count: number
}

class Opaque {
  readonly reason: string
  constructor(reason: string) {
    this.reason = reason
  }
}

const MAX_DEPTH = 8

const PLAIN = /[A-Za-z0-9_.\/:,+@%=^-]/
const BREAKS = " \t\n;&|<>"

const REASONS = new Map([
  ["$", "a `$` expansion"],
  ["`", "a backtick substitution"],
  ["\\", "a backslash"],
  ["#", "a comment"],
  ["!", "a `!`"],
  ["(", "a subshell, a function or a substitution"],
  [")", "a subshell, a function or a substitution"],
  ["{", "braces"],
  ["}", "braces"],
])

const SHELL_WORDS = new Set([
  "if", "then", "else", "elif", "fi", "for", "while", "until", "do", "done", "case", "esac", "select", "function", "time",
  "coproc", "in", "[[", "]]", "nocorrect", "noglob",
  ".", "alias", "autoload", "bg", "bind", "break", "builtin", "caller", "chdir", "command", "compgen", "complete", "compopt",
  "continue", "declare", "dirs", "disown", "emulate", "enable", "eval", "exec", "export", "fc", "fg", "getopts", "hash",
  "history", "jobs", "let", "local", "logout", "mapfile", "popd", "pushd", "read", "readarray", "readonly", "rehash", "return",
  "sched", "set", "setopt", "shift", "shopt", "source", "suspend", "trap", "typeset", "ulimit", "umask", "unalias",
  "unfunction", "unhash", "unset", "unsetopt", "vared", "wait", "zcompile", "zmodload",
])

const SHELLS = new Set(["sh", "bash", "dash"])
const SHELL_CODE = /^-[eu]*c[eu]*$/
const DURATION = /^\d+(\.\d+)?[smhd]?$/
const NICENESS = /^-?\d+$/
const DIGITS = /^\d+$/
const DESCRIPTOR = /^[012]$/

const unique = (values: readonly string[]): string[] => [...new Set(values)]

const breaks = (char: string | undefined): boolean => char === undefined || BREAKS.includes(char)

function quote(argument: string): string {
  return /^[A-Za-z0-9_@%+=:,.\/~-]+$/.test(argument) ? argument : `'${argument.replace(/'/g, "'\\''")}'`
}

function split(source: string, commands: Command[]): void {
  const length = source.length
  let words: Word[] = []
  let end = 0
  let waiting = false
  let index = 0

  const close = () => {
    commands.push({ words, end })
    words = []
    waiting = false
  }

  const word = () => {
    const start = index
    const parts: string[] = []
    let bare = true
    let expansion: Word["expansion"]
    while (index < length) {
      const char = source[index]
      if (char === "'") {
        const closing = source.indexOf("'", index + 1)
        if (closing < 0) throw new Opaque("an unterminated quote")
        parts.push(source.slice(index + 1, closing))
        index = closing + 1
        bare = false
      } else if (char === '"') {
        let closing = index + 1
        while (closing < length && source[closing] !== '"') {
          if ("$`\\".includes(source[closing])) throw new Opaque(`${REASONS.get(source[closing])} inside double quotes`)
          closing++
        }
        if (closing >= length) throw new Opaque("an unterminated quote")
        parts.push(source.slice(index + 1, closing))
        index = closing + 1
        bare = false
      } else if (BREAKS.includes(char)) break
      else if (PLAIN.test(char)) {
        parts.push(char)
        index++
      } else if ("*?[]~".includes(char)) {
        const home = char === "~" && index === start && (source[index + 1] === "/" || breaks(source[index + 1]))
        expansion = home ? "home" : "unknown"
        parts.push(char)
        index++
      } else if (char === "#" && index > start) {
        parts.push(char)
        index++
      } else throw new Opaque(REASONS.get(char) ?? "a character that is not plain text outside quotes")
    }
    words.push({ value: parts.join(""), start, end: index, bare, expansion })
    end = index
  }

  const redirect = () => {
    if (source[index] === "&") throw new Opaque("a combined stream redirection")
    const last = words[words.length - 1]
    if (last?.bare && last.end === index && DIGITS.test(last.value)) {
      if (!DESCRIPTOR.test(last.value)) throw new Opaque("a redirection outside descriptors 0, 1 and 2")
      words.pop()
    }
    if (words.length === 0) throw new Opaque("a redirection with no command before it")
    let at = index + 1
    const output = source[index] === ">"
    if (output && source[at] === ">") at++
    else if (source[at] === "&") {
      if (!DESCRIPTOR.test(source[at + 1]) || !breaks(source[at + 2])) throw new Opaque("an unsupported descriptor redirection")
      index = end = at + 2
      return
    }
    while (source[at] === " " || source[at] === "\t") at++
    if (!source.startsWith("/dev/null", at) || !breaks(source[at + 9])) throw new Opaque("a redirection other than to /dev/null")
    index = end = at + 9
  }

  while (index < length) {
    const char = source[index]
    const next = source[index + 1]
    if (char === " " || char === "\t") index++
    else if (char === "\n") {
      if (words.length > 0) close()
      index++
    } else if (char === ";") {
      if (words.length === 0) throw new Opaque("a `;` with no command before it, or a `;;`")
      close()
      index++
    } else if (char === "|" || (char === "&" && next !== ">")) {
      if (char === "&" && next !== "&") throw new Opaque("a `&` that runs a command in the background")
      if (char === "|" && next === "&") throw new Opaque("a `|&` pipe")
      if (words.length === 0) throw new Opaque("an operator with no command before it")
      close()
      waiting = true
      index += next === char ? 2 : 1
    } else if (char === "<" || char === ">" || char === "&") redirect()
    else word()
  }
  if (words.length > 0) close()
  if (waiting) throw new Opaque("an operator with no command after it")
  if (commands.length === 0) throw new Opaque("no command")
}

function record(source: string, words: readonly Word[], end: number, sink: Sink): void {
  sink.count++
  sink.commands.push(source.slice(words[0].start, end).trim(), words.map((word) => quote(word.value)).join(" "))
}

function unwrap(source: string, words: readonly Word[], end: number, sink: Sink, depth: number): void {
  if (depth > MAX_DEPTH) throw new Opaque("wrappers nested too deeply")
  const head = words[0]
  const name = head.value
  const base = name.slice(name.lastIndexOf("/") + 1)
  if (head.expansion || name === "" || name.includes("=") || name.startsWith("-"))
    throw new Opaque("a command name that is empty, a pattern, an assignment or an option")
  if (SHELL_WORDS.has(name) || SHELL_WORDS.has(base)) throw new Opaque("a shell keyword or a builtin that changes how commands run")
  const rest = words.slice(1)
  if (base === "printf" && rest[0]?.value.startsWith("-v")) throw new Opaque("a printf that sets a variable")

  if (SHELLS.has(base)) {
    if (rest.length < 2 || !SHELL_CODE.test(rest[0].value) || rest[1].expansion || /^[-+]/.test(rest[1].value))
      throw new Opaque(`${base} started without a plain -c script`)
    collect(rest[1].value, sink, depth + 1)
    return
  }

  if (base === "cd") {
    const target = rest.find((word) => word.value !== "--" && !/^-[LPe@]+$/.test(word.value))
    if (!target) sink.directories.push("~")
    else if (target.expansion === "unknown" || (target.value.startsWith("~") && !target.expansion)) sink.directories.push("*")
    else sink.directories.push(target.value)
  }

  let inner: readonly Word[] = []
  if (base === "env" || base === "nohup" || base === "setsid") inner = rest
  else if (base === "nice") inner = rest[0]?.value === "-n" && NICENESS.test(rest[1]?.value ?? "") ? rest.slice(2) : rest
  else if (base === "timeout" && rest.length > 0) {
    if (!DURATION.test(rest[0].value)) throw new Opaque("an option of timeout before its duration")
    inner = rest.slice(1)
  }
  if (inner.length === 0) {
    sink.leaves.push(words.map((word) => word.value))
    return
  }
  if (inner[0].value.startsWith("-")) throw new Opaque(`an option of ${base} before the command it runs`)
  record(source, inner, end, sink)
  unwrap(source, inner, end, sink, depth + 1)
}

function collect(source: string, sink: Sink, depth: number): void {
  if (depth > MAX_DEPTH) throw new Opaque("commands nested too deeply")
  const commands: Command[] = []
  try {
    split(source, commands)
  } catch (error) {
    if (!(error instanceof Opaque)) throw error
    sink.opaque ??= error
  }
  for (const command of commands) {
    if (command.words.some((word) => word.expansion)) sink.opaque ??= new Opaque("an unquoted pattern or tilde")
    record(source, command.words, command.end, sink)
    unwrap(source, command.words, command.end, sink, depth)
  }
}

function scan(whole: string, fill: (sink: Sink) => void): Scan {
  const sink: Sink = { commands: [], directories: [], leaves: [], count: 0 }
  try {
    fill(sink)
  } catch (error) {
    if (!(error instanceof Opaque)) throw error
    sink.opaque ??= error
  }
  if (sink.opaque)
    return { commands: unique([whole, OPAQUE]), directories: unique(sink.directories), unparsed: [sink.opaque.reason], compound: true }
  return {
    commands: unique(sink.commands),
    directories: unique(sink.directories),
    unparsed: [],
    compound: sink.count !== 1,
    leaves: sink.leaves,
  }
}

export function scanLine(line: string): Scan {
  return scan(line.trim(), (sink) => collect(line, sink, 0))
}

export function scanArgv(argv: readonly string[]): Scan {
  const words: Word[] = []
  let source = ""
  for (const argument of argv) {
    if (source !== "") source += " "
    const text = quote(argument)
    words.push({ value: argument, start: source.length, end: source.length + text.length, bare: false })
    source += text
  }
  return scan(source, (sink) => {
    if (words.length === 0) throw new Opaque("no command")
    record(source, words, source.length, sink)
    unwrap(source, words, source.length, sink, 0)
  })
}

export function directoryPattern(target: string, home: string | undefined): string {
  const expanded =
    home && (target === "~" || target.startsWith("~/")) ? `${home}${target.slice(1)}` : target
  if (!expanded.startsWith("/")) return "*"
  const parts: string[] = []
  for (const part of expanded.split("/")) {
    if (part === "" || part === ".") continue
    if (part === "..") parts.pop()
    else parts.push(part)
  }
  return parts.length === 0 ? "/*" : `/${parts.join("/")}/*`
}
