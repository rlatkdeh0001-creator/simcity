# Find real 1920x1080 captures that show the map edge (dark outside area) in the map region (y < 884).
import os, glob
from PIL import Image
roots = [r"D:/tools/validation", r"D:/project/simcity-e5e-merge/docs/concepts", r"D:/project/simcity/docs/concepts"]
res = []
for r in roots:
    for p in glob.glob(r + "/**/*.png", recursive=True):
        if "f5-economy" in p: continue
        try:
            im = Image.open(p)
            if im.size != (1920, 1080): continue
            im = im.convert("RGB").crop((0, 0, 1920, 880)).resize((192, 88))
            px = list(im.getdata())
            dark = sum(1 for c in px if max(c) < 24)
            res.append((dark / len(px), p))
        except Exception as e:
            pass
res.sort(reverse=True)
for f, p in res[:40]:
    print("%.3f %s" % (f, p))
print(len(res))
