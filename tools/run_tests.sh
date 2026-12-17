#!/usr/bin/env bash
# Runs every GUT test headless, then fails if any test script did not load.
# GUT skips a test file that fails to parse (it logs "Ignoring script ...") and still exits 0,
# so its exit code alone can hide a whole file of tests. This script also fails when:
#   - the log has a SCRIPT ERROR, Parse Error, "Failed to load script" or "Ignoring script" line;
#   - GUT ran fewer scripts than there are tests/**/test_*.gd files.
# Usage: tools/run_tests.sh   (from the project root; needs `godot` on PATH)
set -uo pipefail

log="$(mktemp)"
trap 'rm -f "$log"' EXIT

godot --headless --path . -s addons/gut/gut_cmdln.gd -gdir=res://tests -gexit 2>&1 | tee "$log"
gut_status=${PIPESTATUS[0]}

# Strip colour codes so the checks below see plain text.
plain="$(sed 's/\x1b\[[0-9;]*m//g' "$log")"
failed=0

if [ "$gut_status" -ne 0 ]; then
  echo "::error::GUT exited with code $gut_status"
  failed=1
fi

bad_lines="$(grep -E 'SCRIPT ERROR|Parse Error|Failed to load script|Ignoring script' <<< "$plain" || true)"
if [ -n "$bad_lines" ]; then
  echo "::error::A script failed to parse or load, so some tests did not run:"
  echo "$bad_lines"
  failed=1
fi

expected="$(find tests -name 'test_*.gd' | wc -l | tr -d ' ')"
ran="$(grep -E '^Scripts[[:space:]]+[0-9]+' <<< "$plain" | tail -1 | awk '{print $2}')"
if [ "${ran:-0}" != "$expected" ]; then
  echo "::error::GUT ran ${ran:-0} test scripts but tests/ has $expected test_*.gd files"
  failed=1
fi

if [ "$failed" -ne 0 ]; then
  exit 1
fi
echo "All $expected test scripts loaded and passed."
