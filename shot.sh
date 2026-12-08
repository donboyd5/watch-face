#!/usr/bin/env bash
# Build a watch face, load it into the simulator and save a picture of it.
#   ./shot.sh <face-dir> [device]        e.g. ./shot.sh bearings
# Writes screenshots/<face-dir>.png. The simulator window must not be minimised
# by hand while this runs; it does not need to be in front.
set -euo pipefail

FACE="${1:?usage: ./shot.sh <face-dir> [device]}"
FACE="${FACE%/}"
DEVICE="${2:-fenix9pro51mm}"
ROOT="$(cd "$(dirname "$0")" && pwd)"
WAIT="${SHOT_WAIT:-12}"     # seconds to let the face load and draw

WIN=/mnt/c/Windows/System32
STAGE="$(wslpath -u "$("$WIN/cmd.exe" /c 'echo %TEMP%' 2>/dev/null | tr -d '\r\n')")/ciq-run"
mkdir -p "$STAGE" "$ROOT/screenshots"
LOG="$STAGE/shot-$FACE.log"
: > "$LOG"

# run.sh builds, starts the simulator if needed, loads the face and stays attached.
setsid "$ROOT/run.sh" "$FACE" "$DEVICE" >"$LOG" 2>&1 &
RUN=$!
trap 'kill -- -"$RUN" 2>/dev/null || true' EXIT

# Wait for the build to finish (run.sh prints "Built ..." just before loading).
for _ in $(seq 120); do
    grep -q '^Built ' "$LOG" && break
    if ! kill -0 "$RUN" 2>/dev/null; then cat "$LOG"; echo "Build failed" >&2; exit 1; fi
    sleep 1
done
grep -q '^Built ' "$LOG" || { cat "$LOG"; echo "Build did not finish" >&2; exit 1; }
sleep "$WAIT"

"$WIN/WindowsPowerShell/v1.0/powershell.exe" -NoProfile -ExecutionPolicy Bypass \
    -File "$(wslpath -w "$ROOT/tools/capture-window.ps1")" \
    -OutFile "$(wslpath -w "$STAGE/shot-$FACE.png")"
cp "$STAGE/shot-$FACE.png" "$ROOT/screenshots/$FACE.png"
chmod 644 "$ROOT/screenshots/$FACE.png"
echo "Saved screenshots/$FACE.png"
