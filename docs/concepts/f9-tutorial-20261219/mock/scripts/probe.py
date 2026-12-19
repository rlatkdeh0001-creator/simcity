"""Probe the real F6b captures: image sizes, the dock menu button row (구획 = first button), alert column and view bar.
Prints colour runs along a horizontal line through the dock buttons and a vertical line through the first button."""
from PIL import Image
SRC = r"D:/project/simcity-f4/artifacts/f6b-services-20261219/notice-power-%d.png"
def runs(px, pts):
    out, last, start = [], None, None
    for i, p in enumerate(pts):
        c = px[p][:3]
        if c != last:
            if last is not None: out.append((start, i - 1, last))
            last, start = c, i
    out.append((start, len(pts) - 1, last))
    return out
for W, H in ((1920, 1080), (1280, 820)):
    im = Image.open(SRC % W).convert("RGB"); px = im.load()
    print(W, im.size)
    top = H - 196
    y = top + 30
    xs = list(range(0, W))
    r = [(a, b, c) for a, b, c in runs(px, [(x, y) for x in xs]) if b - a >= 0]
    # print boundaries where the colour is a light border-ish colour
    print(" row y", y, [(a, b, c) for a, b, c in r if b - a < 4][:60])
    # first button vertical extent: scan x at its left border + 6
    for x0 in range(200, W // 2):
        c = px[x0, y]
        if sum(c) > 300: break
    print(" first light px at y", y, "x", x0, px[x0, y])
    col = [(x0 + 4, yy) for yy in range(top, H)]
    print(" col", [(a + top, b + top, c) for a, b, c in runs(px, col)][:20])
    # alert column right edge at y=40
    print(" alert row y40", [(a, b, c) for a, b, c in runs(px, [(x, 40) for x in range(0, 420)]) if b - a < 4][:12])
    # alert bottom: x=30
    print(" alert col x30", [(a, b, c) for a, b, c in runs(px, [(30, yy) for yy in range(0, 300)]) if b - a < 4][:24])
    # view bar box
    print(" viewbar y200", [(a, b, c) for a, b, c in runs(px, [(x, 200) for x in range(W - 220, W)]) if b - a < 4][:12])
    print(" viewbar x", W - 60, [(a, b, c) for a, b, c in runs(px, [(W - 60, yy) for yy in range(0, top)]) if b - a < 3][:6], "...",
          [(a, b, c) for a, b, c in runs(px, [(W - 60, yy) for yy in range(0, top)]) if b - a < 3][-4:])
