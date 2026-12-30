# Cockpit generator

`build.sh` rebuilds the cockpit model, its textures and the clickable controls. It needs Blender and Python with Pillow, numpy and scipy. For a quick, low resolution run use `SC=.25 ./build.sh`.

| File | Content |
|---|---|
| `decals.py` | Panel print: lettering, screws, lines (1 pixel = 0.1 mm) |
| `parts.py` | Materials and basic parts: switch, knob, plate, guard |
| `model.py` | The whole cockpit: dimensions, positions, axes of movement |
| `bake.py`, `runbake.sh` | Bakes colour, wear and shading into the textures |
| `fin.py` | Writes the `.ac` and `.png` files (textures at half the baked size) and the lettering that lights up at night |
| `genxml.py` | Table of click actions and tooltips; writes them into the XML files |
| `prev.py` | Quick preview: `blender -b -P prev.py -- front,left,ped` |
| `orig/` | Parts of the first model that are used unchanged: display and its keys, seat, pedals |

Work files go to `$CK_WORK` (default `/tmp/f35-cockpit`).

After a rebuild run `tools/pngopt.py` on the new textures, it saves about 40 %.
