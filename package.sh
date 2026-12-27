#!/bin/sh
# Builds the savers and zips them for a release, into ./dist
set -eu
cd "$(dirname "$0")"
./build.sh
out="dist/win31-screen-savers"
rm -rf dist
mkdir -p "$out"
cp -R build/*.saver "$out/"
cp INSTALL.txt "$out/"
ditto -c -k --norsrc --noextattr --keepParent "$out" "$out.zip"
rm -rf "$out"
echo "built $out.zip"
