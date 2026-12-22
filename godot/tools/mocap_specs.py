"""Welche Aufnahme wird welcher Clip (Auftrag 59)? Reine Daten für build_mocap.py; die Übersicht mit Urteil steht in docs/animation.md.

Angaben: `kind` gait (Schleife, ein Doppelschritt je Sekunde) | stand (Schleife) | once (einmalig, mit Weg), `file` die Aufnahme
(emm_… = Environment-aware Motion Matching, sonst 100STYLE), `cycles` erlaubte Doppelschritte, `at` genaue Stelle (Bild des linken
Auftritts), `range` Suchbereich oder Ausschnitt (Bilder, 60 je Sekunde), `way` F/B/L/R, `stretch` Schritt strecken (`reach` Anteil der
Beine), `amp` Ausschlag je Knochenart verstärken, `lean` Vorlage, `gaze` Blick (Grad nach unten), `pose` feste Zusatzdrehung, `knees` Schwungbein höher
(Schenkel, Unterschenkel), `elbow` kleinste Beugung im Ellbogen, `fingers`, `mirror` (links und rechts tauschen).
"""

ABOUT = ("100STYLE (Ian Mason, CC BY 4.0), Environment-aware Motion Matching (Ponton, Andrews, Andujar, Pelechano, CC BY 4.0), "
         "Quaternius Universal Animation Library 2 (CC0); auf das Skelett der Figuren uebertragen und angepasst")


def walk(style, **kw):
    return {"kind": "gait", "file": style + "_FW", "gaze": 4, "stretch": 1.1, **kw}


def run(style, **kw):
    """Die Aufgenommenen laufen im 4-Meter-Raum höchstens 3 m/s: Schritt strecken und Ausschlag verstärken macht daraus Rennen."""
    return {"kind": "gait", "file": style + "_FR", "gaze": 5, "cycles": (1,), "fingers": "fist", "stretch": 1.35, "reach": 1.0, "lean": 15,
            "amp": {"thigh": 1.3, "shin": 1.25, "upper_arm": 1.5, "spine": 1.7}, "elbow": 72, "knees": (28, 22), **kw}


def jog(style, **kw):
    return {"kind": "gait", "file": style + "_FR", "gaze": 4, "cycles": (1,), "fingers": "half", **kw}


def stand(style, **kw):
    return {"kind": "stand", "file": style + "_ID", **kw}


def once(file, a, b, **kw):
    return {"kind": "once", "file": file, "range": (a, b), **kw}


OWN = {"gaze": None}                      # die Kopfhaltung gehört zum Stil

CLIPS = {
    # Gehen
    "Walk_Neutral": walk("Neutral", amp={"upper_arm": 1.8, "forearm": 1.3, "spine": 1.4}),
    "Walk_Rushed": walk("Rushed"),
    "Walk_Old": walk("Old", stretch=1.25, gaze=28),
    "Walk_Depressed": walk("Depressed", gaze=20),
    "Walk_Drunk": walk("Drunk", stretch=1.0, cycles=(2, 3), upright=False, **OWN),
    "Walk_HandsInPockets": walk("HandsInPockets"),
    "Walk_OnPhoneRight": walk("OnPhoneRight", **OWN),
    "Walk_OnPhoneLeft": walk("OnPhoneLeft", **OWN),
    "Walk_LegsApart": walk("LegsApart", stretch=1.25),
    "Walk_Heavyset": walk("Heavyset"),
    "Walk_LimpLeft": walk("LimpLeft", stretch=1.2),
    "Walk_LimpRight": walk("LimpRight", stretch=1.2),
    "Walk_DragLeftLeg": walk("DragLeftLeg", stretch=1.0),
    "Walk_StickRight": walk("WalkingStickRight", stretch=1.0, **OWN),
    "Walk_Angry": walk("Angry", fingers="fist"),
    "Walk_Proud": walk("Proud"),
    "Walk_Strutting": walk("Strutting"),
    "Walk_SwingShoulders": walk("SwingShoulders"),
    "Walk_ArmsBehindBack": walk("ArmsBehindBack"),
    "Walk_ArmsFolded": walk("ArmsFolded"),
    "Walk_ArmsBySide": walk("ArmsBySide"),
    "Walk_LeanBack": walk("LeanBack", stretch=1.2, **OWN),
    "Walk_LookUp": walk("LookUp", **OWN),
    "Walk_Elated": walk("Elated"),
    "Walk_BigSteps": walk("BigSteps", stretch=1.0),
    "Walk_WideLegs": walk("WideLegs"),
    "Walk_DuckFoot": walk("DuckFoot"),
    "Walk_PigeonToed": walk("PigeonToed"),
    "Walk_Followed": walk("Followed", cycles=(2, 3), gaze=10),
    "Walk_CrowdAvoidance": walk("CrowdAvoidance", gaze=12),
    "Walk_Stiff": walk("Stiff"),
    "Walk_Sneak": walk("Crouched", stretch=1.0, **OWN),
    "Walk_Swat": walk("Swat", stretch=1.0, fingers="half"),
    # Joggen und Rennen
    "Jog_Neutral": jog("Neutral", stretch=1.1, reach=1.0),
    "Jog_Rushed": jog("Rushed", at=2292, fingers="fist", lean=11, elbow=60),
    "Jog_Old": jog("Old"),
    "Jog_Drunk": jog("Drunk", upright=False),
    "Jog_Heavyset": jog("Heavyset", stretch=1.2, reach=1.0),
    "Jog_Swat": jog("Swat"),
    "Jog_Proud": jog("Proud", stretch=1.25, reach=1.0),
    "Run_Rushed": run("Rushed", at=470, stretch=1.3, lean=17),
    "Run_Angry": run("Angry", at=1282, stretch=1.45, lean=17, amp={"thigh": 1.4, "shin": 1.3, "upper_arm": 1.2}),
    "Run_Angry2": run("Angry", at=2562, stretch=1.4, reach=1.05, lean=17, amp={"thigh": 1.3, "shin": 1.3, "upper_arm": 1.2}),
    "Run_BigSteps": run("BigSteps", stretch=1.25),
    "Run_WildArms": run("WildArms", elbow=15, fingers="open"),
    "Run_SwingShoulders": run("SwingShoulders", amp={"thigh": 1.3, "shin": 1.25, "upper_arm": 1.25}),
    # Panik auf der Flucht: Beine vom Rennen, Arme aus der wilden Aufnahme
    "Run_Panic": run("Rushed", fingers="open", arms={"file": "WildArms_FR", "elbow": 15}),
    # Rückwärts, seitwärts
    "Back_Neutral": {"kind": "gait", "file": "Neutral_BW", "way": "B", "gaze": 4},
    "Back_Swat": {"kind": "gait", "file": "Swat_BW", "way": "B", "gaze": 4},
    "Side_L": {"kind": "gait", "file": "Neutral_SW", "way": "L", "gaze": 4, "cycles": (1,), "range": (440, 700)},
    "Side_R": {"kind": "gait", "file": "Neutral_SW", "way": "R", "gaze": 4, "cycles": (1,), "range": (440, 700), "mirror": True},
    "SideRun_L": {"kind": "gait", "file": "Neutral_SR", "way": "L", "gaze": 4, "cycles": (1,), "range": (1345, 1828)},
    "SideRun_R": {"kind": "gait", "file": "Neutral_SR", "way": "R", "gaze": 4, "cycles": (1,), "range": (1345, 1828), "mirror": True},
    # Stehen
    "Stand_Neutral": stand("Neutral", gaze=3),
    "Stand_Old": stand("Old", gaze=26),
    "Stand_Drunk": stand("Drunk", steps=True),
    "Stand_HandsInPockets": stand("HandsInPockets", gaze=6),
    "Stand_ArmsFolded": stand("ArmsFolded", gaze=6),
    "Stand_ArmsBehindBack": stand("ArmsBehindBack", gaze=4),
    "Stand_OnPhoneRight": stand("OnPhoneRight"),
    "Stand_OnPhoneLeft": stand("OnPhoneLeft"),
    "Stand_Depressed": stand("Depressed", gaze=32),
    "Stand_Angry": stand("Angry", gaze=8, fingers="fist"),
    "Stand_Akimbo": stand("Akimbo", gaze=4),
    "Stand_StickRight": stand("WalkingStickRight", gaze=8),
    "Stand_Followed": stand("Followed", steps=True),
    # Einmalig: mit Weg (Meta "travel")
    "Start_Walk": once("emm_basic_locomotion_1", 92, 182),
    "Stop_Walk": once("emm_basic_locomotion_1", 181, 330),
    "Start_Jog": once("emm_basic_locomotion_2", 44, 135),
    "Stop_Jog": once("emm_basic_locomotion_2", 134, 226),
    "Start_Walk180": once("emm_basic_locomotion_1", 440, 612),
    "Start_Jog180": once("emm_basic_locomotion_2", 240, 359),
    "Turn_L60": once("emm_turn_in_place", 512, 600),
    "Turn_R60": once("emm_turn_in_place", 724, 818),
    "Turn_L90": once("emm_turn_in_place", 978, 1082),
    "Turn_R90": once("emm_turn_in_place", 1222, 1328),
    "Turn_L180": once("emm_turn_in_place", 1490, 1630),
}

# zweite Quaternius-Bibliothek: Clips, die zum Spiel passen (Schwert, Schild, Ninja, Rutschen, Zombies, Holzhacken bleiben draußen)
UAL2 = ["OverhandThrow", "Hit_Knockback", "LayToIdle", "Melee_Hook", "Consume", "Yes", "Idle_No_Loop", "Idle_FoldArms_Loop",
        "Idle_TalkingPhone_Loop", "Idle_Rail_Loop", "Idle_Rail_Call", "Idle_Lantern_Loop", "Walk_Carry_Loop", "Farm_Harvest",
        "ClimbUp_1m_RM"]
