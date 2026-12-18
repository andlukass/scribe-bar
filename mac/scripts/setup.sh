#!/bin/bash
# Prepare a project-local engine and model without touching other installations.
set -euo pipefail
cd "$(dirname "$0")/../.."
case "${1:-}" in
  ""|--sources-only) ;;
  *) echo "Usage: ./mac/scripts/setup.sh [--sources-only]" >&2; exit 2 ;;
esac
root="$PWD/.deps/whisper"
revision=52a939a2a762224e255d366c1182b2af4dd1a032
model=ggml-small-q8_0.bin
mkdir -p "$root/models"
tmp=$(mktemp -d "$root/.setup.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT

fetch() {
  local url=$1 checksum=$2 dest=$3
  if [[ -f $dest ]] && [[ $(shasum -a 256 "$dest" | cut -d' ' -f1) == "$checksum" ]]; then
    return
  fi
  curl -fLSs --retry 3 "$url" -o "$tmp/download"
  printf '%s  %s\n' "$checksum" "$tmp/download" | shasum -a 256 -c -
  mv "$tmp/download" "$dest"
}

fetch "https://huggingface.co/ggerganov/whisper.cpp/resolve/5359861c739e955e79d9a303bcbc70fb988958b1/$model" \
  49c8fb02b65e6049d5fa6c04f81f53b867b5ec9540406812c643f177317f779f "$root/models/$model"
fetch "https://codeload.github.com/ggml-org/whisper.cpp/tar.gz/$revision" \
  6212572f00e887698440dbbf87aef27de6e56dbe73907f6148686ec55d584a19 "$root/$revision.tar.gz"
if [[ ! -d "$root/$revision" ]]; then
  mkdir "$tmp/src"
  tar -xzf "$root/$revision.tar.gz" --strip-components=1 -C "$tmp/src"
  mv "$tmp/src" "$root/$revision"
fi
ln -sfn "$revision" "$root/whisper.cpp"
if [[ ${1:-} != --sources-only ]]; then
  cmake -S "$root/whisper.cpp" -B "$root/whisper.cpp/build" -DCMAKE_BUILD_TYPE=Release \
    -DWHISPER_BUILD_TESTS=OFF -DWHISPER_BUILD_SERVER=OFF -DGGML_OPENMP=OFF
  cmake --build "$root/whisper.cpp/build" --config Release --target whisper-cli -j 4
fi
