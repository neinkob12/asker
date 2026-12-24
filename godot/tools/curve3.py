"""Weiche Kurve durch Punkte (Catmull-Rom), ohne Blender."""
import numpy as np


def smooth3(pts, n=4):
    q = np.asarray(pts, float)
    e = np.concatenate([2 * q[:1] - q[1:2], q, 2 * q[-1:] - q[-2:-1]])
    out = []
    for i in range(len(q) - 1):
        a, b, c, d = e[i:i + 4]
        for k in range(n):
            t = k / n
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return np.array(out + [q[-1]])
