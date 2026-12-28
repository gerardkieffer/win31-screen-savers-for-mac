#!/bin/sh
# Builds the four .saver bundles and the preview tool into ./build
set -eu
cd "$(dirname "$0")"
rm -rf build
mkdir -p build

target="$(uname -m)-apple-macos13.0"

for name in Starfield Mystify FlyingWindows Marquee; do
    lower=$(echo "$name" | tr '[:upper:]' '[:lower:]')
    bundle="build/$name.saver/Contents"
    title=$name
    [ "$name" = FlyingWindows ] && title="Flying Windows"
    mkdir -p "$bundle/MacOS"
    # One binary for Apple silicon and Intel.
    for arch in arm64 x86_64; do
        xcrun swiftc -swift-version 5 -O -target "$arch-apple-macos13.0" -module-name "$name" \
            -emit-library -Xlinker -bundle \
            -o "build/$name.$arch" Common/*.swift "$name"/*.swift
    done
    lipo -create "build/$name.arm64" "build/$name.x86_64" -output "$bundle/MacOS/$name"
    rm "build/$name.arm64" "build/$name.x86_64"
    strip -x "$bundle/MacOS/$name"
    cat > "$bundle/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>$title (Windows 3.1)</string>
    <key>CFBundleIdentifier</key><string>local.win31.$lower</string>
    <key>CFBundleExecutable</key><string>$name</string>
    <key>CFBundlePackageType</key><string>BNDL</string>
    <key>CFBundleShortVersionString</key><string>1.0.1</string>
    <key>CFBundleVersion</key><string>2</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>NSPrincipalClass</key><string>${name}SaverView</string>
</dict>
</plist>
EOF
    codesign --force --sign - "build/$name.saver"
    echo "built build/$name.saver"
done

xcrun swiftc -swift-version 5 -O -target "$target" -o build/preview Tools/preview.swift
echo "built build/preview"
