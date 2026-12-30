#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
# Says where a frame differs from the next one: the box of the pixels that change and the largest change
# (0 to 255). tools/pairs.sh says when something moves, this says where. A box around one row is a row that
# blinks, a box around the sky with a change of 3 to 5 is only the night moving.
#   python3 tools/diffbox.py <framesDir> <frame> [<frame> ...]
import subprocess, sys
d = sys.argv[1]
for n in map(int, sys.argv[2:]):
    a, b = f'{d}/f{n:05d}.png', f'{d}/f{n + 1:05d}.png'
    W, H = map(int, subprocess.run(['ffprobe', '-v', 'error', '-show_entries', 'stream=width,height', '-of', 'csv=p=0', a],
                                   capture_output=True, text=True).stdout.strip().split(','))
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-threads', '1', '-i', a, '-i', b, '-lavfi',
                          '[0][1]blend=all_mode=difference,format=gray', '-f', 'rawvideo', '-'], capture_output=True).stdout
    ys = [y for y in range(H) if max(raw[y * W:(y + 1) * W]) > 2]
    if not ys: print(f'frame {n}: the same as the next'); continue
    cols = bytearray(W)
    for y in ys:
        row = raw[y * W:(y + 1) * W]
        for x in range(W):
            if row[x] > 2: cols[x] = 1
    xs = [x for x in range(W) if cols[x]]
    print(f'frame {n}: x {xs[0]} to {xs[-1]}, y {ys[0]} to {ys[-1]}, largest change {max(raw)}')
