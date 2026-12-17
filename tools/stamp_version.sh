#!/bin/sh
# Stamp a release version into project.godot and export_presets.cfg.
#
# Usage: tools/stamp_version.sh 1.2.3
#
# Sets the version name on every platform and derives the build number as
# MAJOR*10000 + MINOR*100 + PATCH (1.2.3 -> 10203), so each release installs
# over the last one on Android. The release workflow runs this on a fresh
# checkout; the stamped files are not committed.
set -eu

version="${1#v}"
case "$version" in
	*[!0-9.]* | "" ) echo "usage: $0 MAJOR.MINOR.PATCH (got '$1')" >&2; exit 2 ;;
esac
IFS=. read -r major minor patch extra <<EOV
$version
EOV
if [ -z "${patch:-}" ] || [ -n "${extra:-}" ] || [ "$minor" -gt 99 ] || [ "$patch" -gt 99 ]; then
	echo "version must be MAJOR.MINOR.PATCH with MINOR and PATCH under 100 (got '$version')" >&2
	exit 2
fi
code=$((major * 10000 + minor * 100 + patch))

root="$(cd "$(dirname "$0")/.." && pwd)"
presets="$root/export_presets.cfg"
project="$root/project.godot"

# sed -i.bak works with both GNU sed (Linux) and BSD sed (macOS).
sed -i.bak \
	-e "s/^version\/name=.*/version\/name=\"$version\"/" \
	-e "s/^version\/code=.*/version\/code=$code/" \
	-e "s/^application\/short_version=.*/application\/short_version=\"$version\"/" \
	-e "s/^application\/version=.*/application\/version=\"$code\"/" \
	-e "s/^application\/file_version=.*/application\/file_version=\"$version.0\"/" \
	-e "s/^application\/product_version=.*/application\/product_version=\"$version.0\"/" \
	"$presets"
sed -i.bak -e "s/^config\/version=.*/config\/version=\"$version\"/" "$project"
rm -f "$presets.bak" "$project.bak"

echo "Stamped version $version (build $code)"
