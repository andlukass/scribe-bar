#!/bin/bash
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
if [[ -z ${WHISPER_ROOT:-} ]]; then
  "$here/../mac/scripts/setup.sh" --sources-only
  export WHISPER_ROOT="$here/../.deps/whisper"
fi
work=$(mktemp -d "${TMPDIR:-/tmp}/scribe-runtime.XXXXXXXX")
cd "$work"
echo "Build directory: $work"
mkdir -p runtime/Notices
while read -r filename url checksum; do
  curl -fsSL --retry 2 "$url" -o "$filename"
  printf '%s  %s\n' "$checksum" "$filename" | shasum -a 256 -c -
done < "$here/downloads.txt"
unzip -q cmake.zip
export CMAKE="$work/cmake/data/bin/cmake"
for arch in arm64 x86_64; do
  mkdir -p "$work/runtime/$arch"
  tar xf "python-$arch.tar.gz" -C "runtime/$arch"
  tar xf "node-$arch.tar.gz"
  platform=macosx_12_0_x86_64
  node=node-v22.24.0-darwin-x64
  if [[ $arch == arm64 ]]; then
    platform=macosx_14_0_arm64
    node=node-v22.24.0-darwin-arm64
  fi
  "runtime/$arch/python/bin/python3" -m pip install --target "runtime/$arch/packages" \
    --platform "$platform" --only-binary=:all: --no-compile -r "$here/requirements.txt"
  cp "$node/bin/node" "runtime/$arch/"
  cp "$node/LICENSE" runtime/Notices/Node-LICENSE.txt
  # Keep FFmpeg object files separate across targets.
  (
    mkdir "build-$arch"
    cd "build-$arch"
    ln -s "../runtime/$arch" "$arch"
    tar xf ../ffmpeg.tar.xz
    bash "$here/build-ffmpeg.sh" "$arch"
    bash "$here/build-whisper.sh" "$arch"
  )
done
cp "$WHISPER_ROOT/models/ggml-small-q8_0.bin" runtime/
cp "$WHISPER_ROOT/whisper.cpp/LICENSE" runtime/Notices/whisper.cpp-LICENSE.txt
cp "$here/Whisper-LICENSE.txt" "$here/build-ffmpeg.sh" runtime/Notices/
cp build-arm64/ffmpeg-7.1.3/COPYING.LGPLv2.1 runtime/Notices/FFmpeg-LICENSE.txt
cp ffmpeg.tar.xz runtime/Notices/ffmpeg-7.1.3.tar.xz
echo "Runtime ready at $work/runtime"
