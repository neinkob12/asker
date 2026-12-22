"""Maße und Form der Autos für `build_cars.py` (Meter, vorn ist -Z, Farben linear).

Jeder Wert ist eine Stellschraube der Form:
  length, half_width      Länge und halbe Breite der Karosserie (dazu `flare` an den Radhäusern)
  axles, radius, tire     Achsen (z), Radradius, Reifenbreite
  rows                    Höhe der sieben Reihen (Unterkante, Lippe, Stoßfänger, Sicke, Licht unten, Licht oben, Schulter) an sechs
                          Stellen: Front, Ecke, hinter dem Vorderrad, vor dem Hinterrad, Heckecke, Heck. Steigt die Schulter nach hinten: Keil.
  inset_*                 Rücksprung je Reihe gegen den breitesten Punkt (Front, Seite, Heck)
  plan                    halbe Breite in der Draufsicht über die Länge (positiv: ab vorn, negativ: ab hinten)
  roof                    Seitenprofil der Kabine (z, y) von der Haube bis zum Heck
  pillars                 Säulen in den Seitenfenstern: (z unten, z oben, Breite oder None = bis hinten, Material)
"""

def rows(front, corner, mid_f, mid_r, tail, rear):
    return {"front": front, "corner": corner, "mid_f": mid_f, "mid_r": mid_r, "tail": tail, "rear": rear}


BASE = {
    "arch_gap": 0.05, "lip": 0.045, "flare": 0.05, "low": "plastic", "corner_f": 0.42, "corner_r": 0.36,
    "front_curve": [0.0, 0.008, 0.035, 0.115, 0.235], "rear_curve": [0.0, 0.006, 0.025, 0.08, 0.18],
    "plan": [(0.0, 0.93), (0.42, 0.965), (0.95, 1.0), (1.6, 0.985), (-1.6, 0.985), (-0.9, 1.0), (-0.36, 0.965), (-0.001, 0.93)],
    "inset_front": [0.075, 0.02, 0.0, 0.015, 0.045, 0.085, 0.15],
    "inset_side": [0.055, 0.02, 0.035, 0.0, 0.018, 0.035, 0.075],
    "inset_rear": [0.13, 0.07, 0.0, 0.02, 0.012, 0.03, 0.045],
    "crown": 0.045, "cabin_k": 0.90, "tumble": 0.42, "belt": 0.025, "frame": 0.045,
    "face": {}, "back": {}, "splitter": 0.03, "skirt": 0.03, "door_low": (-0.75, 0.75),
    "sidewall": 0.085, "spokes": 5, "trim": True,
}


def car(**kw):
    s = dict(BASE)
    s.update(kw)
    return s


SPECS = {
    # Kleinwagen: kurz, breit auf der Straße, Räder ganz außen
    "klein": car(
        color=(0.78, 0.12, 0.1), length=3.90, half_width=0.86, axles=(-1.27, 1.24), radius=0.315, tire=0.215, flare=0.055,
        rows=rows([0.17, 0.25, 0.45, 0.555, 0.655, 0.70, 0.735], [0.17, 0.25, 0.45, 0.595, 0.70, 0.755, 0.80],
                  [0.18, 0.26, 0.42, 0.64, 0.74, 0.80, 0.895], [0.18, 0.26, 0.42, 0.68, 0.78, 0.85, 0.955],
                  [0.21, 0.32, 0.55, 0.72, 0.82, 0.90, 0.985], [0.22, 0.33, 0.56, 0.73, 0.83, 0.91, 0.99]),
        front_curve=[0.0, 0.015, 0.055, 0.15, 0.27], inset_front=[0.07, 0.015, 0.0, 0.02, 0.06, 0.10, 0.18],
        light_slant_f=0.07, light_slant_r=0.0, corner_f=0.42, corner_r=0.30, nose=0.40, tail=0.30,
        inset_rear=[0.12, 0.06, 0.0, 0.03, 0.035, 0.05, 0.075],
        roof=[(-0.98, 0.90), (-0.20, 1.36), (0.30, 1.41), (0.90, 1.39), (1.42, 1.31), (1.79, 1.00)], win_y=(0.95, 1.36),
        pillars=[(0.27, 0.30, 0.07, "plastic"), (1.02, 1.12, None, "paint")], hatch=True, rear_screen=(0.14, 0.92), bow=(0.10, 0.05),
        spoiler={"kind": "roof", "length": 0.13, "drop": 0.03},
        seams=[(-0.80, -0.74, 0.6, 6.0), (0.30, 0.30, 0.6, 6.0), (0.93, 1.02, 2.6, 6.0)], door_low=(-0.79, 0.80), handles=[0.16, 0.86],
        mirror=(-0.62, 1.0), spokes=5, twin=False, rim_color=(0.42, 0.43, 0.45), spoke_w=(0.05, 0.036),
        face={"intake": 3, "grille": 0, "light": (3, 5), "lenses": (3.5,)},
        back={"light": 3, "fins": (0.16,), "exhaust": (0.48,), "wrap": True, "tall": False}),
    # Tiefergelegter Kompaktsportler: gleiche Klasse wie der Kleinwagen, aber breit, flach und mit großem Spoiler
    "kompakt": car(
        color=(0.05, 0.22, 0.55), length=4.20, half_width=0.90, axles=(-1.32, 1.34), radius=0.33, tire=0.245, flare=0.07, arch_gap=0.035,
        rows=rows([0.125, 0.20, 0.44, 0.555, 0.645, 0.70, 0.74], [0.125, 0.20, 0.44, 0.59, 0.675, 0.735, 0.79],
                  [0.13, 0.21, 0.38, 0.62, 0.71, 0.77, 0.86], [0.13, 0.21, 0.38, 0.66, 0.75, 0.82, 0.925],
                  [0.17, 0.30, 0.54, 0.69, 0.79, 0.86, 0.95], [0.18, 0.31, 0.55, 0.70, 0.80, 0.87, 0.955]),
        light_slant_f=0.055, corner_f=0.42, corner_r=0.32, nose=0.42, tail=0.32,
        inset_rear=[0.12, 0.05, 0.0, 0.03, 0.035, 0.05, 0.075],
        roof=[(-0.88, 0.87), (-0.12, 1.305), (0.40, 1.35), (1.02, 1.33), (1.58, 1.255), (1.93, 0.965)], win_y=(0.91, 1.31),
        pillars=[(0.36, 0.40, 0.07, "plastic"), (1.20, 0.93, None, "paint")], hatch=True, rear_screen=(0.16, 0.90), bow=(0.11, 0.05),
        spoiler={"kind": "roof", "length": 0.24, "drop": 0.035}, splitter=0.055, skirt=0.055, vents=True, roof_black=True,
        seams=[(-0.78, -0.72, 0.6, 6.0), (0.40, 0.40, 0.6, 6.0), (1.00, 1.08, 2.6, 6.0)], door_low=(-0.77, 0.86), handles=[0.25, 0.92],
        mirror=(-0.56, 0.965), spokes=5, twin=True, rim_color=(0.16, 0.165, 0.18), lip_color=(0.65, 0.05, 0.04), sidewall=0.065, spoke_w=(0.034, 0.024),
        face={"intake": 3, "grille": 2, "grille_low": True, "bars": 4, "light": (2, 5), "lenses": (2.6, 3.5)},
        back={"light": 3, "fins": (0.12, 0.33, 0.52), "exhaust": (0.20, 0.44), "pipe_r": 0.05, "wrap": True, "band": True}),
    # Sportcoupé: lange Haube, kurzes Heck, breite Hüften
    "coupe": car(
        color=(0.62, 0.05, 0.03), length=4.46, half_width=0.93, axles=(-1.36, 1.33), radius=0.35, tire=0.27, flare=0.075, arch_gap=0.035,
        rows=rows([0.12, 0.19, 0.41, 0.505, 0.595, 0.64, 0.68], [0.12, 0.19, 0.41, 0.55, 0.64, 0.70, 0.755],
                  [0.13, 0.205, 0.36, 0.58, 0.67, 0.73, 0.83], [0.13, 0.205, 0.36, 0.63, 0.72, 0.785, 0.90],
                  [0.17, 0.31, 0.56, 0.70, 0.765, 0.82, 0.915], [0.18, 0.33, 0.57, 0.715, 0.775, 0.83, 0.92]),
        light_slant_f=0.065, corner_f=0.50, corner_r=0.38, nose=0.50, tail=0.38,
        front_curve=[0.0, 0.012, 0.05, 0.16, 0.31], rear_curve=[0.0, 0.01, 0.035, 0.10, 0.21],
        plan=[(0.0, 0.90), (0.50, 0.955), (0.92, 1.0), (1.6, 0.965), (-1.75, 0.97), (-0.95, 1.015), (-0.38, 0.985), (-0.001, 0.92)],
        inset_front=[0.06, 0.0, 0.01, 0.02, 0.07, 0.13, 0.21], inset_side=[0.06, 0.02, 0.05, 0.0, 0.02, 0.04, 0.09],
        roof=[(-0.62, 0.84), (0.13, 1.215), (0.52, 1.25), (0.95, 1.225), (1.42, 1.09), (1.90, 0.935)], win_y=(0.88, 1.22),
        cabin_k=0.89, cabin_k_rear=0.80, tumble=0.55, crown=0.055, deck_profile=[0.62, 0.70, 1.0, 1.35, 0.5, 0.0],
        pillars=[(0.60, 0.72, 0.035, "plastic"), (1.32, 0.98, None, "paint")], rear_screen=(0.10, 0.93), bow=(0.14, 0.05),
        spoiler={"kind": "lip", "height": 0.05, "length": 0.16}, splitter=0.06, skirt=0.055, vents=True,
        seams=[(-0.62, -0.55, 0.6, 6.0), (0.66, 0.70, 0.6, 6.0)], door_low=(-0.61, 0.66), handles=[0.52],
        mirror=(-0.28, 0.93), spokes=5, twin=True, rim_color=(0.40, 0.41, 0.43), sidewall=0.06, spoke_w=(0.036, 0.026),
        face={"intake": 3, "grille": 0, "light": (2, 5), "lenses": (2.55, 3.45)},
        back={"light": 2, "fins": (0.12, 0.30, 0.48), "exhaust": (0.40, 0.56), "pipe_r": 0.048, "band": True}),
    # Kombi: Sportkombi mit flachem, nach hinten fallendem Dach
    "kombi": car(
        color=(0.1, 0.25, 0.5), length=4.68, half_width=0.90, axles=(-1.42, 1.42), radius=0.34, tire=0.235, flare=0.05,
        rows=rows([0.155, 0.23, 0.44, 0.565, 0.655, 0.71, 0.75], [0.155, 0.23, 0.44, 0.595, 0.685, 0.745, 0.80],
                  [0.165, 0.245, 0.41, 0.63, 0.725, 0.785, 0.875], [0.165, 0.245, 0.41, 0.665, 0.76, 0.825, 0.93],
                  [0.20, 0.32, 0.56, 0.71, 0.79, 0.86, 0.955], [0.21, 0.33, 0.57, 0.72, 0.80, 0.87, 0.96]),
        light_slant_f=0.05, corner_f=0.45, corner_r=0.34, nose=0.45, tail=0.34,
        inset_rear=[0.12, 0.06, 0.0, 0.03, 0.025, 0.04, 0.06],
        roof=[(-0.92, 0.88), (-0.12, 1.36), (0.45, 1.41), (1.20, 1.395), (1.86, 1.325), (2.17, 0.98)], win_y=(0.93, 1.36),
        pillars=[(0.24, 0.26, 0.07, "plastic"), (1.10, 1.02, 0.06, "plastic"), (1.78, 1.50, None, "paint")], hatch=True, rear_screen=(0.12, 0.90),
        spoiler={"kind": "roof", "length": 0.15, "drop": 0.03}, rails=True, trim="chrome",
        seams=[(-0.80, -0.74, 0.6, 6.0), (0.27, 0.27, 0.6, 6.0), (1.02, 1.14, 2.6, 6.0)], door_low=(-0.79, 0.94), handles=[0.12, 0.96],
        mirror=(-0.60, 0.99), spokes=5, twin=True, rim_color=(0.45, 0.46, 0.48), sidewall=0.08, spoke_w=(0.034, 0.024),
        face={"intake": 3, "grille": 2, "bars": 3, "chrome": True, "light": (2, 5), "lenses": (2.6, 3.5)},
        back={"light": 3, "fins": (0.14, 0.36), "exhaust": (0.55,), "band": True}),
    # Limousine: gestreckt, lange Haube, Schulter steigt, kurzer Kofferraum mit Abrisskante
    "limousine": car(
        color=(0.06, 0.06, 0.07), length=4.73, half_width=0.91, axles=(-1.44, 1.42), radius=0.345, tire=0.245, flare=0.05,
        rows=rows([0.15, 0.225, 0.43, 0.545, 0.635, 0.69, 0.73], [0.15, 0.225, 0.43, 0.58, 0.67, 0.73, 0.785],
                  [0.155, 0.235, 0.40, 0.62, 0.71, 0.77, 0.865], [0.155, 0.235, 0.40, 0.665, 0.755, 0.82, 0.925],
                  [0.19, 0.32, 0.57, 0.72, 0.79, 0.85, 0.95], [0.20, 0.33, 0.58, 0.735, 0.80, 0.86, 0.955]),
        light_slant_f=0.055, corner_f=0.47, corner_r=0.38, nose=0.47, tail=0.38,
        front_curve=[0.0, 0.01, 0.04, 0.13, 0.26],
        roof=[(-0.80, 0.875), (0.03, 1.335), (0.50, 1.38), (1.00, 1.355), (1.42, 1.23), (1.86, 0.965)], win_y=(0.92, 1.34),
        cabin_k_rear=0.84, tumble=0.46,
        pillars=[(0.30, 0.32, 0.07, "plastic"), (1.42, 1.05, None, "paint")], rear_screen=(0.10, 0.93), bow=(0.12, 0.05),
        spoiler={"kind": "lip", "height": 0.028, "length": 0.12}, trim="chrome",
        seams=[(-0.74, -0.67, 0.6, 6.0), (0.33, 0.33, 0.6, 6.0), (1.02, 1.16, 2.6, 6.0)], door_low=(-0.73, 0.95), handles=[0.18, 0.98],
        mirror=(-0.48, 0.98), spokes=5, twin=True, rim_color=(0.30, 0.31, 0.33), sidewall=0.075, spoke_w=(0.034, 0.024),
        face={"intake": 3, "grille": 2, "bars": 3, "chrome": True, "light": (2, 5), "lenses": (2.6, 3.5)},
        back={"light": 2, "fins": (0.14, 0.36), "exhaust": (0.52,), "band": True}),
    # Geländewagen: höher, aber gestreckt und mit fließendem Heck
    "suv": car(
        color=(0.45, 0.47, 0.5), length=4.55, half_width=0.935, axles=(-1.36, 1.36), radius=0.385, tire=0.255, flare=0.06, lift=0.08, lip=0.06,
        arch_gap=0.06, cladding=True,
        rows=rows([0.23, 0.32, 0.56, 0.70, 0.80, 0.865, 0.905], [0.23, 0.32, 0.56, 0.73, 0.83, 0.90, 0.955],
                  [0.24, 0.36, 0.54, 0.76, 0.865, 0.93, 1.02], [0.24, 0.36, 0.54, 0.80, 0.90, 0.97, 1.075],
                  [0.29, 0.42, 0.68, 0.84, 0.925, 1.00, 1.095], [0.30, 0.43, 0.69, 0.85, 0.935, 1.01, 1.10]),
        light_slant_f=0.045, corner_f=0.43, corner_r=0.33, nose=0.43, tail=0.33,
        inset_rear=[0.11, 0.05, 0.0, 0.03, 0.03, 0.05, 0.07],
        roof=[(-0.88, 1.03), (-0.14, 1.53), (0.40, 1.59), (1.05, 1.565), (1.68, 1.46), (2.05, 1.12)], win_y=(1.08, 1.53),
        pillars=[(0.24, 0.26, 0.08, "plastic"), (1.06, 0.98, 0.06, "plastic"), (1.60, 1.30, None, "paint")], hatch=True, rear_screen=(0.14, 0.90),
        spoiler={"kind": "roof", "length": 0.18, "drop": 0.035}, rails=True, splitter=0.03, skirt=0.04,
        seams=[(-0.78, -0.72, 0.9, 6.0), (0.27, 0.27, 0.9, 6.0), (0.98, 1.10, 2.6, 6.0)], door_low=(-0.77, 0.86), handles=[0.12, 0.90],
        mirror=(-0.56, 1.15), mirror_size=(0.18, 0.14, 0.16), spokes=6, twin=False, rim_color=(0.16, 0.165, 0.18), sidewall=0.095, spoke_w=(0.05, 0.034),
        face={"intake": 3, "grille": 2, "grille_low": True, "bars": 4, "light": (2, 5), "lenses": (2.6, 3.5)},
        back={"light": 3, "fins": (0.2,), "exhaust": (0.50,), "band": True}),
    # Transporter: kurze Schnauze, Dach steigt in einem Zug, breite Spur
    "van": car(
        color=(0.92, 0.92, 0.9), length=5.45, half_width=1.0, axles=(-1.72, 1.55), radius=0.36, tire=0.245, flare=0.045, lift=0.04,
        rows=rows([0.20, 0.29, 0.56, 0.70, 0.82, 0.89, 0.93], [0.20, 0.29, 0.56, 0.74, 0.86, 0.94, 1.01],
                  [0.22, 0.33, 0.52, 0.76, 0.92, 1.02, 1.13], [0.22, 0.33, 0.52, 0.76, 0.92, 1.02, 1.15],
                  [0.26, 0.38, 0.62, 0.78, 0.96, 1.08, 1.17], [0.26, 0.38, 0.62, 0.78, 0.96, 1.08, 1.17]),
        light_slant_f=0.06, corner_f=0.42, corner_r=0.16, nose=0.42, tail=0.2, trim=False, rub=True, rear_doors=True, cabin_seams=(-0.36, 0.90),
        rear_curve=[0.0, 0.003, 0.01, 0.025, 0.06], inset_front=[0.06, 0.015, 0.0, 0.015, 0.05, 0.095, 0.16],
        inset_rear=[0.05, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0], inset_side=[0.05, 0.015, 0.03, 0.0, 0.01, 0.018, 0.03],
        plan=[(0.0, 0.92), (0.42, 0.96), (1.0, 1.0), (1.6, 0.995), (-1.6, 0.995), (-0.9, 1.0), (-0.16, 0.99), (-0.001, 0.97)],
        roof=[(-1.93, 1.13), (-1.02, 1.95), (-0.35, 2.12), (1.0, 2.16), (2.55, 2.12), (2.68, 1.17)], win_y=(1.2, 1.95),
        cabin_k=0.955, tumble=0.10, crown=0.05, frame=0.06, belt=0.035, roof_crown=0.05, screen=(0.06, 0.93), rear_screen=(0.36, 0.92), bow=(0.12, 0.0),
        pillars=[(-0.42, -0.42, None, "paint")], splitter=0.03, skirt=0.03,
        seams=[(-1.22, -1.22, 0.6, 6.0), (-0.36, -0.36, 0.6, 6.0), (0.90, 0.90, 0.9, 6.0)], door_low=(-1.2, 0.9), handles=[-0.52, -0.22],
        mirror=(-1.36, 1.34), mirror_size=(0.18, 0.26, 0.15), spokes=6, rim_color=(0.35, 0.36, 0.38), sidewall=0.11, spoke_w=(0.05, 0.04),
        face={"intake": 3, "grille": 2, "bars": 3, "light": (2, 5), "lenses": (2.6, 3.5)},
        back={"light": 4, "tall": False, "split": False, "diffuser": False, "exhaust": (), "wrap": True}),
}
SPECS["taxi"] = dict(SPECS["limousine"], color=(0.9, 0.78, 0.12), taxi=True, rim_color=(0.42, 0.43, 0.45),
                     spoiler=None, back=dict(SPECS["limousine"]["back"], exhaust=(0.52,)))
