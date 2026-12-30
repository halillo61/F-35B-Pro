#!/usr/bin/env python3
"""Moves the landing gear: writes Models/Gear.xml and the locking struts and trunnions in Models/Gear.ac.

Run from anywhere: python3 tools/airframe/build_gear.py
Model axes: x aft, y right, z up (metres). Everything is given for the left main gear and the nose gear
standing on the ground; the right side is the mirror image.

How it folds: the leg swings forward about one fixed hinge (trunnion). Meanwhile the shock strut is drawn up
into its cylinder, and on the main gear it also turns about its own axis so that the wheel lies along the door.
A telescopic strut from the bay wall to the cylinder follows the leg. The numbers below were fitted to the closed
doors and the bay walls of F-35B.ac; scripts/check_invariants.py measures the result again.
Objects: 1 shock strut, 2 locking strut barrel, 3 upper torque link, 4 cylinder, 5 lower torque link, 6 locking strut rod.
"""
import math, os
import numpy as np

MODELS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "Models")
FT = 0.3048                       # compression-norm is the travel in feet
OPEN, LOCKED = 0.30, 0.90         # part of position-norm in which the legs move: the doors are open from 0.28,
                                  # the front main door closes again from 0.92
PULL = 0.60                       # part of the swing in which the shock strut is drawn in
STEPS = 24


def unit(v):
    return np.asarray(v, float) / np.linalg.norm(v)


def rot(axis, a):
    x, y, z = unit(axis)
    k = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
    return np.eye(3) + math.sin(a) * k + (1 - math.cos(a)) * k @ k


class Leg:
    def __init__(self, **k):
        self.__dict__.update(k)
        self.strut = unit(self.strut)
        self.hinge = unit(self.hinge)
        self.pivot, self.top = np.array(self.pivot), np.array(self.top)
        self.links = [np.array(p) for p in self.links]
        self.braces = [(np.array(a), np.array(b)) for a, b in self.braces]

    # Position of the parts against the swing u, 0 on the ground to 1 in the bay
    def pull(self, u):
        return min(1.0, u / PULL) * self.shrink

    def turn(self, u):
        a, b = self.turning
        return min(1.0, max(0.0, (u - a) / (b - a))) * self.twist

    def cylinder(self, p, u):
        return (np.atleast_2d(p) - self.pivot) @ rot(self.hinge, self.swing * u).T + self.pivot

    def lower(self, p, u):
        p = (np.atleast_2d(p) - self.top) @ rot(self.strut, self.turn(u)).T + self.top + self.strut * self.pull(u)
        return self.cylinder(p, u)

    def brace(self, i, u):
        a, b = self.braces[i]
        return self.cylinder(b, u)[0] - a

    def link_angles(self, c):
        """Turn of the upper and lower torque link in the x-z plane when the strut is pressed in by c."""
        up, knee, low = (p[[0, 2]] for p in self.links)
        ang = lambda v: math.atan2(v[0], v[1])           # about +y, from z towards x
        end = low + self.strut[[0, 2]] * c
        l1, l2, d = np.linalg.norm(knee - up), np.linalg.norm(knee - low), end - up
        q = np.linalg.norm(d)
        along = (l1 * l1 - l2 * l2 + q * q) / (2 * q)
        side = np.array([-d[1], d[0]]) / q
        k = up + d * along / q + side * math.sqrt(l1 * l1 - along * along) * np.sign(side @ (knee - up))
        wrap = lambda a: (a + math.pi) % (2 * math.pi) - math.pi
        return wrap(ang(k - up) - ang(knee - up)), wrap(ang(k - end) - ang(knee - low))


def on(leg_x, r, phi, z):
    """Point beside a leg at height z: r in front of its axis, phi towards the middle of the aircraft."""
    return (leg_x - r * math.cos(phi), r * math.sin(phi), z)


NOSE = Leg(
    n=0, side="F", strut=(0, 0, 1), top=(-3.744, 0, 0), pivot=(-3.6206, 0, -0.0999), hinge=(0, 1, 0),
    swing=1.5234, twist=0.0, turning=(0, 1), shrink=0.1255,
    links=[(-3.672, 0, -0.740), (-3.469, 0, -1.035), (-3.682, 0, -1.335)],
    braces=[((-4.841, s * 0.344, 0.033), on(-3.744, 0.10, s * 0.405, -0.411)) for s in (-1, 1)],
    axle=(-3.744, 0, -1.706), spin=32.7)
_x = 2.001 - (0.415 + 0.4801) * 0.11553
MAIN = Leg(
    n=1, side="L", strut=(0.119, 0, 1.030), top=(2.001, -1.853, 0.415), pivot=(2.1336, -1.853, 0.2706),
    hinge=(math.sin(0.2692), math.cos(0.2692), 0.1044), swing=1.4640, twist=0.5354, turning=(0.5454, 0.9558), shrink=0.4872,
    links=[(1.968, -1.853, -0.680), (2.155, -1.853, -1.075), (1.860, -1.853, -1.455)],
    braces=[((1.848, -1.5515, 0.4108), np.array(on(_x, 0.11, 0.1941, -0.4801)) + (0, -1.853, 0))],
    axle=(1.754, -1.843, -1.603), spin=24.2)


# ---------------------------------------------------------------- struts and trunnions
WHITE, CHROME, STEEL = 0, 1, 2                             # materials of Gear.ac


class Mesh:
    def __init__(self):
        self.v, self.s = [], []

    def tube(self, a, b, r, mat, n=14, r2=None):
        a, b = np.asarray(a, float), np.asarray(b, float)
        d = unit(b - a)
        e = unit(np.cross(d, [0.31, 0.77, 0.55]))
        f = np.cross(d, e)
        k = len(self.v)
        t = np.arange(n) * 2 * math.pi / n
        for p, q in ((a, r), (b, r2 or r)):
            self.v += list(p + q * (np.cos(t)[:, None] * e + np.sin(t)[:, None] * f))
        for i in range(n):
            j = (i + 1) % n
            self.s.append((0x10, mat, [k + i, k + j, k + n + j, k + n + i]))
        self.s += [(0x00, mat, [k + i for i in range(n)][::-1]), (0x00, mat, [k + n + i for i in range(n)])]

    def mirror(self):
        m = Mesh()
        m.v = [p * (1, -1, 1) for p in self.v]
        m.s = [(f, mat, r[::-1]) for f, mat, r in self.s]
        return m

    def text(self, name):
        L = ["OBJECT poly", 'name "%s"' % name, "crease 42.000000", "numvert %d" % len(self.v)]
        L += ["%.6f %.6f %.6f" % (p[0] + 0., p[2] + 0., -p[1] + 0.) for p in self.v] + ["numsurf %d" % len(self.s)]
        for f, mat, r in self.s:
            L += ["SURF 0x%02x" % f, "mat %d" % mat, "refs %d" % len(r)] + ["%d 0 0" % i for i in r]
        return L + ["kids 0"]


def strut(leg, i):
    """Barrel at the bay wall and rod at the cylinder; the barrel is as long as the shortest state allows."""
    a, b = leg.braces[i]
    long_, short = (f(np.linalg.norm(leg.brace(i, u)) for u in np.linspace(0, 1, 101)) for f in (max, min))
    d, side = unit(b - a), unit(np.cross(b - a, leg.strut))
    barrel, rod = Mesh(), Mesh()
    end, reach = short - 0.07, short - 0.09
    assert long_ - reach < end - 0.05, "the rod would leave the barrel"
    barrel.tube(a, a + d * end, 0.032, WHITE)
    barrel.tube(a + d * (end - 0.035), a + d * end, 0.039, STEEL)
    barrel.tube(a + d * 0.05, a + d * 0.085, 0.037, STEEL)
    barrel.tube(a - side * 0.045, a + side * 0.045, 0.026, STEEL)
    rod.tube(b, b - d * reach, 0.020, CHROME)
    rod.tube(b, b - d * 0.05, 0.027, STEEL)
    rod.tube(b - side * 0.038, b + side * 0.038, 0.024, STEEL)
    return barrel, rod


def fixing(leg):
    """Hinge tube with its arm, and the lugs of the locking struts: they belong to the cylinder."""
    m, h, p = Mesh(), leg.hinge, leg.pivot
    foot = leg.top + leg.strut * ((p[2] - leg.top[2]) / leg.strut[2])
    m.tube(p - h * 0.13, p + h * 0.13, 0.048, WHITE, 18)
    m.tube(p - h * 0.17, p + h * 0.17, 0.030, STEEL)
    for q in (-0.055, 0.055):
        m.tube(foot + h * q * 0.6 - leg.strut * 0.10, p + h * q, 0.034, WHITE)
    m.tube(foot, p, 0.042, WHITE)
    for a, b in leg.braces:
        axis = leg.top + leg.strut * ((b - leg.top) @ leg.strut)
        m.tube(axis, b, 0.030, STEEL, r2=0.018)
    return m


def meshes():
    path = os.path.join(MODELS, "Gear.ac")
    L = open(path).read().rstrip("\n").split("\n")
    start = [i for i, l in enumerate(L) if l.startswith("OBJECT")] + [len(L)]
    blocks = [L[a:b] for a, b in zip(start[1:], start[2:])]
    names = [b[1][6:-1] for b in blocks]
    new = {}
    for leg in (NOSE, MAIN):
        for i in range(len(leg.braces)):
            for num, m in zip((2, 6), strut(leg, i)):
                if leg is MAIN:
                    new["gear%d.L" % num], new["gear%d.R" % num] = m, m.mirror()
                else:
                    new["gear%d.F%d" % (num, i + 1)] = m
    new["gear7.F"], new["gear7.L"] = fixing(NOSE), fixing(MAIN)
    new["gear7.R"] = new["gear7.L"].mirror()
    blocks = [b for b, n in zip(blocks, names) if n not in new] + [m.text(n) for n, m in new.items()]
    nested = sum(int(b[-1].split()[1]) for b in blocks)
    head = L[:start[0]] + ["OBJECT world", "kids %d" % (len(blocks) - nested)]
    open(path, "w").write("\n".join(head + [l for b in blocks for l in b]) + "\n")


# ---------------------------------------------------------------- animations
class Side:
    """Writes the animations of one leg; the right one is the mirror image of the left one."""

    def __init__(self, leg, mirrored=False):
        self.leg, self.m = leg, mirrored
        self.n = leg.n + mirrored
        self.s = "R" if mirrored else leg.side

    def names(self, *k):
        out = []
        for q in k:
            out.append("wheel." + self.s if q == "wheel" else "gear%s.%s" % (q, self.s))
        return "".join("\t\t<object-name>%s</object-name>\n" % n for n in out)

    def point(self, p):
        return np.asarray(p, float) * ((1, -1, 1) if self.m else 1)

    def axis(self, a, turn):
        return a * ((-1, 1, -1) if turn else (1, -1, 1)) if self.m else np.asarray(a, float)

    def block(self, kind, objs, prop, table, axis, center=None):
        """One movement; the table holds (property, angle in rad or distance in m)."""
        turn = kind == "rotate"
        o = "\t<animation>\n\t\t<type>%s</type>\n%s\t\t<property>gear/gear[%d]/%s</property>\n\t\t<interpolation>\n" % (kind, objs, self.n, prop)
        for x, y in table:
            o += "\t\t\t<entry><ind>%.4f</ind><dep>%.4f</dep></entry>\n" % (x, (math.degrees(y) if turn else y) + 0.)
        o += "\t\t</interpolation>\n"
        if center is not None:
            o += "\t\t<center><x-m>%.4f</x-m><y-m>%.4f</y-m><z-m>%.4f</z-m></center>\n" % tuple(self.point(center) + 0.)
        return o + "\t\t<axis><x>%.5f</x><y>%.5f</y><z>%.5f</z></axis>\n\t</animation>\n" % tuple(self.axis(axis, turn) + 0.)

    def fold(self, f):
        """Table over position-norm for a value given against the swing, without the points on a straight line."""
        u = np.unique(np.r_[np.linspace(0, 1, STEPS + 1), PULL, self.leg.turning])[::-1]
        t = [(LOCKED - (LOCKED - OPEN) * q, f(q)) for q in u]
        keep = [t[0]]
        for p, q, r in zip(t, t[1:], t[2:]):
            if abs((q[1] - p[1]) / (q[0] - p[0]) - (r[1] - q[1]) / (r[0] - q[0])) > 1e-6:
                keep.append(q)
        return keep + [t[-1]]

    def write(self):
        g, o = self.leg, []
        fork = self.names("wheel", "1", "3", "5")
        o.append("\n<!-- %s gear -->\n\n" % {"F": "Nose", "L": "Left main", "R": "Right main"}[self.s])
        pos = "position-norm"
        o.append(self.block("rotate", self.names("wheel", "1", "3", "4", "5", "7"), pos, self.fold(lambda u: g.swing * u), g.hinge, g.pivot))
        if g.twist:
            o.append(self.block("rotate", fork, pos, self.fold(g.turn), g.strut, g.top))
        o.append(self.block("translate", fork, pos, self.fold(g.pull), g.strut))
        if g.n == 0:
            o.append(STEER)
        press = [(c / FT, c) for c in np.linspace(0, 0.3, 11)]
        o.append(self.block("translate", self.names("wheel", "1", "5"), "compression-norm", [press[0], press[-1]], g.strut))
        for num, k, pin in (("3", 0, 0), ("5", 1, 2)):
            o.append(self.block("rotate", self.names(num), "compression-norm", [(x, g.link_angles(c)[k]) for x, c in press], np.array([0, 1.0, 0]), g.links[pin]))
        for i, (a, b) in enumerate(g.braces):
            o.append(self.follow(i, a, b))
        x, y, z = self.point(g.axle)
        o.append("""\t<animation>
\t\t<type>spin</type>
%s\t\t<property>gear/gear[%d]/rollspeed-ms</property>
\t\t<factor>%s</factor>
\t\t<center><x-m>%.3f</x-m><y-m>%.3f</y-m><z-m>%.3f</z-m></center>
\t\t<axis><x>0</x><y>-1</y><z>0</z></axis>
\t</animation>
""" % (self.names("wheel"), self.n, g.spin, x, y + 0., z))
        return "".join(o)

    def follow(self, i, a, b):
        """Barrel and rod point at the lug of the cylinder: two turns about fixed axes, and the rod slides."""
        g = self.leg
        d0 = unit(b - a)
        e1 = unit(np.cross(d0, g.brace(i, 1)))            # the main turn
        e2 = unit(np.cross(e1, d0))

        def turns(u):
            # d = R(e2, q) R(e1, p) d0: the part along e2 comes from the inner turn alone
            d = unit(g.brace(i, u))
            p = math.asin(max(-1.0, min(1.0, float(d @ e2))))
            v = rot(e1, p) @ d0
            v, w = v - e2 * (v @ e2), d - e2 * (d @ e2)
            q = math.atan2(np.cross(v, w) @ e2, v @ w)
            assert np.allclose(rot(e2, q) @ rot(e1, p) @ d0, d, atol=1e-9)
            return p, q
        k = str(i + 1) if g.n == 0 else ""
        objs = "".join("\t\t<object-name>gear%d.%s%s</object-name>\n" % (q, self.s, k) for q in (2, 6))
        rod = "\t\t<object-name>gear6.%s%s</object-name>\n" % (self.s, k)
        full = np.linalg.norm(b - a)
        return (self.block("rotate", objs, "position-norm", self.fold(lambda u: turns(u)[1]), e2, a)
                + self.block("rotate", objs, "position-norm", self.fold(lambda u: turns(u)[0]), e1, a)
                + self.block("translate", rod, "position-norm", self.fold(lambda u: np.linalg.norm(g.brace(i, u)) - full), d0))


STEER = """\t<animation>
\t\t<type>rotate</type>
\t\t<object-name>wheel.F</object-name>
\t\t<object-name>gear1.F</object-name>
\t\t<object-name>gear3.F</object-name>
\t\t<object-name>gear5.F</object-name>
\t\t<property>fdm/jsbsim/fcs/nose-wheel-deg</property>
\t\t<factor>1</factor>
\t\t<axis>
\t\t\t<x1-m>-3.744</x1-m><y1-m>0</y1-m><z1-m>-0.44</z1-m>
\t\t\t<x2-m>-3.744</x2-m><y2-m>0</y2-m><z2-m>-1.70</z2-m>
\t\t</axis>
\t</animation>
"""

HEAD = """<?xml version="1.0"?>
<!-- Written by tools/airframe/build_gear.py: change it there -->
<PropertyList>

\t<path>Gear.ac</path>

\t<!-- Low-contrast rubber tread channels on the wheel meshes -->
\t<animation>
\t\t<type>material</type>
\t\t<object-name>wheel.F.tread</object-name>
\t\t<object-name>wheel.L.tread</object-name>
\t\t<object-name>wheel.R.tread</object-name>
\t\t<ambient><red>0.025</red><green>0.026</green><blue>0.028</blue></ambient>
\t\t<diffuse><red>0.035</red><green>0.037</green><blue>0.04</blue></diffuse>
\t\t<specular><red>0.025</red><green>0.025</green><blue>0.025</blue></specular>
\t</animation>

<!-- The legs lie inside the bays before the doors move. Behind the shut doors (closed below 0.02) they are not drawn,
     and neither after a gear collapse. -->
"""


def visible(n, side, braces):
    objs = ["wheel." + side] + ["gear%d.%s" % (k, side) for k in (1, 3, 4, 5, 7)] + ["gear%d.%s" % (k, b) for k in (2, 6) for b in braces]
    return """
\t<animation>
\t\t<type>select</type>
%s\t\t<condition>
\t\t\t<and>
\t\t\t\t<greater-than><property>gear/gear[%d]/position-norm</property><value>0.01</value></greater-than>
\t\t\t\t<not><property>f35/damage/gear-collapsed</property></not>
\t\t\t</and>
\t\t</condition>
\t</animation>
""" % ("".join("\t\t<object-name>%s</object-name>\n" % o for o in objs), n)


def xml():
    out = [HEAD, visible(0, "F", ("F1", "F2")), visible(1, "L", ("L",)), visible(2, "R", ("R",))]
    out += [Side(NOSE).write(), Side(MAIN).write(), Side(MAIN, True).write(), "\n</PropertyList>\n"]
    open(os.path.join(MODELS, "Gear.xml"), "w").write("".join(out))


if __name__ == "__main__":
    meshes()
    xml()
