#!/bin/bash
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
if [[ -z ${WHISPER_ROOT:-} ]]; then
  "$here/../setup.sh" --sources-only
  export WHISPER_ROOT="$here/../.deps/whisper"
fi
work=$(mktemp -d "${TMPDIR:-/tmp}/scribe-runtime.XXXXXXXX")
cd "$work"
echo "Build directory: $work"
mkdir -p intel/Notices
while read -r filename url checksum; do
  curl -fsSL --retry 2 "$url" -o "$filename"
  printf '%s  %s\n' "$checksum" "$filename" | shasum -a 256 -c -
done < "$here/downloads.txt"
tar xf python.tar.gz -C intel
tar xf node.tar.gz
tar xf ffmpeg.tar.xz
unzip -q cmake.zip
export CMAKE="$work/cmake/data/bin/cmake"
intel/python/bin/python3 -m pip install --target intel/packages --platform macosx_12_0_x86_64 --only-binary=:all: --no-compile -r "$here/requirements.txt"
cp node-*/bin/node intel/
cp node-*/LICENSE intel/Notices/Node-LICENSE.txt
cp "$WHISPER_ROOT/models/ggml-small-q8_0.bin" intel/
cp "$WHISPER_ROOT/whisper.cpp/LICENSE" intel/Notices/whisper.cpp-LICENSE.txt
cp "$here/Whisper-LICENSE.txt" "$here/build-ffmpeg.sh" intel/Notices/
cp ffmpeg-7.1.3/COPYING.LGPLv2.1 intel/Notices/FFmpeg-LICENSE.txt
cp ffmpeg.tar.xz intel/Notices/ffmpeg-7.1.3.tar.xz
bash "$here/build-ffmpeg.sh"
bash "$here/build-whisper.sh"
echo "Runtime ready at $work/intel"
