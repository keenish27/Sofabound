#!/bin/bash
# Full lint and test run. Short output on success, the complete log otherwise.
# Exit codes: 0 = verified, 1 = lint or tests failed, 2 = passed but some tests are pending.
cd "$(git rev-parse --show-toplevel)" || exit 1
bin="$HOME/.luarocks/bin"
log=$(mktemp -d)
trap 'rm -rf "$log"' EXIT

"$bin/luacheck" --no-color Sofabound tests >"$log/lint" 2>&1; lint=$?
"$bin/busted" >"$log/test" 2>&1; test=$?
summary=$(grep -E '[0-9]+ success(es)? / [0-9]+ failures? / [0-9]+ errors? / [0-9]+ pending' "$log/test" | tail -1)

if [ "$lint" -ne 0 ]; then cat "$log/lint"; else tail -1 "$log/lint"; fi
if [ "$test" -ne 0 ] || [ -z "$summary" ]; then cat "$log/test"; echo "FAILED: busted"; exit 1; fi
if [ "$lint" -ne 0 ]; then echo "$summary"; echo "FAILED: luacheck"; exit 1; fi
if ! grep -qE '/ 0 pending' <<<"$summary"; then
  cat "$log/test"; echo "NOT VERIFIED: some tests are pending"; exit 2
fi
echo "$summary"
