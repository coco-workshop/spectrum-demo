#!/bin/sh
# build.sh - build VISUAL.BIN with lwtools (lwasm).
#   LWASM  path to lwasm (default: lwasm on PATH, else the devenv build)
#   extra arguments go to lwasm, e.g.  sh build.sh -DNOMUSIC
# Output: build/VISUAL.BIN, build/VISUAL.DSK and build/visual.lst
# Licence: GPL-3.0-or-later
set -e
cd "$(dirname "$0")"
LWASM=${LWASM:-$(command -v lwasm || echo /home/claude/tools/src/lwtools-4.25/lwasm/lwasm)}
mkdir -p build
(cd src && python3 gen_tables.py)
"$LWASM" -9 --format=decb "$@" -o build/VISUAL.BIN --list=build/visual.lst src/visual.asm
python3 tools/mkdsk.py build/VISUAL.DSK build/VISUAL.BIN
ls -l build/VISUAL.BIN build/VISUAL.DSK
