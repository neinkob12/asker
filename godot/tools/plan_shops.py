#!/usr/bin/env python3
"""Malt die Grundrisse aus tools/plan_shops.gd auf Blätter: python3 tools/plan_shops.py <plaene.json> <Ordner> [Spalten]

Grau = Körper, rot gestrichelt = weggelassen, grün = Weg, blau = Warenfach, orange = Kunde, violett = Mitarbeiter, unten die Straße mit Tür und Fenstern."""
import json
import math
import sys

from PIL import Image, ImageDraw

S = 46


def one(r):
    w, d = r["plan"]["w"], r["plan"]["d"]
    im = Image.new("RGB", (int((max(w, 7.6) + 0.8) * S), int((d + 1.5) * S)), "white")
    g = ImageDraw.Draw(im)
    ox, oz = im.width / 2, (d / 2 + 0.7) * S

    def p(x, z):
        return ox + x * S, oz + z * S
    for x, z, a, b in r["lanes"]:
        g.rectangle([p(x, z), p(x + a, z + b)], fill="#d5f0d5")
    for x, y, z, a, h, b, yaw in r["solids"]:
        if y > 2.2 or y < 0 or h * b * a > 30:
            continue
        c, s = math.cos(yaw), math.sin(yaw)
        q = [(x + u * a / 2 * c + v * b / 2 * s, z - u * a / 2 * s + v * b / 2 * c) for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        g.polygon([p(*k) for k in q], fill="#b9b9b9" if h > 1.3 else "#dcdcdc", outline="#555")
    seen = set()
    for key, x, y, z, a, h, b in r["puts"]:
        if y < 0.2 and h > 0.3 and a * b > 0.05:
            g.rectangle([p(x, z), p(x + a, z + b)], outline="#999")
            if a * b > 0.12 and (key, round(x)) not in seen:
                seen.add((key, round(x)))
                g.text(p(x + 0.02, z + b / 2 - 0.1), key[:14], fill="#333")
    for key, x, y, z, a, h, b in r["gone"]:
        g.rectangle([p(x, z), p(x + a, z + b)], outline="#e02020")
        g.text(p(x + 0.02, z + 0.02), key[:14], fill="#e02020")
    g.rectangle([p(-w / 2, -d / 2), p(w / 2, d / 2)], outline="#000", width=2)
    for a, b in r["plan"]["spans"]:
        g.line([p(a, d / 2 + 0.1), p(b, d / 2 + 0.1)], fill="#30a0ff", width=5)
    dx, dw = r["plan"]["door_x"], r["plan"]["door_w"]
    g.line([p(dx - dw / 2, d / 2 + 0.1), p(dx + dw / 2, d / 2 + 0.1)], fill="#10a010", width=7)
    for x, _, z, yaw, _ in r["stations"]:
        g.ellipse([p(x - 0.09, z - 0.09), p(x + 0.09, z + 0.09)], fill="#2050e0")
    for x, _, z, yaw in r["spots"]:
        g.ellipse([p(x - 0.13, z - 0.13), p(x + 0.13, z + 0.13)], fill="#f09020")
        g.line([p(x, z), p(x + math.sin(yaw) * 0.35, z + math.cos(yaw) * 0.35)], fill="#a05000", width=2)
    x, _, z = r["clerk"]
    g.ellipse([p(x - 0.2, z - 0.2), p(x + 0.2, z + 0.2)], fill="#9030c0")
    x, _, z = r["counter"]
    g.ellipse([p(x - 0.1, z - 0.1), p(x + 0.1, z + 0.1)], fill="#ff30c0")
    g.text((4, 2), f"{r['id']}  {r['kind']} {w:.1f}x{d:.1f}  weg {len(r['gone'])}", fill="#000")
    return im


def main():
    rows = json.load(open(sys.argv[1], encoding="utf-8"))
    cols = int(sys.argv[3]) if len(sys.argv) > 3 else 4
    kinds = sorted({r["kind"] for r in rows})
    for k in kinds:
        ims = [one(r) for r in rows if r["kind"] == k]
        cw, ch = max(i.width for i in ims), max(i.height for i in ims)
        n = math.ceil(len(ims) / cols)
        sheet = Image.new("RGB", (cw * min(cols, len(ims)), ch * n), "white")
        for i, im in enumerate(ims):
            sheet.paste(im, (i % cols * cw, i // cols * ch))
        sheet.save(f"{sys.argv[2]}/{k}.png")
    print(len(rows), "Grundrisse,", len(kinds), "Blätter")


if __name__ == "__main__":
    main()
