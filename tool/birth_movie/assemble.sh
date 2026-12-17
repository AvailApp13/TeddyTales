#!/bin/bash
# Склейка ролика рождения: общий кусок 0–11 с + кусок героя 11–29 с → MP4 для приложения.
# ./assemble.sh <crf>
set -e
cd "$(dirname "$0")/out"
CRF=${1:-20}
for pair in "boy:birth_slow" "girl:birth_joy"; do
  hero=${pair%%:*}; name=${pair##*:}
  ffmpeg -v error -y -i ll/common.mp4 -i ll/$hero.mp4 \
    -filter_complex "[0:v][1:v]concat=n=2:v=1:a=0,scale=out_color_matrix=bt709:out_range=tv:flags=accurate_rnd+full_chroma_int,format=yuv420p[v]" -map "[v]" \
    -c:v libx264 -preset slow -crf $CRF -tune animation -profile:v high -level 4.0 \
    -colorspace bt709 -color_primaries bt709 -color_trc bt709 -color_range tv \
    -r 30 -g 60 -movflags +faststart -an $name.mp4
  ffprobe -v error -show_entries stream=codec_name,width,height,r_frame_rate,nb_frames,pix_fmt \
    -show_entries format=duration,size -of compact $name.mp4
done
