#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=2.11.0
sha=34940e60a4f8a0b1c3bcbb8a6ecc15a0708b55d0b667e9a3bfc732df354bb89e
dest="$PWD/.deps/Sparkle-$version"
if [[ ! -x "$dest/bin/generate_appcast" ]]; then
  mkdir -p .deps
  work=$(mktemp -d "$PWD/.deps/sparkle.XXXXXXXX")
  trap 'rm -rf "$work"' EXIT
  curl -fsSL --retry 3 "https://github.com/sparkle-project/Sparkle/releases/download/$version/Sparkle-$version.tar.xz" -o "$work/sdk.tar.xz"
  printf '%s  %s\n' "$sha" "$work/sdk.tar.xz" | shasum -a 256 -c - >&2
  mkdir "$work/sdk"
  tar xf "$work/sdk.tar.xz" -C "$work/sdk"
  codesign --verify --deep --strict "$work/sdk/Sparkle.framework"
  mv "$work/sdk" "$dest"
fi
echo "$dest"
