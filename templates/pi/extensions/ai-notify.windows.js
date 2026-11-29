import { spawn } from "node:child_process";

const COMMAND = "powershell";
const ARGS = ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "[COMMAND_PATH]/notify-if-unfocused.ps1", "-TrustForegroundTerminal"];

// Not awaited: Pi waits for agent_settled handlers before the next run starts.
const notify = () => {
  try {
    const child = spawn(COMMAND, ARGS, { stdio: "ignore", windowsHide: true });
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
