#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
bundle="${SCRIBE_OUTPUT:-Scribe Bar.app}"
sdk=$(./packaging/sparkle.sh)
version=$(cat VERSION)
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 1
runtime=${SCRIBE_UNIVERSAL_RUNTIME:-}
minimum=14.0
if [[ -n $runtime ]]; then
  minimum=12.0
  [[ ! -e "$bundle" ]] || { echo "Use a fresh destination for universal builds." >&2; exit 1; }
fi
app="$bundle/Contents"
[[ ! -d "$app/Resources/runtime" ]] || { echo "Choose a separate SCRIBE_OUTPUT for local builds." >&2; exit 1; }
mkdir -p "$app"/{Resources,MacOS}
mkdir -p "$app/Frameworks"
ditto "$sdk/Sparkle.framework" "$app/Frameworks/Sparkle.framework"
cp "$sdk/LICENSE" "$app/Resources/Sparkle-LICENSE.txt"
compile() {
  swiftc -F "$sdk" -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks -O -parse-as-library -target "$1" -module-cache-path "${TMPDIR:-/tmp}/scribe-bar-swift-cache" mac/*.swift -o "$2"
}
exe="$app/MacOS/Scribe Bar"
if [[ -n $runtime ]]; then
  slices=$(mktemp -d)
  trap 'rm -rf "$slices"' EXIT
  compile arm64-apple-macosx14.0 "$slices/arm64"
  compile x86_64-apple-macosx12.0 "$slices/x86_64"
  lipo -create "$slices/arm64" "$slices/x86_64" -output "$exe"
  lipo -verify_arch arm64 "$exe"
  lipo -verify_arch x86_64 "$exe"
else
  compile arm64-apple-macosx14.0 "$exe"
fi
cp mac/AppIcon.icns mac/*.svg mac/engine/{scribe-bar,media.py,captions.py} "$app/Resources/"
if [[ -n $runtime ]]; then
  base="$app/Resources/runtime"
  mkdir -p "$base"
  cp "$runtime/ggml-small-q8_0.bin" "$base/"
  cp -R "$runtime/Notices" "$base/"
  for arch in arm64 x86_64; do
    src="$runtime/$arch"
    rt="$base/$arch"
    mkdir -p "$rt/python/bin" "$rt/python/lib"
    for tool in ffmpeg ffprobe node whisper-cli; do
      cp "$src/$tool" "$rt/"
    done
    cp packaging/yt-dlp "$rt/"
    cp "$src/python/bin/python3.12" "$rt/python/bin/"
    ln -s python3.12 "$rt/python/bin/python3"
    cp "$src/python/lib/libpython3.12.dylib" "$rt/python/lib/"
    rsync -a --exclude='__pycache__' --exclude='site-packages' --exclude='ensurepip' --exclude='idlelib' --exclude='tkinter' --exclude='_tkinter*' --exclude='config-3.12-darwin' "$src/python/lib/python3.12" "$rt/python/lib/"
    rsync -a --exclude='__pycache__' --exclude='/bin' "$src/packages/" "$rt/packages/"
    for tool in ffmpeg ffprobe node whisper-cli python/bin/python3.12; do
      lipo -verify_arch "$arch" "$rt/$tool"
      codesign --force --sign - "$rt/$tool"
    done
    while IFS= read -r -d '' lib; do
      lipo -verify_arch "$arch" "$lib"
      codesign --force --sign - "$lib"
    done < <(find "$rt" -type f \( -name '*.so' -o -name '*.dylib' \) -print0)
  done
else
  if [[ -z ${WHISPER_ROOT:-} && -d "$PWD/.deps/whisper" ]]; then WHISPER_ROOT="$PWD/.deps/whisper"; fi
  printf '%s' "${WHISPER_ROOT:-$(cd .. && pwd)/whisper}" > "$app/Resources/whisper-root"
fi
cat > "$app/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.scribebar.mac</string>
<key>CFBundleIconFile</key><string>AppIcon.icns</string>
<key>CFBundleName</key><string>Scribe Bar</string>
<key>CFBundleExecutable</key><string>Scribe Bar</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$version</string>
<key>SUFeedURL</key><string>https://github.com/andlukass/scribe-bar/releases/latest/download/appcast.xml</string>
<key>SUPublicEDKey</key><string>$(cat packaging/sparkle.pub)</string>
<key>SUEnableAutomaticChecks</key><true/>
<key>SUAutomaticallyUpdate</key><true/>
<key>SUScheduledCheckInterval</key><integer>3600</integer>
<key>SUVerifyUpdateBeforeExtraction</key><true/>
<key>SURequireSignedFeed</key><true/>
<key>SURequireFeedBundleIdentifier</key><true/>
<key>LSMinimumSystemVersion</key><string>$minimum</string>
<key>LSMinimumSystemVersionByArchitecture</key><dict>
  <key>arm64</key><string>14.0</string>
  <key>x86_64</key><string>12.0</string>
</dict>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"
