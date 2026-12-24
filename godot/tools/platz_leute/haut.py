"""Vorzeige-Platz, Leute: Bilder. Haut (Farbe, Relief; Alpha = Haaransatz und Bart), Augen, Haarsträhnen, Brauen und Wimpern, Stoffe."""
import glob
import os

import numpy as np
from PIL import Image
from scipy import ndimage

import leute
import mh

Image.MAX_IMAGE_PIXELS = None
SIZE = 2048
SYS = "makehuman_system_assets_cc0/skins/"
# Name -> (Bild, Farbfaktor, Rötung)
SKINS = {
    "m_mittel": SYS + "middleage_caucasian_male",
    "f_hell": SYS + "young_caucasian_female2",
    "m_dunkel": SYS + "young_african_male",
    "m_alt": SYS + "old_caucasian_male",
    "m_olive": SYS + "young_caucasian_male2",
    "f_dunkel": SYS + "middleage_african_female",
    "f_alt": SYS + "old_caucasian_female",
    "f_asia": SYS + "young_asian_female",
}
# Kopf auf dem Original (2048er Bild): x0, y0, x1, y1; auf unserem Bild steht er rechts, 1,4-fach vergrößert, alles andere links
HEAD_BOX = (1290, 360, 2048, 1750)
HEAD_TO = (984, 37, 2048, 2011)
REST_BOX = (0, 0, 1700, 2048)
REST_TO = (0, 0, 968, 2048)


def head_islands(base):
    """Flächen des Kopfes: hängen in der Kachelung mit der Nasenspitze zusammen."""
    parent = list(range(len(base.vt)))

    def root(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i
    for f in base.body:
        for a in f[1:]:
            parent[root(a[1])] = root(f[0][1])
    v = base.v
    body = sorted({a[0] for f in base.body for a in f})
    nose = max((i for i in body if v[i, 1] > 6.5), key=lambda i: v[i, 2])
    r = root([a[1] for f in base.body for a in f if a[0] == nose][0])
    return np.array([root(f[0][1]) == r for f in base.body])


def map_uv(uv, head):
    """Alte Kachelkoordinate (0..1, v nach oben) -> neue (v nach unten, wie Godot)."""
    x, y = uv[..., 0] * SIZE, (1 - uv[..., 1]) * SIZE
    b, t = (HEAD_BOX, HEAD_TO) if head else (REST_BOX, REST_TO)
    return np.stack([(t[0] + (x - b[0]) * (t[2] - t[0]) / (b[2] - b[0])) / SIZE, (t[1] + (y - b[1]) * (t[3] - t[1]) / (b[3] - b[1])) / SIZE], -1)


def picture(folder):
    c = [f for f in sorted(glob.glob(mh.SRC + "/" + folder + "/*.png")) if not any(k in f for k in ("NRM", "SPEC", "objnorm"))]
    return Image.open(c[0]).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)


def repack(im):
    out = Image.new("RGB", (SIZE, SIZE))
    r = im.crop(REST_BOX).resize((REST_TO[2] - REST_TO[0], REST_TO[3] - REST_TO[1]), Image.LANCZOS)
    out.paste(r, REST_TO[:2])
    # der rechte Rand des Originals (Arme) überlappt den Kopf nicht: der Kopf kommt aus seinem eigenen Ausschnitt
    h = im.crop(HEAD_BOX).resize((HEAD_TO[2] - HEAD_TO[0], HEAD_TO[3] - HEAD_TO[1]), Image.LANCZOS)
    big = Image.new("RGB", (SIZE - HEAD_TO[0] + 16, SIZE))
    out.paste(h.resize((HEAD_TO[2] - HEAD_TO[0], 40)).crop((0, 0, HEAD_TO[2] - HEAD_TO[0], 40)), (HEAD_TO[0], 0))
    out.paste(h, HEAD_TO[:2])
    del big
    return np.asarray(out, np.float32) / 255


def lum(a):
    return a @ np.array([0.30, 0.59, 0.11], np.float32)


def mask_scalp():
    """Haaransatz 0..1 aus einer Haut, auf der er deutlich gezeichnet ist (kurzes dunkles Haar)."""
    a = lum(repack(picture(SYS + "young_african_male")))
    a = ndimage.gaussian_filter(a, 7)
    m = np.clip((0.215 - a) / 0.09, 0, 1)
    m[:, :HEAD_TO[0] + 6] = 0
    # Augen, Mund, Ohr, Kinnschatten sind auch dunkel: nur die große Fläche am Rand zählt
    lab, n = ndimage.label(m > 0.5)
    big = np.argmax(np.bincount(lab.ravel())[1:]) + 1
    keep = ndimage.gaussian_filter((ndimage.binary_fill_holes(lab == big)).astype(np.float32), 9)
    return np.clip(keep * 1.25 - 0.12, 0, 1)


def mask_beard():
    a = lum(repack(picture(SYS + "middleage_caucasian_male")))
    b = lum(repack(picture("skins02_cc0/skins/jartur69_middleage_slavic_male_with_genitals_and_beard")))
    d = ndimage.gaussian_filter(a / max(a.mean(), 1e-3) - b / max(b.mean(), 1e-3), 14)
    sc = mask_scalp()
    d = d * (ndimage.gaussian_filter(sc, 25) < 0.06)
    d[:, :HEAD_TO[0] + 6] = 0
    m = np.clip((d - 0.06) / 0.16, 0, 1)
    lab, n = ndimage.label(m > 0.35)
    if n == 0:
        return m * 0
    big = np.argmax(np.bincount(lab.ravel())[1:]) + 1
    jaw = np.clip(ndimage.gaussian_filter((lab == big).astype(np.float32), 8) * m * 1.3, 0, 1)
    return full_beard(jaw)


def full_beard(jaw):
    """Zum Kieferstreifen der Vorlage: Oberlippe, Mundwinkel, Kinn und ein lichter Übergang zur Wange. Der Kopf liegt im Bild auf der Seite (u läuft
    von der Stirn zum Kinn, v von Ohr zu Ohr)."""
    n = jaw.shape[0]
    v, u = np.mgrid[0:n, 0:n].astype(np.float32) / n
    w = np.abs(v - 0.5)

    def line(pts, r):
        d = np.full_like(u, 9.0)
        for (a, b), (c, e) in zip(pts[:-1], pts[1:]):
            t = np.clip(((u - a) * (c - a) + (w - b) * (e - b)) / max((c - a) ** 2 + (e - b) ** 2, 1e-9), 0, 1)
            d = np.minimum(d, np.hypot(u - a - t * (c - a), w - b - t * (e - b)))
        return np.clip(1.4 - d / r, 0, 1)
    lip = np.clip(1.6 - np.hypot((u - MOUTH[0]) / MOUTH[1], w / MOUTH[2]) * 1.05, 0, 1) * 3
    face = np.maximum.reduce([line(BEARD["bart"], 0.013), line(BEARD["winkel"], 0.012), line(BEARD["kinn"], 0.022), line(BEARD["kiefer"], 0.022)])
    cheek = line(BEARD["wange"], 0.040) * 0.42
    out = np.maximum(np.maximum(jaw, face), cheek) * (1 - np.clip(lip, 0, 1))
    return ndimage.gaussian_filter(out, 0.004 * n)


MOUTH = (0.873, 0.0125, 0.032)          # Mitte und halbe Größe der Lippen im Bild (u, Länge in u, Länge in v)
BEARD = {                              # Linien (u, Abstand von der Gesichtsmitte)
    "bart": [(0.842, 0.004), (0.848, 0.026), (0.862, 0.042)],
    "winkel": [(0.862, 0.044), (0.905, 0.044)],
    "kinn": [(0.905, 0.0), (0.925, 0.0), (0.945, 0.0), (0.930, 0.035)],
    "kiefer": [(0.925, 0.04), (0.905, 0.09), (0.870, 0.13), (0.825, 0.165)],
    "wange": [(0.880, 0.075), (0.850, 0.115), (0.820, 0.145)],
}


def pores(rng, s):
    """Feines Relief: Zellen verschiedener Größe (Poren) und feine Linien, -1..1."""
    out = np.zeros((SIZE, SIZE), np.float32)
    for sig, k in ((0.8, 0.6), (1.5, 0.4), (3.0, 0.12)):
        n = ndimage.gaussian_filter(rng.standard_normal((SIZE, SIZE)).astype(np.float32), sig, mode="wrap")
        out += k * n / n.std()
    return np.clip(out * 0.4, -1, 1) * s


def normal_from(h, strength):
    gx = ndimage.sobel(h, 1) / 8 * strength
    gy = ndimage.sobel(h, 0) / 8 * strength
    n = np.stack([-gx, gy, np.ones_like(h)], -1)          # Godot/OpenGL: Grün nach oben
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n * 0.5 + 0.5


def save(a, path, q=92):
    im = Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8))
    im.save(path, quality=q, method=6, exact=True) if path.endswith("webp") else im.save(path)
    settings(path)
    print("Bild", os.path.basename(path), im.size, os.path.getsize(path) // 1024, "KB", flush=True)


def settings(path):
    """Einstellungen für den Import: verdichtet für die Grafikkarte, mit kleineren Stufen; bei Haar bleibt die Dichte in der Ferne erhalten."""
    if os.path.exists(path + ".import"):
        return
    n = os.path.basename(path)
    cut = n in ("haar.webp", "brauen.webp")
    open(path + ".import", "w").write("""[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://assets/platz/leute/%s"

[params]

compress/mode=2
compress/high_quality=true
compress/normal_map=%d
mipmaps/generate=true
mipmaps/preserve_alpha_test_coverage=%s
mipmaps/alpha_test_threshold=0.42
detect_3d/compress_to=0
""" % (n, 1 if n.endswith("_n.webp") else 2, "true" if cut else "false"))


def skins(out, only):
    sc, be = mask_scalp(), mask_beard()
    np.savez_compressed(os.path.join(os.path.dirname(os.path.abspath(__file__)), "masken.npz"), scalp=(sc[::4, ::4] * 255).astype(np.uint8), beard=(be[::4, ::4] * 255).astype(np.uint8))
    for name, src in SKINS.items():
        if only and name not in only:
            continue
        rng = np.random.default_rng(len(name) * 7 + ord(name[0]))
        a = repack(picture(src))
        l0 = lum(a)
        # Kopfhaut: das gemalte Stoppelhaar durch Hautton ersetzen, der Shader färbt sie nach der Haarfarbe
        face = (ndimage.gaussian_filter(sc, 20) < 0.02)
        face[:, :HEAD_TO[0] + 40] = False
        tone = np.median(a[face & (l0 > np.percentile(l0[face], 40))], axis=0)
        k = np.clip(ndimage.gaussian_filter(sc, 10) * 1.3, 0, 1)[..., None]
        soft = np.stack([ndimage.gaussian_filter(a[..., c], 60) for c in range(3)], -1)
        soft = np.broadcast_to(tone, a.shape)
        a = a * (1 - k) + soft * k
        # feine Zeichnung: Poren und Flecken, die das vergrößerte Foto nicht mehr hat
        po = pores(rng, 1.0)
        blot = ndimage.gaussian_filter(rng.standard_normal((SIZE, SIZE)).astype(np.float32), 26, mode="wrap")
        blot /= blot.std()
        a = a * (1 + 0.055 * po[..., None]) * (1 + np.array([0.010, -0.012, -0.012]) * blot[..., None])
        l1 = lum(a)
        hp = (l1 - ndimage.gaussian_filter(l1, 9)) / np.maximum(ndimage.gaussian_filter(l1, 30), 0.03)
        hp2 = (l1 - ndimage.gaussian_filter(l1, 3)) / np.maximum(ndimage.gaussian_filter(l1, 30), 0.03)
        h = np.clip(hp, -0.35, 0.35) * 1.5 * (1 - k[..., 0]) + np.clip(hp2, -0.2, 0.2) * 0.8 * (1 - k[..., 0]) + po * 0.16
        n = normal_from(ndimage.gaussian_filter(h, 0.7), 5.0)
        save(a, out + "/haut_%s.webp" % name)
        save(n[..., :3], out + "/haut_%s_n.webp" % name, 76)
    save(be[::2, ::2], out + "/bart.webp", 85)


EYES = ["brown", "blue", "green", "grey", "brownlight", "deepblue"]


def eyes(out):
    tiles = []
    for e in EYES:
        im = Image.open(mh.SRC + "/makehuman_system_assets_cc0/eyes/materials/%s_eye.png" % e).convert("RGB")
        w = im.width
        c, r = (0.290 * w, 0.708 * w), 0.20 * w
        tiles.append(im.crop((int(c[0] - r), int(c[1] - r), int(c[0] + r), int(c[1] + r))).resize((512, 512), Image.LANCZOS))
    W = Image.new("RGB", (512 * 3, 1024))
    for i, t in enumerate(tiles):
        W.paste(t, ((i % 3) * 512, (i // 3) * 512))
    save(np.asarray(W, np.float32) / 255, out + "/augen.webp", 93)


def mats_of(cl):
    """Bilder eines Stücks aus der mhmat: (Farbe, Relief)."""
    d = n = None
    for m in sorted(glob.glob(cl.dir + "/*.mhmat")):
        if cl.meta.get("material") and os.path.basename(m) != cl.meta["material"][0]:
            continue
        for l in open(m, errors="replace"):
            q = l.split()
            if len(q) > 1 and q[0] == "diffuseTexture":
                d = os.path.join(cl.dir, " ".join(q[1:]))
            if len(q) > 1 and q[0] == "normalmapTexture":
                n = os.path.join(cl.dir, " ".join(q[1:]))

    def ok(p):
        if not p or not os.path.exists(p):
            return None
        try:
            Image.open(p)
            return p
        except Exception:
            return None
    d = ok(d)
    if d is None:
        c = [f for f in sorted(glob.glob(cl.dir + "/*.png")) if ok(f) and "norm" not in f.lower()]
        d = c[0] if c else None
    return d, ok(n)


def small_hair(out):
    """Brauen und Wimpern aller Menschen auf einem Bild (nur Alpha und Helligkeit); Kacheln 4 x 4."""
    names = small_names()
    W = np.zeros((1024, 1024, 4), np.float32)
    for i, n in enumerate(names):
        d, _ = mats_of(mh.Cloth(mh.find(n)))
        im = np.asarray(Image.open(d).convert("RGBA").resize((512, 256), Image.LANCZOS), np.float32) / 255
        x, y = (i % 2) * 512, (i // 2) * 256
        W[y:y + 256, x:x + 512] = im
    l = lum(W[..., :3])
    save(np.stack([l, l, l, W[..., 3]], -1), out + "/brauen.webp", 92)


def small_names():
    s = []
    for b in leute.BODIES.values():
        for k in ("brow", "lash"):
            if b[k] not in s:
                s.append(b[k])
    return s[:8]


def fabrics(out, only):
    for name, c in leute.CLOTHES.items():
        if only and c["tex"] not in only and name not in only:
            continue
        cl = mh.Cloth(mh.find(name))
        d, n = mats_of(cl)
        size = c.get("size", 1024)
        im = Image.open(d).convert("RGBA").resize((size, size), Image.LANCZOS)
        a = np.asarray(im, np.float32) / 255
        if a[..., 3].min() > 0.98 or c.get("opaque"):
            a = a[..., :3]
        if c.get("plain"):              # sehr dunkles Bild: nur Zeichnung und Reißverschluss behalten, die Farbe kommt aus `ton`
            l = lum(a[..., :3])
            zip_ = ndimage.gaussian_filter(((l > 0.18) & (ndimage.uniform_filter((l > 0.9).astype(np.float32), 41) < 0.35)).astype(np.float32), 1)
            g = np.where(l > 0.9, 0.45, np.clip(0.45 + (l - np.median(l[l < 0.5])) * 5, 0.30, 0.62))
            g = g * (1 - zip_) + 0.62 * zip_
            a = np.repeat(g[..., None], 3, -1).astype(np.float32)
        save(a, out + "/stoff_%s.webp" % c["tex"], 90)
        q = a.reshape(-1, a.shape[-1])
        q = q[(q[:, 3] > 0.5) if q.shape[1] == 4 else slice(None)]
        print("Stoff %s mitte %.3f" % (c["tex"], float(np.median(lum(q[:, :3]) ** 2.2))))          # für `mitte` in leute_daten.gd
        if n:
            nn = np.asarray(Image.open(n).convert("RGB").resize((size, size), Image.LANCZOS), np.float32) / 255
        else:
            l = lum(a[..., :3])
            h = np.clip((l - ndimage.gaussian_filter(l, 12)) / max(l.mean(), 0.05), -0.5, 0.5)
            nn = normal_from(ndimage.gaussian_filter(h, 1.0), 3.0)
        save(nn, out + "/stoff_%s_n.webp" % c["tex"], 88)


def textures(out, only):
    os.makedirs(out, exist_ok=True)
    only = [x for x in only.split(",") if x]
    skins(out, only)
    if not only or "augen" in only:
        eyes(out)
    if not only or "haar" in only:
        import haar
        save(haar.strand_atlas(1024).astype(np.float32) / 255, out + "/haar.webp", 92)
        small_hair(out)
    if not only or "zeug" in only:
        import zeug
        c, n = zeug.atlas(2048)
        save(c, out + "/stoff_zeug.webp", 90)
        save(n, out + "/stoff_zeug_n.webp", 88)
    fabrics(out, only)
