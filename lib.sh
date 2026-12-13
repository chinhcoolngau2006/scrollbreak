# Shared by start.sh and stop.sh. Hook input can hold prompts and secrets:
# only three fields are ever read from it, and nothing else is stored or logged.
sb_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
sb_data="${SCROLLBREAK_DATA:-$USERPROFILE/.scrollbreak}"
sb_data="$(cygpath -u "$sb_data")"
sb_sessions="$sb_data/state/sessions"
sb_shown="$sb_data/state/shown"

# First match wins: Claude Code puts its own fields before tool input.
# Quotes inside prompts arrive escaped, so they never match.
sb_field() {
  printf '%s' "$SB_INPUT" | grep -oE "\"$1\"[[:space:]]*:[[:space:]]*\"[^\"]*\"" | head -n 1 | sed -E 's/^.*:[[:space:]]*"([^"]*)"$/\1/'
}

sb_init() {
  SB_INPUT="$(cat)"
  SB_SESSION="$(sb_field session_id)"
  SB_EVENT="$(sb_field hook_event_name)"
  SB_TOOL="$(sb_field tool_name)"
  SB_INPUT=
  [[ "$SB_SESSION" =~ ^[A-Za-z0-9_-]+$ && -n "$SB_EVENT" ]] || return 1
  mkdir -p "$sb_sessions" "$sb_shown"
  [ -e "$sb_data/.gitignore" ] || echo '*' > "$sb_data/.gitignore"
}

sb_write() { # session, line
  local tmp="$sb_data/state/$1.$$.tmp"
  printf '%s\n' "$2" > "$tmp" && mv -f "$tmp" "$sb_sessions/$1"
}

sb_window() {
  powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden \
    -File "$(cygpath -w "$sb_dir/window.ps1")" "$@" </dev/null >/dev/null 2>&1 &
  disown
}

sb_show() {
  local token="$RANDOM$RANDOM-$$"
  sb_write "$SB_SESSION" "working $token"
  sb_window -Action show -Session "$SB_SESSION" -Token "$token"
}
