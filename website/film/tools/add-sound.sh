#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Puts a score under a finished video without touching the picture: the video stream is copied.
#   bash tools/add-sound.sh <video without extension> <score.wav> <out without extension>
# Writes <out>.mp4 (AAC 160 kbit/s) and, when there is a <video>.webm, <out>.webm (Opus 128 kbit/s), both 48 kHz stereo.
# ffmpeg's own AAC encoder is used because its track ends exactly with the picture. The AudioToolbox one
# is 11 ms longer, which a loop would play as a gap.
set -euo pipefail
IN=$1; WAV=$2; OUT=$3
LEN=$(ffprobe -v error -select_streams v:0 -show_entries stream=duration -of csv=p=0 "$IN.mp4")
ffmpeg -v error -y -i "$IN.mp4" -i "$WAV" -map 0:v:0 -map 1:a:0 -c:v copy -c:a aac -b:a 160k -t "$LEN" -movflags +faststart "$OUT.mp4"
if [ -f "$IN.webm" ]; then
  ffmpeg -v error -y -i "$IN.webm" -i "$WAV" -map 0:v:0 -map 1:a:0 -c:v copy -c:a libopus -b:a 128k -t "$LEN" "$OUT.webm"
  ls -l "$OUT.webm"
fi
ls -l "$OUT.mp4"
