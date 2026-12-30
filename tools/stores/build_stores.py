#!/usr/bin/env python3
"""Builds the stores of the F-35B, the racks they hang on and their texture.

Run from anywhere: python3 tools/stores/build_stores.py
Axes of every model: x aft, y right, z up (metres). A store has its origin on its axis at half length,
the racks are drawn in aircraft axes. Payload.xml puts both together and is written here as well.
"""
import math, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "engine"))
import build_engine as eng
from build_engine import Part

MODELS = os.path.join(HERE, "..", "..", "Models")
OUT = os.path.join(MODELS, "Payload", "stores")
PATH = "Aircraft/F-35B-Pro/Models/Payload/stores/"
TEX = "stores.png"
MATS = [
    ("paint", (1.0, 1.0, 1.0), 0.85, 0.0, 0.12, 18),
    ("rack", (0.80, 0.80, 0.78), 0.85, 0.0, 0.15, 20),
    ("pylon", (0.27, 0.29, 0.32), 0.90, 0.0, 0.12, 20),
    ("steel", (0.52, 0.52, 0.53), 0.55, 0.0, 0.50, 48),
    ("dark", (0.07, 0.07, 0.08), 0.40, 0.0, 0.10, 12),
    ("glass", (0.05, 0.06, 0.09), 0.40, 0.0, 0.90, 110),
]

# ---------------------------------------------------------------- texture: one strip per body
W, H = 2048, 1024
GREY, LIGHT, OLIVE = (148, 153, 158), (196, 198, 196), (92, 96, 74)
YELLOW, BROWN, BLACK, WHITE = (214, 168, 38), (112, 66, 38), (26, 27, 29), (225, 226, 222)
STRIP = {"AIM-120C": (0, 176), "AIM-9X": (176, 128), "GBU-12": (304, 232), "GBU-32": (536, 256), "GunPod": (792, 176)}
FIN = {"grey": (0, GREY), "light": (1, LIGHT), "olive": (2, OLIVE), "pod": (3, (72, 77, 83)), "bomb": (4, (134, 138, 140))}
FIN_Y = 976
FONTS = "/usr/share/fonts"


def font(size):
    for root, _, files in os.walk(FONTS):
        for f in files:
            if f in ("LiberationSans-Bold.ttf", "DejaVuSans-Bold.ttf"):
                return ImageFont.truetype(os.path.join(root, f), size)
    return ImageFont.load_default()


class Skin:
    """Drawing on the unrolled body: x in metres from the nose, a = angle in degrees from the top over the right side."""

    def __init__(self, img, name, length, base):
        self.img, self.d, self.L = img, ImageDraw.Draw(img), length
        self.y0, self.h = STRIP[name]
        self.d.rectangle([0, self.y0, W, self.y0 + self.h - 1], fill=base)

    def px(self, x):
        return int(round(x / self.L * (W - 1)))

    def py(self, a):
        return self.y0 + int(round(a / 360 * (self.h - 1)))

    def band(self, x0, x1, col, a0=0, a1=360):
        self.d.rectangle([self.px(x0), self.py(a0), self.px(x1), self.py(a1)], fill=col)

    def joint(self, x, col=(96, 100, 104)):
        self.d.line([self.px(x), self.y0, self.px(x), self.y0 + self.h - 1], fill=col, width=2)

    def screws(self, x, n, col=(104, 108, 112)):
        for k in range(n):
            y, p = self.py(360 * (k + .5) / n), self.px(x)
            self.d.ellipse([p - 1, y - 1, p + 1, y + 1], fill=col)

    def hatch(self, x0, x1, a0, a1, col=(104, 108, 112)):
        self.d.rectangle([self.px(x0), self.py(a0), self.px(x1), self.py(a1)], outline=col)

    def text(self, x, s, size, col=(44, 46, 50), angles=(90, 270)):
        """On both sides, readable from the outside with the nose to the right or to the left."""
        f = font(size)
        b = f.getbbox(s)
        t = Image.new("L", (b[2] - b[0] + 2, b[3] - b[1] + 2), 0)
        ImageDraw.Draw(t).text((1 - b[0], 1 - b[1]), s, fill=255, font=f)
        # around the body one pixel is longer than along it: keep the letters in proportion
        for a in angles:
            q = t.transpose(Image.FLIP_LEFT_RIGHT if a < 180 else Image.FLIP_TOP_BOTTOM)
            self.img.paste(Image.new("RGB", q.size, col), (self.px(x), self.py(a) - q.size[1] // 2), q)


def texture():
    img = Image.new("RGB", (W, H), GREY)
    s = Skin(img, "AIM-120C", 3.66, GREY)
    s.band(0, .53, LIGHT)
    for x in (.53, .86, 1.30, 1.80, 3.10, 3.46):
        s.joint(x)
        s.screws(x + .02, 8)
    s.band(1.38, 1.43, YELLOW)
    s.band(2.18, 2.23, BROWN)
    s.band(.60, .80, (120, 126, 131), 20, 40)
    s.band(.60, .80, (120, 126, 131), 320, 340)
    s.hatch(.92, 1.06, 60, 120)
    s.text(1.90, "AIM-120C", 22, angles=(75, 285))
    s.text(2.36, "GUIDED MISSILE  INTERCEPT-AERIAL", 13)
    s.text(1.10, "WARHEAD", 11)
    s.text(2.36, "ROCKET MOTOR  LIVE", 11, angles=(118, 242))

    s = Skin(img, "AIM-9X", 3.02, GREY)
    s.band(0, .10, BLACK)
    for x in (.16, .62, 1.02, 1.26, 2.62):
        s.joint(x)
        s.screws(x + .02, 6)
    s.band(1.06, 1.11, YELLOW)
    s.band(1.40, 1.45, BROWN)
    s.text(1.60, "AIM-9X  SIDEWINDER", 16, angles=(80, 280))
    s.text(.66, "DO NOT LIFT", 10)
    s.hatch(.70, .92, 60, 120)

    s = Skin(img, "GBU-12", 3.27, (134, 138, 140))
    s.band(0, .94, OLIVE)
    s.band(0, .19, BLACK)
    s.band(2.36, 3.27, OLIVE)
    for x in (.24, .50, .94, 2.36, 2.62):
        s.joint(x, (70, 73, 58))
        s.screws(x + .02, 10, (62, 65, 52))
    s.band(1.06, 1.11, YELLOW)
    s.band(1.15, 1.17, YELLOW)
    s.text(1.36, "BLU-111 A/B", 20)
    s.text(1.36, "500 LB  TRITONAL", 12, angles=(112, 248))
    s.text(.56, "MAU-169", 14, (190, 188, 160))
    s.text(2.70, "MXU-650", 14, (190, 188, 160))

    s = Skin(img, "GBU-32", 3.04, (134, 138, 140))
    s.band(2.36, 3.04, (122, 127, 131))
    s.band(0, .07, (96, 99, 102))
    for x in (.30, 2.36, 2.56, 2.90):
        s.joint(x)
        s.screws(x + .02, 12)
    s.band(.42, .47, YELLOW)
    s.band(.52, .54, YELLOW)
    s.text(1.02, "BLU-110 A/B", 22, angles=(68, 292))
    s.text(1.02, "1000 LB  PBXN-109", 13, angles=(112, 248))
    s.text(2.60, "GBU-32 JDAM", 15)
    s.hatch(2.64, 2.84, 20, 50)

    s = Skin(img, "GunPod", 3.70, FIN["pod"][1])
    line = (52, 56, 61)
    for x in (.52, 1.40, 2.30, 3.10):
        s.joint(x, line)
    for x0, x1 in ((.60, 1.32), (1.48, 2.22), (2.38, 3.02)):
        for a in (70, 235):
            s.hatch(x0, x1, a, a + 55, line)
    s.text(1.60, "GAU-22/A  25MM", 13, (128, 134, 140))
    s.text(.66, "GUN  KEEP CLEAR", 10, (150, 60, 50))

    d = ImageDraw.Draw(img)
    for k, c in FIN.values():
        d.rectangle([k * 128, FIN_Y, k * 128 + 127, H], fill=c)
    # Faint dirt: the same few shades everywhere keep the file small
    rng = np.random.default_rng(35)
    n = Image.fromarray((rng.random((H // 16, W // 48)) * 255).astype("uint8")).resize((W, H), Image.BICUBIC)
    a = np.asarray(img, float) * (1 + np.round((np.asarray(n, float) / 255 - .5) * 6)[..., None] * .012)
    a[FIN_Y:] = np.asarray(img, float)[FIN_Y:]
    Image.fromarray(np.clip(a, 0, 255).astype("uint8")).quantize(96, dither=Image.NONE).save(os.path.join(OUT, TEX), optimize=True)


# ---------------------------------------------------------------- building blocks
def lathe(p, name, L, prof, count=28, section=None):
    """Body of revolution. prof: (x from the nose, radius). section(x, a) can stretch the circle (returns y, z factors, z shift)."""
    y0, h = STRIP[name]
    t = np.linspace(0, 2 * math.pi, count + 1)
    rows = []
    for x, r in prof:
        fy, fz, dz = section(x) if section else (1, 1, 0)
        pts = np.c_[np.full(count + 1, x - L / 2), r * fy * np.sin(t), r * fz * np.cos(t) + dz]
        rows.append(p.add(pts[:-1]))
    for (a, (xa, _)), (b, (xb, _)) in zip(zip(rows, prof), zip(rows[1:], prof[1:])):
        for i in range(count):
            j = (i + 1) % count
            va, vb = (1 - (y0 + .5 + q / count * (h - 1)) / H for q in (i, i + 1))
            ua, ub = xa / L, xb / L
            p.face([a + i, b + i, b + j, a + j], [(ua, va), (ub, va), (ub, vb), (ua, vb)])


def tube(p, prof, count=20, c=(0, 0)):
    """Plain body of revolution without texture. prof: (x, radius) in model axes."""
    t = np.linspace(0, 2 * math.pi, count, endpoint=False)
    p.loft([np.c_[np.full(count, x), c[0] + r * np.sin(t), c[1] + r * np.cos(t)] for x, r in prof])


def fin(p, paint, phi, root, tip, r0, r1, thick, tip_thick=None, x0=0.0):
    """Fin at angle phi (0 = top): root and tip = (front, rear) positions, flat sides with sharp edges."""
    k, _ = FIN[paint]
    uv = lambda q: ((k * 128 + 8 + 110 * q[0]) / W, 1 - (FIN_Y + 6 + 34 * q[1]) / H)
    out, side = np.array([0, math.sin(phi), math.cos(phi)]), np.array([0, math.cos(phi), -math.sin(phi)])
    rows = []
    for (a, b), r, t in ((root, r0, thick), (tip, r1, tip_thick or thick * .6)):
        sec = [(0, 0), (.22, .5), (.80, .5), (1, .06), (1, -.06), (.80, -.5), (.22, -.5)]
        rows.append(p.add([np.array([x0 + a + (b - a) * u, 0, 0]) + out * r + side * w * t for u, w in sec]))
    for i in range(7):
        j = (i + 1) % 7
        p.face([rows[0] + i, rows[0] + j, rows[1] + j, rows[1] + i], [uv((i / 7, 0)), uv((j / 7, 0)), uv((j / 7, 1)), uv((i / 7, 1))])
    p.face([rows[1] + i for i in range(7)], [uv((i / 7, 1)) for i in range(7)])


def ogive(L, r, n=9, r_tip=0.0):
    """Tangent ogive of length L that ends at radius r."""
    rho = (r * r + L * L) / (2 * r)
    x = L * (1 - np.cos(np.linspace(0, math.pi / 2, n)))
    y = np.sqrt(np.maximum(rho * rho - (L - x) ** 2, 0)) + r - rho
    return [(float(a), max(float(b), r_tip)) for a, b in zip(x, y)]


def lugs(p, L, xs, r, h=.018):
    for x in xs:
        p.box([x - L / 2, 0, r + h / 2 - .002], np.eye(3), (.022, .009, h / 2))


CROSS = [math.radians(a) for a in (45, 135, 225, 315)]


# ---------------------------------------------------------------- stores
def aim120():
    L, r = 3.66, .089
    b = Part("AIM-120C", "paint", TEX, crease=40)
    lathe(b, "AIM-120C", L, ogive(.62, r, 10, .004) + [(q, r) for q in (.95, 1.8, 2.6, 3.36)] + [(3.60, .083), (3.66, .080)])
    for a in CROSS:
        fin(b, "grey", a, (1.73, 2.08), (1.94, 2.06), r - .004, .222, .016, x0=-L / 2)
        fin(b, "grey", a, (3.24, 3.53), (3.40, 3.55), r - .006, .222, .018, x0=-L / 2)
    h = Part("AIM-120C-fittings", "steel", crease=30)
    lugs(h, L, (1.30, 2.42, 3.02), r)
    h.box([1.56 - L / 2, 0, r + .004], np.eye(3), (.10, .016, .010))
    n = Part("AIM-120C-nozzle", "dark", crease=40)
    tube(n, [(L / 2 - .001, .080), (L / 2 - .001, .066), (L / 2 - .09, .026), (L / 2 - .10, .001)])
    return [b, h, n]


def aim9():
    L, r = 3.02, .0635
    b = Part("AIM-9X", "paint", TEX, crease=40)
    lathe(b, "AIM-9X", L, [(.075, .043), (.12, .047), (.20, .054), (.36, .061), (.52, r)] + [(q, r) for q in (1.1, 1.9, 2.60, 2.90)] + [(3.02, .060)])
    for a in CROSS:
        fin(b, "grey", a, (.40, .56), (.51, .57), r - .004, .177, .010, x0=-L / 2)
        fin(b, "grey", a, (2.66, 2.90), (2.80, 2.92), r - .004, .222, .014, x0=-L / 2)
    for a in (math.pi / 2, math.pi * 3 / 2):    # cable covers along the motor
        o = np.array([0, math.sin(a), 0])
        b.box(np.array([1.98 - L / 2, 0, 0]) + o * (r + .004), np.eye(3), (.62, .008, .014))
    g = Part("AIM-9X-seeker", "glass", crease=80)
    tube(g, [(-L / 2 + x, .043 * math.sqrt(max(0, 1 - ((.075 - x) / .055) ** 2))) for x in (.020, .024, .034, .050, .075)], 24)
    h = Part("AIM-9X-fittings", "steel", crease=30)
    lugs(h, L, (.98, 1.52, 2.54), r, .024)
    n = Part("AIM-9X-nozzle", "dark", crease=40)
    tube(n, [(L / 2 - .001, .060), (L / 2 - .001, .044), (L / 2 - .07, .018), (L / 2 - .08, .001)])
    return [b, g, h, n]


def gbu12():
    L, r = 3.27, .1365
    b = Part("GBU-12", "paint", TEX, crease=38)
    lathe(b, "GBU-12", L, [(.19, .030), (.21, .062), (.24, .070), (.50, .076), (.52, .094), (.92, .094), (.96, .112), (1.10, .126), (1.32, r),
                          (1.92, r), (2.20, .130), (2.36, .116), (2.38, .122), (2.62, .118), (3.10, .100), (3.25, .096)])
    for a in CROSS:
        fin(b, "olive", a, (.56, .84), (.72, .86), .090, .232, .012, x0=-L / 2)
    s = Part("GBU-12-seeker", "dark", crease=50)
    tube(s, [(-L / 2 + x, q) for x, q in ((.0, .020), (.005, .030), (.09, .030), (.10, .022), (.20, .022))])
    tube(s, [(-L / 2 + x, q) for x, q in ((.125, .036), (.115, .050), (.175, .050), (.185, .036))], 24)    # ring tail of the detector
    s.box([-L / 2 + .15, 0, 0], np.eye(3), (.02, .046, .003))
    s.box([-L / 2 + .15, 0, 0], np.eye(3), (.02, .003, .046))
    e = Part("GBU-12-end", "dark", crease=40)
    tube(e, [(L / 2 - .02, .096), (L / 2 - .022, .080), (L / 2 - .10, .070), (L / 2 - .10, .001)])
    h = Part("GBU-12-fittings", "steel", crease=30)
    lugs(h, L, (1.30, 1.656), r, .030)
    out = [b, s, e, h]
    # Tail wings: each one turns out of the housing about its front end after the release (GBU-12.xml, WingN)
    for i, a in enumerate(CROSS):
        w = Part("GBU-12-wing%d" % (i + 1), "paint", TEX, crease=30)
        fin(w, "olive", a, (2.68, 3.24), (2.72, 3.27), .085, .185, .012, .010, x0=-L / 2)
        out.append(w)
    return out


def gbu32():
    L, r = 3.04, .1785
    b = Part("GBU-32", "paint", TEX, crease=38)
    lathe(b, "GBU-32", L, [(0, .010), (.012, .034), (.07, .046)] + [(.07 + x, .046 + (r - .046) * math.sin(math.pi / 2 * x / .83) ** .92) for x in (.10, .22, .38, .58, .83)]
          + [(1.70, r), (2.10, .172), (2.36, .160), (2.40, .158), (2.90, .122), (3.03, .116)], 32)
    for a in CROSS:
        fin(b, "bomb", a, (2.52, 2.94), (2.78, 2.98), .118, .252, .014, x0=-L / 2)
    for a in (math.radians(100), math.radians(260), math.radians(62), math.radians(298)):    # strakes on the body
        fin(b, "bomb", a, (.86, 2.02), (1.02, 1.98), r - .006, r + .040, .012, .008, x0=-L / 2)
    e = Part("GBU-32-end", "dark", crease=40)
    tube(e, [(L / 2 - .01, .116), (L / 2 - .012, .092), (L / 2 - .05, .088), (L / 2 - .05, .001)], 24)
    h = Part("GBU-32-fittings", "steel", crease=30)
    lugs(h, L, (1.20, 1.556), r, .022)
    h.pipe([[x - L / 2, 0, z] for x, z in ((1.72, r + .004), (2.0, .182), (2.30, .172), (2.44, .160))], .007)
    return [b, e, h]


def gunpod():
    """Centreline gun pod. Origin at half length on the belly line, the body hangs below it."""
    L = 3.70
    b = Part("GunPod", "paint", TEX, crease=32)
    prof = [(0, .012), (.05, .060), (.16, .125), (.34, .19), (.62, .243), (1.0, .268), (1.5, .275), (2.2, .272), (2.7, .24), (3.15, .172), (3.5, .085), (3.68, .020), (3.70, .004)]
    lathe(b, "GunPod", L, prof, 32, lambda x: (.89, 1.02, -.245 + .10 * max(0, x - 2.6) ** 1.6))
    k = b.add([[x, s * .09, z] for x in (-.95, 1.25) for z in (.03, -.20) for s in (-1, 1)])    # neck to the belly
    u = ((FIN["pod"][0] * 128 + 60) / W, 1 - (FIN_Y + 20) / H)
    for f in ((0, 4, 6, 2), (1, 3, 7, 5), (0, 2, 3, 1), (4, 5, 7, 6)):
        b.face([k + i for i in f], [u] * 4)
    d = Part("GunPod-muzzle", "dark", crease=40)
    tube(d, [(-L / 2 + .055, .058), (-L / 2 + .020, .058), (-L / 2 + .020, .050), (-L / 2 + .12, .048), (-L / 2 + .12, .001)], 24, (0, -.262))
    g = Part("GunPod-barrels", "steel", crease=40)
    for a in range(4):
        t = math.pi / 4 + a * math.pi / 2
        tube(g, [(-L / 2 + .11, .013), (-L / 2 + .002, .013), (-L / 2 + .002, .008), (-L / 2 + .06, .007)], 12, (.026 * math.sin(t), -.262 + .026 * math.cos(t)))
    return [b, d, g]


# ---------------------------------------------------------------- where everything hangs (aircraft axes)
RACK_Z = -.185                                   # underside of the bay rack
WING_Z = {3.26: .476, 4.27: .474, 4.95: .470}
PYL_Z = .110                                     # underside of the wing pylons
RAIL_Z = .215                                    # underside of the wing tip launcher
RADIUS = {"AIM-120C": .089, "AIM-9X": .0635, "GBU-12": .1365, "GBU-32": .1785}
DOOR = (0.68, -.42)                              # missile on the closed inner bay door: |y|, z
# weight index: (station, side, x, |y|, what fits). z follows from the rack.
HARDPOINTS = [
    (1, -1, 2.55, 4.95, ["AIM-9X"]), (2, -1, 2.36, 4.27, ["GBU-12"]), (3, -1, 1.74, 3.26, ["GBU-12"]),
    (4, -1, .03, 1.16, ["GBU-32", "GBU-12", "AIM-120C"]), (5, -1, .05, DOOR[0], ["AIM-120C"]),
    (6, 0, .52, 0.0, ["GunPod"]),
    (7, 1, .05, DOOR[0], ["AIM-120C"]), (8, 1, .03, 1.16, ["GBU-32", "GBU-12", "AIM-120C"]),
    (9, 1, 1.74, 3.26, ["GBU-12"]), (10, 1, 2.36, 4.27, ["GBU-12"]), (11, 1, 2.55, 4.95, ["AIM-9X"]),
]


def store_z(st, kind):
    if st == 6:
        return -.760
    if st in (5, 7):
        return DOOR[1]
    low = {1: RAIL_Z, 11: RAIL_Z, 4: RACK_Z, 8: RACK_Z}.get(st, PYL_Z)
    return low - RADIUS[kind] - (.022 if kind.startswith("AIM") else .012)


def blade(p, y, x0, x1, z0, z1, thick, sweep):
    """Pylon: streamlined plate from the wing (z1) down to z0, the front edge leans back towards the wing."""
    sec = [(0, .10), (.06, .50), (.20, .92), (.45, 1), (.72, .80), (1, .10)]
    rows = []
    for k in (0, .12, .5, 1):
        z = z0 + (z1 - z0) * k
        a, b, t = x0 + sweep * k, x1, thick / 2 * (.80 if k == 0 else 1)
        rows.append([[a + (b - a) * u, y + w * t, z] for u, w in sec] + [[a + (b - a) * u, y - w * t, z] for u, w in sec[::-1]])
    p.loft(rows)
    k = p.add(rows[0])
    p.face(list(range(k, k + 12)))


def racks():
    out = []
    for st, s, x, y, _ in HARDPOINTS:
        if s == 0:
            continue
        y *= s
        if st in (1, 11):
            p = Part("Pylon%d" % st, "pylon", crease=35)
            blade(p, y, 1.95, 3.25, RAIL_Z + .085, WING_Z[4.95] + .015, .070, .25)
            # Launcher rail with a wedge at the front and the snubbers of the missile
            p.loft([[[a, y - w, RAIL_Z + lo], [a, y + w, RAIL_Z + lo], [a, y + w, RAIL_Z + .09], [a, y - w, RAIL_Z + .09]]
                    for a, w, lo in ((1.25, .004, .075), (1.55, .036, .004), (1.60, .038, 0), (3.80, .038, 0), (3.95, .020, .045))])
            f = Part("Pylon%d-fittings" % st, "steel", crease=30)
            for q in (2.02, 2.56, 3.58):
                f.box([q, y, RAIL_Z - .010], np.eye(3), (.05, .020, .012))
            out += [p, f]
        elif st in (2, 3, 9, 10):
            a0, a1 = (x - 1.17, x + 1.19)
            p = Part("Pylon%d" % st, "pylon", crease=35)
            blade(p, y, a0, a1, PYL_Z, WING_Z[abs(y)] + .015, .115, .42)
            f = Part("Pylon%d-fittings" % st, "steel", crease=30)
            for q in (x - .33, x + .33):         # sway braces
                for e in (-1, 1):
                    f.pipe([[q, y + e * .03, PYL_Z + .03], [q, y + e * .085, PYL_Z - .004], [q, y + e * .088, PYL_Z - .040]], .009, 6)
            out += [p, f]
        elif st in (4, 8):
            p = Part("BayRack%d" % st, "rack", crease=30)
            p.box([x, y, (RACK_Z - .112) / 2 + .004], np.eye(3), (.78, .062, (-.112 - RACK_Z) / 2))
            p.box([x, y, RACK_Z + .035], np.eye(3), (.95, .040, .025))
            f = Part("BayRack%d-fittings" % st, "steel", crease=30)
            for q in (x - .26, x + .26):
                tube_z(f, q, y, RACK_Z + .02, RACK_Z - .004, .022)
                for e in (-1, 1):
                    f.pipe([[q + .10, y + e * .05, RACK_Z + .03], [q + .10, y + e * .11, RACK_Z + .008], [q + .10, y + e * .115, RACK_Z - .040]], .008, 6)
            out += [p, f]
        else:
            # Launcher on the inner bay door, drawn with the door closed; it turns with the door
            z = DOOR[1] - RADIUS["AIM-120C"] - .020
            p = Part("DoorRack%d" % st, "rack", crease=30)
            p.loft([[[a, y - w, z - .075 + t], [a, y + w, z - .075 + t], [a, y + w, z], [a, y - w, z]] for a, w, t in
                    ((-.62, .020, .05), (-.52, .045, 0), (1.18, .045, 0), (1.28, .020, .05))])
            for q, low in ((-.30, -.775), (.30, -.775), (.92, -.745)):
                p.loft([[[q - w, y - .03, h], [q + w, y - .03, h], [q + w, y + .05, h], [q - w, y + .05, h]] for w, h in ((.12, low), (.07, z - .06))])
            f = Part("DoorRack%d-fittings" % st, "steel", crease=30)
            for q in (-.20, .55, 1.02):
                f.box([q, y, z + .010], np.eye(3), (.045, .026, .014))
            out += [p, f]
    return out


def tube_z(p, x, y, z0, z1, r, count=12):
    t = np.linspace(0, 2 * math.pi, count, endpoint=False)
    c = lambda z, q: np.c_[x + q * np.cos(t), y + q * np.sin(t), np.full(count, z)]
    p.loft([c(z0, r), c(z1, r), c(z1, .001)])


# ---------------------------------------------------------------- XML
HEAD = '<?xml version="1.0"?>\n<!-- Written by tools/stores/build_stores.py: change it there -->\n<PropertyList>\n'


def write(name, text):
    with open(os.path.join(OUT, name), "w") as fh:
        fh.write(text)


def door_axes():
    """Hinge and opening angle of the inner bay doors, as in Models/F-35B.xml."""
    import re
    s = open(os.path.join(MODELS, "F-35B.xml")).read()
    out = {}
    for side, d in ((-1, "door bayLI"), (1, "door bayRI")):
        b = re.search(r"<animation>\s*<type>rotate</type>\s*<object-name>%s</object-name>.*?</animation>" % d, s, re.S).group(0)
        out[side] = re.search(r"<property>.*</axis>", b, re.S).group(0)
    return out


def xml():
    """Wrapper of each store and Payload.xml."""
    for kind in ("AIM-120C", "AIM-9X", "GBU-32", "GunPod"):
        write(kind + ".xml", HEAD + "  <path>%s.ac</path>\n</PropertyList>\n" % kind)
    write("GBU-12.xml", HEAD + "  <path>GBU-12.ac</path>\n</PropertyList>\n")
    turn = ""
    for i, a in enumerate(CROSS):
        # Hinge at the front end of the wing; the rear end swings outwards
        c = np.array([2.70 - 3.27 / 2, .10 * math.sin(a), .10 * math.cos(a)])
        n = np.array([0, math.cos(a), -math.sin(a)])
        p, q = c + n * .1, c - n * .1
        turn += ("  <animation>\n    <type>rotate</type>\n    <object-name>GBU-12-wing%d</object-name>\n    <property>/f35/stores/wings-deg</property>\n"
                 "    <axis><x1-m>%.4f</x1-m><y1-m>%.4f</y1-m><z1-m>%.4f</z1-m><x2-m>%.4f</x2-m><y2-m>%.4f</y2-m><z2-m>%.4f</z2-m></axis>\n  </animation>\n"
                 % (i + 1, *p, *q))
    write("GBU-12-free.xml", HEAD + "  <!-- In free fall: SMS opens the tail wings with /f35/stores/wings-deg -->\n  <path>GBU-12.ac</path>\n" + turn + "</PropertyList>\n")

    axes = door_axes()
    s = HEAD + "  <!-- Station n+1 shows what /sim/weight[n]/selected names. Stations 5 and 7 hang on the inner bay doors and turn with them. -->\n"
    s += "  <path>%sRacks.ac</path>\n" % PATH
    for w, (st, side, x, y, kinds) in enumerate(HARDPOINTS):
        if st in (1, 2, 3, 9, 10, 11):
            s += ("  <animation>\n    <type>select</type>\n    <object-name>Pylon%d</object-name>\n    <object-name>Pylon%d-fittings</object-name>\n"
                  "    <condition><property>f35/stores/pylon[%d]</property></condition>\n  </animation>\n" % (st, st, w))
        if st in (5, 7):
            s += ("  <animation>\n    <type>rotate</type>\n    <object-name>DoorRack%d</object-name>\n    <object-name>DoorRack%d-fittings</object-name>\n"
                  "    <object-name>st%d-AIM-120C</object-name>\n    %s\n  </animation>\n" % (st, st, st, axes[side]))
    for w, (st, side, x, y, kinds) in enumerate(HARDPOINTS):
        for k in kinds:
            s += ("  <model>\n    <name>st%d-%s</name>\n    <path>%s%s.xml</path>\n    <offsets><x-m>%.3f</x-m><y-m>%.3f</y-m><z-m>%.4f</z-m></offsets>\n  </model>\n"
                  "  <animation>\n    <type>select</type>\n    <object-name>st%d-%s</object-name>\n    <condition><equals><property>sim/weight[%d]/selected</property>"
                  "<value>%s</value></equals></condition>\n  </animation>\n" % (st, k, PATH, k, x, side * y, store_z(st, k), st, k, w, k))
    with open(os.path.join(MODELS, "Payload.xml"), "w") as fh:
        fh.write(s + "</PropertyList>\n")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    eng.OUT, eng.MATS = OUT, MATS
    texture()
    for name, fn in (("AIM-120C", aim120), ("AIM-9X", aim9), ("GBU-12", gbu12), ("GBU-32", gbu32), ("GunPod", gunpod), ("Racks", racks)):
        eng.save(name + ".ac", fn())
    xml()
