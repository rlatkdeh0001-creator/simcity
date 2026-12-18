# Probe bg-s2 (city capture zoom 0.9): outside colour, diamond edges, 1280 crop offset, building cut-out alignment.
from PIL import Image, ImageChops, ImageStat
M = r"D:/project/simcity-e5e-merge/docs/concepts/f5-economy-20261217/mock"
IV = r"D:/project/simcity-e5e-merge/docs/concepts/info-views-20261209/mock"
b = Image.open(M + "/bg-s2-1920.png").convert("RGB")
s = Image.open(M + "/bg-s2-1280.png").convert("RGB")
print("corner colours", b.getpixel((5, 5)), b.getpixel((5, 870)), b.getpixel((1915, 5)), b.getpixel((1915, 870)), "green", b.getpixel((960, 500)))
out = b.getpixel((5, 5))
def isout(c): return abs(c[0]-out[0]) + abs(c[1]-out[1]) + abs(c[2]-out[2]) < 12
# per row: first/last non-outside x on each side
for y in (0, 100, 200, 300, 400, 500, 560, 600, 700, 800, 880):
    xs = [x for x in range(1920) if not isout(b.getpixel((x, y)))]
    print("y", y, "map x", (xs[0], xs[-1]) if xs else None)
# 1280 crop offset: match a 200x150 patch of the 1280 map
pat = s.crop((400, 200, 600, 350)); best = None
for oy in range(0, 300, 2):
    for ox in range(0, 700, 2):
        d = ImageStat.Stat(ImageChops.difference(b.crop((400 + ox, 200 + oy, 600 + ox, 350 + oy)).resize((50, 38)), pat.resize((50, 38)))).mean
        v = sum(d)
        if best is None or v < best[0]: best = (v, ox, oy)
print("1280 offset coarse", best)
v0, ox0, oy0 = best
for oy in range(oy0 - 2, oy0 + 3):
    for ox in range(ox0 - 2, ox0 + 3):
        d = sum(ImageStat.Stat(ImageChops.difference(b.crop((400 + ox, 200 + oy, 600 + ox, 350 + oy)), pat)).mean)
        if d < best[0] or (ox, oy) == (ox0, oy0): best = (d, ox, oy)
print("1280 offset fine", best)
for f in ("obj-b3-1920.png", "obj-b3f-1920.png", "obj-b3v2-1920.png", "bg-1920.png"):
    o = Image.open(IV + "/" + f); print(f, o.mode, o.size)
o = Image.open(IV + "/obj-b3-1920.png").convert("RGBA")
a = o.getchannel("A"); print("alpha values", sorted(set(a.getdata()))[:5], "bbox", a.getbbox())
# does it align with bg-s2? compare opaque pixels
diff = n = 0
for y in range(0, 880, 3):
    for x in range(0, 1920, 3):
        p = o.getpixel((x, y))
        if p[3] == 255:
            q = b.getpixel((x, y)); diff += abs(p[0]-q[0]) + abs(p[1]-q[1]) + abs(p[2]-q[2]); n += 1
print("opaque px", n, "mean diff vs bg-s2", diff / max(n, 1))
