// Die Hülle jedes Ladens: Boden, Decke, Wände, die Innenseite der Ladenfront mit Scheiben, Rahmen und Tür, dazu die
// verschlossene Tür „Privat“ hinten. Alles Weitere (Theke, Regale …) bauen die Arten in kinds/.

import type { Mat, RoomBuilder } from './kit';
import { INNER, type InteriorPlan } from './plan';

export interface ShellStyle {
  floor: Mat;
  /** Kantenlänge einer Bodenzelle in Metern (ein Muster je Zelle). */
  floorCell?: number;
  wallLow: Mat;
  /** Höhe der unteren Wandfläche (Fliesen, Täfelung). */
  lowHeight: number;
  wallHigh: Mat;
  /** Leiste zwischen unten und oben. */
  trim: number;
  ceiling: Mat;
  /** Rahmen der Schaufenster (Alu oder Holz). */
  frame: number;
  /** Sockel unter den Scheiben, von innen gesehen. */
  sockel: Mat;
  ambient: number;
  /** Farbe der Tür (Rahmen und Blatt). */
  door: number;
  /** Position der verschlossenen Tür hinten (u der Mitte), Breite 1 m. */
  privateAt: number;
}

export interface ShellInfo {
  /** Welche Tür offen und zu ist, steuert layer.ts über die Gruppe „door“. */
  doorHinge: number;
}

/** Der Boden liegt eine Handbreit über dem Gehweg, damit beide nicht flimmern (Z-Konflikt). */
const FLOOR_LIFT = 0.012;
const GLASS: Mat = { color: 0xa8c0d0, glass: true };
/** Höhe der Scheiben (Unterkante und Oberkante, wie das gemalte Schaufenster). */
const GLASS_LOW = 0.5;
const GLASS_HIGH = 2.875;

export function buildShell(rb: RoomBuilder, plan: InteriorPlan, style: ShellStyle): ShellInfo {
  const { width: W, depth: D, height: H, fieldWidth: FW, bays } = plan;
  rb.ambient = style.ambient;
  // Boden und Decke.
  rb.floor(0, 0, W, D, FLOOR_LIFT, style.floor, style.floorCell ?? 1, true);
  rb.floor(0, 0, W, D, H, style.ceiling, 1, false);
  // Rückwand und Seitenwände: unten die Täfelung, oben der Putz, dazwischen eine Leiste.
  const low = style.lowHeight;
  rb.wallV(D, 0, W, 0, low, style.wallLow, false);
  rb.wallV(D, 0, W, low, H, style.wallHigh, false);
  rb.wallU(0, INNER, D, 0, low, style.wallLow, true);
  rb.wallU(0, INNER, D, low, H, style.wallHigh, true);
  rb.wallU(W, INNER, D, 0, low, style.wallLow, false);
  rb.wallU(W, INNER, D, low, H, style.wallHigh, false);
  const rail = { color: style.trim };
  rb.box(0, low - 0.03, D - 0.04, W, 0.06, 0.04, rail, { skip: ['v1'] });
  rb.box(0, low - 0.03, INNER, 0.04, 0.06, D - INNER, rail, { skip: ['u0'] });
  rb.box(W - 0.04, low - 0.03, INNER, 0.04, 0.06, D - INNER, rail, { skip: ['u1'] });
  // Fußleiste.
  const skirting = { color: 0x3a3a3c };
  rb.box(0, 0, D - 0.03, W, 0.1, 0.03, skirting, { skip: ['v1', 'bottom'] });
  rb.box(0, 0, INNER, 0.03, 0.1, D - INNER, skirting, { skip: ['u0', 'bottom'] });
  rb.box(W - 0.03, 0, INNER, 0.03, 0.1, D - INNER, skirting, { skip: ['u1', 'bottom'] });

  // ---------------------------------------------------------------------------------------------- Front
  const doorL = plan.doorU - 0.6;
  const doorR = plan.doorU + 0.6;
  const frameMat: Mat = { color: style.frame };
  const skin = (u0: number, u1: number, h0: number, h1: number, mat: Mat) => {
    if (u1 - u0 < 1e-3 || h1 - h0 < 1e-3) return;
    rb.quad([u0, h0, INNER], [u1, h0, INNER], [u1, h1, INNER], [u0, h1, INNER], mat);
  };
  // Sockel unter den Scheiben (nicht unter der Tür), Sturz oben.
  skin(0, doorL - 0.1, 0, GLASS_LOW, style.sockel);
  skin(doorR + 0.1, W, 0, GLASS_LOW, style.sockel);
  skin(0, W, GLASS_HIGH, H, style.wallHigh);
  // Pfeiler zwischen den Scheiben und an den Enden, 0,125 m breit außen, an den Feldgrenzen 0,25 m.
  const pillars: [number, number][] = [[0, 0.125]];
  for (let i = 1; i < bays; i++) pillars.push([i * FW - 0.125, i * FW + 0.125]);
  pillars.push([W - 0.125, W]);
  for (const [a, b] of pillars) skin(a, b, GLASS_LOW, GLASS_HIGH, style.wallHigh);
  // Scheiben der Fenster-Felder (das Tür-Feld hat Seitenteile und Oberlicht).
  const panes: [number, number, number, number][] = [];
  for (let f = 0; f < bays; f++) {
    const u0 = f * FW + 0.125;
    const u1 = (f + 1) * FW - 0.125;
    if (f === plan.doorField) {
      panes.push([u0, doorL - 0.1, GLASS_LOW, GLASS_HIGH]);
      panes.push([doorR + 0.1, u1, GLASS_LOW, GLASS_HIGH]);
      panes.push([doorL - 0.1, doorR + 0.1, 2.25, GLASS_HIGH]);
    } else panes.push([u0, u1, GLASS_LOW, GLASS_HIGH]);
  }
  for (const [u0, u1, h0, h1] of panes) {
    rb.quad([u0, h0, INNER], [u1, h0, INNER], [u1, h1, INNER], [u0, h1, INNER], GLASS);
    // Rahmen rundum und ein Mittelsteg bei breiten Scheiben.
    rb.box(u0, h0, INNER - 0.03, u1 - u0, 0.05, 0.06, frameMat, { skip: ['bottom'] });
    rb.box(u0, h1 - 0.05, INNER - 0.03, u1 - u0, 0.05, 0.06, frameMat, { skip: ['top'] });
    rb.box(u0, h0, INNER - 0.03, 0.05, h1 - h0, 0.06, frameMat);
    rb.box(u1 - 0.05, h0, INNER - 0.03, 0.05, h1 - h0, 0.06, frameMat);
    if (u1 - u0 > 1.6) rb.box((u0 + u1) / 2 - 0.025, h0, INNER - 0.025, 0.05, h1 - h0, 0.05, frameMat);
  }
  // Türrahmen: zwei Pfosten, Querholz (Kämpfer) und eine Schwelle.
  rb.box(doorL - 0.1, 0, INNER - 0.04, 0.1, 2.25, 0.08, frameMat);
  rb.box(doorR, 0, INNER - 0.04, 0.1, 2.25, 0.08, frameMat);
  rb.box(doorL - 0.1, 2.2, INNER - 0.04, doorR - doorL + 0.2, 0.07, 0.08, frameMat);
  rb.box(doorL - 0.1, 0, INNER - 0.1, doorR - doorL + 0.2, 0.012, 0.22, { color: 0x8a8e92 });

  // Türblatt: in der Ebene der Scheiben, Angel links (von außen gesehen), schwenkt nach innen.
  const leafV = INNER + 0.03;
  const start = rb.beginGroup();
  const leaf: Mat = { color: style.door };
  rb.box(doorL, 0.02, leafV - 0.025, 0.07, 2.18, 0.05, leaf);
  rb.box(doorR - 0.07, 0.02, leafV - 0.025, 0.07, 2.18, 0.05, leaf);
  rb.box(doorL, 2.1, leafV - 0.025, doorR - doorL, 0.1, 0.05, leaf);
  rb.box(doorL, 0.02, leafV - 0.025, doorR - doorL, 0.25, 0.05, leaf);
  rb.quad(
    [doorL + 0.07, 0.27, leafV],
    [doorR - 0.07, 0.27, leafV],
    [doorR - 0.07, 2.1, leafV],
    [doorL + 0.07, 2.1, leafV],
    GLASS,
  );
  // Griffstange innen und außen.
  rb.box(doorR - 0.2, 0.95, leafV - 0.09, 0.03, 0.5, 0.03, { color: 0xc8ccd0 });
  rb.box(doorR - 0.2, 0.95, leafV + 0.06, 0.03, 0.5, 0.03, { color: 0xc8ccd0 });
  rb.endGroup(start, 'door', [doorL, 0, leafV], 'h');

  // Hinten: die verschlossene Tür „Privat“.
  const pu = style.privateAt;
  const frameBack = { color: 0xd8d4c8 };
  rb.box(pu - 0.55, 0, D - 0.05, 1.1, 2.15, 0.05, frameBack, { skip: ['v1', 'bottom'] });
  rb.box(pu - 0.45, 0, D - 0.075, 0.9, 2.05, 0.03, { color: 0x6a6258 }, { skip: ['v1', 'bottom'] });
  rb.wallV(D - 0.078, pu - 0.3, pu + 0.3, 1.55, 1.85, { color: 0xffffff, tex: 'signPrivate' }, false, 99);
  rb.box(pu + 0.3, 1.0, D - 0.1, 0.12, 0.03, 0.03, { color: 0xb8bcc0 });
  rb.block(pu - 0.55, D - 0.12, pu + 0.55, D);
  return { doorHinge: doorL };
}
