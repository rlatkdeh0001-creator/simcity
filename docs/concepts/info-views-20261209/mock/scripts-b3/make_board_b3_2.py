"""B3-2: install captures (s5, s6), refresh selfcheck-b3.json, rebuild board-B3.png (s4, s5, s6 x 1920/1280 = 6).
s5b files are kept on disk but are no longer part of the decision, so they are not in the board or the selfcheck."""
import json, os, hashlib, shutil
from PIL import Image, ImageDraw, ImageFont
D = r"D:/project/simcity/docs/concepts/info-views-20261209"
CAP = r"C:/Users/wlgml/AppData/Local/hermes/profiles/cities-claude/cache/scratch/info-views-b3/cap2"
SCP = os.path.join(D, "mock/selfcheck-b3.json")
old = json.load(open(SCP, encoding="utf-8"))
caps = json.load(open(os.path.join(CAP, "captures.json"), encoding="utf-8"))
SCENES = ["4", "5", "6"]
def target(W, s): return os.path.join(D, "s%s-B3.png" % s) if W == 1920 else os.path.join(D, "mock/w1280/s%s-B3.png" % s)
# ---- install new captures (s5, s6); s4 is kept (user: not changed), its page is re-checked ----
for W, H in ((1920, 1080), (1280, 820)):
    for s in ("5", "6"):
        src = os.path.join(CAP, "%d-s%s-B3.png" % (W, s))
        im = Image.open(src); assert im.size == (W, H), (src, im.size)
        assert caps["%d-s%s-B3" % (W, s)]["md5"] == hashlib.md5(open(src, "rb").read()).hexdigest()
        shutil.copy(src, target(W, s))
# ---- selfcheck: page results from the browser run (all 8 pages incl. s4 re-check) ----
SC = {}
for W in (1920, 1280):
    for s in SCENES:
        k = "%d-s%s-B3" % (W, s); c = caps[k]
        assert c["check"] is not None, (k, c["raw"])
        assert c["dims"] == ([1920, 1080] if W == 1920 else [1280, 820]), (k, c["dims"])
        SC[k] = dict(c["check"])
# ---- sizes + distinct md5 (also against B2 captures) ----
hashes = {}
for p in [os.path.join(D, "s%s-B2.png" % s) for s in "123"] + [os.path.join(D, "mock/w1280/s%s-B2.png" % s) for s in "123"] + \
         [os.path.join(D, "s5b-B3.png"), os.path.join(D, "mock/w1280/s5b-B3.png")]:
    hashes[hashlib.md5(open(p, "rb").read()).hexdigest()] = p
for p in [os.path.join(D, "s%s-B3.png" % s) for s in "56"] + [os.path.join(D, "mock/w1280/s%s-B3.png" % s) for s in "56"]:
    assert old["_png"]  # previous run recorded; new captures must differ from them too
prev = {v["md5"] for v in old["_png"].values()} - {old["_png"][k]["md5"] for k in old["_png"] if "-s4-" in k or "-s5b-" in k}
pngs = {}
for W, H in ((1920, 1080), (1280, 820)):
    for s in SCENES:
        p = target(W, s); im = Image.open(p); assert im.size == (W, H), (p, im.size)
        h = hashlib.md5(open(p, "rb").read()).hexdigest()
        assert h not in hashes, (p, hashes.get(h)); hashes[h] = p
        if s != "4": assert h not in prev, (p, "same as the previous B3 capture")
        pngs["%d-s%s-B3" % (W, s)] = {"file": os.path.relpath(p, D).replace("\\", "/"), "size": "%dx%d" % im.size, "md5": h}
        print(pngs["%d-s%s-B3" % (W, s)])
SC["_png"] = pngs
alpha = {}
for n in ("obj-b3-1920.png", "obj-b3-1280.png", "obj-b3v2-1920.png", "obj-b3v2-1280.png", "obj-b3f-1920.png", "obj-b3f-1280.png"):
    a = Image.open(os.path.join(D, "mock", n)).getchannel("A"); alpha[n] = sorted(set(a.getdata()))
    assert alpha[n] == [0, 255], (n, alpha[n])
SC["_object_layer_alpha"] = alpha
SC["_note"] = ("B3-2: s5 (polluted ground only, obj-b3v2) and s6 (road bands, houses-only obj-b3f) recaptured; "
               "s4 PNGs kept (user: unchanged), s4 pages re-checked with the current html; s5b kept on disk, out of the decision")
total = sum(len(v["issues"]) for k, v in SC.items() if not k.startswith("_"))
SC["_total_issues"] = total
json.dump(SC, open(SCP, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print("selfcheck pages", len([k for k in SC if not k.startswith("_")]), "issues", total, "alpha", alpha)
assert total == 0
# ---- board ----
BG, LINE, INK, ACC = "#142b37", "#38515e", "#edf4f5", "#36b7ff"
F = lambda s, b=False: ImageFont.truetype("C:/Windows/Fonts/malgunbd.ttf" if b else "C:/Windows/Fonts/malgun.ttf", s)
rows = {"4": "행복도 · 부지 칠", "5": "오염 · 오염 있는 땅만 칠", "6": "소방 범위 · 도로 자체를 거리 단계로 칠"}
TW1, TH1 = int(1920 * 0.35), int(1080 * 0.35)
TW2, TH2 = int(1280 * 0.5), int(820 * 0.5)
M, G, TITLE_H, ROWLAB_H = 24, 24, 60, 34
Wb = M + 3 * TW1 + 2 * G + M
Hb = TITLE_H + 2 * (ROWLAB_H + 30 + max(TH1, TH2) + G) + 90
im = Image.new("RGB", (Wb, Hb), BG); d = ImageDraw.Draw(im)
d.text((M, 14), "정보 보기 B3-2 — 사용자 결정 반영 (오염 = 오염 있는 곳만, 소방 = 도로를 따라 퍼지는 띠)", font=F(24, True), fill=INK)
def row(y0, W0, TW, TH, label):
    n = sum(len(SC["%d-s%s-B3" % (W0, s)]["issues"]) for s in SCENES)
    d.text((M, y0), "%s (자체 검사 %d건 / 3장)" % (label, n), font=F(20, True), fill=ACC)
    for i, s in enumerate(SCENES):
        x = M + i * (TW1 + G)
        shot = Image.open(target(W0, s)).convert("RGB").resize((TW, TH), Image.LANCZOS)
        d.text((x, y0 + ROWLAB_H), "장면 %s · %s" % (s, rows[s]), font=F(18), fill=INK)
        im.paste(shot, (x, y0 + ROWLAB_H + 30))
        d.rectangle([x - 1, y0 + ROWLAB_H + 29, x + TW, y0 + ROWLAB_H + 30 + TH], outline=LINE)
y1 = TITLE_H + 8
row(y1, 1920, TW1, TH1, "1920×1080")
row(y1 + ROWLAB_H + 30 + TH1 + G, 1280, TW2, TH2, "1280×820 (기본 창)")
y = Hb - 70
notes = ["칠은 불투명. 오염은 직선 거리(HappinessCore.World.cs:188) → 2:1 타원, 오염 없는 땅은 칠하지 않음(노랑·주황·빨강 3단계).",
         "소방은 도로망 최단 거리(:117-136) → 도로 띠를 150/300/450단위에서 잘라 칠함, 교차로 = 마디 단계, 집 부지 = 붙은 도로 지점 단계. 값은 가정값."]
for j, t in enumerate(notes): d.text((M, y + j * 28), t, font=F(18), fill=INK)
im.save(os.path.join(D, "board-B3.png"))
print("saved board-B3.png", im.size)
