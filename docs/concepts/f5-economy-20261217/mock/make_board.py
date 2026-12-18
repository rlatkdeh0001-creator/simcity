"""Compose board.png (9 mockups at 1920 -> 0.5x) and mock/board-1280.png (the same 9 at the 1280x820 default window, 0.5x).
Asserts every capture's PNG IHDR size and that no two captures are identical files."""
import json, os, hashlib, struct
from PIL import Image, ImageDraw, ImageFont
D = r"D:/project/simcity-e5e-merge/docs/concepts/f5-economy-20261217"
SC = json.load(open(os.path.join(D, "mock/selfcheck.json"), encoding="utf-8"))
BG, LINE, INK, ACC = "#142b37", "#38515e", "#edf4f5", "#36b7ff"
F = lambda s, b=False: ImageFont.truetype("C:/Windows/Fonts/malgunbd.ttf" if b else "C:/Windows/Fonts/malgun.ttf", s)
REC = {"1": "C", "2": "A", "3": "B"}
names = {"1": {"A": "A 계약 목록 + 아래 새 계약 칸", "B": "B 이웃 4열 (계약·제안)", "C": "C 물자×이웃 표 + 편집 줄"},
         "2": {"A": "A 오른쪽 세로 패널", "B": "B 마을 옆 말풍선 + 탭 3개", "C": "C 아래 띠 · 이웃 4곳 탭"},
         "3": {"A": "A 자금 옆 칩 · 가운데 창", "B": "B 위쪽 띠 · 오른쪽 면+저장 목록", "C": "C 예산 버튼 빨강 · 아래 면+그래프"}}
rows = {"1": "s=1 예산 창 '교역' 탭 — 정기 공급 계약 맺기(Fairwater 석탄 100) · 끊기(Ironfield 석탄, 위약금 1달치)",
        "2": "s=2 이웃 마을 패널 — Ironfield(7시) 누름: 인구·상태·건전도·관계·특산·거래·종속/사건",
        "3": "s=3 파산 — 왼쪽 위 상자 = 3달째 경고(1:1) · 본 화면 = 6달째 파산(불러오기·새 게임)"}
def ihdr(p):
    with open(p, "rb") as f: head = f.read(24)
    assert head[:8] == b"\x89PNG\r\n\x1a\n" and head[12:16] == b"IHDR", p
    return struct.unpack(">II", head[16:24])
all_hashes = {}
def board(W0, H0, folder, out, title):
    TW, TH = W0 // 2, H0 // 2
    M, G, TITLE_H, ROWLAB_H, CAP_H = 24, 24, 64, 44, 34
    Wb = M + 3 * TW + 2 * G + M; Hb = TITLE_H + 3 * (ROWLAB_H + CAP_H + TH + G) + 96
    im = Image.new("RGB", (Wb, Hb), BG); d = ImageDraw.Draw(im)
    d.text((M, 14), title, font=F(28 if W0 == 1920 else 22, True), fill=INK)
    fs = 20 if W0 == 1920 else 15
    for r, s in enumerate("123"):
        y0 = TITLE_H + r * (ROWLAB_H + CAP_H + TH + G)
        d.text((M, y0 + 6), rows[s], font=F(fs + 4, True), fill=ACC)
        for i, k in enumerate("ABC"):
            x = M + i * (TW + G); p = os.path.join(folder, "s%s-%s.png" % (s, k))
            assert ihdr(p) == (W0, H0), (p, ihdr(p))
            hsh = hashlib.md5(open(p, "rb").read()).hexdigest(); assert hsh not in all_hashes, (p, all_hashes.get(hsh)); all_hashes[hsh] = p
            nI = len(SC["%d-s%s-%s" % (W0, s, k)]["issues"])
            rec = k == REC[s]
            d.text((x, y0 + ROWLAB_H), "%s · 검사 %d건%s" % (names[s][k], nI, "  ← 추천" if rec else ""), font=F(fs, rec), fill=ACC if rec else INK)
            im.paste(Image.open(p).convert("RGB").resize((TW, TH), Image.Resampling.LANCZOS), (x, y0 + ROWLAB_H + CAP_H))
            d.rectangle([x - 2, y0 + ROWLAB_H + CAP_H - 2, x + TW + 1, y0 + ROWLAB_H + CAP_H + TH + 1], outline=ACC if rec else LINE, width=2)
    y = Hb - 84
    notes = ["HTML 시안. 배경 = 실제 Godot 캡처(예산 창 f4 budget.png · 1280은 f2 policy-1280.png, 도시 = renderer-compare city.png 줌 0.9). 점선 칸 = 없는 그림(이웃 마을, 저장 썸네일).",
             "계약 형태(정기 공급 계약)·모든 금액은 임시값(mock/calc_layout.py). 빨강 #d63a2f = 경고·파산·해지에만. 자체 검사(18px·색·반투명·넘침·겹침·40px·창 밖) 합계 %d건." % sum(len(v["issues"]) for v in SC.values())]
    for j, n in enumerate(notes): d.text((M, y + j * 34), n, font=F(20 if W0 == 1920 else 14), fill=INK)
    im.save(out); print(out, im.size)
board(1920, 1080, D, os.path.join(D, "board.png"), "F5 경제 마무리 — 화면 3개 × 3안 (1920×1080을 0.5배)")
board(1280, 820, os.path.join(D, "mock/w1280"), os.path.join(D, "mock/board-1280.png"), "같은 9장을 기본 창 1280×820(stretch 꺼짐)에서 — 0.5배")
print("distinct captures", len(all_hashes))
assert len(all_hashes) == 18
