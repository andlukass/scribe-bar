#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
bundle="${SCRIBE_OUTPUT:-Scribe Bar.app}"
target=arm64-apple-macosx14.0
minimum=14.0
if [[ -n ${SCRIBE_INTEL_RUNTIME:-} ]]; then
  target=x86_64-apple-macosx12.0
  minimum=12.0
  [[ ! -e "$bundle" ]] || { echo "Use a fresh destination for Intel." >&2; exit 1; }
fi
app="$bundle/Contents"
mkdir -p "$app"/{Resources,MacOS}
swiftc -O -parse-as-library -target "$target" -module-cache-path "${TMPDIR:-/tmp}/scribe-bar-swift-cache" mac/*.swift -o "$app/MacOS/Scribe Bar"
cp mac/AppIcon.icns mac/*.svg scribe-bar media.py captions.py "$app/Resources/"
if [[ -n ${SCRIBE_INTEL_RUNTIME:-} ]]; then
  rt="$app/Resources/runtime"
  mkdir -p "$rt/python/bin" "$rt/python/lib"
  for tool in ffmpeg ffprobe node whisper-cli; do
    lipo -verify_arch x86_64 "$SCRIBE_INTEL_RUNTIME/$tool"
    cp "$SCRIBE_INTEL_RUNTIME/$tool" "$rt/"
  done
  cp packaging/yt-dlp "$rt/"
  cp "$SCRIBE_INTEL_RUNTIME/ggml-small-q8_0.bin" "$rt/"
  cp -R "$SCRIBE_INTEL_RUNTIME/Notices" "$rt/"
  cp "$SCRIBE_INTEL_RUNTIME/python/bin/python3.12" "$rt/python/bin/"
  ln -s python3.12 "$rt/python/bin/python3"
  cp "$SCRIBE_INTEL_RUNTIME/python/lib/libpython3.12.dylib" "$rt/python/lib/"
  rsync -a --exclude='__pycache__' --exclude='site-packages' --exclude='ensurepip' --exclude='idlelib' --exclude='tkinter' --exclude='_tkinter*' --exclude='config-3.12-darwin' "$SCRIBE_INTEL_RUNTIME/python/lib/python3.12" "$rt/python/lib/"
  rsync -a --exclude='__pycache__' --exclude='/bin' "$SCRIBE_INTEL_RUNTIME/packages/" "$rt/packages/"
  find "$rt" -type f \( -name '*.so' -o -name '*.dylib' \) -exec codesign --force --sign - {} \;
  for tool in ffmpeg ffprobe node whisper-cli python/bin/python3.12; do
    codesign --force --sign - "$rt/$tool"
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
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>$minimum</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"
