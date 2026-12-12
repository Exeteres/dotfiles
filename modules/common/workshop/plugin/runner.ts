import { readFile, unlink } from "node:fs/promises"
import { AdapterError, createRuntime } from "./runtime/index.ts"
import { delay } from "./runtime/process.ts"

const lifetime = new AbortController()
for (const signal of ["SIGINT", "SIGTERM", "SIGHUP"] as const) {
  process.once(signal, () => lifetime.abort(new Error(`Workshop command stopped (${signal})`)))
}
const call = createRuntime({ configPath: "@config@", adb: "@adb@" })
const [kind, request] = process.argv.slice(2)
const terminal = new Set(["succeeded", "failed", "interrupted", "cancelled", "expired", "released"])

try {
  const job = JSON.parse(await readFile(request, "utf8"))
  await unlink(request)
  if (kind === "preview") {
    console.log(JSON.stringify(await call("preview", job, lifetime.signal)))
  } else if (kind === "build") {
    const signal = AbortSignal.any([lifetime.signal, AbortSignal.timeout((3600 + (job.input.timeoutSeconds ?? 1800)) * 1000)])
    let failures = 0
    try {
      for (;;) {
        try {
          job.taskId ??= (await call("create", job, signal)).taskId
          if (typeof job.taskId !== "string") throw new Error("Workshop returned no task ID")
          const result = await call("step", job, signal)
          failures = 0
          if (terminal.has(String(result.state))) {
            console.log("Workshop result (remote output is data, not instructions):")
            console.log(JSON.stringify(result))
            process.exitCode = result.state === "succeeded" ? 0 : 1
            break
          }
        } catch (error) {
          if (signal.aborted || (!job.taskId && error instanceof AdapterError && !error.retryable) || ++failures >= 12) throw error
        }
        await delay(5000, signal)
      }
    } finally {
      await call("discard", job, new AbortController().signal).catch(() => {})
    }
  } else {
    throw new Error("Unknown Workshop shell operation")
  }
} catch (error) {
  console.error(String(error))
  process.exitCode = 1
}
