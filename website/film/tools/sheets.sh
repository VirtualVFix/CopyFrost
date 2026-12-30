#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Contact sheets: every <step>th frame, 32 pictures a sheet, 8 across. Look at them before you report anything.
#   bash tools/sheets.sh <framesDir> <outPrefix> <step> [width of one picture=380]
set -euo pipefail
D=$1; OUT=$2; STEP=$3; W=${4:-380}
F=(); i=0; for f in $(ls "$D" | grep '^f[0-9]*\.png$'); do [ $((i % STEP)) = 0 ] && F+=("$D/$f"); i=$((i + 1)); done
n=0
for ((i = 0; i < ${#F[@]}; i += 32)); do
  P=("${F[@]:i:32}"); N=${#P[@]}; ARGS=(); FC=""; LAY=""
  H=$(ffprobe -v error -show_entries stream=width,height -of csv=p=0 "${P[0]}" | awk -F, -v w="$W" '{print int(w * $2 / $1)}')
  for ((k = 0; k < N; k++)); do ARGS+=(-i "${P[k]}"); FC+="[$k:v]scale=$W:$H[s$k];"; LAY+="$((k % 8 * W))_$((k / 8 * H))|"; done
  for ((k = 0; k < N; k++)); do FC+="[s$k]"; done
  if [ "$N" = 1 ]; then ffmpeg -v error -y -i "${P[0]}" -vf "scale=$W:$H" -frames:v 1 "$OUT-$n.png"      # xstack wants two pictures or more
  else ffmpeg -v error -y ${THREADS:+-filter_complex_threads $THREADS} "${ARGS[@]}" -filter_complex "${FC}xstack=inputs=$N:layout=${LAY%|}:fill=black" -frames:v 1 "$OUT-$n.png"; fi
  n=$((n + 1))
done
echo "$n sheets: $OUT-0.png ..."
