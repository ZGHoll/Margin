#!/bin/sh
# Runs every Margin Tools test (from the repo root). Needs Lua 5.3 (or texlua). Exits non-zero if any test fails.
cd "$(dirname "$0")/../.." || exit 1
LUA=$(command -v lua5.3 || command -v lua || command -v texlua)
[ -n "$LUA" ] || { echo "No Lua found: install lua5.3"; exit 1; }
status=0
for t in tests/addon/test_*.lua; do "$LUA" "$t" || status=1; done
# the code check: every global and widget method is a known name (tests/addon/lint.py)
if command -v python3 >/dev/null 2>&1; then python3 tests/addon/lint.py || status=1; fi
exit $status
