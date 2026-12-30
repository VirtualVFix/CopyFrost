#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Renders every frame of a scene, in parallel jobs. It clears the folder first and counts the frames at the end.
#   bash tools/render-all.sh <scene> <framesDir> <width> <height> <fps> [jobs=2] [from=0] [to=all]
#   bash tools/render-all.sh opening /tmp/op/frames 2560 1600 60
#   bash tools/render-all.sh opening /tmp/op/frames 2560 1600 60 2 2100 2300    (a part: only these frames are replaced)
# The length comes from the scene (tools/times.mjs). Never more than three jobs: other people render on this Mac.
set -euo pipefail
cd "$(dirname "$0")/.."
SCENE=$1; OUT=$2; W=$3; H=$4; FPS=$5; JOBS=${6:-2}; FROM=${7:-0}
ALL=$(node tools/times.mjs "$SCENE" "$FPS" | sed -n 's/^length .* s, \([0-9]*\) frames.*/\1/p')
TO=${8:-$ALL}
[ "$JOBS" -le 3 ] || { echo "at most three jobs"; exit 1; }
if [ "$FROM" = 0 ] && [ "$TO" = "$ALL" ]; then rm -rf "$OUT"; fi
mkdir -p "$OUT"
STEP=$(( (TO - FROM + JOBS - 1) / JOBS )); PIDS=()
for ((j = 0; j < JOBS; j++)); do
  A=$((FROM + j * STEP)); B=$((A + STEP)); [ "$B" -gt "$TO" ] && B=$TO
  node tools/render.mjs "$SCENE/index.html" "$OUT" --w "$W" --h "$H" --fps "$FPS" --from "$A" --to "$B" > "$OUT/../render-$j.log" 2>&1 &
  PIDS+=($!)
done
for p in "${PIDS[@]}"; do wait "$p"; done
tail -q -n 1 "$OUT"/../render-*.log
N=$(find "$OUT" -name 'f*.png' | wc -l | tr -d ' ')
echo "$N frames in $OUT, the scene has $ALL"
grep -l pageerror "$OUT"/../render-*.log && { echo "page errors, see the logs"; exit 1; } || true
