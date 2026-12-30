#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Encodes a film that capture.mjs wrote (lossless) into the files for the page and a master.
#   bash tour-film/encode.sh <film.mkv> <outBase> [h264 kbit/s=1900] [av1 crf=30] [master.mp4] [master crf=12]
# Writes <outBase>.mp4, and with AV1=1 <outBase>.webm. POSTER=<second> writes <outBase>-poster.webp from that second.
# THREADS: how many cores an encoder may take (3). The settings are those of tools/encode-loop.sh.
set -euo pipefail
IN=$1; OUT=$2; RATE=${3:-1900}; CRF=${4:-30}; MASTER=${5:-}; MCRF=${6:-12}; T=${THREADS:-3}; FPS=30
RGB2YUV='scale=out_color_matrix=bt709:out_range=tv:flags=accurate_rnd+full_chroma_int'
TAG='setparams=range=tv:color_primaries=bt709:color_trc=iec61966-2-1:colorspace=bt709'
SRC=(-filter_threads "$T" -threads "$T" -i "$IN")
X=(-c:v libx264 -preset slow -profile:v high -level:v 4.0 -x264-params aq-mode=3 -g $((FPS * 2)) -an -threads "$T")
LOG=$(mktemp -d)/pass; trap 'rm -rf "$(dirname "$LOG")"' EXIT
R=(-b:v "${RATE}k" -maxrate "$((RATE * 3))k" -bufsize "$((RATE * 4))k")
ffmpeg -v error -y "${SRC[@]}" -vf "$RGB2YUV,format=yuv420p,$TAG" "${X[@]}" "${R[@]}" -pass 1 -passlogfile "$LOG" -f null /dev/null
ffmpeg -v error -y "${SRC[@]}" -vf "$RGB2YUV,format=yuv420p,$TAG" "${X[@]}" "${R[@]}" -pass 2 -passlogfile "$LOG" -movflags +faststart "$OUT.mp4"
if [ "${AV1:-0}" = 1 ]; then
  ffmpeg -v error -y "${SRC[@]}" -vf "$RGB2YUV,format=yuv420p10le,$TAG" -c:v libsvtav1 -preset "${AV1_PRESET:-4}" -crf "$CRF" \
    -svtav1-params "film-grain=0:film-grain-denoise=0:lp=$T" -g $((FPS * 2)) -an "$OUT.webm" 2>/dev/null
fi
if [ -n "$MASTER" ]; then
  ffmpeg -v error -y "${SRC[@]}" -vf "$RGB2YUV,format=yuv420p,$TAG" "${X[@]}" -crf "$MCRF" -movflags +faststart "$MASTER"
fi
if [ -n "${POSTER:-}" ]; then
  P=$(dirname "$LOG")/poster.png
  ffmpeg -v error -y -ss "$POSTER" -i "$IN" -frames:v 1 "$P"
  cwebp -quiet -q 86 -m 6 -sharp_yuv "$P" -o "$OUT-poster.webp"
fi
for f in "$OUT.mp4" "$OUT.webm" "$MASTER"; do
  [ -n "$f" ] && [ -f "$f" ] || continue
  ffprobe -v error -count_frames -select_streams v:0 -show_entries \
    stream=codec_name,profile,level,width,height,pix_fmt,r_frame_rate,nb_read_frames,color_space,color_transfer,color_primaries,color_range \
    -show_entries format=duration,size,bit_rate -of default=nw=1 "$f" | tr '\n' ' '; echo
done
