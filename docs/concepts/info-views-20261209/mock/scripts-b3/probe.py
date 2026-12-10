"""Probe bg-1920.png: ground colour, dark outside colour, non-ground components (houses)."""
import json, collections
from PIL import Image
D = r"D:/project/simcity/docs/concepts/info-views-20261209/mock"
im = Image.open(D + "/bg-1920.png").convert("RGB"); px = im.load()
R = json.load(open(D + "/roads.json", encoding="utf-8"))
TOP = R["dock_top_1920"]
cnt = collections.Counter(px[x, y] for y in range(0, TOP, 3) for x in range(0, 1920, 3))
print("top colours", cnt.most_common(12))
try:
    import numpy; print("numpy", numpy.__version__)
except Exception as e:
    print("no numpy", e)
for p in [(960, 60), (100, 100), (960, 800), (1700, 500), (300, 700), (960, 300), (1150, 560)]:
    print(p, px[p])
