"""Quellen der Bewegungen (Auftrag 59): holt einzelne Aufnahmen aus 100STYLE und liest BVH und GLB.

100STYLE (Ian Mason, CC BY 4.0, https://zenodo.org/records/8127870) ist als Ganzes 1,5 GB groß. Darum wird nur das
Inhaltsverzeichnis des Archivs und jede gebrauchte Datei einzeln per Teilabruf geholt. Nichts davon kommt ins Repo.
"""
import io
import json
import os
import struct
import threading
import urllib.request
import zipfile
import zlib
from concurrent.futures import ThreadPoolExecutor

import numpy as np

STYLE_URL = "https://zenodo.org/records/8127870/files/100STYLE.zip"
UAL2_URL = "https://opengameart.org/sites/default/files/universal_animation_library_2standard.zip"
EMM_URL = "https://zenodo.org/records/17220516/files/DataEMM.zip"
RUN_URL = "https://zenodo.org/records/4969580/files/subj%d_r1.zip"
UAL2_GLB = "Universal Animation Library 2 [Standard]/Unreal-Godot/UAL2_Standard.glb"
AGENT = {"User-Agent": "mocap-build/1"}


class _Remote(io.RawIOBase):
    """Datei auf einem Server, die nur die gelesenen Stücke lädt."""

    def __init__(self, url):
        self.url, self.pos = url, 0
        r = urllib.request.urlopen(urllib.request.Request(url, headers={**AGENT, "Range": "bytes=0-0"}), timeout=60)
        self.size = int(r.headers["Content-Range"].split("/")[1])

    def seekable(self):
        return True

    def readable(self):
        return True

    def tell(self):
        return self.pos

    def seek(self, off, whence=0):
        self.pos = off if whence == 0 else (self.pos + off if whence == 1 else self.size + off)
        return self.pos

    def readinto(self, buf):
        n = min(len(buf), self.size - self.pos)
        if n <= 0:
            return 0
        h = {**AGENT, "Range": "bytes=%d-%d" % (self.pos, self.pos + n - 1)}
        d = urllib.request.urlopen(urllib.request.Request(self.url, headers=h), timeout=120).read()
        buf[:len(d)] = d
        self.pos += len(d)
        return len(d)


def fetch_styles(cache, names):
    """Holt `Neutral_FW` usw. (und die Schnittliste) in den Ordner `cache`; vorhandene Dateien bleiben."""
    os.makedirs(cache, exist_ok=True)
    want = ["100STYLE/Frame_Cuts.csv"] + ["100STYLE/%s/%s.bvh" % (n.rsplit("_", 1)[0], n) for n in names]
    want = [w for w in want if not os.path.exists(os.path.join(cache, os.path.basename(w)))]
    local = threading.local()

    def one(w):
        if not hasattr(local, "zip"):
            local.zip = zipfile.ZipFile(io.BufferedReader(_Remote(STYLE_URL), 1 << 20))
        data = local.zip.read(w)
        p = os.path.join(cache, os.path.basename(w))
        with open(p + ".teil", "wb") as f:
            f.write(data)
        os.replace(p + ".teil", p)

    with ThreadPoolExecutor(3) as ex:
        list(ex.map(one, want))
    return len(want)


def fetch_emm(cache, names):
    """Aufnahmen aus „Environment-aware Motion Matching“ (53 MB, ein Archiv); behält nur die gebrauchten Dateien."""
    os.makedirs(cache, exist_ok=True)
    want = [n for n in names if not os.path.exists(os.path.join(cache, "emm_%s.bvh" % n))]
    if want:
        with zipfile.ZipFile(io.BufferedReader(_Remote(EMM_URL), 1 << 20)) as z:
            files = {os.path.basename(i)[:-4]: i for i in z.namelist() if i.endswith(".bvh")}
            for n in want:
                data = z.read(files[n])                  # erst ganz holen, dann schreiben: ein Abbruch ließ sonst eine leere Datei zurück
                with open(os.path.join(cache, "emm_%s.bvh" % n), "wb") as f:
                    f.write(data)


def fetch_runners(cache, people):
    """Messpunkte echter Läufer (Maus u. a. 2014, CC0, https://zenodo.org/records/4969580); behält je Person eine kleine Datei."""
    os.makedirs(cache, exist_ok=True)

    def one(i):
        out = os.path.join(cache, "run_%d.npz" % i)
        if os.path.exists(out):
            return
        raw = os.path.join(cache, "run_%d.zip" % i)              # 77 MB am Stück: ein Teilabruf spart hier nichts
        if not os.path.exists(raw):
            d = urllib.request.urlopen(urllib.request.Request(RUN_URL % i, headers=AGENT), timeout=300).read()
            with open(raw, "wb") as f:
                f.write(d)
        with zipfile.ZipFile(raw) as z:
            data = matlab(z.read([n for n in z.namelist() if n.startswith("kin")][0]))
        pts = {k: v[:15000, [0, 2, 1]] * np.array([-1, 1, 1.0]) for k, v in data.items() if v.ndim == 2 and v.shape[1] == 3}      # eine Minute, Achsen des Spiels
        np.savez_compressed(out, **{k: v.astype("f4") for k, v in pts.items()})

    with ThreadPoolExecutor(4) as ex:
        list(ex.map(one, people))


def matlab(d):
    """Zahlenfelder aus einer MATLAB-5-Datei (nur was hier vorkommt: gepackte Felder aus double)"""
    out, i = {}, 128
    while i + 8 <= len(d):
        kind, n = struct.unpack_from("<II", d, i)
        e = d[i + 8:i + 8 + n]
        i += 8 + n
        if kind == 15:
            e = zlib.decompress(e)[8:]
        parts, j = [], 0
        while j + 8 <= len(e) and len(parts) < 4:
            t, m = struct.unpack_from("<II", e, j)
            if t >> 16:                                      # kurzes Feld: Länge und Art in einem Wort
                parts.append((t & 0xFFFF, e[j + 4:j + 4 + (t >> 16)]))
                j += 8
            else:
                parts.append((t, e[j + 8:j + 8 + m]))
                j += 8 + (m + 7) // 8 * 8
        if len(parts) == 4 and parts[3][0] == 9:
            shape = np.frombuffer(parts[1][1], "<i4")
            out[parts[2][1].decode("ascii")] = np.frombuffer(parts[3][1], "<f8").reshape(shape, order="F")
    return out


def fetch_ual2(cache):
    os.makedirs(cache, exist_ok=True)
    p = os.path.join(cache, "UAL2_Standard.glb")
    if not os.path.exists(p):
        d = urllib.request.urlopen(urllib.request.Request(UAL2_URL, headers=AGENT), timeout=180).read()
        with zipfile.ZipFile(io.BytesIO(d)) as z, open(p, "wb") as f:
            f.write(z.read(UAL2_GLB))
    return p


def cuts(cache):
    """Brauchbarer Ausschnitt je Datei (Bilder): {"Neutral_FW": (start, stop)}"""
    out = {}
    with open(os.path.join(cache, "Frame_Cuts.csv")) as f:
        head = f.readline().strip().split(",")
        for line in f:
            c = line.strip().split(",")
            for i in range(1, len(head) - 1, 2):
                if i + 1 < len(c) and c[i].isdigit() and c[i + 1].isdigit():
                    out[c[0] + "_" + head[i].rsplit("_", 1)[0]] = (int(c[i]), int(c[i + 1]))
    return out


# --- Quaternionen (x, y, z, w), letzte Achse ------------------------------------------------------------------------------

def qmul(a, b):
    ax, ay, az, aw = np.moveaxis(np.asarray(a, float), -1, 0)
    bx, by, bz, bw = np.moveaxis(np.asarray(b, float), -1, 0)
    return np.stack([aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx,
                     aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz], -1)


def qinv(q):
    return np.asarray(q, float) * np.array([-1.0, -1.0, -1.0, 1.0])


def qrot(q, v):
    q, v = np.asarray(q, float), np.asarray(v, float)
    u, w = q[..., :3], q[..., 3:]
    t = 2.0 * np.cross(u, v)
    return v + w * t + np.cross(u, t)


def qaxis(axis, ang):
    ang = np.asarray(ang, float)
    return np.concatenate([np.sin(ang / 2)[..., None] * np.asarray(axis, float), np.cos(ang / 2)[..., None]], -1)


def qbetween(a, b):
    """kürzeste Drehung von Richtung a nach b"""
    a = a / np.linalg.norm(a, axis=-1, keepdims=True)
    b = b / np.linalg.norm(b, axis=-1, keepdims=True)
    q = np.concatenate([np.cross(a, b), 1.0 + np.sum(a * b, -1, keepdims=True)], -1)
    return q / np.maximum(np.linalg.norm(q, axis=-1, keepdims=True), 1e-9)


def qslerp(a, b, t):
    t = np.asarray(t, float)[..., None]
    d = np.sum(a * b, -1, keepdims=True)
    b = np.where(d < 0, -b, b)
    d = np.clip(np.abs(d), 0, 1)
    th = np.arccos(d)
    s = np.sin(th)
    lin = s < 1e-5
    s = np.where(lin, 1.0, s)
    q = np.where(lin, a + (b - a) * t, np.sin((1 - t) * th) / s * a + np.sin(t * th) / s * b)
    return q / np.linalg.norm(q, axis=-1, keepdims=True)


# --- BVH ------------------------------------------------------------------------------------------------------------------

class Bvh:
    """names, parents, offsets (m); rot[Bild, Knochen, 4] im Raum, pos[Bild, Knochen, 3] in m"""

    def __init__(self, path):
        names, parents, offs, stack = [], [], [], []
        end = False
        with open(path) as f:
            for line in f:
                w = line.split()
                if not w:
                    continue
                if w[0] in ("ROOT", "JOINT"):
                    parents.append(stack[-1] if stack else -1)
                    names.append(w[1])
                    offs.append([0, 0, 0])
                elif w[0] == "End":
                    end = True
                    parents.append(stack[-1])
                    names.append(names[stack[-1]] + "_End")
                    offs.append([0, 0, 0])
                elif w[0] == "{":
                    stack.append(len(names) - 1)
                elif w[0] == "}":
                    stack.pop()
                elif w[0] == "OFFSET":
                    offs[len(names) - 1] = [float(x) / 100.0 for x in w[1:4]]
                elif w[0] == "Frame" and w[1] == "Time:":
                    self.dt = float(w[2])
                    break
            data = np.array(f.read().split(), dtype=np.float64)
        chan = [n for n in names if not n.endswith("_End")]
        data = data.reshape(-1, 3 + 3 * len(chan))
        self.names, self.parents, self.offsets = names, parents, np.array(offs)
        unit = 1.0
        if abs(self.offsets[names.index("LeftKnee"), 1]) < 0.02:                # Datei in Metern statt Zentimetern
            unit = 100.0
            self.offsets *= unit
        n = len(data)
        self.rot = np.zeros((n, len(names), 4))
        self.pos = np.zeros((n, len(names), 3))
        rad = np.radians(data[:, 3:]).reshape(n, len(chan), 3)
        k = 0
        for i, nm in enumerate(names):
            if nm.endswith("_End"):
                loc = np.tile([0.0, 0, 0, 1], (n, 1))
            else:
                y, x, z = rad[:, k, 0], rad[:, k, 1], rad[:, k, 2]      # Reihenfolge der Kanäle: Y X Z
                loc = qmul(qmul(qaxis([0, 1, 0], y), qaxis([1, 0, 0], x)), qaxis([0, 0, 1], z))
                k += 1
            p = parents[i]
            if p < 0:
                self.rot[:, i] = loc
                self.pos[:, i] = data[:, :3] / 100.0 * unit
            else:
                self.rot[:, i] = qmul(self.rot[:, p], loc)
                self.pos[:, i] = self.pos[:, p] + qrot(self.rot[:, p], self.offsets[i])
        self.idx = {nm: i for i, nm in enumerate(names)}


# --- GLB / glTF -----------------------------------------------------------------------------------------------------------

class Gltf:
    """Liest Knotenbaum und Animationen; `sample(name, zeiten)` gibt örtliche Drehungen und Orte je Knoten."""

    def __init__(self, path):
        with open(path, "rb") as f:
            raw = f.read()
        if raw[:4] == b"glTF":
            n = struct.unpack("<I", raw[12:16])[0]
            self.doc = json.loads(raw[20:20 + n])
            self.bin = raw[20 + n + 8:]
        else:
            self.doc = json.loads(raw)
            with open(os.path.join(os.path.dirname(path), self.doc["buffers"][0]["uri"]), "rb") as f:
                self.bin = f.read()
        self.nodes = self.doc["nodes"]
        self.anims = {a["name"]: a for a in self.doc["animations"]}
        self.index = {n.get("name", str(i)): i for i, n in enumerate(self.nodes)}

    def _acc(self, i):
        a = self.doc["accessors"][i]
        v = self.doc["bufferViews"][a["bufferView"]]
        n = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}[a["type"]]
        o = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        return np.frombuffer(self.bin, "<f4", a["count"] * n, o).reshape(-1, n).astype(float)

    def length(self, name):
        return max(self.doc["accessors"][s["input"]]["max"][0] for s in self.anims[name]["samplers"])

    def sample(self, name, times):
        out = {}
        for c in self.anims[name]["channels"]:
            path = c["target"]["path"]
            if path not in ("rotation", "translation"):
                continue
            s = self.anims[name]["samplers"][c["sampler"]]
            t, v = self._acc(s["input"])[:, 0], self._acc(s["output"])
            i = np.clip(np.searchsorted(t, times, side="right") - 1, 0, max(len(t) - 2, 0))
            j = np.minimum(i + 1, len(t) - 1)
            u = np.clip((times - t[i]) / np.maximum(t[j] - t[i], 1e-6), 0, 1)
            if s.get("interpolation") == "STEP":
                u = u * 0
            r = qslerp(v[i], v[j], u) if path == "rotation" else v[i] + (v[j] - v[i]) * u[:, None]
            out[(self.nodes[c["target"]["node"]]["name"], path)] = r
        return out
