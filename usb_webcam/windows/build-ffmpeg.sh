#!/bin/sh
# Run from the FFmpeg source tree with a MinGW-w64 cross compiler and NASM on PATH.
set -eu
./configure --arch=x86_64 --target-os=mingw32 --enable-cross-compile \
  --cross-prefix=x86_64-w64-mingw32- --disable-autodetect --disable-everything \
  --disable-doc --disable-debug --disable-programs --enable-ffmpeg --disable-avdevice \
  --enable-network --enable-w32threads \
  --enable-decoder=h264 --enable-parser=h264 --enable-demuxer=flv \
  --enable-protocol=rtmp,tcp,pipe --enable-encoder=rawvideo --enable-muxer=rawvideo \
  --enable-filter=scale,pad,setsar,settb,setpts,format,transpose,hflip,vflip
make -j4 ffmpeg.exe
