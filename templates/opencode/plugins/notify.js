import { spawn } from "node:child_process";
import { readdirSync, readFileSync, realpathSync } from "node:fs";

const COMMAND = "[COMMAND_PATH]/notify-if-unfocused.sh";
const ARGS = [];

// detached: `opencode run` stops its private server right after the turn ends and SIGTERMs the
// server's process group, which would kill the script before it plays the sound.
const notify = (env = process.env) =>
  new Promise((resolve) => {
    const child = spawn(COMMAND, ARGS, { stdio: "ignore", detached: true, env });
    child.on("error", resolve);
    child.on("exit", resolve);
  });

// opencode 2.x runs plugins in a background service that is not a child of any terminal, so the
// script's own ancestors never include the user's terminal. Instead, find the opencode clients
// that have a terminal (the TUI, `opencode run`) and were started in the session's directory, so
// the script can check their terminals. Reads /proc, so it finds nothing outside Linux.
const terminalClients = (directory) => {
  const pids = [];
  try {
    const wanted = realpathSync(directory);
    for (const pid of readdirSync("/proc")) {
      if (!/^\d+$/.test(pid) || Number(pid) === process.pid) continue;
      try {
        if (readFileSync(`/proc/${pid}/comm`, "utf8").trim() !== "opencode") continue;
        // Field 7 of /proc/<pid>/stat is tty_nr, 0 without a controlling terminal (the service).
        // The command name in field 2 may contain spaces, so count from its closing parenthesis.
        const stat = readFileSync(`/proc/${pid}/stat`, "utf8");
        if (Number(stat.slice(stat.lastIndexOf(")") + 2).split(" ")[4]) === 0) continue;
        if (realpathSync(`/proc/${pid}/cwd`) === wanted) pids.push(pid);
      } catch {}
    }
  } catch {}
  return pids;
};

// One default export serves both plugin APIs: opencode 2.x calls setup(), opencode 1.x
// (1.3.4 or newer) calls server().
export default {
  id: "ai-notify",

  // opencode 2.x has no session.idle event; a finished turn ends with session.execution.succeeded
  // or session.execution.failed. Subagent sessions (those with a parentID) are skipped so only the
  // top-level turn notifies.
  //
  // The service sets the plugin up once per directory it has opened, and every copy receives the
  // events of all sessions, so each copy handles only the sessions of its own directory.
  async setup(ctx) {
    const controller = new AbortController();
    (async () => {
      const types = ["session.execution.succeeded", "session.execution.failed"];
      for await (const event of ctx.event.subscribe({ types, signal: controller.signal })) {
        const session = await ctx.session.get({ sessionID: event.data.sessionID }).catch(() => undefined);
        if (session?.parentID) continue;
        const directory = session?.location?.directory;
        if (directory && ctx.location?.directory && directory !== ctx.location.directory) continue;
        const pids = directory ? terminalClients(directory) : [];
        await notify({ ...process.env, AI_NOTIFY_ANCESTOR_PIDS: pids.join(" ") });
      }
    })().catch(() => {});
    return () => controller.abort();
  },

  async server() {
    return {
      event: async ({ event }) => {
        if (event.type === "session.idle") await notify();
      },
    };
  },
};
