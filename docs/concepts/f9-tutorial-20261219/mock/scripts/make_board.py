"""Compose board.png: row 1 = s1-A/B/C at 1920x1080 (0.5x), row 2 = the same at the 1280x820 default window (0.75x).
Asserts every capture's PNG IHDR size and that no two captures are identical files (md5)."""
import json, os, hashlib, struct
from PIL import Image, ImageDraw, ImageFont
D = r"D:/project/simcity-f7/docs/concepts/f9-tutorial-20261219"
SC = json.load(open(os.path.join(D, "mock/selfcheck.json"), encoding="utf-8"))
BG, LINE, INK, ACC = "#142b37", "#38515e", "#edf4f5", "#36b7ff"
F = lambda s, b=False: ImageFont.truetype("C:/Windows/Fonts/malgunbd.ttf" if b else "C:/Windows/Fonts/malgun.ttf", s)
REC = "B"
names = {"A": "A 왼쪽 세로 목록 · 6단계 모두", "B": "B 작은 카드 · 지금 단계 + 진행 점", "C": "C 아래 가로 띠 · 메뉴 버튼 파란 테두리"}
def ihdr(p):
    with open(p, "rb") as f: head = f.read(24)
    assert head[:8] == b"\x89PNG\r\n\x1a\n" and head[12:16] == b"IHDR", p
    return struct.unpack(">II", head[16:24])
hashes = {}
M, G, TITLE_H, ROWLAB_H, CAP_H = 24, 24, 64, 44, 34
TW = 960
rowsdef = [(1920, 1080, D, 0.5, "1920×1080 (0.5배)"), (1280, 820, D + "/mock/w1280", 0.75, "1280×820 기본 창, stretch 꺼짐 (0.75배)")]
Hb = TITLE_H + sum(ROWLAB_H + CAP_H + int(H0 * s) + G for W0, H0, _, s, _ in rowsdef) + 110
Wb = M + 3 * TW + 2 * G + M
im = Image.new("RGB", (Wb, Hb), BG); d = ImageDraw.Draw(im)
d.text((M, 14), "F9 튜토리얼 — 첫 30분 목표 목록 상자 3안 (지금 단계 = ② 주거 구획 · ① 완료)", font=F(30, True), fill=INK)
y0 = TITLE_H
for W0, H0, folder, s, lab in rowsdef:
    TH = int(H0 * s)
    d.text((M, y0 + 6), lab, font=F(24, True), fill=ACC)
    for i, k in enumerate("ABC"):
        x = M + i * (TW + G); p = os.path.join(folder, "s1-%s.png" % k)
        assert ihdr(p) == (W0, H0), (p, ihdr(p))
        h = hashlib.md5(open(p, "rb").read()).hexdigest(); assert h not in hashes, (p, hashes.get(h)); hashes[h] = p
        nI = len(SC["%d-s1-%s" % (W0, k)]["issues"]); rec = k == REC
        d.text((x, y0 + ROWLAB_H), "%s · 검사 %d건%s" % (names[k], nI, "  ← 추천" if rec else ""), font=F(20, rec), fill=ACC if rec else INK)
        im.paste(Image.open(p).convert("RGB").resize((TW, TH), Image.Resampling.LANCZOS), (x, y0 + ROWLAB_H + CAP_H))
        d.rectangle([x - 2, y0 + ROWLAB_H + CAP_H - 2, x + TW + 1, y0 + ROWLAB_H + CAP_H + TH + 1], outline=ACC if rec else LINE, width=2)
    y0 += ROWLAB_H + CAP_H + TH + G
notes = ["HTML 시안. 배경 = 실제 Godot 캡처 f6b notice-power-1920/1280.png (알림 4줄 = 최대, 전기 보기 켬). 목표문·도구 이름 = 코드의 실제 이름 (bottom_ui.gd, catalog.json, milestones.json).",
         "자체 검사(18px 미만·팔레트 밖 색·반투명·넘침·겹침·40px 미만 버튼·창 밖·다른 HUD 구역 침범·가장 긴 목표문 들어감) 합계 %d건 / 6장." % sum(len(v["issues"]) for v in SC.values())]
for j, n in enumerate(notes): d.text((M, Hb - 96 + j * 36), n, font=F(20), fill=INK)
out = os.path.join(D, "board.png"); im.save(out); print(out, im.size, "distinct", len(hashes))
assert len(hashes) == 6
