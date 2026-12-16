"""F2 mockups -> mock/layout.js (1920x1080 and the 1280x820 default window; project.godot stretch is off, HUD keeps pixel size).

Code refs (D:/project/simcity-e5e-merge/cities_do, main after F1 merge 8d256f7):
- Dock boxes (BottomDock top 884 / 624) = f1-unlock-map-20261215 calc_layout.py HUD (probe on the same captures);
  pause / category button rects measured by prep_bg.py (measure.json).
- Build drawer: bottom_ui.gd:327-328 PRESET_CENTER_BOTTOM, offset_bottom -210; :1294 width max(410, 240+145*(items-2));
  :1295 height 120; :733 separation 16; :757 heading min width 140 (22 px, :758); :1197 ThumbnailButton 128x96
  (asset_thumbnail_button.gd:8, name band 28 px :28-29); :976 close button 42 wide.
  Education drawer = heading + 4 cards + close = 6 items -> width 820.
- Policy screen = the disabled '정책' tab of BudgetWindow (budget_window.gd:41): panel offsets 24/20/-24/-112 (:38),
  navigation 120 wide with 52-px tabs (:40-42), close 46x46 (:49), title 26 px (:47).
- Stage data MILESTONES_KO.md; cards POLICY_CARDS_KO.md. Monthly upkeep numbers are ASSUMED (the doc has none).
"""
import json, os
from PIL import Image
D = r"D:/project/simcity/docs/concepts/f2-milestones-cards-20261216/mock"
G = r"D:/project/simcity-e5e-merge/cities_do"
M = json.load(open(D + "/measure.json", encoding="utf-8"))
cat = {e["id"]: e["name"] for e in json.load(open(G + "/assets/services/catalog.json", encoding="utf-8"))["facilities"]}
DOCK = (16, 38, 51)

HUD = {
 "1920x1080": {"dock": 884, "row": [551, 897, 742, 72], "dozer": [1833, 897, 70, 72], "left": [20, 994, 400, 76],
               "city": [833, 1000, 212, 60], "eco": [1765, 1011, 44, 42], "map": [1812, 1011, 46, 42], "menu": [1860, 1011, 44, 42]},
 "1280x820": {"dock": 624, "row": [231, 637, 742, 72], "dozer": [1193, 637, 70, 72], "left": [20, 734, 400, 76],
              "city": [513, 740, 212, 60], "eco": [1125, 751, 44, 42], "map": [1172, 751, 46, 42], "menu": [1220, 751, 44, 42]}}
CAT_KEYS = ["build", "road", "power", "water", "environment", "park", "transport", "health", "education", "fire", "police"]

# ---------- scene data ----------
S1 = {"stage": 1, "name": "마을", "pop": 500, "grant": 5000,
      "new": [{"id": "high-school", "cat": "education"}, {"id": "power-coal", "cat": "power"},
              {"id": "waste-incinerator", "cat": "environment"}, {"id": "water-water-tower", "cat": "water"}]}
for n in S1["new"]: n["name"] = cat[n["id"]]
S2 = {"pop": 320, "stage": 0,
      "cards": [{"id": "elementary-school", "need": 0, "stage": 0},
                {"id": "high-school", "need": 500, "stage": 1, "stage_name": "마을"},
                {"id": "technical-college", "need": 2500, "stage": 3, "stage_name": "읍"},
                {"id": "university", "need": 5000, "stage": 4, "stage_name": "시"}]}
for c in S2["cards"]: c["name"] = cat[c["id"]]
# POLICY_CARDS_KO.md table; upkeep = assumption (D per month)
CARDS = [
 ("경제", "기업 감세", "상업·공업 성장 +20%", "상업·공업 세수 −15%", 500),
 ("경제", "지역 생산 장려", "종속도 감소", "물자 가격 +10%", 400),
 ("경제", "무역 개방", "수입 단가 −15%", "종속 기준 60% → 45%", 400),
 ("환경", "재활용 의무화", "쓰레기 −30%, 재활용 자재 +50%", "행복도 −2", 1200),
 ("환경", "친환경 산업", "오염·소음 −40%", "공업 생산 −15%", 800),
 ("환경", "절전 캠페인", "전기 사용 −20%", "상업 매출 −5%", 300),
 ("사회", "무상 교육", "학교 정원 +25%", "큰 유지비", 2500),
 ("사회", "공공 의료 확대", "질병 −25%, 보건 +2", "큰 유지비", 2500),
 ("사회", "순찰 강화", "범죄 −30%", "행복도 −1", 1200),
 ("도시", "고층 장려", "단계 상승 행복도 기준 −5", "오염·소음 +20%", 600),
 ("도시", "대중교통 할인", "교통량 −15%", "유지비", 1000),
 ("도시", "이민 장려", "저학력 유입 +30%", "범죄 +10%, 학교 정원 부담", 500)]
POL = {"pop": 3000, "active": "순찰 강화", "lock_months": 2, "disabled": "대중교통 할인", "selected_C": "무상 교육",
       "slots": [{"open": True}, {"open": False, "stage": 6, "need": 25000}, {"open": False, "stage": 7, "need": 50000}],
       "cards": [{"field": f, "name": n, "pro": p, "con": c, "upkeep": u} for f, n, p, c, u in CARDS]}
assert len(POL["cards"]) == 12

sizes = {}
for key in ("1920x1080", "1280x820"):
    W, H = map(int, key.split("x")); hud = HUD[key]; top = hud["dock"]; m = M[str(W)]
    im = Image.open(D + "/bg-city-%d.png" % W).convert("RGB")
    pause = [m["pause"][0], m["pause"][1], m["pause"][2], 32]       # measured box ran into the dock edge below the button
    assert im.getpixel((pause[0] + 36, pause[1] + 34)) == DOCK and im.getpixel((pause[0] + 36, pause[1] + 16)) != DOCK
    cats = dict(zip(CAT_KEYS, m["cats"])); assert len(m["cats"]) == 11
    S = {"W": W, "H": H, "dock_top": top, "hud": hud, "pause": pause, "cats": cats}
    # ---- s1 ----
    aw, ah = 720, 372
    S["s1A"] = [round(W / 2 - aw / 2), round(top / 2 - ah / 2), aw, ah]
    S["s1B_top"] = 16
    cw = 450; ch = 4 * 66 + 16 + 56 + 12 + 44 + 16 + 16
    S["s1C"] = [W - 16 - cw, top - 12 - ch, cw, ch]
    # ---- s2: build drawer (bottom_ui.gd:1294-1303) ----
    items = 6; dw = min(max(410, 240 + 145 * (items - 2)), W - 32); dh = 120
    S["drawer"] = [round(W / 2 - dw / 2), H - 210 - dh, dw, dh]
    # ---- s3: budget window, policy tab ----
    S["win"] = [24, 20, W - 48, H - 20 - 112]
    S["vtag_y"] = {"1": top - 52, "2": 8}
    sizes[key] = S
    print(key, "pause", pause, "s1A", S["s1A"], "s1C", S["s1C"], "drawer", S["drawer"], "win", S["win"])
    assert S["s1C"][1] > 60 and S["drawer"][1] + dh < top

out = {"sizes": sizes, "s1": S1, "s2": S2, "pol": POL}
with open(D + "/layout.js", "w", encoding="utf-8") as f:
    f.write("/* generated by calc_layout.py */\nwindow.LAYOUT=" + json.dumps(out, ensure_ascii=False) + ";\n")
print("names", [n["name"] for n in S1["new"]], [c["name"] for c in S2["cards"]])
