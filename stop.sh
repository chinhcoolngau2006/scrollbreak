#!/usr/bin/env bash
# Hook: Claude finished, stopped, or is waiting for the user.
exec >/dev/null 2>&1
case "$0" in *[/\\]*) sb_dir="${0%[/\\]*}" ;; *) sb_dir=. ;; esac
. "$sb_dir/lib.sh"
sb_init || exit 0

case "$SB_EVENT" in
  PermissionRequest|PreToolUse)
    [ -e "$sb_sessions/$SB_SESSION" ] && sb_write "$SB_SESSION" "waiting $SB_TOOL" ;;
  *)
    rm -f "$sb_sessions/$SB_SESSION" "$sb_shown/$SB_SESSION" ;;
esac
sb_window -Action hide
exit 0
