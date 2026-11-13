#!/bin/sh
# Recompile every .frag here to the .qsb Qt's ShaderEffect loads.
cd "$(dirname "$0")" || exit 1
for f in *.frag; do
    /usr/lib/qt6/bin/qsb --glsl "100es,120,150" --hlsl 50 --msl 12 -o "$f.qsb" "$f" || exit 1
done
