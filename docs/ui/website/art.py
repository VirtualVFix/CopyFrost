# Copyright (C) 2026 CopyFrost.
# SPDX-License-Identifier: GPL-3.0-or-later
"""Write art.js: the picture of the ferns as text. A page opened from the disk may not read the points of a picture file, and the
frost on the buttons is made from them. Run it when website/shared/art/ice-bloom-dark.webp changes."""
import base64
from pathlib import Path

HERE = Path(__file__).resolve().parent
PICTURE = HERE.parents[2] / "website/shared/art/ice-bloom-dark.webp"


def art():
    text = base64.b64encode(PICTURE.read_bytes()).decode()
    return ("// SPDX-License-Identifier: GPL-3.0-or-later\n// Written by art.py, don't change it here.\n"
            f"const FERNS = 'data:image/webp;base64,{text}';\n")


if __name__ == "__main__":
    (HERE / "art.js").write_text(art(), encoding="utf-8")
