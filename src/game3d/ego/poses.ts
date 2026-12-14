// Haltungen der Hände in Ego-Sicht. Alles in Metern im Raum der Kamera: x nach rechts, y nach oben, −z nach vorn.
// Hände zeigen sich nur, wenn man etwas tut (Handy, Tütchen und Geld, Fäuste); sonst ist das Bild frei.

export type HandState = 'none' | 'phone' | 'give' | 'fists' | 'guard' | 'joint';
export const HAND_STATES: readonly HandState[] = ['none', 'phone', 'give', 'fists', 'guard', 'joint'];
export const HAND_STATE_LABELS: Record<HandState, string> = {
  none: 'Keine',
  phone: 'Handy',
  give: 'Übergabe',
  fists: 'Fäuste',
  guard: 'Deckung',
  joint: 'Joint',
};

type Vec = readonly [number, number, number];

/** Kamera der Hände: eigener Blickwinkel (senkrecht, in Grad) und nächste Ebene, unabhängig von der Welt. */
export const HANDS_CAMERA = { fov: 58, near: 0.02, far: 6 } as const;

export interface HandPose {
  /** Handgelenk. */
  wrist: Vec;
  /** Richtung, in die die Finger zeigen. */
  aim: Vec;
  /** Richtung, in die die Handfläche zeigt (der Handrücken liegt gegenüber). */
  palm: Vec;
  /** Finger gekrümmt: 0 offen, 1 Faust. */
  curl: number;
  /** Daumen: 0 locker neben der Hand, 1 quer über die Finger. */
  thumb: number;
  /** Wohin der Ellbogen ausweicht. */
  pole: Vec;
}

/** Maße des Arms (Meter). */
export const ARM = { upper: 0.29, lower: 0.27 } as const;

/** Schultern im Raum der Kamera (die Kamera sitzt im Kopf). */
export const SHOULDERS: Record<'left' | 'right', Vec> = {
  left: [-0.18, -0.27, 0.04],
  right: [0.18, -0.27, 0.04],
};

/** Wo die Hand wartet, wenn sie nicht gebraucht wird: unter dem Bildrand. */
export const HIDDEN: Record<'left' | 'right', HandPose> = {
  left: {
    wrist: [-0.22, -0.72, -0.1],
    aim: [0.1, 0.35, -0.93],
    palm: [0.9, 0.2, 0.3],
    curl: 0.35,
    thumb: 0.2,
    pole: [-0.4, -1, 0],
  },
  right: {
    wrist: [0.22, -0.72, -0.1],
    aim: [-0.1, 0.35, -0.93],
    palm: [-0.9, 0.2, 0.3],
    curl: 0.35,
    thumb: 0.2,
    pole: [0.4, -1, 0],
  },
};

/** Unter diesem Wert (y des Handgelenks) ist die Hand aus dem Bild und wird nicht mehr gezeichnet. */
export const HIDDEN_BELOW = -0.66;

export interface StatePose {
  left: HandPose | null;
  right: HandPose | null;
}

export const POSES: Record<HandState, StatePose> = {
  none: { left: null, right: null },
  // Das Handy liegt in der rechten Hand, der Bildschirm zeigt zum Gesicht (leicht nach hinten geneigt), die linke Hand
  // bleibt unten. Die Handfläche zeigt wie der Bildschirm zum Auge.
  phone: {
    left: null,
    right: {
      wrist: [0.094, -0.185, -0.362],
      aim: [0.05, 0.94, -0.34],
      palm: [-0.2, 0.33, 0.92],
      curl: 0,
      thumb: 0.3,
      pole: [0.6, -1, 0.3],
    },
  },
  // Übergabe: rechts das Tütchen auf der flachen Hand, links das Geld; die Handflächen zeigen nach oben und etwas zum
  // Gegenüber.
  give: {
    left: {
      wrist: [-0.115, -0.16, -0.3],
      aim: [0.1, 0.1, -0.99],
      palm: [0.12, 0.96, 0.25],
      curl: 0.12,
      thumb: 0.1,
      pole: [-0.6, -1, 0.2],
    },
    right: {
      wrist: [0.115, -0.16, -0.3],
      aim: [-0.1, 0.1, -0.99],
      palm: [-0.12, 0.96, 0.25],
      curl: 0.12,
      thumb: 0.1,
      pole: [0.6, -1, 0.2],
    },
  },
  // Deckung: die Fäuste vor der Brust, die Knöchel zeigen nach vorn, der Handrücken nach oben und außen (so sieht man
  // von hinten auf den Faustrücken), die Ellbogen hängen unten.
  fists: {
    left: {
      wrist: [-0.15, -0.17, -0.36],
      aim: [0.2, 0.3, -0.93],
      palm: [0.55, -0.75, 0.1],
      curl: 0.95,
      thumb: 1,
      pole: [-0.5, -1, 0.15],
    },
    right: {
      wrist: [0.15, -0.17, -0.36],
      aim: [-0.2, 0.3, -0.93],
      palm: [-0.55, -0.75, 0.1],
      curl: 0.95,
      thumb: 1,
      pole: [0.5, -1, 0.15],
    },
  },
  // Joint: nur die Ruhehaltung (Zug am Mund); der Ablauf des Rauchens kommt aus ego/joint.ts (`jointFrame`).
  joint: {
    left: null,
    right: {
      wrist: [0.04, -0.15, -0.23],
      aim: [-0.2, 0.9, -0.4],
      palm: [-0.3, 0.05, 0.95],
      curl: 0.55,
      thumb: 0.75,
      pole: [0.5, -1, 0.2],
    },
  },
  // Block (rechte Maustaste): beide Fäuste hoch vor das Gesicht, die Unterarme stehen fast senkrecht, die Ellbogen eng.
  guard: {
    left: {
      wrist: [-0.1, -0.075, -0.3],
      aim: [0.25, 0.8, -0.55],
      palm: [0.8, -0.15, 0.4],
      curl: 0.95,
      thumb: 1,
      pole: [-0.45, -1, 0.4],
    },
    right: {
      wrist: [0.1, -0.075, -0.3],
      aim: [-0.25, 0.8, -0.55],
      palm: [-0.8, -0.15, 0.4],
      curl: 0.95,
      thumb: 1,
      pole: [0.45, -1, 0.4],
    },
  },
};

/** Wie weit eine Faust beim Schlag nach vorn fährt (Meter) und wie lange das dauert (Sekunden). */
export const PUNCH = {
  reach: 0.17,
  lift: 0.03,
  seconds: 0.28,
  impact: 0.16,
  /** Schwerer Schlag (nach dem Aufziehen): weiter, länger, mit mehr Schwung. */
  heavyReach: 0.26,
  heavySeconds: 0.36,
  /** Aufziehen: Wie weit die Faust zurückgeht (Meter) bei vollem Aufziehen. */
  windBack: 0.1,
} as const;
