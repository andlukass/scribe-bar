#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
runtime=${1:?Pass an absolute path to the prepared Intel runtime}
dest=${2:-"$PWD/Scribe-Bar-Intel-Monterey.dmg"}
stage=$(mktemp -d "${TMPDIR:-/tmp}/scribe-image.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
export SCRIBE_INTEL_RUNTIME="$runtime" SCRIBE_OUTPUT="$stage/Scribe Bar.app"
./build-mac.sh
# Finder icon view, 400 x 190 pt, with the app and Applications side by side.
cp packaging/finder-layout.dat "$stage/.DS_Store"
ln -s /Applications "$stage/Applications"
hdiutil create -quiet -volname "Scribe Bar" -srcfolder "$stage" -fs HFS+ -format UDZO "$dest"
hdiutil verify "$dest"
