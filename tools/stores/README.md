# Stores, racks and pylons

`python3 tools/stores/build_stores.py` writes `Models/Payload/stores/` and `Models/Payload.xml`. It needs Python with Pillow and numpy.

| Output | Content |
|---|---|
| `AIM-120C.ac`, `AIM-9X.ac`, `GBU-12.ac`, `GBU-32.ac`, `GunPod.ac` | One model each at real size, origin on the axis at half length |
| `Racks.ac` | Wing pylons, wing tip launchers, bay racks and the launchers on the inner bay doors, in aircraft axes |
| `stores.png` | Paint and markings of all stores |
| `Payload.xml` | Position of every store on its station. Reads the door hinges from `Models/F-35B.xml` |

`HARDPOINTS` lists the stations. After a change adapt `/sim/weight[n]` in `F-35B-Pro-set.xml` and the point masses in `F-35B-jsbsim.xml`.
