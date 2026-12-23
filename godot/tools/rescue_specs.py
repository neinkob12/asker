"""Welche Aufnahme wird welcher Clip für Rettungsdienst und Feuerwehr (rescue.res)? Reine Daten für build_rescue_anims.py.

`kind`: gait (Schleife, ein Doppelschritt je Sekunde, Angaben wie in mocap_specs.py) | loop (Schleife an der Stelle: das ruhigste Stück von
`length` Sekunden) | act (einmalig). `file`: andy_… = AndyData-lab-onePerson, shoes_… = AndyData-lab-onePersonWithShoes, sonst 100STYLE.
Zeiten (`range`) in SEKUNDEN der Aufnahme (nur bei gait in Bildern, 60 je Sekunde). act: `still` Füße stehen die ganze Zeit fest,
`path` "hips" = der Ursprung der Figur wandert mit der Hüfte (Weg im Meta `travel`), sonst bleibt er zwischen den Füßen; `knee` dieses Knie
kommt auf den Boden, `join` weitere Stücke [(Aufnahme, von, bis), …], weich über `mix` Sekunden verbunden, `warp` Zeit strecken (> 1 = langsamer),
`mirror` links und rechts tauschen, `arms` Arme aus einer anderen Aufnahme (`sides` nur diese Seite), `turn` Blickrichtung drehen (Grad).
"""

ABOUT = ("AndyData-lab-onePerson und AndyData-lab-onePersonWithShoes (Maurice, Malaise, Ivaldi u. a., CC BY 4.0), "
         "100STYLE (Ian Mason, CC BY 4.0); auf das Skelett der Figuren uebertragen und angepasst")

KNEEL = "andy_5521_Setup_A_Seq_3_Trial_1"
KNEEL_WORK = "andy_5521_Setup_A_Seq_6_Trial_2"
SQUAT = "andy_5124_Setup_B_Seq_4_Trial_2"


def act(file, a, b, **kw):
    return {"kind": "act", "file": file, "range": (a, b), **kw}


def loop(file, a, b, length, **kw):
    return {"kind": "loop", "file": file, "range": (a, b), "length": length, **kw}


def gait(file, **kw):
    return {"kind": "gait", "file": file, "fingers": "half", **kw}


CLIPS = {
    # Knien: rechtes Knie am Boden, linker Fuß vorn. Alle drei aus einem Stück, also ohne Sprung aneinander
    "Kneel_Down": act(KNEEL, 11.40, 13.60, path="hips", knee="R"),
    "Kneel_Idle": loop(KNEEL, 13.3, 17.0, 2.4, knee="R"),
    "Kneel_Up": act(KNEEL, 16.60, 18.40, path="hips", knee="R", unturn="L"),
    "Kneel_Work": loop(KNEEL_WORK, 100.0, 109.5, 5.0, knee="R", fingers="half"),
    "Kneel_Work2": loop(KNEEL_WORK, 109.5, 115.2, 4.0, knee="R", fingers="half"),
    # Heben aus der tiefen Hocke
    "Lift_Down": act(SQUAT, 89.75, 91.45, still=True, fingers="half"),
    "Lift_Up": act(SQUAT, 91.45, 93.05, still=True, fingers="fist"),
    "Pick_Both": act(SQUAT, 85.55, 87.10, still=True, fingers="half"),
    # Vorbeugen, aufheben, ablegen
    "Bend_Reach": act("shoes_4258_Setup_Reaching_Trial_2", 14.0, 18.6, still=True),
    "Bend_Both": act("andy_9266_Setup_B_Seq_4_Trial_2", 67.55, 69.15, still=True, fingers="half"),
    "Pick_Side": act("shoes_4258_Setup_Picking_Trial_2", 14.9, 18.2, still=True, fingers="half"),
    "Put_Down": act(KNEEL_WORK, 45.30, 48.05, fingers="half"),
    "Pull_Up": act(SQUAT, 91.75, 92.75, still=True, join=[("andy_8524_Setup_B_Seq_2_Trial_5", 11.55, 12.9)], mix=0.35, fingers="half"),
    # Arbeiten in der Hocke, Hände drehen
    "Crank": loop(SQUAT, 17.0, 27.0, 4.0, fingers="fist"),
    # Fester Stand am Strahlrohr
    "Brace_Stance": loop("Swat_ID", 9.5, 26.0, 6.0, fingers="fist", gaze=6, pose={"DEF-upper_arm.L": 28, "DEF-upper_arm.R": 40}),
    # Zeichen geben
    "Wave_Back": act("Waving_ID", 15.95, 17.6, still=True, fingers="open", gaze=4),
    "Wave_One": act("Waving_ID", 9.05, 10.8, still=True, fingers="open", gaze=4),
    "Point": loop("RaisedRightArm_ID", 9.6, 28.0, 5.0, fingers="open", gaze=4),
    # Gehen gegen Last
    "Push_Walk": gait("LawnMower_FW", gaze=12, lean=20, steady=0.22, stretch=1.0),
    "Pull_Walk": gait("LawnMower_BW", way="B", gaze=10, lean=-6, steady=0.22, pose={"DEF-upper_arm.L": 14, "DEF-upper_arm.R": 14}, stretch=1.0),
    "Drag_Walk": gait("BentForward_FW", gaze=12, stretch=1.0, arms={"file": "OnPhoneRight_FW", "sides": "R"}),
    "Roll_Walk": gait("Crouched_FW", gaze=45, lean=52, steady=0.5, stretch=1.0, fingers="half"),
}
