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
if pgrep -x LYNX >/dev/null 2>&1; then
    echo "Save your music project and quit LYNX (Cmd+Q), then run update again." >&2; exit 1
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
app="build/LYNX_artefacts/Release/LYNX.app"
if [[ ! -d "$app" ]]; then
    echo "Build completed but the app bundle was not found: $app" >&2; exit 1
fi
open "$app"
echo "FL-2 updated successfully."
