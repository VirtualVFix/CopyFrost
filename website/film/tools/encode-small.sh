#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Encodes a PNG sequence into a smaller H.264 MP4 for phones, at the frame rate of the frames.
#   bash tools/encode-small.sh <framesDir> <out.mp4> [width=1280] [kbit/s=600] [level=4.0] [fps=60]
# Two passes and the same colour tags as tools/encode-loop.sh. THREADS limits the cores, as there. Level 4.0 holds 1280x800 at 60 fps.
set -euo pipefail
FRAMES=$1; OUT=$2; W=${3:-1280}; RATE=${4:-600}; LEVEL=${5:-4.0}; FPS=${6:-60}
VF="scale=$W:-2:flags=lanczos,scale=out_color_matrix=bt709:out_range=tv:flags=accurate_rnd+full_chroma_int,format=yuv420p"
VF="$VF,setparams=range=tv:color_primaries=bt709:color_trc=iec61966-2-1:colorspace=bt709"
IN=(-framerate "$FPS" -i "$FRAMES/f%05d.png")
# THREADS holds the reader of the frames and the filters to the same number as the encoder
[ -n "${THREADS:-}" ] && IN=(-filter_threads "$THREADS" -threads "$THREADS" "${IN[@]}")
X=(-c:v libx264 -preset slow -b:v "${RATE}k" -maxrate "$((RATE * 3))k" -bufsize "$((RATE * 4))k"
   -profile:v high -level:v "$LEVEL" -x264-params aq-mode=3 -g $((FPS * 2)) -an)
[ -n "${THREADS:-}" ] && X+=(-threads "$THREADS")
LOG=$(mktemp -d)/pass; trap 'rm -rf "$(dirname "$LOG")"' EXIT
ffmpeg -v error -y "${IN[@]}" -vf "$VF" "${X[@]}" -pass 1 -passlogfile "$LOG" -f null /dev/null
ffmpeg -v error -y "${IN[@]}" -vf "$VF" "${X[@]}" -pass 2 -passlogfile "$LOG" -movflags +faststart "$OUT"
ffprobe -v error -select_streams v:0 -show_entries \
  stream=codec_name,profile,level,width,height,pix_fmt,r_frame_rate,color_space,color_transfer,color_primaries,color_range \
  -show_entries format=duration,size -of default=nw=1 "$OUT" | tr '\n' ' '; echo
