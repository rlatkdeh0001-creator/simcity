"""board-B3.png (6 captures) + colour-vision check of the 4 traffic-light colours.
- Asserts PNG sizes and distinct md5 (also against the B2 captures).
- Verifies the object layers have binary alpha (0/255 only = no translucency) and records it in selfcheck-b3.json.
- CVD: Machado et al. 2009 (severity 1.0) protan/deutan matrices in linear sRGB; reports CIE L* (lightness),
  WCAG contrast between neighbouring levels, and CIE76 dE between simulated colours.  -> mock/cvd-b3.json
"""
import json, os, hashlib, math
from PIL import Image, ImageDraw, ImageFont
D = r"D:/project/simcity/docs/concepts/info-views-20261209"
SCP = os.path.join(D, "mock/selfcheck-b3.json")
SC = json.load(open(SCP, encoding="utf-8"))
BG, LINE, INK, ACC = "#142b37", "#38515e", "#edf4f5", "#36b7ff"
F = lambda s, b=False: ImageFont.truetype("C:/Windows/Fonts/malgunbd.ttf" if b else "C:/Windows/Fonts/malgun.ttf", s)
rows = {"4": "행복도 · 부지 칠", "5": "오염 · 땅 칠", "6": "소방 범위 · 범위 칠 + 범위 밖 부지"}

# ---- captures: size + md5 ----
hashes = {}
for p in [os.path.join(D, "s%s-B2.png" % s) for s in "123"] + [os.path.join(D, "mock/w1280/s%s-B2.png" % s) for s in "123"]:
    hashes[hashlib.md5(open(p, "rb").read()).hexdigest()] = p
shots = {"1920x1080": [(s, os.path.join(D, "s%s-B3.png" % s)) for s in "456"],
         "1280x820": [(s, os.path.join(D, "mock/w1280/s%s-B3.png" % s)) for s in "456"]}
for sizekey, items in shots.items():
    W0, H0 = map(int, sizekey.split("x"))
    for s, p in items:
        im = Image.open(p); assert im.size == (W0, H0), (p, im.size)
        h = hashlib.md5(open(p, "rb").read()).hexdigest()
        assert h not in hashes, (p, hashes.get(h)); hashes[h] = p
        print(os.path.basename(os.path.dirname(p)), os.path.basename(p), im.size, h)
# ---- object layer alpha ----
alpha = {}
for n in ("obj-b3-1920.png", "obj-b3-1280.png"):
    a = Image.open(os.path.join(D, "mock", n)).getchannel("A")
    alpha[n] = sorted(set(a.getdata()))
    assert alpha[n] == [0, 255], (n, alpha[n])
SC["_object_layer_alpha"] = alpha
total = sum(len(v["issues"]) for k, v in SC.items() if not k.startswith("_"))
SC["_total_issues"] = total
json.dump(SC, open(SCP, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("selfcheck pages", len([k for k in SC if not k.startswith("_")]), "issues", total, "alpha", alpha)

# ---- colour-vision check ----
COL = {"초록": "#2e9e4f", "노랑": "#f2c230", "주황": "#f08a24", "빨강": "#d63a2f"}
REF = {"땅(캡처)": "#7e9275", "아스팔트(캡처)": "#4c5659"}
MAT = {"protan": [[0.152286, 1.052583, -0.204868], [0.114503, 0.786281, 0.099216], [-0.003882, -0.048116, 1.051998]],
       "deutan": [[0.367322, 0.860646, -0.227968], [0.280085, 0.672501, 0.047413], [-0.011820, 0.042940, 0.968881]]}
def lin(c): c /= 255; return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
def enc(c): c = min(1, max(0, c)); return round(255 * (12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055))
def rgb(h): return [int(h[i:i + 2], 16) for i in (1, 3, 5)]
def sim(h, k):
    l = [lin(c) for c in rgb(h)]
    return "#%02x%02x%02x" % tuple(enc(sum(MAT[k][i][j] * l[j] for j in range(3))) for i in range(3))
def Y(h): r, g, b = [lin(c) for c in rgb(h)]; return 0.2126 * r + 0.7152 * g + 0.0722 * b
def lab(h):
    r, g, b = [lin(c) for c in rgb(h)]
    X = (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047; Yv = 0.2126 * r + 0.7152 * g + 0.0722 * b; Z = (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883
    f = lambda t: t ** (1 / 3) if t > 216 / 24389 else (24389 / 27 * t + 16) / 116
    return [116 * f(Yv) - 16, 500 * (f(X) - f(Yv)), 200 * (f(Yv) - f(Z))]
def dE(a, b): return round(math.dist(lab(a), lab(b)), 1)
def CR(a, b): ya, yb = sorted([Y(a), Y(b)]); return round((yb + 0.05) / (ya + 0.05), 2)
cvd = {"colours": {}, "pairs": {}}
for n, h in {**COL, **REF}.items():
    cvd["colours"][n] = {"hex": h, "L*": round(lab(h)[0], 1), "protan": sim(h, "protan"), "deutan": sim(h, "deutan"),
                         "L*_protan": round(lab(sim(h, "protan"))[0], 1), "L*_deutan": round(lab(sim(h, "deutan"))[0], 1)}
names = list(COL)
pairs = [(names[i], names[j]) for i in range(4) for j in range(i + 1, 4)] + [(n, r) for n in names for r in REF]
for a, b in pairs:
    ha, hb = {**COL, **REF}[a], {**COL, **REF}[b]
    cvd["pairs"]["%s-%s" % (a, b)] = {"dL*": round(abs(lab(ha)[0] - lab(hb)[0]), 1), "contrast": CR(ha, hb),
                                      "dE_normal": dE(ha, hb), "dE_protan": dE(sim(ha, "protan"), sim(hb, "protan")),
                                      "dE_deutan": dE(sim(ha, "deutan"), sim(hb, "deutan"))}
json.dump(cvd, open(os.path.join(D, "mock/cvd-b3.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
for n, v in cvd["colours"].items(): print(n, v)
for k, v in cvd["pairs"].items(): print(k, v)

# ---- board ----
TW1, TH1 = int(1920 * 0.4), int(1080 * 0.4)
TW2, TH2 = int(1280 * 0.5), int(820 * 0.5)
M, G, TITLE_H, ROWLAB_H = 24, 24, 56, 32
Wb = M + 3 * TW1 + 2 * G + M
Hb = TITLE_H + 2 * (ROWLAB_H + max(TH1, TH2) + G) + 110
im = Image.new("RGB", (Wb, Hb), BG); d = ImageDraw.Draw(im)
d.text((M, 14), "정보 보기 B3 — 신호등 4색을 행복도 · 오염 · 소방 범위 보기에 적용한 시험 (사용자 결정 2026-12-10)", font=F(22, True), fill=INK)
def row(y0, sizekey, folder, TW, TH, label):
    W0, H0 = map(int, sizekey.split("x"))
    d.text((M, y0), "%s (자체 검사 %d건 / 3장)" % (label, sum(len(SC["%d-s%s-B3" % (W0, s)]["issues"]) for s in "456")), font=F(18, True), fill=ACC)
    for i, s in enumerate("456"):
        x = M + i * (TW1 + G)
        shot = Image.open(os.path.join(folder, "s%s-B3.png" % s)).convert("RGB").resize((TW, TH), Image.LANCZOS)
        d.text((x, y0 + ROWLAB_H), "장면 %s · %s" % (s, rows[s]), font=F(14), fill=INK)
        im.paste(shot, (x, y0 + ROWLAB_H + 20))
        d.rectangle([x - 1, y0 + ROWLAB_H + 19, x + TW, y0 + ROWLAB_H + 20 + TH], outline=LINE)
row(TITLE_H + 8, "1920x1080", D, TW1, TH1, "1920×1080")
row(TITLE_H + 8 + ROWLAB_H + 20 + TH1 + G, "1280x820", os.path.join(D, "mock/w1280"), TW2, TH2, "1280×820 (기본 창)")
y = Hb - 70
notes = ["칠은 불투명. 칠 위에 캡처의 도로·건물 픽셀만 다시 얹음(이진 알파 0/255) → 건물·도로가 칠 위로 보임. 정보 보기 중 차는 캡처에서 지움.",
         "칠 값(행복도 24채, 오염원 3곳, 소방서 1곳, 축척)은 시안용 가정값. 단계 경계는 코드 값 범위(행복 0~100, 오염 0~15, 거리 점수 10~5/0)를 따름."]
for j, n in enumerate(notes): d.text((M, y + j * 24), n, font=F(15), fill=INK)
im.save(os.path.join(D, "board-B3.png"))
print("saved board-B3.png", im.size)
