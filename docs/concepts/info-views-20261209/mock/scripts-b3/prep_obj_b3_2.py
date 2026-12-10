"""B3-2 object layers (new files; obj-b3-*.png kept for s4/s5b, whose PNGs are not recaptured).
1. obj-b3v2-*.png (s5): obj-b3 minus the light-green verge pixels left along the road edges
   (they showed as thin ground-coloured lines on top of the paint).  Only pixels in a margin zone
   around each asphalt band and outside every house bbox are touched.
2. obj-b3f-*.png (s6): obj-b3v2 minus every pixel of the asphalt bands (roads.json lo..hi along the
   line's x0..x1), so the opaque road bands painted under it stay visible; houses stay above the bands.
Alpha stays binary (0/255).  Also writes a debug crop for a visual check.
"""
import json, math, os
from PIL import Image
D = r"D:/project/simcity/docs/concepts/info-views-20261209/mock"
HERE = os.path.dirname(os.path.abspath(__file__))
R = json.load(open(D + "/roads.json", encoding="utf-8"))
G = json.load(open(D + "/geo-b3.json", encoding="utf-8"))
TOP, T12 = R["dock_top_1920"], R["dock_top_1280"]; CX, CY = R["crop_1280"]
DOWN, UP = R["roads"]["down"]["lines"], R["roads"]["up"]["lines"]
M = G["margin"]; ZONE = M + 10
def U(x, y): return math.floor(y - 0.5 * x)
def V(x, y): return math.floor(y + 0.5 * x)
obj = Image.open(D + "/obj-b3-1920.png").convert("RGBA"); op = obj.load()
boxes = [h["bbox"] for h in G["houses"]]
def in_house(x, y): return any(b[0] <= x <= b[2] and b[1] <= y <= b[3] for b in boxes)
def zone(x, y, lo_pad, hi_pad):
    u, v = U(x, y), V(x, y)
    for L in DOWN:
        if L["x0"] - 6 <= x <= L["x1"] + 6 and L["lo"] - lo_pad <= u <= L["hi"] + hi_pad: return True
    for L in UP:
        if L["x0"] - 6 <= x <= L["x1"] + 6 and L["lo"] - lo_pad <= v <= L["hi"] + hi_pad: return True
    return False
v2 = obj.copy(); p2 = v2.load(); verge = 0; greens = {}
for y in range(TOP):
    for x in range(1920):
        c = op[x, y]
        if c[3] == 0: continue
        if c[1] > c[0] + 8 and c[1] > c[2] + 8 and zone(x, y, ZONE, ZONE) and not in_house(x, y):
            p2[x, y] = (0, 0, 0, 0); verge += 1; greens[c[:3]] = greens.get(c[:3], 0) + 1
print("verge pixels cleared", verge, "top colours", sorted(greens.items(), key=lambda t: -t[1])[:6])
f = v2.copy(); pf = f.load(); band = 0; house_in_band = 0
for y in range(TOP):
    for x in range(1920):
        if pf[x, y][3] == 0: continue
        if zone(x, y, 0, 0):
            if in_house(x, y): house_in_band += 1
            pf[x, y] = (0, 0, 0, 0); band += 1
print("band pixels cleared", band, "of which inside a house bbox", house_in_band)
for name, im in (("obj-b3v2", v2), ("obj-b3f", f)):
    im.save("%s/%s-1920.png" % (D, name))
    s = Image.new("RGBA", (1280, 820), (0, 0, 0, 0)); s.paste(im.crop((CX, CY, CX + 1280, CY + T12)), (0, 0))
    s.save("%s/%s-1280.png" % (D, name))
    for W in (1920, 1280):
        a = sorted(set(Image.open("%s/%s-%d.png" % (D, name, W)).getchannel("A").getdata()))
        assert a == [0, 255], (name, W, a); print(name, W, "alpha", a)
# debug: s6 layer over magenta, crop around the city
dbg = Image.new("RGBA", (1920, 1080), (255, 0, 255, 255)); dbg.alpha_composite(f)
dbg.crop((360, 60, 1580, 760)).convert("RGB").save(HERE + "/dbg_objf.png")
dbg = Image.new("RGBA", (1920, 1080), (255, 0, 255, 255)); dbg.alpha_composite(v2)
dbg.crop((360, 60, 1580, 760)).convert("RGB").save(HERE + "/dbg_objv2.png")
print("ok")
