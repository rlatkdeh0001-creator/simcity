"""Prepare backgrounds for road-menu-e4 mockups (real Godot captures only).
- Fills the old line-tool box (road_modes, bottom_ui.gd 1214-1216: x16..172, y680..736) with terrain colour
  sampled from a ring around it in the same capture, so the mock can redraw the box at its new place.
- Crops the real line-tool box from the E4a capture to mock/linebox.png.
- Prints x-runs of the right side of the drawer for layout constants.
"""
from PIL import Image
from statistics import median
import os
OUT = r"D:/project/simcity/docs/concepts/road-menu-e4-20261127/mock"
os.makedirs(OUT, exist_ok=True)
SRC = {"s1": r"D:/project/simcity/artifacts/e4a-one-way-20261127/e4a-one-way-draw-1920.png",
       "s2": r"D:/project/simcity/artifacts/e1-elevated-20261118/e1-native-1920.png"}
BOX = (16, 680, 172, 736)  # x0,y0,x1,y1 exclusive end
def ring(im, box, pad=6):
    x0, y0, x1, y1 = box; px = []
    for x in range(x0 - pad, x1 + pad):
        for y in (y0 - pad, y1 + pad - 1): px.append(im.getpixel((x, y)))
    for y in range(y0 - pad, y1 + pad):
        for x in (x0 - pad, x1 + pad - 1): px.append(im.getpixel((x, y)))
    return px
for key, path in SRC.items():
    im = Image.open(path).convert("RGB")
    px = ring(im, BOX)
    col = tuple(int(median(c[i] for c in px)) for i in range(3))
    spread = max(max(abs(c[i] - col[i]) for i in range(3)) for c in px)
    print(key, "terrain", col, "max ring deviation", spread)
    if key == "s1":
        im.crop((BOX[0] - 2, BOX[1] - 2, BOX[2] + 2, BOX[3] + 2)).save(os.path.join(OUT, "linebox.png"))
    out = im.copy()
    for x in range(BOX[0] - 2, BOX[2] + 2):
        for y in range(BOX[1] - 2, BOX[3] + 2): out.putpixel((x, y), col)
    out.save(os.path.join(OUT, "bg-%s.png" % key))
im = Image.open(SRC["s1"]).convert("RGB")
for y in (770, 812, 830, 852):
    runs = []; start = 1400; prev = im.getpixel((1400, y))
    for x in range(1401, 1920):
        c = im.getpixel((x, y))
        if max(abs(a - b) for a, b in zip(c, prev)) > 14:
            if x - start >= 3: runs.append((start, x - 1, prev))
            start = x
        prev = c
    runs.append((start, 1919, prev)); print("y", y, runs)
for x in (60, 1530, 1520, 1700, 1880):
    runs = []; start = 745; prev = im.getpixel((x, 745))
    for y in range(746, 880):
        c = im.getpixel((x, y))
        if max(abs(a - b) for a, b in zip(c, prev)) > 14:
            if y - start >= 2: runs.append((start, y - 1, prev))
            start = y
        prev = c
    runs.append((start, 879, prev)); print("x", x, runs)
