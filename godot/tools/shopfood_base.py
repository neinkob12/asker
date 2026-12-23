"""Gemeinsames für alle Läden: Kassen, Kartengerät, Theken, Platten, Lampen (Auftrag 64). Aufruf über build_shop_food.py."""
import math

from shopkit import Shop, arc3, disc, fit_text, mix, rot, rrect

DARK = "#1b1d20"
GREY = "#3a3d41"


def cells(s):
    # Kassenbildschirm (Bedienseite): Tastenfelder mit Warengruppen, rechts der Bon
    im, d = s.cell("kasse_schirm", 320, 200, "#e9edf0")
    d.rectangle((0, 0, 320, 18), fill="#20425e")
    fit_text(d, (6, 2, 120, 16), "Kasse 1   14:32", "sans", "#ffffff")
    cols = ["#e07a2f", "#3b8f5a", "#c9423a", "#d9b13b", "#3f73b5", "#7d5aa6"]
    for y in range(4):
        for x in range(4):
            c = cols[(x * 2 + y * 3) % 6]
            d.rounded_rectangle((6 + x * 49, 26 + y * 42, 50 + x * 49, 63 + y * 42), 5, fill=c)
            d.rectangle((13 + x * 49, 41 + y * 42, 41 + x * 49, 44 + y * 42), fill="#ffffff")
            d.rectangle((13 + x * 49, 48 + y * 42, 32 + x * 49, 50 + y * 42), fill="#ffffffaa")
    d.rectangle((206, 24, 316, 150), fill="#ffffff", outline="#b8c0c6")
    for k in range(6):
        d.rectangle((212, 32 + k * 14, 212 + 40 + (k * 17) % 26, 36 + k * 14), fill="#5a646c")
        d.rectangle((292, 32 + k * 14, 310, 36 + k * 14), fill="#5a646c")
    fit_text(d, (212, 122, 310, 146), "12,40 €", "sans", "#101418")
    d.rounded_rectangle((206, 156, 258, 194), 5, fill="#c9423a")
    d.rounded_rectangle((264, 156, 316, 194), 5, fill="#2f9e58")
    fit_text(d, (268, 166, 312, 184), "BAR", "sans", "#ffffff")
    im, d = s.cell("kasse_kunde", 240, 90, "#0c2233")
    fit_text(d, (10, 6, 230, 28), "Schön, dass du da bist", "sans", "#8fd0ff")
    fit_text(d, (10, 32, 230, 84), "12,40 €", "sans", "#ffffff")
    im, d = s.cell("kasse_leiste", 240, 40, "#04140c")
    fit_text(d, (8, 4, 232, 36), "GUTEN TAG", "condensed", "#5dffb0")
    im, d = s.cell("karte_schirm", 120, 90, "#dff0ea")
    d.rectangle((0, 0, 120, 16), fill="#1c6b57")
    fit_text(d, (8, 18, 112, 42), "12,40 €", "sans", "#0f1c18")
    fit_text(d, (8, 45, 112, 58), "Karte vorhalten", "sans", "#0f1c18")
    for k in range(3):
        d.arc((48 - k * 5, 74 - k * 3, 72 + k * 5, 98 + k * 3), 215, 325, fill="#1c6b57", width=3)
    im, d = s.cell("bon", 60, 150, "#fbfbf8")
    fit_text(d, (8, 6, 52, 16), "BON 0417", "condensed", "#444444")
    for k in range(9):
        d.rectangle((6, 24 + k * 10, 24 + (k * 13) % 14, 27 + k * 10), fill="#777777")
        d.rectangle((44, 24 + k * 10, 54, 27 + k * 10), fill="#777777")
    d.rectangle((6, 118, 54, 119), fill="#333333")
    fit_text(d, (6, 122, 54, 140), "12,40", "condensed", "#222222")


def kasse():
    """Touch-Kasse auf Geldlade, Bedienseite −z, kleine Kundenanzeige nach +z, Bondrucker daneben."""
    p = Shop("kasse", split=0.0, ao=0.12)
    # Geldlade
    p.wear = 0.67
    p.fett = 0.33
    p.box("stahl", (0, 0.055, 0), (0.41, 0.10, 0.42), "#54585e", bevel=0.008, n=2)
    p.box("stahl", (0, 0.055, -0.213), (0.385, 0.078, 0.012), "#73787f", bevel=0.004)
    p.box("chrom", (0, 0.028, -0.222), (0.12, 0.008, 0.012), "#b8bcc0", bevel=0.002)
    p.place((0, 0.066, -0.2185), rot(180))
    p.lathe("chrom", [(0.011, 0), (0.011, 0.006), (0.008, 0.008), (0, 0.008)], "#c5c9cc", seg=12, axis="z")
    p.place()
    p.box("matt", (0, 0.066, -0.2265), (0.002, 0.009, 0.002), "#111111", n=0)
    for x in (-0.17, 0.17):
        for z in (-0.17, 0.17):
            p.lathe("gummi", [(0.012, 0), (0.012, 0.006)], "#111111", seg=8, center=(x, 0, z))
    # Standfuß und Schirm (15 Zoll), zur Bedienung geneigt
    p.lathe("alu", [(0.085, 0.105), (0.085, 0.112), (0.078, 0.118), (0.03, 0.122), (0, 0.122)], "#54585e", seg=24, center=(-0.03, 0, 0.02))
    p.box("alu", (-0.03, 0.18, 0.045), (0.055, 0.14, 0.022), "#5b6066", bevel=0.008, n=2, turn=rot(0, 14))
    t = rot(180, -22)
    p.place((-0.03, 0.285, 0.0), t)
    p.box("alu", (0, 0, -0.006), (0.367, 0.247, 0.024), "#4d5157", bevel=0.009, n=2)
    p.box("plastik", (0, 0, 0.003), (0.355, 0.235, 0.014), "#191b1e", bevel=0.005, n=1)
    p.box("plastik", (0, 0, -0.022), (0.24, 0.16, 0.016), "#222529", bevel=0.007)
    p.glow = 1.1
    p.label("kasse_schirm", (0, 0.004, 0.0095), (0.335, 0.21))
    p.glow = 0.0
    for k in range(5):                                      # Lüftungsschlitze hinten
        p.box("matt", (0, 0.03 + k * 0.009, -0.0295), (0.12, 0.004, 0.003), "#0c0d0e", n=0)
    p.place()
    p.tube("gummi", [(-0.03, 0.2, 0.06), (-0.05, 0.15, 0.1), (-0.11, 0.112, 0.14), (-0.16, 0.107, 0.2)], 0.003, "#0e0f10", sides=6)
    # Kundenanzeige auf eigener Stange
    p.rod("chrom", (0.15, 0.105, 0.16), (0.15, 0.30, 0.16), 0.009, "#24272b", sides=10)
    p.place((0.15, 0.335, 0.165), rot(0, -10))
    p.box("lack", (0, 0, 0), (0.17, 0.078, 0.026), "#191b1e", bevel=0.007, n=2)
    p.glow = 1.2
    p.label("kasse_kunde", (0, 0, 0.0135), (0.152, 0.06))
    p.glow = 0.0
    p.place()
    # Bondrucker mit Bon
    p.place((0.125, 0.105, -0.075))
    p.box("plastik", (0, 0.05, 0), (0.135, 0.10, 0.16), "#2b2e33", bevel=0.012, n=2)
    p.box("matt", (0, 0.101, 0.02), (0.085, 0.003, 0.006), "#0b0c0d", n=0)
    p.label("bon", (0, 0.138, 0.012), (0.075, 0.08), turn=rot(180, -10))
    p.label("bon", (0, 0.138, 0.0125), (0.075, 0.08), turn=rot(0, 10))
    p.glow = 2.0
    p.box("licht", (0.045, 0.085, -0.081), (0.008, 0.004, 0.002), "#55ff88", n=0)
    p.glow = 0.0
    p.place()
    return p


def kasse_alt():
    """Ältere Registrierkasse mit Tasten und grüner Leiste: Kneipe, Büdchen, kleine Läden. Bedienseite −z."""
    p = Shop("kasse_alt", split=0.0, ao=0.12)
    p.wear = 1.0
    p.fett = 0.67
    p.box("stahl", (0, 0.055, 0), (0.40, 0.10, 0.42), "#45464a", bevel=0.008, n=2)
    p.box("stahl", (0, 0.055, -0.213), (0.375, 0.078, 0.012), "#7d7e80", bevel=0.004)
    p.place((0, 0.066, -0.2185), rot(180))
    p.lathe("chrom", [(0.011, 0), (0.011, 0.006), (0, 0.007)], "#c5c9cc", seg=12, axis="z")
    p.place()
    prof = rrect(0.36, 0.13, 0.02)
    # Gehäuse als Keil: hinten hoch, zur Bedienung schräg
    from shapely.geometry import Polygon
    side = Polygon([(-0.19, 0.105), (0.17, 0.105), (0.18, 0.13), (0.17, 0.25), (0.13, 0.265), (0.06, 0.255), (-0.185, 0.145)]).buffer(0.006, quad_segs=2)
    p.place((0, 0, 0), rot(-90))
    p.plate("stahl", side, -0.185, 0.185, "#6b6a68", bevel=0.006)
    p.place()
    tilt = math.degrees(math.atan2(0.11, 0.245))
    p.place((0, 0.207, -0.055), rot(0, -tilt))
    cols = {0: "#f2f0ea", 1: "#f2f0ea", 2: "#f2f0ea", 3: "#c9c4b6", 4: "#d98b3a", 5: "#4a87b8", 6: "#c94a3f"}
    for x in range(7):
        for z in range(4):
            h = 0.03 if x == 6 and z > 1 else 0.026
            p.box("plastik", (-0.12 + x * 0.036, 0.009, -0.075 + z * 0.034), (0.029, 0.012, h), cols[x], bevel=0.004)
    p.place()
    # Anzeige zur Bedienung und zur Kundschaft
    for yaw in (0, 180):
        p.place((0, 0.29, 0.125), rot(yaw, -6))
        p.box("lack", (0, 0, 0.002), (0.25, 0.062, 0.03), "#1a1b1c", bevel=0.007)
        p.glow = 1.6
        p.label("kasse_leiste", (0, 0, 0.0178), (0.22, 0.037))
        p.glow = 0.0
    p.place()
    p.box("matt", (0.1, 0.262, 0.065), (0.07, 0.004, 0.012), "#111111", n=0)
    p.label("bon", (0.1, 0.30, 0.066), (0.055, 0.08), turn=rot(180, -8))
    p.label("bon", (0.1, 0.30, 0.0665), (0.055, 0.08), turn=rot(0, 8))
    return p


def kartengeraet():
    """Kartenlesegerät auf schrägem Halter, Anzeige zur Kundschaft (+z)."""
    p = Shop("kartengeraet", ao=0.06)
    p.lathe("lack", [(0.05, 0), (0.05, 0.006), (0.044, 0.01), (0.012, 0.013)], DARK, seg=20)
    p.rod("lack", (0, 0.008, 0), (0, 0.098, -0.006), 0.009, DARK)                 # reicht bis in den Rücken des Geräts
    p.place((0, 0.105, 0.0), rot(0, -52))
    p.box("plastik", (0, 0, 0), (0.078, 0.165, 0.026), "#3a3e44", bevel=0.010, n=2)
    p.box("plastik", (0, 0.055, 0.004), (0.082, 0.062, 0.03), "#2b2e33", bevel=0.010, n=2)
    p.glow = 1.3
    p.label("karte_schirm", (0, 0.046, 0.0195), (0.058, 0.044))
    p.glow = 0.0
    for r in range(4):
        for c in range(3):
            p.box("plastik", (-0.02 + c * 0.02, 0.003 - r * 0.0155, 0.0145), (0.015, 0.0105, 0.005), "#dfe3e6", bevel=0.002)
    for c, col in enumerate(("#c9423a", "#e2b53a", "#3b9e5c")):
        p.box("plastik", (-0.02 + c * 0.02, -0.061, 0.0145), (0.015, 0.0105, 0.005), col, bevel=0.002)
    p.box("matt", (0, -0.0835, 0.0), (0.056, 0.003, 0.004), "#050505", n=0)
    p.place()
    p.tube("gummi", [(0, 0.148, -0.055), (0, 0.164, -0.076), (0.003, 0.15, -0.105), (0.01, 0.06, -0.125), (0.022, 0.006, -0.145), (0.05, 0.0035, -0.2)], 0.0025, "#0e0f10", sides=5)
    return p


# --------------------------------------------------------------------------------------------------- Theke (Felder von 1 m, Kundenseite +z)
D = 0.62                        # Tiefe des Körpers
H = 0.96                        # darüber liegt die Platte (4 cm)


def _body(p, front=0.0):
    """Korpus: Seiten offen, Rückseite mit Fachböden, Sockel zurückgesetzt."""
    p.tint = False
    p.box("matt", (0, 0.045, -0.02), (1.0, 0.09, D - 0.12), "#15161a", n=0)
    p.box("matt", (0, H / 2 + 0.045, 0.0075), (1.0, H - 0.09, D - 0.035), "#2c2a28", n=0)
    for y in (0.36, 0.64):                                      # Fächer zur Bedienseite
        p.box("eiche", (0, y, -D / 2 + 0.012), (1.0, 0.018, 0.026), "#8d7a63", n=0)
    p.box("matt", (0, 0.5, -D / 2 + 0.024), (0.96, 0.72, 0.004), "#0d0d0e", n=0)
    p.solid((0, 0.5, 0), (1.0, 1.0, 0.66))


def theke_holz():
    p = Shop("theke_holz", split=0.24, ao=0.25)
    _body(p)
    z = D / 2 - 0.01
    p.tint = True
    p.box("eiche", (0, 0.055, z + 0.008), (1.0, 0.11, 0.02), "#b8b8b8", bevel=0.004)
    p.box("eiche", (0, 0.13, z + 0.012), (1.0, 0.05, 0.028), "#ffffff", bevel=0.006)
    p.box("eiche", (0, 0.925, z + 0.012), (1.0, 0.07, 0.028), "#ffffff", bevel=0.006)
    p.glow = 0.045                                              # liegt ganz unter dem Rahmen: ohne Verdeckung rechnen
    p.box("eiche", (0, 0.52, z + 0.002), (1.0, 0.76, 0.022), "#7d7d7d", n=0)
    p.glow = 0.0
    for x in (-0.4675, 0.0, 0.4675):
        w = 0.065 if x else 0.075
        p.box("eiche", (x, 0.522, z + 0.012), (w, 0.74, 0.026), "#f6f6f6", bevel=0.006)
    for x in (-0.236, 0.236):                                   # Füllung mit Fase
        p.box("eiche", (x, 0.522, z + 0.009), (0.33, 0.66, 0.018), "#eeeeee", bevel=0.014, n=2)
    return p


def theke_kachel():
    p = Shop("theke_kachel", split=0.0, ao=0.12)
    _body(p)
    z = D / 2
    p.box("matt", (0, H / 2 + 0.045, z - 0.012), (1.0, H - 0.09, 0.02), "#8f8a80", n=0)
    p.tint = True
    tw, th = 0.2, 0.0966
    import numpy as np
    rng = np.random.default_rng(5)
    for r in range(9):
        off = 0.0 if r % 2 == 0 else tw / 2
        x = -0.5 - off
        while x < 0.5 - 1e-6:
            a, b = max(x, -0.5), min(x + tw, 0.5)
            if b - a > 0.01:
                g = 0.93 + 0.07 * rng.random()
                p.rbox("keramik", ((a + b) / 2, 0.09 + (r + 0.5) * th, z + 0.001), (b - a - 0.004, th - 0.004, 0.012), (g, g, g), bevel=0.0035, n=1)
            x += tw
    return p


def theke_stahl():
    p = Shop("theke_stahl", split=0.24, ao=0.25)
    _body(p)
    z = D / 2
    p.box("stahl", (0, 0.045, z - 0.03), (1.0, 0.09, 0.01), "#8a8f94", n=0)
    p.box("stahl", (0, 0.525, z - 0.004), (0.994, 0.86, 0.016), "#c3c8cc", bevel=0.004)
    p.box("stahl", (0, 0.925, z + 0.007), (1.0, 0.05, 0.02), "#d2d6d9", bevel=0.006)
    for x in (-0.47, 0.47):
        for y in (0.13, 0.5, 0.87):
            p.screw((x, y, z + 0.0045), r=0.006)
    return p


def theke_lack():
    p = Shop("theke_lack", split=0.24, ao=0.25)
    _body(p)
    z = D / 2
    p.tint = True
    p.box("lack", (0, 0.32, z - 0.002), (0.995, 0.40, 0.02), "#ffffff", bevel=0.004, n=2)
    p.box("lack", (0, 0.725, z - 0.002), (0.995, 0.40, 0.02), "#f4f4f4", bevel=0.004, n=2)
    p.tint = False
    p.glow = 1.6
    p.box("licht", (0, 0.943, z - 0.008), (1.0, 0.012, 0.012), "#ffd9a0", n=0)       # Lichtfuge unter der Platte
    p.glow = 0.0
    return p


def theke_latten():
    p = Shop("theke_latten", split=0.0, ao=0.06)
    _body(p)
    z = D / 2
    p.box("matt", (0, H / 2 + 0.04, z - 0.022), (1.0, H - 0.09, 0.008), "#141210", n=0)
    p.tint = True
    for k in range(20):
        g = 0.88 + 0.12 * ((k * 7) % 5) / 4
        p.box("eiche", (-0.475 + k * 0.05, 0.525, z - 0.004), (0.032, 0.87, 0.028), (g, g, g), bevel=0.004)
    return p


def theke_ende():
    """Seitenwange, deckt den Schnitt am Ende der Theke ab (schaut nach +x)."""
    p = Shop("theke_ende", split=0.24, ao=0.2)
    p.tint = True
    p.box("eiche", (0.009, 0.48, 0.0), (0.022, 0.96, D + 0.05), "#e8e8e8", bevel=0.004)
    return p


def _platte(name, mat, col, bevel, n=3):
    p = Shop(name, ground=False, ao=0.0)
    # Vorderkante gerundet, Enden glatt: Profil entlang x
    from shapely.geometry import Polygon
    z0, z1 = -0.36, 0.42
    r = bevel
    pts = [(z0, H), (z1 - r, H)] + [(z1 - r + r * math.sin(a), H + r - r * math.cos(a)) for a in (math.pi * k / (2 * n) for k in range(1, n + 1))]
    top = H + 0.04
    pts += [(z1 - r + r * math.cos(a), top - r + r * math.sin(a)) for a in (math.pi * k / (2 * n) for k in range(0, n + 1))] + [(z0, top)]
    p.place((0, 0, 0), rot(-90))                                    # x des Profils -> +z … Länge -> x
    p.plate(mat, Polygon([(a, b) for a, b in pts]), -0.5, 0.5, col, crease=50)
    p.place()
    return p


def platten():
    return [_platte("platte_stein", "granit", "#b9b4ab", 0.012), _platte("platte_dunkel", "granit", "#4a4a4e", 0.012), _platte("platte_marmor", "marmor", "#efece6", 0.012),
            _platte("platte_holz", "eiche", "#a87f52", 0.010), _platte("platte_nuss", "nussbaum", "#6b452a", 0.016), _platte("platte_stahl", "stahl", "#cdd1d4", 0.008)]


# --------------------------------------------------------------------------------------------------- Lampen (Ursprung an der Decke, Punkt „licht“)
def _cord(p, length, r=0.05):
    p.lathe("lack", [(r, 0), (r, -0.022), (0.02, -0.03), (0, -0.031)], "#26262a", seg=18)
    p.rod("gummi", (0, -0.02, 0), (0, -length, 0), 0.0035, "#151515", sides=6)


def lampe_schirm():
    """Emaillierte Hängelampe: Schirm einfärbbar, innen weiß."""
    p = Shop("lampe_schirm", ground=False, ao=0.0)
    L = 0.75
    _cord(p, L)
    p.lathe("chrom", [(0, -L - 0.09), (0.022, -L - 0.09), (0.024, -L), (0.012, -L + 0.02), (0, -L + 0.02)], "#c0b28a", seg=14)
    prof = [(0.185, -L - 0.215), (0.183, -L - 0.19), (0.165, -L - 0.14), (0.12, -L - 0.09), (0.065, -L - 0.055), (0.03, -L - 0.035), (0.024, -L - 0.02)]
    p.tint = True
    p.lathe("lack", prof, "#ffffff", seg=28)
    p.tint = False
    p.lathe("lack", [(r - 0.003, y - 0.001) for r, y in reversed(prof)], "#fff6e6", seg=28)
    p.lathe("messing", [(0.181, -L - 0.217), (0.187, -L - 0.217), (0.187, -L - 0.212)], "#caa964", seg=28)
    p.glow = 3.6
    p.blob("licht", (0, -L - 0.125, 0), (0.036, 0.042, 0.036), "#ffe7bd", seg=14, rings=8)
    p.glow = 1.1
    p.lathe("licht", [(r - 0.006, y - 0.002) for r, y in reversed(prof[1:4])], "#ffe2b0", seg=28)
    p.glow = 0.0
    p.marks["licht"] = (0, -L - 0.26, 0)
    return p


def lampe_kugel():
    p = Shop("lampe_kugel", ground=False, ao=0.0)
    L = 0.7
    _cord(p, L)
    p.lathe("messing", [(0.045, -L - 0.02), (0.045, -L + 0.004), (0.012, -L + 0.03), (0, -L + 0.03)], "#c9a75f", seg=20)
    p.glow = 1.9
    p.blob("licht", (0, -L - 0.125, 0), (0.12, 0.12, 0.12), "#fff0d2", seg=24, rings=14)
    p.glow = 0.0
    p.marks["licht"] = (0, -L - 0.27, 0)
    return p


def lampe_birne():
    """Große Glühfadenbirne an Stoffkabel."""
    p = Shop("lampe_birne", ground=False, ao=0.0)
    L = 0.8
    _cord(p, L)
    p.lathe("messing", [(0, -L - 0.055), (0.021, -L - 0.055), (0.023, -L), (0.012, -L + 0.015), (0, -L + 0.015)], "#a8834a", seg=16)
    p.glow = 4.0
    for k in range(6):
        a = math.pi * 2 * k / 6
        p.rod("licht", (0.012 * math.cos(a), -L - 0.07, 0.012 * math.sin(a)), (0.022 * math.cos(a + 0.5), -L - 0.15, 0.022 * math.sin(a + 0.5)), 0.0022, "#ffb75a", sides=5)
    p.glow = 0.0
    p.alpha = 0.28
    p.lathe("glas", [(0, -L - 0.195), (0.03, -L - 0.188), (0.052, -L - 0.165), (0.06, -L - 0.135), (0.05, -L - 0.10), (0.03, -L - 0.07), (0.02, -L - 0.05)], "#ffcf8c", seg=20)
    p.marks["licht"] = (0, -L - 0.25, 0)
    return p


def lampe_korb():
    """Hängelampe aus Geflecht."""
    p = Shop("lampe_korb", ground=False, ao=0.0)
    L = 0.6
    _cord(p, L)
    prof = [(0.17, -L - 0.30), (0.215, -L - 0.23), (0.225, -L - 0.16), (0.19, -L - 0.08), (0.11, -L - 0.02), (0.035, -L)]
    p.lathe("geflecht", prof, "#c99a5c", seg=28, crease=60)
    p.lathe("messing", [(0, -L - 0.11), (0.02, -L - 0.11), (0.022, -L - 0.01), (0.037, -L - 0.002), (0.037, -L + 0.004), (0, -L + 0.012)], "#a8834a", seg=18)
    p.glow = 0.5
    p.lathe("geflecht", [(r - 0.004, y) for r, y in reversed(prof)], "#ffd08a", seg=28, crease=60)
    p.glow = 3.4
    p.blob("licht", (0, -L - 0.15, 0), (0.035, 0.045, 0.035), "#ffe2ad", seg=12, rings=8)
    p.glow = 0.0
    p.marks["licht"] = (0, -L - 0.36, 0)
    return p


def lampe_feld():
    """LED-Feld für die Rasterdecke, 60 x 60 cm."""
    p = Shop("lampe_feld", ground=False, ao=0.0)
    p.box("lack", (0, -0.006, 0), (0.6, 0.014, 0.6), "#e6e8ea", bevel=0.003)
    p.glow = 1.5
    p.box("licht", (0, -0.0135, 0), (0.555, 0.004, 0.555), "#f6faff", n=0)
    p.glow = 0.0
    p.marks["licht"] = (0, -0.35, 0)
    return p


def lampe_roehre():
    """Leuchtstoffröhre in Wanne, 1,25 m lang (x)."""
    p = Shop("lampe_roehre", ground=False, ao=0.0)
    for x in (-0.45, 0.45):
        p.box("lack", (x, -0.02, 0), (0.05, 0.045, 0.07), "#c9cdd0", bevel=0.004)
    p.box("lack", (0, -0.055, 0), (1.25, 0.05, 0.11), "#dfe2e4", bevel=0.012, n=2)
    p.glow = 2.0
    p.lathe("licht", [(0.016, -0.6), (0.016, 0.6)], "#f4faff", seg=12, axis="x", center=(0, -0.093, 0))
    p.glow = 0.0
    for s in (-1, 1):
        p.lathe("lack", [(0.018, 0), (0.018, 0.025)], "#b9bdc0", seg=12, axis="x", center=(0.6 * s - 0.0125, -0.093, 0))
    p.marks["licht"] = (0, -0.4, 0)
    return p


def lampe_schiene():
    """Stromschiene mit drei Strahlern, 1,5 m lang (x), Strahler schauen nach −z und unten."""
    p = Shop("lampe_schiene", ground=False, ao=0.0)
    p.box("lack", (0, -0.014, 0), (1.5, 0.028, 0.034), "#1c1d1f", bevel=0.003)
    for x in (-0.55, 0.0, 0.55):
        p.box("lack", (x, -0.042, 0), (0.09, 0.03, 0.03), "#1c1d1f", bevel=0.005)
        p.rod("lack", (x, -0.05, 0), (x, -0.1, 0), 0.007, "#1c1d1f")
        p.place((x, -0.14, 0.0), rot(0, 50 + 90))                     # Achse zeigt nach −z unten
        p.lathe("lack", [(0.0, -0.075), (0.032, -0.072), (0.036, -0.06), (0.036, 0.07), (0.033, 0.075)], "#1c1d1f", seg=18)
        p.glow = 3.2
        p.lathe("licht", [(0.033, 0.066), (0, 0.066)], "#ffedcc", seg=18)
        p.glow = 0.0
        p.place()
    p.marks["licht"] = (0, -0.45, -0.35)
    return p


BUILD = [kasse, kasse_alt, kartengeraet, theke_holz, theke_kachel, theke_stahl, theke_lack, theke_latten, theke_ende, platten,
         lampe_schirm, lampe_kugel, lampe_birne, lampe_korb, lampe_feld, lampe_roehre, lampe_schiene]
