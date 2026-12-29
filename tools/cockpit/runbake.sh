#!/bin/bash
# usage: runbake.sh tub seat ctl pnl     bakes the named textures (2 at a time); SC=.25 gives a quick draft
cd "$(dirname "$0")"; export CK_WORK=${CK_WORK:-/tmp/f35-cockpit}; mkdir -p "$CK_WORK"
printf '%s\n' "$@" | xargs -P 2 -I{} sh -c 'blender -b -t 2 -P bake.py -- ${SC:-1} {} > "$CK_WORK/log_{}" 2>&1'
