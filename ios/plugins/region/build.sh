#!/bin/sh
# Builds region.xcframework (device arm64 + simulator arm64/x86_64) from
# src/region.mm. Needs Xcode. Run from anywhere: sh ios/plugins/region/build.sh
set -eu

here="$(cd "$(dirname "$0")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
min_ios=15.0

build() { # sdk arch target-suffix out-dir
	mkdir -p "$work/$4"
	xcrun -sdk "$1" clang++ -c -fobjc-arc -O2 -arch "$2" \
		-target "$2-apple-ios$min_ios$3" \
		-o "$work/$4/region_$2.o" "$here/src/region.mm"
}

build iphoneos arm64 "" device
build iphonesimulator arm64 "-simulator" sim
build iphonesimulator x86_64 "-simulator" sim

xcrun libtool -static -o "$work/device/libregion.a" "$work/device/region_arm64.o"
xcrun libtool -static -o "$work/sim/libregion.a" "$work/sim/region_arm64.o" "$work/sim/region_x86_64.o"

rm -rf "$here/region.xcframework"
xcodebuild -create-xcframework \
	-library "$work/device/libregion.a" \
	-library "$work/sim/libregion.a" \
	-output "$here/region.xcframework" >/dev/null
echo "Built $here/region.xcframework"
