import { readFile } from "node:fs/promises"
import { AdapterError, Controller, object, text, type Config, type Data } from "./api.ts"
import { adbPool, android } from "./android.ts"
import { create, prepare, step } from "./build.ts"
import { jobDirectory, remove } from "./source.ts"
import { shellTransport } from "./ssh.ts"
import { workerSsh } from "./worker.ts"

export { AdapterError }
export type { Config }
export type Operation = "prepare" | "discard" | "create" | "step" | "adb" | "preview" | "shell"

export function createRuntime(options: { config?: Config; configPath?: string; adb?: string; lifetime?: AbortSignal } = {}) {
  const transport = shellTransport()
  const androidTransport = adbPool(options.lifetime)
  options.lifetime?.addEventListener("abort", transport.dispose, { once: true })
  return async function call(operation: Operation, job: Data, signal: AbortSignal): Promise<Data> {
    try {
      signal.throwIfAborted()
      if (operation === "prepare") return await prepare(job, signal)
      if (operation === "discard") { await remove(await jobDirectory(job.key)); return {} }
      const configPath = options.configPath ?? process.env.WORKSHOP_CONFIG
      const values = options.config ?? object(JSON.parse(await readFile(text(configPath), "utf8")))
      const config = { functionId: text(values.functionId), organizationId: text(values.organizationId), login: text(values.login) }
      const api = new Controller(config.functionId, signal)
      switch (operation) {
        case "shell": {
          const command = text(job.command)
          const cwd = job.remoteCwd === undefined ? undefined : text(job.remoteCwd)
          const seconds = job.timeoutSeconds ?? 60
          if (!command.trim() || command.includes("\0") || (cwd !== undefined && (!cwd.startsWith("/") || cwd.includes("\0")))) throw new Error("Expected a command and optionally an absolute worker directory")
          if (typeof seconds !== "number" || !Number.isInteger(seconds) || seconds < 1 || seconds > 300) throw new Error("Shell timeout must be between 1 and 300 seconds")
          return await transport.run(config, async (transportSignal) =>
            workerSsh(api, transportSignal),
          command, cwd, seconds, signal)
        }
        case "create": return await create(api, job, signal)
        case "step": return await step(api, config, job, signal)
        case "adb":
        case "preview": return await android(api, config, job, operation === "preview", signal, text(options.adb ?? process.env.WORKSHOP_ADB), androidTransport)
        default: throw new Error("Unknown Workshop operation")
      }
    } catch (error) {
      signal.throwIfAborted()
      if (error instanceof AdapterError) throw error
      throw new AdapterError((error instanceof Error ? error.message : String(error)).slice(0, 1024), false)
    }
  }
}

export const call = createRuntime()
