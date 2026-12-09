"""Backgrounds + road geometry for the info-view mockups (real Godot captures only, no painting).
SRC1920: artifacts/renderer-compare-20261126/gl_compatibility/city.png (1920x1080, gl_compatibility = game renderer,
         city_zoom 0.9 per frames.json, 3x3 road grid, 24 houses, cars; bottom dock from y~884).
SRC1280: artifacts/e4e-road-menu-tabs-20261129/small-1280.png (1280x820 real default-window capture; only its
         bottom dock rows are used, the map above it shows an empty plot with the road drawer open).
- bg-1920.png: SRC1920 as is.
- bg-1280.png: SRC1920 map crop (x0,y0)..+1280x(dock_top_1280) on top + SRC1280 dock rows at the bottom.
  Both pieces are real captures at the same pixel scale (stretch disabled), spliced at the dock edge.
- roads.json: road centre lines found in SRC1920 (2:1 isometric lines, asphalt-pixel histogram).
"""
import os, json, math
from PIL import Image
OUT = r"D:/project/simcity/docs/concepts/info-views-20261209/mock"
A = r"D:/project/simcity/artifacts"
SRC1920 = A + r"/renderer-compare-20261126/gl_compatibility/city.png"
SRC1280 = A + r"/e4e-road-menu-tabs-20261129/small-1280.png"
os.makedirs(OUT, exist_ok=True)
big = Image.open(SRC1920).convert("RGB"); small = Image.open(SRC1280).convert("RGB")
assert big.size == (1920, 1080) and small.size == (1280, 820), (big.size, small.size)

def dock_top(im):
    # first row of the 1px #38515e dock border (bottom_ui.gd:238) followed by dock colour #102633
    W, H = im.size
    for y in range(H - 300, H - 1):
        cols = [im.getpixel((x, y)) for x in range(0, W, 4)]
        n = sum(1 for c in cols if abs(c[0] - 56) < 14 and abs(c[1] - 81) < 14 and abs(c[2] - 94) < 14)
        if n > 0.95 * len(cols) and im.getpixel((40, y + 4)) == (16, 38, 51):
            return y
dt_big, dt_small = dock_top(big), dock_top(small)
print("dock top 1920:", dt_big, " dock top 1280:", dt_small)

# ---- road detection on the 1920 map area ----
px = big.load()
pts = []
for y in range(0, dt_big - 10):
    for x in range(0, 1920):
        r, g, b = px[x, y]
        m = (r + g + b) / 3
        if max(r, g, b) - min(r, g, b) < 14 and 50 < m < 120:
            pts.append((x, y))
print("asphalt px", len(pts))

def hist(slope, sign):
    h = {}
    for x, y in pts:
        c = math.floor(y - sign * slope * x)  # floor, not round: round() bins half-integers to even only
        h[c] = h.get(c, 0) + 1
    return h

roads = {}
for sign in (1, -1):
    best = None
    for k in range(-8, 9):
        s = 0.5 + k * 0.0025
        h = hist(s, sign)
        pk = max(h.values())
        if best is None or pk > best[0]: best = (pk, s, h)
    pk, s, h = best
    peaks = []
    for c in sorted(h, key=lambda c: -h[c]):
        if h[c] < 0.3 * pk: break
        if all(abs(c - p) > 40 for p in peaks): peaks.append(c)
    peaks = sorted(peaks)[:6]
    fam = []
    for p in peaks:
        # grow the band across lane markings (yellow/white lines leave 1-3 low bins inside the asphalt)
        lo = p
        while any(h.get(lo - k, 0) > 0.35 * h[p] for k in range(1, 6)): lo -= 1
        hi = p
        while any(h.get(hi + k, 0) > 0.35 * h[p] for k in range(1, 6)): hi += 1
        mid = (lo + hi) / 2
        # extent along x: road pixels within the band
        xs = sorted(x for x, y in pts if lo <= y - sign * s * x <= hi)
        # longest run allowing gaps of 40px
        runs, st, pv = [], xs[0], xs[0]
        for x in xs[1:]:
            if x - pv > 40: runs.append((st, pv)); st = x
            pv = x
        runs.append((st, pv))
        run = max(runs, key=lambda r: r[1] - r[0])
        fam.append({"c": round(mid, 1), "lo": lo, "hi": hi, "x0": run[0], "x1": run[1], "peak": h[p]})
    roads["down" if sign == 1 else "up"] = {"slope": s, "lines": fam}
    print("family y=%s%.4f*x+c" % ("+" if sign == 1 else "-", s), fam)

crop = (320, 98)  # 1920 map piece shown in the 1280 window (grid centred)
json.dump({"src": SRC1920, "dock_top_1920": dt_big, "dock_top_1280": dt_small, "crop_1280": crop, "roads": roads},
          open(os.path.join(OUT, "roads.json"), "w", encoding="utf-8"), indent=1)
big.save(os.path.join(OUT, "bg-1920.png"))
b12 = Image.new("RGB", (1280, 820))
b12.paste(big.crop((crop[0], crop[1], crop[0] + 1280, crop[1] + dt_small)), (0, 0))
b12.paste(small.crop((0, dt_small, 1280, 820)), (0, dt_small))
b12.save(os.path.join(OUT, "bg-1280.png"))
with open(os.path.join(OUT, "fonts.css"), "w", encoding="utf-8") as f:
    f.write('/* The game has no bundled UI font file (cities_do/ has no .ttf/.otf); Godot falls back to the system font.\n'
            '   On Windows Korean that is Malgun Gothic, so the mock uses the same local font. */\n'
            '@font-face{font-family:"GameKR";src:local("Malgun Gothic"),local("MalgunGothic");font-weight:400}\n'
            '@font-face{font-family:"GameKR";src:local("Malgun Gothic Bold"),local("MalgunGothicBold");font-weight:700}\n')
print("wrote bg-1920.png bg-1280.png roads.json fonts.css")
