#!/usr/bin/env bash
# Regenerate this face's bitmap fonts from the Jost typeface (needs python3 with pillow).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
MAKE="$HERE/../../tools/make-font.py"
TTF="$HERE/Jost[wght].ttf"
OUT="$HERE/../resources/fonts"

"$MAKE" --ttf "$TTF" --weight 300 --size 156 --chars "0123456789:" --centre ":" --out "$OUT/time"
"$MAKE" --ttf "$TTF" --weight 400 --size 30 --tracking 5 --chars "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 " --out "$OUT/label"
"$MAKE" --ttf "$TTF" --weight 400 --size 38 --tracking 2 --chars "0123456789°%-" --out "$OUT/value"
