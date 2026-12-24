"""Import-Einstellungen der Dateien in assets/platz/natur/ (Auftrag 68): VRAM-Kompression, Mipmaps, Freistellung in den Mipmaps erhalten; Modelle ohne
eigene LOD-Stufen (die Stufen baut build_trees.py selbst). Nach dem ersten `--import` laufen lassen, danach noch einmal importieren."""
import re
from pathlib import Path

D = Path(__file__).resolve().parents[2] / "assets/platz/natur"


def put(s, key, val):
    return re.sub(rf"(?m)^{re.escape(key)}=.*$", f"{key}={val}", s)


for p in sorted(D.rglob("*.import")):
    s = old = p.read_text()
    n = p.name
    if n.endswith(".glb.import"):
        s = put(put(s, "meshes/generate_lods", "false"), "meshes/ensure_tangents", "false")
        s = put(put(s, "meshes/create_shadow_meshes", "false"), "meshes/light_baking", "0")
    else:
        s = put(put(s, "compress/mode", "2"), "mipmaps/generate", "true")
        s = put(put(s, "compress/high_quality", "true"), "detect_3d/compress_to", "0")
        if "normale" in n:
            s = put(s, "compress/normal_map", "1")
        if ("_laub.webp" in n or "_fern.webp" in n):
            s = put(put(s, "mipmaps/preserve_alpha_test_coverage", "true"), "mipmaps/alpha_test_threshold", "0.42")
    if s != old:
        p.write_text(s)
        print("geändert:", n)
