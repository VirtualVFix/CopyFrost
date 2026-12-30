#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# How close a finished file is to the frames it was made from (PSNR, frame by frame).
#   bash tools/psnr.sh <file> <framesDir> [fps of the frames=60] [fps of the file=the same] [width of the file=the same]
# Above 45 dB on average the file looks like the frames. The lowest frame says where the picture is hardest.
# Both sides get their time from the frame number: the millisecond stamps of a WebM pair the wrong frames otherwise.
set -euo pipefail
F=$1; FR=$2; SRC=${3:-60}; FPS=${4:-$SRC}; W=${5:-0}; LOG=$(mktemp); trap 'rm -f "$LOG"' EXIT
FMT=$(ffprobe -v error -select_streams v:0 -show_entries stream=pix_fmt -of csv=p=0 "$F")
SEL=""; [ "$FPS" != "$SRC" ] && SEL="select='not(mod(n\,$((SRC / FPS))))',"
SC=""; [ "$W" != 0 ] && SC="scale=$W:-2:flags=lanczos,"
T=(); [ -n "${THREADS:-}" ] && T=(-threads "$THREADS")          # THREADS limits the cores, as in tools/encode-loop.sh
ffmpeg -v error -y ${THREADS:+-filter_complex_threads $THREADS} ${T[@]+"${T[@]}"} -i "$F" ${T[@]+"${T[@]}"} -framerate "$SRC" -i "$FR/f%05d.png" -filter_complex \
  "[0:v]settb=1/$FPS,setpts=N,format=$FMT[a];[1:v]${SEL}${SC}scale=out_color_matrix=bt709:out_range=tv:flags=accurate_rnd+full_chroma_int,format=$FMT,settb=1/$FPS,setpts=N[b];[a][b]psnr=stats_file=$LOG[o]" -map "[o]" -f null -
python3 - "$LOG" "$F" <<'P'
import re, sys
v = [float(m.group(1)) for m in (re.search(r'psnr_avg:(\S+)', l) for l in open(sys.argv[1])) if m]
f = [x for x in v if x != float('inf')]
print('%s: %d frames, average %.2f dB, lowest %.2f dB at frame %d' % (sys.argv[2].split('/')[-1], len(v), sum(f) / len(f), min(f), v.index(min(f))))
P
