#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# How bright is a song? Level of five ranges against the range 250 to 1000 Hz, in dB.  bash kit/bright.sh FILE ...
one() { local f=$1 out="" base; lev() { ffmpeg -hide_banner -nostats -t 60 -i "$f" -af "highpass=f=$1:p=2,highpass=f=$1:p=2,lowpass=f=$2:p=2,lowpass=f=$2:p=2,volumedetect" -f null - 2>&1 | sed -n 's/.*mean_volume: \(.*\) dB/\1/p'; }
  base=$(lev 250 1000); for r in "40 250" "1000 3000" "3000 6000" "6000 10000" "10000 16000"; do out="$out $(echo "$(lev $r) - ($base)" | bc)"; done; echo "$(basename $(dirname $f))/$(basename $f):$out"; }
echo "ranges: 40-250, 1000-3000, 3000-6000, 6000-10000, 10000-16000 Hz"; for f in "$@"; do one "$f" & [ $(jobs -r | wc -l) -ge 4 ] && wait -n 2>/dev/null; done; wait
