# Lift fan, bays and door interiors

`python3 tools/airframe/build_bays.py` writes `Models/Airframe/`. It needs Python with Pillow and numpy.

| Output | Content |
|---|---|
| `Bays.ac` | Lift fan with two counter-rotating stages, exit vanes, bay walls, frames, pipes, ribs of all doors, and `BayHull`, the inner side of the fuselage skin (single sided, so it never shows outside) |
| `Bays.xml` | Movements. Those of the doors are copied from `Models/F-35B.xml` |
| `bay-lining.png` | Paint of the bays |

The script measures the bays and doors in `Models/F-35B.ac`. Run it again after changing a door, a hinge or a bay.
