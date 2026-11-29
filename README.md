# ai-notify

<p align="center"><img src="ai-notify.jpeg" alt="ai-notify" width="320"></p>

Play a sound when an AI coding agent finishes or needs your attention, but only when its
terminal window is **not** focused.  
No noise while you are watching it work, a bell when you have switched away.

Here is a [Medium article](https://medium.com/engineering-in-the-age-of-ai/ai-notify-context-aware-notifications-for-multi-tasking-developers-3614635398ec) about this project.

<h3>Platforms: <img src="assets/linux.png" height="18" align="top"> Linux (Ubuntu), <img src="assets/apple.svg" height="18" align="top"> macOS, and <img src="assets/windows.svg" height="18" align="top"> Windows</h3>
<h3>Agents: <img src="assets/claude.svg" height="18" align="top"> <a href="#claude-code">Claude Code</a>, <img src="assets/codex.svg" height="18" align="top"> <a href="#codex">Codex</a>, and <img src="assets/opencode.svg" height="18" align="top"> <a href="#opencode">opencode</a></h3>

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
- <img src="assets/apple.svg" height="16" align="top"> **macOS**: frontmost app via `osascript`, sound via `afplay`.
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
- **macOS**: no extra tooling, `osascript` and `afplay` ship with the system.
- **Windows**: no extra tooling. `notify-if-unfocused.ps1` and `install.ps1` use only built-in
  PowerShell (5.1+, ships with Windows) and the Win32 API — no `jq`, `xdotool`, or sound player
  to install. If your environment restricts scripts, the installer/hook commands already pass
  `-ExecutionPolicy Bypass`.
- `jq` is required by `install.sh` (Linux/macOS only). Install it with `sudo apt install jq` or
  `brew install jq`. The Windows installer (`install.ps1`) does its JSON merging natively and
  needs no `jq`.

### Linux focus detection

The script reads the session type from `XDG_SESSION_TYPE`, falling back to `WAYLAND_DISPLAY` and
`DISPLAY` (sway and Hyprland started from a console report `tty`). It reads the desktop from
`SWAYSOCK`, `HYPRLAND_INSTANCE_SIGNATURE`, then `XDG_CURRENT_DESKTOP`, `XDG_SESSION_DESKTOP` and
`DESKTOP_SESSION`. Then it asks the matching tool for the PID of the focused window:

| Session | Desktop | Method | Needs |
| --- | --- | --- | --- |
| X11 | any | `xdotool getactivewindow getwindowpid`, else `xprop` (`_NET_ACTIVE_WINDOW`, `_NET_WM_PID`) | `xdotool` or `xprop` |
| Wayland | GNOME | accessibility bus (AT-SPI), plus `xdotool` for XWayland windows | `python3-gi gir1.2-atspi-2.0` (preinstalled on Ubuntu), `xdotool` |
| Wayland | KDE Plasma 6 | `kdotool getactivewindow getwindowpid` | [`kdotool`](https://github.com/jinliu/kdotool) |
| Wayland | KDE without `kdotool` | as for GNOME | as for GNOME |
| Wayland | sway | focused node of `swaymsg -t get_tree` | `swaymsg` (ships with sway), `jq` |
| Wayland | Hyprland | `hyprctl activewindow -j` | `hyprctl` (ships with Hyprland), `jq` |
| Wayland | other | as for GNOME | as for GNOME |
| none (SSH, console) | | none, the sound always plays | |

When the method gives no answer, for example because its tool is missing, the sound plays.
`install.sh` prints the detected session and desktop and warns about the missing tool.

The accessibility bus works with GTK terminals: GNOME Terminal (tested on GNOME 50), Ptyxis and
GNOME Console. With a native Wayland terminal that has no accessibility support (e.g. kitty,
Alacritty, foot) on GNOME or an unknown compositor, no focus information is available and the
sound always plays; terminals running under XWayland work through `xdotool`.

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
            "command": "bash [COMMAND_PATH]/notify-if-unfocused.sh"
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
            "command": "bash [COMMAND_PATH]/notify-if-unfocused.sh"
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
            "command": "[COMMAND_PATH]/notify-if-unfocused.sh",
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

Two files under `~/.config/opencode/`:

1. [`templates/opencode/opencode.jsonc`](templates/opencode/opencode.jsonc) enables the built-in
   attention notification:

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

2. [`templates/opencode/plugin/notify.js`](templates/opencode/plugin/notify.js) runs the script on
   `session.idle`. Remember to replace `[COMMAND_PATH]` inside it.

   On <img src="assets/windows.svg" height="14" align="top"> **Windows**, use
   [`templates/opencode/plugin/notify.windows.js`](templates/opencode/plugin/notify.windows.js)
   instead — it invokes `notify-if-unfocused.ps1` via `powershell`. `.\install.ps1 opencode`
   installs it for you. (`opencode.jsonc` is identical on every platform.)

</details>
