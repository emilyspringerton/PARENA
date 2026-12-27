#!/usr/bin/env python3
"""cf_icon_gen.py -- assets/cutforge/cutforge.ico: two clips, a cut between them, the playhead on it. Needs Pillow."""
import os
from PIL import Image, ImageDraw
S = 1024
im = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
d.rounded_rectangle((32, 32, S - 32, S - 32), 200, fill=(30, 33, 38, 255))
d.rounded_rectangle((120, 330, 470, 610), 48, fill=(45, 118, 232, 255)); d.rounded_rectangle((554, 330, 904, 610), 48, fill=(255, 205, 72, 255))
d.rounded_rectangle((120, 676, 904, 800), 40, fill=(38, 130, 96, 255))
d.rounded_rectangle((490, 170, 534, 860), 20, fill=(255, 92, 80, 255)); d.rounded_rectangle((432, 150, 592, 262), 44, fill=(255, 92, 80, 255))
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "cutforge", "cutforge.ico")
im.resize((256, 256), Image.LANCZOS).save(out, sizes=[(s, s) for s in (16, 24, 32, 48, 64, 128, 256)])
