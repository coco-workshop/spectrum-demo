#!/bin/sh
# build.sh - build SPECTRUM.BIN with lwtools (lwasm).
#   LWASM  path to lwasm (default: lwasm on PATH, else the devenv build)
#   extra arguments go to lwasm, e.g.  sh build.sh -DNOMUSIC
# Output: build/SPECTRUM.BIN and build/spectrum.lst
# Licence: GPL-3.0-or-later
set -e
cd "$(dirname "$0")"
LWASM=${LWASM:-$(command -v lwasm || echo /home/claude/tools/src/lwtools-4.25/lwasm/lwasm)}
mkdir -p build
(cd src && python3 gen_tables.py)
"$LWASM" -9 --format=decb "$@" -o build/SPECTRUM.BIN --list=build/spectrum.lst src/spectrum.asm
ls -l build/SPECTRUM.BIN
