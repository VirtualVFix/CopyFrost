#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Puts the music and the small notes for clicks and keys into one file, and measures it.
#   bash mix.sh short first-snow        reads out/short/first-snow.wav and first-snow-touches.wav, writes out/short/first-snow-mix.wav
# Wanted: -17 to -16 LUFS, true peak under -1.5 dBTP. The limiter holds the peak.
set -euo pipefail
cd "$(dirname "$0")/out/$1"
ffmpeg -nostdin -v error -y -i "$2.wav" -i "$2-touches.wav" -filter_complex "amix=inputs=2:normalize=0,alimiter=limit=0.8:level=0" -c:a pcm_s24le "$2-mix.wav"
ffmpeg -nostdin -hide_banner -nostats -i "$2-mix.wav" -af ebur128=peak=true -f null - 2>&1 | sed -n '/Summary/,$p' | grep -E " I:|Peak:" | tr -s ' ' | tr '\n' ' '; echo "out/$1/$2-mix.wav"
