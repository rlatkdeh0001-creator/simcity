"""Probe the real captures used as F5 backgrounds (budget window frame + dock money label). Prints geometry only."""
from PIL import Image
F4 = r"D:/tools/validation/f4-waste"
F2 = r"D:/project/simcity-e5e-merge/docs/concepts/f2-milestones-cards-20261216/mock"
def runs(im, y, x0, x1):
    out, prev, start = [], None, x0
    for x in range(x0, x1):
        p = im.getpixel((x, y))
        if p != prev:
            if prev is not None and x - start >= 1: out.append((start, x - 1, prev))
            prev, start = p, x
    out.append((start, x1 - 1, prev)); return out
def vruns(im, x, y0, y1):
    out, prev, start = [], None, y0
    for y in range(y0, y1):
        p = im.getpixel((x, y))
        if p != prev:
            if prev is not None: out.append((start, y - 1, prev))
            prev, start = p, y
    out.append((start, y1 - 1, prev)); return out
def short(rs, minlen=3): return [r for r in rs if r[1] - r[0] + 1 >= minlen]
for name, path in (("budget1920", F4 + "/budget.png"), ("policy1280", r"D:/tools/validation/f2-policy-fix/policy-1280.png"),
                   ("policy1920", r"D:/tools/validation/f2-policy-fix/policy-1920.png")):
    im = Image.open(path).convert("RGB"); W, H = im.size; print("==", name, im.size)
    print(" row y=400 x0..260:", short(runs(im, 400, 0, 260)))
    print(" row y=400 right:", short(runs(im, 400, W - 80, W)))
    print(" col x=100 y0..330:", short(vruns(im, 100, 0, 330)))
    print(" col x=600 bottom:", short(vruns(im, 600, H - 400, H), 2))
for w in (1920, 1280):
    im = Image.open(F2 + "/bg-city-%d.png" % w).convert("RGB"); W, H = im.size
    top = 884 if w == 1920 else 624
    print("== bg-city", w, im.size, "dock px", im.getpixel((40, top + 4)))
    xs, ys = [], []
    for y in range(top + 100, H - 2):
        for x in range(W // 2 - 400, W // 2 + 400):
            r, g, b = im.getpixel((x, y))
            if r + g + b > 300: xs.append(x); ys.append(y)
    print(" bright text box centre band:", min(xs), min(ys), max(xs), max(ys))
    # cluster columns
    cols = sorted(set(xs)); groups = []; s = cols[0]; p = cols[0]
    for c in cols[1:]:
        if c - p > 14: groups.append((s, p)); s = c
        p = c
    groups.append((s, p)); print(" x groups:", groups)
    for (a, b) in groups:
        yy = [ys[i] for i in range(len(xs)) if a <= xs[i] <= b]; print("   ", a, b, min(yy), max(yy))
