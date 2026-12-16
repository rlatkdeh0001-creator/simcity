"""Backgrounds + real thumbnails for the F2 mockups (real Godot captures only, no generated art).
- bg-city-W.png  : s1/s2. = f1-unlock-map-20261215/mock/bg-s2-A-W.png (renderer-compare city.png, zoom 0.9; the 1280 one is the
                   same map crop (600,60) + the dock rows of the real 1280x820 capture e4e small-1280.png). Copied unchanged.
- bg-s3-W.png    : s3 (budget window 'policy' tab). Source f1-map-20261215/01-start.png (new F1 map, 1920x1080).
                   budget_window.gd:36 dims the whole screen with a translucent ColorRect; the mockup uses an opaque per-pixel
                   mix with #142b37 (same capture pixels, no translucency). 1280 = map crop (320,130) + small-1280 dock rows.
- thumb/<id>.png : the game's real thumbnails (assets/ui/thumbnails, 256x192), copied; thumb/<id>-grey.png = opaque luma*0.72
                   (option A of s2; the game today modulates with alpha .7 = translucent, asset_thumbnail_button.gd:74).
- measure.json   : pause button and category button rects measured on the dock pixels.
"""
import json, os, shutil
from PIL import Image
D = r"D:/project/simcity/docs/concepts/f2-milestones-cards-20261216/mock"
F1 = r"D:/project/simcity/docs/concepts/f1-unlock-map-20261215/mock"
G = r"D:/project/simcity-e5e-merge/cities_do"
START = r"D:/project/simcity-f1-map/artifacts/f1-map-20261215/01-start.png"
SMALL = r"D:/project/simcity/artifacts/e4e-road-menu-tabs-20261129/small-1280.png"
DOCK = (16, 38, 51)
os.makedirs(D + "/thumb", exist_ok=True)
for w in (1920, 1280):
    shutil.copyfile(F1 + "/bg-s2-A-%d.png" % w, D + "/bg-city-%d.png" % w)
big = Image.open(START).convert("RGB"); small = Image.open(SMALL).convert("RGB")
assert big.size == (1920, 1080) and small.size == (1280, 820)
assert big.getpixel((40, 888)) == DOCK and small.getpixel((40, 628)) == DOCK
s3 = {1920: big.copy()}
im = Image.new("RGB", (1280, 820)); im.paste(big.crop((320, 130, 1600, 754)), (0, 0)); im.paste(small.crop((0, 624, 1280, 820)), (0, 624))
s3[1280] = im
for w, im in s3.items():
    Image.blend(im, Image.new("RGB", im.size, (20, 43, 55)), 0.62).save(D + "/bg-s3-%d.png" % w)
for k in ["elementary-school", "high-school", "technical-college", "university", "power-coal", "waste-incinerator", "water-water-tower"]:
    src = G + "/assets/ui/thumbnails/%s.png" % k
    shutil.copyfile(src, D + "/thumb/%s.png" % k)
    t = Image.open(src).convert("RGB"); g = t.convert("L").point(lambda v: int(round(v * 0.72)))
    Image.merge("RGB", (g, g, g)).save(D + "/thumb/%s-grey.png" % k)

def runs(im, y, x0, x1):
    out, s = [], None
    for x in range(x0, x1):
        d = im.getpixel((x, y)) != DOCK
        if d and s is None: s = x
        if not d and s is not None: out.append((s, x)); s = None
    if s is not None: out.append((s, x1))
    return out
def vext(im, x, y0, y1):
    ys = [y for y in range(y0, y1) if im.getpixel((x, y)) != DOCK]
    return ys[0], ys[-1] + 1
meas = {}
for w, top in ((1920, 884), (1280, 624)):
    im = Image.open(D + "/bg-city-%d.png" % w).convert("RGB")
    # pause button: first run on the 1x / pause row (left status box)
    yb = top + 166
    r = [q for q in runs(im, yb, 0, 200) if q[1] - q[0] > 40]
    px0, px1 = r[0]; py0, py1 = vext(im, (px0 + px1) // 2 - 20, top + 120, top + 196)
    # category buttons: runs on a row through the button bodies
    xs = 551 if w == 1920 else 231
    cr = [q for q in runs(im, top + 62, xs - 4, xs + 750) if q[1] - q[0] > 40]
    cy0, cy1 = vext(im, cr[8][0] + 3, top + 4, top + 96)
    meas[str(w)] = {"pause": [px0, py0, px1 - px0, py1 - py0], "cats": [[a, cy0, b - a, cy1 - cy0] for a, b in cr]}
    print(w, "pause", meas[str(w)]["pause"], "cats", len(cr), meas[str(w)]["cats"][:3], "...")
json.dump(meas, open(D + "/measure.json", "w"), indent=1)
with open(D + "/fonts.css", "w", encoding="utf-8") as f:
    f.write('/* The game has no bundled UI font file; Godot falls back to the system font (Malgun Gothic on Korean Windows). */\n'
            '@font-face{font-family:"GameKR";src:local("Malgun Gothic"),local("MalgunGothic");font-weight:400}\n'
            '@font-face{font-family:"GameKR";src:local("Malgun Gothic Bold"),local("MalgunGothicBold");font-weight:700}\n')
print("done")
