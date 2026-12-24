#!/usr/bin/env python3
"""Bögen aus den Bildern von shot_shop_all.gd: python3 tools/shot_sheets.py <Ordner> <Ziel> [Spalten] [Breite je Bild] [Zeilen je Bogen]

Je Laden stehen seine Blicke nebeneinander, die Kennung darüber; je Raumart ein Bogen (lange Arten mehrere)."""
import sys
from collections import defaultdict
from pathlib import Path

from PIL import Image, ImageDraw


def main():
    src, out = Path(sys.argv[1]), Path(sys.argv[2])
    cols = int(sys.argv[3]) if len(sys.argv) > 3 else 2
    wide = int(sys.argv[4]) if len(sys.argv) > 4 else 320
    rows = int(sys.argv[5]) if len(sys.argv) > 5 else 6
    out.mkdir(parents=True, exist_ok=True)
    order = ["tuer", "kasse", "hinten", "oben", "front"]
    kinds = defaultdict(lambda: defaultdict(list))
    for f in sorted(src.glob("*~*~*.jpg")):
        kind, key, view = f.stem.split("~")
        kinds[kind][key].append((order.index(view), f))
    for kind, shops in kinds.items():
        keys = sorted(shops)
        n = max(len(v) for v in shops.values())
        with Image.open(shops[keys[0]][0][1]) as im:
            high = wide * im.height // im.width
        for page in range(0, len(keys), cols * rows):
            some = keys[page:page + cols * rows]
            sheet = Image.new("RGB", (cols * (n * wide + 8), -(-len(some) // cols) * (high + 16)), "white")
            g = ImageDraw.Draw(sheet)
            for i, key in enumerate(some):
                x, y = i % cols * (n * wide + 8), i // cols * (high + 16)
                g.text((x + 3, y + 2), key, fill="black")
                for k, (_, f) in enumerate(sorted(shops[key])):
                    with Image.open(f) as im:
                        sheet.paste(im.resize((wide, high)), (x + k * wide, y + 15))
            sheet.save(out / f"{kind}_{page // (cols * rows) + 1}.jpg", quality=86)
    print(sum(len(v) for v in kinds.values()), "Läden,", len(list(out.glob("*.jpg"))), "Bögen")


if __name__ == "__main__":
    main()
