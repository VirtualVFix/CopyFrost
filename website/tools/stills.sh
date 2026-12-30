#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# The small pictures of the tour, for a visitor on a slow line. 640 px wide: one for each picture beside a scene of ../page/index.html,
# seen until the first script is here. 900 px wide: the steps of the setup, which are slides of the scene Customize until the large
# ones are here. Whoever wants no motion, or has no scripts, gets the full ones.
#   bash tools/stills.sh [OUT]      after a new picture. OUT is page/img/still if it isn't given.
set -euo pipefail
cd "$(dirname "$0")/../page"
out=${1:-img/still}
mkdir -p "$out"
{
  grep '<figure class="still' index.html | grep -o '<img src="[^"]*"' | sed 's/<img src="//;s/"$//' | grep -v /setup- | sort -u | sed 's/^/640 58 /'
  printf '900 56 ../shared/app/setup-%s-dark.webp\n' 0 code-{0,1,2,3,4,4-paste,5,6}
} | xargs -n 3 -P 4 sh -c 'exec cwebp -quiet -m 6 -sharp_yuv -resize "$1" 0 -q "$2" "$3" -o "$0/$(basename "$3")" < /dev/null' "$out"
