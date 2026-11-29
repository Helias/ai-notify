import { spawn } from "node:child_process";

const COMMAND = "[COMMAND_PATH]/notify-if-unfocused.sh";
const ARGS = [];

// detached: `opencode run` stops its private server right after the turn ends and SIGTERMs the
// server's process group, which would kill the script before it plays the sound.
const notify = () =>
  new Promise((resolve) => {
    const child = spawn(COMMAND, ARGS, { stdio: "ignore", detached: true });
    child.on("error", resolve);
    child.on("exit", resolve);
  });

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
        await notify();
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
