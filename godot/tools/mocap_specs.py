"""Welche Aufnahme wird welcher Clip (Auftrag 59)? Reine Daten für build_mocap.py; die Übersicht mit Urteil steht in docs/animation.md.

Angaben: `kind` gait (Schleife, ein Doppelschritt je Sekunde) | runner (Rennen aus Messpunkten, mocap_run.py) | stand (Schleife) | once (einmalig, mit Weg), `file` die Aufnahme
(emm_… = Environment-aware Motion Matching, sonst 100STYLE), `cycles` erlaubte Doppelschritte, `at` genaue Stelle (Bild des linken
Auftritts), `range` Suchbereich oder Ausschnitt (Bilder, 60 je Sekunde), `way` F/B/L/R, `stretch` Schritt strecken (`reach` Anteil der
Beine), `amp` Ausschlag je Knochenart verstärken, `lean` Vorlage, `gaze` Blick (Grad nach unten), `pose` feste Zusatzdrehung, `knees` Schwungbein höher
(Schenkel, Unterschenkel), `elbow` kleinste Beugung im Ellbogen, `fingers`, `mirror` (links und rechts tauschen), `duty` Anteil
des Bodenkontakts je Bein, `rise` Hüfte höher in Metern (Knie gestreckter), `arms` Arme aus einer anderen Aufnahme.
"""

ABOUT = ("100STYLE (Ian Mason, CC BY 4.0), Environment-aware Motion Matching (Ponton, Andrews, Andujar, Pelechano, CC BY 4.0), "
         "Constructing predictive models of human running (Maus u. a., CC0), "
         "Quaternius Universal Animation Library 2 (CC0); auf das Skelett der Figuren uebertragen und angepasst")


def walk(style, **kw):
    return {"kind": "gait", "file": style + "_FW", "gaze": 4, "stretch": 1.1, **kw}


def jog(style, **kw):
    return {"kind": "gait", "file": style + "_FR", "gaze": 4, "cycles": (1,), "fingers": "half", **kw}


def stand(style, **kw):
    return {"kind": "stand", "file": style + "_ID", **kw}


def once(file, a, b, **kw):
    return {"kind": "once", "file": file, "range": (a, b), **kw}


OWN = {"gaze": None}                      # die Kopfhaltung gehört zum Stil

def runner(person, **kw):
    """Rennen aus Messpunkten echter Läufer (mocap_run.py)"""
    return {"kind": "runner", "file": "run_%d" % person, "gaze": 5, "fingers": "fist", **kw}


def sprint(person, **kw):
    """Schnelles Rennen: gemessen sind 2,6 bis 3,1 m/s, also Bodenkontakt kürzer, Flug und Schritt länger, Knie höher, Arme kräftiger."""
    return runner(person, **{"elbow": 92, "duty": 0.23, "stretch": 1.12, "reach": 1.12, **kw})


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
    "Jog_Easy": runner(2, knees=(8, 8), amp={"upper_arm": 1.7}, elbow=80, lean=8, duty=0.3, rise=0.02, fingers="half"),
    "Jog_Quick": runner(3, knees=(6, 0), amp={"upper_arm": 1.6, "spine": 1.3}, elbow=80, lean=9, rise=0.03),
    "Run_Strong": sprint(3, knees=(28, 16), amp={"upper_arm": 2.4, "spine": 1.5}, lean=11, rise=0.035),
    "Run_Quick": sprint(1, knees=(30, 32), amp={"upper_arm": 2.4, "spine": 1.3}, lean=11, rise=0.03),
    "Run_Light": sprint(2, knees=(30, 26), amp={"upper_arm": 2.6, "spine": 1.4}, lean=10, rise=0.02, stretch=1.15, reach=1.15),
    "Run_Long": sprint(7, knees=(36, 36), amp={"upper_arm": 2.6, "spine": 1.4}, lean=9, rise=0.03, duty=0.22, stretch=1.15, reach=1.15),
    # Panik auf der Flucht: Beine vom Rennen, Arme aus der wilden Aufnahme
    "Run_Panic": sprint(3, knees=(28, 16), amp={"spine": 1.5}, lean=11, rise=0.035, fingers="open",
                        arms={"kind": "gait", "file": "WildArms_FR", "cycles": (1,), "elbow": 15, "amp": {"upper_arm": 1.5}, "stretch": 1.35, "reach": 1.0}),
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
    "Start_Walk": once("emm_basic_locomotion_1", 92, 182, pace="walk"),
    "Stop_Walk": once("emm_basic_locomotion_1", 181, 330, pace="walk"),
    "Start_Jog": once("emm_basic_locomotion_2", 44, 135, pace="jog"),
    "Stop_Jog": once("emm_basic_locomotion_2", 134, 226, pace="jog"),
    "Start_Walk180": once("emm_basic_locomotion_1", 440, 612, pace="walk"),
    "Start_Jog180": once("emm_basic_locomotion_2", 240, 359, pace="jog"),
    # gespiegelt: der andere Fuß zuerst, die andere Drehrichtung
    "Start_Walk_M": once("emm_basic_locomotion_1", 92, 182, pace="walk", mirror=True),
    "Stop_Walk_M": once("emm_basic_locomotion_1", 181, 330, pace="walk", mirror=True),
    "Start_Jog_M": once("emm_basic_locomotion_2", 44, 135, pace="jog", mirror=True),
    "Stop_Jog_M": once("emm_basic_locomotion_2", 134, 226, pace="jog", mirror=True),
    "Start_Walk180_M": once("emm_basic_locomotion_1", 440, 612, pace="walk", mirror=True),
    "Start_Jog180_M": once("emm_basic_locomotion_2", 240, 359, pace="jog", mirror=True),
    "Turn_L60": once("emm_turn_in_place", 512, 600),
    "Turn_R60": once("emm_turn_in_place", 724, 818),
    "Turn_L90": once("emm_turn_in_place", 978, 1082),
    "Turn_R90": once("emm_turn_in_place", 1222, 1328),
    "Turn_L180": once("emm_turn_in_place", 1490, 1630),
    "Turn_R180": once("emm_turn_in_place", 1490, 1630, mirror=True),
}

# Mit welcher Gangart die Beinstellung einer einmaligen Bewegung verglichen wird (Meta "phase", siehe mocap_clips.phases)
PHASE_OF = {"walk": "Walk_Neutral", "jog": "Jog_Quick"}

# zweite Quaternius-Bibliothek: Clips, die zum Spiel passen (Schwert, Schild, Ninja, Rutschen, Zombies, Holzhacken bleiben draußen)
UAL2 = ["OverhandThrow", "Hit_Knockback", "LayToIdle", "Melee_Hook", "Consume", "Yes", "Idle_No_Loop", "Idle_FoldArms_Loop",
        "Idle_TalkingPhone_Loop", "Idle_Rail_Loop", "Idle_Rail_Call", "Idle_Lantern_Loop", "Walk_Carry_Loop", "Farm_Harvest",
        "ClimbUp_1m_RM"]
