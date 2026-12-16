#!/bin/bash
# usage: run_all.sh <project>
cd "$(dirname "$0")"
PROJ=${1:-$(cd ../.. && pwd)}
for h in h_game h_ally h_hench h_events h_save h_turf h_client; do
  python3 bundle.py "$PROJ" $h.luau out_$h.luau >/dev/null || { echo "$h: bundle failed"; continue; }
  out=$(timeout 900 ${LUAU:-luau} out_$h.luau 2>&1 | grep -v "MOCK\] note")
  fails=$(echo "$out" | grep -c "FAIL")
  summary=$(echo "$out" | grep -E "^(fails|errors)" | tail -1)
  echo "$h: FAIL-lines=$fails  $summary"
  echo "$out" | grep -E "FAIL|\[ERROR\]|stacktrace" | head -5
done
