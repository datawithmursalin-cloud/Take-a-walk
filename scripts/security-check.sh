#!/bin/bash
# Tries to load foreign code into the built app, the way malware would to borrow
# its webcam permission. Always opens the app with --preview, so the camera stays off.
set -euo pipefail
app="${1:-$HOME/Applications/Take a Walk Preview.app}"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }

printf '#include <stdio.h>\n__attribute__((constructor)) static void f(void){puts("FOREIGN CODE");fflush(stdout);}\n' > "$work/canary.c"
printf 'int main(void){return 0;}\n' > "$work/open.c"
clang -dynamiclib "$work/canary.c" -o "$work/canary.dylib"
clang "$work/open.c" -o "$work/open"
# An unprotected program must be affected, or a pass below would mean nothing.
DYLD_INSERT_LIBRARIES="$work/canary.dylib" "$work/open" | grep -q 'FOREIGN CODE' || fail "the break-in test itself is not working"
echo "PASS: Break-in works on an unprotected program"

DYLD_INSERT_LIBRARIES="$work/canary.dylib" "$app/Contents/MacOS/TakeAWalk" --preview --phase working > "$work/app.log" 2>&1 &
pid=$!
sleep 3
kill -0 "$pid" 2>/dev/null || fail "the app did not stay open"
connections="$(lsof -nP -a -p "$pid" -i 2>/dev/null || true)"
kill "$pid"
wait "$pid" 2>/dev/null || true
if grep -q 'FOREIGN CODE' "$work/app.log"; then fail "foreign code loaded into the app"; fi
echo "PASS: Foreign code cannot load into the app"
[ -z "$connections" ] || fail "the app opened a network connection"
echo "PASS: No network connections"
