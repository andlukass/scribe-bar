set -e
arch=${1:?Expected architecture}
cd ffmpeg-7.1.3
./configure --arch="$arch" --target-os=darwin --enable-cross-compile --cc="clang -target $arch-apple-macos12" --disable-x86asm --disable-autodetect --disable-doc --disable-debug --disable-network --disable-ffplay --disable-avdevice --disable-postproc --disable-videotoolbox --disable-audiotoolbox --disable-everything --enable-protocol=file,pipe --enable-demuxer=mov,matroska,mp3,ogg,wav,flac,aac,webvtt,srt,ass,avi,flv,asf,mpegts,mpegps,aiff,ac3,eac3,caf,amr --enable-decoder='aac*,alac,ac3*,eac3,opus,vorbis,mp3*,mp2*,flac,pcm_*,adpcm_*,wmav*,amr*,dca,webvtt,srt,subrip,ass,ssa,text,h264,hevc,vp8,vp9,av1,mpeg4' --enable-parser='aac*,ac3,opus,vorbis,mpegaudio,flac,h264,hevc,vp9,av1,mpeg4video' --enable-muxer=wav,srt,mov,mp4,webvtt --enable-encoder=pcm_s16le,srt,subrip --enable-filter=aresample,aformat,anull,atrim,asetpts,format,null,trim
make -j6 ffmpeg ffprobe
cp ffmpeg ffprobe ../"$arch"/
