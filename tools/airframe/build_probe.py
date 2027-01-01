#!/usr/bin/env python3
"""Builds the refuelling probe and its movement: Models/Airframe/Probe.ac and Probe.xml.

Run from anywhere: python3 tools/airframe/build_probe.py
The probe lies folded in the recess "fuel box" of Models/F-35B.ac, behind the door "fuel top" (its movement is in
Models/F-35B.xml). The arm swings out and up, the tube turns to point forward at the elbow, then two stages slide out.
Model axes: x aft, y right, z up (metres). The script prints the place of the tip; systems/refuel in F-35B-Pro-set.xml
must have the same one.
"""
import math, os, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "engine"))
import build_engine as eng
from build_engine import Part, unit

OUT = os.path.join(HERE, "..", "..", "Models", "Airframe")
PROP = "f35/refuel-probe/position-norm"
MATS = [
    ("paint", (0.62, 0.64, 0.66), 0.55, 0.0, 0.20, 24),
    ("steel", (0.66, 0.66, 0.67), 0.55, 0.0, 0.60, 64),
    ("dark", (0.16, 0.16, 0.17), 0.40, 0.0, 0.15, 16),
    ("line", (0.50, 0.50, 0.51), 0.50, 0.0, 0.45, 60),
]
P0 = np.array([-4.300, 0.718, 0.648])           # hinge of the arm, at the aft end of the recess
E0 = np.array([-4.935, 0.655, 0.590])           # elbow, folded
T0 = np.array([-5.530, 0.598, 0.535])           # tip, folded
ARM_OUT = unit(np.array([-0.74, 0.57, 0.36]))   # direction of the arm when it is out
STROKE = 0.42                                   # of each of the two sliding stages
R = (0.046, 0.042, 0.033, 0.024)                # radius of the arm, the tube and the two stages
SIDES = 20
# Parts of the whole movement (0 to 1) in which each piece moves. The door is open before the arm leaves the recess
ARM, ELBOW, SLIDE1, SLIDE2 = (0.24, 0.62), (0.36, 0.70), (0.64, 0.84), (0.78, 1.00)


def turn(axis, deg):
    """Right-handed rotation matrix"""
    a, t = unit(axis), math.radians(deg)
    k = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
    return np.eye(3) + math.sin(t) * k + (1 - math.cos(t)) * k @ k


def between(a, b):
    """Axis and angle that turn direction a into b"""
    a, b = unit(a), unit(b)
    return unit(np.cross(a, b)), math.degrees(math.acos(np.clip(a @ b, -1, 1)))


D_ARM, D = unit(E0 - P0), unit(T0 - E0)
AX1, AN1 = between(D_ARM, ARM_OUT)
AX2, AN2 = between(D, turn(AX1, AN1).T @ np.array([-1.0, 0, 0]))


def share(v, span):
    t = min(1.0, max(0.0, (v - span[0]) / (span[1] - span[0])))
    return t * t * (3 - 2 * t)


def pose(part, p, v):
    """Place of a point of a part at the position v, as the animations below move it. part 0 arm, 1 tube, 2 and 3 stages"""
    p = np.asarray(p, float)
    if part >= 3: p = p + D * STROKE * share(v, SLIDE2)
    if part >= 2: p = p + D * STROKE * share(v, SLIDE1)
    if part >= 1: p = E0 + (p - E0) @ turn(AX2, AN2 * share(v, ELBOW)).T
    return P0 + (p - P0) @ turn(AX1, AN1 * share(v, ARM)).T


def lathe(part, start, d, profile, v=(0.1, 0.9)):
    """Round body along d: profile = [(distance, radius), ...]"""
    a = unit(np.cross(d, [0.0, 0.0, 1.0]))
    b = np.cross(d, a)
    t = np.linspace(0, 2 * math.pi, SIDES, endpoint=False)
    c = np.cos(t)[:, None] * a + np.sin(t)[:, None] * b
    part.loft([start + d * s + max(r, 0.0005) * c for s, r in profile])


def drum(part, at, axis, r, half):
    """Joint: a short cylinder across the tubes"""
    lathe(part, at - axis * half, axis, [(0, 0), (0, r - .005), (.005, r), (2 * half - .005, r), (2 * half, r - .005), (2 * half, 0)])


def build():
    la, lt = np.linalg.norm(E0 - P0), np.linalg.norm(T0 - E0)
    arm, tube, one, two = [], [], [], []
    p = Part("ProbeArm", "paint"); lathe(p, P0, D_ARM, [(0, 0), (0, R[0]), (la - .05, R[0]), (la - .03, R[0] - .010), (la, R[0] - .010), (la, 0)]); arm.append(p)
    p = Part("ProbeArmJoint", "dark"); drum(p, P0, AX1, .050, .045); drum(p, E0, AX2, .046, .040)
    for s in (.16, .40): lathe(p, P0, D_ARM, [(s, R[0]), (s, R[0] + .005), (s + .018, R[0] + .005), (s + .018, R[0])])
    arm.append(p)
    # Fuel and power line along the arm, and the actuator that pushes it out
    side = unit(np.cross(D_ARM, AX1))
    p = Part("ProbeArmLine", "line"); q = [P0 + D_ARM * s + side * k + AX1 * .018 for s, k in ((.03, .030), (.10, .052), (la - .14, .052), (la - .04, .030))]; p.pipe(q, .008, 8); arm.append(p)
    p = Part("ProbeTube", "paint"); tube_end = lt - .135
    lathe(p, E0, D, [(0, 0), (0, R[1] - .004), (.03, R[1]), (tube_end, R[1]), (tube_end, R[2])]); tube.append(p)
    p = Part("ProbeTubeCollar", "steel"); lathe(p, E0, D, [(tube_end - .035, R[1]), (tube_end - .032, R[1] + .006), (tube_end + .004, R[1] + .006), (tube_end + .006, R[2])])
    lathe(p, E0, D, [(.10, R[1]), (.10, R[1] + .004), (.125, R[1] + .004), (.125, R[1])]); tube.append(p)
    p = Part("ProbeStage1", "steel"); lathe(p, E0, D, [(.01, 0), (.01, R[2]), (tube_end + .004, R[2])])
    lathe(p, E0, D, [(tube_end - .012, R[2]), (tube_end - .010, R[2] + .004), (tube_end + .012, R[2] + .004), (tube_end + .014, R[3])]); one.append(p)
    p = Part("ProbeStage2", "steel"); lathe(p, E0, D, [(.01, 0), (.01, R[3]), (tube_end + .03, R[3])]); two.append(p)
    # Nozzle: collar with latch groove, body, rounded tip
    h = tube_end + .016
    p = Part("ProbeNozzle", "dark"); lathe(p, E0, D, [(h, R[3]), (h + .008, .038), (h + .040, .038), (h + .045, .031), (h + .056, .031), (h + .061, .037), (h + .074, .037), (h + .078, .030)]); two.append(p)
    p = Part("ProbeTip", "steel"); lathe(p, E0, D, [(h + .076, .030), (lt - .018, .027), (lt - .006, .019), (lt, .008), (lt, 0)]); two.append(p)
    return [arm, tube, one, two]


def anim(names, kind, span, size, line):
    """One movement, with a soft start and stop"""
    vs = [0.0] + [span[0] + (span[1] - span[0]) * i / 8 for i in range(9)] + ([1.0] if span[1] < 1 else [])
    table = "".join("      <entry><ind>%.4f</ind><dep>%.4f</dep></entry>\n" % (v, size * share(v, span)) for v in vs)
    return ("  <animation>\n    <type>%s</type>\n" % kind + "".join("    <object-name>%s</object-name>\n" % n for n in names)
        + "    <property>%s</property>\n    <interpolation>\n%s    </interpolation>\n%s  </animation>\n" % (PROP, table, line))


def axis(at, d):
    a, b = at - d * .1, at + d * .1
    return "    <axis>\n      <x1-m>%.4f</x1-m><y1-m>%.4f</y1-m><z1-m>%.4f</z1-m>\n      <x2-m>%.4f</x2-m><y2-m>%.4f</y2-m><z2-m>%.4f</z2-m>\n    </axis>\n" % (*a, *b)


def main():
    groups = build()
    eng.OUT, eng.MATS = OUT, MATS
    eng.save("Probe.ac", sum(groups, []))
    n = [[p.name for p in g] for g in groups]
    along = "    <axis><x>%.5f</x><y>%.5f</y><z>%.5f</z></axis>\n" % tuple(D)
    out = ('<?xml version="1.0"?>\n<!-- Written by tools/airframe/build_probe.py: change it there. SimGear applies the later movements first -->\n'
        "<PropertyList>\n  <path>Probe.ac</path>\n"
        + anim(sum(n, []), "rotate", ARM, AN1, axis(P0, AX1)) + anim(sum(n[1:], []), "rotate", ELBOW, AN2, axis(E0, AX2))
        + anim(sum(n[2:], []), "translate", SLIDE1, STROKE, along) + anim(n[3], "translate", SLIDE2, STROKE, along) + "</PropertyList>\n")
    open(os.path.join(OUT, "Probe.xml"), "w").write(out)
    tip = pose(3, T0, 1.0)
    print("arm %.1f deg, elbow %.1f deg, tip out: forward %.3f, right %.3f, up %.3f m" % (AN1, AN2, -tip[0], tip[1], tip[2]))


if __name__ == "__main__":
    main()
