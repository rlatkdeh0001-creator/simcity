"""Compose board.png (9 mockups at 1920 -> 0.5x) and mock/board-1280.png (the same 9 at the 1280x820 default window, 0.5x).
Asserts every capture has the right IHDR size and that no two captures are identical files."""
import json, os, hashlib
from PIL import Image, ImageDraw, ImageFont
D = r"D:/project/simcity/docs/concepts/front-menus-20261209"
L = json.loads(open(os.path.join(D, "mock/layout.js"), encoding="utf-8").read().split("=", 1)[1].rstrip().rstrip(";"))
SC = json.load(open(os.path.join(D, "mock/selfcheck.json"), encoding="utf-8"))
BG, LINE, INK, ACC = "#142b37", "#38515e", "#edf4f5", "#36b7ff"
F = lambda s, b=False: ImageFont.truetype("C:/Windows/Fonts/malgunbd.ttf" if b else "C:/Windows/Fonts/malgun.ttf", s)
REC = "A"
names = {"A": "A 왼쪽 세로 패널", "B": "B 가운데 카드", "C": "C 하단 가로 바"}
rows = {"1": "메인 메뉴", "2": "설정 (메인 메뉴에서)", "3": "저장/불러오기 (게임 중 Esc, 삭제 확인 상태)"}
def board(sizekey, folder, out, title):
    W0, H0 = map(int, sizekey.split("x")); TW, TH = W0 // 2, H0 // 2
    M, G, TITLE_H, HEAD_H, ROWLAB_H = 24, 24, 64, 96, 36
    Wb = M + 3 * TW + 2 * G + M; Hb = TITLE_H + HEAD_H + 3 * (ROWLAB_H + TH + G) + 130
    im = Image.new("RGB", (Wb, Hb), BG); d = ImageDraw.Draw(im)
    d.text((M, 14), title, font=F(28 if W0 == 1920 else 22, True), fill=INK)
    lz = L["sizes"][sizekey]; hashes = {}
    for i, k in enumerate("ABC"):
        x = M + i * (TW + G); y = TITLE_H
        d.rectangle([x, y, x + TW - 1, y + HEAD_H - 12], fill=BG, outline=ACC if k == REC else LINE, width=2)
        d.text((x + 14, y + 8), names[k] + ("   ← 추천" if k == REC else ""), font=F(24, True), fill=ACC if k == REC else INK)
        sub = "저장 목록 %d줄 보임 · UI가 가리는 화면 %s/%s/%s%%" % (
            lz["3" + k].get("rows_visible", lz["3" + k].get("cards_full")), lz["cover"]["1" + k], lz["cover"]["2" + k], lz["cover"]["3" + k])
        if k == "C": sub = "저장 카드 %d장 다 보임 · UI가 가리는 화면 %s/%s/%s%%" % (lz["3C"]["cards_full"], lz["cover"]["1C"], lz["cover"]["2C"], lz["cover"]["3C"])
        d.text((x + 14, y + 46), sub, font=F(18), fill=INK)
    for r, s in enumerate("123"):
        y0 = TITLE_H + HEAD_H + r * (ROWLAB_H + TH + G)
        for i, k in enumerate("ABC"):
            x = M + i * (TW + G); p = os.path.join(folder, "s%s-%s.png" % (s, k))
            shot = Image.open(p); assert shot.size == (W0, H0), (p, shot.size)
            hsh = hashlib.md5(open(p, "rb").read()).hexdigest(); assert hsh not in hashes, (p, hashes.get(hsh)); hashes[hsh] = p
            n = len(SC["%d-s%s-%s" % (W0, s, k)]["issues"])
            d.text((x, y0 + 4), "장면 %s · %s  (s%s-%s.png, 자체 검사 %d건)" % (s, rows[s], s, k, n), font=F(18), fill=INK)
            im.paste(shot.convert("RGB").resize((TW, TH), Image.LANCZOS), (x, y0 + ROWLAB_H))
            d.rectangle([x - 1, y0 + ROWLAB_H - 1, x + TW, y0 + ROWLAB_H + TH], outline=LINE)
    y = Hb - 118
    notes = ["HTML 시안. 배경만 실제 Godot 캡처(renderer-compare-20261126 gl_compatibility/building.png). 점선 칸 = 로고·썸네일 자리표시(아직 그림 없음).",
             "저장 슬롯 수는 가정: 수동 슬롯 무제한 목록 + 자동 저장 3개(SAVE_LOAD_PLAN_KO.md 작성 전). 목록 9칸(자동 3 + 수동 6)은 예시 자료.",
             "자체 검사(mock/selfcheck.json): 18px 미만 글자·팔레트 밖 색·반투명·넘침·겹침·40px 미만 버튼·창 밖 — 1920과 1280×820 18장 합계 %d건." % sum(len(v["issues"]) for v in SC.values())]
    for j, n in enumerate(notes): d.text((M, y + j * 36), n, font=F(20 if W0 == 1920 else 16), fill=INK)
    im.save(out); print(out, im.size, "captures", len(hashes))
board("1920x1080", D, os.path.join(D, "board.png"), "출시용 앞 화면 시안 — 메인 메뉴 · 설정 · 저장/불러오기 (3안 × 3화면, 1920×1080을 0.5배)")
board("1280x820", os.path.join(D, "mock/w1280"), os.path.join(D, "mock/board-1280.png"), "같은 9장을 기본 창 1280×820(stretch 꺼짐)에서 — 0.5배")
