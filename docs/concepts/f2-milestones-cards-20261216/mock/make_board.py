"""Compose board.png (9 mockups at 1920 -> 0.5x) and mock/board-1280.png (the same 9 at the 1280x820 default window, 0.5x).
Asserts every capture's PNG IHDR size and that no two captures are identical files."""
import json, os, hashlib, struct
from PIL import Image, ImageDraw, ImageFont
D = r"D:/project/simcity/docs/concepts/f2-milestones-cards-20261216"
SC = json.load(open(os.path.join(D, "mock/selfcheck.json"), encoding="utf-8"))
BG, LINE, INK, ACC = "#142b37", "#38515e", "#edf4f5", "#36b7ff"
F = lambda s, b=False: ImageFont.truetype("C:/Windows/Fonts/malgunbd.ttf" if b else "C:/Windows/Fonts/malgun.ttf", s)
REC = {"1": "B", "2": "A", "3": "B"}
names = {"1": {"A": "A 가운데 창 · 게임 멈춤", "B": "B 위쪽 띠 · 멈춤 없음 · 10초 뒤 닫힘", "C": "C 오른쪽 칸 · 멈춤 없음 · 닫을 때까지"},
         "2": {"A": "A 회색 그림 + 자물쇠 + 필요 인구", "B": "B 그림 그대로 + 단계 아이콘·번호", "C": "C 그림 없음 + 필요 인구 + 진행 막대"},
         "3": {"A": "A 그림 카드 격자", "B": "B 글자·색 띠만 (그림 없음)", "C": "C 목록 + 큰 그림 상세"}}
rows = {"1": "s=1 단계 도달 알림 (1단계 마을, 인구 500)", "2": "s=2 건설 메뉴 잠긴 시설 (교육, 인구 320 가정)", "3": "s=3 정책 카드 화면 (예산 창 '정책' 탭, 슬롯 1/3)"}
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
            im.paste(Image.open(p).convert("RGB").resize((TW, TH), Image.LANCZOS), (x, y0 + ROWLAB_H + CAP_H))
            d.rectangle([x - 2, y0 + ROWLAB_H + CAP_H - 2, x + TW + 1, y0 + ROWLAB_H + CAP_H + TH + 1], outline=ACC if rec else LINE, width=2)
    y = Hb - 84
    notes = ["HTML 시안. 배경 = 실제 Godot 캡처(s1·s2 renderer-compare city.png, s3 f1-map 01-start.png 불투명 어둡게). 시설 그림 = 게임의 실제 썸네일. 점선 칸 = 그림 없음(단계 아이콘·카드 그림).",
             "하단 메뉴의 인구 0·자금 50,000은 캡처 그대로. 정책 월 유지비는 가정 숫자. 자체 검사(18px·색·반투명·넘침·겹침·40px·창 밖·하단 메뉴 가림) 합계 %d건." % sum(len(v["issues"]) for v in SC.values())]
    for j, n in enumerate(notes): d.text((M, y + j * 34), n, font=F(20 if W0 == 1920 else 14), fill=INK)
    im.save(out); print(out, im.size)
board(1920, 1080, D, os.path.join(D, "board.png"), "F2 마일스톤·정책 카드 — 화면 3개 × 3안 (1920×1080을 0.5배)")
board(1280, 820, os.path.join(D, "mock/w1280"), os.path.join(D, "mock/board-1280.png"), "같은 9장을 기본 창 1280×820(stretch 꺼짐)에서 — 0.5배")
print("distinct captures", len(all_hashes))
assert len(all_hashes) == 18
