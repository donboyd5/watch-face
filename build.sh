#!/usr/bin/env bash
# Build a watch face with the Connect IQ SDK installed on the Windows side.
#   ./build.sh <face-dir> [device]      e.g. ./build.sh digital-basic
# Output: bin/<face-dir>-<device>.prg  (copy to GARMIN/APPS on the watch)
set -euo pipefail

FACE="${1:?usage: ./build.sh <face-dir> [device]}"
FACE="${FACE%/}"
DEVICE="${2:-fenix9pro51mm}"
# The SDK Manager installs under the Windows user's roaming AppData folder.
if [ -z "${CIQ_HOME:-}" ]; then
    APPDATA_WIN="$(/mnt/c/Windows/System32/cmd.exe /c 'echo %APPDATA%' 2>/dev/null | tr -d '\r\n')"
    CIQ_HOME="$(wslpath -u "$APPDATA_WIN")/Garmin/ConnectIQ"
fi
CIQ_KEY="${CIQ_KEY:-$HOME/.config/connectiq/developer_key.der}"

# current-sdk.cfg holds the Windows path of the SDK selected in the SDK Manager
SDK="$(wslpath -u "$(tr -d '\r\n' < "$CIQ_HOME/current-sdk.cfg")")"
SDK="${SDK%/}"

# On Linux the compiler looks for device profiles in ~/.Garmin/ConnectIQ,
# so point that at the Windows install.
if [ ! -e "$HOME/.Garmin/ConnectIQ" ]; then
    mkdir -p "$HOME/.Garmin"
    ln -s "$CIQ_HOME" "$HOME/.Garmin/ConnectIQ"
    echo "Linked ~/.Garmin/ConnectIQ -> $CIQ_HOME"
fi

ROOT="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$ROOT/bin"
OUT="$ROOT/bin/$FACE-$DEVICE.prg"

java -Xms1g -Dfile.encoding=UTF-8 \
    -classpath "$SDK/bin/monkeybrains.jar" com.garmin.monkeybrains.Monkeybrains \
    -f "$ROOT/$FACE/monkey.jungle" -d "$DEVICE" -o "$OUT" -y "$CIQ_KEY" -w -l 2 "${@:3}"

echo "Built $OUT"
