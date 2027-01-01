#!/usr/bin/env python3
"""Builds the hose and the drogue of the tanker: Models/Tanker/Hose.ac, Drogue.ac and Tanker.xml.

Run from anywhere: python3 tools/airframe/build_tanker.py
The aircraft itself is the KC-130 of FlightGear's own data, without its stiff hoses. Our hose is a chain of straight pieces;
Nasal/systems/refuel.nas places them (f35/tanker/hose[n]) and Systems/tanker.xml places the tanker and the drogue.
Model axes: x aft, y right, z up (metres). The middle of the drogue, where the tip of the probe sits, is its zero point.
"""
import math, os, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_probe as probe
from build_probe import eng, lathe, unit
from build_engine import Part

OUT = os.path.join(HERE, "..", "..", "Models", "Tanker")
PIECES = 14
HOSE_R = 0.045
MOUTH, MOUTH_R = 0.52, 0.36      # of the basket, behind the zero point
RIBS = 24
AFT = np.array([1.0, 0, 0])
MATS = [
    ("rubber", (0.07, 0.07, 0.075), 0.5, 0.0, 0.12, 12),
    ("steel", (0.55, 0.55, 0.56), 0.55, 0.0, 0.50, 48),
    ("rib", (0.42, 0.43, 0.44), 0.55, 0.0, 0.35, 32),
    ("cloth", (0.80, 0.79, 0.74), 0.60, 0.0, 0.05, 8),
    ("light", (0.55, 0.95, 0.55), 0.60, 0.35, 0.10, 8),
]


def hose():
    out = []
    for i in range(PIECES):
        p = Part("Hose%d" % i, "rubber")
        # a little longer than 1 with round ends: no gap where two pieces meet at an angle
        lathe(p, np.zeros(3), AFT, [(-.02, 0), (-.015, HOSE_R * .7), (0, HOSE_R), (1, HOSE_R), (1.015, HOSE_R * .7), (1.02, 0)])
        out.append(p)
    return out


def round_at(x, r, t):
    return np.array([x, r * math.cos(t), r * math.sin(t)])


def drogue():
    c = Part("DrogueCoupling", "steel")
    lathe(c, np.zeros(3), AFT, [(-.34, 0), (-.34, .055), (-.30, .062), (-.20, .062), (-.19, .078), (-.03, .078), (-.02, .070), (.03, .066), (.03, .040), (-.01, .034), (-.01, 0)])
    ribs = Part("DrogueRibs", "rib")
    for i in range(RIBS):
        t = 2 * math.pi * i / RIBS
        side = np.array([0, -math.sin(t), math.cos(t)])
        pts = [(-.04, .078), (.10, .135), (.28, .235), (MOUTH, MOUTH_R)]
        rings = []
        for x, r in pts:
            w = .010 + .016 * (x + .04) / (MOUTH + .04)
            at, n = round_at(x, r, t), np.array([-.5, .87 * math.cos(t), .87 * math.sin(t)])
            rings.append([at + side * w, at + n * .006, at - side * w, at - n * .006])
        ribs.loft(rings)
    cloth = Part("DrogueCanopy", "cloth")
    for x0, r0, x1, r1 in ((MOUTH - .10, MOUTH_R - .035, MOUTH, MOUTH_R + .030),):
        cloth.loft([[round_at(x, r, 2 * math.pi * k / 48) for k in range(48)] for x, r in ((x0, r0), (x0 + .03, r0 + .035), (x1, r1), (x1 + .012, r1 - .012), (x1, r1 - .026), (x0, r0))])
    ring = Part("DrogueRing", "rib")
    ring.loft([[round_at(x, r, 2 * math.pi * k / 48) for k in range(48)] for x, r in ((.27, .236), (.28, .243), (.29, .246), (.28, .232), (.27, .236))])
    light = Part("DrogueLights", "light")
    for i in range(12):
        t = 2 * math.pi * (i + .5) / 12
        light.box(round_at(MOUTH + .008, MOUTH_R + .004, t), [AFT, (0, math.cos(t), math.sin(t)), (0, -math.sin(t), math.cos(t))], (.008, .010, .022))
    return [c, ribs, cloth, ring, light]


def move(names, prop, axis, kind="translate", factor=None):
    n = "".join("    <object-name>%s</object-name>\n" % q for q in names)
    f = "    <factor>%s</factor>\n" % factor if factor else ""
    c = "    <center><x-m>0</x-m><y-m>0</y-m><z-m>0</z-m></center>\n" if kind == "rotate" else ""
    return ("  <animation>\n    <type>%s</type>\n%s    <property>%s</property>\n%s%s    <axis><x>%d</x><y>%d</y><z>%d</z></axis>\n  </animation>\n" % (kind, n, prop, f, c, *axis))


X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)


def place(names, base, a=("x-m", "y-m", "z-m", "yaw-deg", "pitch-deg", "roll-deg")):
    """Place, then heading to the right, nose up, right wing down"""
    s = "".join(move(names, base + p, x) for p, x in zip(a[:3], (X, Y, Z)))
    for p, x in zip(a[3:], ((0, 0, -1), Y, (-1, 0, 0))): s += move(names, base + p, x, "rotate")
    return s


# The parts of the KC-130 that have its main picture; ours comes from paint_tanker.py
PAINTED = """aileronD aileronG ailes antennes baieB baieH caches derive direction echappes
fuselage moteurs porteA porteA1 porteA2 porteBD porteBG porteroueD1 porteroueD2 porteroueG1
porteroueG2 profondeur reservoirs trappeD1 trappeD2 trappeG1 trappeG2 trous voletD1 voletD2
voletG1 voletG2""".split()

HEAD = '<?xml version="1.0"?>\n<!-- Written by tools/airframe/build_tanker.py: change it there. SimGear applies the later movements first -->\n<PropertyList>\n'


NIGHT = "<condition><greater-than><property>/sim/time/sun-angle-rad</property><value>1.50</value></greater-than></condition>"


def lights():
    """Position lights and two floodlights on the tailplane, one for the hose and one for the wing. The lights of the original
    model need properties of its own electrical system, so they stay dark here"""
    out = HEAD
    for f, at in (("RedLight", (-.235, -20.146, 4.208)), ("GreenLight", (-.235, 20.146, 4.208)), ("WhiteLight", (16.5, 0, 4.1))):
        out += "  <model>\n    <path>Aircraft/F-35B-Pro/Models/Tanker/%s.xml</path>\n    <offsets><x-m>%s</x-m><y-m>%s</y-m><z-m>%s</z-m></offsets>\n    %s\n  </model>\n" % (f, *at, NIGHT)
        open(os.path.join(OUT, f + ".xml"), "w").write(HEAD + "  <path>Models/Geometry/KC-130/light/%s.ac</path>\n" % f
            + "  <animation><type>noshadow</type><object-name>Light</object-name></animation>\n  <animation><type>alpha-test</type><alpha-factor>0.01</alpha-factor></animation>\n"
            + "  <animation><type>billboard</type><object-name>Light</object-name><spherical type=\"bool\">true</spherical></animation>\n"
            + "  <animation><type>material</type><object-name>Light</object-name><emission><red>1</red><green>1</green><blue>1</blue></emission></animation>\n"
            + "  <animation><type>dist-scale</type><object-name>Light</object-name><interpolation><entry><ind>0</ind><dep>0.25</dep></entry><entry><ind>20</ind><dep>0.5</dep></entry><entry><ind>1500</ind><dep>5</dep></entry><entry><ind>6000</ind><dep>12</dep></entry></interpolation></animation>\n</PropertyList>\n")
    for name, at, to, size in (("Hose", (14.0, -7.5, 3.9), (24.0, -12.8, -3.1), 1.0), ("Wing", (13.2, -5.0, 3.8), (2.0, -9.0, 2.6), 0.7)):
        rgb = lambda k: "".join("<%s>%.2f</%s>" % (c, v * k, c) for c, v in zip("rgb", (1.0, .93, .80))) + "<a>1</a>"
        out += ("  <light>\n    <name>Tanker%sLight</name>\n    <type>spot</type>\n    <position><x-m>%s</x-m><y-m>%s</y-m><z-m>%s</z-m></position>\n" % (name, *at)
            + "    <direction><lookat-x-m>%s</lookat-x-m><lookat-y-m>%s</lookat-y-m><lookat-z-m>%s</lookat-z-m></direction>\n" % to
            + "    <ambient>%s</ambient>\n    <diffuse>%s</diffuse>\n    <specular>%s</specular>\n" % (rgb(.1 * size), rgb(size), rgb(.4 * size))
            + "    <attenuation><c>1.0</c><l>0.01</l><q>0.001</q></attenuation>\n    <spot-exponent>4</spot-exponent>\n    <spot-cutoff>50</spot-cutoff>\n    <range-m>60</range-m>\n"
            + "    <dim-factor>\n      <expression><product><property>/f35/tanker/lights</property><value>1</value></product></expression>\n    </dim-factor>\n  </light>\n")
    return out + "</PropertyList>\n"


def main():
    os.makedirs(OUT, exist_ok=True)
    eng.OUT, eng.MATS = OUT, MATS
    eng.save("Hose.ac", hose())
    d = drogue()
    eng.save("Drogue.ac", d)
    s = HEAD + "  <path>Hose.ac</path>\n"
    for i in range(PIECES):
        n, b = ["Hose%d" % i], "f35/tanker/hose[%d]/" % i
        s += place(n, b, ("x-m", "y-m", "z-m", "yaw-deg", "pitch-deg"))
        s += "  <animation>\n    <type>scale</type>\n    <object-name>Hose%d</object-name>\n    <x-min>0.001</x-min>\n    <x-factor>1</x-factor>\n    <property>%slength-m</property>\n    <y-factor>0</y-factor><y-offset>1</y-offset>\n    <z-factor>0</z-factor><z-offset>1</z-offset>\n    <center><x-m>0</x-m><y-m>0</y-m><z-m>0</z-m></center>\n  </animation>\n" % (i, b)
    open(os.path.join(OUT, "Hose.xml"), "w").write(s + "</PropertyList>\n")
    names = [p.name for p in d]
    s = HEAD + "  <path>Drogue.ac</path>\n" + place(names, "f35/tanker/drogue-", ("x-m", "y-m", "z-m")) + place(names, "fdm/jsbsim/fcs/aar/hose-", ("x-m", "y-m", "z-m"))
    open(os.path.join(OUT, "Drogue.xml"), "w").write(s + "</PropertyList>\n")
    # The stiff hoses of the original model are hidden
    s = HEAD + "  <path>Models/Geometry/KC-130/KC-130.xml</path>\n  <animation>\n    <type>select</type>\n    <object-name>Hose</object-name>\n    <object-name>Drogue</object-name>\n    <condition><equals><value>0</value><value>1</value></equals></condition>\n  </animation>\n"
    s += "  <animation>\n    <type>material</type>\n" + "".join("    <object-name>%s</object-name>\n" % n for n in PAINTED) + "    <property-base>f35/tanker</property-base>\n    <texture-prop>texture</texture-prop>\n    <texture>KC-130J-USMC.jpg</texture>\n  </animation>\n"
    open(os.path.join(OUT, "Aircraft.xml"), "w").write(s + "</PropertyList>\n")
    open(os.path.join(OUT, "Lights.xml"), "w").write(lights())
    parts = ("Aircraft", "Hose", "Drogue", "Lights")
    s = HEAD + "".join("  <model>\n    <name>Tanker%s</name>\n    <path>Aircraft/F-35B-Pro/Models/Tanker/%s.xml</path>\n  </model>\n" % (f, f) for f in parts)
    # with names: without them SimGear applies the movements in the opposite order
    s += place(["Tanker" + f for f in parts], "fdm/jsbsim/fcs/aar/body-")
    open(os.path.join(OUT, "Tanker.xml"), "w").write(s + "</PropertyList>\n")


if __name__ == "__main__":
    main()
