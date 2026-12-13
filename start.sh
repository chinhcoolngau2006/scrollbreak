#!/usr/bin/env bash
# Hook: Claude started working, or an approved tool finished.
exec >/dev/null 2>&1
case "$0" in *[/\\]*) sb_dir="${0%[/\\]*}" ;; *) sb_dir=. ;; esac
. "$sb_dir/lib.sh"
sb_init || exit 0

if [ "$SB_EVENT" = UserPromptSubmit ]; then
  rm -f "$sb_shown/$SB_SESSION"
  sb_show
  exit 0
fi

read -r status detail < "$sb_sessions/$SB_SESSION" || exit 0
case "$status" in
  working) touch -c "$sb_sessions/$SB_SESSION" ;;
  waiting) [ "$detail" = "$SB_TOOL" ] && sb_show ;;
esac
exit 0
