#!/bin/sh
# Builds "Basilisk Launcher.app" next to this script.
# Needs only the Xcode command line tools:  xcode-select --install
set -eu
cd "$(dirname "$0")"

APP="build/Basilisk Launcher.app"
MIN_MACOS=13.0
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/obj

for ARCH in arm64 x86_64; do
    echo "Compiling for $ARCH..."
    swiftc -O -parse-as-library \
        -target "$ARCH-apple-macos$MIN_MACOS" \
        -module-name BasiliskLauncher \
        Sources/*.swift \
        -o "build/obj/BasiliskLauncher-$ARCH"
done
lipo -create build/obj/BasiliskLauncher-arm64 build/obj/BasiliskLauncher-x86_64 \
    -output "$APP/Contents/MacOS/BasiliskLauncher"
cp Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP" >/dev/null
rm -rf build/obj

echo "Built $PWD/$APP"
echo "Run it with:  open \"$PWD/$APP\""
