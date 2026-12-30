# Engine generator

`python3 tools/engine/build_engine.py` writes the exhaust section of the F135 into `Models/Engine/`. It needs Python with Pillow and numpy.

| Output | Content |
|---|---|
| `F35-Engine-Core.ac` | Casing, liner, last turbine stage, guide vanes, flame holder |
| `F35-Swivel-A/B/C.ac` | The three parts of the swivel duct, with pipes and struts on the last one |
| `F35-Swivel-A/B/C.xml` | Nesting and the angle tables of bearings 2 and 3 |
| `engine-duct.png` | Texture: outer shell in the upper half, liner in the lower half |

The table for bearing 1 is printed; it belongs in `Models/Engine.xml`. The nozzle petals (`F35-Nozzle*`) are separate files and are not touched.

After a rebuild run `tools/pngopt.py` on the new textures, it saves about 40 %.
