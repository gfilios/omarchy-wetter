#!/bin/bash
# Compiles the shaders after a change; needs qsb from the qt6-shadertools package.
set -e
cd "$(dirname "$0")/shaders"
qsb=${QSB:-$(command -v qsb || echo /usr/lib/qt6/bin/qsb)}
for f in *.frag; do "$qsb" --qt6 -o "$f.qsb" "$f"; done
