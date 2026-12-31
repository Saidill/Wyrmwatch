#!/bin/zsh
# Measures Wyrmwatch.app's CPU and memory in every notch state (closed, live, open, each page). The groups of states
# run at the same time, each in its own copy of the app that counts only its own CPU time: about a minute in all.
# The other copies can push a number up a little, never down; one close to its budget is worth measuring by itself.
#
#   scripts/measure-perf.sh [--out <folder>] [group ...]        (groups: closed live pages motion)
set -uo pipefail

ROOT="${0:A:h:h}"
OUT="${TMPDIR:-/tmp}/wyrmwatch-perf"
GROUPS_=()
while (( $# )); do
    case "$1" in
        --out) OUT="$2"; shift ;;
        *) GROUPS_+=("$1") ;;
    esac
    shift
done
(( ${#GROUPS_} )) || GROUPS_=(closed live pages motion)
source "$ROOT/scripts/copies.sh"

mkdir -p "$OUT"
for group in $GROUPS_; do
    : > "$OUT/$group.txt"
    start_copy "perf-$group" "$OUT/$group.log" --perf "$OUT/$group.txt" --only "$group"
done
FAILED=0
printf "%-28s %6s %10s\n" "state" "cpu %" "memory MB"
for group in $GROUPS_; do
    wait_copy "perf-$group" 180 || { FAILED=1; echo "$group: still running after 3 minutes"; }
    [[ -s "$OUT/$group.txt" ]] || { FAILED=1; echo "$group: nothing measured"; }
    grep -v '^    ' "$OUT/$group.txt"
done
echo "$SECONDS s; what changed in each state is in $OUT"
exit $FAILED
