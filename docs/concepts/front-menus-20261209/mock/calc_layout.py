"""Geometry for front-menus mockups -> mock/layout.js (mockups.html reads only these numbers).
Two window sizes: 1920x1080 (drawing size) and 1280x820 (project.godot 17-18 default window, stretch off ->
the UI keeps its pixel size, only the space around it changes). Rects are [x, y, w, h].
Fixed sizes: buttons >= 40 px (menu 56-64, list actions 48), text >= 18 px.
"""
import json
OUT = r"D:/project/simcity/docs/concepts/front-menus-20261209/mock/layout.js"
SIZES = [(1920, 1080), (1280, 820)]
N_SLOTS = 9; N_KEYS = 9
def lay(W, H):
    o = {}
    # ---------- s1 main menu ----------
    # A: left column panel, buttons stacked; continue is a tall button with thumbnail.
    btn_h, cont_h, gap = 60, 156, 12
    hs = [btn_h, cont_h, btn_h, btn_h, btn_h]
    y = 232; items = []
    for h in hs:
        items.append([60, y, 400, h]); y += h + gap
    o["1A"] = {"panel": [0, 0, 520, H], "logo": [60, 64, 400, 120], "items": items, "bottom": y - gap}
    # B: centred card: logo above, buttons left, last-save preview right.
    tot = 120 + 32 + 416; top = (H - tot) // 2
    cx = (W - 880) // 2
    o["1B"] = {"logo": [(W - 480) // 2, top, 480, 120], "card": [cx, top + 152, 880, 416],
               "items": [[cx + 24, top + 152 + 24 + i * 76, 320, 64] for i in range(5)],
               "prev": [cx + 368, top + 152 + 24, 488, 368]}
    # C: full-width bottom bar with horizontal buttons; logo top-left.
    ws = [180, 480, 180, 180, 140]; g = 16; tw = sum(ws) + g * (len(ws) - 1)
    x = (W - tw) // 2; items = []
    for w in ws:
        items.append([x, H - 152 + 24, w, 104]); x += w + g
    o["1C"] = {"logo": [48, 48, 400, 120], "bar": [0, H - 152, W, 152], "items": items, "row_w": tw}
    # ---------- s2 settings ----------
    pane_w = min(W - 520, 1040)
    o["2A"] = {"nav": [0, 0, 440, H], "cats": [[48, 128 + i * 68, 344, 56] for i in range(4)],
               "back": [48, H - 104, 344, 56], "pane": [480, 48, pane_w, H - 96]}
    o["2B"] = {"card": [(W - 1000) // 2, (H - 680) // 2, 1000, 680]}
    sh = 600; cw = (W - 48 - 48 - 3 * 16) // 4
    o["2C"] = {"sheet": [0, H - sh, W, sh], "cols": [[48 + i * (cw + 16), H - sh + 88, cw, sh - 88 - 24] for i in range(4)]}
    # ---------- s3 save / load ----------
    row_h, rgap = 112, 8; lst = [40, 172, 600, H - 172 - 136]
    o["3A"] = {"panel": [0, 0, 680, H], "list": lst, "row_h": row_h, "row_gap": rgap,
               "rows_visible": (lst[3] + rgap) // (row_h + rgap), "footer_y": H - 120}
    cw3, ch3 = 1200, 720; c3 = [(W - cw3) // 2, (H - ch3) // 2, cw3, ch3]
    l3 = [c3[0] + 24, c3[1] + 144, 560, ch3 - 144 - 24]
    o["3B"] = {"card": c3, "list": l3, "row_h": 80, "row_gap": 8, "rows_visible": (l3[3] + 8) // 88,
               "detail": [c3[0] + 608, c3[1] + 80, 568, 616], "modal": [(W - 520) // 2, (H - 220) // 2, 520, 220]}
    sh3 = 480; card_w, card_g = 296, 16; strip = [48, H - sh3 + 96, W - 96, 264]
    o["3C"] = {"sheet": [0, H - sh3, W, sh3], "strip": strip, "card_w": card_w, "card_g": card_g,
               "cards_full": (strip[2] + card_g) // (card_w + card_g), "act_y": H - 72}
    # map still visible (screen area not covered by solid UI), rough
    def cov(rs): return round(100 * sum(r[2] * r[3] for r in rs) / (W * H), 1)
    o["cover"] = {"1A": cov([o["1A"]["panel"]]), "1B": cov([o["1B"]["logo"], o["1B"]["card"]]),
                  "1C": cov([o["1C"]["logo"], o["1C"]["bar"]]), "2A": cov([o["2A"]["nav"], o["2A"]["pane"]]),
                  "2B": cov([o["2B"]["card"]]), "2C": cov([o["2C"]["sheet"]]), "3A": cov([o["3A"]["panel"]]),
                  "3B": cov([o["3B"]["card"]]), "3C": cov([o["3C"]["sheet"]])}
    # fit checks (everything inside the window)
    fails = []
    def inside(name, r):
        if r[0] < 0 or r[1] < 0 or r[0] + r[2] > W or r[1] + r[3] > H: fails.append(name)
    for k, v in o.items():
        if k == "cover": continue
        for kk, r in v.items():
            if isinstance(r, list) and r and isinstance(r[0], list):
                for i, rr in enumerate(r): inside("%s.%s%d" % (k, kk, i), rr)
            elif isinstance(r, list) and len(r) == 4: inside("%s.%s" % (k, kk), r)
    if o["1A"]["bottom"] > H - 24: fails.append("1A buttons below panel")
    o["fails"] = fails
    return o
L = {"sizes": {}}
for W, H in SIZES:
    k = "%dx%d" % (W, H); o = lay(W, H); L["sizes"][k] = o
    print("==", k, "fails", o["fails"])
    print("  s1 A buttons end y", o["1A"]["bottom"], "| B card", o["1B"]["card"], "| C bar row", o["1C"]["row_w"], "px of", W)
    print("  s2 A pane", o["2A"]["pane"], "| B card", o["2B"]["card"], "| C col w", o["2C"]["cols"][0][2], "h", o["2C"]["cols"][0][3])
    print("  s3 A rows visible %d of %d" % (o["3A"]["rows_visible"], N_SLOTS), "| B rows visible %d of %d" % (o["3B"]["rows_visible"], N_SLOTS),
          "| C cards fully visible %d of %d" % (o["3C"]["cards_full"], N_SLOTS))
    print("  UI covers % of window:", o["cover"])
with open(OUT, "w", encoding="utf-8") as f:
    f.write("window.LAYOUT=" + json.dumps(L, ensure_ascii=False) + ";\n")
print("wrote", OUT)
