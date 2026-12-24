#!/usr/bin/env bash
# Runs the GUT tests headless, then fails if any test script did not load.
# Usage (from the project root; needs `godot` on PATH):
#   tools/run_tests.sh                                  every test
#   tools/run_tests.sh tests/unit/test_save.gd [...]    only these files
# The files are split over JOBS Godot processes (default: one per CPU core), each with its own user:// folder.
# --fixed-fps makes game time run as fast as the CPU allows, so tests that walk or animate do not wait for real.
# -gpaint_after makes GUT give the engine a frame after every test. By default it does so only after 0.1 s of real
# time, which with --fixed-fps came down to luck, and a click right after an animated test was sometimes lost.
# GUT skips a test file that fails to parse (it logs "Ignoring script ...") and still exits 0,
# so its exit code alone can hide a whole file of tests. This script also fails when:
#   - a log has a SCRIPT ERROR, Parse Error, "Failed to load script" or "Ignoring script" line;
#   - GUT ran fewer scripts than there are test files.
set -uo pipefail

if [ "$#" -gt 0 ]; then
  files=("$@")
else
  mapfile -t files < <(find tests -name 'test_*.gd' | sort)
fi
expected=${#files[@]}
jobs="${JOBS:-$(nproc 2>/dev/null || echo 2)}"
if [ "$jobs" -gt "$expected" ]; then jobs=$expected; fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

pids=()
for ((job = 0; job < jobs; job++)); do
  list=""
  for ((i = job; i < expected; i += jobs)); do
    file="${files[i]#./}"
    list+="${list:+,}res://${file#res://}"
  done
  mkdir -p "$work/user$job"
  # An empty -gconfig keeps .gutconfig.json from adding every test folder to each process.
  XDG_DATA_HOME="$work/user$job" APPDATA="$work/user$job" \
    godot --headless --fixed-fps 60 --path . -s addons/gut/gut_cmdln.gd -gconfig= -gpaint_after=0.0005 \
    -gtest="$list" -gexit \
    > "$work/$job.log" 2>&1 &
  pids+=($!)
done

failed=0
ran=0
for ((job = 0; job < jobs; job++)); do
  wait "${pids[job]}"
  status=$?
  cat "$work/$job.log"
  if [ "$status" -ne 0 ]; then
    echo "::error::GUT exited with code $status"
    failed=1
  fi
  # Strip colour codes so the checks below see plain text.
  plain="$(sed 's/\x1b\[[0-9;]*m//g' "$work/$job.log")"
  bad_lines="$(grep -E 'SCRIPT ERROR|Parse Error|Failed to load script|Ignoring script' <<< "$plain" || true)"
  if [ -n "$bad_lines" ]; then
    echo "::error::A script failed to parse or load, so some tests did not run:"
    echo "$bad_lines"
    failed=1
  fi
  count="$(grep -E '^Scripts[[:space:]]+[0-9]+' <<< "$plain" | tail -1 | awk '{print $2}')"
  ran=$((ran + ${count:-0}))
done

if [ "$ran" -ne "$expected" ]; then
  echo "::error::GUT ran $ran test scripts but $expected were expected"
  failed=1
fi

if [ "$failed" -ne 0 ]; then
  exit 1
fi
echo "All $expected test scripts loaded and passed."
