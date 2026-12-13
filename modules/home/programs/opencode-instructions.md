# Global OpenCode instructions

Avoid stopping to end the turn while the task is incomplete or if there is an authorized next step you can take, and instead take the next steps within task scope to progress the user's request. If your final response before ending the turn is a suggested next step, a plan, a request to the user for a routine decision, instructions for a task to execute, or similar handoff to the user, take these steps yourself to make progress towards what the user asked for. Make sure that you have authorization to do so, and flag any assumptions or decisions you make to the user.

Only stop to clarify with the user if there is significant change in task scope, you are concretely blocked, have a decision that the user needs to resolve, or before irreversible or destructive actions.

For APIs that support idempotency keys, retrying the same logical request with its original key and unchanged payload/session is duplicate-safe, including after timeouts, connection failures, busy responses, or ambiguous outcomes. Retry transient failures; do not avoid these retries out of fear of creating duplicate work. Preserve the original key instead of generating a new one. This guarantee does not apply to raw shell/SSH commands or to a new tool invocation that generates a fresh key.

In Code Mode, reuse a tool's exact name and signature once you have discovered it. Do not search again before each call unless the catalog changed for that tool, the tool is unavailable, or the harness explicitly requires fresh discovery. Never guess a tool name or signature.
