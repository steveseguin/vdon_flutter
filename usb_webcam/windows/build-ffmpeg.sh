#!/bin/sh
# Run from the FFmpeg source tree with MinGW-w64 and NASM on PATH.
set -eu
obs=${1:?Pass the OBS source directory}
here=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
queue="$obs/shared/obs-shared-memory-queue"
scale="$obs/shared/obs-tiny-nv12-scale"
cp "$here/ffmpeg-camera.c" libavformat/vdon_camera.c
sed 's/OBSVirtualCamVideo/VDONinjaUsbCameraVideo1/g' "$queue/shared-memory-queue.c" > libavformat/vdon-queue.c
cp "$queue/shared-memory-queue.h" "$scale/tiny-nv12-scale.h" "$scale/tiny-nv12-scale.c" libavformat/
if ! grep -q 'ff_vdon_camera_muxer;' libavformat/allformats.c; then
  sed -i '/extern const FFOutputFormat ff_null_muxer;/a extern const FFOutputFormat ff_vdon_camera_muxer;' libavformat/allformats.c
fi
if ! grep -q 'CONFIG_VDON_CAMERA_MUXER' libavformat/Makefile; then
  printf '\n%s\n' 'OBJS-$(CONFIG_VDON_CAMERA_MUXER) += vdon_camera.o tiny-nv12-scale.o' >> libavformat/Makefile
fi
./configure --arch=x86_64 --target-os=mingw32 --enable-cross-compile \
  --cross-prefix=x86_64-w64-mingw32- --disable-autodetect --disable-everything \
  --enable-gpl --enable-version3 \
  --disable-doc --disable-debug --disable-programs --enable-ffmpeg --disable-avdevice \
  --enable-network --enable-w32threads \
  --enable-decoder=h264 --enable-parser=h264 --enable-demuxer=flv \
  --enable-protocol=rtmp,tcp,pipe --enable-encoder=wrapped_avframe,rawvideo --enable-muxer=vdon_camera,rawvideo \
  --enable-filter=scale,pad,setsar,settb,setpts,format,transpose,hflip,vflip
make -j4 ffmpeg.exe
