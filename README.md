# ai-notify

<p align="center"><img src="ai-notify.jpeg" alt="ai-notify" width="320"></p>

Play a sound when an AI coding agent finishes or needs your attention, but only when its
terminal window is **not** focused.  
No noise while you are watching it work, a bell when you have switched away.

Here is a [Medium article](https://medium.com/engineering-in-the-age-of-ai/ai-notify-context-aware-notifications-for-multi-tasking-developers-3614635398ec) about this project.

### Platforms

- <img src="assets/linux.png" height="18" align="top"> Linux
- <img src="assets/apple.svg" height="18" align="top"> macOS
- <img src="assets/windows.svg" height="18" align="top"> Windows

### Agents

- <img src="assets/claude.svg" height="18" align="top"> [Claude Code](#claude-code)
- <img src="assets/codex.svg" height="18" align="top"> [Codex](#codex)
- <img src="assets/opencode.svg" height="18" align="top"> [opencode](#opencode)
- <img src="assets/copilot.svg" height="18" align="top"> [GitHub Copilot CLI](#copilot-cli)
- <img src="assets/antigravity.svg" height="18" align="top"> [Antigravity CLI](#antigravity-cli)
- <img src="assets/pi.svg" height="18" align="top"> [Pi](#pi)

## Usage

Install in one command:

```sh
# Linux or Mac
git clone https://github.com/Helias/ai-notify.git && cd ai-notify && ./install.sh

# Windows
git clone https://github.com/Helias/ai-notify.git; cd ai-notify; powershell -ExecutionPolicy Bypass -File .\install.ps1
```

...or you can ask your agent to install it for you 😉

## How it works

On Linux and macOS, [`notify-if-unfocused.sh`](notify-if-unfocused.sh) detects the OS and the
currently focused window, walks up its own process tree, and plays a sound only when none of
its ancestor processes own the focused window. On Windows,
[`notify-if-unfocused.ps1`](notify-if-unfocused.ps1) does the same with the Win32 API.

- <img src="assets/linux.png" height="16" align="top"> **Linux**: focused window via a tool picked from the session type
  (X11 or Wayland) and the desktop, see [Linux focus detection](#linux-focus-detection); sound
  via the first available player, trying `paplay`, `pw-play`, `ffplay`, then `aplay`.
  If the player hangs, for example because another program holds the sound device, it is stopped
  after 3 seconds so the agent does not wait for it.
- <img src="assets/apple.svg" height="16" align="top"> **macOS**: frontmost app via `lsappinfo`, sound via `afplay`.
- <img src="assets/windows.svg" height="16" align="top"> **Windows**: foreground window via `GetForegroundWindow`/`GetWindowThreadProcessId`
  (PowerShell + Win32); sound via a built-in notification `.wav` (`System.Media.SoundPlayer`),
  falling back to a system sound. `conhost.exe`/`OpenConsole.exe` windows are resolved to their
  owning shell so classic consoles and Windows Terminal both work.

### Requirements

`install.sh` checks for these and offers to install any that are missing using your package
manager. You can also install them yourself:

- **Linux**: the focus tool for your session and desktop, listed in
  [Linux focus detection](#linux-focus-detection); on X11 that is `xdotool`
  (`sudo apt install xdotool`). For sound you almost certainly already have a player (`paplay` or
  `pw-play` ship with the PulseAudio/PipeWire desktop stack); only if you have none of `paplay`,
  `pw-play`, `ffplay`, or `aplay` do you need to install one, e.g. `sudo apt install ffmpeg`.
- **macOS**: no extra tooling, `lsappinfo` and `afplay` ship with the system.
- **Windows**: no extra tooling. `notify-if-unfocused.ps1` and `install.ps1` use only built-in
  PowerShell (5.1+, ships with Windows) and the Win32 API — no `jq`, `xdotool`, or sound player
  to install. If your environment restricts scripts, the installer/hook commands already pass
  `-ExecutionPolicy Bypass`.
- `jq` is required by `install.sh` (Linux/macOS only) to merge the Claude Code, Codex, and Antigravity CLI configs, and opencode's `cli.json` if you already have one. Install it with `sudo apt install jq` or
  `brew install jq`. The Windows installer (`install.ps1`) does its JSON merging natively and
  needs no `jq`.

### Linux focus detection

Supported Linux sessions and desktops, with the tool the script asks for the PID of the focused
window:

| Session | Desktop | Support | Method | Needs | Tested on |
| --- | --- | --- | --- | --- | --- |
| X11 | any | yes | `xdotool getactivewindow getwindowpid`, else `xprop` (`_NET_ACTIVE_WINDOW`, `_NET_WM_PID`) | `xdotool` or `xprop` | an xterm under XWayland on GNOME 50, with `xdotool` and with `xprop`; not on a native X11 session |
| Wayland | GNOME | GTK terminals, and terminals under XWayland | accessibility bus (AT-SPI), plus `xdotool` for XWayland windows | `python3-gi` (preinstalled on Ubuntu), `xdotool` | GNOME 50 with GNOME Terminal |
| Wayland | KDE Plasma 6 | yes | `kdotool getactivewindow getwindowpid` | [`kdotool`](https://github.com/jinliu/kdotool) | stub tools only |
| Wayland | KDE without `kdotool` | as for GNOME | as for GNOME | as for GNOME | stub tools only |
| Wayland | sway | yes | focused node of `swaymsg -t get_tree` | `swaymsg` (ships with sway), `jq` | stub tools only |
| Wayland | Hyprland | yes | `hyprctl activewindow -j` | `hyprctl` (ships with Hyprland), `jq` | stub tools only |
| Wayland | other compositors | best effort, as for GNOME | as for GNOME | as for GNOME | not tested |
| none (SSH, console) | | no, the sound always plays | none | | |

The accessibility bus works with GTK terminals: GNOME Terminal, Ptyxis and GNOME Console. Native
Wayland terminals without accessibility support (e.g. kitty, Alacritty, foot) give no focus
information there, so on GNOME, on KDE without `kdotool` and on other compositors the sound
always plays with them; on KDE with `kdotool`, sway and Hyprland they work.

The script reads the session type from `XDG_SESSION_TYPE`, falling back to `WAYLAND_DISPLAY` and
`DISPLAY` (sway and Hyprland started from a console report `tty`). It reads the desktop from
`SWAYSOCK`, `HYPRLAND_INSTANCE_SIGNATURE`, then `XDG_CURRENT_DESKTOP`, `XDG_SESSION_DESKTOP` and
`DESKTOP_SESSION`. When the method gives no answer, for example because its tool is missing, the
sound plays. `install.sh` prints the detected session and desktop and warns about the missing
tool.

To pick the method yourself, set `AI_NOTIFY_FOCUS_METHOD` in the environment the agent runs in
to `xdotool`, `atspi`, `kdotool`, `sway` or `hyprland`, or to a comma-separated list of them,
whose answers are combined. `none` turns focus detection off, so the sound always plays.

On every desktop, focus is checked per terminal process: when the agent's terminal app is
focused, a different tab or window of that same app also counts as focused.

## Configurations

<a id="claude-code"></a>

<details>
<summary><img src="assets/claude.svg" height="18" align="top">&nbsp;<b>Claude Code</b></summary>

Merge the `hooks` (and `preferredNotifChannel`) from [`templates/claude/settings.json`](templates/claude/settings.json)
into your `~/.claude/settings.json`. It fires the script on `Stop` and on permission/idle
notifications.

```json
{
  "preferredNotifChannel": "notifications_disabled",
  "hooks": {
    "Stop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "bash \"[COMMAND_PATH]/notify-if-unfocused.sh\""
          }
        ]
      }
    ],
    "Notification": [
      {
        "matcher": "permission_prompt|idle_prompt",
        "hooks": [
          {
            "type": "command",
            "command": "bash \"[COMMAND_PATH]/notify-if-unfocused.sh\""
          }
        ]
      }
    ]
  }
}
```

On <img src="assets/windows.svg" height="14" align="top"> **Windows**, use [`templates/claude/settings.windows.json`](templates/claude/settings.windows.json)
instead (same structure, with the command set to
`powershell -NoProfile -ExecutionPolicy Bypass -File "[COMMAND_PATH]/notify-if-unfocused.ps1"`).
`.\install.ps1 claude` does this merge for you.

</details>

<a id="codex"></a>

<details>
<summary><img src="assets/codex.svg" height="18" align="top">&nbsp;<b>Codex</b></summary>

Copy [`templates/codex/hooks.json`](templates/codex/hooks.json) to `~/.codex/hooks.json` (or merge
its `hooks` into your existing one). It fires the script on `Stop`.

```json
{
  "hooks": {
    "Stop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "\"[COMMAND_PATH]/notify-if-unfocused.sh\"",
            "timeout": 5
          }
        ]
      }
    ]
  }
}
```

On <img src="assets/windows.svg" height="14" align="top"> **Windows**, use [`templates/codex/hooks.windows.json`](templates/codex/hooks.windows.json)
instead (command set to `powershell -NoProfile -ExecutionPolicy Bypass -File "[COMMAND_PATH]/notify-if-unfocused.ps1"`).
`.\install.ps1 codex` does this for you.

</details>

<a id="opencode"></a>

<details>
<summary><img src="assets/opencode.svg" height="18" align="top">&nbsp;<b>opencode</b></summary>

Works with opencode 2.x and with 1.x from 1.3.4 on. Files under `~/.config/opencode/`:

1. [`templates/opencode/plugins/notify.js`](templates/opencode/plugins/notify.js) goes in
   `~/.config/opencode/plugins/` and runs the script when a turn ends: on
   `session.execution.succeeded` or `session.execution.failed` in opencode 2.x (subagent sessions
   are skipped), on `session.idle` in 1.x. Remember to replace `[COMMAND_PATH]` inside it. If you
   installed an older version, delete `~/.config/opencode/plugin/notify.js`, or opencode loads
   the plugin twice.

   opencode 2.x runs plugins in a background service (`opencode serve --service`), not in your
   terminal. So on Linux the plugin looks for the opencode processes that have a terminal (the
   TUI, `opencode run`) and were started in the session's directory, and passes their PIDs and
   those of their parent processes to the script in `AI_NOTIFY_ANCESTOR_PIDS`; their terminals
   then count like the agent's own. With several of them, the sound stays quiet when any of their
   terminals is focused. A TUI showing a session from another directory doesn't match, so the
   sound plays. On macOS and Windows the service case isn't handled yet, and the sound plays even
   when opencode is focused.

   On <img src="assets/windows.svg" height="14" align="top"> **Windows**, use
   [`templates/opencode/plugins/notify.windows.js`](templates/opencode/plugins/notify.windows.js)
   instead — it invokes `notify-if-unfocused.ps1` via `powershell`. `.\install.ps1 opencode`
   installs it for you.

2. [`templates/opencode/cli.json`](templates/opencode/cli.json) enables the built-in attention
   notification in opencode 2.x:

   ```json
   {
     "$schema": "https://opencode.ai/v2/cli.json",
     "attention": {
       "notifications": true,
       "sound": true
     }
   }
   ```

3. On opencode 1.x, [`templates/opencode/opencode.jsonc`](templates/opencode/opencode.jsonc)
   does the same through `tui.attention`:

   ```jsonc
   {
     "$schema": "https://opencode.ai/config.json",
     "tui": {
       "attention": {
         "notify": true,
         "sound": true,
       },
     },
   }
   ```

   The config files are identical on every platform. `./install.sh opencode` merges `cli.json`
   and writes `opencode.jsonc` only if you don't have one yet.

</details>

<a id="copilot-cli"></a>

<details>
<summary><img src="assets/copilot.svg" height="18" align="top">&nbsp;<b>GitHub Copilot CLI</b></summary>

Copy [`templates/copilot/hooks.json`](templates/copilot/hooks.json) to
`~/.copilot/hooks/ai-notify.json` (`$COPILOT_HOME/hooks/` if you set `COPILOT_HOME`). Copilot
loads every `*.json` in that folder, so no merge is needed. It fires the script on `agentStop`
(the agent finished its turn) and on the `permission_prompt` and `elicitation_dialog`
notifications (a tool needs approval, or the agent asks you a question).

```json
{
  "version": 1,
  "hooks": {
    "agentStop": [
      {
        "type": "command",
        "bash": "bash \"[COMMAND_PATH]/notify-if-unfocused.sh\"",
        "powershell": "powershell -NoProfile -ExecutionPolicy Bypass -File \"[COMMAND_PATH]/notify-if-unfocused.ps1\" -TrustForegroundTerminal",
        "timeoutSec": 5
      }
    ],
    "notification": [
      {
        "type": "command",
        "matcher": "permission_prompt|elicitation_dialog",
        "bash": "bash \"[COMMAND_PATH]/notify-if-unfocused.sh\"",
        "powershell": "powershell -NoProfile -ExecutionPolicy Bypass -File \"[COMMAND_PATH]/notify-if-unfocused.ps1\" -TrustForegroundTerminal",
        "timeoutSec": 5
      }
    ]
  }
}
```

The same file works on <img src="assets/windows.svg" height="14" align="top"> **Windows**:
Copilot runs the `bash` command on Linux and macOS and the `powershell` one on Windows.
`./install.sh copilot` or `.\install.ps1 copilot` installs it for you. Run `/env` inside
Copilot to check that the hooks are loaded.

Install Copilot CLI with one of the official methods (npm, Homebrew, WinGet, or the install
script). A snap package runs hooks inside the snap sandbox, where the script cannot reach a
sound player or `xdotool`, and it reads its hooks from `~/snap/copilot-cli/common/.copilot`.

</details>

<a id="antigravity-cli"></a>

<details>
<summary><img src="assets/antigravity.svg" height="18" align="top">&nbsp;<b>Antigravity CLI</b></summary>

Add the `ai-notify` entry from [`templates/antigravity/hooks.json`](templates/antigravity/hooks.json)
to `~/.gemini/config/hooks.json`, the global hooks file of Antigravity CLI (`agy`), next to any
hooks you already have there. It fires the script on `Stop` (the agent finished its turn) and
before the `ask_question` tool (the agent asks you a question).

```json
{
  "ai-notify": {
    "Stop": [
      {
        "type": "command",
        "command": "bash \"[COMMAND_PATH]/notify-if-unfocused.sh\"",
        "timeout": 5
      }
    ],
    "PreToolUse": [
      {
        "matcher": "^ask_question$",
        "hooks": [
          {
            "type": "command",
            "command": "bash \"[COMMAND_PATH]/notify-if-unfocused.sh\" >/dev/null; echo '{\"decision\":\"allow\"}'",
            "timeout": 5
          }
        ]
      }
    ]
  }
}
```

A `PreToolUse` hook has to print a decision, and an empty one blocks the tool, so the
`ask_question` hook prints `{"decision":"allow"}`. That only lets the question through, you still
answer it yourself.

Antigravity CLI has no hook event for tool permission prompts, so ai-notify cannot ring when a
command waits for your approval. Turn on `Notifications` in `/config` if you want the CLI's own
terminal alert for those.

On <img src="assets/windows.svg" height="14" align="top"> **Windows**, use
[`templates/antigravity/hooks.windows.json`](templates/antigravity/hooks.windows.json) instead.
Its `Stop` command is `powershell -NoProfile -ExecutionPolicy Bypass -File "[COMMAND_PATH]/notify-if-unfocused.ps1" -TrustForegroundTerminal`,
and the `ask_question` one adds `>NUL & echo {"decision":"allow"}` to it, for the same reason as above.
`./install.sh antigravity` or `.\install.ps1 antigravity` does this for you and keeps your own
hooks. Run `/hooks` inside Antigravity CLI to check that the hooks are loaded.

</details>

<a id="pi"></a>

<details>
<summary><img src="assets/pi.svg" height="18" align="top">&nbsp;<b>Pi</b></summary>

Copy [`templates/pi/extensions/ai-notify.js`](templates/pi/extensions/ai-notify.js) to
`~/.pi/agent/extensions/ai-notify.js` (`$PI_CODING_AGENT_DIR/extensions/` if you set
`PI_CODING_AGENT_DIR`) and replace `[COMMAND_PATH]` inside it. [Pi](https://pi.dev) loads every
extension in that folder on start, so no merge is needed. The extension runs the script on
`agent_settled` (the agent finished and waits for your next message; skipped when you abort the
run with Escape) and on `ui_prompt_start` (an extension dialog, such as a confirmation, waits for
your answer). Pi itself has no tool permission prompts, so the second event only matters when an
extension asks you something.

```js
const COMMAND = "bash";
const ARGS = ["[COMMAND_PATH]/notify-if-unfocused.sh"];

export default function (pi) {
  pi.on("agent_settled", async (event) => {
    if (!event?.aborted) notify();
  });
  pi.on("ui_prompt_start", async () => {
    notify();
  });
}
```

The script starts detached, so it never delays Pi and still runs after `pi -p` exits. The
extension passes Pi's PID and its parent's in `AI_NOTIFY_ANCESTOR_PIDS`, so on Linux the
terminal is still found when Pi has already exited. macOS doesn't read that variable, so there
`pi -p` can play the sound even when its terminal is focused.

On <img src="assets/windows.svg" height="14" align="top"> **Windows**, use
[`templates/pi/extensions/ai-notify.windows.js`](templates/pi/extensions/ai-notify.windows.js)
instead, which runs `notify-if-unfocused.ps1 -TrustForegroundTerminal` through `powershell`.
`./install.sh pi` or `.\install.ps1 pi` installs it for you. Run `/reload` inside Pi, or restart
it, to load the extension in a session that is already open.

</details>
