#!/bin/zsh
# Runs every part of the self-test at the same time, each in its own copy of the app: it takes as long as the longest
# part (about half a minute) instead of the sum. Ends with "ALL PASSED", or the failures and exit code 1.
#
#   scripts/selftest.sh [--debug] [--out <folder>] [part ...]
#
# --debug tests the last `swift build` instead of Wyrmwatch.app (quick, while working on something).
set -uo pipefail

ROOT="${0:A:h:h}"
OUT="${TMPDIR:-/tmp}/wyrmwatch-selftest"
DEBUG=0
PARTS=()
while (( $# )); do
    case "$1" in
        --debug) DEBUG=1 ;;
        --out) OUT="$2"; shift ;;
        *) PARTS+=("$1") ;;
    esac
    shift
done
(( ${#PARTS} )) || PARTS=(modes popover pomodoro music states design dragon virtual)
source "$ROOT/scripts/copies.sh"

for part in $PARTS; do
    mkdir -p "$OUT/$part"
    : > "$OUT/$part/report.txt"
    start_copy "$part" "$OUT/$part/log.txt" --selftest "$OUT/$part" --only "$part"
done

FAILED=0
for part in $PARTS; do
    wait_copy "$part" 180 || echo "FAIL  $part: still running after 3 minutes"
    if [[ "$(tail -1 "$OUT/$part/report.txt")" == "ALL PASSED" ]]; then
        printf "ok    %-9s %3d checks, %2d s\n" "$part" "$(grep -c '^PASS' "$OUT/$part/report.txt")" \
            "$(sed -n 's/^took \([0-9]*\) s$/\1/p' "$OUT/$part/report.txt")"
    else
        FAILED=1
        echo "FAIL  $part"
        grep '^FAIL' "$OUT/$part/report.txt" || tail -5 "$OUT/$part/log.txt"
    fi
done
echo "$SECONDS s, pictures and logs in $OUT"
(( FAILED )) && { echo "SOME FAILED"; exit 1; }
echo "ALL PASSED"
