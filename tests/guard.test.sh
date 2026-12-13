#!/usr/bin/env bash
# Tests the pre-commit guard in a throwaway repository.
# Fake secrets are assembled from pieces so this file never matches the guard.
here="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
fails=0
check() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1 (expected $2, got $3)"; fails=$((fails+1)); fi; }

try_commit() { # path, content -> sets RESULT and OUT
  rm -rf "$tmp/repo"; git init -q "$tmp/repo"; cd "$tmp/repo" || exit 1
  git config user.name t; git config user.email t@localhost
  git config core.autocrlf false; git config core.hooksPath "$here/.githooks"
  mkdir -p "$(dirname "$1")"; printf '%s\n' "$2" > "$1"
  git add -f -- "$1"
  if OUT="$(git commit -q -m x 2>&1)"; then RESULT=allowed; else RESULT=blocked; fi
}

body=abcdefghijklmnopqrstuvwxyz0123456789
key="sk-""ant-$body"
try_commit notes.txt "hello";                         check "normal file is allowed" allowed "$RESULT"
try_commit notes.txt "key=$key";                      check "Anthropic key is blocked" blocked "$RESULT"
case "$OUT" in *"$body"*) r=leaked;; *) r=hidden;; esac; check "blocked key is not printed" hidden "$r"
case "$OUT" in *notes.txt*) r=named;; *) r=unnamed;; esac; check "blocked file is named" named "$r"
try_commit "my notes.txt" "key=$key";                 check "file name with spaces is blocked" blocked "$RESULT"
try_commit a.txt "gh""p_${body}";                     check "GitHub token is blocked" blocked "$RESULT"
try_commit a.txt "AI""za$body";                       check "Google key is blocked" blocked "$RESULT"
try_commit a.txt "-----BEGIN OPENSSH ""PRIVATE KEY-----"; check "private key is blocked" blocked "$RESULT"
try_commit profile/Cookies x;                         check "browser profile is blocked" blocked "$RESULT"
try_commit state/scrollbreak.log x;                   check "state is blocked" blocked "$RESULT"
try_commit .env A=1;                                  check ".env is blocked" blocked "$RESULT"
try_commit settings.json.bak '{}';                    check "settings backup is blocked" blocked "$RESULT"
# Windows PowerShell often saves text as UTF-16, which puts a zero byte after every letter.
rm -rf "$tmp/repo"; git init -q "$tmp/repo"; cd "$tmp/repo" || exit 1
git config user.name t; git config user.email t@localhost; git config core.hooksPath "$here/.githooks"
printf "key=%s" "$key" | sed "s/./&\x00/g" > notes.txt; git add notes.txt
git commit -q -m x >/dev/null 2>&1 && r=allowed || r=blocked
check "key in a UTF-16 file is blocked" blocked "$r"
echo "$fails failed"; [ "$fails" -eq 0 ]
