#!/usr/bin/env bash
# FL-2 local development updater for macOS (2026-12-03).
set -euo pipefail
cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.."
if [[ "$(git branch --show-current)" != development ]]; then
    echo "Switch to development before updating." >&2; exit 1
fi
if [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
    echo "Tracked files have local changes. Commit or stash them before updating." >&2; exit 1
fi
# Only one updater can run. Request and acknowledgement are private to this user.
state="$HOME/.fl2-update"
mkdir -p "$state"
chmod 700 "$state"
if ! mkdir "$state/lock" 2>/dev/null; then
    echo "Another FL-2 update is running (or a previous update was interrupted)." >&2; exit 1
fi
request=""
ack=""
temp=""
cleanup() {
    [[ -z "$request" ]] || rm -f -- "$request"
    [[ -z "$ack" ]] || rm -f -- "$ack"
    [[ -z "$temp" ]] || rm -f -- "$temp"
    rmdir "$state/lock" 2>/dev/null || true
}
trap cleanup EXIT
trap "exit 130" INT
trap "exit 143" TERM HUP

app="$PWD/build/LYNX_artefacts/Release/LYNX.app"
exe="$app/Contents/MacOS/LYNX"
count=0
target_pid=""
other=0
for pid in $(pgrep -x LYNX || true); do
    cmd="$(ps -p "$pid" -o command= 2>/dev/null || true)"
    case "$cmd" in
        "$exe"|"$exe -psn_"*) count=$((count + 1)); target_pid="$pid" ;;
        "") ;;
        *) other=1 ;;
    esac
done
if (( count > 1 )); then
    echo "Multiple FL-2 windows are running. Save and close them before updating." >&2; exit 1
fi
if (( count == 0 && other )); then
    echo "Another LYNX instance is running. Save and close it before updating." >&2; exit 1
fi
if (( count == 1 )); then
    pid="$target_pid"
    request="$state/request-$pid"
    ack="$state/ack-$pid"
    temp="$(mktemp "$state/token.XXXXXXXX")"
    token="${temp##*/}"
    rm -f -- "$ack"
    printf "%s\n" "$token" > "$temp"
    mv -f -- "$temp" "$request"
    temp=""
    echo "Saving the current project and closing FL-2. If Save As opens, choose a .lynx file."
    deadline=$((SECONDS + 180))
    while (( SECONDS < deadline )); do
        status=""
        if [[ -f "$ack" ]]; then status="$(cat "$ack")"; fi
        if [[ "$status" == "busy $token" ]]; then
            echo "FL-2 is busy. Stop recording, loading, export or close open dialogs, then try again." >&2; exit 1
        fi
        if ! kill -0 "$pid" 2>/dev/null; then
            if [[ "$status" != "saved $token" ]]; then
                echo "FL-2 exited without confirming a save. Update cancelled." >&2; exit 1
            fi
            break
        fi
        sleep 1
    done
    if kill -0 "$pid" 2>/dev/null || [[ "$(cat "$ack" 2>/dev/null || true)" != "saved $token" ]]; then
        echo "Save or exit was not confirmed. Update cancelled; no process was killed." >&2
        echo "For an older FL-2 build, save and quit manually once, then run update again." >&2; exit 1
    fi
    echo "Project saved and FL-2 closed."
fi
echo "Downloading FL-2 updates..."
git pull --ff-only origin development
echo "Configuring fast Apple Silicon build..."
args=(-S . -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_OSX_ARCHITECTURES=arm64 -DLYNX_LTO=OFF)
if command -v ccache >/dev/null 2>&1; then
    args+=(-DCMAKE_C_COMPILER_LAUNCHER=ccache -DCMAKE_CXX_COMPILER_LAUNCHER=ccache)
fi
cmake "${args[@]}"
echo "Building FL-2..."
cmake --build build --target LYNX --parallel 6
if [[ ! -d "$app" ]]; then
    echo "Build completed but the app bundle was not found: $app" >&2; exit 1
fi
open "$app"
echo "FL-2 updated successfully."
