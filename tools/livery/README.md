# Liveries

`python3 tools/livery/build_liveries.py` paints the textures and XML files in `Models/Liveries/`, 4096 × 4096, in about three minutes.
It needs Python with numpy, scipy and Pillow.

| File | Content |
|---|---|
| `bake.py` | Reads `Models/F-35B.ac` and finds the place on the aircraft of every texel |
| `marks.py` | Block lettering, star, helmet, flash, warning signs |
| `build_liveries.py` | Seams, edge bands, grime, repair patches and the markings of each aircraft |

Everything is laid out in metres on the aircraft: x aft, y right, z up. A seam or a letter that crosses two parts of the texture stays in one piece.

- Quick trial: `--size 2048 --only 501 --out /tmp`
- A new livery: write a function like `vmfa121()` and add it to `LIVERIES`.
- `--relief --size 2048` writes `Models/Effects/HaveGlass/normalmap.png`, the raised coating strips and door grooves. All liveries share it.

Run both again after changing the airframe mesh or its texture coordinates.

After a rebuild run `tools/pngopt.py` on the new textures, it saves about 40 %.
