# Sourced by selftest.sh and measure-perf.sh (zsh). Runs Wyrmwatch.app several times at once, each run in its own copy
# under its own bundle ID: they share neither settings nor windows, and the real app's settings are never touched.
# Set ROOT first. DEBUG=1 runs the last `swift build` instead of the binary inside Wyrmwatch.app.

[[ -d "$ROOT/Wyrmwatch.app" ]] || { echo "Build it first: ./scripts/build-app.sh"; exit 1; }
typeset -A PIDS # the name of a run: its process
COPIES="$(mktemp -d -t wyrmwatch-copies)" || exit 1

# Afterwards only what was started and made here goes away: the runs, their settings and the copies' folder.
remove_copies() {
    local run
    for run in ${(k)PIDS}; do
        kill $PIDS[$run] 2>/dev/null
        defaults delete "com.saidilhalim.wyrmwatch.run.$run" >/dev/null 2>&1
    done
    rm -rf "${COPIES:?}"
}
trap remove_copies EXIT
trap 'exit 130' INT TERM

# The display has to be on: windows aren't drawn otherwise.
caffeinate -u -t 5 &
caffeinate -d -i -w $$ &

# start_copy <name> <log file> <argument ...>
start_copy() {
    local name="$1" log="$2" app="$COPIES/$1.app"
    shift 2
    cp -R "$ROOT/Wyrmwatch.app" "$app"
    if (( ${DEBUG:-0} )); then
        cp "$ROOT/.build/debug/Wyrmwatch" "$app/Contents/MacOS/Wyrmwatch"
        cp "$ROOT"/Resources/Dragon/* "$app/Contents/Resources/Dragon/"
    fi
    plutil -replace CFBundleIdentifier -string "com.saidilhalim.wyrmwatch.run.$name" "$app/Contents/Info.plist"
    codesign --force --sign - "$app" 2>/dev/null
    "$app/Contents/MacOS/Wyrmwatch" "$@" >"$log" 2>&1 &
    local pid=$!
    PIDS[$name]=$pid
}

# wait_copy <name> <seconds>: waits for a run to end. Fails if it is still going that long after the script started
# (it is then stopped).
wait_copy() {
    local pid=$PIDS[$1]
    while kill -0 $pid 2>/dev/null && (( SECONDS < $2 )); do sleep 0.3; done
    kill -0 $pid 2>/dev/null || return 0
    kill $pid
    return 1
}
