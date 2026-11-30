"""Layout numbers for road-menu-e4 mockups. Writes mock/layout.js (read by mockups.html) and prints a check table.
Sources (read-only):
- drawer: bottom_ui.gd 1197-1205  nominal_width=max(410,240+145*(item_count-2)), item_count=cards+5, width=min(nominal,1920-32), tray_height=120
- measured on artifacts/e4a-one-way-20261127/e4a-one-way-draw-1920.png: drawer x16..1904 y751..871, strip x100, card 96x84 at y760,
  one-way card 101 wide, step +8, height controls x1490..1766 (276x84), grid x1774..1834 y761..861, bottom bar y885..1080
- road_modes (line tool box): bottom_ui.gd 1214-1216 margin 344 -> y 680..736, x 16..172
"""
import json, os
OUT = r"D:/project/simcity/docs/concepts/road-menu-e4-20261127/mock/layout.js"
VW, VH = 1920, 1080
SEP = 8; LOCAL_W = 96; WIDE_W = 101; CARD_H = 84; BAR_H = 14
DIV = 2  # divider control width (A, C), plus one extra SEP
cards = {"two": [("local-%d" % n, "%d차선" % n, LOCAL_W) for n in range(2, 9)],
         "one": [("one-way-%d" % n, "편도 %d차로" % n, WIDE_W) for n in range(1, 5)],
         "mid": [("center-%d" % n, "중앙 %d차선" % n, WIDE_W) for n in (4, 6, 8)]}
total_cards = sum(len(v) for v in cards.values())
assert total_cards == 14
item_count = total_cards + 5
drawer_w = min(max(410, 240 + 145 * (item_count - 2)), VW - 32)
assert drawer_w == 1888
DX0 = (VW - drawer_w) // 2; DX1 = DX0 + drawer_w           # 16..1904
D_BOTTOM = 871; BASE_H = 120; BASE_TOP = D_BOTTOM - BASE_H  # 751
STRIP_X = 100; HEIGHTS_X = 1490; HEIGHTS_W = 276; GRID_X = 1774; GRID_W = 60; COLL_X = 1842; COLL_W = 52
strip_w = HEIGHTS_X - SEP - STRIP_X                          # visible strip width
LINE_BOX_H = 56; LINE_GAP = BASE_TOP - 736                    # 15 px gap between line box bottom and drawer top today
def row_w(items, dividers=0):
    return sum(w for _, _, w in items) + SEP * (len(items) - 1) + dividers * (DIV + SEP)
base_area = drawer_w * BASE_H + 0
L = {"vw": VW, "vh": VH, "sep": SEP, "drawer": [DX0, DX1], "strip_x": STRIP_X, "strip_w": strip_w,
     "heights_x": HEIGHTS_X, "heights_w": HEIGHTS_W, "grid_x": GRID_X, "grid_w": GRID_W, "coll_x": COLL_X, "coll_w": COLL_W,
     "bar_h": BAR_H, "bottom_bar_top": 885, "cards": cards, "v": {}}
# A: one row, scroll, dividers between kinds
a_content = row_w(cards["two"] + cards["one"] + cards["mid"], dividers=2)
a_over = a_content - strip_w
a_top = BASE_TOP
L["v"]["A"] = {"top": a_top, "h": D_BOTTOM - a_top, "card_h": CARD_H, "content": a_content, "overflow": a_over,
               "grabber": round(strip_w * strip_w / a_content), "line_bottom": a_top - LINE_GAP, "tabs": None}
# B: kind tabs above the drawer's left corner (same placement rule as transport_tabs, bottom_ui.gd 1206-1211)
TAB_W = 112; TAB_H = 44; TAB_SEP = 4
tabs_w = 3 * TAB_W + 2 * TAB_SEP
b_content = max(row_w(cards[k]) for k in cards)
b_top = BASE_TOP
L["v"]["B"] = {"top": b_top, "h": D_BOTTOM - b_top, "card_h": CARD_H, "content": b_content, "overflow": b_content - strip_w,
               "tabs": {"x": DX0, "y": b_top - TAB_H, "w": TAB_W, "h": TAB_H, "sep": TAB_SEP, "names": ["양방향", "편도", "중앙"]},
               "line_bottom": b_top - TAB_H - LINE_GAP}
# C: two rows of short cards inside the drawer, no scroll
C_CARD_H = 64; ROW_GAP = 8; PAD_T = 9; PAD_B = 10
c_grid_h = 2 * C_CARD_H + ROW_GAP
c_top = D_BOTTOM - (PAD_T + c_grid_h + PAD_B)
c_row2 = row_w(cards["one"] + cards["mid"], dividers=1)
c_content = max(row_w(cards["two"]), c_row2)
L["v"]["C"] = {"top": c_top, "h": D_BOTTOM - c_top, "card_h": C_CARD_H, "row_gap": ROW_GAP, "content": c_content,
               "overflow": c_content - strip_w, "line_bottom": c_top - LINE_GAP, "tabs": None}
print("drawer x %d..%d w %d, base top %d h %d, strip visible w %d" % (DX0, DX1, drawer_w, BASE_TOP, BASE_H, strip_w))
for k, v in L["v"].items():
    extra = drawer_w * (v["h"] - BASE_H) + (v["tabs"]["w"] * 0 + tabs_w * TAB_H if v["tabs"] else 0)
    v["extra_px2"] = extra; v["extra_pct"] = round(100 * extra / (VW * VH), 2)
    v["dh"] = v["h"] - BASE_H
    v["line_margin"] = VH - v["line_bottom"]
    v["line_top"] = v["line_bottom"] - LINE_BOX_H
    hidden = max(0, v["overflow"])
    print(k, "top", v["top"], "h", v["h"], "dh %+d" % v["dh"], "content", v["content"], "overflow", v["overflow"],
          "extra map px2", extra, "(%.2f%% of screen)" % v["extra_pct"], "line box y %d..%d margin %d" % (v["line_top"], v["line_bottom"], v["line_margin"]))
# A: which cards are fully visible at scroll 0 and at scroll end
x = 0; seq = []
for i, k in enumerate(["two", "one", "mid"]):
    if i: x += DIV + SEP
    for c in cards[k]:
        seq.append((c[1], x, x + c[2])); x += c[2] + SEP
vis0 = [n for n, a, b in seq if b <= strip_w]
visE = [n for n, a, b in seq if a >= a_over]
print("A full at scroll 0:", len(vis0), "last", vis0[-1], "| full at end:", len(visE), "first", visE[0])
L["v"]["A"]["full_at_0"] = len(vis0); L["v"]["A"]["full_at_end"] = len(visE)
# current (E4a, 11 cards) for comparison
cur = row_w(cards["two"] + cards["one"])
print("E4a now: content", cur, "fits" if cur <= strip_w else "overflows", strip_w - cur)
print("base drawer area", drawer_w * BASE_H, "px2 = %.2f%% of screen" % (100 * drawer_w * BASE_H / (VW * VH)))
with open(OUT, "w", encoding="utf-8") as f:
    f.write("window.LAYOUT=" + json.dumps(L, ensure_ascii=False) + ";\n")
print("wrote", OUT)
