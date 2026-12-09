"""Backgrounds for front-menus mockups (real Godot captures only, no painting).
SRC: artifacts/renderer-compare-20261126/gl_compatibility/building.png (1920x1080, gl_compatibility = game renderer,
     seed 20261114, 6 roads / 24 houses / 24 cars; HUD bottom bar starts at y~884).
- bg-title.png: crop x0..1561, y0..878 (map only, above the HUD; 16:9) -> scaled 1.23x to 1920x1080 (main menu,
  settings from the main menu). The real title background is not decided yet; this is a stand-in cut from a game frame.
- bg-game.png: the full frame as is (in-game Esc -> save/load, HUD visible under the panel).
"""
import os, shutil
from PIL import Image
D = r"D:/project/simcity/docs/concepts/front-menus-20261209/mock"
SRC = r"D:/project/simcity/artifacts/renderer-compare-20261126/gl_compatibility/building.png"
os.makedirs(D, exist_ok=True)
im = Image.open(SRC).convert("RGB")
assert im.size == (1920, 1080), im.size
# find HUD top: first row from the bottom-half where the dark HUD colour spans most of the width
hud_top = None
for y in range(700, 1080):
    row = [im.getpixel((x, y)) for x in range(0, 1920, 16)]
    dark = sum(1 for c in row if max(c) < 60)
    if dark > 0.9 * len(row):
        hud_top = y; break
print("HUD top row", hud_top)
crop_h = min(878, hud_top - 4); crop_w = round(crop_h * 16 / 9)
title = im.crop((0, 0, crop_w, crop_h)).resize((1920, 1080), Image.LANCZOS)
title.save(os.path.join(D, "bg-title.png"))
im.save(os.path.join(D, "bg-game.png"))
print("bg-title from crop", (0, 0, crop_w, crop_h), "scale %.3f" % (1920 / crop_w))
with open(os.path.join(D, "fonts.css"), "w", encoding="utf-8") as f:
    f.write('/* The game has no bundled UI font file (cities_do/ has no .ttf/.otf); Godot falls back to the system font.\n'
            '   On Windows Korean that is Malgun Gothic, so the mock uses the same local font. */\n'
            '@font-face{font-family:"GameKR";src:local("Malgun Gothic"),local("MalgunGothic");font-weight:400}\n'
            '@font-face{font-family:"GameKR";src:local("Malgun Gothic Bold"),local("MalgunGothicBold");font-weight:700}\n')
print("wrote fonts.css")
