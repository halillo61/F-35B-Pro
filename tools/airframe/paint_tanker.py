#!/usr/bin/env python3
"""Paints the KC-130 of FlightGear's data as a tanker of the US Marine Corps: Models/Tanker/KC-130J-USMC.jpg.

Run from anywhere: python3 tools/airframe/paint_tanker.py [folder of the FlightGear data]
Base: Models/Geometry/KC-130/texture.jpg by Emmanuel Baranger (GPL v2+). His name stays in the unused part of the picture.
All places are given in pixels of a 1600 x 1600 picture. u to the right is aft on the left side of the fuselage and of the fin,
forward on the right side; on both wing pictures up is forward.
"""
import math, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = sys.argv[1] if len(sys.argv) > 1 else "/usr/share/flightgear/data"
SIZE, K = 2048, 2048 / 1600
DARK = (74, 79, 84)
FONT = "/usr/share/fonts/liberation/LiberationSans-Bold.ttf"
OLD = [(1090, 62, 1154, 126), (440, 322, 504, 386), (219, 599, 285, 663), (979, 596, 1043, 660),      # roundels
       (906, 86, 996, 112), (606, 355, 696, 381), (884, 616, 974, 642), (286, 821, 376, 847),         # registration
       (780, 976, 824, 1006), (992, 976, 1036, 1006)]


def clean(im):
    """Fills the old markings from the paint around them and gives them its grain"""
    a = np.asarray(im, float)
    m = Image.new("L", im.size, 255)
    d = ImageDraw.Draw(m)
    for b in OLD: d.rectangle([v * K for v in b], fill=0)
    w = np.asarray(m, float)[..., None] / 255
    f = np.fft.rfftfreq(im.width)[None, :] ** 2 + np.fft.fftfreq(im.height)[:, None] ** 2

    def smooth(q, r):      # Gaussian blur
        g = np.exp(-2 * (math.pi * r) ** 2 * f)
        return np.stack([np.fft.irfft2(np.fft.rfft2(q[..., i]) * g, q.shape[:2]) for i in range(q.shape[2])], 2)
    fill = np.zeros_like(a)
    have = np.zeros(w.shape)
    for r in (8, 20, 45):      # the nearest paint that reaches the place
        n = smooth(w, r)
        new = (have == 0) & (n > 0.02)
        fill = np.where(new, smooth(a * w, r) / np.maximum(n, 1e-6), fill)
        have = np.maximum(have, new)
    grain = np.random.default_rng(4).normal(0, 1.3, w.shape)
    return a * w + (fill + grain) * (1 - w)


def put(im, layer, at, turn=0):
    layer = layer.rotate(turn, expand=True, resample=Image.BICUBIC)
    im.paste(layer, (int(at[0] * K - layer.width / 2), int(at[1] * K - layer.height / 2)), layer)


def text(s, height):
    """height of the capitals in pixels of the picture"""
    f = ImageFont.truetype(FONT, int(height * 4 / 0.729))
    b = f.getbbox(s)
    t = Image.new("RGBA", (b[2] - b[0] + 16, b[3] - b[1] + 16), DARK + (0,))
    ImageDraw.Draw(t).text((8 - b[0], 8 - b[1]), s, font=f, fill=DARK + (235,))
    return t.resize((t.width // 4, t.height // 4), Image.LANCZOS)


def insignia(r):
    """Low visibility star and bars, r = radius of the disc in pixels of the picture"""
    q = 8
    R = r * q
    w, h = int(4.3 * R), int(2.3 * R)
    a = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(a)
    cx, cy = w / 2, h / 2
    e = R / 8
    d.rectangle([cx - 2 * R, cy - R / 4 - e, cx + 2 * R, cy + R / 4 + e + R / 8], fill=235)       # border
    d.ellipse([cx - R - e / 2, cy - R - e / 2, cx + R + e / 2, cy + R + e / 2], fill=235)
    for s in (-1, 1):                                                                            # bars with their stripe
        x = sorted((cx + s * (R + e), cx + s * (2 * R - e)))
        d.rectangle([x[0], cy - R / 4, x[1], cy - R / 12 + e / 4], fill=0)
        d.rectangle([x[0], cy + R / 12 + e / 4, x[1], cy + R / 4 + R / 8], fill=0)
    p = [(cx + R * .97 * k * math.sin(math.pi * i / 5), cy - R * .97 * k * math.cos(math.pi * i / 5)) for i, k in ((i, 1 if i % 2 == 0 else .382) for i in range(10))]
    d.polygon(p, fill=0)
    a = a.resize((w // q, h // q), Image.LANCZOS)
    t = Image.new("RGBA", a.size, DARK + (0,))
    t.putalpha(a)
    return t


def main():
    im = Image.open(os.path.join(DATA, "Models/Geometry/KC-130/texture.jpg")).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)
    a = clean(im) * np.array([1.17, 1.06, 1.11])       # from the green grey to the neutral grey of the Marines
    im = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))
    for star, name, unit, nose in (((1122, 96), (985, 100), (985, 126), (232, 116)), ((472, 357), (626, 364), (626, 390), (1362, 380))):
        put(im, insignia(27), star)
        put(im, text("MARINES", 25), name)
        put(im, text("VMGR-152", 11), unit)
        put(im, text("926", 17), nose)
    put(im, insignia(36), (262, 625))                  # upper side of the left wing, lower side of the right wing
    put(im, text("MARINES", 46), (1010, 625))
    put(im, insignia(36), (190, 822))
    put(im, text("MARINES", 46), (1080, 822))
    for x in (812, 1005):
        put(im, text("QD", 42), (x, 1062))
        put(im, text("7926", 13), (x, 1106))
    im.save(os.path.join(HERE, "..", "..", "Models", "Tanker", "KC-130J-USMC.jpg"), quality=90)


if __name__ == "__main__":
    main()
