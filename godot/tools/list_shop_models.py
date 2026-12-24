"""Liste aller Ladenmodelle mit Maßen (Breite × Höhe × Tiefe in m): python3 tools/list_shop_models.py [Teil des Namens]"""
import json, pathlib, re, sys
A = pathlib.Path(__file__).resolve().parent.parent / "assets/shops"
want = sys.argv[1] if len(sys.argv) > 1 else ""
for f in sorted(A.glob("*.json")):
    fam = {}
    for k, v in json.loads(f.read_text()).items():
        if want in k and "max" in v:
            s = [b - a for a, b in zip(v["min"], v["max"])]
            size = "%.2f×%.2f×%.2f" % tuple(s)
            m = re.match(r"(.*)_(\d+)$", k)
            fam.setdefault((m.group(1) + "_#" if m else k, size), []).append(m.group(2) if m else "")
    print("==", f.stem)
    seen = {}
    for (k, size), n in fam.items():
        seen.setdefault(k, []).append((n, size))
    print(" | ".join(("%s[%s] %s" % (k[:-2], ",".join(sum((n for n, _ in v), [])), v[0][1])) if k.endswith("_#") else "%s %s" % (k, v[0][1]) for k, v in seen.items()))
