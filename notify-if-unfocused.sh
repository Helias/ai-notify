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

# PIDs of the apps that own the focused window, one per line, read from the accessibility bus.
# Needed on Wayland, where xdotool only sees XWayland windows. GTK apps (gnome-terminal, Ptyxis,
# GNOME Console) mark their focused window ACTIVE there; terminals without accessibility
# support print nothing. Some apps keep a stale ACTIVE window, which is harmless here because
# only the agent's own ancestors are matched against this list.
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
                print(app.get_process_id())
                break
    except Exception:
        pass
PY
}

# Quiet when one of our ancestor processes (the terminal) owns the focused window. Another tab
# or window of the same terminal process also counts as focused.
notify_linux() {
  local ancestors=" " p
  p=$$
  while [ -n "$p" ] && [ "$p" -gt 1 ]; do
    ancestors="$ancestors$p "
    p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ')
  done

  local focused
  focused=$(xdotool getactivewindow getwindowpid 2>/dev/null || :)
  if [ -n "${WAYLAND_DISPLAY:-}" ]; then
    focused="$focused $(focused_pids_atspi)"
  fi

  for p in $focused; do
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

case "$(uname -s)" in
  Darwin) notify_macos ;;
  *)      notify_linux ;;
esac

# Codex's Stop hook rejects empty/plain-text stdout as invalid; emit a minimal valid JSON object.
# Harmless to Claude Code (no-op decision) and ignored by the opencode plugin.
printf '{}\n'
exit 0
