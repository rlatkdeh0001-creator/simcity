"""Layout for the info-view mockups -> mock/layout.js (1920x1080 and the 1280x820 default window).
Reads mock/roads.json (prep_bg.py) and the two backgrounds. All HUD sizes are pixel sizes (stretch disabled,
project.godot 1280x820), so 1280 keeps the same boxes and only the free width/height shrinks.
Existing HUD boxes it must not cover (code refs):
- BottomDock: full width, top = H-196 (bottom_ui.gd:236-237) -> 884 / 624, measured from the captures too.
- BottomDrawer: centre bottom, y H-330..H-210 (bottom_ui.gd:309-311, layout_bottom_hud 1258-1263).
- Transport/RoadKind tabs sit on the drawer's top-left (bottom_ui.gd:1264-1267).
- RoadModePalette: x16..172, bottom H-206 or H-344 (bottom_ui.gd:1271-1273).
- info label: bottom-right, 450 wide, above dock (bottom_ui.gd:1241-1244).
- labor_panel: x W-490, y 20 (main.gd:131); PowerPanel/WaterPanel: x W-340, y18, 320 x H-36 (power_overlay.gd:104-106).
"""
import json, os
from PIL import Image
D = r"D:/project/simcity/docs/concepts/info-views-20261209/mock"
R = json.load(open(os.path.join(D, "roads.json"), encoding="utf-8"))
NUM = json.loads(open(os.path.join(D, "numbers.js"), encoding="utf-8").read().split("window.NUM=", 1)[1].rstrip().rstrip(";"))

def road_pieces(ox, oy):
    """Opaque strip polygons that cover exactly the asphalt band of each road piece (between crossing boxes)."""
    out = []
    for fam, other in (("down", "up"), ("up", "down")):
        lines, cross = R["roads"][fam]["lines"], R["roads"][other]["lines"]
        for li, L in enumerate(lines):
            lo, hi = L["lo"], L["hi"]
            # coordinate along the road = the other family's c value
            if fam == "down":
                end0, end1 = L["x0"] + L["c"], L["x1"] + L["c"]          # cu at the stub ends
            else:
                end0, end1 = L["c"] - L["x1"], L["c"] - L["x0"]          # cd at the stub ends (x reversed)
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
    """Category button row and bulldozer box measured on the capture (nav row is the dock's first 96px)."""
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

def text_w(s, px):  # Malgun Gothic: Hangul ~1.0em, digits ~0.55em
    return round(sum(px if ord(ch) > 0x3000 else px * 0.58 for ch in s))

sizes = {}
for key, img, (ox, oy) in (("1920x1080", "bg-1920.png", (0, 0)), ("1280x820", "bg-1280.png", tuple(R["crop_1280"]))):
    W, H = map(int, key.split("x")); top = R["dock_top_1920"] if W == 1920 else R["dock_top_1280"]
    row, dozer = hud_boxes(img, top, W)
    S = {"W": W, "H": H, "dock_top": top, "bg": img, "roads": road_pieces(ox, oy), "row": row, "dozer": dozer}
    views = NUM["views"]; n = len(views)
    # ---- A: bottom menu. '보기' joins the category row; its tray reuses BottomDrawer's box ----
    vb = [row[2] + 8, row[1], 64, row[3] - row[1]]
    cw, ch, gap, pad = 104, 84, 8, 16
    dw = n * cw + (n - 1) * gap + 2 * pad
    drawer = [(W - dw) // 2, H - 330, dw, 120]
    cards = [[pad + i * (cw + gap), 18, cw, ch] for i in range(n)]
    lw = 16 + text_w("교통 혼잡", 22) + 24 + 4 * (56 + 8 + 44 + 16) + 8
    legendA = [drawer[0], drawer[1] - 6 - 52, lw, 52]
    al_w, al_h, al_g = 360, 56, 8; na = len(NUM["alerts"])
    alertsA = [16, top - 14 - (na * al_h + (na - 1) * al_g), al_w, na * al_h + (na - 1) * al_g]
    S["A"] = {"vbtn": vb, "drawer": drawer, "cards": cards, "legend": legendA, "alerts": alertsA, "tag": "tr"}
    # ---- B: right vertical bar ----
    bw, bh, bg_, bp = 152, 52, 4, 8
    barh = n * bh + (n - 1) * bg_ + 2 * bp
    bar = [W - 16 - bw, (top - barh) // 2, bw, barh]
    bbtn = [[bp, bp + i * (bh + bg_), bw - 2 * bp, bh] for i in range(n)]
    ti = [v["key"] for v in views].index(NUM["selected_view"])
    legh = 12 + 36 + 4 * 48 + 12
    legy = min(bar[1] + bbtn[ti][1], top - 12 - legh)
    legendB = [bar[0] - 12 - 236, legy, 236, legh]
    alertsB = [16, 16, al_w, alertsA[3]]
    S["B"] = {"bar": bar, "btns": bbtn, "legend": legendB, "alerts": alertsB, "tag": "bl"}
    # ---- C: top strip ----
    widths = [12 + 24 + 8 + text_w(v["label"], 20) + 12 for v in views]
    sw = sum(widths) + (n - 1) * 4 + 16
    strip = [(W - sw) // 2, 0, sw, 64]
    cbtn, x = [], 8
    for w in widths: cbtn.append([x, 8, w, 48]); x += w + 4
    legendC = [(W - lw) // 2, 72, lw, 52]
    alertsC = [W - 16 - al_w, 136, al_w, alertsA[3]]
    S["C"] = {"strip": strip, "btns": cbtn, "legend": legendC, "alerts": alertsC, "tag": "bl"}
    # the house that the '화재 발생' alert jumps to (picked on the capture: brown house, top-left block)
    S["marker"] = [854 - ox, 300 - oy]
    S["cover"] = {
        "1A": area_cover([drawer], W, top), "2A": area_cover([drawer, legendA], W, top), "3A": area_cover([alertsA], W, top),
        "1B": area_cover([bar], W, top), "2B": area_cover([bar, legendB], W, top), "3B": area_cover([bar, alertsB], W, top),
        "1C": area_cover([strip], W, top), "2C": area_cover([strip, legendC], W, top), "3C": area_cover([strip, alertsC], W, top)}
    sizes[key] = S
    print(key, "dock", top, "row", row, "dozer", dozer, "A drawer", drawer, "legendA", legendA, "B bar", bar,
          "legendB", legendB, "C strip", strip, "cover", S["cover"])
    print("  fits: A drawer<=W-32", dw <= W - 32, "| A vbtn clear of dozer", vb[0] + vb[2] + 8 <= dozer[0],
          "| B bar inside map", bar[1] >= 8, "| C strip<=W-32", sw <= W - 32)
with open(os.path.join(D, "layout.js"), "w", encoding="utf-8") as f:
    f.write("/* generated by calc_layout.py */\nwindow.LAYOUT=" + json.dumps({"sizes": sizes}, ensure_ascii=False) + ";\n")
print("roads pieces", len(sizes["1920x1080"]["roads"]))
