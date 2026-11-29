#!/usr/bin/env bash
set -euo pipefail

# Absolute path to this repo, used as [COMMAND_PATH] in the installed configs.
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

CLAUDE_DST="$HOME/.claude/settings.json"
CODEX_DST="$HOME/.codex/hooks.json"
OPENCODE_CONFIG_DST="$HOME/.config/opencode/opencode.jsonc"
OPENCODE_CLI_DST="$HOME/.config/opencode/cli.json"
OPENCODE_PLUGIN_DST="$HOME/.config/opencode/plugins/notify.js"
OPENCODE_LEGACY_PLUGIN="$HOME/.config/opencode/plugin/notify.js"
COPILOT_DST="${COPILOT_HOME:-$HOME/.copilot}/hooks/ai-notify.json"
ANTIGRAVITY_DST="$HOME/.gemini/config/hooks.json"
PI_DST="${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}/extensions/ai-notify.js"

has_jq() { command -v jq >/dev/null 2>&1; }

# Package name for a command (matches the command except where they differ).
pkg_for() {
  case "$1" in
    ffplay) echo ffmpeg ;;
    *)      echo "$1" ;;
  esac
}

# Install-command prefix for the first package manager found, or empty.
pkg_install_cmd() {
  if command -v brew    >/dev/null 2>&1; then echo "brew install";              return; fi
  if command -v apt-get >/dev/null 2>&1; then echo "sudo apt install -y";       return; fi
  if command -v dnf     >/dev/null 2>&1; then echo "sudo dnf install -y";       return; fi
  if command -v pacman  >/dev/null 2>&1; then echo "sudo pacman -S --noconfirm"; return; fi
  if command -v zypper  >/dev/null 2>&1; then echo "sudo zypper install -y";    return; fi
  echo ""
}

# Check that each given command exists; offer to install any that are missing.
# Returns nonzero if any are still missing afterwards.
ensure_deps() {
  local cmd missing=()
  for cmd in "$@"; do
    command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
  done
  [ ${#missing[@]} -eq 0 ] && return 0

  local pkgs=()
  for cmd in "${missing[@]}"; do
    pkgs+=("$(pkg_for "$cmd")")
  done

  echo "Missing tools: ${missing[*]}"
  local prefix; prefix="$(pkg_install_cmd)"
  if [ -z "$prefix" ]; then
    echo "  No known package manager found. Install manually: ${pkgs[*]}" >&2
    return 1
  fi

  local cmdline="$prefix ${pkgs[*]}"
  printf '  Install now with "%s"? [y/N] ' "$cmdline"
  local reply=""
  read -r reply </dev/tty 2>/dev/null || read -r reply 2>/dev/null || reply=""
  case "$reply" in
    y|Y|yes|Yes) eval "$cmdline" || true ;;
    *) echo "  Skipped. Install manually: $cmdline" >&2; return 1 ;;
  esac

  missing=()
  for cmd in "$@"; do
    command -v "$cmd" >/dev/null 2>&1 || missing+=("$cmd")
  done
  [ ${#missing[@]} -eq 0 ]
}

backup() {
  local f="$1"
  [ -e "$f" ] || return 0
  local b="$f.bak.$(date +%Y%m%d%H%M%S)"
  cp "$f" "$b"
  echo "  backed up existing $f -> $b"
}

# Render a source file with [COMMAND_PATH] replaced, to stdout. The templates wrap the
# placeholder in shell double quotes, so paths with spaces work; a path containing ", $, ` or \
# still breaks the rendered commands.
render() {
  local src_sed; src_sed=$(printf '%s' "$SRC" | sed 's/[\\&#]/\\&/g')
  sed "s#\[COMMAND_PATH\]#$src_sed#g" "$1"
}

# jq filter for Antigravity's hooks.json, which maps hook names to their events: replace only
# the "ai-notify" entry, so the user's own named hooks stay and re-runs are idempotent.
ANTIGRAVITY_MERGE='.[0] + .[1]'

# Install a JSON config: deep-merge into an existing target with jq (new keys win), or with
# the jq filter given as 3rd arg. Never overwrites: if the target cannot be parsed as JSON,
# it is left untouched.
install_json() {
  local src="$1" dst="$2" filter="${3:-.[0] * .[1]}"
  mkdir -p "$(dirname "$dst")"
  local rendered; rendered="$(render "$src")"

  if [ -e "$dst" ]; then
    local merged
    if ! merged="$(printf '%s' "$rendered" | jq -s "$filter" "$dst" - 2>/dev/null)"; then
      echo "  ERROR: $dst is not valid JSON; leaving it untouched. Merge from $src manually." >&2
      return 0
    fi
    backup "$dst"
    printf '%s\n' "$merged" > "$dst"
    echo "  merged into $dst"
  else
    printf '%s\n' "$rendered" > "$dst"
    echo "  wrote $dst"
  fi
}

# Install a plain file (no JSON merge): back up then overwrite.
install_file() {
  local src="$1" dst="$2"
  mkdir -p "$(dirname "$dst")"
  backup "$dst"
  render "$src" > "$dst"
  echo "  wrote $dst"
}

# Decide which agent configs to install. Honors CLI args (e.g. `./install.sh claude opencode`
# or `all`); otherwise prompts. Sets DO_CLAUDE / DO_CODEX / DO_OPENCODE / DO_COPILOT /
# DO_ANTIGRAVITY / DO_PI.
DO_CLAUDE=0 DO_CODEX=0 DO_OPENCODE=0 DO_COPILOT=0 DO_ANTIGRAVITY=0 DO_PI=0
select_all() { DO_CLAUDE=1; DO_CODEX=1; DO_OPENCODE=1; DO_COPILOT=1; DO_ANTIGRAVITY=1; DO_PI=1; }

# " (found)" when the agent's command is on PATH, so the menu shows what is installed.
found() { command -v "$1" >/dev/null 2>&1 && printf ' (found)'; }

select_targets() {
  local choice=""
  if [ "$#" -gt 0 ]; then
    choice="$*"
  else
    echo "Which agent configs do you want to install?"
    echo "  1) Claude Code$(found claude)"
    echo "  2) Codex$(found codex)"
    echo "  3) opencode$(found opencode)"
    echo "  4) GitHub Copilot CLI$(found copilot)"
    echo "  5) Antigravity CLI$(found agy)"
    echo "  6) Pi$(found pi)"
    echo "  7) All"
    printf 'Choose (e.g. 1 3, or 7 for all) [7]: '
    read -r choice </dev/tty 2>/dev/null || read -r choice 2>/dev/null || choice=""
    [ -z "$choice" ] && choice="7"
  fi

  local c
  for c in $(printf '%s' "$choice" | tr ',' ' '); do
    case "$c" in
      1|claude|claude-code|claudecode) DO_CLAUDE=1 ;;
      2|codex)                         DO_CODEX=1 ;;
      3|opencode)                      DO_OPENCODE=1 ;;
      4|copilot|copilot-cli)           DO_COPILOT=1 ;;
      5|antigravity|agy)               DO_ANTIGRAVITY=1 ;;
      6|pi)                            DO_PI=1 ;;
      7|all|a)                         select_all ;;
      *) echo "  Ignoring unknown choice: $c" >&2 ;;
    esac
  done

  if [ "$DO_CLAUDE$DO_CODEX$DO_OPENCODE$DO_COPILOT$DO_ANTIGRAVITY$DO_PI" = "000000" ]; then
    echo "Nothing selected; defaulting to All."
    select_all
  fi
}

echo "Installing ai-notify from: $SRC"

select_targets "$@"

# jq is needed only to merge the JSON configs (Claude/Codex/Antigravity); xdotool is a Linux
# runtime dep of notify-if-unfocused.sh. A sound player is also needed on Linux, but desktops
# almost always already have one (paplay/pw-play), so only offer to install ffmpeg if none is
# present.
reqs=()
{ [ "$DO_CLAUDE" = 1 ] || [ "$DO_CODEX" = 1 ] || [ "$DO_ANTIGRAVITY" = 1 ]; } && reqs+=(jq)
[ "$(uname -s)" = "Darwin" ] || reqs+=(xdotool)
# The focus check depends on the session and desktop, detected by sourcing the script itself.
# xdotool covers X11 and XWayland windows everywhere; sway and Hyprland also need jq.
SESSION="" DESKTOP=""
if [ "$(uname -s)" != "Darwin" ]; then
  # shellcheck source=/dev/null
  . "$SRC/notify-if-unfocused.sh"
  SESSION="$(session_type)"
  DESKTOP="$(desktop_name)"
  echo "Focus detection: ${SESSION:-no graphical} session, ${DESKTOP} desktop."
  case "$SESSION/$DESKTOP" in
    wayland/sway|wayland/hyprland) [[ " ${reqs[*]} " == *" jq "* ]] || reqs+=(jq) ;;
  esac
fi
[ ${#reqs[@]} -gt 0 ] && { ensure_deps "${reqs[@]}" || true; }

if [ "$(uname -s)" != "Darwin" ] \
   && ! command -v paplay >/dev/null 2>&1 && ! command -v pw-play >/dev/null 2>&1 \
   && ! command -v ffplay >/dev/null 2>&1 && ! command -v aplay  >/dev/null 2>&1; then
  echo "No sound player found (paplay, pw-play, ffplay, or aplay)."
  ensure_deps ffplay || true
fi

if { [ "$DO_CLAUDE" = 1 ] || [ "$DO_CODEX" = 1 ] || [ "$DO_ANTIGRAVITY" = 1 ]; } && ! has_jq; then
  echo "ERROR: jq is required so existing JSON configs are merged, never overwritten." >&2
  exit 1
fi

chmod +x "$SRC/notify-if-unfocused.sh"

has_atspi() { python3 -c 'import gi; gi.require_version("Atspi", "2.0")' >/dev/null 2>&1; }

warn_atspi() {
  echo "Warning: python3 cannot load the Atspi bindings, so on this Wayland desktop the sound will"
  echo "  play even when the terminal is focused. Install them, e.g. on Debian/Ubuntu:"
  echo "  sudo apt install python3-gi gir1.2-atspi-2.0"
}

# Wayland has no common way to read the focused window; see the README for each desktop.
if [ "$(uname -s)" != "Darwin" ]; then
  case "$SESSION/$DESKTOP" in
    wayland/kde)
      if ! command -v kdotool >/dev/null 2>&1; then
        echo "Warning: kdotool not found. On KDE Plasma it is the reliable way to read the focused"
        echo "  window: https://github.com/jinliu/kdotool (some distributions package it, or run"
        echo "  'cargo install kdotool'). Without it the script falls back to the accessibility bus."
        has_atspi || warn_atspi
      fi ;;
    wayland/sway|wayland/hyprland)
      if [ "$DESKTOP" = sway ]; then tool=swaymsg; else tool=hyprctl; fi
      if ! command -v "$tool" >/dev/null 2>&1 || ! has_jq; then
        echo "Warning: on $DESKTOP the focused window is read with $tool and jq, and one is missing."
        echo "  The script falls back to the accessibility bus, which only GTK terminals support."
        has_atspi || warn_atspi
      fi ;;
    wayland/*)
      has_atspi || warn_atspi ;;
    "/"*)
      echo "Warning: no X11 or Wayland session detected, so the sound will always play."
      echo "  Run install.sh from a desktop terminal to check the focus tools for it." ;;
  esac
fi

if [ "$DO_CLAUDE" = 1 ]; then
  echo "Claude Code:"
  install_json "$SRC/templates/claude/settings.json" "$CLAUDE_DST"
fi

if [ "$DO_CODEX" = 1 ]; then
  echo "Codex:"
  install_json "$SRC/templates/codex/hooks.json" "$CODEX_DST"
fi

if [ "$DO_OPENCODE" = 1 ]; then
  echo "opencode:"
  # opencode.jsonc may contain comments, which jq cannot merge, so never touch an existing one.
  if [ -e "$OPENCODE_CONFIG_DST" ]; then
    echo "  $OPENCODE_CONFIG_DST exists; leaving it untouched. On opencode 1.x, merge the 'tui.attention' block from $SRC/templates/opencode/opencode.jsonc manually."
  else
    install_file "$SRC/templates/opencode/opencode.jsonc" "$OPENCODE_CONFIG_DST"
  fi
  # opencode 2.x reads the TUI attention settings from cli.json instead of opencode.jsonc.
  if has_jq; then
    install_json "$SRC/templates/opencode/cli.json" "$OPENCODE_CLI_DST"
  elif [ -e "$OPENCODE_CLI_DST" ]; then
    echo "  jq not found; leaving $OPENCODE_CLI_DST untouched. Merge the 'attention' block from $SRC/templates/opencode/cli.json manually."
  else
    install_file "$SRC/templates/opencode/cli.json" "$OPENCODE_CLI_DST"
  fi
  install_file "$SRC/templates/opencode/plugins/notify.js" "$OPENCODE_PLUGIN_DST"
  # Older installs used plugin/notify.js. Leaving it next to plugins/notify.js would load the
  # plugin twice, so move it aside (a .bak.* name is not picked up as a plugin).
  if [ -e "$OPENCODE_LEGACY_PLUGIN" ]; then
    backup "$OPENCODE_LEGACY_PLUGIN"
    rm -f "$OPENCODE_LEGACY_PLUGIN"
    echo "  removed old $OPENCODE_LEGACY_PLUGIN"
  fi
fi

if [ "$DO_COPILOT" = 1 ]; then
  echo "GitHub Copilot CLI:"
  # Copilot loads every *.json in its hooks dir, so ai-notify gets a file of its own.
  install_file "$SRC/templates/copilot/hooks.json" "$COPILOT_DST"
  # The snap runs hooks in its sandbox (no xdotool, no sound player) and reads them from its
  # own home, so the hook never sounds. VS Code's copilot shim also falls back to the snap.
  if [ -e /snap/bin/copilot ]; then
    echo "  Warning: the copilot-cli snap is installed. Its hooks cannot play a sound, and VS Code's"
    echo "  copilot shim launches it when no other Copilot CLI is on PATH. Remove it"
    echo "  (sudo snap remove copilot-cli) and install Copilot CLI with npm, Homebrew or the install script."
  fi
fi

if [ "$DO_ANTIGRAVITY" = 1 ]; then
  echo "Antigravity CLI:"
  install_json "$SRC/templates/antigravity/hooks.json" "$ANTIGRAVITY_DST" "$ANTIGRAVITY_MERGE"
fi

if [ "$DO_PI" = 1 ]; then
  echo "Pi:"
  # Pi auto-loads every extension in its extensions dir, so ai-notify gets a file of its own.
  install_file "$SRC/templates/pi/extensions/ai-notify.js" "$PI_DST"
fi

echo "Done."
