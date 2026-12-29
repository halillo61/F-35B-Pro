#!/usr/bin/env python3
"""Builds Nasal/displays/elevation-5min.dat, the coarse world elevation used by the PCD map beyond the loaded scenery.

Source: NOAA ETOPO1, ice surface, cell registered (public domain)
https://www.ngdc.noaa.gov/mgg/global/relief/ETOPO1/data/ice_surface/cell_registered/binary/etopo1_ice_c_i2.zip

usage: make_elevation.py etopo1_ice_c_i2.zip

Format: 2160 rows from 90 N to 90 S, 4320 columns from 180 W to 180 E, one byte per 5' cell (value at the cell centre).
byte = 128 + sign(h) * sqrt(|h|) * 1.35 with h in metres, sea clipped at -100 m.
"""
import os
import sys
import zipfile

import numpy as np

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../Nasal/displays/elevation-5min.dat")

with zipfile.ZipFile(sys.argv[1]) as f:
    raw = f.read(next(n for n in f.namelist() if n.endswith(".bin")))
z = np.frombuffer(raw, "<i2").reshape(10800, 21600)                  # north to south, 180 W to 180 E
b = z.reshape(2160, 5, 4320, 5).transpose(0, 2, 1, 3).reshape(2160, 4320, 25)
land = b > 0
n = land.sum(2)
high = np.where(land, b, 0).sum(2) / np.maximum(n, 1)
deep = np.where(land, 0, np.maximum(b, -100)).sum(2) / np.maximum(25 - n, 1)
h = np.where(n > 12, np.maximum(high, 2), np.minimum(deep, -2))       # the majority decides between land and sea
v = np.clip(np.rint(128 + np.sign(h) * np.sqrt(np.abs(h)) * 1.35), 0, 255).astype(np.uint8)
v.tofile(OUT)
print(OUT, v.shape, "land", round(float((v > 128).mean()), 3), "max", v.max())
