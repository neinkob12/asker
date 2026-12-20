#!/usr/bin/env python3
"""Skript-Profiler ohne Editor: spielt den Debugger von Godot und sammelt, welche GDScript-Funktionen die Zeit kosten.

    python3 godot/tools/gd_profile.py --top 40 -- godot --headless --path godot --fixed-fps 60 \
        --script tools/perf_stress.gd -- --lagen=menge --frames=300

Der Profiler startet das Spiel mit `--remote-debug tcp://127.0.0.1:<port>`, schaltet den eingebauten Profiler
(`profiler:servers`, mit den Skriptfunktionen) ein und zählt über alle Bilder je Funktion Aufrufe, Eigenzeit und
Gesamtzeit. Hält das Spiel an einem Skriptfehler an, schickt er „continue“. Am Ende eine Tabelle nach Eigenzeit.
Die Zeiten stammen vom Motor selbst (dieselben wie im Profiler des Editors).
"""
import argparse
import socket
import struct
import subprocess
import sys
import threading
import time


# --- Variant (Godot 4, binäres Format) ---------------------------------------------------------------------------------

class Reader:
    def __init__(self, b):
        self.b = b
        self.i = 0

    def u32(self):
        v = struct.unpack_from('<I', self.b, self.i)[0]
        self.i += 4
        return v

    def take(self, n):
        v = self.b[self.i:self.i + n]
        self.i += n
        return v

    def string(self):
        n = self.u32()
        s = self.take(n).decode('utf-8', 'replace')
        self.i += (4 - n % 4) % 4
        return s

    def var(self):
        h = self.u32()
        t = h & 0xFF
        f64 = bool(h & (1 << 16))
        if t == 0:
            return None
        if t == 1:
            return bool(self.u32())
        if t == 2:
            if f64:
                v = struct.unpack_from('<q', self.b, self.i)[0]
                self.i += 8
            else:
                v = struct.unpack_from('<i', self.b, self.i)[0]
                self.i += 4
            return v
        if t == 3:
            if f64:
                v = struct.unpack_from('<d', self.b, self.i)[0]
                self.i += 8
            else:
                v = struct.unpack_from('<f', self.b, self.i)[0]
                self.i += 4
            return v
        if t in (4, 21):
            return self.string()
        if t in (5, 6):    # Vector2, Vector2i
            self.take(8 * (2 if f64 and t == 5 else 1))
            return 'v2'
        if t in (9, 10):   # Vector3, Vector3i
            self.take(12 * (2 if f64 and t == 9 else 1))
            return 'v3'
        if t == 20:        # Color
            self.take(16)
            return 'color'
        if t == 22:        # NodePath
            raise ValueError('nodepath')
        if t == 23:        # RID
            self.take(8)
            return 'rid'
        if t == 24:        # Object (als ID)
            self.take(8)
            return 'obj'
        if t == 27:
            n = self.u32() & 0x7FFFFFFF
            d = {}
            for _ in range(n):
                k = self.var()
                d[str(k)] = self.var()
            return d
        if t == 28:
            if h & (0b11 << 16):
                raise ValueError('typed array')
            n = self.u32() & 0x7FFFFFFF
            return [self.var() for _ in range(n)]
        if t == 29:
            n = self.u32()
            v = self.take(n)
            self.i += (4 - n % 4) % 4
            return v
        if t in (30, 32):
            n = self.u32()
            return list(struct.unpack_from('<%d%s' % (n, 'i' if t == 30 else 'f'), self.take(4 * n)))
        if t in (31, 33):
            n = self.u32()
            return list(struct.unpack_from('<%d%s' % (n, 'q' if t == 31 else 'd'), self.take(8 * n)))
        if t == 34:
            n = self.u32()
            return [self.string() for _ in range(n)]
        raise ValueError('Typ %d' % t)


def enc(v):
    if v is None:
        return struct.pack('<I', 0)
    if isinstance(v, bool):
        return struct.pack('<II', 1, int(v))
    if isinstance(v, int):
        return struct.pack('<Iq', 2 | (1 << 16), v)
    if isinstance(v, float):
        return struct.pack('<Id', 3 | (1 << 16), v)
    if isinstance(v, str):
        b = v.encode('utf-8')
        return struct.pack('<II', 4, len(b)) + b + b'\0' * ((4 - len(b) % 4) % 4)
    if isinstance(v, list):
        return struct.pack('<II', 28, len(v)) + b''.join(enc(x) for x in v)
    raise ValueError(type(v))


MAIN_TID = [1]


def send(conn, cmd, data):
    body = enc([cmd, MAIN_TID[0], data])
    conn.sendall(struct.pack('<I', len(body)) + body)


# --- Sammeln ------------------------------------------------------------------------------------------------------------

def main():
    if '--' not in sys.argv:
        print(__doc__)
        sys.exit(2)
    cut = sys.argv.index('--')
    ap = argparse.ArgumentParser()
    ap.add_argument('--port', type=int, default=6017)
    ap.add_argument('--top', type=int, default=40)
    ap.add_argument('--skip', type=int, default=0, help='so viele Bilder am Anfang nicht zählen (Laden)')
    ap.add_argument('--last', type=int, default=0, help='nur die letzten N Bilder zählen (die Messphase)')
    ap.add_argument('--worst', type=int, default=0, help='für die N langsamsten Bilder je die teuersten Funktionen zeigen (Spitzen)')
    ap.add_argument('--total', action='store_true', help='nach Gesamtzeit statt Eigenzeit sortieren')
    ap.add_argument('--native', action='store_true', help='auch Aufrufe in die Engine zählen (Methoden der Klassen)')
    args = ap.parse_args(sys.argv[1:cut])
    cmd = sys.argv[cut + 1:]

    srv = socket.socket()
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind(('127.0.0.1', args.port))
    srv.listen(1)
    # `--remote-debug` muss vor `--script` stehen (alles nach `--` gehört dem Skript)
    game_cmd = [cmd[0], '--remote-debug', 'tcp://127.0.0.1:%d' % args.port] + cmd[1:]
    proc = subprocess.Popen(game_cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    out_lines = []

    def pump():
        for line in proc.stdout:
            out_lines.append(line)
            if not any(x in line for x in ('Leaked instance', 'instance_notify', '   at:', 'RID allocations', 'leaked at exit')):
                sys.stderr.write(line)
    threading.Thread(target=pump, daemon=True).start()
    srv.settimeout(60)
    conn, _ = srv.accept()
    conn.settimeout(None)
    sent_on = False

    sigs = {}
    funcs = {}           # sig_id -> [calls, self, total]
    frames = 0
    frame_sum = {'frame': 0.0, 'process': 0.0, 'physics': 0.0, 'script': 0.0}
    buf = b''
    per_frame = []
    while True:
        try:
            chunk = conn.recv(1 << 20)
        except OSError:
            break
        if not chunk:
            break
        buf += chunk
        while len(buf) >= 4:
            n = struct.unpack_from('<I', buf)[0]
            if len(buf) < 4 + n:
                break
            body = buf[4:4 + n]
            buf = buf[4 + n:]
            try:
                msg = Reader(body).var()
            except Exception:
                continue
            if not isinstance(msg, list) or len(msg) < 3:
                continue
            name, data = msg[0], msg[2]
            if not sent_on:
                MAIN_TID[0] = msg[1]
                send(conn, 'profiler:servers', [True, [400, args.native]])
                sent_on = True
            if name == 'debug_enter':
                send(conn, 'continue', [])
            elif name == 'servers:function_signature':
                sigs[data[1]] = data[0]
            elif name == 'servers:profile_frame':
                frames += 1
                if frames <= args.skip:
                    continue
                per_frame.append(data)
    proc.wait()
    if args.last:
        per_frame[:] = per_frame[-args.last:]
    for data in per_frame:
        frame_sum['frame'] += data[1]
        frame_sum['process'] += data[2]
        frame_sum['physics'] += data[3]
        frame_sum['script'] += data[5]
        idx = 7
        for _ in range(data[6]):
            sub = data[idx + 1]
            idx += 2 + sub
        count = data[idx] // 5
        idx += 1
        for k in range(count):
            sid, calls, self_t, total_t, _internal = data[idx + 5 * k: idx + 5 * k + 5]
            f = funcs.setdefault(sid, [0, 0.0, 0.0])
            f[0] += calls
            f[1] += self_t
            f[2] += total_t
    if args.worst:
        print('\n== Die %d langsamsten Bilder' % args.worst)
        for data in sorted(per_frame, key=lambda d: -d[1])[:args.worst]:
            idx = 7
            for _ in range(data[6]):
                idx += 2 + data[idx + 1]
            count = data[idx] // 5
            idx += 1
            rows = [data[idx + 5 * k: idx + 5 * k + 5] for k in range(count)]
            rows.sort(key=lambda r: -r[2])
            print('Bild %d: %.1f ms (process %.1f, physics %.1f)' % (data[0], 1000 * data[1], 1000 * data[2], 1000 * data[3]))
            for sid, calls, self_t, total_t, _i in rows[:8]:
                print('   %7.2f ms eigen %7.2f ges. %5d×  %s' % (1000 * self_t, 1000 * total_t, calls, sigs.get(sid, '?')))
    used = max(len(per_frame), 1)
    print('\n== Skript-Profil über %d Bilder (je Bild im Mittel)' % used)
    print('Bild %.2f ms · process %.2f ms · physics %.2f ms · Skripte (Top-Funktionen, Eigenzeit) %.2f ms' % (
        1000 * frame_sum['frame'] / used, 1000 * frame_sum['process'] / used, 1000 * frame_sum['physics'] / used,
        1000 * frame_sum['script'] / used))
    rows = sorted(funcs.items(), key=lambda kv: -kv[1][2 if args.total else 1])
    print('%9s %9s %9s  %s' % ('eigen ms', 'ges. ms', 'Aufrufe', 'Funktion'))
    for sid, (calls, self_t, total_t) in rows[:args.top]:
        print('%9.3f %9.3f %9.1f  %s' % (1000 * self_t / used, 1000 * total_t / used, calls / used, sigs.get(sid, '?')))


if __name__ == '__main__':
    main()
