#!/bin/bash
# Rebuilds the F-35B cockpit: panel prints -> 3D model and textures (Blender) -> .ac / .png -> XML controls -> checks.
# usage: build.sh            full quality (about 25 minutes on 4 cores)
#        SC=.25 build.sh     quick draft for trying things out
set -e
cd "$(dirname "$0")"; export CK_WORK=${CK_WORK:-/tmp/f35-cockpit}
python3 decals.py
./runbake.sh pnl ctl tub seat
python3 fin.py
python3 genxml.py
python3 ../../scripts/check_invariants.py
