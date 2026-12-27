#!/bin/sh
# Runs a screen saver in a window, building first if needed.
#   ./preview.sh [Starfield|Mystify|FlyingWindows|Marquee]
set -eu
cd "$(dirname "$0")"
name=${1:-Starfield}
case $name in
    Starfield|Mystify|FlyingWindows|Marquee) ;;
    *) echo "usage: $0 [Starfield|Mystify|FlyingWindows|Marquee]" >&2; exit 1 ;;
esac
[ -x build/preview ] && [ -d "build/$name.saver" ] || ./build.sh
exec ./build/preview "build/$name.saver"
