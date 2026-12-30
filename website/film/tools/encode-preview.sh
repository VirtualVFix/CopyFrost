#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Encodes frames and a score into the form Apple asks of an app preview for the Mac:
# H.264 High, level 4.0, progressive, 1920x1080, 30 fps, about 10 Mbit/s, stereo AAC 256 kbit/s at 48 kHz,
# 15 to 30 s, .mp4. (App Store Connect help, "App preview specifications", read on 2026-12-28.)
#   bash tools/encode-preview.sh <framesDir> <score.wav> <out.mp4> [kbit/s=10000]
# The frames have to be 1920x1080 already: nothing is scaled here.
set -euo pipefail
FRAMES=$1; WAV=$2; OUT=$3; RATE=${4:-10000}; FPS=30
N=$(find "$FRAMES" -name 'f*.png' | wc -l | tr -d ' ')
SIZE=$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0 "$FRAMES/f00000.png")
[ "$SIZE" = "1920,1080" ] || { echo "the frames are $SIZE, not 1920,1080"; exit 1; }
[ "$N" -ge 450 ] && [ "$N" -le 900 ] || { echo "$N frames are not 15 to 30 s"; exit 1; }
VF='scale=out_color_matrix=bt709:out_range=tv:flags=accurate_rnd+full_chroma_int,format=yuv420p'
VF="$VF,setparams=range=tv:color_primaries=bt709:color_trc=iec61966-2-1:colorspace=bt709"
X=(-c:v libx264 -preset slow -b:v "${RATE}k" -maxrate 12000k -bufsize 20000k -profile:v high -level:v 4.0
   -x264-params aq-mode=3 -g $((FPS * 2)))
LOG=$(mktemp -d)/pass; trap 'rm -rf "$(dirname "$LOG")"' EXIT
ffmpeg -v error -y -framerate $FPS -i "$FRAMES/f%05d.png" -vf "$VF" "${X[@]}" -an -pass 1 -passlogfile "$LOG" -f null /dev/null
# ffmpeg's own AAC encoder: its track ends with the picture (see tools/add-sound.sh)
ffmpeg -v error -y -framerate $FPS -i "$FRAMES/f%05d.png" -i "$WAV" -map 0:v:0 -map 1:a:0 -vf "$VF" "${X[@]}" \
  -pass 2 -passlogfile "$LOG" -c:a aac -b:a 256k -ar 48000 -ac 2 -frames:v "$N" -t "$(awk -v n="$N" -v f=$FPS 'BEGIN { printf "%.6f", n / f }')" \
  -movflags +faststart "$OUT"
ffprobe -v error -show_entries stream=codec_name,profile,level,width,height,pix_fmt,r_frame_rate,field_order,bit_rate,sample_rate,channels,duration \
  -show_entries format=duration,size -of default=nw=1 "$OUT" | tr '\n' ' '; echo
