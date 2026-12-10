"""B3 prep (real capture only, no painting of art):
1. Remove cars from the road strips of bg-1920.png: per road piece (between crossings) and per
   across-road pixel bin, take the median colour along the road and replace outliers with it.
   (User rule: an info view hides cars.)  -> mock/bg-b3-1920.png, mock/bg-b3-1280.png
2. Object layer: every map pixel that is not ground (126,146,117) / outside (23,35,48) is copied
   with alpha 255, all others alpha 0 (binary alpha, no translucency). It is drawn ABOVE the opaque
   info paint so roads and houses stay visible while lots / ground under them are painted.
   -> mock/obj-b3-1920.png, mock/obj-b3-1280.png
3. Houses: connected non-ground components outside the road strips. Footprint rect in road
   coordinates (u=y-x/2, v=y+x/2) from each column's lowest pixel; lot = footprint grown to the
   road edge (front) + margins.  Land rect (u,v) from non-outside pixels.  -> mock/geo-b3.json
"""
import json, math, os, statistics
from PIL import Image, ImageDraw
D = r"D:/project/simcity/docs/concepts/info-views-20261209/mock"
R = json.load(open(D + "/roads.json", encoding="utf-8"))
TOP = R["dock_top_1920"]; T12 = R["dock_top_1280"]; CX, CY = R["crop_1280"]
GROUND, OUT = (126, 146, 117), (23, 35, 48)
im = Image.open(D + "/bg-1920.png").convert("RGB"); px = im.load()
W = 1920
def U(x, y): return math.floor(y - 0.5 * x)
def V(x, y): return math.floor(y + 0.5 * x)
DOWN, UP = R["roads"]["down"]["lines"], R["roads"]["up"]["lines"]
M = 6  # curb margin around the asphalt band

def band(lines, c):
    for i, L in enumerate(lines):
        if L["lo"] - M <= c <= L["hi"] + M: return i
    return -1

def piece(lines, c):
    # index of the gap between crossing bands (0..len)
    k = 0
    for L in lines:
        if c > L["hi"] + M: k += 1
    return k

def in_cross(lines, c):
    return any(L["lo"] - M <= c <= L["hi"] + M for L in lines)

# ---- 1. car removal ----
groups = {}
for y in range(TOP):
    for x in range(W):
        u, v = U(x, y), V(x, y)
        bd, bu = band(DOWN, u), band(UP, v)
        if bd >= 0 and bu < 0:
            # x extent of this line (roads.json x0..x1)
            L = DOWN[bd]
            if not (L["x0"] - 4 <= x <= L["x1"] + 4): continue
            key = ("d", bd, piece(UP, v), u)
        elif bu >= 0 and bd < 0:
            L = UP[bu]
            if not (L["x0"] - 4 <= x <= L["x1"] + 4): continue
            key = ("u", bu, piece(DOWN, u), v)
        else:
            continue
        groups.setdefault(key, []).append((x, y))
clean = im.copy(); cp = clean.load(); fixed = 0
for key, pts in groups.items():
    if len(pts) < 8: continue
    cols = [px[p] for p in pts]
    med = tuple(int(statistics.median(c[i] for c in cols)) for i in range(3))
    for p, c in zip(pts, cols):
        if sum(abs(c[i] - med[i]) for i in range(3)) > 45:
            cp[p] = med; fixed += 1
print("road groups", len(groups), "pixels replaced", fixed)
clean.save(D + "/bg-b3-1920.png")
small = Image.open(D + "/bg-1280.png").convert("RGB")
c12 = Image.new("RGB", (1280, 820)); c12.paste(clean.crop((CX, CY, CX + 1280, CY + T12)), (0, 0))
c12.paste(small.crop((0, T12, 1280, 820)), (0, T12)); c12.save(D + "/bg-b3-1280.png")

# ---- 2. object layer (binary alpha) ----
def near(c, ref, t): return sum(abs(c[i] - ref[i]) for i in range(3)) <= t
obj = Image.new("RGBA", (W, 1080), (0, 0, 0, 0)); op = obj.load(); land = []
for y in range(TOP):
    for x in range(W):
        c = cp[x, y]
        if near(c, OUT, 6): continue
        land.append((x, y))
        if near(c, GROUND, 24): continue
        op[x, y] = c + (255,)
obj.save(D + "/obj-b3-1920.png")
o12 = Image.new("RGBA", (1280, 820), (0, 0, 0, 0)); o12.paste(obj.crop((CX, CY, CX + 1280, CY + T12)), (0, 0))
o12.save(D + "/obj-b3-1280.png")
alphas = set(a for _, _, _, a in obj.getdata()) | set(a for _, _, _, a in o12.getdata())
print("object alpha values", sorted(alphas))
lu = [U(x, y) for x, y in land]; lv = [V(x, y) for x, y in land]
landr = {"u0": min(lu), "u1": max(lu), "v0": min(lv), "v1": max(lv)}
print("land uv", landr)

# ---- 3. houses ----
mask = set()
for y in range(TOP):
    for x in range(W):
        if op[x, y][3] == 0: continue
        u, v = U(x, y), V(x, y)
        if in_cross(DOWN, u) or in_cross(UP, v): continue
        c = op[x, y]
        if c[1] > c[0] + 8 and c[1] > c[2] + 8: continue  # light-green verge strips along the roads
        mask.add((x, y))
seen, comps = set(), []
for p in mask:
    if p in seen: continue
    st, comp = [p], []; seen.add(p)
    while st:
        q = st.pop(); comp.append(q)
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                n = (q[0] + dx, q[1] + dy)
                if n in mask and n not in seen: seen.add(n); st.append(n)
    xs_, ys_ = [q[0] for q in comp], [q[1] for q in comp]
    if len(comp) >= 150 and max(xs_) - min(xs_) <= 90 and max(ys_) - min(ys_) <= 90: comps.append(comp)
print("components", len(comps))
houses = []
for comp in comps:
    low = {}
    for x, y in comp:
        if y > low.get(x, -1): low[x] = y
    us = [U(x, y) for x, y in low.items()]; vs = [V(x, y) for x, y in low.items()]
    fu0, fu1, fv0, fv1 = min(us), max(us), min(vs), max(vs)
    cu, cv = (fu0 + fu1) / 2, (fv0 + fv1) / 2
    # nearest road band: down lines are u=const, up lines are v=const
    best = None
    for fam, lines, cc in (("down", DOWN, cu), ("up", UP, cv)):
        for i, L in enumerate(lines):
            d = abs(cc - L["c"])
            if best is None or d < best[0]: best = (d, fam, i)
    _, fam, li = best; L = (DOWN if fam == "down" else UP)[li]
    g, back, side = 4, 10, 8  # gap to curb, margin behind house, margin at the sides
    if fam == "down":
        if cu > L["c"]: a0, a1 = L["hi"] + M + g, fu1 + back
        else: a0, a1 = fu0 - back, L["lo"] - M - g
        lot = {"u0": a0, "u1": a1, "v0": fv0 - side, "v1": fv1 + side}
    else:
        if cv > L["c"]: a0, a1 = L["hi"] + M + g, fv1 + back
        else: a0, a1 = fv0 - back, L["lo"] - M - g
        lot = {"v0": a0, "v1": a1, "u0": fu0 - side, "u1": fu1 + side}
    xs = [x for x, _ in comp]; ys = [y for _, y in comp]
    houses.append({"fam": fam, "line": li, "px": len(comp), "bbox": [min(xs), min(ys), max(xs), max(ys)],
                   "foot": [fu0, fu1, fv0, fv1], "lot": lot})
# split overlapping lots along the road at the midpoint
def ov(a, b): return a["u0"] < b["u1"] and b["u0"] < a["u1"] and a["v0"] < b["v1"] and b["v0"] < a["v1"]
for i, a in enumerate(houses):
    for b in houses[i + 1:]:
        A, B = a["lot"], b["lot"]
        if not ov(A, B): continue
        k = "v" if a["fam"] == "down" else "u"
        if A[k + "0"] > B[k + "0"]: A, B = B, A
        mid = (A[k + "1"] + B[k + "0"]) / 2
        A[k + "1"] = math.floor(mid) - 1; B[k + "0"] = math.floor(mid) + 1
houses.sort(key=lambda h: (h["bbox"][1], h["bbox"][0]))
for h in houses: print(h["fam"], h["line"], h["px"], h["bbox"], h["lot"])
def poly(r): return [(r["v0"] - r["u0"], (r["u0"] + r["v0"]) / 2), (r["v1"] - r["u0"], (r["u0"] + r["v1"]) / 2),
                     (r["v1"] - r["u1"], (r["u1"] + r["v1"]) / 2), (r["v0"] - r["u1"], (r["u1"] + r["v0"]) / 2)]
dbg = clean.copy(); dd = ImageDraw.Draw(dbg)
for h in houses: dd.polygon(poly(h["lot"]), outline=(255, 0, 0))
dd.polygon(poly(landr), outline=(255, 255, 0))
dbg.crop((300, 60, 1620, 760)).save(os.path.join(os.path.dirname(os.path.abspath(__file__)), "dbg_lots.png"))
json.dump({"land": landr, "houses": houses, "margin": M}, open(D + "/geo-b3.json", "w", encoding="utf-8"), indent=1)
print("wrote geo-b3.json")
