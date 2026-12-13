#!/usr/bin/env bash
# Runs pause.test.html in headless Edge with a throwaway profile.
here="$(cd "$(dirname "$0")" && pwd)"
profile="$(mktemp -d)"; trap 'rm -rf "$profile" 2>/dev/null' EXIT
out="$("/c/Program Files (x86)/Microsoft/Edge/Application/msedge.exe" --headless --disable-gpu --no-first-run \
  --user-data-dir="$(cygpath -w "$profile")" --virtual-time-budget=3000 --dump-dom \
  "file:///$(cygpath -m "$here")/pause.test.html" 2>/dev/null | grep -oE '(PASS|FAIL): [^<]*' | grep -vF "' +")"
echo "$out"
case "$out" in PASS*) exit 0;; *) exit 1;; esac
