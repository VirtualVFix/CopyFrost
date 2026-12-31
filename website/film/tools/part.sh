#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Makes the files of one part of the opening, or of all: it renders the frames of the wide and the upright cut, then writes
# PART.mp4, PART-small.mp4, PART-tall.mp4, PART.webp, PART-tall.webp and parts.json into ../shared/video/opening/.
#   bash tools/part.sh NAME|all OUT           OUT/NAME/wide and OUT/NAME/tall take the frames (20 GB for all of them)
#   STEP=render or STEP=encode                only the one half: new files from the frames that are there, for example
#   CUT=wide or CUT=tall                      only that cut (PART-small.mp4 belongs to the wide one)
#   JOBS=2 THREADS=3                          render jobs, never more than two, and cores of an encoder. The two never run together.
# The quality at rest is the same number for all parts, so a dissolve from one to the next shows no change of it. Where the whole
# picture moves (`moves` in tools/times.mjs) a file gets MOVES times the bits, because sharp edges can't be seen there.
# At the end it says when a file or all of them together are too heavy: then lower MOVES_*, or raise CRF_* and encode all parts again.
set -euo pipefail
cd "$(dirname "$0")/.."
NAME=$1; OUT=$2; STEP=${STEP:-all}; CUT=${CUT:-both}; JOBS=${JOBS:-2}; THREADS=${THREADS:-3}
CRF_WIDE=${CRF_WIDE:-24}; CRF_SMALL=${CRF_SMALL:-26}; CRF_TALL=${CRF_TALL:-26}
MOVES_WIDE=${MOVES_WIDE:-0.45}; MOVES_SMALL=${MOVES_SMALL:-0.5}; MOVES_TALL=${MOVES_TALL:-0.35}
TO=../shared/video/opening; FPS=60
[ "$JOBS" -le 2 ] || { echo "at most two jobs"; exit 1; }
mkdir -p "$OUT" "$TO"; OUT=$(cd "$OUT" && pwd)
# name, frames, second of the still picture and the moving frames of each part, as 24-84/276-336
LIST=$(node tools/times.mjs | sed -n 's/^\([a-z]*\): [0-9.]* s, \([0-9]*\) frames, still picture at \([0-9.]*\) s, moves \(.*\)$/\1 \2 \3 \4/p' | awk '{ m = $4; for (i = 5; i <= NF; i++) m = m "/" $i; print $1, $2, $3, m }')
[ "$NAME" = all ] || LIST=$(grep "^$NAME " <<< "$LIST") || { echo "no part $NAME"; exit 1; }

render() { # part frames cut width height query
  local DIR=$OUT/$1/$3 STEPS PIDS=() A B P
  rm -rf "$DIR"; mkdir -p "$DIR"; STEPS=$((($2 + JOBS - 1) / JOBS))
  for ((A = 0; A < $2; A += STEPS)); do
    B=$((A + STEPS)); [ $B -gt "$2" ] && B=$2
    node tools/render.mjs opening/index.html "$DIR" --query "part=$1$6" --w "$4" --h "$5" --fps $FPS --from $A --to $B > "$OUT/$1/$3-$A.log" 2>&1 < /dev/null & PIDS+=($!)
  done
  for P in "${PIDS[@]}"; do wait "$P" || { cat "$OUT/$1/$3"-*.log; exit 1; }; done
  if grep -h pageerror "$OUT/$1/$3"-*.log; then exit 1; fi
  [ "$(find "$DIR" -name 'f*.png' | wc -l)" -eq "$2" ] || { echo "$1 $3: frames are missing"; exit 1; }
  echo "$1 $3: $2 frames"
}
# Colour: BT.709 matrix, limited range, sRGB transfer tag (a bt709 transfer tag renders differently in Safari). One key frame at the
# beginning, and more only where the picture changes at once. No sound, no metadata, and the table of the file comes first.
encode() { # part cut file width crf level kbit/s at most, moving frames, their share of the bits
  local VF="scale=$4:-2:flags=lanczos,scale=out_color_matrix=bt709:out_range=tv:flags=accurate_rnd+full_chroma_int,format=yuv420p" ZONES=""
  [ "$8" = nothing ] || ZONES=":zones=$(sed "s/\([0-9]*\)-\([0-9]*\)/\1,\2,b=$9/g" <<< "$8")"
  ffmpeg -v error -y -filter_threads "$THREADS" -threads "$THREADS" -framerate $FPS -i "$OUT/$1/$2/f%05d.png" \
    -vf "$VF,setparams=range=tv:color_primaries=bt709:color_trc=iec61966-2-1:colorspace=bt709" \
    -c:v libx264 -preset slower -crf "$5" -maxrate "$7k" -bufsize "$(($7 * 4 / 3))k" -profile:v high -level:v "$6" -x264-params "aq-mode=3:bframes=8:psy-rd=0.4,0$ZONES" -g 600 \
    -threads "$THREADS" -bsf:v filter_units=remove_types=6 -an -map_metadata -1 -fflags +bitexact -flags:v +bitexact -movflags +faststart "$TO/$3" < /dev/null
}
still() { # part cut second file width quality
  cwebp -quiet -q "$6" -m 6 -sharp_yuv -resize "$5" 0 "$OUT/$1/$2/$(printf f%05d.png "$(awk "BEGIN { print int($3 * $FPS + .5) }")")" -o "$TO/$4"
}
tiny() { # part cut second: the still 48 px wide as text, for .slides in ../page/take.css, seen until the poster is here
  cwebp -quiet -q 40 -m 6 -resize 48 0 "$OUT/$1/$2/$(printf f%05d.png "$(awk "BEGIN { print int($3 * $FPS + .5) }")")" -o "$OUT/tiny.webp"
  echo "$2: data:image/webp;base64,$(base64 < "$OUT/tiny.webp" | tr -d '\n')"; rm "$OUT/tiny.webp"
}
weigh() { # what the page allows, in KB of 1000 bytes: one file, all of them
  local KIND ONE ALL SUM F KB
  while read -r KIND ONE ALL; do
    SUM=0
    for F in "$TO"/*.mp4; do
      case "$F" in *-small.mp4) [ "$KIND" = small ] ;; *-tall.mp4) [ "$KIND" = tall ] ;; *) [ "$KIND" = wide ] ;; esac || continue
      KB=$((($(wc -c < "$F") + 999) / 1000)); SUM=$((SUM + KB)); [ $KB -le "$ONE" ] || echo "TOO HEAVY: $(basename "$F") has $KB of $ONE KB"
    done
    echo "$KIND: $SUM of $ALL KB$([ $SUM -le "$ALL" ] || echo ", TOO HEAVY")"
  done <<< $'wide 1250 8600\nsmall 380 2700\ntall 480 3500'
}

if [ "$STEP" != encode ]; then
  while read -r P N AT MOVE; do [ "$CUT" = tall ] || render "$P" "$N" wide 2560 1600 ""; done <<< "$LIST"
  while read -r P N AT MOVE; do [ "$CUT" = wide ] || render "$P" "$N" tall 1280 960 "&tall=1"; done <<< "$LIST"
fi
if [ "$STEP" != render ]; then
  while read -r P N AT MOVE; do
    if [ "$CUT" != tall ]; then
      encode "$P" wide "$P.mp4" 2560 "$CRF_WIDE" 5.1 6000 "$MOVE" "$MOVES_WIDE"; encode "$P" wide "$P-small.mp4" 1280 "$CRF_SMALL" 4.0 2400 "$MOVE" "$MOVES_SMALL"; still "$P" wide "$AT" "$P.webp" 1920 "${WEBP_WIDE:-70}"
    fi
    if [ "$CUT" != wide ]; then encode "$P" tall "$P-tall.mp4" 1280 "$CRF_TALL" 4.2 2400 "$MOVE" "$MOVES_TALL"; still "$P" tall "$AT" "$P-tall.webp" 1080 "${WEBP_TALL:-70}"; fi
    if [ "$P" = freeze ]; then for C in wide tall; do [ -d "$OUT/$P/$C" ] && tiny "$P" $C "$AT"; done; fi
    (cd "$TO" && ls -l "$P".* "$P"-* | awk '{ printf "%s %d KB  ", $NF, $5 / 1000 } END { print "" }')
  done <<< "$LIST"
  node tools/parts.mjs > "$TO/parts.json"
  weigh
fi
