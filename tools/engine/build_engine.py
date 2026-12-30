#!/usr/bin/env python3
"""Builds the F135 exhaust section: core, three bearing swivel duct, textures and bearing tables.

Run from anywhere: python3 tools/engine/build_engine.py
Model axes: x aft, y right, z up (metres). The duct axis is y = 0, z = Z0.
"""
import math, os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "Models", "Engine")
Z0 = 0.219475
CUT = math.radians(23.75)          # tilt of both slanted joints: 4 x 23.75 = 95 deg of travel
X1, X2, X3, X4 = 4.23, 4.64, 5.23, 5.53   # bearing 1, bearing 2, bearing 3, rear end under the nozzle collar
RO, RI = 0.600, 0.565              # duct radius outside and inside; the fuselage bay has 0.64
N = 60
X = np.array([1.0, 0.0, 0.0])
N2 = np.array([math.cos(CUT), 0, -math.sin(CUT)])
N3 = np.array([math.cos(CUT), 0, math.sin(CUT)])


def unit(v):
    return v / np.linalg.norm(v)


def ring(x, r, n=X, count=N, shift=0.0):
    """Circle of radius r around the duct axis in the plane with normal n; shift moves it along n."""
    e1 = unit(np.array([-n[2], 0, n[0]]))
    c = np.array([x, 0, Z0]) + n * shift
    t = np.linspace(0, 2 * math.pi, count, endpoint=False)
    return c + r * (np.cos(t)[:, None] * e1 + np.sin(t)[:, None] * np.array([0, 1.0, 0]))


class Part:
    def __init__(self, name, mat, tex=None, crease=35):
        self.name, self.mat, self.tex, self.crease = name, mat, tex, crease
        self.v, self.s, self.single = [], [], False

    def add(self, pts):
        k = len(self.v)
        self.v.extend(np.asarray(pts, float))
        return k

    def face(self, idx, uv=None):
        self.s.append((idx, uv or [(0, 0)] * len(idx)))

    def loft(self, rings, vs=None, us=(0, 1), v0=0.0, v1=1.0, closed=True, inside=False):
        n = len(rings[0])
        k = [self.add(r) for r in rings]
        vs = vs or [v0 + (v1 - v0) * i / (len(rings) - 1) for i in range(len(rings))]
        for a in range(len(rings) - 1):
            for i in range(n if closed else n - 1):
                j = (i + 1) % n
                u0, u1 = (us[0] + (us[1] - us[0]) * q / n for q in (i, i + 1))
                f = [k[a] + i, k[a] + j, k[a + 1] + j, k[a + 1] + i]
                t = [(u0, vs[a]), (u1, vs[a]), (u1, vs[a + 1]), (u0, vs[a + 1])]
                if inside:
                    f, t = f[::-1], t[::-1]
                self.face(f, t)

    def band(self, x, n, s0, s1, r0, r1, teeth=0, v=(0.02, 0.05)):
        """Flange with a rectangular section; teeth > 0 cuts a gear into the rim."""
        cnt = teeth * 4 if teeth else N
        def rim(s):
            p = ring(x, 1.0, n, cnt, s)
            c = np.array([x, 0, Z0]) + n * s
            r = np.where(np.arange(cnt) % 4 < 2, r1, r1 - 0.012) if teeth else np.full(cnt, r1)
            return c + (p - c) * r[:, None]
        self.loft([ring(x, r0, n, cnt, s0), rim(s0), rim(s1), ring(x, r0, n, cnt, s1)], v0=v[0], v1=v[1])

    def pipe(self, pts, r, sides=5):
        pts = [np.asarray(p, float) for p in pts]
        rs = []
        for i, p in enumerate(pts):
            d = unit(pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)])
            a = unit(np.cross(d, [0.31, 0.77, 0.55]))
            b = np.cross(d, a)
            t = np.linspace(0, 2 * math.pi, sides, endpoint=False)
            rs.append(p + r * (np.cos(t)[:, None] * a + np.sin(t)[:, None] * b))
        self.loft(rs)

    def box(self, c, ax, half):
        c, ax = np.asarray(c, float), [unit(np.asarray(a, float)) for a in ax]
        p = [c + sum(ax[i] * half[i] * s[i] for i in range(3)) for s in
             [(-1, -1, -1), (1, -1, -1), (1, 1, -1), (-1, 1, -1), (-1, -1, 1), (1, -1, 1), (1, 1, 1), (-1, 1, 1)]]
        k = self.add(p)
        for f in ((0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
            self.face([k + i for i in f], [(0.02, 0.02), (0.05, 0.02), (0.05, 0.05), (0.02, 0.05)])


MATS = [  # name, rgb, amb, emis, spec, shininess
    ("steel", (0.60, 0.60, 0.61), 0.55, 0.0, 0.50, 48),
    ("dark", (0.10, 0.10, 0.11), 0.30, 0.0, 0.10, 12),
    ("liner", (0.62, 0.58, 0.51), 0.45, 0.0, 0.10, 16),
    ("cable", (0.50, 0.12, 0.08), 0.45, 0.0, 0.10, 16),
    ("line", (0.66, 0.66, 0.67), 0.50, 0.0, 0.45, 60),
]


def save(fname, parts):
    L = ["AC3Db"]
    for n, c, a, e, s, sh in MATS:
        L.append('MATERIAL "%s" rgb %.3f %.3f %.3f amb %.2f %.2f %.2f emis %.2f %.2f %.2f spec %.2f %.2f %.2f shi %d trans 0'
                 % (n, *c, a * c[0], a * c[1], a * c[2], e, e, e, s, s, s, sh))
    L += ["OBJECT world", "kids %d" % len(parts)]
    names = [m[0] for m in MATS]
    for p in parts:
        L += ["OBJECT poly", 'name "%s"' % p.name]
        if p.tex:
            L.append('texture "%s"' % p.tex)
        L += ["crease %d" % p.crease, "numvert %d" % len(p.v)]
        L += ["%.5f %.5f %.5f" % (q[0], q[2], -q[1]) for q in p.v]
        L.append("numsurf %d" % len(p.s))
        for f, uv in p.s:
            L += ["SURF 0x%d0" % (1 if p.single else 3), "mat %d" % names.index(p.mat), "refs %d" % len(f)]
            L += ["%d %.4f %.4f" % (i, *t) for i, t in zip(f, uv)]
        L.append("kids 0")
    with open(os.path.join(OUT, fname), "w") as fh:
        fh.write("\n".join(L) + "\n")
    print(fname, sum(len(p.v) for p in parts), "vertices", sum(len(p.s) for p in parts), "faces")


def blend(a, b, t):
    return a * (1 - t) + b * t


def duct(tag, ra, rb, steps, liner_v):
    """Outer shell and inner liner between two end rings, given as functions of the radius."""
    o = Part("Duct" + tag, "steel", "engine-duct.png")
    o.loft([blend(ra(RO), rb(RO), i / steps) for i in range(steps + 1)], v0=0.52, v1=0.98, us=(0, 1))
    i = Part("ReheatL" + tag, "liner", "engine-duct.png")
    i.loft([blend(ra(RI), rb(RI), q / steps) for q in range(steps + 1)], v0=liner_v[0], v1=liner_v[1], us=(0, 2), inside=True)
    return o, i


def surf(ra, rb, u, t, r):
    """Point on a duct at length u (0..1), angle t (rad) and radius r."""
    a, b = ra(r), rb(r)
    k = (t / (2 * math.pi) % 1) * N
    i, f = int(k) % N, k - int(k)
    return blend(blend(a[i], a[(i + 1) % N], f), blend(b[i], b[(i + 1) % N], f), u)


def core():
    P = []
    c = Part("engine", "steel", "engine-duct.png")
    prof = [(2.60, .50), (2.95, .53), (3.02, .53), (3.40, .565), (3.80, .585), (4.18, .60)]
    c.loft([ring(x, r) for x, r in prof], v0=.52, v1=.98)
    for x, r in ((2.97, .57), (3.42, .60), (3.82, .625)):
        c.band(x, X, -.018, .018, r - .05, r)
    c.band(4.205, X, -.03, .02, .585, .632, teeth=72)
    P.append(c)
    l = Part("ReheatL", "liner", "engine-duct.png")
    l.loft([ring(x, RI - .004) for x in np.linspace(3.46, 4.24, 7)], v0=.02, v1=.48, us=(0, 2), inside=True)
    P.append(l)
    w = Part("NozzleCavity", "dark")
    k = w.add(ring(3.40, .575)); w.face([k + i for i in range(N)][::-1])
    P.append(w)
    # Last turbine stage: disc and 40 twisted blades, turns with N1
    f = Part("exhaustFan", "dark", crease=30)
    f.loft([ring(3.44, .02, count=40), ring(3.44, .25, count=40), ring(3.42, .25, count=40)])
    for q in range(40):
        t = 2 * math.pi * q / 40
        rad, tan = np.array([0, math.sin(t), math.cos(t)]), np.array([0, math.cos(t), -math.sin(t)])
        o = np.array([3.45, 0, Z0])
        rows = [[o + rad * r + d * w1 for d in (-(X * a + tan * b), X * a + tan * b)]
                for r, w1, a, b in ((.24, .026, .85, .52), (.40, .030, .62, .78), (.56, .032, .38, .92))]
        k = f.add([p for r in rows for p in r])
        for z in (0, 2):
            f.face([k + z, k + z + 1, k + z + 3, k + z + 2])
    P.append(f)
    # Exhaust cone, 15 guide vanes, flame holder with two gutters
    g = Part("exhaustGrid", "dark", crease=40)
    g.loft([ring(x, r, count=36) for x, r in ((3.49, .245), (3.60, .235), (3.72, .195), (3.84, .125), (3.92, .05), (3.94, .004))])
    for q in range(15):
        t = 2 * math.pi * q / 15
        rad, tan = np.array([0, math.sin(t), math.cos(t)]), np.array([0, math.cos(t), -math.sin(t)])
        o = np.array([0, 0, Z0])
        sec = [(3.50, 0), (3.58, .020), (3.70, .022), (3.86, .004), (3.86, -.004), (3.70, -.022), (3.58, -.020)]
        g.loft([[o + X * (x + dx) + rad * r + tan * w1 for x, w1 in sec] for r, dx in ((.10, 0), (.563, .05))])
    for r in (.27, .43):
        g.loft([ring(3.90, r - .004), ring(3.95, r - .022), ring(3.95, r + .022), ring(3.90, r + .004)])
    P.append(g)
    save("F35-Engine-Core.ac", P)


def swivel():
    a0, a1 = (lambda r: ring(X1, r)), (lambda r: ring(X2, r, N2))
    b0, b1 = a1, (lambda r: ring(X3, r, N3))
    c0, c1 = b1, (lambda r: ring(X4, r))
    # Part 1
    o, i = duct("A", a0, a1, 3, (.02, .20))
    o.band(X1, X, .0, .03, .57, .632)
    o.band(X2, N2, -.040, -.004, .57, .632, teeth=72)
    save("F35-Swivel-A.ac", [o, i])
    # Part 2
    o, i = duct("B", b0, b1, 6, (.02, .48))
    o.band(X2, N2, .002, .034, .57, .628)
    o.band(X3, N3, -.040, -.004, .57, .632, teeth=72)
    save("F35-Swivel-B.ac", [o, i])
    # Part 3 with the pipes and struts of the nozzle drive
    o, i = duct("C", c0, c1, 4, (.02, .24))
    o.band(X3, N3, .002, .034, .57, .628)
    o.band(5.475, X, -.012, .012, .59, .634)
    at = lambda u, t, r: surf(c0, c1, u, t, r)
    strut = Part("SwivelStruts", "dark")
    line, cable = Part("SwivelLines", "line"), Part("SwivelCables", "cable")
    for q in range(15):
        t = 2 * math.pi * (q + .5) / 15
        for s in (-1, 1):
            strut.pipe([at(.42, t, .612), at(.80, t + s * .13, .626)], .009, 6)
        p = at(.42, t, .615)
        strut.box(p, (X, [0, math.cos(t), -math.sin(t)], [0, math.sin(t), math.cos(t)]), (.022, .016, .012))
    rng = np.random.default_rng(35)
    for n_, part, r_ in ((12, line, .0055), (10, cable, .0045)):
        for q in range(n_):
            u, t = rng.uniform(.18, .72), rng.uniform(0, 2 * math.pi)
            knots = [(t, u)]
            for _ in range(5):                      # runs around the duct and wanders along it
                t += rng.uniform(.25, .60)
                u = float(np.clip(u + rng.uniform(-.24, .24), .18, .76))
                knots.append((t, u))
            tt, uu = np.array(knots).T
            fine = np.linspace(tt[0], tt[-1], 40)
            wave = np.convolve(np.pad(np.interp(fine, tt, uu), 3, mode="edge"), np.ones(7) / 7, "valid")
            pts = [at(b_, a_, .618 + .005 * (q % 3)) for a_, b_ in zip(fine, wave)]
            part.pipe(pts, r_)
    for t in (.4, 1.9, 3.3, 4.9):                   # actuator bodies
        strut.box(at(.34, t, .628), (X, [0, math.cos(t), -math.sin(t)], [0, math.sin(t), math.cos(t)]), (.055, .040, .020))
    save("F35-Swivel-C.ac", [o, i, strut, line, cable])


def texture():
    W, H = 1024, 1024
    rng = np.random.default_rng(135)
    def noise(w, h, cells):
        n = Image.fromarray((rng.random((max(1, h // cells), max(1, w // cells))) * 255).astype("uint8"))
        return np.asarray(n.resize((w, h), Image.BICUBIC), float) / 255 - .5
    img = np.zeros((H, W, 3))
    h = H // 2
    # Upper half (v 0.5..1): outer shell, brushed titanium with heat tint, panels and rivets
    streak = np.asarray(Image.fromarray((rng.random((h // 2, 16)) * 255).astype("uint8")).resize((W, h), Image.BILINEAR), float) / 255 - .5
    base = 172 + 30 * streak + 34 * noise(W, h, 90) + 10 * noise(W, h, 6)
    tint = noise(W, h, 170) + .5
    img[:h] = np.stack([base * (.98 + .05 * tint), base * (.985 - .02 * tint), base * (1.0 - .08 * tint)], -1)
    # Lower half (v 0..0.5): ceramic liner with cooling rows and soot
    base = 176 + 26 * noise(W, h, 70) + 12 * noise(W, h, 5)
    img[h:] = np.stack([base, base * .95, base * .86], -1)
    im = Image.fromarray(np.clip(img, 0, 255).astype("uint8"))
    d = ImageDraw.Draw(im)
    for r in range(1, 6):
        y = r * h // 6
        d.line([(0, y), (W, y)], fill=(84, 82, 80), width=2); d.line([(0, y + 2), (W, y + 2)], fill=(196, 193, 188), width=1)
    for c in range(12):
        x = c * W // 12
        d.line([(x, 0), (x, h)], fill=(92, 90, 88), width=2)
    for r in range(6):
        for off in (9, h // 6 - 9):
            y = r * h // 6 + off
            for x in range(5, W, 11):
                d.ellipse([x - 1, y - 1, x + 1, y + 1], fill=(88, 86, 84)); d.point((x - 1, y - 1), fill=(214, 211, 206))
    for r in range(20):
        y = h + r * h // 20
        d.rectangle([0, y, W, y + 5], fill=(112, 104, 92)); d.line([(0, y + 6), (W, y + 6)], fill=(222, 212, 194), width=2)
        for x in range((r % 2) * 8, W, 16):
            d.ellipse([x - 1, y + 13, x + 2, y + 16], fill=(66, 60, 54))
    im.filter(ImageFilter.GaussianBlur(.5)).save(os.path.join(OUT, "engine-duct.png"), optimize=True)


def rot(n, t):
    K = np.array([[0, -n[2], n[1]], [n[2], 0, -n[0]], [-n[1], n[0], 0]])
    return np.eye(3) + math.sin(t) * K + (1 - math.cos(t)) * K @ K


def bearings():
    """Bearing angles for a nozzle angle: parts 2 and 3 turn against each other, part 1 keeps the jet in the middle."""
    f = np.radians(np.linspace(0, 180, 3601))
    rows = []
    for a in f:
        d = rot(N2, a) @ rot(N3, -a) @ X
        rows.append((math.acos(np.clip(d[0], -1, 1)), math.degrees(a), -math.degrees(math.atan2(d[1], -d[2])) if a > 1e-4 else 90.0))
    rows = np.array(rows)
    out = []
    for deg in (0, 3, 6, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55, 60, 65, 70, 75, 80, 84, 87, 90, 92, 93.5, 94.5, 95):
        th = min(math.radians(deg), rows[-1, 0])
        out.append((math.radians(deg), np.interp(th, rows[:, 0], rows[:, 1]), np.interp(th, rows[:, 0], rows[:, 2])))
    return out


def xml():
    T = bearings()
    prop = "/fdm/jsbsim/propulsion/engine[0]/pitch-angle-rad"
    def turn(names, col, sign, x, n):
        s = "  <animation>\n    <type>rotate</type>\n" + "".join("    <object-name>%s</object-name>\n" % q for q in names)
        s += "    <property>%s</property>\n    <interpolation>\n" % prop
        s += "".join("      <entry><ind>%.4f</ind><dep>%.2f</dep></entry>\n" % (r[0], sign * r[col]) for r in T)
        s += "    </interpolation>\n    <center><x-m>%.3f</x-m><y-m>0</y-m><z-m>%.6f</z-m></center>\n" % (x, Z0)
        return s + "    <axis><x>%.6f</x><y>0</y><z>%.6f</z></axis>\n  </animation>\n" % (n[0], n[2])
    def eff(names, metal, amb, refl):
        return ("  <effect>\n    <inherits-from>Aircraft/F-35B-Pro/Models/Effects/f35_nozzle</inherits-from>\n    <parameters>\n"
                "      <metallic type=\"float\">%.2f</metallic>\n      <ambient-factor type=\"float\">%.2f</ambient-factor>\n"
                "      <reflection-enabled type=\"int\">%d</reflection-enabled>\n    </parameters>\n" % (metal, amb, refl)
                + "".join("    <object-name>%s</object-name>\n" % q for q in names) + "  </effect>\n")
    def glow(name):
        return ("  <animation>\n    <type>material</type>\n    <object-name>%s</object-name>\n    <condition>\n      <greater-than>\n"
                "        <property>/f35/engine/reheat-glow</property>\n        <value>0.05</value>\n      </greater-than>\n    </condition>\n"
                "    <emission>\n      <red>0.60</red>\n      <green>0.27</green>\n      <blue>0.07</blue>\n"
                "      <factor-prop>/f35/engine/reheat-glow</factor-prop>\n    </emission>\n  </animation>\n" % name)
    def child(name, path, x=None):
        o = "" if x is None else "    <offsets><x-m>%.2f</x-m><y-m>0</y-m><z-m>%.6f</z-m></offsets>\n" % (x, Z0)
        return "  <model>\n    <name>%s</name>\n    <path>Aircraft/F-35B-Pro/Models/%s</path>\n%s  </model>\n" % (name, path, o)
    head = '<?xml version="1.0"?>\n<!-- Written by tools/engine/build_engine.py: change it there -->\n<PropertyList>\n  <path>%s</path>\n\n'
    files = {
        "F35-Swivel-A.xml": head % "F35-Swivel-A.ac" + child("SwivelB", "Engine/F35-Swivel-B.xml")
            + "\n  <!-- Bearing 2 -->\n" + turn(["SwivelB"], 1, 1, X2, N2) + eff(["DuctA"], .70, .30, 1) + glow("ReheatLA"),
        "F35-Swivel-B.xml": head % "F35-Swivel-B.ac" + child("SwivelC", "Engine/F35-Swivel-C.xml")
            + "\n  <!-- Bearing 3, against bearing 2 -->\n" + turn(["SwivelC"], 1, -1, X3, N3) + eff(["DuctB"], .70, .30, 1) + glow("ReheatLB"),
        "F35-Swivel-C.xml": head % "F35-Swivel-C.ac" + child("NozzleAssembly", "Engine/F35-Nozzle.xml", 5.65)
            + child("plume", "Effects/Afterburner/AfterBurner.xml", 6.15) + child("plumeCore", "Effects/Afterburner/AfterBurnerCore.xml", 4.92)
            + eff(["DuctC", "SwivelStruts", "SwivelLines"], .65, .30, 1) + glow("ReheatLC"),
    }
    for n, s in files.items():
        open(os.path.join(OUT, n), "w").write(s + "</PropertyList>\n")
    return turn(["SwivelA"], 2, 1, X1, X)


if __name__ == "__main__":
    texture(); core(); swivel()
    print(xml())   # bearing 1 goes into Models/Engine.xml
