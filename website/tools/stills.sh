#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# The small pictures of the simple page, 640 px wide: one for each picture beside a scene of ../page/index.html.
# A visitor on a slow line sees them until the tour is here. Whoever wants no motion, or has no scripts, gets the full ones.
#   bash tools/stills.sh [OUT]      after a new picture. OUT is page/img/still if it isn't given.
set -euo pipefail
cd "$(dirname "$0")/../page"
out=${1:-img/still}
mkdir -p "$out"
grep '<figure class="still' index.html | grep -o '<img src="[^"]*"' | sed 's/<img src="//;s/"$//' | while read -r file; do
  cwebp -quiet -q 58 -m 6 -sharp_yuv -resize 640 0 "$file" -o "$out/$(basename "$file")" < /dev/null
done
