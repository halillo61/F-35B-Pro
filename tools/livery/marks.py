"""Block lettering and insignia as greyscale masks. All shapes are drawn here, no font files needed."""
import numpy as np
from PIL import Image, ImageDraw

# Strokes on a 4 × 6 grid, y up, corners cut at 45 degrees
G = {
    "0": ["1,0 3,0 4,1 4,5 3,6 1,6 0,5 0,1 1,0"], "1": ["1,5 2,6 2,0", "1,0 3,0"], "2": ["0,5 1,6 3,6 4,5 4,4 0,1 0,0 4,0"],
    "3": ["0,5 1,6 3,6 4,5 4,4 3,3 4,2 4,1 3,0 1,0 0,1", "1.5,3 3,3"], "4": ["3,0 3,6 0,2 4,2"],
    "5": ["4,6 0,6 0,3.5 3,3.5 4,2.5 4,1 3,0 1,0 0,1"], "6": ["4,5 3,6 1,6 0,5 0,1 1,0 3,0 4,1 4,2.4 3,3.4 0,3.4"],
    "7": ["0,6 4,6 4,5 1.5,0"], "8": ["1,3 0,4 0,5 1,6 3,6 4,5 4,4 3,3 1,3 0,2 0,1 1,0 3,0 4,1 4,2 3,3"],
    "9": ["0,1 1,0 3,0 4,1 4,5 3,6 1,6 0,5 0,3.6 1,2.6 4,2.6"],
    "A": ["0,0 0,4.5 1.5,6 2.5,6 4,4.5 4,0", "0,2.4 4,2.4"], "B": ["0,0 0,6 3,6 4,5 4,4 3,3.1 4,2.2 4,1 3,0 0,0", "0,3.1 3,3.1"],
    "C": ["4,5 3,6 1,6 0,5 0,1 1,0 3,0 4,1"], "D": ["0,0 0,6 2.8,6 4,4.8 4,1.2 2.8,0 0,0"], "E": ["4,6 0,6 0,0 4,0", "0,3.1 3,3.1"],
    "F": ["4,6 0,6 0,0", "0,3.1 3,3.1"], "G": ["4,5 3,6 1,6 0,5 0,1 1,0 3,0 4,1 4,2.8 2.4,2.8"], "H": ["0,0 0,6", "4,0 4,6", "0,3 4,3"],
    "I": ["2,0 2,6"], "J": ["4,6 4,1 3,0 1,0 0,1"], "K": ["0,0 0,6", "4,6 0,2.4", "1.5,3.7 4,0"], "L": ["0,6 0,0 4,0"],
    "M": ["0,0 0,6 2,3 4,6 4,0"], "N": ["0,0 0,6 4,0 4,6"], "O": ["1,0 3,0 4,1 4,5 3,6 1,6 0,5 0,1 1,0"],
    "Q": ["1,0 3,0 4,1 4,5 3,6 1,6 0,5 0,1 1,0", "2.4,1.8 4,0"],
    "P": ["0,0 0,6 3,6 4,5 4,3.8 3,2.8 0,2.8"], "R": ["0,0 0,6 3,6 4,5 4,3.8 3,2.8 0,2.8", "2,2.8 4,0"],
    "S": ["4,5 3,6 1,6 0,5 0,4 1,3.1 3,3.1 4,2.2 4,1 3,0 1,0 0,1"], "T": ["0,6 4,6", "2,6 2,0"], "U": ["0,6 0,1 1,0 3,0 4,1 4,6"],
    "V": ["0,6 2,0 4,6"], "W": ["0,6 1,0 2,3.4 3,0 4,6"], "X": ["0,0 4,6", "0,6 4,0"], "Y": ["0,6 2,3 4,6", "2,3 2,0"], "Z": ["0,6 4,6 0,0 4,0"],
    "-": ["0.8,3 3.2,3"], ".": ["1.8,0 2.2,0"], "/": ["0,0 4,6"], " ": [],
}


def text(s, px=96, weight=.95):
    """Mask of a line of text; the picture is as high as the letters."""
    k = px / (6 + weight)
    w = int(k * (len(s) * (4 + weight + .9) - .9)) + 1
    im = Image.new("L", (w * 2, px * 2), 0)
    d = ImageDraw.Draw(im)
    r = weight * k
    for i, c in enumerate(s):
        x0 = (i * (4 + weight + .9) + weight / 2) * k * 2
        for st in G[c]:
            p = [(x0 + float(a) * k * 2, (6 + weight / 2 - float(b)) * k * 2) for a, b in (q.split(",") for q in st.split())]
            d.line(p, fill=255, width=max(1, int(r * 2)), joint="curve")
            for x, y in (p[0], p[-1]):
                d.rectangle([x - r, y - r, x + r, y + r], fill=255)
    return im.resize((w, px), Image.LANCZOS)


def lines(rows, px=40, weight=.95):
    """Several centred lines of small stencil text."""
    t = [text(r, px, weight) for r in rows]
    w = max(q.width for q in t)
    im = Image.new("L", (w, int(px * 1.5 * len(t))), 0)
    for i, q in enumerate(t):
        im.paste(q, ((w - q.width) // 2, int(px * 1.5 * i)))
    return im


def _canvas(w, h):
    im = Image.new("L", (w * 2, h * 2), 0)
    return im, ImageDraw.Draw(im)


def star(px=512):
    """Low visibility star and bars, 2 : 1."""
    im, d = _canvas(px, px // 2)
    r = px / 2                      # radius of the disc in the doubled picture
    cx, cy = px, px / 2
    d.rectangle([cx - 2 * r + 2, cy - r / 4, cx + 2 * r - 2, cy + r / 4], fill=255)
    e = r / 8
    for s in (-1, 1):
        a, b = sorted((cx + s * r * .9, cx + s * (2 * r - e - 2)))
        d.rectangle([a, cy - r / 4 + e * .7, b, cy + r / 4 - e * .7], fill=0)
        d.rectangle([a, cy - r / 16, b, cy + r / 16], fill=255)
    d.ellipse([cx - r + 1, cy - r + 1, cx + r - 1, cy + r - 1], fill=255)
    p = []
    for i in range(10):
        q = r * (.90 if i % 2 == 0 else .90 * .382)
        a = np.pi * (i / 5 - .5)
        p.append((cx + q * np.cos(a), cy + q * np.sin(a)))
    d.polygon(p, fill=0)
    return im.resize((px, px // 2), Image.LANCZOS)


def disc(px=512, r0=0.0, r1=1.0):
    im, d = _canvas(px, px)
    d.ellipse([px - px * r1, px - px * r1, px + px * r1 - 1, px + px * r1 - 1], fill=255)
    if r0:
        d.ellipse([px - px * r0, px - px * r0, px + px * r0, px + px * r0], fill=0)
    return im.resize((px, px), Image.LANCZOS)


def poly(points, px=512, holes=()):
    """Polygon with corners in 0..1, y up."""
    im, d = _canvas(px, px)
    f = lambda q: [(x * 2 * px, (1 - y) * 2 * px) for x, y in q]
    d.polygon(f(points), fill=255)
    for h in holes:
        d.polygon(f(h), fill=0)
    return im.resize((px, px), Image.LANCZOS)


def knight():
    """Helmet with a plume, facing left."""
    return poly([(.18, .16), (.40, .04), (.72, .10), (.78, .40), (.80, .62), (.98, .50), (.94, .74), (.80, .90), (.58, .98), (.50, .86), (.34, .80), (.22, .66),
                 (.18, .52), (.08, .46), (.18, .38)], 512,
                [[(.12, .47), (.56, .56), (.56, .50), (.18, .42)], [(.26, .34), (.30, .35), (.30, .16), (.26, .17)], [(.35, .36), (.39, .37), (.39, .12), (.35, .13)],
                 [(.44, .38), (.48, .39), (.48, .12), (.44, .11)], [(.60, .16), (.63, .16), (.66, .76), (.63, .77)]])


def flash():
    """Lightning flash, top right to bottom left."""
    return poly([(.72, 1), (.30, .52), (.50, .55), (.14, 0), (.74, .63), (.52, .60), (.95, 1)])


def intake_v(px=1024):
    """Jet intake warning: open towards the nose (left), text inside both legs."""
    im, d = _canvas(px, px // 2)
    W, H = 2 * px, px
    t = .30 * H
    d.polygon([(0, 0), (W - 1, H / 2), (0, H - 1), (0, H - t), (W * .66, H / 2), (0, t)], fill=255)
    im = im.resize((px, px // 2), Image.LANCZOS)
    a = np.degrees(np.arctan2(.35 * px / 2 * 1.0, .83 * px))
    for s, words in ((1, "DANGER"), (-1, "JET INTAKE")):
        q = text(words, int(.075 * px / 2 * 1.35)).rotate(-s * 13.5, expand=True, resample=Image.BICUBIC)
        x, y = int(px * .36 - q.width / 2), int(px / 4 - s * px / 4 * .52 - q.height / 2)
        im.paste(0, (x, y), q)
    return im


def seat():
    """Ejection seat triangle, point down."""
    return poly([(0, .95), (1, .95), (.5, .05)], 256, [[(.17, .86), (.83, .86), (.5, .26)]])


def rescue():
    im, d = _canvas(420, 110)
    d.polygon([(0, 110), (90, 4), (90, 50), (836, 50), (836, 170), (90, 170), (90, 216)], outline=255, width=10)
    im = im.resize((420, 110), Image.LANCZOS)
    t = text("RESCUE", 40)
    im.paste(t, (110, 35))
    return im
