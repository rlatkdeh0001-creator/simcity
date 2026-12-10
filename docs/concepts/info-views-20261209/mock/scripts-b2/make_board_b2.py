"""Compose board-B2.png: 6 B2 captures (3 scenes x 1920/1280) into one comparison image.
Asserts PNG sizes and distinct md5s, matching mock/make_board.py's conventions."""
import json, os, hashlib
from PIL import Image, ImageDraw, ImageFont
D = r"D:/project/simcity/docs/concepts/info-views-20261209"
SC = json.load(open(os.path.join(D, "mock/selfcheck-b2.json"), encoding="utf-8"))
BG, LINE, INK, ACC = "#142b37", "#38515e", "#edf4f5", "#36b7ff"
F = lambda s, b=False: ImageFont.truetype("C:/Windows/Fonts/malgunbd.ttf" if b else "C:/Windows/Fonts/malgun.ttf", s)
rows = {"1": "보기 버튼 모음", "2": "교통 혼잡 보기 켬 (신호등 4색, 차 없음)", "3": "문제 알림 · '화재 발생' 누름"}

shots = {
    "1920x1080": [(s, os.path.join(D, "s%s-B2.png" % s)) for s in "123"],
    "1280x820": [(s, os.path.join(D, "mock/w1280/s%s-B2.png" % s)) for s in "123"],
}
hashes = {}
for sizekey, items in shots.items():
    W0, H0 = map(int, sizekey.split("x"))
    for s, p in items:
        im = Image.open(p); assert im.size == (W0, H0), (p, im.size)
        h = hashlib.md5(open(p, "rb").read()).hexdigest()
        assert h not in hashes, (p, hashes.get(h)); hashes[h] = p

# 2 rows (1920 scaled x0.4, 1280 scaled x0.5) x 3 cols
TW1, TH1 = int(1920 * 0.4), int(1080 * 0.4)
TW2, TH2 = int(1280 * 0.5), int(820 * 0.5)
M, G, TITLE_H, ROWLAB_H = 24, 24, 56, 32
Wb = M + 3 * TW1 + 2 * G + M
Hb = TITLE_H + 2 * (ROWLAB_H + max(TH1, TH2) + G) + 110
im = Image.new("RGB", (Wb, Hb), BG); d = ImageDraw.Draw(im)
d.text((M, 14), "정보 보기 B안 수정(B2) — 신호등 4색 · 점선 없음 · 1280 서랍 겹침 수정 (사용자 결정 2026-12-09)", font=F(22, True), fill=INK)

def row(y0, sizekey, folder, TW, TH, label):
    W0, H0 = map(int, sizekey.split("x"))
    d.text((M, y0), "%s (자체 검사 %d건 / 3장)" % (label, sum(len(SC["%d-s%s-B2" % (W0, s)]["issues"]) for s in "123")),
           font=F(18, True), fill=ACC)
    for i, s in enumerate("123"):
        x = M + i * (TW1 + G)
        p = os.path.join(folder, "s%s-B2.png" % s)
        shot = Image.open(p).convert("RGB").resize((TW, TH), Image.LANCZOS)
        d.text((x, y0 + ROWLAB_H), "장면 %s · %s" % (s, rows[s]), font=F(14), fill=INK)
        im.paste(shot, (x, y0 + ROWLAB_H + 20))
        d.rectangle([x - 1, y0 + ROWLAB_H + 19, x + TW, y0 + ROWLAB_H + 20 + TH], outline=LINE)

row(TITLE_H + 8, "1920x1080", D, TW1, TH1, "1920×1080")
row(TITLE_H + 8 + ROWLAB_H + 20 + TH1 + G, "1280x820", os.path.join(D, "mock/w1280"), TW2, TH2, "1280×820 (기본 창)")

y = Hb - 70
notes = ["혼잡 4색(원활 #2e9e4f·보통 #f2c230·혼잡 #f08a24·정체 #d63a2f)은 정보 보기 칠(지도 띠·범례)에 한한 UI 4색 팔레트 예외. 점선 단계 구분 없음.",
         "정보 보기(교통)를 켜면 줌과 무관하게 차를 그리지 않음(도로 전 구간을 불투명 띠로 덮음). 1280 막대는 높이 축소(52→40px, 버튼 규칙 40px 이상 유지)+배치로 도로 서랍(y H-330..H-210)과 겹치지 않음(계산 검증)."]
for j, n in enumerate(notes): d.text((M, y + j * 24), n, font=F(15), fill=INK)
im.save(os.path.join(D, "board-B2.png"))
print("saved", im.size, "captures", len(hashes))
