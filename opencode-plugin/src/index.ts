import { Plugin } from "@opencode/plugin"
import { realpathSync } from "node:fs"
import path from "node:path"
import * as Policy from "./policy.ts"
import { run } from "./run.ts"
import { NAMESPACE, createTools } from "./tools.ts"

const REORDER_LIMIT = 3
const REORDER_WINDOW_MS = 10_000

function derivedShellConfig(): string {
  const derived = path.resolve(import.meta.dirname, "..", "..")
  try {
    return realpathSync(derived)
  } catch {
    return derived
  }
}

const unwrap = (value: unknown): unknown =>
  value !== null && typeof value === "object" && "data" in value ? (value as { data: unknown }).data : value

function rulesOf(value: unknown, sessionID?: string): Policy.Rule[] | undefined {
  const info = unwrap(value) as { id?: unknown; permissions?: unknown } | null | undefined
  if (!info || (sessionID && info.id !== sessionID)) return undefined
  const permissions = info.permissions
  if (sessionID && permissions === undefined) return []
  if (!Array.isArray(permissions) || !permissions.every((rule) =>
    typeof rule?.action === "string" && typeof rule.resource === "string" && ["allow", "ask", "deny"].includes(rule.effect)
  )) return undefined
  return permissions
}

export default Plugin.define({
  id: "desktop",
  async setup(ctx) {
    const rules = async (agent: string | undefined, sessionID: string): Promise<Policy.Rule[] | undefined> => {
      if (!agent) return undefined
      try {
        const [own, session] = await Promise.all([
          ctx.agent.get({ agentID: agent } as never),
          ctx.session.get({ sessionID } as never),
        ])
        const agentRules = rulesOf(own)
        const sessionRules = rulesOf(session, sessionID)
        return agentRules && sessionRules ? [...agentRules, ...sessionRules] : undefined
      } catch {
        return undefined
      }
    }

    const tools = createTools({
      run,
      assert: (request) => ctx.permission.assert(request as never),
      shellConfig: derivedShellConfig(),
      rules,
    })

    const insertDefaults = (editor: Parameters<Parameters<typeof ctx.agent.transform>[0]>[0]) => {
      for (const { id } of editor.list())
        editor.update(id, (agent) => {
          agent.permissions = Policy.withDefaultRules(agent.permissions ?? []) as typeof agent.permissions
        })
    }

    let registration = await ctx.agent.transform(insertDefaults)
    const reorders: number[] = []
    let attempted: string | undefined
    let checking = false
    let pending = false

    const keepLast = async (): Promise<void> => {
      if (checking) {
        pending = true
        return
      }
      checking = true
      try {
        const agents = unwrap(await ctx.agent.list()) as readonly { id: string; permissions?: Policy.Rule[] }[]
        const uncovered = agents
          .filter((agent) => !Policy.hasDefaultRules(agent.permissions ?? []))
          .map((agent) => agent.id)
          .sort()
          .join(" ")
        if (uncovered === "") attempted = undefined
        const now = Date.now()
        while (reorders.length > 0 && now - reorders[0] > REORDER_WINDOW_MS) reorders.shift()
        if (uncovered === "" || uncovered === attempted || reorders.length >= REORDER_LIMIT) return
        attempted = uncovered
        reorders.push(now)
        const previous = registration
        registration = await ctx.agent.transform(insertDefaults)
        await previous.dispose()
      } catch {
        return
      } finally {
        checking = false
        if (pending) {
          pending = false
          void keepLast()
        }
      }
    }

    await ctx.permission.hook("evaluate", async (event) => {
      if (event.effect === "deny") return
      if ((event.action === "shell" || event.action === "external_directory") && event.metadata?.desktopOpaque === true) {
        const effect = Policy.opaqueEffect(await rules(event.agent, event.sessionID), event.action)
        if (effect === "allow") return
        event.effect = effect
        const scope = event.action === "shell" ? "commands" : "directories"
        event.message = effect === "deny"
          ? `Cannot check this command against ${event.action} restrictions.`
          : `The ${scope} inside this request cannot be checked individually. Approve this invocation only?`
        return
      }
      if (event.action !== Policy.ACTION || event.effect !== "allow") return
      if (!event.resources.some(Policy.gated)) return
      const current = await rules(event.agent, event.sessionID)
      if (current && !Policy.needsApproval(current, event.resources)) return
      if (event.metadata?.desktopSave === true) {
        event.effect = "deny"
        event.message = "Desktop permissions changed or became unavailable during the check. Retry the action."
        return
      }
      event.effect = "ask"
      event.message = "This desktop action needs your approval."
      void keepLast()
    })

    await ctx.tool.transform((editor) => {
      editor.namespace(NAMESPACE)
      for (const tool of tools) editor.add(tool as never)
    })

    const controller = new AbortController()
    void (async () => {
      for await (const _ of ctx.event.subscribe({ types: ["agent.updated"], signal: controller.signal })) void keepLast()
    })().catch(() => undefined)
    void keepLast()

    return () => controller.abort()
  },
})
