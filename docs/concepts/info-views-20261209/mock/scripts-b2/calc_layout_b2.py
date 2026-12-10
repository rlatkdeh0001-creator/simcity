"""B2 layout: only option B (right vertical bar), fixed so it never overlaps the road
BottomDrawer (bottom_ui.gd 1258-1263, x16..W-16, y H-330..H-210) at 1280x820, where the
drawer widens to W-32 and the old bar (y26..598) crossed into y490..610.
Fix chosen: shrink the bar's button height 52->40 (still >= the 40px button rule) and
tighten the gap 4->2, then vertically centre the whole bar inside [8, drawer_top-12]
instead of inside the full dock_top window. This makes "bar_bottom <= drawer_top-12"
true by construction (asserted below) at both window sizes, so the bar is also raised a
bit at 1920 even though it had no real collision there (kept both sizes on one formula
instead of a size-specific special case).
Reuses mock/roads.json + mock/numbers-b2.js (traffic-light levels, no dash marks).
"""
import json, os
from PIL import Image
D = r"D:/project/simcity/docs/concepts/info-views-20261209/mock"
R = json.load(open(os.path.join(D, "roads.json"), encoding="utf-8"))
NUM = json.loads(open(os.path.join(D, "numbers-b2.js"), encoding="utf-8").read().split("window.NUM_B2=", 1)[1].rstrip().rstrip(";"))

def road_pieces(ox, oy):
    out = []
    for fam, other in (("down", "up"), ("up", "down")):
        lines, cross = R["roads"][fam]["lines"], R["roads"][other]["lines"]
        for li, L in enumerate(lines):
            lo, hi = L["lo"], L["hi"]
            if fam == "down":
                end0, end1 = L["x0"] + L["c"], L["x1"] + L["c"]
            else:
                end0, end1 = L["c"] - L["x1"], L["c"] - L["x0"]
            cuts = [end0]
            for C in cross: cuts += [C["lo"], C["hi"] + 1]
            cuts.append(end1)
            for p in range(4):
                a, b = cuts[2 * p], cuts[2 * p + 1]
                def P(own, oth):
                    cd, cu = (own, oth) if fam == "down" else (oth, own)
                    return [round(cu - cd - ox, 1), round((cu + cd) / 2 - oy, 1)]
                poly = [P(lo, a), P(lo, b), P(hi + 1, b), P(hi + 1, a)]
                mid = (lo + hi + 1) / 2
                out.append({"fam": fam, "line": li, "piece": p, "pts": poly, "mid": [P(mid, a + 6), P(mid, b - 6)]})
    return out

def hud_boxes(img, dock_top, W):
    im = Image.open(os.path.join(D, img)).convert("RGB")
    y = dock_top + 40
    xs = [x for x in range(W) if im.getpixel((x, y)) != (16, 38, 51) and abs(im.getpixel((x, y))[0] - 56) > 4]
    groups, st, pv = [], xs[0], xs[0]
    for x in xs[1:]:
        if x - pv > 12: groups.append((st, pv)); st = x
        pv = x
    groups.append((st, pv))
    groups = [g for g in groups if g[1] - g[0] > 30]
    col = [yy for yy in range(dock_top + 2, dock_top + 96) if im.getpixel((groups[0][0] + 20, yy)) != (16, 38, 51)]
    return [groups[0][0], col[0], groups[0][1] + 1, col[-1] + 1], [groups[-1][0], col[0], groups[-1][1] + 1, col[-1] + 1]

def area_cover(rects, W, top):
    g = 8; cells = set()
    for x, y, w, h in rects:
        for gx in range(max(0, x) // g, min(W, x + w) // g):
            for gy in range(max(0, y) // g, min(top, y + h) // g): cells.add((gx, gy))
    return round(100.0 * len(cells) * g * g / (W * top), 1)

sizes = {}
for key, img, (ox, oy) in (("1920x1080", "bg-1920.png", (0, 0)), ("1280x820", "bg-1280.png", tuple(R["crop_1280"]))):
    W, H = map(int, key.split("x")); top = R["dock_top_1920"] if W == 1920 else R["dock_top_1280"]
    row, dozer = hud_boxes(img, top, W)
    views = NUM["views"]; n = len(views)
    drawer_top = H - 330  # bottom_ui.gd 1258-1263, same box for every window size
    bw, bh, bg_, bp = 152, 40, 2, 8
    barh = n * bh + (n - 1) * bg_ + 2 * bp
    avail_top, avail_bottom = 8, drawer_top - 12
    bar_y = max(avail_top, (avail_top + avail_bottom - barh) // 2)
    bar = [W - 16 - bw, bar_y, bw, barh]
    assert bar[1] + bar[3] <= drawer_top - 12, (key, bar, drawer_top)
    bbtn = [[bp, bp + i * (bh + bg_), bw - 2 * bp, bh] for i in range(n)]
    ti = [v["key"] for v in views].index(NUM["selected_view"])
    legh = 12 + 36 + 4 * 48 + 12
    legy = min(bar[1] + bbtn[ti][1], avail_bottom - legh)
    legendB = [bar[0] - 12 - 236, legy, 236, legh]
    assert legendB[1] + legendB[3] <= drawer_top - 12, (key, legendB, drawer_top)
    al_w, al_h, al_g = 360, 56, 8; na = len(NUM["alerts"])
    alertsB = [16, 16, al_w, na * al_h + (na - 1) * al_g]
    S = {"W": W, "H": H, "dock_top": top, "bg": img, "roads": road_pieces(ox, oy), "row": row, "dozer": dozer,
         "roadDrawer": [16, drawer_top, W - 32, 120],
         "B2": {"bar": bar, "btns": bbtn, "legend": legendB, "alerts": alertsB, "tag": "bl"}}
    S["marker"] = [854 - ox, 300 - oy]
    S["cover"] = {"1B2": area_cover([bar], W, top), "2B2": area_cover([bar, legendB], W, top),
                  "3B2": area_cover([bar, alertsB], W, top)}
    sizes[key] = S
    print(key, "dock", top, "drawer_top", drawer_top, "bar", bar, "bar_bottom<=drawer_top-12",
          bar[1] + bar[3] <= drawer_top - 12, "legendB", legendB, "cover", S["cover"])
with open(os.path.join(D, "layout-b2.js"), "w", encoding="utf-8") as f:
    f.write("/* generated by calc_layout_b2.py */\nwindow.LAYOUT_B2=" + json.dumps({"sizes": sizes}, ensure_ascii=False) + ";\n")
print("ok")
