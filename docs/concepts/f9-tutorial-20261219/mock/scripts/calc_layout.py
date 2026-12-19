"""F9 tutorial goal box: layout numbers for mockups.html -> mock/layout.js.
All rects are [x, y, w, h] in window pixels (stretch is off, so HUD keeps pixel size at 1280x820).
Measured on the real captures by probe.py (notice-power-1920/1280.png) and read from code:
  alerts  core/problem_alerts.gd:15-18,98  WIDTH 360 (1280: 640-300-16-8 = 316), ROW 56, GAP 8, MARGIN 16, 4 kinds max
  top     core/event_notices.gd:25-28,117 (600 wide, 4 rows x 56 + 3 x 6, top 16) and bankruptcy_screen.gd:88 (600x64, top 14)
  views   core/info_view_bar.gd:9-15,117-124 (152 wide, margin 16, legend 236 + gap 14, centred above H-330-12)
  drawer  bottom_ui.gd:344 offset_top -330 (full width) ; dock bottom_ui.gd:270 offset_top -196
  dock '구획' button (first menu button) measured: 1920 x551..612 y897..966 ; 1280 x231..292 y637..706
"""
import json, os
OUT = r"D:/project/simcity-f7/docs/concepts/f9-tutorial-20261219/mock/layout.js"

def sizes(W, H):
    aw = min(360, W // 2 - 300 - 16 - 8)              # problem_alerts.row_width()
    alerts = [16, 16, aw, 4 * 56 + 3 * 8]              # 4 kinds max -> bottom 264
    a_bot = alerts[1] + alerts[3]
    drawer_top = H - 330
    free_bot = drawer_top - 12                         # same 12 px clearance the view bar keeps
    zones = {
        "alerts": alerts,
        "top_centre": [W // 2 - 300, 0, 600, 16 + 4 * 56 + 3 * 6],
        "views_legend": [W - 16 - 152 - 14 - 236, 0, 16 + 152 + 14 + 236, free_bot],
        "drawer_dock": [0, drawer_top, W, 330],
    }
    btn = [551, 897, 62, 70] if W == 1920 else [231, 637, 62, 70]
    left_y = a_bot + (16 if W == 1920 else 8)
    small = W < 1600
    A = [16, left_y, aw, 0]                            # height from content (selfcheck measures it)
    B = [16, left_y, aw, 0]
    cw = min(1080, zones["views_legend"][0] - 16 - 16)
    C = [16, free_bot - 56, cw, 56]
    return {"W": W, "H": H, "small": small, "zones": zones, "free_bot": free_bot, "left_room": free_bot - left_y,
            "A": A, "B": B, "C": C, "zone_btn": btn,
            "hl": [btn[0] - 4, btn[1] - 4, btn[2] + 8, btn[3] + 8]}

# Real names: bottom_ui.gd:66 NAMES, :944-947 drawer choices; assets/services/catalog.json names;
# data/milestones.json[1] = 500 '마을'. key = dock menu of the step.
STEPS = [
    {"n": 1, "menu": "road",  "short": "도로",      "goal": "도로를 고속도로에 잇기"},
    {"n": 2, "menu": "build", "short": "주거",      "goal": "주거 구획 칠하기"},
    {"n": 3, "menu": "build", "short": "상업·공업", "goal": "상업·공업 구획 칠하기"},
    {"n": 4, "menu": "power", "short": "전기",      "goal": "발전소 짓고 전력선 잇기"},
    {"n": 5, "menu": "water", "short": "물",        "goal": "취수장·상하수관 잇기"},
    {"n": 6, "menu": "",      "short": "인구 500",  "goal": "인구 500 · 마을"},
]
SCENE = {"current": 2, "pop": 0, "target": 500}       # capture shows 👥 0; step 1 done (roads reach the highway)
L = {"sizes": {"1920x1080": sizes(1920, 1080), "1280x820": sizes(1280, 820)}, "steps": STEPS, "scene": SCENE}
os.makedirs(os.path.dirname(OUT), exist_ok=True)
open(OUT, "w", encoding="utf-8").write("var LAYOUT=" + json.dumps(L, ensure_ascii=False, indent=1) + ";\n")
for k, v in L["sizes"].items():
    print(k, "A/B", v["A"][:2], "room", v["left_room"], "C", v["C"], "zones", v["zones"])
