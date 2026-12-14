// Anzeigen als Flächen mit Textur: Zielanzeigen an Bahn und Bus (orange Leuchtpunkte auf Schwarz, Linie und Ziel), die
// Abfahrtstafel an der Haltestelle und das Haltestellenschild mit Namen und Liniennummern. Alles liegt in einem Atlas und
// in einem Netz (ein Draw Call). Die Flächen von Fahrzeugen werden jedes Bild neu gesetzt, die an der Haltestelle stehen
// fest, nur die Abfahrtstafel wird neu gezeichnet, wenn sich der Text ändert. Nur im Browser (Canvas).
//
// Marken: Die Anzeigen nennen Orte und Liniennummern, sonst nichts; kein Logo, kein Schriftzug eines Unternehmens.

import {
  BufferAttribute,
  BufferGeometry,
  CanvasTexture,
  LinearFilter,
  LinearMipmapLinearFilter,
  Mesh,
  MeshBasicMaterial,
  SRGBColorSpace,
  type Vector3,
} from 'three';

const ATLAS = 1024;
const AMBER = '#ffb23a';

interface Cell {
  x: number;
  y: number;
  w: number;
  h: number;
}

export interface SignBoard {
  readonly object: Mesh;
  /** Zelle für eine Zielanzeige (Linie und Ziel) in Leuchtpunkten; gleicher Text gibt dieselbe Zelle. */
  ledCell(line: string, dest: string): number;
  /** Zelle für die Abfahrtstafel (neu zeichnen mit `drawDepartures`) und für das Haltestellenschild. */
  boardCell(): number;
  plateCell(title: string, lines: readonly string[]): number;
  /** Zeichnet die Abfahrtstafel neu: je Zeile Linie, Ziel und Zeit. */
  drawDepartures(cell: number, rows: readonly { line: string; dest: string; time: string }[]): void;
  /** Ein Viereck im Netz reservieren (Index). */
  quad(): number;
  setCell(quad: number, cell: number): void;
  /** Ecken unten links, unten rechts, oben rechts, oben links (Szene). */
  setCorners(quad: number, corners: readonly [Vector3, Vector3, Vector3, Vector3]): void;
  hide(quad: number): void;
  /** Nacht (0 bis 1): die Leuchtpunkte leuchten stärker. */
  setNight(night: number): void;
  dispose(): void;
}

export function createSignBoard(capacity: number): SignBoard {
  const canvas = document.createElement('canvas');
  canvas.width = ATLAS;
  canvas.height = ATLAS;
  const ctx = canvas.getContext('2d');
  if (!ctx) throw new Error('Canvas fehlt');
  ctx.fillStyle = '#000';
  ctx.fillRect(0, 0, ATLAS, ATLAS);
  const texture = new CanvasTexture(canvas);
  texture.colorSpace = SRGBColorSpace;
  texture.anisotropy = 8;
  texture.minFilter = LinearMipmapLinearFilter;
  texture.magFilter = LinearFilter;
  texture.generateMipmaps = true;

  const cells: Cell[] = [];
  const named = new Map<string, number>();
  // Regalboden-Ablage: Zeile für Zeile von oben nach unten.
  let cursorX = 0;
  let cursorY = 0;
  let rowHeight = 0;
  const allocate = (w: number, h: number): Cell => {
    if (cursorX + w > ATLAS) {
      cursorX = 0;
      cursorY += rowHeight;
      rowHeight = 0;
    }
    if (cursorY + h > ATLAS) throw new Error('Atlas der Anzeigen ist voll');
    const cell = { x: cursorX, y: cursorY, w, h };
    cursorX += w;
    rowHeight = Math.max(rowHeight, h);
    return cell;
  };
  const touch = () => {
    texture.needsUpdate = true;
  };

  /** Leuchtpunkt-Raster über eine Zelle legen: feine schwarze Linien alle vier Punkte. */
  const dots = (cell: Cell) => {
    ctx.fillStyle = '#000';
    for (let x = cell.x; x < cell.x + cell.w; x += 4) ctx.fillRect(x, cell.y, 1, cell.h);
    for (let y = cell.y; y < cell.y + cell.h; y += 4) ctx.fillRect(cell.x, y, cell.w, 1);
  };

  const paintLed = (cell: Cell, line: string, dest: string) => {
    ctx.save();
    ctx.beginPath();
    ctx.rect(cell.x, cell.y, cell.w, cell.h);
    ctx.clip();
    ctx.fillStyle = '#050403';
    ctx.fillRect(cell.x, cell.y, cell.w, cell.h);
    const size = Math.round(cell.h * 0.74);
    ctx.textBaseline = 'middle';
    ctx.fillStyle = AMBER;
    ctx.font = `700 ${size}px Arial, Helvetica, sans-serif`;
    const lineWidth = ctx.measureText(line).width;
    ctx.fillText(line, cell.x + 14, cell.y + cell.h / 2 + 2);
    // Strich zwischen Linie und Ziel, dann das Ziel in der Restbreite.
    const left = cell.x + 14 + lineWidth + 18;
    ctx.fillRect(left - 9, cell.y + 8, 3, cell.h - 16);
    let destSize = size;
    ctx.font = `600 ${destSize}px Arial, Helvetica, sans-serif`;
    const room = cell.x + cell.w - 10 - left;
    const width = ctx.measureText(dest).width;
    if (width > room) {
      destSize = Math.floor((destSize * room) / width);
      ctx.font = `600 ${destSize}px Arial, Helvetica, sans-serif`;
    }
    ctx.fillText(dest, left, cell.y + cell.h / 2 + 2);
    ctx.restore();
    dots(cell);
  };

  // Geometrie: je Viereck vier Ecken, zwei Dreiecke.
  const position = new Float32Array(capacity * 12);
  const uv = new Float32Array(capacity * 8);
  const index = new Uint16Array(capacity * 6);
  for (let i = 0; i < capacity; i++) {
    const v = i * 4;
    index.set([v, v + 1, v + 2, v, v + 2, v + 3], i * 6);
  }
  const geometry = new BufferGeometry();
  const positionAttribute = new BufferAttribute(position, 3);
  const uvAttribute = new BufferAttribute(uv, 2);
  geometry.setAttribute('position', positionAttribute);
  geometry.setAttribute('uv', uvAttribute);
  geometry.setIndex(new BufferAttribute(index, 1));
  const material = new MeshBasicMaterial({
    map: texture,
    toneMapped: false,
    polygonOffset: true,
    polygonOffsetFactor: -3,
    polygonOffsetUnits: -3,
  });
  const mesh = new Mesh(geometry, material);
  mesh.frustumCulled = false;
  mesh.name = 'signs';
  let used = 0;
  const cellOf = new Int32Array(capacity).fill(-1);

  const board: SignBoard = {
    object: mesh,
    ledCell(line, dest) {
      const key = `led:${line}:${dest}`;
      const known = named.get(key);
      if (known !== undefined) return known;
      const cell = allocate(512, 64);
      paintLed(cell, line, dest);
      touch();
      cells.push(cell);
      named.set(key, cells.length - 1);
      return cells.length - 1;
    },
    boardCell() {
      const cell = allocate(512, 192);
      cells.push(cell);
      board.drawDepartures(cells.length - 1, []);
      return cells.length - 1;
    },
    plateCell(title, lines) {
      const key = `plate:${title}:${lines.join(',')}`;
      const known = named.get(key);
      if (known !== undefined) return known;
      const cell = allocate(512, 192);
      ctx.save();
      ctx.beginPath();
      ctx.rect(cell.x, cell.y, cell.w, cell.h);
      ctx.clip();
      ctx.fillStyle = '#f2f1ea';
      ctx.fillRect(cell.x, cell.y, cell.w, cell.h);
      ctx.strokeStyle = '#2b2d31';
      ctx.lineWidth = 6;
      ctx.strokeRect(cell.x + 3, cell.y + 3, cell.w - 6, cell.h - 6);
      ctx.fillStyle = '#16181b';
      ctx.textBaseline = 'middle';
      let size = 72;
      ctx.font = `700 ${size}px Arial, Helvetica, sans-serif`;
      const width = ctx.measureText(title).width;
      if (width > cell.w - 40) {
        size = Math.floor((size * (cell.w - 40)) / width);
        ctx.font = `700 ${size}px Arial, Helvetica, sans-serif`;
      }
      ctx.textAlign = 'center';
      ctx.fillText(title, cell.x + cell.w / 2, cell.y + 70);
      // Liniennummern in dunklen Kästchen mit weißer Zahl (nur Nummern, keine Farben eines Unternehmens).
      const box = 66;
      const gap = 18;
      const total = lines.length * box + (lines.length - 1) * gap;
      lines.forEach((line, i) => {
        const bx = cell.x + cell.w / 2 - total / 2 + i * (box + gap);
        const by = cell.y + 108;
        ctx.fillStyle = '#16181b';
        ctx.fillRect(bx, by, box, 60);
        ctx.fillStyle = '#f2f1ea';
        ctx.font = '700 44px Arial, Helvetica, sans-serif';
        ctx.fillText(line, bx + box / 2, by + 32);
      });
      ctx.restore();
      touch();
      cells.push(cell);
      named.set(key, cells.length - 1);
      return cells.length - 1;
    },
    drawDepartures(id, rows) {
      const cell = cells[id];
      ctx.save();
      ctx.beginPath();
      ctx.rect(cell.x, cell.y, cell.w, cell.h);
      ctx.clip();
      ctx.fillStyle = '#050403';
      ctx.fillRect(cell.x, cell.y, cell.w, cell.h);
      ctx.fillStyle = AMBER;
      ctx.textBaseline = 'middle';
      const rowH = cell.h / 3;
      rows.slice(0, 3).forEach((row, i) => {
        const y = cell.y + rowH * i + rowH / 2 + 2;
        ctx.textAlign = 'left';
        ctx.font = '700 40px Arial, Helvetica, sans-serif';
        ctx.fillText(row.line, cell.x + 16, y);
        let dest = row.dest;
        ctx.font = '600 36px Arial, Helvetica, sans-serif';
        while (ctx.measureText(dest).width > 250 && dest.length > 3) dest = dest.slice(0, -1);
        ctx.fillText(dest, cell.x + 82, y);
        ctx.textAlign = 'right';
        ctx.font = '700 38px Arial, Helvetica, sans-serif';
        ctx.fillText(row.time, cell.x + cell.w - 16, y);
      });
      ctx.restore();
      dots(cell);
      touch();
    },
    quad() {
      if (used >= capacity) throw new Error('Zu viele Anzeigen');
      return used++;
    },
    setCell(q, id) {
      if (cellOf[q] === id) return;
      cellOf[q] = id;
      const cell = cells[id];
      const u0 = cell.x / ATLAS;
      const u1 = (cell.x + cell.w) / ATLAS;
      const v0 = 1 - (cell.y + cell.h) / ATLAS;
      const v1 = 1 - cell.y / ATLAS;
      uv.set([u0, v0, u1, v0, u1, v1, u0, v1], q * 8);
      uvAttribute.needsUpdate = true;
    },
    setCorners(q, corners) {
      for (let k = 0; k < 4; k++) {
        position[q * 12 + k * 3] = corners[k].x;
        position[q * 12 + k * 3 + 1] = corners[k].y;
        position[q * 12 + k * 3 + 2] = corners[k].z;
      }
      positionAttribute.needsUpdate = true;
    },
    hide(q) {
      position.fill(0, q * 12, q * 12 + 12);
      positionAttribute.needsUpdate = true;
    },
    setNight(night) {
      material.color.setScalar(0.85 + night * 0.9);
    },
    dispose() {
      geometry.dispose();
      material.dispose();
      texture.dispose();
    },
  };
  return board;
}
