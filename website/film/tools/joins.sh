#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Any part of the opening may dissolve into any other, so outside the window their first and last frames have to be the same
# picture. It renders both of each part, covers the window and compares them with the first frame of `find`: "inf" means the same.
# The first frame of `freeze` is the night before the frost, the one that differs. The frames stay in OUT, to look at.
#   bash tools/joins.sh OUT          both cuts, about 20 s
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=$1; mkdir -p "$OUT"
LIST=$(node tools/times.mjs | sed -n 's/^\([a-z]*\): \([0-9.]*\) s, \([0-9]*\) frames.*/\1 \3/p')
for CUT in wide tall; do
  if [ $CUT = wide ]; then W=2560; H=1600; Q=""; else W=1280; H=960; Q="&tall=1"; fi
  while read -r PART N; do for F in 0 $((N - 1)); do
    node tools/render.mjs opening/index.html "$OUT/$CUT/$PART" --query "part=$PART$Q" --w $W --h $H --from $F --to $((F + 1)) > /dev/null 2>&1 < /dev/null
  done; done <<< "$LIST"
  read -r X Y R B <<< "$(node tools/rect.mjs find "#win" 0 $CUT | grep -o '[0-9]*,[0-9]*,[0-9]*,[0-9]*' | tr ',' ' ')"
  BOX="drawbox=x=$((X - 4)):y=$((Y - 4)):w=$((R - X + 8)):h=$((B - Y + 8)):color=black:t=fill"
  echo "$CUT, outside $X,$Y,$R,$B:"
  while read -r PART N; do for F in 0 $((N - 1)); do
    printf '  %-10s frame %3d  ' "$PART" "$F"
    ffmpeg -v info -i "$OUT/$CUT/$PART/$(printf f%05d.png "$F")" -i "$OUT/$CUT/find/f00000.png" -lavfi "[0]$BOX[a];[1]$BOX[b];[a][b]psnr[o]" -map "[o]" -f null - 2>&1 < /dev/null | grep -o 'average:[^ ]*'
  done; done <<< "$LIST"
done
