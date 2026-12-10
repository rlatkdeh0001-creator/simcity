"""B3: traffic-light colours tried on other info views (user 2026-12-10). -> mock/numbers-b3.js, mock/layout-b3.js
Scenes (B2 frame = right vertical bar, unchanged formula from calc_layout_b2.py):
  s4 happiness  - paint each house LOT (lots measured from the capture in prep_b3.py / geo-b3.json)
  s5 pollution  - paint the GROUND (land rect from the capture) in tiles, penalty field from assumed sources
  s6 fire range - paint the ground around one assumed fire-station lot (road-grid distance bands) and
                  paint the lots of houses outside the range red
All values are MOCK ASSUMPTIONS (not a simulation).  Level rules follow the code's value ranges:
  happiness target 0..100 (HappinessCore.cs:35), pollution penalty 0..-15 (HappinessCore.World.cs:183-194,
  heavy <=300 m 15 / <=600 m 8, light industry <=100 m 10 / <=200 m 5), service DistanceScore 10..5 or 0
  (HappinessCore.World.cs:137, 0 also when not assigned because capacity ran out, :145-157,:158).
Paint is opaque; the object layer (obj-b3-*.png, binary alpha) is drawn above it so roads/houses stay visible.
"""
import json, math, os
D = r"D:/project/simcity/docs/concepts/info-views-20261209/mock"
R = json.load(open(D + "/roads.json", encoding="utf-8"))
G = json.load(open(D + "/geo-b3.json", encoding="utf-8"))
COL = ["#2e9e4f", "#f2c230", "#f08a24", "#d63a2f"]  # same as numbers-b2.js LEVELS (green..red)
VIEWS = [("happiness", "행복", "smile"), ("police", "경찰", "police"), ("fire", "소방", "fire"),
         ("health", "의료", "health"), ("education", "교육", "education"), ("traffic", "교통", "transport"),
         ("garbage", "쓰레기", None), ("pollution", "오염", None), ("power", "전기", "power"), ("water", "수도", "water")]
SCENES = {
    "4": {"view": "happiness", "title": "행복도", "labels": ["높음", "보통", "낮음", "매우 낮음"]},
    "5": {"view": "pollution", "title": "오염", "labels": ["없음", "약함", "강함", "심함"]},
    "6": {"view": "fire", "title": "소방 범위", "labels": ["충분", "보통", "부족", "없음"]},
}
# ---- s4: assumed happiness per house (24 houses in geo order) ----
HAPPY = [82, 76, 71, 64, 58, 88, 73, 45, 91, 67, 52, 38, 79, 70, 61, 26, 55, 74, 33, 85, 48, 69, 22, 77]
assert len(HAPPY) == len(G["houses"]) == 24
def lv_happy(h): return 0 if h >= 70 else 1 if h >= 50 else 2 if h >= 30 else 3
# ---- s5: assumed pollution sources (u,v road coordinates), assumed scale 0.5 unit per metre ----
SCALE5 = 0.5
SOURCES = [{"kind": "heavy", "u": 300, "v": 900, "note": "화력 발전소 가정"},
           {"kind": "light", "u": 55, "v": 1015, "note": "공장 1곳 가정"},
           {"kind": "light", "u": -200, "v": 1300, "note": "공장 1곳 가정"}]
def penalty(u, v):
    p = 0.0
    for s in SOURCES:
        d = math.hypot(u - s["u"], v - s["v"]) / SCALE5
        if s["kind"] == "heavy": p += 15 if d <= 300 else 8 if d <= 600 else 0
        else: p += 10 if d <= 100 else 5 if d <= 200 else 0
    return min(15, p)
def lv_poll(p): return 0 if p <= 0 else 1 if p <= 5 else 2 if p <= 10 else 3
# ---- s6: assumed fire station lot, road-grid distance (|du|+|dv|, the roads are a 2:1 grid), 1 km = 75 units ----
KM6 = 75.0
STATION = {"u0": -44, "u1": -6, "v0": 976, "v1": 1024}
SU, SV = (STATION["u0"] + STATION["u1"]) / 2, (STATION["v0"] + STATION["v1"]) / 2
def fire_score(u, v):
    km = (abs(u - SU) + abs(v - SV)) / KM6
    return 0 if km > 6 else max(5, 11 - max(1, math.ceil(km - 1e-5)))  # HappinessCore.World.cs:137
def lv_fire(s): return 0 if s >= 9 else 1 if s >= 7 else 2 if s >= 5 else 3

def to_xy(u, v, ox, oy): return [round(v - u - ox, 1), round((u + v) / 2 - oy, 1)]
def rect_poly(r, ox, oy):
    return [to_xy(r["u0"], r["v0"], ox, oy), to_xy(r["u0"], r["v1"], ox, oy), to_xy(r["u1"], r["v1"], ox, oy), to_xy(r["u1"], r["v0"], ox, oy)]
def clip(poly, W, H):
    def cut(ps, inside, inter):
        out = []
        for i in range(len(ps)):
            a, b = ps[i - 1], ps[i]
            if inside(b):
                if not inside(a): out.append(inter(a, b))
                out.append(b)
            elif inside(a): out.append(inter(a, b))
        return out
    def ix(x0):
        return lambda a, b: [x0, round(a[1] + (b[1] - a[1]) * (x0 - a[0]) / (b[0] - a[0]), 1)]
    def iy(y0):
        return lambda a, b: [round(a[0] + (b[0] - a[0]) * (y0 - a[1]) / (b[1] - a[1]), 1), y0]
    ps = poly
    for inside, inter in ((lambda p: p[0] >= 0, ix(0)), (lambda p: p[0] <= W, ix(W)),
                          (lambda p: p[1] >= 0, iy(0)), (lambda p: p[1] <= H, iy(H))):
        if not ps: break
        ps = cut(ps, inside, inter)
    return ps if len(ps) >= 3 else None

LAND = G["land"]; T = 9  # tile size in road units

def tile_runs(level_fn):
    """Tile the land rect; merge consecutive same-level tiles along v into one band (fewer polygons)."""
    runs = []
    u = LAND["u0"]
    while u < LAND["u1"]:
        u1 = min(u + T, LAND["u1"] + 1); v = LAND["v0"]; cur = None
        while v < LAND["v1"]:
            v1 = min(v + T, LAND["v1"] + 1)
            lv = level_fn((u + u1) / 2, (v + v1) / 2)
            if cur and cur["lv"] == lv: cur["v1"] = v1
            else:
                if cur and cur["lv"] is not None: runs.append(cur)
                cur = {"u0": u, "u1": u1, "v0": v, "v1": v1, "lv": lv}
            v = v1
        if cur and cur["lv"] is not None: runs.append(cur)
        u = u1
    return runs

runs5 = tile_runs(lambda u, v: lv_poll(penalty(u, v)))
runs6 = tile_runs(lambda u, v: (lambda s: None if s == 0 else lv_fire(s))(fire_score(u, v)))
houses = G["houses"]
def house_center(h): return ((h["foot"][0] + h["foot"][1]) / 2, (h["foot"][2] + h["foot"][3]) / 2)
fire_house = [lv_fire(fire_score(*house_center(h))) for h in houses]
happy_lv = [lv_happy(x) for x in HAPPY]
def count(ls): return [ls.count(i) for i in range(4)]
tiles5 = {}
for r in runs5: tiles5[r["lv"]] = tiles5.get(r["lv"], 0) + (r["u1"] - r["u0"]) * (r["v1"] - r["v0"])
print("s4 happiness levels", count(happy_lv), "s6 house levels", count(fire_house), "s5 land area by level", tiles5)

num = {"views": [{"key": k, "label": l, "icon": i} for k, l, i in VIEWS], "colors": COL, "scenes": SCENES,
       "happiness": HAPPY, "happiness_levels": happy_lv, "pollution_sources": SOURCES, "pollution_scale_unit_per_m": SCALE5,
       "fire_station": STATION, "fire_unit_per_km": KM6, "fire_house_levels": fire_house}
with open(D + "/numbers-b3.js", "w", encoding="utf-8") as f:
    f.write("/* generated by calc_b3.py - MOCK ASSUMED values, traffic-light paint exception */\nwindow.NUM_B3=" + json.dumps(num, ensure_ascii=False) + ";\n")

def area_cover(rects, W, top):
    g = 8; cells = set()
    for x, y, w, h in rects:
        for gx in range(max(0, x) // g, min(W, x + w) // g):
            for gy in range(max(0, y) // g, min(top, y + h) // g): cells.add((gx, gy))
    return round(100.0 * len(cells) * g * g / (W * top), 1)

sizes = {}
for key, (ox, oy) in (("1920x1080", (0, 0)), ("1280x820", tuple(R["crop_1280"]))):
    W, H = map(int, key.split("x")); top = R["dock_top_1920"] if W == 1920 else R["dock_top_1280"]
    n = len(VIEWS); drawer_top = H - 330
    bw, bh, bg_, bp = 152, 40, 2, 8          # identical to calc_layout_b2.py
    barh = n * bh + (n - 1) * bg_ + 2 * bp
    avail_top, avail_bottom = 8, drawer_top - 12
    bar = [W - 16 - bw, max(avail_top, (avail_top + avail_bottom - barh) // 2), bw, barh]
    btns = [[bp, bp + i * (bh + bg_), bw - 2 * bp, bh] for i in range(n)]
    legh = 12 + 36 + 4 * 48 + 12
    legends, paint, cover = {}, {}, {}
    for sc, S in SCENES.items():
        ti = [v[0] for v in VIEWS].index(S["view"])
        legy = min(bar[1] + btns[ti][1], avail_bottom - legh)
        legends[sc] = [bar[0] - 12 - 236, legy, 236, legh]
        assert legy + legh <= drawer_top - 12
        cover[sc + "B3"] = area_cover([bar, legends[sc]], W, top)
    def put(lst, poly, lv):
        c = clip(poly, W, top)
        if c: lst.append({"pts": c, "lv": lv})
    p4 = []
    for h, lv in zip(houses, happy_lv): put(p4, rect_poly(h["lot"], ox, oy), lv)
    p5 = []
    for r in runs5: put(p5, rect_poly(r, ox, oy), r["lv"])
    p6 = []
    for r in runs6: put(p6, rect_poly(r, ox, oy), r["lv"])
    for h, lv in zip(houses, fire_house):
        if lv == 3: put(p6, rect_poly(h["lot"], ox, oy), 3)
    station = clip(rect_poly(STATION, ox, oy), W, top)
    sx, sy = to_xy(SU, SV, ox, oy)
    paint = {"4": p4, "5": p5, "6": p6}
    sizes[key] = {"W": W, "H": H, "dock_top": top, "bg": "bg-b3-%d.png" % W, "obj": "obj-b3-%d.png" % W,
                  "row": None, "B3": {"bar": bar, "btns": btns, "legends": legends, "tag": "bl"},
                  "paint": paint, "station": {"pts": station, "c": [sx, sy]}, "cover": cover}
    print(key, "bar", bar, "legends", legends, "polys", {k: len(v) for k, v in paint.items()}, "cover", cover)
with open(D + "/layout-b3.js", "w", encoding="utf-8") as f:
    f.write("/* generated by calc_b3.py */\nwindow.LAYOUT_B3=" + json.dumps({"sizes": sizes}, ensure_ascii=False) + ";\n")
print("ok")
