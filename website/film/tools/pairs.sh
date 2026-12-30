#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Compares each frame with the next one (PSNR at 1280 px wide) and the last with the first. It prints
#   the stretches where the picture stands still: the rests. The page wants 1.2 s or more after each change.
#   the lowest pairs: the hardest cuts.
#   jumps: one pair far under both neighbours. That is a row that blinks or a picture that pops.
#   the seam: how well the loop closes. Above 45 dB nobody sees it.
#   bash tools/pairs.sh <framesDir> [fps=60] [still above dB=58]
set -euo pipefail
FR=$1; FPS=${2:-60}; THR=${3:-58}; LOG=$(mktemp); trap 'rm -f "$LOG"' EXIT
T=${THREADS:+-threads $THREADS}                                          # THREADS limits the cores, as in tools/encode-loop.sh
ffmpeg -v error -y ${THREADS:+-filter_complex_threads $THREADS} $T -framerate "$FPS" -i "$FR/f%05d.png" $T -framerate "$FPS" -start_number 1 -i "$FR/f%05d.png" \
  -lavfi "[0]scale=1280:-2:flags=area[a];[1]scale=1280:-2:flags=area[b];[a][b]psnr=stats_file=$LOG:shortest=1[o]" -map "[o]" -f null -
python3 - "$LOG" "$FPS" "$THR" <<'P'
import re, sys
fps = float(sys.argv[2]); thr = float(sys.argv[3]); rows = []
for line in open(sys.argv[1]):
    m = re.search(r'n:(\d+).*psnr_avg:(\S+)', line)
    if m: rows.append((int(m.group(1)) - 1, float('inf') if m.group(2) == 'inf' else float(m.group(2))))
runs = []; start = None
for n, p in rows:
    if p >= thr:
        if start is None: start = n
    elif start is not None: runs.append((start, n)); start = None
if start is not None: runs.append((start, rows[-1][0] + 1))
print('still stretches of 0.5 s or more (pairs above %.0f dB):' % thr)
for a, b in runs:
    if b - a >= fps / 2: print('  %6.2f - %6.2f s  (%.2f s)' % (a / fps, b / fps, (b - a) / fps))
print('lowest pairs:')
for n, p in sorted(rows, key=lambda r: r[1])[:10]: print('  frame %5d  %6.2f s  %.2f dB' % (n, n / fps, p))
print('jumps (2.5 dB under both neighbours):')
for i in range(1, len(rows) - 1):
    if rows[i][1] < rows[i-1][1] - 2.5 and rows[i][1] < rows[i+1][1] - 2.5:
        print('  frame %5d  %6.2f s  %.2f dB (%.2f, %.2f)' % (rows[i][0], rows[i][0] / fps, rows[i][1], rows[i-1][1], rows[i+1][1]))
P
LAST=$(ls "$FR" | grep '^f[0-9]*\.png$' | tail -1)
printf 'seam %s against f00000.png: ' "$LAST"
ffmpeg -v info -y -i "$FR/$LAST" -i "$FR/f00000.png" -lavfi "[0][1]psnr[o]" -map "[o]" -f null - 2>&1 | grep -o "average:[^ ]*"
