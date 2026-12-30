"""Where every texel of the paint texture sits on the aircraft: position, normal and object, from Models/F-35B.ac."""
import os
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def read(path, texture="USMC_VMFA-121.png"):
    """List of (object, points n×3 (x aft, y right, z up), uv n×3×2) triangles that carry the paint texture."""
    out, name, tex, loc, verts = [], "", "", np.zeros(3), None
    lines = open(path, errors="replace").read().split("\n")
    i = 0
    while i < len(lines):
        w = lines[i].split()
        k = w[0] if w else ""
        if k == "OBJECT":
            name, tex, loc = "", "", np.zeros(3)
        elif k == "name":
            name = lines[i][5:].strip().strip('"')
        elif k == "texture":
            tex = lines[i][8:].strip().strip('"')
        elif k == "loc":
            loc = np.array([float(q) for q in w[1:4]])
        elif k == "numvert":
            n = int(w[1])
            v = np.array([[float(q) for q in s.split()[:3]] for s in lines[i + 1:i + 1 + n]]).reshape(-1, 3) + loc
            verts = np.c_[v[:, 0], -v[:, 2], v[:, 1]]
            i += n
        elif k == "refs":
            n = int(w[1])
            r = [s.split() for s in lines[i + 1:i + 1 + n]]
            i += n
            if tex.endswith(texture):
                p = verts[[int(q[0]) for q in r]]
                t = np.array([[float(q[1]), float(q[2])] for q in r])
                for j in range(1, n - 1):
                    out.append((name, p[[0, j, j + 1]], t[[0, j, j + 1]]))
        i += 1
    return out


def bake(size):
    """pos (size²×3), nrm (size²×3), obj (size², index into names, -1 empty), names."""
    tris = read(os.path.join(ROOT, "Models", "F-35B.ac"))
    names = sorted({t[0] for t in tris})
    pos = np.zeros((size, size, 3), np.float32)
    nrm = np.zeros((size, size, 3), np.float32)
    obj = np.full((size, size), -1, np.int16)
    over = 0
    for name, p, uv in tris:
        n = np.cross(p[1] - p[0], p[2] - p[0])
        a = np.linalg.norm(n)
        q = np.c_[uv[:, 0], 1 - uv[:, 1]] * size - .5
        den = (q[1, 0] - q[0, 0]) * (q[2, 1] - q[0, 1]) - (q[1, 1] - q[0, 1]) * (q[2, 0] - q[0, 0])
        if a < 1e-10 or abs(den) < 1e-6:
            continue
        lo = np.maximum(np.floor(q.min(0) - 1), 0).astype(int)
        hi = np.minimum(np.ceil(q.max(0) + 1), size - 1).astype(int)
        gx, gy = np.meshgrid(np.arange(lo[0], hi[0] + 1), np.arange(lo[1], hi[1] + 1))
        s = ((gx - q[0, 0]) * (q[2, 1] - q[0, 1]) - (gy - q[0, 1]) * (q[2, 0] - q[0, 0])) / den
        t = ((q[1, 0] - q[0, 0]) * (gy - q[0, 1]) - (q[1, 1] - q[0, 1]) * (gx - q[0, 0])) / den
        m = (s >= -1e-4) & (t >= -1e-4) & (s + t <= 1.0001)
        y, x, s, t = gy[m], gx[m], s[m][:, None], t[m][:, None]
        over += int((obj[y, x] >= 0).sum())
        pos[y, x] = p[0] + s * (p[1] - p[0]) + t * (p[2] - p[0])
        nrm[y, x] = n / a
        obj[y, x] = names.index(name)
    return pos, nrm, obj, names, over
