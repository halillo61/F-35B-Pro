#!/usr/bin/env python3
"""Builds the lift fan and the inside of the bays and doors.

Run from anywhere: python3 tools/airframe/build_bays.py
The linings, frames and ribs are measured on Models/F-35B.ac by casting rays, and the doors move with
the animations of Models/F-35B.xml, so run it again after changing a door or a bay there.
Model axes: x aft, y right, z up (metres).
"""
import math, os, re, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "engine"))
import build_engine as eng
from build_engine import Part, rot, unit

MODELS = os.path.join(HERE, "..", "..", "Models")
OUT = os.path.join(MODELS, "Airframe")
TEX = "bay-lining.png"
MATS = [
    ("white", (0.86, 0.86, 0.84), 0.95, 0.0, 0.15, 20),
    ("grey", (0.47, 0.49, 0.51), 0.50, 0.0, 0.15, 20),
    ("steel", (0.60, 0.60, 0.61), 0.55, 0.0, 0.50, 48),
    ("blade", (0.36, 0.37, 0.39), 0.50, 0.0, 0.60, 64),
    ("dark", (0.10, 0.10, 0.11), 0.30, 0.0, 0.10, 12),
    ("cable", (0.50, 0.12, 0.08), 0.45, 0.0, 0.10, 16),
    ("line", (0.66, 0.66, 0.67), 0.50, 0.0, 0.45, 60),
]


# ---------------------------------------------------------------- measuring the airframe
def read_ac(path):
    """[(name, vertices, triangles)] in model axes."""
    L, out, i = open(path, errors="replace").read().split("\n"), [], 0
    name, loc = "", np.zeros(3)
    while i < len(L):
        w = L[i].split()
        if w[:1] == ["OBJECT"]:
            name, loc = "", np.zeros(3)
        elif w[:1] == ["name"]:
            name = L[i][5:].strip().strip('"')
        elif w[:1] == ["loc"]:
            loc = np.array([float(a) for a in w[1:4]])
        elif w[:1] == ["numvert"]:
            n = int(w[1])
            v = np.array([[float(a) for a in q.split()[:3]] for q in L[i + 1:i + 1 + n]]).reshape(-1, 3) + loc
            v = np.c_[v[:, 0], -v[:, 2], v[:, 1]]
            tri, i = [], i + n
            out.append((name, v, tri))
        elif w[:1] == ["refs"]:
            n = int(w[1])
            f = [int(q.split()[0]) for q in L[i + 1:i + 1 + n]]
            tri += [(f[0], f[k], f[k + 1]) for k in range(1, n - 1)]
            i += n
        i += 1
    return [(n, v, np.array(t).reshape(-1, 3).astype(int)) for n, v, t in out]


def split(v, tri):
    """Separate a mesh into its connected pieces."""
    par = list(range(len(v)))

    def find(a):
        while par[a] != a:
            par[a] = par[par[a]]
            a = par[a]
        return a
    seen = {}
    for i, p in enumerate(np.round(v, 3)):
        k = tuple(p)
        if k in seen:
            par[find(i)] = find(seen[k])
        seen.setdefault(k, i)
    for a, b, c in tri:
        par[find(b)] = find(a)
        par[find(c)] = find(a)
    groups = {}
    for t in tri:
        groups.setdefault(find(t[0]), []).append(t)
    return [(v, np.array(t)) for t in groups.values()]


def cast(mesh, o, d):
    """Distance from o along d to the mesh for every ray, inf without a hit."""
    v, t = mesh
    o, d = np.atleast_2d(o).astype(float), np.atleast_2d(d).astype(float)
    o, d = np.broadcast_arrays(o, d)
    a, e1, e2 = v[t[:, 0]], v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]
    p = np.cross(d[:, None], e2[None])
    det = (p * e1).sum(-1)
    inv = 1 / np.where(abs(det) < 1e-12, np.inf, det)
    s = o[:, None] - a[None]
    u = (s * p).sum(-1) * inv
    q = np.cross(s, e1[None])
    w = (d[:, None] * q).sum(-1) * inv
    r = (e2 * q).sum(-1) * inv
    ok = (abs(det) > 1e-12) & (u >= -1e-6) & (w >= -1e-6) & (u + w <= 1 + 1e-6) & (r > 1e-4)
    return np.where(ok, r, np.inf).min(1)


# ---------------------------------------------------------------- building blocks
def sheet(part, rows, facing, scale=0.8):
    """Skin over a grid of points, lit from the side of the point facing; None leaves a hole."""
    for a, b in zip(rows, rows[1:]):
        for i in range(len(a) - 1):
            q = [a[i], a[i + 1], b[i + 1], b[i]]
            if any(p is None for p in q) or max(np.linalg.norm(q[k] - q[k - 1]) for k in range(4)) > 0.35:
                continue
            n = np.cross(q[2] - q[0], q[3] - q[1])
            if n @ (facing - q[0]) < 0:
                q = q[::-1]
            n = np.abs(n)
            ax = [k for k in range(3) if k != int(np.argmax(n))]
            k = part.add(q)
            part.face([k, k + 1, k + 2, k + 3], [(p[ax[0]] / scale, p[ax[1]] / scale) for p in q])


def rib(part, pts, normals, along, width, height):
    """Bar with a rectangular section standing on a surface."""
    r = [[p - along * width / 2, p + along * width / 2, p + along * width / 2 + n * height, p - along * width / 2 + n * height]
         for p, n in zip(pts, normals)]
    if len(r) > 1:
        part.loft(r, v0=.02, v1=.05, us=(.02, .05))


class Door:
    """Inner face of a door: point(s, t) with s along the hinge side and t across, both 0..1."""

    def __init__(self, mesh, inside, inset=0.03):
        v = mesh[0]
        c = (v.min(0) + v.max(0)) / 2
        q = np.linalg.svd(v - v.mean(0), full_matrices=False)[2]
        self.u, w = q[0] * np.sign(q[0][0]), q[2]
        self.w = w * np.sign(w @ (np.asarray(inside) - c))
        self.v = np.cross(self.w, self.u)
        self.c, self.mesh = c, mesh
        a = (v - c) @ self.u
        self.a0, self.a1, self.inset = a.min() + inset, a.max() - inset, inset
        self.b = (v - c) @ self.v
        self.fine = np.linspace(self.b.min(), self.b.max(), 90)
        self.len, self.wide = a.max() - a.min(), np.ptp(self.b)

    def station(self, a, count):
        """count points across the door at length a, on its inner surface."""
        o = self.c + self.u * a + self.v * self.fine[:, None] + self.w * 1.0
        hit = np.isfinite(cast(self.mesh, o, -self.w))
        if not hit.any():
            return None
        idx = np.flatnonzero(hit)
        run = max(np.split(idx, np.flatnonzero(np.diff(idx) > 1) + 1), key=len)
        lo, hi = self.fine[run[0]] + self.inset, self.fine[run[-1]] - self.inset
        if hi - lo < 0.04:
            return None
        t = np.linspace(lo, hi, count)
        o = self.c + self.u * a + self.v * t[:, None] + self.w * 1.0
        r = cast(self.mesh, o, -self.w)
        return None if not np.isfinite(r).all() else o - self.w * r[:, None]

    def dress(self, skin, ribs, extra=None, rng=None):
        n = max(6, int(self.len / .07))
        rows = [self.station(a, 9) for a in np.linspace(self.a0, self.a1, n)]
        rows = [r for r in rows if r is not None]
        lift = self.w * 0.004
        sheet(skin, [[p + lift for p in r] for r in rows], self.c + self.w * 3)
        for a in np.linspace(self.a0 + .06, self.a1 - .06, max(3, int(round(self.len / .27)))):
            r = self.station(a, 9)
            if r is not None:
                rib(ribs, r, [self.w] * 9, self.u, .022, .030)
        for t in ((.25, .75) if self.wide > .4 else (.5,)):
            line = [r[int(round(t * 8))] for r in rows]
            rib(ribs, line, [self.w] * len(line), self.v, .018, .020)
        if extra is not None and self.wide > .35:
            for t, r_ in ((3, .007), (4, .005)):
                extra.pipe([r[t] + self.w * .046 for r in rows[1:-1]], r_)


def bay(mesh, skin, ribs, pipes, cables, seed, step=.30, gap=.016):
    """Lining, frames and pipe runs on the walls of a bay."""
    used = mesh[0][np.unique(mesh[1])]
    lo, hi = used.min(0), used.max(0)
    c = (lo + hi) / 2
    ang = np.linspace(0, 2 * math.pi, 72, endpoint=False)
    d = np.c_[np.zeros(72), np.sin(ang), np.cos(ang)]

    def section(x, gap):
        r = cast(mesh, [x, c[1], c[2]], d)
        return [None if not np.isfinite(q) else np.array([x, c[1], c[2]]) + d[i] * (q - gap) for i, q in enumerate(r)]
    xs = np.linspace(lo[0] + .02, hi[0] - .02, max(4, int((hi[0] - lo[0]) / .12)))
    rows = [section(x, gap) for x in xs]
    sheet(skin, [r + r[:1] for r in rows], c)
    # End walls
    for sx in (-1, 1):
        gy, gz = np.linspace(lo[1] + .02, hi[1] - .02, 14), np.linspace(lo[2] + .02, hi[2] - .02, 10)
        wall = []
        for z in gz:
            o = np.c_[np.full(14, c[0]), gy, np.full(14, z)]
            r = cast(mesh, o, [sx, 0, 0])
            wall.append([p + np.array([sx, 0, 0]) * (q - .006) if abs(q - (hi[0] - lo[0]) / 2) < .12 else None for p, q in zip(o, r)])
        sheet(skin, wall, c)
    # Frames
    for x in np.arange(lo[0] + .12, hi[0] - .08, step):
        s, run = section(x, gap - .002), []
        for i in range(73):
            p = s[i % 72]
            if p is None or (run and np.linalg.norm(p - run[-1][0]) > .2) or i == 72:
                if len(run) > 3:
                    rib(ribs, [q for q, _ in run], [n for _, n in run], np.array([1.0, 0, 0]), .024, .026)
                run = []
            if p is not None:
                run.append((p, -d[i % 72]))
    # Pipes and cables along the bay
    rng = np.random.default_rng(seed)
    free = [i for i in range(72) if all(r[i] is not None for r in rows)]
    for k in range(min(7, len(free))):
        i = free[int(rng.integers(len(free)))]
        path = [r[i] - d[i] * (.024 + .004 * (k % 2)) for r in rows]
        if max(np.linalg.norm(a - b) for a, b in zip(path, path[1:])) < .2:
            (cables if k % 3 == 2 else pipes).pipe(path, .0055 if k % 3 == 2 else .008)


# ---------------------------------------------------------------- lift fan
FX = -2.972                                       # fan axis
FR = 0.543


def down(p):
    """Drawing frame of the fan (x = down from the top) to model axes."""
    p = np.asarray(p, float)
    return np.stack([FX + p[..., 2], p[..., 1], -p[..., 0]], -1)


def circle(z, r, count=48):
    t = np.linspace(0, 2 * math.pi, count, endpoint=False)
    return down(np.c_[np.full(count, -z), r * np.sin(t), r * np.cos(t)])


def blades(part, z, count, sense, r0, r1, chord, twist, camber=.012, phase=0.0):
    """Row of twisted, slightly curved blades; twist = angle from the fan axis at root and tip (deg)."""
    for q in range(count):
        t = 2 * math.pi * (q + phase) / count
        rad, tan = np.array([0, math.sin(t), math.cos(t)]), np.array([0, math.cos(t), -math.sin(t)])
        rows = []
        for k in np.linspace(0, 1, 5):
            a = math.radians(twist[0] + (twist[1] - twist[0]) * k)
            c = chord[0] + (chord[1] - chord[0]) * k
            along = np.array([math.cos(a), 0, 0]) + tan * sense * math.sin(a)
            side = np.array([-math.sin(a), 0, 0]) + tan * sense * math.cos(a)
            o = np.array([-z, 0, 0]) + rad * (r0 + (r1 - r0) * k) + tan * sense * .05 * k * k
            rows.append(down([o + along * c * e + side * camber * (1 - 4 * e * e) for e in (-.5, -.17, .17, .5)]))
        for a, b in zip(rows, rows[1:]):
            k = part.add(np.r_[a, b])
            for i in range(3):
                part.face([k + i, k + i + 1, k + 5 + i, k + 4 + i])


def fan():
    case = Part("FanCase", "grey", TEX, crease=30)
    case.loft([circle(z, r) for z, r in ((1.300, .600), (1.325, .585), (1.330, .568), (1.315, .552), (1.27, FR), (1.10, FR), (.60, FR), (.10, .535), (-.19, .530))],
              us=(0, 4), v0=0, v1=2)
    for z in (1.19, .93, .79, .53, .20):
        case.loft([circle(z + .010, FR), circle(z + .010, FR - .010), circle(z - .010, FR - .010), circle(z - .010, FR)])
    up = Part("FanRotorUpper", "blade", crease=40)
    up.loft([circle(z, r, 36) for z, r in ((1.262, .004), (1.258, .040), (1.240, .080), (1.205, .120), (1.155, .150), (1.10, .165), (.98, .172))])
    blades(up, 1.06, 28, 1, .160, FR - .006, (.105, .150), (28, 62))
    st = Part("FanStator", "steel", crease=40)
    st.loft([circle(.975, .170, 36), circle(.76, .176, 36)])
    blades(st, .860, 38, -1, .172, FR - .002, (.085, .095), (18, 26), .010)
    lo = Part("FanRotorLower", "blade", crease=40)
    lo.loft([circle(z, r, 36) for z, r in ((.755, .176), (.58, .176))])
    blades(lo, .665, 28, -1, .172, FR - .006, (.105, .140), (28, 60))
    hub = Part("FanHub", "steel", crease=40)
    hub.loft([circle(z, r, 36) for z, r in ((.575, .176), (.40, .170), (.24, .135), (.12, .080), (.05, .004))])
    blades(hub, .43, 9, 1, .150, FR - .002, (.16, .16), (0, 0), .0)
    # Vane box: five vanes across the exit
    frame = Part("VaneFrame", "steel", crease=30)
    for s in (-1, 1):
        frame.box([FX, s * .505, VZ], ([1, 0, 0], [0, 1, 0], [0, 0, 1]), (.52, .012, .085))
        frame.box([FX + s * .525, 0, VZ], ([1, 0, 0], [0, 1, 0], [0, 0, 1]), (.012, .51, .085))
    parts = [case, up, st, lo, hub, frame]
    for i, x in enumerate(VX):
        v = Part("FanVane%d" % (i + 1), "steel", crease=50)
        sec = [(.075, 0), (.045, .012), (-.02, .010), (-.080, .001), (-.080, -.001), (-.02, -.010), (.045, -.012)]
        v.loft([[np.array([x + b, y, VZ + a]) for a, b in sec] for y in (-.490, .490)])
        for y in (-.490, .490):
            k = v.add([np.array([x + b, y, VZ + a]) for a, b in sec])
            v.face(list(range(k, k + 7)))
        parts.append(v)
    return parts


VZ = -0.300
VX = [FX + d for d in (-.40, -.20, 0.0, .20, .40)]


# ---------------------------------------------------------------- doors and bays of the airframe
DOORS = {  # name: (colour, point inside the bay)
    "door fan": ("white", (-2.97, 0, .6)), "door fanL": ("grey", (-2.6, 0, .2)), "door fanR": ("grey", (-2.6, 0, .2)),
    "door topL": ("white", (-.55, 0, .6)), "door topR": ("white", (-.55, 0, .6)),
    "door engineL": ("grey", (4.6, 0, .3)), "door engineR": ("grey", (4.6, 0, .3)),
    "doorFL": ("white", (-4.7, 0, .2)), "doorFR": ("white", (-4.7, 0, .2)),
    "doorB1L": ("white", (.7, -1.5, .4)), "doorB1R": ("white", (.7, 1.5, .4)),
    "doorB2L": ("white", (1.6, -1.5, .4)), "doorB2R": ("white", (1.6, 1.5, .4)),
    "door bayLI": ("white", (0, -.9, 0)), "door bayRI": ("white", (0, .9, 0)),
    "door bayLO": ("white", (0, -.9, 0)), "door bayRO": ("white", (0, .9, 0)),
}


def seals(M):
    """Closes the engine bay: a wall from the bay to the skin around the nozzle and a firewall at the front."""
    p = Part("BaySeals", "dark", crease=60)
    ang = np.radians(np.arange(0, 360, 1.5))
    d = np.c_[np.zeros(240), np.sin(ang), np.cos(ang)]
    near = [(v, t) for q in ("fuselage", "door engineL", "door engineR") for n, v, t in M if n == q]    # skin first
    # At the sides the skin runs on into the tail booms: the wall ends behind the rim of the opening there
    for x, rim in ((5.44, .82), (5.54, .795)):
        o = np.array([x, 0, eng.Z0])
        r = np.minimum.reduce([cast(m, o, d) for m in near])
        r = np.where(np.isfinite(r), np.minimum(r - .004, rim), .64)
        r = np.minimum.reduce([np.roll(r, k) for k in (-1, 0, 1)])    # straight edges stay inside a curved skin
        p.loft([o + d * np.minimum(r, .634)[:, None], o + d * r[:, None]])
    # The firewall reaches the skin all round: past its edge the view went through the empty fuselage to the sky.
    # Its outer edge is ahead of the toothed front edge of the door opening (x 3.60 to 3.68).
    o, rim = np.array([3.665, 0, eng.Z0]), np.array([3.59, 0, eng.Z0])
    r = np.minimum(cast(near[0], rim, d) - .004, 1.85)
    r = np.minimum.reduce([np.roll(r, k) for k in (-1, 0, 1)])
    p.loft([o + d * .50, o + d * .66, rim + d * r[:, None]])
    return p


def hull(M):
    """Inner side of the skin around the engine bay: the airframe has no back faces, so an open door showed the sky.
    Every panel is turned over in place. It ends at the wing roots, further out the wings bend."""
    p = Part("BayHull", "dark", crease=1)
    p.single = True                               # drawn from the inside only, the skin itself covers the outside
    for n, v, t in M:
        if n not in ("fuselage", "box"):
            continue
        for q in v[t]:
            if q[:, 0].max() > -3.0 and abs(q[:, 1]).max() < 2.8:
                k = p.add(q[::-1])
                p.face([k, k + 1, k + 2])
    return p


def key(name):
    return "In" + name.replace("door", "Door").replace(" ", "")


def fan_door_rods(part):
    """Two actuators of the big fan door: drawn with the door open, stored with the door closed."""
    h, a = np.array([-1.97, 0, 1.33]), math.radians(80)
    back = rot(np.array([0, 1.0, 0]), -a)
    for s in (-1, 1):
        base, tip = np.array([-2.16, s * .60, 1.08]), np.array([-2.075, s * .52, 1.95])
        mid = base + (tip - base) * .55
        for p, q, r in ((base, mid, .026), (mid, tip, .015)):
            part.pipe([h + back @ (p - h), h + back @ (q - h)], r, 10)


def airframe():
    M = read_ac(os.path.join(MODELS, "F-35B.ac"))
    parts, info = [], []
    for name, (mat, inside) in DOORS.items():
        v, t = next((v, t) for n, v, t in M if n == name)
        d = Door((v, t), inside)
        skin, ribs, pipe = Part(key(name) + "Skin", mat, TEX, crease=25), Part(key(name) + "Ribs", mat, crease=25), Part(key(name) + "Pipes", "line")
        d.dress(skin, ribs, pipe)
        if name == "door fan":
            fan_door_rods(pipe)
        got = [p for p in (skin, ribs, pipe) if p.s]
        parts += got
        info.append((name, [p.name for p in got]))
    skins = {m: (Part("BaySkin" + m, m, TEX, crease=25), Part("BayRibs" + m, m, crease=25)) for m in ("white", "grey")}
    pipes, cables = Part("BayPipes", "line"), Part("BayCables", "cable")
    box = next((v, t) for n, v, t in M if n == "box")
    for k, (v, t) in enumerate(split(*box)):
        used = v[np.unique(t)]
        lo, hi = used.min(0), used.max(0)
        if hi[2] - lo[2] < .2 or hi[2] - lo[2] > 1.4 or lo[0] < -3.8 and lo[2] > 1:   # roll post slots, tube and well of the lift fan
            continue
        mat = "grey" if lo[0] > 3.5 else "white"
        # The swivel duct fills the engine bay up to a radius of 0.632: lining close to the wall and no frames there
        bay((v, t), skins[mat][0], skins[mat][1], pipes, cables, 35 + k, *((9.0, .003) if lo[0] > 3.5 else ()))
    parts.append(seals(M))
    parts.append(hull(M))
    # Louvres in the auxiliary inlet
    lv = Part("InletLouvres", "steel", crease=30)
    for x in np.linspace(-1.02, -.05, 8):
        lv.box([x, 0, 1.02], ([1, 0, .7], [0, 1, 0], [-.7, 0, 1]), (.052, .55, .004))
    for y in (-.28, 0, .28):
        lv.box([-.53, y, 1.02], ([1, 0, 0], [0, 1, 0], [0, 0, 1]), (.56, .008, .045))
    parts += [p for m in skins.values() for p in m] + [pipes, cables, lv]
    return parts, info


def texture():
    n = 512
    rng = np.random.default_rng(12)
    cloud = lambda c: np.asarray(Image.fromarray((np.tile(rng.random((c, c)), (3, 3)) * 255).astype("uint8")).resize((3 * n, 3 * n), Image.BICUBIC), float)[n:2 * n, n:2 * n] / 255 - .5
    g = 226 + 26 * cloud(6) + 12 * cloud(40)
    im = Image.fromarray(np.clip(np.stack([g, g * .995, g * .975], -1), 0, 255).astype("uint8"))
    d = ImageDraw.Draw(im)
    for k in (0, n // 2):
        d.line([(k, 0), (k, n)], fill=(150, 149, 145), width=2)
        d.line([(0, k + 90), (n, k + 90)], fill=(150, 149, 145), width=2)
        for q in range(8, n, 16):
            for off in (-7, 8):
                d.ellipse([k + off - 1, q - 1, k + off + 1, q + 1], fill=(160, 159, 155))
                d.ellipse([q - 1, k + 90 + off - 1, q + 1, k + 90 + off + 1], fill=(160, 159, 155))
    for _ in range(26):                             # leaks and scuffs
        x, y, h = rng.integers(10, n - 10), rng.integers(0, n - 90), rng.integers(15, 80)
        d.line([(x, y), (x + rng.integers(-3, 4), y + h)], fill=tuple(int(q) for q in (190, 184, 172)), width=int(rng.integers(1, 3)))
    im.filter(ImageFilter.GaussianBlur(.6)).save(os.path.join(OUT, TEX), optimize=True)


def xml(info):
    src = open(os.path.join(MODELS, "F-35B.xml")).read()
    out = ['<?xml version="1.0"?>\n<!-- Written by tools/airframe/build_bays.py: change it there. The door movements are copied from Models/F-35B.xml -->\n<PropertyList>\n  <path>Bays.ac</path>\n']
    blocks = re.findall(r"<animation>.*?</animation>", src, re.S)
    for door, names in info:
        b = next(q for q in blocks if "<type>rotate</type>" in q and "<object-name>%s<" % door in q)
        b = re.sub(r"\s*<!--.*?-->", "", b, flags=re.S)
        b = re.sub(r"<object-name>.*</object-name>", "\n    ".join("<object-name>%s</object-name>" % n for n in names), b, flags=re.S)
        b = re.sub(r"\n\s*", " ", b).replace(" <object-name>", "\n    <object-name>").replace("<property>", "\n    <property>").replace(" <axis>", "\n    <axis>").replace(" </animation>", "\n  </animation>").replace(" <type>", "\n    <type>").replace(" <interpolation>", "\n    <interpolation>")
        out.append("  " + b + "\n")
    out.append("""
  <!-- Lift fan: two stages turning against each other, seen only with the doors open -->
  <animation>
    <type>select</type>
    <object-name>FanCase</object-name>
    <object-name>FanRotorUpper</object-name>
    <object-name>FanStator</object-name>
    <object-name>FanRotorLower</object-name>
    <object-name>FanHub</object-name>
    <object-name>VaneFrame</object-name>
%s    <condition><less-than><property>controls/engines/engine/mixture</property><value>0.99</value></less-than></condition>
  </animation>
""" % "".join("    <object-name>FanVane%d</object-name>\n" % (i + 1) for i in range(5)))
    for n, s in (("FanRotorUpper", 20), ("FanRotorLower", -20)):
        out.append("""  <animation>
    <type>spin</type>
    <object-name>%s</object-name>
    <property>engines/engine[0]/n2</property>
    <factor>%d</factor>
    <center><x-m>%.3f</x-m><y-m>0</y-m><z-m>0</z-m></center>
    <axis><x>0</x><y>0</y><z>1</z></axis>
  </animation>
""" % (n, s, FX))
    out.append("\n  <!-- Exit vanes follow the vane angle of the flight model: 5 deg forward to 41.75 deg aft -->\n")
    for i, x in enumerate(VX):
        out.append("""  <animation>
    <type>rotate</type>
    <object-name>FanVane%d</object-name>
    <property>fdm/jsbsim/fcs/stovl-fan-vector-rad</property>
    <factor>57.2958</factor>
    <center><x-m>%.3f</x-m><y-m>0</y-m><z-m>%.3f</z-m></center>
    <axis><x>0</x><y>-1</y><z>0</z></axis>
  </animation>
""" % (i + 1, x, VZ))
    open(os.path.join(OUT, "Bays.xml"), "w").write("".join(out) + "</PropertyList>\n")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    eng.OUT, eng.MATS = OUT, MATS
    texture()
    parts, info = airframe()
    eng.save("Bays.ac", fan() + parts)
    xml(info)
