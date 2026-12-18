"""Backgrounds for the F5 economy mockups (real Godot captures only, no generated art).
- bg-s1-1920.png : D:/tools/validation/f4-waste/budget.png (real budget window, 1920x1080). The mockup paints its own tab column and
                   content area over the window interior; frame, dimmed map rim and dock stay as captured.
- bg-s1-1280.png : D:/tools/validation/f2-policy-fix/policy-1280.png (real budget window at the 1280x820 default window, policy tab).
- bg-s2-W.png    : f2-milestones-cards-20261216/mock/bg-city-W.png (renderer-compare city.png zoom 0.9; 1280 = crop + real 1280 dock).
- bg-s3-W.png    : same city capture with the dock population/money group filled with the dock colour (16,38,51), so the mockup can
                   draw a negative balance there. No other pixel changed.
- bg-s3dim-W.png : bg-s3 mixed with #142b37 at 0.62, exactly the budget window's opaque shade (budget_window.gd:42-48).
"""
import os, shutil
from PIL import Image, ImageDraw
D = r"D:/project/simcity-e5e-merge/docs/concepts/f5-economy-20261217/mock"
F2 = r"D:/project/simcity-e5e-merge/docs/concepts/f2-milestones-cards-20261216/mock"
DOCK = (16, 38, 51)
CROPS = {1920: {"A": [560, 990, 800, 84], "B": [560, 0, 800, 100], "C": [1120, 990, 800, 84]},   # = calc_layout.py CROPS
         1280: {"A": [240, 730, 700, 84], "B": [290, 0, 700, 100], "C": [580, 730, 700, 84]}}
b1920 = Image.open(r"D:/tools/validation/f4-waste/budget.png").convert("RGB")
b1280 = Image.open(r"D:/tools/validation/f2-policy-fix/policy-1280.png").convert("RGB")
assert b1920.size == (1920, 1080) and b1280.size == (1280, 820)
assert b1920.getpixel((100, 60)) == (54, 183, 255) and b1280.getpixel((100, 240)) == (54, 183, 255)   # selected tab (예산 / 정책)
b1920.save(D + "/bg-s1-1920.png"); b1280.save(D + "/bg-s1-1280.png")
for w, (x, y) in ((1920, (826, 1022)), (1280, (506, 762))):
    city = Image.open(F2 + "/bg-city-%d.png" % w).convert("RGB")
    top = 884 if w == 1920 else 624
    assert city.getpixel((40, top + 4)) == DOCK
    city.save(D + "/bg-s2-%d.png" % w)
    s3 = city.copy(); dr = ImageDraw.Draw(s3)
    # the erase box must sit on plain dock colour at its border (no clipped glyphs)
    for px in range(x - 2, x + 276): assert s3.getpixel((px, y - 2)) == DOCK and s3.getpixel((px, y + 48)) == DOCK, (w, px)
    dr.rectangle([x, y, x + 273, y + 45], fill=DOCK)
    s3.save(D + "/bg-s3-%d.png" % w)
    dim = Image.blend(s3, Image.new("RGB", s3.size, (20, 43, 55)), 0.62)
    dim.save(D + "/bg-s3dim-%d.png" % w)
    for name, r in zip(("dock", "top", "dockR"), (CROPS[w]["A"], CROPS[w]["B"], CROPS[w]["C"])):
        s3.crop((r[0], r[1], r[0] + r[2], r[1] + r[3])).save(D + "/inset-%s-%d.png" % (name, w))
shutil.copyfile(r"D:/project/simcity/docs/concepts/f3-service-events-20261216/mock/fonts.css", D + "/fonts.css")
for f in sorted(os.listdir(D)):
    if f.endswith(".png"): print(f, Image.open(D + "/" + f).size)
