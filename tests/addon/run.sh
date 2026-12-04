#!/bin/sh
# Runs every Margin Tools test (from the repo root). Needs Lua 5.3 (or texlua). Exits non-zero if any test fails.
cd "$(dirname "$0")/../.." || exit 1
LUA=$(command -v lua5.3 || command -v lua || command -v texlua)
[ -n "$LUA" ] || { echo "No Lua found: install lua5.3"; exit 1; }
status=0
for t in tests/addon/test_*.lua; do "$LUA" "$t" || status=1; done
exit $status
