#!/usr/bin/env bash
# Runs the real hook scripts against a stub window.ps1 that records its arguments.
here="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"; n=0
trap 'rm -rf "$tmp"' EXIT
export SCROLLBREAK_DATA="$tmp/my data"
S="$SCROLLBREAK_DATA/state/sessions"; H="$SCROLLBREAK_DATA/state/shown"
cat > "$tmp/stub.ps1" <<'PS'
param([string]$Action, [string]$Session, [string]$Token)
[IO.File]::AppendAllText("$PSScriptRoot\..\calls.log", "$Action $Session $Token`n")
PS
fails=0; total=0
is() { total=$((total+1)); if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1 (expected '$2', got '$3')"; fails=$((fails+1)); fi; }
# Background calls can arrive late, so every case gets its own folder and log.
reset() {
  n=$((n+1)); app="$tmp/$n/scroll break tài liệu 文档"; calls="$tmp/$n/calls.log"
  mkdir -p "$app"; cp "$here"/*.sh "$app/"; cp "$tmp/stub.ps1" "$app/window.ps1"; : > "$calls"
  rm -rf "$SCROLLBREAK_DATA"; mkdir -p "$S" "$H"
}
run() { # script, json
  out="$(printf '%s' "$2" | bash "$app/$1" 2>&1)"; code=$?
  [ "$code" = 0 ] && [ -z "$out" ] || is "$1 is silent and exits 0 for: ${2:0:60}" "0:" "$code:$out"
}
ev() { printf '{"session_id":"%s","cwd":"C:\\\\x","hook_event_name":"%s","tool_name":"%s"%s}' "$1" "$2" "${3:-}" "${4:-}"; }
calls_after() { # expected count -> waits for the background calls, then prints them
  for _ in $(seq 1 40); do [ "$(wc -l < "$calls")" -ge "$1" ] && break; sleep 0.1; done
  [ "$1" = 0 ] && sleep 1.5; tr -d '\r' < "$calls" | sed 's/ *$//'
}
state() { cat "$S/$1" 2>/dev/null || echo none; }

reset; touch "$H/s1"; run start.sh "$(ev s1 UserPromptSubmit)"
t1="$(state s1)"; is "prompt marks the session working" working "${t1%% *}"
is "prompt asks to show with the same token" "show s1 ${t1#* }" "$(calls_after 1)"
is "prompt clears the shown mark" no "$([ -e "$H/s1" ] && echo yes || echo no)"
run start.sh "$(ev s1 UserPromptSubmit)"; is "second prompt gets a new token" yes "$([ "$(state s1)" != "$t1" ] && echo yes || echo no)"; calls_after 2 >/dev/null

for pair in PermissionRequest:Bash PreToolUse:AskUserQuestion; do
  reset; echo "working t" > "$S/s1"; run stop.sh "$(ev s1 "${pair%:*}" "${pair#*:}")"
  is "${pair%:*} marks waiting" "waiting ${pair#*:}" "$(state s1)"; is "${pair%:*} asks to hide" hide "$(calls_after 1)"
done
reset; run stop.sh "$(ev s1 PermissionRequest Bash)"; is "permission without a session creates nothing" none "$(state s1)"

for e in PostToolUse PostToolUseFailure; do
  reset; echo "waiting Bash" > "$S/s1"; run start.sh "$(ev s1 $e Bash)"
  t="$(state s1)"; is "$e of the awaited tool resumes" working "${t%% *}"; is "$e asks to show" "show s1 ${t#* }" "$(calls_after 1)"
done
reset; echo "waiting Bash" > "$S/s1"; run start.sh "$(ev s1 PostToolUse Read)"
is "another tool does not resume" "waiting Bash" "$(state s1)"; is "another tool calls nothing" "" "$(calls_after 0)"
reset; echo "working t" > "$S/s1"; touch -d '2 hours ago' "$S/s1"; run start.sh "$(ev s1 PostToolUse Bash)"
is "tool use keeps the token" "working t" "$(state s1)"
is "tool use refreshes the time" yes "$([ -n "$(find "$S/s1" -mmin -5)" ] && echo yes || echo no)"; is "tool use calls nothing" "" "$(calls_after 0)"
reset; run start.sh "$(ev s1 PostToolUse Bash)"; is "tool use after stop does nothing" none "$(state s1)"; is "tool use after stop calls nothing" "" "$(calls_after 0)"

for e in Stop StopFailure Interrupt SessionEnd; do
  reset; echo "working a" > "$S/s1"; echo "working b" > "$S/s2"; touch "$H/s1"; run stop.sh "$(ev s1 $e)"
  is "$e removes the session" none "$(state s1)"; is "$e leaves others alone" "working b" "$(state s2)"; is "$e asks to hide" hide "$(calls_after 1)"
done

key="sk-""ant-abcdefghijklmnopqrstuvwxyz0123456789"
reset; run start.sh "{\"session_id\":\"s1\",\"hook_event_name\":\"UserPromptSubmit\",\"prompt\":\"\\\"session_id\\\":\\\"evil\\\" $key\"}"
is "quoted session_id in a prompt is ignored" "s1" "$(ls "$S")"; calls_after 1 >/dev/null
is "API key in a prompt is never stored" 0 "$(grep -rlF "$key" "$tmp" | wc -l | tr -d ' ')"
reset; echo "waiting mcp" > "$S/s1"; run start.sh "{ \"session_id\" : \"s1\", \"hook_event_name\": \"PostToolUse\", \"tool_name\": \"mcp\", \"tool_input\": {\"session_id\":\"evil\",\"tool_name\":\"x\",\"k\":\"$key\"}}"
t="$(state s1)"; is "nested session_id is ignored" "working s1" "${t%% *} $(ls "$S")"; calls_after 1 >/dev/null
is "API key in tool input is never stored" 0 "$(grep -rlF "$key" "$tmp" | wc -l | tr -d ' ')"
for bad in "$(ev ../../x UserPromptSubmit)" "" "not json" "{}"; do
  reset; run start.sh "$bad"; run stop.sh "$bad"
  is "bad input writes nothing: '${bad:0:24}'" "" "$(ls "$S")"; is "bad input calls nothing: '${bad:0:24}'" "" "$(calls_after 0)"
done
log="$SCROLLBREAK_DATA/state/scrollbreak.log"
reset; run start.sh "not json $key"; run stop.sh "{\"session_id\":\"../x\"}"
is "malformed input is logged" 2 "$(grep -c "not understood" "$log" 2>/dev/null | tr -d " ")"
is "malformed input itself is not logged" 0 "$(grep -rlF "$key" "$tmp" | wc -l | tr -d " ")"

reset; echo "waiting Bash" > "$S/s1"; big="$(head -c 3000000 /dev/zero | tr "\\0" x)"
printf "{\"session_id\":\"s1\",\"hook_event_name\":\"PostToolUse\",\"tool_name\":\"Bash\",\"tool_response\":\"%s\"}" "$big" > "$tmp/big.json"; big=
cat "$tmp/big.json" | bash "$app/start.sh"; codes="${PIPESTATUS[*]}"
is "3 MB of input is read to the end" "0 0" "$codes"; is "3 MB of input still works" working "$(state s1 | cut -d" " -f1)"; calls_after 1 >/dev/null

reset; cd "$app"; printf "%s" "$(ev s1 UserPromptSubmit)" | bash start.sh; cd "$here"
is "works when started from its own folder" working "$(state s1 | cut -d" " -f1)"; is "and still calls window.ps1" show "$(calls_after 1 | cut -d" " -f1)"
echo "$total checks, $fails failed"; [ "$fails" -eq 0 ]
