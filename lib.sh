# Shared by start.sh and stop.sh. These run on every prompt and tool call, so they use
# Bash itself wherever possible: starting a program costs far more here than on Linux.
#
# Hook input can hold prompts and secrets. Only three fields are ever read from it,
# and nothing else is stored, logged or passed on.
LC_ALL=C
sb_data="${SCROLLBREAK_DATA:-$USERPROFILE/.scrollbreak}"
sb_data="${sb_data//\\//}"
sb_sessions="$sb_data/state/sessions"
sb_shown="$sb_data/state/shown"

# First match wins: Claude Code puts its own fields before tool input.
# Quotes inside prompts arrive escaped, so they never match.
sb_field() { # name, variable
  local pattern="\"$1\"[[:space:]]*:[[:space:]]*\"([^\"]*)\""
  if [[ "$SB_INPUT" =~ $pattern ]]; then printf -v "$2" %s "${BASH_REMATCH[1]}"; else printf -v "$2" %s ''; fi
}

sb_init() {
  # The fields come first, so the start is enough. The rest is read and dropped,
  # because closing the pipe early would look like an error to Claude Code.
  if IFS= read -r -d '' -N 16384 SB_INPUT; then cat >/dev/null; fi
  sb_field session_id SB_SESSION
  sb_field hook_event_name SB_EVENT
  sb_field tool_name SB_TOOL
  SB_INPUT=
  if [ ! -d "$sb_sessions" ] || [ ! -d "$sb_shown" ] || [ ! -e "$sb_data/.gitignore" ]; then
    mkdir -p "$sb_sessions" "$sb_shown"
    echo '*' > "$sb_data/.gitignore"
  fi
  if [[ ! "$SB_SESSION" =~ ^[A-Za-z0-9_-]+$ || -z "$SB_EVENT" ]]; then
    printf '%(%Y-%m-%dT%H:%M:%S)T hook input not understood\n' -1 >> "$sb_data/state/scrollbreak.log"
    return 1
  fi
}

sb_write() { # session, line
  local tmp="$sb_data/state/$1.$$.tmp"
  printf '%s\n' "$2" > "$tmp" && mv -f "$tmp" "$sb_sessions/$1"
}

sb_window() {
  powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden \
    -File "$sb_dir/window.ps1" "$@" </dev/null >/dev/null 2>&1 &
  disown
}

sb_show() {
  local token="$RANDOM$RANDOM-$$"
  sb_write "$SB_SESSION" "working $token"
  sb_window -Action show -Session "$SB_SESSION" -Token "$token"
}
