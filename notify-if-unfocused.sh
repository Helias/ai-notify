#!/usr/bin/env bash

# Play through the first available player. paplay/pw-play ship with the PulseAudio/PipeWire
# stack already present on desktops, so most users need no extra install; ffplay (ffmpeg) and
# aplay are fallbacks. aplay handles WAV only, so it gets a WAV sound.
play_sound() {
  local oga=/usr/share/sounds/freedesktop/stereo/bell.oga
  local wav=/usr/share/sounds/alsa/Front_Center.wav

  if command -v paplay >/dev/null 2>&1; then
    paplay "$oga" >/dev/null 2>&1 && return
  fi
  if command -v pw-play >/dev/null 2>&1; then
    pw-play "$oga" >/dev/null 2>&1 && return
  fi
  if command -v ffplay >/dev/null 2>&1; then
    timeout 3s ffplay -nodisp -autoexit -loglevel quiet "$oga" >/dev/null 2>&1 && return
  fi
  if command -v aplay >/dev/null 2>&1; then
    aplay "$wav" >/dev/null 2>&1 && return
  fi
}

# Focus detectors. Each prints the PIDs that own the focused window, one per line, and prints
# nothing when its tool is missing or has no answer.

# X11, and XWayland windows on a Wayland session. On GNOME Wayland the active X window is a
# pid-less dummy while a native Wayland window is focused, so it never reports a stale PID.
focused_pids_xdotool() {
  if command -v xdotool >/dev/null 2>&1; then
    xdotool getactivewindow getwindowpid 2>/dev/null || :
    return 0
  fi
  command -v xprop >/dev/null 2>&1 || return 0
  local win
  win=$(xprop -root _NET_ACTIVE_WINDOW 2>/dev/null | sed -n 's/.*# \(0x[0-9a-fA-F]*\).*/\1/p')
  [ -n "$win" ] || return 0
  xprop -id "$win" _NET_WM_PID 2>/dev/null | sed -n 's/.* = \([0-9][0-9]*\).*/\1/p'
}

# Accessibility bus (AT-SPI), for native Wayland windows. GTK apps (gnome-terminal, Ptyxis,
# GNOME Console) mark their focused window ACTIVE there; terminals without accessibility support
# print nothing. Some apps keep a stale ACTIVE window, which is harmless as long as the stale app
# is not one of the agent's ancestors.
focused_pids_atspi() {
  command -v python3 >/dev/null 2>&1 || return 0
  timeout 2s python3 - 2>/dev/null <<'PY' || :
import gi
gi.require_version("Atspi", "2.0")
from gi.repository import Atspi

Atspi.set_timeout(500, 1000)
desktop = Atspi.get_desktop(0)
for i in range(desktop.get_child_count()):
    try:
        app = desktop.get_child_at_index(i)
        for j in range(app.get_child_count()):
            win = app.get_child_at_index(j)
            if win and win.get_state_set().contains(Atspi.StateType.ACTIVE):
                print(app.get_process_id(), flush=True)
                break
    except Exception:
        pass
PY
}

# KDE Plasma 6 (Wayland or X11): kdotool runs a throwaway KWin script over D-Bus.
focused_pids_kdotool() {
  command -v kdotool >/dev/null 2>&1 || return 0
  timeout 2s kdotool getactivewindow getwindowpid 2>/dev/null || :
}

focused_pids_sway() {
  command -v swaymsg >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 || return 0
  timeout 2s swaymsg -t get_tree 2>/dev/null \
    | jq -r '.. | objects | select(.focused? == true) | .pid // empty' 2>/dev/null || :
}

focused_pids_hyprland() {
  command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 || return 0
  timeout 2s hyprctl activewindow -j 2>/dev/null | jq -r '.pid // empty' 2>/dev/null || :
}

# x11, wayland, or empty when there is no graphical session (e.g. SSH). XDG_SESSION_TYPE is
# "tty" when sway or Hyprland is started from a console, so anything but x11/wayland falls back
# to the display variables.
session_type() {
  case "${XDG_SESSION_TYPE:-}" in
    x11|wayland) echo "$XDG_SESSION_TYPE"; return ;;
  esac
  if [ -n "${WAYLAND_DISPLAY:-}${SWAYSOCK:-}${HYPRLAND_INSTANCE_SIGNATURE:-}" ]; then
    echo wayland
  elif [ -n "${DISPLAY:-}" ]; then
    echo x11
  fi
}

# gnome, kde, sway, hyprland, or other. XDG_CURRENT_DESKTOP is a colon list like "ubuntu:GNOME".
desktop_name() {
  [ -n "${SWAYSOCK:-}" ] && { echo sway; return; }
  [ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && { echo hyprland; return; }
  local d
  d=$(printf '%s:%s:%s' "${XDG_CURRENT_DESKTOP:-}" "${XDG_SESSION_DESKTOP:-}" "${DESKTOP_SESSION:-}" \
    | tr '[:upper:]' '[:lower:]')
  case "$d" in
    *gnome*|*unity*)   echo gnome ;;
    *kde*|*plasma*)    echo kde ;;
    *sway*)            echo sway ;;
    *hyprland*)        echo hyprland ;;
    *)                 echo other ;;
  esac
}

# Detectors to run, space separated; their PIDs are merged. AI_NOTIFY_FOCUS_METHOD overrides
# the choice (one method or a list); "none" means always play the sound.
focus_methods() {
  if [ -n "${AI_NOTIFY_FOCUS_METHOD:-}" ]; then
    printf '%s\n' "$AI_NOTIFY_FOCUS_METHOD" | tr ',' ' '
    return
  fi
  case "$(session_type)" in
    x11) echo xdotool ;;
    wayland)
      case "$(desktop_name)" in
        kde)      command -v kdotool >/dev/null 2>&1 && echo kdotool || echo atspi xdotool ;;
        sway)     command -v swaymsg >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 \
                    && echo sway || echo atspi xdotool ;;
        hyprland) command -v hyprctl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1 \
                    && echo hyprland || echo atspi xdotool ;;
        *)        echo atspi xdotool ;;
      esac ;;
  esac
}

focused_pids() {
  local m
  for m in $(focus_methods); do
    case "$m" in
      xdotool|atspi|kdotool|sway|hyprland) "focused_pids_$m" ;;
    esac
  done
}

# Quiet when one of our ancestor processes (the terminal) owns the focused window. Another tab
# or window of the same terminal process also counts as focused. No focus information means the
# sound plays.
notify_linux() {
  local ancestors=" " p
  p=$$
  while [ -n "$p" ] && [ "$p" -gt 1 ]; do
    ancestors="$ancestors$p "
    p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ')
  done
  # The processes in AI_NOTIFY_ANCESTOR_PIDS, and their ancestors, count as ours too. The opencode
  # 2.x plugin runs in a background service and passes the opencode clients that have a terminal
  # together with their parents, since `opencode run` may be gone by now. A walk stops at the
  # first PID already listed, so a passed chain costs one walk.
  for p in ${AI_NOTIFY_ANCESTOR_PIDS:-}; do
    while [ -n "$p" ] && [ "$p" -gt 1 ]; do
      case "$ancestors" in *" $p "*) break ;; esac
      ancestors="$ancestors$p "
      p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ')
    done
  done

  for p in $(focused_pids); do
    case "$ancestors" in *" $p "*) return 0 ;; esac
  done
  play_sound
}

notify_macos() {
  local sound=/System/Library/Sounds/Blow.aiff

  local fp p
  fp=$(lsappinfo info -only pid "$(lsappinfo front)" 2>/dev/null | sed 's/[^0-9]//g')
  p=$$
  while [ -n "$p" ] && [ "$p" -gt 1 ]; do
    [ "$p" = "$fp" ] && return 0
    p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ')
  done

  afplay "$sound" >/dev/null 2>&1 || :
}

# When sourced (install.sh does, to reuse the detection), define the functions and stop here.
(return 0 2>/dev/null) && return 0

case "$(uname -s)" in
  Darwin) notify_macos ;;
  *)      notify_linux ;;
esac

# Codex's Stop hook rejects empty/plain-text stdout as invalid and Antigravity CLI parses stdout
# as JSON, so emit a minimal valid JSON object. Harmless to Claude Code and Copilot CLI (no-op
# decision) and ignored by the opencode plugin.
printf '{}\n'
exit 0
