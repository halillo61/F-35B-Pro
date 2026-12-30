#!/usr/bin/env python3
"""Traces the F-35B from above (Models/F-35B.ac) for the STORES section of the PCD.

Prints one Nasal list of [x, y, x, y, ...] per part, right half only, in decimetres:
x = right of the centre line, y = aft of the nose. The PCD mirrors them.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

AC = Path(__file__).resolve().parent.parent / "Models/F-35B.ac"
PX = 80                      # pixels per metre while tracing
LENGTH, HALF = 16.5, 5.7
PARTS = {                    # name: (objects, tolerance in m)
    "body": (["fuselage", "flaperonL", "flaperonR", "spoilerL", "spoilerR"], 0.035),
    "stab": (["elevators"], 0.03),
    "fin": (["tail", "rudderL", "rudderR"], 0.03),
    "canopy": (["canopy", "arch"], 0.02),
    "fan": (["door fan"], 0.03),
    "flap": (["flaperonL"], 0.04),
}


def objects():
    out, name, verts = {}, None, []
    lines = iter(AC.read_text(errors="replace").splitlines())
    for ln in lines:
        w = ln.split()
        if not w:
            continue
        if w[0] == "OBJECT":
            loc = np.zeros(3)
        elif w[0] == "name":
            name = ln[5:].strip().strip('"')
        elif w[0] == "loc":
            loc = np.array(list(map(float, w[1:4])))
        elif w[0] == "numvert":
            verts = [np.array(list(map(float, next(lines).split()[:3]))) + loc for _ in range(int(w[1]))]
        elif w[0] == "refs":
            idx = [int(next(lines).split()[0]) for _ in range(int(w[1]))]
            out.setdefault(name, []).append([verts[i] for i in idx])
    return out


def outline(mask):
    """Moore boundary walk round the first region found from the nose."""
    ys, xs = np.nonzero(mask)
    start = (ys[0], xs[0])
    nb = [(0, -1), (-1, -1), (-1, 0), (-1, 1), (0, 1), (1, 1), (1, 0), (1, -1)]
    path, cur, d = [start], start, 0
    while True:
        for k in range(8):
            e = (d + k) % 8
            q = (cur[0] + nb[e][0], cur[1] + nb[e][1])
            if 0 <= q[0] < mask.shape[0] and 0 <= q[1] < mask.shape[1] and mask[q]:
                cur, d = q, (e + 5) % 8
                break
        if cur == start:
            return np.array(path, float)
        path.append(cur)


def simplify(p, tol):
    if len(p) < 3:
        return p
    a, b = p[0], p[-1]
    n = np.hypot(*(b - a))
    r = p - a
    dist = np.abs(r[:, 0] * (b - a)[1] - r[:, 1] * (b - a)[0]) / n if n > 0 else np.hypot(r[:, 0], r[:, 1])
    i = int(dist.argmax())
    if dist[i] <= tol:
        return np.array([a, b])
    return np.vstack([simplify(p[: i + 1], tol)[:-1], simplify(p[i:], tol)])


def main():
    objs = objects()
    NOSE = min(v[0] for poly in objs["fuselage"] for v in poly)
    for part, (names, tol) in PARTS.items():
        img = Image.new("1", (int(HALF * PX) + 2, int(LENGTH * PX) + 2))
        drw = ImageDraw.Draw(img)
        for n in names:
            for poly in objs[n]:
                pts = [(abs(v[2]) * PX + 1 if part != "flap" else v[2] * PX + 1, (v[0] - NOSE) * PX + 1) for v in poly]
                if min(v[2] for v in poly) < -0.01 < 0.01 < max(v[2] for v in poly):
                    pts = [(max(v[2], 0) * PX + 1, (v[0] - NOSE) * PX + 1) for v in poly]
                if len(pts) > 2:
                    drw.polygon(pts, fill=1, outline=1)
        mask = np.array(img)
        if part != "flap" and mask[:, 1].any():      # close the openings on the centre line
            rows = np.nonzero(mask[:, 1])[0]
            mask[rows[0]:rows[-1] + 1, 1] = True
        p = simplify(outline(mask), tol * PX)
        print(f'{part}: [' + ", ".join(f"{(x - 1) / PX * 10:.1f},{(y - 1) / PX * 10:.1f}" for y, x in p) + "],")


if __name__ == "__main__":
    sys.exit(main())
