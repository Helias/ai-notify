import { spawn } from "node:child_process";

const COMMAND = "bash";
const ARGS = ["[COMMAND_PATH]/notify-if-unfocused.sh"];

// Detached and not awaited: Pi waits for agent_settled handlers before the next run starts, and
// `pi -p` exits right after the turn. Pi's PID and its parent's go in AI_NOTIFY_ANCESTOR_PIDS so
// that on Linux the terminal is still found when Pi is already gone (macOS ignores it).
const notify = () => {
  try {
    const env = { ...process.env, AI_NOTIFY_ANCESTOR_PIDS: `${process.pid} ${process.ppid}` };
    const child = spawn(COMMAND, ARGS, { stdio: "ignore", detached: true, env });
    child.on("error", () => {});
    child.unref();
  } catch {}
};

export default function (pi) {
  // agent_end can still be followed by a retry, compaction or queued message; agent_settled
  // is the final one. Skip aborted runs, the user just pressed Escape in the terminal.
  pi.on("agent_settled", async (event) => {
    if (!event?.aborted) notify();
  });

  // An extension dialog (confirm, select, input...) is waiting for the user.
  pi.on("ui_prompt_start", async () => {
    notify();
  });
}
