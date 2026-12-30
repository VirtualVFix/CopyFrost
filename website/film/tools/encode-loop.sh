#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Encodes a PNG sequence into an H.264 MP4 and a WebP poster, and with AV1=1 into an AV1 WebM too. The webpage plays the MP4 alone.
#   bash tools/encode-loop.sh <framesDir> <outBase> [fps=60] [h264 kbit/s=2500] [av1 crf=29] [av1 film grain=0]
# Environment: LEVEL (H.264 level, 5.0 for 1920x1200 at 60, 4.0 for 1080p at 30), POSTER (frame file name,
# f00000.png), SKIP_H264=1, AV1=1, AV1_PRESET (4), THREADS (how many cores an encoder may take; all of them
# when it isn't set. Set it when other work runs on this Mac).
# H.264 runs in two passes with a wide buffer: the still parts need few bits, the frost burst needs many.
# Colour: BT.709 matrix, limited range, sRGB transfer tag (a bt709 transfer tag renders differently in Safari).
set -euo pipefail
FRAMES=$1; OUT=$2; FPS=${3:-60}; RATE=${4:-2500}; CRF=${5:-29}; GRAIN=${6:-0}
LEVEL=${LEVEL:-5.0}; POSTER=${POSTER:-f00000.png}
RGB2YUV='scale=out_color_matrix=bt709:out_range=tv:flags=accurate_rnd+full_chroma_int'
TAG='setparams=range=tv:color_primaries=bt709:color_trc=iec61966-2-1:colorspace=bt709'
IN=(-framerate "$FPS" -i "$FRAMES/f%05d.png")
# THREADS holds the reader of the frames and the filters to the same number as the encoder
[ -n "${THREADS:-}" ] && IN=(-filter_threads "$THREADS" -threads "$THREADS" "${IN[@]}")
X=(-c:v libx264 -preset slow -b:v "${RATE}k" -maxrate "$((RATE * 3))k" -bufsize "$((RATE * 4))k"
   -profile:v high -level:v "$LEVEL" -x264-params aq-mode=3 -g $((FPS * 2)) -an)
[ -n "${THREADS:-}" ] && X+=(-threads "$THREADS")
LP=${THREADS:+:lp=$THREADS}
LOG=$(mktemp -d)/pass; trap 'rm -rf "$(dirname "$LOG")"' EXIT

if [ "${SKIP_H264:-0}" != 1 ]; then
  ffmpeg -v error -y "${IN[@]}" -vf "$RGB2YUV,format=yuv420p,$TAG" "${X[@]}" -pass 1 -passlogfile "$LOG" -f null /dev/null
  ffmpeg -v error -y "${IN[@]}" -vf "$RGB2YUV,format=yuv420p,$TAG" "${X[@]}" -pass 2 -passlogfile "$LOG" -movflags +faststart "$OUT.mp4"
fi
if [ "${AV1:-0}" = 1 ]; then
  ffmpeg -v error -y "${IN[@]}" -vf "$RGB2YUV,format=yuv420p10le,$TAG" -c:v libsvtav1 -preset "${AV1_PRESET:-4}" -crf "$CRF" \
    -svtav1-params "film-grain=$GRAIN:film-grain-denoise=0$LP" -g $((FPS * 2)) -an "$OUT.webm" 2>/dev/null
fi
cwebp -quiet -q 86 -m 6 -sharp_yuv "$FRAMES/$POSTER" -o "$OUT-poster.webp"

for f in "$OUT.mp4" "$OUT.webm"; do
  [ -f "$f" ] || continue
  ffprobe -v error -select_streams v:0 -show_entries \
    stream=codec_name,profile,level,width,height,pix_fmt,r_frame_rate,color_space,color_transfer,color_primaries,color_range \
    -show_entries format=duration,size -of default=nw=1 "$f" | tr '\n' ' '; echo
done
ls -l "$OUT".* "$OUT-poster.webp"
