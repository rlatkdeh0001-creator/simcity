"""Compose board.png: 3 designs x 2 scenes at 0.5x, with short labels and the key numbers from layout.js."""
import json, os
from PIL import Image, ImageDraw, ImageFont
D = r"D:/project/simcity/docs/concepts/road-menu-e4-20261127"
L = json.loads(open(os.path.join(D, "mock/layout.js"), encoding="utf-8").read().split("=", 1)[1].rstrip().rstrip(";"))
BG, LINE, INK, ACC = "#142b37", "#38515e", "#edf4f5", "#36b7ff"
F = lambda s, b=False: ImageFont.truetype("C:/Windows/Fonts/malgunbd.ttf" if b else "C:/Windows/Fonts/malgun.ttf", s)
M, G, TW, TH = 24, 24, 960, 540
TITLE_H, HEAD_H, ROWLAB_H = 64, 96, 36
W = M + 3 * TW + 2 * G + M
H = TITLE_H + HEAD_H + 2 * (ROWLAB_H + TH) + G + 140
im = Image.new("RGB", (W, H), BG); d = ImageDraw.Draw(im)
d.text((M, 14), "도로 메뉴 E4 시안 — 14장 (양방향 7 · 편도 4 · 중앙 3) · HTML 시안, 배경만 실제 Godot 캡처 · 0.5배", font=F(30, True), fill=INK)
names = {"A": "A 한 줄 스크롤 + 종류 구분선", "B": "B 종류 탭 (한 번에 7장 이하)", "C": "C 두 줄 격자 (14장 모두 보임)"}
v = L["v"]
sub = {"A": "높이 %+d px · 지도 추가 가림 %.2f%% · 넘침 %d px, 처음 %d장 다 보임" % (v["A"]["dh"], v["A"]["extra_pct"], v["A"]["overflow"], v["A"]["full_at_0"]),
       "B": "높이 %+d px + 탭 %d×%d · 지도 추가 가림 %.2f%% · 선 도구 %d px 위로" % (v["B"]["dh"], 3 * v["B"]["tabs"]["w"] + 2 * v["B"]["tabs"]["sep"], v["B"]["tabs"]["h"], v["B"]["extra_pct"], v["B"]["line_margin"] - 344),
       "C": "높이 %+d px · 지도 추가 가림 %.2f%% · 카드 96×%d · 스크롤 없음" % (v["C"]["dh"], v["C"]["extra_pct"], v["C"]["card_h"])}
for i, k in enumerate("ABC"):
    x = M + i * (TW + G); y = TITLE_H
    d.rectangle([x, y, x + TW - 1, y + HEAD_H - 12], fill=BG, outline=ACC if k == "A" else LINE, width=2)
    d.text((x + 14, y + 8), names[k] + ("   ← 추천" if k == "A" else ""), font=F(26, True), fill=ACC if k == "A" else INK)
    d.text((x + 14, y + 46), sub[k], font=F(20), fill=INK)
for r, s in enumerate("12"):
    y0 = TITLE_H + HEAD_H + r * (ROWLAB_H + TH + G)
    for i, k in enumerate("ABC"):
        x = M + i * (TW + G)
        d.text((x, y0 + 2), ("장면 1 · 서랍 연 기본, 4차선 선택" if s == "1" else "장면 2 · 중앙 6차선 그리는 중, 고가 +10 m") + "  (s%s-%s.png)" % (s, k), font=F(20), fill=INK)
        shot = Image.open(os.path.join(D, "s%s-%s.png" % (s, k))).convert("RGB").resize((TW, TH), Image.LANCZOS)
        im.paste(shot, (x, y0 + ROWLAB_H)); d.rectangle([x - 1, y0 + ROWLAB_H - 1, x + TW, y0 + ROWLAB_H + TH], outline=LINE)
y = H - 130
notes = ["지금(E4a, 11장): 서랍 1888×120 px, 지도 화면의 10.93%를 가림. 세 안 모두 서랍 폭·높이 버튼 위치는 그대로.",
         "점선 칸 = 중앙 항목 썸네일 자리(아직 렌더 없음). 지도 위 중앙 고가 미리보기는 E4c 전이라 그리지 않음(장면 2 배경은 E1 실제 +10 m 고가 캡처).",
         "높이 -/+ 버튼(장면 2): A 흐리게(눌리지 않음) · B 숨김 · C 흐리게. 숫자는 mock/calc_layout.py, 자체 검사는 mock/selfcheck.json(6장 모두 0건)."]
for j, n in enumerate(notes): d.text((M, y + j * 38), n, font=F(22), fill=INK)
im.save(os.path.join(D, "board.png")); print("board", im.size)
