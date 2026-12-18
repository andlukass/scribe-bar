set -eu
arch=${1:?Expected architecture}
metal=OFF
if [[ $arch == arm64 ]]; then metal=ON; fi
cm=${CMAKE:-cmake}
export CFLAGS="${CFLAGS:-} -ffile-prefix-map=$WHISPER_ROOT/whisper.cpp=whisper.cpp"
export CXXFLAGS="${CXXFLAGS:-} -ffile-prefix-map=$WHISPER_ROOT/whisper.cpp=whisper.cpp"
"$cm" -S "$WHISPER_ROOT/whisper.cpp" -B "whisper-$arch" -DCMAKE_OSX_ARCHITECTURES="$arch" -DCMAKE_OSX_DEPLOYMENT_TARGET=12.0 -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF -DGGML_NATIVE=OFF -DGGML_METAL="$metal" -DGGML_METAL_EMBED_LIBRARY="$metal" -DGGML_OPENMP=OFF -DGGML_ACCELERATE=ON -DGGML_BLAS=OFF -DGGML_AVX=ON -DGGML_AVX2=ON -DGGML_FMA=ON -DGGML_F16C=ON -DGGML_AVX512=OFF -DWHISPER_BUILD_TESTS=OFF -DWHISPER_BUILD_SERVER=OFF -DWHISPER_BUILD_EXAMPLES=ON -DGGML_CCACHE=OFF
"$cm" --build "whisper-$arch" --target whisper-cli -j4
cp "whisper-$arch"/bin/whisper-cli "$arch"/
