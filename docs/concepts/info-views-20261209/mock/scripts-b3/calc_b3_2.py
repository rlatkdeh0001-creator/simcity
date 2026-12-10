"""B3-2 (user decision 2026-12-10) on top of calc_b3_fix.py (same outputs: mock/numbers-b3.js, mock/layout-b3.js).
  s5  pollution  - ONLY polluted ground is painted (yellow/orange/red, no green, clean ground left as captured)
  s6  fire range - the ROADS themselves are painted as opaque asphalt-width bands (like the B2 traffic view),
                   coloured by road-network distance from the station and cut at the 150/300/450-unit thresholds;
                   crossings take their node's level; every house lot takes its attach point's level; empty land unpainted.
  s4 / s5b       - unchanged (their PNGs are not recaptured).
Below: the docstring of calc_b3_fix.py.
Scenes (B2 frame = right vertical bar, unchanged formula from calc_layout_b2.py):
  s4  happiness  - paint each house LOT (lots measured from the capture in prep_b3.py / geo-b3.json)  [unchanged]
  s5  pollution  - paint the whole LAND green, pollution zones as smooth 2:1 ellipses on top
  s5b pollution  - same zones, but only the road area + one block outside it is painted (rest = captured ground)
  s6  fire range - road-network distance bands painted as strips along the roads; houses outside the range red
Screen <-> road coordinates: u = y - x/2, v = y + x/2 (x = v - u, y = (u+v)/2).  main.gd:72 tile = (14,7) and the
projection origin + ((p.x-p.y)*14, (p.x+p.y)*7)*zoom give u = 14*zoom*p.y, v = 14*zoom*p.x, so (u,v) is a uniform
scale of the world grid: a world circle is a circle in (u,v) = 2:1 ellipse on screen.
  - Pollution: Euclidean world distance (HappinessCore.World.cs:188 b.Position.DistanceTo) -> circles in (u,v),
    96-gon each, combined by convex intersection + painter's order (higher level drawn later).
  - Fire: road-network shortest path (HappinessCore.World.cs:117-136 Dijkstra over the road graph, buildings attach
    to the nearest point of their road :106-116) -> per road the in-range interval, painted as a strip of half a
    block on both sides.  All strip edges are parallel to the roads.
All values are MOCK ASSUMPTIONS (not a simulation).  Level rules follow the code's value ranges:
  happiness 0..100 (HappinessCore.cs:35), pollution 0..-15 (HappinessCore.World.cs:183-194), DistanceScore (:137).
Paint is opaque; the object layer (obj-b3-*.png, binary alpha) is drawn above it so roads/houses stay visible.
"""
import json, math, heapq
D = r"D:/project/simcity/docs/concepts/info-views-20261209/mock"
R = json.load(open(D + "/roads.json", encoding="utf-8"))
G = json.load(open(D + "/geo-b3.json", encoding="utf-8"))
COL = ["#2e9e4f", "#f2c230", "#f08a24", "#d63a2f"]
VIEWS = [("happiness", "행복", "smile"), ("police", "경찰", "police"), ("fire", "소방", "fire"),
         ("health", "의료", "health"), ("education", "교육", "education"), ("traffic", "교통", "transport"),
         ("garbage", "쓰레기", None), ("pollution", "오염", None), ("power", "전기", "power"), ("water", "수도", "water")]
SCENES = {
    "4": {"view": "happiness", "title": "행복도", "labels": ["높음", "보통", "낮음", "매우 낮음"], "lv": [0, 1, 2, 3]},
    "5": {"view": "pollution", "title": "오염", "labels": ["약함", "보통", "심함"], "lv": [1, 2, 3]},
    "5b": {"view": "pollution", "title": "오염", "labels": ["없음", "약함", "강함", "심함"], "lv": [0, 1, 2, 3]},
    "6": {"view": "fire", "title": "소방 범위", "labels": ["충분", "보통", "부족", "없음"], "lv": [0, 1, 2, 3]},
}
# ---- road graph from the capture (roads.json): down lines u=c, up lines v=c ----
DOWN = [(l["c"], l["x0"] + l["c"], l["x1"] + l["c"]) for l in R["roads"]["down"]["lines"]]   # (u, v_from, v_to)
UP = [(l["c"], l["c"] - l["x1"], l["c"] - l["x0"]) for l in R["roads"]["up"]["lines"]]       # (v, u_from, u_to)
BLOCK = DOWN[1][0] - DOWN[0][0]                                                               # 252 units
# ---- s4 (unchanged) ----
HAPPY = [82, 76, 71, 64, 58, 88, 73, 45, 91, 67, 52, 38, 79, 70, 61, 26, 55, 74, 33, 85, 48, 69, 22, 77]
assert len(HAPPY) == len(G["houses"]) == 24
def lv_happy(h): return 0 if h >= 70 else 1 if h >= 50 else 2 if h >= 30 else 3
# ---- s5: assumed sources; one light source moved out from under the legend (was u-200 v1300) ----
SCALE5 = 0.5
SOURCES = [{"kind": "heavy", "u": 300, "v": 900, "note": "화력 발전소 가정"},
           {"kind": "light", "u": 55, "v": 1015, "note": "공장 1곳 가정"},
           {"kind": "light", "u": 230, "v": 520, "note": "공장 1곳 가정"}]
ZONES = {"heavy": [(600, 8), (300, 15)], "light": [(200, 5), (100, 10)]}   # (radius m, value) outer, inner
def lv_poll(p): return 0 if p <= 0 else 1 if p <= 5 else 2 if p <= 10 else 3
def circle(u, v, r, n=96): return [(u + r * math.cos(2 * math.pi * k / n), v + r * math.sin(2 * math.pi * k / n)) for k in range(n)]
def rect_uv(u0, u1, v0, v1): return [(u0, v0), (u0, v1), (u1, v1), (u1, v0)]
def area(p): return sum(p[i - 1][0] * p[i][1] - p[i][0] * p[i - 1][1] for i in range(len(p))) / 2
def clip_convex(subj, clipper):
    """Sutherland-Hodgman: subject polygon clipped by a CONVEX clipper (any orientation)."""
    if area(clipper) < 0: clipper = clipper[::-1]
    out = list(subj)
    for i in range(len(clipper)):
        a, b = clipper[i - 1], clipper[i]
        side = lambda p: (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0])
        def inter(p, q):
            sp, sq = side(p), side(q); t = sp / (sp - sq)
            return (p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t)
        inp, out = out, []
        for j in range(len(inp)):
            p, q = inp[j - 1], inp[j]
            if side(q) >= 0:
                if side(p) < 0: out.append(inter(p, q))
                out.append(q)
            elif side(p) >= 0: out.append(inter(p, q))
        if len(out) < 3: return None
    return out
def pollution_polys(region, ground=True):
    """region (convex, uv) -> [(poly_uv, lv)] in painter's order: region green (only if ground), then each zone combination."""
    combos = [[]]
    for s in SOURCES:
        combos = [c + [(s, z)] for c in combos for z in [None] + ZONES[s["kind"]]]
    items = []
    for c in combos:
        val = min(15, sum(z[1] for s, z in c if z)); lv = lv_poll(val)
        if lv == 0: continue
        poly = region
        for s, z in c:
            if z and poly: poly = clip_convex(poly, circle(s["u"], s["v"], z[0] * SCALE5))
        if poly and abs(area(poly)) > 1: items.append((lv, len([1 for _, z in c if z]), poly))
    items.sort(key=lambda t: (t[0], t[1]))
    return ([(region, 0)] if ground else []) + [(p, lv) for lv, _, p in items]
LAND = G["land"]
LAND_UV = rect_uv(LAND["u0"], LAND["u1"], LAND["v0"], LAND["v1"])
ROADS_UV = (min(u for u, _, _ in DOWN) - BLOCK, max(u for u, _, _ in DOWN) + BLOCK,
            min(v for v, _, _ in UP) - BLOCK, max(v for v, _, _ in UP) + BLOCK)
S5B_UV = clip_convex(rect_uv(*ROADS_UV), LAND_UV)
# ---- s6: road-network distance from the station's road anchor ----
KM6 = 75.0
STATION = {"u0": -44, "u1": -6, "v0": 820, "v1": 866}   # moved next to the houses (was v976-1024: 0 houses green)
SU, SV = (STATION["u0"] + STATION["u1"]) / 2, (STATION["v0"] + STATION["v1"]) / 2
def nearest_down(u): return min(range(len(DOWN)), key=lambda i: abs(DOWN[i][0] - u))
ANCHOR = (DOWN[nearest_down(SU)][0], SV)                     # :106-116 attach = projection onto own road
roads = []   # {"axis": "d"/"u", "c": const, "pts": positions along the road}
for u, v0, v1 in DOWN: roads.append({"axis": "d", "c": u, "pts": {v0, v1} | {v for v, _, _ in UP}})
for v, u0, u1 in UP: roads.append({"axis": "u", "c": v, "pts": {u0, u1} | {u for u, _, _ in DOWN}})
roads[nearest_down(SU)]["pts"].add(ANCHOR[1])
def node_uv(r, s): return (r["c"], s) if r["axis"] == "d" else (s, r["c"])
key = lambda p: (round(p[0], 3), round(p[1], 3))
adj = {}
for r in roads:
    r["pts"] = sorted(r["pts"])
    for a, b in zip(r["pts"], r["pts"][1:]):
        A, B = key(node_uv(r, a)), key(node_uv(r, b))
        adj.setdefault(A, []).append((B, b - a)); adj.setdefault(B, []).append((A, b - a))
dist = {key(ANCHOR): 0.0}; pq = [(0.0, key(ANCHOR))]
while pq:
    d, n = heapq.heappop(pq)
    if d > dist[n]: continue
    for m, w in adj[n]:
        if d + w < dist.get(m, 1e18): dist[m] = d + w; heapq.heappush(pq, (d + w, m))
def road_dist(r, s):
    best = 1e18
    for a, b in zip(r["pts"], r["pts"][1:]):
        if a - 1e-6 <= s <= b + 1e-6:
            best = min(best, dist.get(key(node_uv(r, a)), 1e18) + s - a, dist.get(key(node_uv(r, b)), 1e18) + b - s)
    return best
def fire_score(d):
    km = d / KM6
    return 0 if km > 6.00001 else max(5, 11 - max(1, math.ceil(km - 1e-5)))   # HappinessCore.World.cs:137
def lv_fire(s): return 0 if s >= 9 else 1 if s >= 7 else 2 if s >= 5 else 3
LEVEL_T = [2 * KM6, 4 * KM6, 6 * KM6]   # 150/300/450 units: DistanceScore 9-10 / 7-8 / 5-6 / 0 (:137)
def lv_dist(d): return lv_fire(fire_score(d))
RL = R["roads"]["down"]["lines"] + R["roads"]["up"]["lines"]   # same order as roads[] (down first, then up)
def road_levels(r):
    """[[s0, s1, lv]] along the whole road; each graph edge is cut where the network distance crosses a threshold."""
    out = []
    for a, b in zip(r["pts"], r["pts"][1:]):
        da, db = dist.get(key(node_uv(r, a)), 1e18), dist.get(key(node_uv(r, b)), 1e18)
        cuts = {a, b}
        for T in LEVEL_T:
            for s in (a + T - da, b - (T - db)):
                if a + 1e-6 < s < b - 1e-6: cuts.add(s)
        cuts = sorted(cuts)
        for s0, s1 in zip(cuts, cuts[1:]):
            m = (s0 + s1) / 2; lv = lv_dist(min(da + m - a, db + b - m))
            if out and out[-1][2] == lv and abs(out[-1][1] - s0) < 1e-6: out[-1][1] = s1
            else: out.append([s0, s1, lv])
    return out
OV = 0.75   # overlap between neighbouring pieces of one road so the AA edges leave no asphalt seam
p6_roads, road_len = [], [0.0] * 4
for i, r in enumerate(roads):
    L = RL[i]; lo, hi = L["lo"], L["hi"] + 1          # asphalt band across the road (B2 calc_layout.py road_pieces)
    iv = road_levels(r); r["levels"] = iv
    for k, (s0, s1, lv) in enumerate(iv):
        road_len[lv] += s1 - s0
        a = s0 - (OV if k > 0 else 0); b = s1 + (OV if k < len(iv) - 1 else 0)
        p6_roads.append((rect_uv(lo, hi, a, b) if r["axis"] == "d" else rect_uv(a, b, lo, hi), lv))
p6_cross = []   # crossing boxes drawn last, in their node's level
for i, (u, _, _) in enumerate(DOWN):
    for j, (v, _, _) in enumerate(UP):
        Ld, Lu = RL[i], RL[len(DOWN) + j]
        p6_cross.append((rect_uv(Ld["lo"], Ld["hi"] + 1, Lu["lo"], Lu["hi"] + 1), lv_dist(dist[key((u, v))])))
houses = G["houses"]
def house_attach(h):
    """:106-116 a building attaches to the nearest point of its OWN road (geo-b3.json fam/line)."""
    uc, vc = (h["foot"][0] + h["foot"][1]) / 2, (h["foot"][2] + h["foot"][3]) / 2
    r, s = (roads[h["line"]], vc) if h["fam"] == "down" else (roads[len(DOWN) + h["line"]], uc)
    return r, min(max(s, r["pts"][0]), r["pts"][-1])
def house_dist(h):
    r, s = house_attach(h); return road_dist(r, s)
fire_house = [lv_fire(fire_score(house_dist(h))) for h in houses]
happy_lv = [lv_happy(x) for x in HAPPY]
def count(ls): return [ls.count(i) for i in range(4)]
print("road nodes", len(adj), "anchor", ANCHOR, "S5B_UV", S5B_UV)
print("node dist", sorted(round(v) for v in dist.values()))
print("s4", count(happy_lv), "s6 houses", count(fire_house), "house km", [round(house_dist(h) / KM6, 1) for h in houses])
print("s6 road length per level (units)", [round(x) for x in road_len], "crossing levels", [lv for _, lv in p6_cross])
for i, r in enumerate(roads): print(" road", i, r["axis"], r["c"], [(round(a), round(b), lv) for a, b, lv in r["levels"]])
assert all(x > 0 for x in road_len), "not all four levels on the roads"

num = {"views": [{"key": k, "label": l, "icon": i} for k, l, i in VIEWS], "colors": COL, "scenes": SCENES,
       "happiness": HAPPY, "happiness_levels": happy_lv, "pollution_sources": SOURCES, "pollution_scale_unit_per_m": SCALE5,
       "pollution_distance": "euclidean (HappinessCore.World.cs:188)", "pollution_paint": "polluted ground only (lv 1-3), clean ground unpainted",
       "fire_station": STATION, "fire_anchor_uv": ANCHOR,
       "fire_unit_per_km": KM6, "fire_distance": "road network (HappinessCore.World.cs:117-136)", "fire_house_levels": fire_house,
       "fire_level_cuts_units": LEVEL_T, "fire_road_levels": [{"axis": r["axis"], "c": r["c"], "levels": [[round(a, 1), round(b, 1), lv] for a, b, lv in r["levels"]]} for r in roads],
       "fire_road_length_per_level": [round(x, 1) for x in road_len]}
with open(D + "/numbers-b3.js", "w", encoding="utf-8") as f:
    f.write("/* generated by calc_b3_2.py - MOCK ASSUMED values, traffic-light paint exception */\nwindow.NUM_B3=" + json.dumps(num, ensure_ascii=False) + ";\n")

def to_xy(u, v, ox, oy): return [v - u - ox, (u + v) / 2 - oy]
def area_cover(rects, W, top):
    g = 8; cells = set()
    for x, y, w, h in rects:
        for gx in range(max(0, x) // g, min(W, x + w) // g):
            for gy in range(max(0, y) // g, min(top, y + h) // g): cells.add((gx, gy))
    return round(100.0 * len(cells) * g * g / (W * top), 1)
sizes = {}
for skey, (ox, oy) in (("1920x1080", (0, 0)), ("1280x820", tuple(R["crop_1280"]))):
    W, H = map(int, skey.split("x")); top = R["dock_top_1920"] if W == 1920 else R["dock_top_1280"]
    screen = [(0, 0), (W, 0), (W, top), (0, top)]
    n = len(VIEWS); drawer_top = H - 330
    bw, bh, bg_, bp = 152, 40, 2, 8          # identical to calc_layout_b2.py
    barh = n * bh + (n - 1) * bg_ + 2 * bp
    avail_top, avail_bottom = 8, drawer_top - 12
    bar = [W - 16 - bw, max(avail_top, (avail_top + avail_bottom - barh) // 2), bw, barh]
    btns = [[bp, bp + i * (bh + bg_), bw - 2 * bp, bh] for i in range(n)]
    legends, cover = {}, {}
    for sc, S in SCENES.items():
        legh = 12 + 36 + len(S["labels"]) * 48 + 12
        ti = [v[0] for v in VIEWS].index(S["view"])
        legy = min(bar[1] + btns[ti][1], avail_bottom - legh)
        legends[sc] = [bar[0] - 12 - 236, legy, 236, legh]
        assert legy + legh <= drawer_top - 12
        cover[sc + "B3"] = area_cover([bar, legends[sc]], W, top)
    def scr(poly_uv): return clip_convex([tuple(to_xy(u, v, ox, oy)) for u, v in poly_uv], screen)
    def put(lst, poly_uv, lv):
        c = scr(poly_uv)
        if c: lst.append({"pts": [[round(x, 1), round(y, 1)] for x, y in c], "lv": lv})
    def lot(r): return rect_uv(r["u0"], r["u1"], r["v0"], r["v1"])
    p4 = []
    for h, lv in zip(houses, happy_lv): put(p4, lot(h["lot"]), lv)
    p5 = []
    for poly, lv in pollution_polys(LAND_UV, ground=False): put(p5, poly, lv)
    p5b = []
    for poly, lv in pollution_polys(S5B_UV): put(p5b, poly, lv)
    p6 = []   # painter's order: lots, road pieces, crossings (the houses-only cut-out obj-b3f lies above all of it)
    for h, lv in zip(houses, fire_house): put(p6, lot(h["lot"]), lv)
    for poly, lv in p6_roads + p6_cross: put(p6, poly, lv)
    st = scr(lot(STATION))
    sx, sy = [round(t, 1) for t in to_xy(SU, SV, ox, oy)]
    paint = {"4": p4, "5": p5, "5b": p5b, "6": p6}
    assert all(p["lv"] > 0 for p in p5), "s5 must not paint green"
    objs = {"4": "obj-b3-%d.png" % W, "5": "obj-b3v2-%d.png" % W, "5b": "obj-b3-%d.png" % W, "6": "obj-b3f-%d.png" % W}
    sizes[skey] = {"W": W, "H": H, "dock_top": top, "bg": "bg-b3-%d.png" % W, "obj": "obj-b3-%d.png" % W, "objs": objs,
                   "row": None, "B3": {"bar": bar, "btns": btns, "legends": legends, "tag": "bl"},
                   "paint": paint, "station": {"pts": [[round(x, 1), round(y, 1)] for x, y in st], "c": [sx, sy]}, "cover": cover}
    print(skey, "polys", {k: len(v) for k, v in paint.items()}, "s6 levels on screen", sorted(set(p["lv"] for p in p6)),
          "s5 levels", sorted(set(p["lv"] for p in p5)))
with open(D + "/layout-b3.js", "w", encoding="utf-8") as f:
    f.write("/* generated by calc_b3_2.py */\nwindow.LAYOUT_B3=" + json.dumps({"sizes": sizes}, ensure_ascii=False) + ";\n")
print("ok")
