#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# The still pictures that stand for the opening until its film is here: the poster and the slides, from the frames at the seconds
# in data-at of ../page/index.html. It also prints the tiny blurred poster as text, for .slides in ../page/take.css.
#   bash tools/slides.sh <framesDir> <out/name> [width=1920] [fps=60]
#   bash tools/slides.sh $F/op/frames ../shared/video/opening 1920
#   bash tools/slides.sh $F/tall ../shared/video/opening-tall 1080
# A frame is enough for each: node tools/render.mjs ... --from 276 --to 277 writes f00276.png.
set -euo pipefail
FRAMES=$1; OUT=$2; W=${3:-1920}; FPS=${4:-60}; N=0
cd "$(dirname "$0")/.."
for AT in $(grep -o 'data-at="[0-9.]*"' ../page/index.html | grep -o '[0-9.]*[0-9]'); do
  FRAME=$FRAMES/$(printf 'f%05d.png' "$(awk "BEGIN { print int($AT * $FPS + .5) }")")
  if [ $N = 0 ]; then TO=$OUT-poster.webp; FIRST=$FRAME; else TO=$OUT-slide-$N.webp; fi
  cwebp -quiet -q 70 -m 6 -sharp_yuv -resize "$W" 0 "$FRAME" -o "$TO"
  echo "$TO from $AT s, $(($(wc -c < "$TO") / 1000)) KB"; N=$((N + 1))
done
TINY=$(mktemp); trap 'rm -f "$TINY"' EXIT
cwebp -quiet -q 40 -m 6 -resize 48 0 "$FIRST" -o "$TINY"
echo "data:image/webp;base64,$(base64 < "$TINY" | tr -d '\n')"
