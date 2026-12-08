#!/usr/bin/env python3
"""Make a Connect IQ bitmap font (.fnt + .png) from a TrueType font.

Connect IQ reads fonts in the BMFont text format. The BMFont tool itself is
Windows-only, so this writes the same two files with Pillow (pip: pillow).

  tools/make-font.py --ttf FONT.ttf --weight 300 --size 150 \
      --chars "0123456789:" --centre ":" --out face/resources/fonts/time

--weight    weight to pick from a variable font (ignored for a fixed font)
--tracking  extra pixels added after every character (letter-spacing)
--centre    characters to centre vertically on the height of the digits
"""
import argparse
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont


def load(ttf, size, weight):
    font = ImageFont.truetype(ttf, size)
    try:
        axes = font.get_variation_axes()
    except OSError:
        return font                      # not a variable font
    values = []
    for axis in axes:
        name = axis["name"]
        name = name.decode() if isinstance(name, bytes) else name
        values.append(weight if name.lower() == "weight" else axis["default"])
    font.set_variation_by_axes(values)
    return font


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--ttf", required=True)
    ap.add_argument("--size", type=int, required=True)
    ap.add_argument("--weight", type=int, default=400)
    ap.add_argument("--chars", required=True)
    ap.add_argument("--tracking", type=int, default=0)
    ap.add_argument("--centre", default="")
    ap.add_argument("--out", required=True, help="output path without extension")
    args = ap.parse_args()

    font = load(args.ttf, args.size, args.weight)
    chars = sorted(set(args.chars))

    # Ink box of each character relative to its origin on the baseline.
    boxes = {}
    for ch in chars:
        if ch == " ":
            continue
        boxes[ch] = list(font.getbbox(ch, anchor="ls"))

    # Lift punctuation such as ":" so it sits at mid-height of the digits.
    digit = font.getbbox("0", anchor="ls")
    mid = (digit[1] + digit[3]) / 2
    for ch in args.centre:
        if ch in boxes:
            shift = round(mid - (boxes[ch][1] + boxes[ch][3]) / 2)
            boxes[ch][1] += shift
            boxes[ch][3] += shift

    top = min(b[1] for b in boxes.values())
    bottom = max(b[3] for b in boxes.values())
    line_height = bottom - top

    # Pack the glyphs into rows, one pixel apart.
    pad, max_width = 1, 1024
    x, y, row_h, sheet_w, places = pad, pad, 0, 0, {}
    for ch in chars:
        if ch == " ":
            continue
        l, t, r, b = boxes[ch]
        w, h = r - l, b - t
        if x + w + pad > max_width:
            x, y, row_h = pad, y + row_h + pad, 0
        places[ch] = (x, y, w, h)
        x += w + pad
        row_h = max(row_h, h)
        sheet_w = max(sheet_w, x)
    sheet_h = y + row_h + pad

    sheet = Image.new("L", (sheet_w, sheet_h), 0)
    draw = ImageDraw.Draw(sheet)
    lines = []
    for ch in chars:
        advance = round(font.getlength(ch)) + args.tracking
        if ch == " ":
            lines.append(f"char id=32 x=0 y=0 width=1 height=1 xoffset=0 yoffset=0 xadvance={advance} page=0 chnl=15")
            continue
        px, py, w, h = places[ch]
        l, t, _, _ = boxes[ch]
        real = font.getbbox(ch, anchor="ls")          # where the ink really is
        draw.text((px - real[0], py - real[1]), ch, font=font, fill=255, anchor="ls")
        lines.append(
            f"char id={ord(ch)} x={px} y={py} width={w} height={h} "
            f"xoffset={max(l, 0)} yoffset={t - top} xadvance={advance} page=0 chnl=15"
        )

    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out.with_suffix(".png"))
    name = Path(args.ttf).stem
    header = [
        f'info face="{name}" size={args.size} bold=0 italic=0 charset="" unicode=1 stretchH=100 '
        f"smooth=1 aa=1 padding=0,0,0,0 spacing=1,1 outline=0",
        f"common lineHeight={line_height} base={-top} scaleW={sheet_w} scaleH={sheet_h} pages=1 packed=0 "
        f"alphaChnl=0 redChnl=4 greenChnl=4 blueChnl=4",
        f'page id=0 file="{out.with_suffix(".png").name}"',
        f"chars count={len(lines)}",
    ]
    out.with_suffix(".fnt").write_text("\n".join(header + lines) + "\n")
    print(f"{out.with_suffix('.fnt')}: {len(lines)} glyphs, line height {line_height}, sheet {sheet_w}x{sheet_h}")


if __name__ == "__main__":
    main()
