import { fail, identifier, quoted } from "./sanitize.ts"

function distance(a: string, b: string): number {
  let previous = Array.from({ length: b.length + 1 }, (_, index) => index)
  for (let i = 1; i <= a.length; i++) {
    const current = [i]
    for (let j = 1; j <= b.length; j++)
      current[j] = Math.min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1))
    previous = current
  }
  return previous[b.length]
}

export function closest(input: string, candidates: readonly string[], limit = 3): string[] {
  const needle = input.toLowerCase()
  const tolerance = Math.max(2, needle.length / 2)
  return candidates
    .map((candidate) => {
      const name = candidate.toLowerCase()
      const contained = needle.length > 1 && (name.includes(needle) || needle.includes(name))
      return { candidate, score: contained ? 0 : distance(needle, name) }
    })
    .filter((entry) => entry.score <= tolerance)
    .sort((a, b) => a.score - b.score || a.candidate.length - b.candidate.length)
    .slice(0, limit)
    .map((entry) => entry.candidate)
}

export function unknown(kind: string, input: string, candidates: readonly string[], hint: string): Error {
  const similar = closest(input, candidates.filter(identifier))
  const suggestion = similar.length > 0 ? ` Did you mean: ${similar.join(", ")}?` : ""
  return fail(`Unknown ${kind} ${quoted(input)}.${suggestion} ${hint}`)
}
