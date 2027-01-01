# Lift fan, bays, door interiors and landing gear

`python3 tools/airframe/build_bays.py` writes `Models/Airframe/`. It needs Python with Pillow and numpy.

| Output | Content |
|---|---|
| `Bays.ac` | Lift fan with two counter-rotating stages, exit vanes, bay walls, frames, pipes, ribs of all doors, and `BayHull`, the inner side of the fuselage skin (single sided, so it never shows outside) |
| `Bays.xml` | Movements. Those of the doors are copied from `Models/F-35B.xml` |
| `bay-lining.png` | Paint of the bays |

The script measures the bays and doors in `Models/F-35B.ac`. Run it again after changing a door, a hinge or a bay.

`python3 tools/airframe/build_gear.py` writes `Models/Gear.xml` and replaces the objects `gear2`, `gear6` (locking struts) and `gear7` (hinges) in `Models/Gear.ac`. The hinge, the angles and the shortening at the top of the script were fitted to the bays and shut doors; `scripts/check_invariants.py` fails if a folded part reaches through a door.

`python3 tools/airframe/build_probe.py` writes the refuelling probe, `Probe.ac` and `Probe.xml`, and prints the place of its tip for `systems/refuel` in `F-35B-Pro-set.xml`. It fits into the recess `fuel box`; the door `fuel top` moves in `Models/F-35B.xml`.

`python3 tools/airframe/build_tanker.py` writes the hose and the drogue of the tanker into `Models/Tanker`. The KC-130 itself comes from the data of FlightGear. The number of hose pieces and the place of the drogue are also in `Nasal/systems/refuel.nas`.

`python3 tools/airframe/paint_tanker.py` paints it for the US Marine Corps (`Models/Tanker/KC-130J-USMC.jpg`). Base: the picture of the KC-130 in the data of FlightGear by Emmanuel Baranger (GPL v2+).
