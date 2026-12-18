#!/bin/bash
# Prepare signed releases locally. Publishing requires an explicit --publish.
set -euo pipefail
cd "$(dirname "$0")/.."
runtime=${1:?Pass the absolute Intel runtime path}
mode=${2:---prepare}
[[ $mode == --prepare || $mode == --publish ]] || exit 2
version=$(cat VERSION)
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 2
repo=andlukass/scribe-bar
if [[ $mode == --publish ]]; then
  [[ -z $(git status --porcelain) ]] || { echo "Commit changes first." >&2; exit 1; }
  commit=$(git rev-parse HEAD)
  [[ $(gh api "repos/$repo/commits/main" --jq .sha) == "$commit" ]] || { echo "Publish from the current origin/main commit." >&2; exit 1; }
  latest=$(gh release view -R "$repo" --json tagName --jq .tagName)
  python3 -c 'import sys; v=lambda s: tuple(map(int,s.lstrip("v").split("."))); sys.exit(v(sys.argv[1]) <= v(sys.argv[2]))' "$version" "$latest" || { echo "Bump VERSION above $latest." >&2; exit 1; }
fi
python3 -B -m unittest -q
mkdir -p dist
out=$(mktemp -d "$PWD/dist/$version.XXXXXXXX")
echo "Release directory: $out"
arm="$out/Scribe Bar.app"
SCRIBE_OUTPUT="$arm" SCRIBE_PORTABLE_UPDATE=1 ./build-mac.sh
ditto -c -k --keepParent "$arm" "$out/Scribe-Bar-Apple-Silicon.zip"
packaging/package-intel.sh "$runtime" "$out/Scribe-Bar-Intel-Monterey.dmg"
for arch in arm64 x86_64; do packaging/appcast.sh "$arch" "$out"; done
(cd "$out" && shasum -a 256 *.zip *.dmg appcast-*.xml > SHA256SUMS)
if [[ $mode == --publish ]]; then
  gh release create "v$version" --repo "$repo" --target "$commit" --title "Scribe Bar $version" --generate-notes --latest \
    "$out"/*.zip "$out"/*.dmg "$out"/appcast-*.xml "$out/SHA256SUMS"
fi
