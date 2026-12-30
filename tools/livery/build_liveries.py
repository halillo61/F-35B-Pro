#!/usr/bin/env python3
"""Paints the F-35B liveries.

Every texel knows its place on the aircraft (bake.py), so panel seams, bands and markings are laid out in metres on the
aircraft and run across all parts of the texture without a break.
Usage: build_liveries.py [--size 4096] [--only NAME] [--out DIR]"""
import argparse
import os
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import distance_transform_edt, gaussian_filter, label, map_coordinates
from scipy.spatial import cKDTree
import bake
import marks

LIV = os.path.join(bake.ROOT, "Models", "Liveries")
GLASS = os.path.join(bake.ROOT, "Models", "Effects", "HaveGlass")
R = 300                                 # pattern pictures: pixels per metre
MOVING = ("door", "flaperon", "spoiler", "rudder", "thruster")
WHITE = ("door fan", "door topL", "door topR")

# Seams in metres, x aft. Letter t: saw-tooth, s: straight
TOP = [                                  # (x, |y|), upper and lower side
    ("t", [(-6.35, 0), (-6.35, 1.2)]), ("t", [(-1.62, 0), (-1.62, 2.2)]), ("t", [(.42, 0), (.42, 2.3)]),
    ("t", [(1.75, 0), (1.75, .95)]), ("t", [(3.05, 0), (3.05, 1.7)]), ("t", [(4.45, 0), (4.45, 1.55)]),
    ("s", [(-1.62, .80), (.42, .80), (1.75, .95), (3.05, .95), (5.3, .72)]),
    ("s", [(-1.0, 1.62), (.42, 1.72), (3.05, 1.70), (4.6, 1.60)]),
    ("s", [(1.35, 1.72), (2.95, 4.05), (3.42, 4.05)]),                    # parallel to the leading edge
    ("s", [(3.05, 1.70), (2.69, 3.67)]), ("s", [(.80, 2.62), (2.88, 2.62)]), ("s", [(1.55, 3.67), (2.69, 3.67)]),
    ("s", [(2.25, 4.70), (3.75, 4.70)]),
    ("s", [(1.45, 2.02), (1.85, 2.02), (2.0, 2.22), (1.85, 2.42), (1.45, 2.42), (1.3, 2.22), (1.45, 2.02)]),
    ("s", [(2.2, 3.0), (2.5, 3.0), (2.62, 3.16), (2.5, 3.32), (2.2, 3.32), (2.08, 3.16), (2.2, 3.0)]),
    ("s", [(-.75, 1.0), (-.25, 1.0), (-.1, 1.2), (-.25, 1.4), (-.75, 1.4), (-.9, 1.2), (-.75, 1.0)]),
    ("s", [(3.5, 1.08), (4.0, 1.08), (4.12, 1.25), (4.0, 1.42), (3.5, 1.42), (3.38, 1.25), (3.5, 1.08)]),
    ("s", [(2.1, .2), (2.7, .2), (2.85, .4), (2.7, .6), (2.1, .6), (1.95, .4), (2.1, .2)]),
    ("s", [(-1.62, 0), (-1.24, 0)]), ("s", [(.17, 0), (5.3, 0)]),
]
SIDE = [                                 # (x, z)
    ("t", [(-6.35, -.6), (-6.35, .9)]), ("t", [(-3.72, -.9), (-3.72, .72)]), ("s", [(-6.35, .10), (-5.1, .16), (-3.72, .22), (-2.3, .30)]),
    ("s", [(-5.62, -.10), (-5.30, -.10), (-5.18, .02), (-5.30, .13)]),
    ("t", [(-.62, -.9), (-.62, .42)]), ("t", [(1.42, -.9), (1.42, -.40)]),
    ("s", [(-2.1, -.34), (-.62, -.38), (.0, -.42)]), ("s", [(-1.9, .42), (-.62, .42), (.6, .40)]),
    ("s", [(2.45, -.22), (2.80, -.22), (2.90, -.12), (2.80, -.02), (2.45, -.02), (2.35, -.12), (2.45, -.22)]),
    ("t", [(3.05, -.9), (3.05, .3)]), ("s", [(2.3, -.30), (3.6, -.28), (5.4, -.10)]),
    ("s", [(-4.9, -.22), (-4.45, -.22), (-4.35, -.12), (-4.45, -.02), (-4.9, -.02), (-5.0, -.12), (-4.9, -.22)]),
]
FIN = [("s", [(4.45, .95), (6, .95)]), ("s", [(4.98, .95), (5.70, 2.45)]), ("s", [(5.25, 2.45), (6.5, 2.45)])]
STAB = [("s", [(6.40, 1.85), (7.15, 1.85), (7.02, 3.05), (6.92, 3.05), (6.40, 1.85)]), ("s", [(5.0, 1.45), (8.0, 1.45)])]


def tooth(points, pitch=.34, depth=.115):
    out = []
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        n = np.hypot(x1 - x0, y1 - y0)
        k = max(1, int(round(n / pitch)))
        nx, ny = -(y1 - y0) / n, (x1 - x0) / n
        for i in range(2 * k):
            f, s = i / (2 * k), depth * (i % 2)
            out.append((x0 + f * (x1 - x0) + s * nx, y0 + f * (y1 - y0) + s * ny))
    return out + [points[-1]]


class Pattern:
    """Distance to the nearest seam and a number for every panel, over a rectangle in metres."""

    def __init__(self, seams, x0, x1, y0, y1):
        self.o, w, h = (x0, y0), int((x1 - x0) * R), int((y1 - y0) * R)
        im = Image.new("L", (w, h), 255)
        d = ImageDraw.Draw(im)
        for kind, p in seams:
            d.line([((x - x0) * R, (y - y0) * R) for x, y in (tooth(p) if kind == "t" else p)], fill=0, width=2)
        a = np.array(im)
        self.dist = np.minimum(distance_transform_edt(a) / R, .5).astype(np.float32)
        self.panel = label(a > 0)[0]

    def at(self, u, v):
        c = np.stack([(v - self.o[1]) * R, (u - self.o[0]) * R])
        d = map_coordinates(self.dist, c, order=1, mode="nearest")
        i = np.clip(c.round().astype(int), 0, np.array(self.panel.shape)[:, None] - 1)
        return d, self.panel[i[0], i[1]]


def noise(p, cell, seed, stretch=(1, 1, 1)):
    """Smooth noise in space, about -1..1."""
    g = np.random.RandomState(seed).uniform(-1, 1, (64, 64, 64)).astype(np.float32)
    q = [(p[:, i] / (cell * stretch[i]) + 20) for i in range(3)]
    return map_coordinates(g, q, order=1, mode="wrap")


def step(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Skin:
    def __init__(self, size):
        self.size = size
        pos, nrm, obj, self.names, _ = bake.bake(size)
        self.mask = obj >= 0
        self.p, self.n, self.o = pos[self.mask], nrm[self.mask], obj[self.mask]
        x, y, z = self.p.T
        ay = abs(y)
        self.is_ = lambda *s: np.isin(self.o, [i for i, n in enumerate(self.names) if n.startswith(s)])
        self.fin = self.is_("tail", "rudder")
        self.stab = self.is_("elevators") & (ay > .95)
        self.inside = self.is_("box", "case", "intake", "fuel intake", "fuel lever", "fuel box")
        nz = self.n[:, 2]
        body = ~self.fin & ~self.stab & ~self.inside
        self.flat = body & ((abs(nz) > .60) | (nz > .12) & (z > .42))       # the back, down to the shoulder line
        self.side = body & ~self.flat
        self.wing = body & (ay > 1.9) & (z > .1)
        # Seams
        self.d, self.panel = np.full(len(x), .5, np.float32), np.zeros(len(x), int)
        for k, (sel, seams, u, v, box) in enumerate((
                (self.flat, TOP, x, ay, (-8, 8.2, 0, 5.6)), (self.side, SIDE, x, z, (-8, 8.2, -1, 1.8)),
                (self.fin, FIN, x, z, (3, 7, .3, 3)), (self.stab, STAB, x, ay, (5, 8.2, .5, 3.8)))):
            d, i = Pattern(seams, *box).at(u[sel], v[sel])
            self.d[sel], self.panel[sel] = d, i + 100 * (k + 1)
        self.panel[self.flat & (nz < 0)] += 1000
        self.d[self.is_(*MOVING)] = .5
        self.gaps()
        self.edges()

    def gaps(self):
        """Distance to the outline of doors and control surfaces, on the part itself and on the skin around it."""
        q = []
        tris = bake.read(os.path.join(bake.ROOT, "Models", "F-35B.ac"))
        for name in {t[0] for t in tris if t[0].startswith(MOVING)}:
            count = {}
            for t in tris:
                if t[0] == name:
                    k = [tuple(np.round(c, 4)) for c in t[1]]
                    out = np.cross(t[1][1] - t[1][0], t[1][2] - t[1][0])
                    c = t[1].mean(0)
                    if name.startswith("door") and out @ np.array([0, c[1], c[2] - .3 if name not in WHITE else 1]) < 0:
                        continue        # inner face of a door
                    for a, b in ((0, 1), (1, 2), (2, 0)):
                        if k[a] != k[b]:
                            count.setdefault(tuple(sorted((k[a], k[b]))), []).append(1)
            for (a, b), c in count.items():
                if len(c) == 1:
                    a, b = np.array(a), np.array(b)
                    n = max(2, int(np.linalg.norm(b - a) / .008))
                    q.append(a + np.linspace(0, 1, n)[:, None] * (b - a))
        d, _ = cKDTree(np.concatenate(q)).query(self.p, distance_upper_bound=.12, workers=4)
        self.gap = np.minimum(d, .12).astype(np.float32)
        self.gap[self.inside] = .12

    def edges(self):
        """Distance to the outline of wing, tailplane and fin, measured along the chord and at the tip."""
        self.edge = np.full(len(self.p), 1.0, np.float32)
        x, y, z = self.p.T
        for sel, s in ((self.wing & (abs(y) > 2.45), abs(y)), (self.stab & (abs(y) > 1.75), abs(y)), (self.fin & (z > .7), z)):
            b = np.round(s[sel] / .02).astype(int)
            lo, hi = np.full(b.max() + 1, 99.), np.full(b.max() + 1, -99.)
            np.minimum.at(lo, b, x[sel])
            np.maximum.at(hi, b, x[sel])
            self.edge[sel] = np.minimum.reduce([(x[sel] - lo[b]) * .82, (hi[b] - x[sel]) * .97, s[sel].max() - s[sel]])

    def view(self, name):
        """Selection, horizontal and vertical coordinate as seen from outside; up is up, or forward on the wings."""
        x, y, z = self.p.T
        n = self.n
        body = ~self.fin & ~self.stab & ~self.inside
        return {"L": (body & (y < 0) & (n[:, 1] < -.25), x, z), "R": (body & (y > 0) & (n[:, 1] > .25), -x, z),
                "T": (body & (n[:, 2] > .3), y, -x), "B": (body & (n[:, 2] < -.3), -y, -x),
                "FLo": (self.fin & (y < 0) & (n[:, 1] < 0), x, z), "FLi": (self.fin & (y < 0) & (n[:, 1] > 0), -x, z),
                "FRo": (self.fin & (y > 0) & (n[:, 1] > 0), -x, z), "FRi": (self.fin & (y > 0) & (n[:, 1] < 0), x, z)}[name]

    def decal(self, c, view, mask, centre, width, colour, alpha=1.0, turn=0.0, lean=0.0):
        """Lays a mask on the skin. centre and width in metres; lean moves the top sideways per metre of height."""
        sel, u, v = self.view(view)
        a = np.asarray(mask, np.float32) / 255
        h = width * a.shape[0] / a.shape[1]
        r = np.hypot(width, h) * (.6 + abs(lean))
        i = np.flatnonzero(sel & (abs(u - centre[0]) < r) & (abs(v - centre[1]) < r))
        if not len(i):
            print("nothing under decal", view, centre)
            return
        du, dv = u[i] - centre[0], v[i] - centre[1]
        t = np.radians(turn)
        du, dv = du * np.cos(t) + dv * np.sin(t), dv * np.cos(t) - du * np.sin(t)
        du = du - lean * dv
        # Blur to the size of a texel, otherwise small letters break up
        k = a.shape[1] / width * (15.0 / self.size) * .9
        a = gaussian_filter(a, k * .55) if k > 1 else a
        m = map_coordinates(a, [(.5 - dv / h) * a.shape[0] - .5, (du / width + .5) * a.shape[1] - .5], order=1, mode="constant")
        m = (m * alpha)[:, None]
        c[i] = c[i] * (1 - m) + np.asarray(colour, np.float32) * m

    def both(self, c, view, mask, centre, width, colour, **k):
        """The same on both sides; centre is given for the left side (x aft, up)."""
        for s in ("L", "R") if view == "S" else ("FLo", "FRo"):
            q = (centre[0] if s in ("L", "FLo") else -centre[0], centre[1])
            kk = dict(k)
            if s in ("R", "FRo"):
                kk["lean"], kk["turn"] = -k.get("lean", 0), -k.get("turn", 0)
            self.decal(c, s, mask, q, width, colour, **kk)


def base(s, tone, edge, seed, worn, seam=1.0, panels=.012):
    """Paint without markings. worn 0..1."""
    x, y, z = s.p.T
    c = np.tile(np.asarray(tone, np.float32), (len(x), 1))
    f = 1 + .020 * noise(s.p, 1.1, seed) + .012 * noise(s.p, .25, seed + 1)
    tint = np.random.RandomState(seed + 2).uniform(-1, 1, 4000)[s.panel % 4000]
    f += panels * tint
    # Edge treatment of wings and tails, nose tip
    band = 1 - step(.150, .162, s.edge)
    c = c * (1 - band[:, None]) + np.asarray(edge, np.float32) * band[:, None]
    f *= 1 - .18 * np.exp(-((s.edge - .156) / .007) ** 2)
    radome = (x < -6.35) & ~s.inside
    c[radome] = c[radome] * .93 + np.array([4.0, 4.5, 5.5])
    # Filled seams: a band of coating with a fine line in it
    f *= 1 + seam * (.050 * (1 - step(.030, .040, s.d)) - .10 * np.exp(-((s.d - .036) / .006) ** 2) - .13 * np.exp(-(s.d / .006) ** 2))
    # Doors and control surfaces: a real gap
    f *= 1 + seam * (.055 * (1 - step(.034, .044, s.gap)) - .09 * np.exp(-((s.gap - .040) / .006) ** 2))
    f *= 1 - .62 * np.exp(-(s.gap / .0075) ** 2)
    # Grime: streaks with the airflow, darker belly, soot around the nozzle
    streak = noise(s.p, .06, seed + 5, (14, 1, 1)) * .6 + noise(s.p, .16, seed + 6, (9, 1, 1)) * .4
    f *= 1 + (.018 + .05 * worn) * streak
    low = step(-.1, .7, -z)
    f *= 1 - (.04 + .10 * worn) * low * (.6 + .4 * noise(s.p, .5, seed + 7))
    soot = step(3.2, 5.6, x) * np.exp(-(np.hypot(y, z) / 1.0) ** 2) * ~s.fin
    f *= 1 - (.12 + .16 * worn) * soot
    return c * f[:, None]


def touch_up(s, c, seed, count, strength):
    """Rectangular repair patches with stepped edges, as sprayed over a taped mask."""
    rs = np.random.RandomState(seed)
    x, y, z = s.p.T
    body = ~s.inside
    for _ in range(count):
        q = s.p[rs.randint(len(x))]
        w, h, g = rs.uniform(.10, .55), rs.uniform(.07, .26), rs.uniform(-1, 1) * strength
        i = np.flatnonzero(body & (abs(x - q[0]) < w) & (abs(y - q[1]) < .7) & (abs(z - q[2]) < .7))
        if not len(i):
            continue
        r = np.linalg.norm(s.p[i, 1:] - q[1:], axis=1) * np.sign(s.p[i, 1] - q[1] + .3 * (z[i] - q[2]))
        st, sk = .045, rs.uniform(-.5, .5)
        qx, qr = np.round((x[i] - q[0] + sk * r) / st) * st, np.round(r / st) * st
        j = i[(abs(qx) < w) & (abs(qr) < h) & (abs(qx) / w + abs(qr) / h < 1.55)]
        c[j] *= 1 + g
    return c


def walkway(s, c, g=.90):
    """Dark walk area on the wing root and behind the canopy."""
    x, y, z = s.p.T
    m = s.flat & (s.n[:, 2] > .6) & (abs(y) > .98) & (abs(y) < 1.66) & (x > .50) & (x < 2.95)
    c[m] *= g * (1 + .03 * noise(s.p[m], .05, 9))[:, None]
    return c


def white_doors(s, c):
    """The inner faces of the lift fan and auxiliary intake doors are white."""
    m = s.is_(*WHITE) & (s.n[:, 2] < 0)
    c[m] = np.array([196, 198, 196]) * (1 + .03 * noise(s.p[m], .2, 4))[:, None]
    return c


def warnings(s, c, k):
    """Small stencils every aircraft carries."""
    t = marks.text
    s.both(c, "S", marks.seat(), (-4.40, .47), .17, k)
    s.both(c, "S", marks.rescue(), (-3.98, .30), .42, k, alpha=.9)
    s.both(c, "S", marks.lines(["EMERGENCY ENTRY", "CONTROL ON", "OTHER SIDE"]), (-4.02, .17), .34, k, alpha=.8)
    s.both(c, "S", marks.lines(["WARNING - THIS AIRCRAFT CONTAINS", "A CARTRIDGE ACTUATED SEAT"]), (-5.02, .37), .55, k, alpha=.8)
    s.both(c, "S", t("DANGER-FAN INTAKE-DANGER"), (-2.95, .88), 1.05, k, alpha=.85, turn=0)
    for y in (-1, 1):
        s.decal(c, "T", t("DANGER-JET INTAKE"), (y * .33, .82), .46, k, alpha=.85)
    s.both(c, "S", t("NO STEP"), (-1.35, .58), .24, k, alpha=.7)
    s.both(c, "S", t("GROUND HERE"), (-3.35, -.18), .26, k, alpha=.8)
    s.both(c, "S", t("DANGER EXHAUST"), (3.25, -.10), .42, k, alpha=.8)
    for y, x in ((2.15, 4.1), (3.4, 3.05), (4.4, 3.2), (2.5, 1.25)):
        for q in (-1, 1):
            s.decal(c, "T", t("NO STEP"), (q * y, -x), .20, k, alpha=.65)
    # Formation strips
    for x in (-.80, -.44):
        s.both(c, "S", Image.new("L", (260, 24), 255), (x, .335), .26, np.minimum(np.array(k) * 1.12, 255), alpha=.85)


def usmc(s, c, k, unit, code, modex, serial, dark):
    t = marks.text
    s.both(c, "S", marks.star(), (-4.72, .06), .78, k)
    s.both(c, "S", t(modex), (-5.62, .24), .27, k)
    s.both(c, "S", marks.intake_v(), (-1.70, .02), .86, k)
    s.both(c, "S", t(unit), (-.62, .02), .92 if len(unit) < 9 else 1.02, k)
    s.both(c, "S", t("MARINES"), (4.55, .14), .62, k)
    s.decal(c, "T", marks.star(), (-3.62, -2.62), 1.15, k)
    s.decal(c, "T", t("MARINES"), (3.55, -2.72), 1.25, k)
    s.decal(c, "B", marks.star(), (-3.55, -2.45), 1.0, k)
    s.decal(c, "B", t("MARINES"), (3.55, -2.45), 1.05, k)
    s.both(c, "F", t(code), (5.52, 2.22), .44, k, lean=.42)
    s.both(c, "F", marks.lines(["F-35B", serial]), (5.30, 1.12), .36, k, alpha=.9)
    s.both(c, "F", t(modex), (5.98, 2.68), .15, k, lean=.42)
    warnings(s, c, k)


def vmfa121(s):
    c = base(s, (88, 92, 95), (97, 100, 101), 11, .15)
    c = touch_up(s, c, 5, 40, .035)
    k = (150, 155, 158)
    usmc(s, c, k, "VMFA-121", "VK", "05", "168717", 0)
    h = marks.knight()
    s.both(c, "F", h, (5.18, 1.62), .52, k)
    return c


def vmfat501(s):
    c = walkway(s, base(s, (111, 111, 106), (124, 123, 117), 23, .85, 1.25, .03), .95)
    c = touch_up(s, c, 77, 330, .115)
    x, y, z = s.p.T
    # Fluid runs behind the lower doors
    m = ~s.inside & ~s.fin & (s.n[:, 2] < .1)
    r = np.maximum(noise(s.p[m], .05, 61, (30, 1, 1)) - .45, 0) * step(-1.5, 3, x[m])
    c[m] *= (1 - .55 * r)[:, None]
    k = (164, 165, 160)
    usmc(s, c, k, "VMFAT-501", "VM", "38", "168059", 0)
    s.both(c, "F", marks.flash(), (5.30, 1.62), .42, k)
    return c


def raf617(s):
    c = base(s, (101, 107, 112), (111, 116, 119), 37, .25)
    c = touch_up(s, c, 9, 60, .04)
    t, k = marks.text, (152, 159, 165)
    blue, pink = (112, 128, 150), (156, 128, 129)

    def roundel(v, at, d):
        f = s.both if v == "S" else s.decal
        f(c, v, marks.disc(), at, d, blue)
        f(c, v, marks.disc(), at, d * .42, pink)
    roundel("S", (-4.72, .06), .42)
    for v in "TB":
        roundel(v, (-3.62, -2.62), .80)
        roundel(v, (3.62, -2.62), .80)
    s.both(c, "S", marks.intake_v(), (-1.70, .02), .86, k)
    s.both(c, "S", t("016"), (-5.62, .24), .32, k)
    s.both(c, "S", t("ZM148"), (4.45, .14), .52, k)
    s.both(c, "S", t("617 SQN"), (-.62, .02), .78, k)
    # Fin flash, squadron flash
    s.both(c, "F", Image.new("L", (100, 240), 255), (4.98, 1.22), .14, pink)
    s.both(c, "F", Image.new("L", (100, 240), 255), (5.12, 1.22), .14, blue)
    s.both(c, "F", marks.flash(), (5.42, 1.86), .62, pink)
    s.both(c, "F", t("617"), (5.88, 2.55), .30, k, lean=.42)
    warnings(s, c, k)
    return c


def primer(s):
    """Out of the factory, before the topcoat."""
    c = base(s, (146, 146, 98), (172, 170, 158), 51, .05, 1.3, .035)
    x, y, z = s.p.T
    rs = np.random.RandomState(8)
    tone = np.array([(146, 146, 98), (128, 138, 94), (160, 154, 112), (120, 128, 104)], np.float32)[rs.choice(4, 4000, p=[.55, .2, .15, .1])[s.panel % 4000]]
    m = s.edge > .156
    c[m] *= tone[m] / np.array([146, 146, 98], np.float32)
    grey = np.array([118, 122, 122], np.float32)
    f = (c.mean(1) / 130)[:, None]
    for m, q in (((x < -6.35) & ~s.inside, (92, 94, 92)), (s.is_("spoiler", "flaperon", "rudder"), (166, 164, 150)), (s.is_("door") & (s.gap < .12), (150, 152, 120)),
                 (s.d < .036, (178, 176, 160)), (s.is_("door") & (s.gap < .040), (186, 184, 170))):
        c[m] = np.array(q, np.float32) * f[m] ** .7
    k = (60, 62, 56)
    s.both(c, "S", marks.text("BF-01"), (-4.75, .06), .60, k)
    s.both(c, "F", marks.text("BF-01"), (5.42, 2.0), .50, k, lean=.42)
    warnings(s, c, k)
    return c


LIVERIES = {                                # in the order of the menu; file: painter, title, reflection-correction, fresnel, factor, noise
    "USMC_VMFA-121": (vmfa121, "USMC VMFA-121 Green Knights", -.12, .07, .05, .25),
    "USMC_VMFAT-501": (vmfat501, "USMC VMFAT-501 Warlords (weathered)", -.16, .04, .03, .30),
    "RAF_617_Squadron": (raf617, "RAF 617 Squadron", -.12, .07, .05, .25),
    "Factory_Primer": (primer, "Factory primer", -.18, .02, .02, .30),
}
XML = """<?xml version="1.0"?>
<PropertyList>
  <sim>
    <model>
      <livery>
        <name type="string">%s</name>
        <index type="int">%d</index>
        <test-boom type="bool">%s</test-boom>
        <texture type="string">Liveries/%s.png</texture>
        <reflection-correction type="float">%.2f</reflection-correction>
        <reflection-fresnel type="float">%.2f</reflection-fresnel>
        <reflection-fresnel-factor type="float">%.2f</reflection-fresnel-factor>
        <reflection-noise type="float">%.2f</reflection-noise>
      </livery>
      <pylons type="bool">false</pylons>
    </model>
  </sim>
</PropertyList>
"""


def relief(s, out):
    """Normal map: the coating strips stand a little proud of the skin, doors have a groove around them. Alpha: specular mask."""
    h = np.zeros((s.size, s.size), np.float32)
    v = .9 * (1 - step(.028, .042, s.d)) - .5 * np.exp(-(s.d / .006) ** 2)
    v = np.maximum(v, .9 * (1 - step(.032, .046, s.gap))) - 2.2 * np.exp(-(s.gap / .008) ** 2)
    v[s.inside] = 0
    h[s.mask] = v + .10 * noise(s.p, .035, 90) + .25 * noise(s.p, .22, 91)
    near = distance_transform_edt(~s.mask, return_distances=False, return_indices=True)
    h = h[near[0], near[1]] * (s.size / 2048)
    gy, gx = np.gradient(gaussian_filter(h, .6))
    n = np.stack([-gx * .42, gy * .42, np.ones_like(h)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    a = np.clip(223 + 10 * np.clip(h, -3, 1), 0, 255)
    im = np.dstack([(n * .5 + .5) * 255, a]).round().astype(np.uint8)
    Image.fromarray(im, "RGBA").save(os.path.join(out, "normalmap.png"), optimize=True)


def main():
    a = argparse.ArgumentParser()
    a.add_argument("--size", type=int, default=4096)
    a.add_argument("--only")
    a.add_argument("--out", default=LIV)
    a.add_argument("--relief", action="store_true", help="only the normal map, 2048 is enough")
    a = a.parse_args()
    s = Skin(a.size)
    if a.relief:
        return relief(s, GLASS if a.out == LIV else a.out)
    # Bleed the colours over the island borders, so that distant views do not pick up the background
    near = distance_transform_edt(~s.mask, return_distances=False, return_indices=True)
    for index, (name, (paint, title, *refl)) in enumerate(LIVERIES.items(), 1):
        if a.only and a.only not in name:
            continue
        c = white_doors(s, paint(s))
        # Parts that no livery changes: they always show the texture of the first one
        c[s.inside] = np.array([57, 58, 61]) * (1 + .03 * noise(s.p[s.inside], .3, 2))[:, None]
        im = np.zeros((a.size, a.size, 3), np.uint8)
        im[s.mask] = np.clip(c, 0, 255)
        im = im[near[0], near[1]]
        Image.fromarray(im).save(os.path.join(a.out, name + ".png"), optimize=True)
        open(os.path.join(a.out, name + ".xml"), "w").write(XML % (title, index, "true" if name == "Factory_Primer" else "false", name, *refl))
        print(name, os.path.getsize(os.path.join(a.out, name + ".png")) // 1024, "kB", flush=True)
    return s


if __name__ == "__main__":
    main()
