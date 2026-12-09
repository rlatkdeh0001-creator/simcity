"""Sample content for front-menus mockups -> mock/numbers.js.
Everything here is mock data (not from a real save file). Sources for the parts that are real:
- key guide: core/keyboard_camera.gd 3-4 (WASD/arrows, SPEED 600 px/s), 27-46 (Shift x2); main.gd 598-605 (middle drag,
  wheel zoom x1.15); E8_VIEW_ROTATION_KO.md 8 (Enter clockwise 90, Shift+Enter counter-clockwise; E8 is still a trial);
  main.gd 567 / road_drawing.gd (PgUp/PgDn height and underground view); public_placement_controller.gd 34-35 (R, Esc).
- game date format: HUD shows "1년 1월 00:00" (bottom bar of the background capture); the slot list shows year+month.
- slot count is an ASSUMPTION (SAVE_LOAD_PLAN_KO.md is not written yet): manual slots = unlimited list, auto saves = 3 rotating.
"""
import json
OUT = r"D:/project/simcity/docs/concepts/front-menus-20261209/mock/numbers.js"
AUTO_MAX = 3
# (name, auto, population, game year, game month, real save time)
raw = [("강변시", True, 12480, 3, 7, "2026-12-09 21:40"),
       ("강변시 2", False, 12312, 3, 6, "2026-12-09 21:33"),
       ("강변시", True, 12105, 3, 6, "2026-12-09 21:30"),
       ("강변시", True, 11876, 3, 5, "2026-12-09 21:20"),
       ("강변시 지하철 전", False, 9940, 2, 11, "2026-12-08 23:05"),
       ("새솔", False, 4215, 1, 9, "2026-12-07 19:48"),
       ("바다마을", False, 31560, 6, 2, "2026-12-05 22:10"),
       ("시험 도시", False, 240, 1, 2, "2026-11-30 14:02"),
       ("큰 도로망", False, 0, 1, 1, "2026-11-28 10:15")]
slots = []
for i, (n, a, p, y, m, t) in enumerate(raw):
    slots.append({"id": i, "name": n, "auto": a, "pop": "{:,}명".format(p), "date": "%d년 %d월" % (y, m), "saved": t})
assert sum(1 for s in slots if s["auto"]) == AUTO_MAX
assert [s["saved"] for s in slots] == sorted([s["saved"] for s in slots], reverse=True), "newest first"
SELECTED = 1  # "강변시 2": the slot shown in the delete-confirm state
keys = [["이동", "W A S D · 방향키"], ["빠르게 이동", "Shift + 이동"], ["확대 · 축소", "휠"],
        ["화면 끌기", "휠 누르고 끌기"], ["화면 회전", "Enter"], ["반대로 회전", "Shift + Enter"],
        ["높이 · 지하", "PgUp · PgDn"], ["건물 돌리기", "R"], ["취소 · 메뉴", "Esc"]]
settings = {"resolution": "1920 × 1080", "fullscreen": "켬", "vsync": "켬", "fps": ["30", "60", "120", "144", "제한 없음"],
            "fps_on": "60", "volumes": [["전체", 80], ["효과음", 70], ["음악", 50]], "cam_speed": 100,
            "autosave": ["끔", "5분", "10분", "30분"], "autosave_on": "10분", "lang": ["한국어", "English"], "lang_on": "한국어"}
last = slots[0]
N = {"slots": slots, "selected": SELECTED, "auto_max": AUTO_MAX, "keys": keys, "settings": settings,
     "cont": {"name": last["name"], "pop": last["pop"], "saved": last["saved"], "date": last["date"]}}
with open(OUT, "w", encoding="utf-8") as f:
    f.write("window.NUM=" + json.dumps(N, ensure_ascii=False) + ";\n")
print("slots", len(slots), "auto", AUTO_MAX, "manual", len(slots) - AUTO_MAX, "| keys", len(keys), "| continue =", last["name"], last["saved"])
print("wrote", OUT)
