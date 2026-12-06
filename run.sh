#!/usr/bin/env bash
# Build a watch face and load it into the Connect IQ simulator on Windows.
#   ./run.sh <face-dir> [device]        e.g. ./run.sh digital-basic
# Stays attached (printing any app output) until you press Ctrl-C.
set -euo pipefail

FACE="${1:?usage: ./run.sh <face-dir> [device]}"
FACE="${FACE%/}"
DEVICE="${2:-fenix9pro51mm}"
ROOT="$(cd "$(dirname "$0")" && pwd)"

"$ROOT/build.sh" "$FACE" "$DEVICE"

# The SDK Manager installs under the Windows user's roaming AppData folder.
if [ -z "${CIQ_HOME:-}" ]; then
    APPDATA_WIN="$(/mnt/c/Windows/System32/cmd.exe /c 'echo %APPDATA%' 2>/dev/null | tr -d '\r\n')"
    CIQ_HOME="$(wslpath -u "$APPDATA_WIN")/Garmin/ConnectIQ"
fi
SDK="$(wslpath -u "$(tr -d '\r\n' < "$CIQ_HOME/current-sdk.cfg")")"
SDK="${SDK%/}"

# The simulator's loader (shell.exe) is a Windows program, so stage the .prg on
# the Windows drive; tools/sim-shell.sh translates the path for it.
STAGE="$(wslpath -u "$(/mnt/c/Windows/System32/cmd.exe /c 'echo %TEMP%' 2>/dev/null | tr -d '\r\n')")/ciq-run"
mkdir -p "$STAGE"
cp "$ROOT/bin/$FACE-$DEVICE.prg" "$STAGE/$FACE.prg"

TASKS="$(/mnt/c/Windows/System32/tasklist.exe 2>/dev/null || true)"
if ! grep -qi '^simulator.exe' <<<"$TASKS"; then
    (cd "$SDK/bin" && setsid nohup ./simulator.exe >/dev/null 2>&1 &)
    sleep 8
fi

export CIQ_REAL_SHELL="$SDK/bin/shell.exe"
exec java -classpath "$SDK/bin/monkeybrains.jar" \
    com.garmin.monkeybrains.monkeydodeux.MonkeyDoDeux \
    -f "$STAGE/$FACE.prg" -d "$DEVICE" -s "$ROOT/tools/sim-shell.sh"
