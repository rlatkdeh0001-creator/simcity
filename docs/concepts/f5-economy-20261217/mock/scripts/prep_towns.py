"""s2-A neighbour-town silhouettes (no drawn art): building shapes cut from a REAL capture, filled with one palette colour.
Source shapes: info-views-20261209/mock/obj-b3-1920.png = houses-only cut-out (alpha 0/255) of the renderer-compare city.png
capture at zoom 0.9 (same city as bg-s2). Each connected component = one real building outline.
Map edge (measured on bg-s2-1920 by probe_s2.py): outside colour (23,35,48); diamond edges at 1920
  11 o'clock x = 569 - 2y | 1 o'clock x = 1350 + 2y | 7 o'clock x = 2y - 1169 | 5 o'clock x = 3088 - 2y ; dock top 884.
Stamps real building masks on a 2:1 iso lattice in each outside area (street gaps every 4th line); bigger/taller real buildings
and denser for more developed towns (1 = 엄청 발전, 5 = 발전, 7/11 = 비슷). Fill #38515e, selected town (7, Ironfield) gets a
3 px #36b7ff ring. 1280: the 1920 map cropped at (0,260) so the 7 o'clock outside is on screen, + the real 1280 dock rows.
Outputs mock/town-s2-W.png (RGBA, alpha 0/255 asserted), mock/bg-s2a-W.png, mock/towns.js.
"""
import json, random
from PIL import Image, ImageFilter
M = r"D:/project/simcity-e5e-merge/docs/concepts/f5-economy-20261217/mock"
IV = r"D:/project/simcity-e5e-merge/docs/concepts/info-views-20261209/mock"
SIL, ACC = (56, 81, 94), (54, 183, 255)
TOP = 884
bg = Image.open(M + "/bg-s2-1920.png").convert("RGB")
OUT = (23, 35, 48)
assert bg.getpixel((5, 5)) == OUT and bg.getpixel((5, 870)) == OUT
def side(x, y, m=0):
    if y >= TOP - 6: return None
    if x < 569 - 2 * y - m: return 11
    if x > 1350 + 2 * y + m: return 1
    if x < 2 * y - 1169 - m: return 7
    if x > 3088 - 2 * y + m: return 5
    return None
# sanity: the formula matches the capture (outside colour) on a sample grid
bad = 0
for y in range(0, TOP - 10, 7):
    for x in range(0, 1920, 7):
        s = side(x, y, 0); c = bg.getpixel((x, y)); o = sum(abs(c[i] - OUT[i]) for i in range(3)) < 12
        if (s is not None) != o and side(x, y, 4) == side(x, y, -4): bad += 1
print("edge formula mismatches (away from the edge line):", bad); assert bad < 40
# ---- building components from the real cut-out ----
a = Image.open(IV + "/obj-b3-1920.png").convert("RGBA").getchannel("A")
W0, H0 = a.size; A = bytearray(a.tobytes()); assert set(A) <= {0, 255}
seen = bytearray(len(A)); comps = []
for i in range(len(A)):
    if A[i] and not seen[i]:
        st = [i]; seen[i] = 1; px = []
        while st:
            k = st.pop(); px.append(k); x, y = k % W0, k // W0
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if 0 <= nx < W0 and 0 <= ny < H0:
                    j = ny * W0 + nx
                    if A[j] and not seen[j]: seen[j] = 1; st.append(j)
        xs = [k % W0 for k in px]; ys = [k // W0 for k in px]
        x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
        w, h = x1 - x0 + 1, y1 - y0 + 1
        # skip flat lot/slab pieces (not a standing building) and fill interior holes (windows/roof gaps cut out as ground)
        if len(px) > 250 and 18 <= w <= 80 and h >= 20 and h >= 0.55 * w:
            g = [[0] * (w + 2) for _ in range(h + 2)]
            for x, y in zip(xs, ys): g[y - y0 + 1][x - x0 + 1] = 1
            st = [(0, 0)]; g[0][0] = 2
            while st:
                cx, cy = st.pop()
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = cx + dx, cy + dy
                    if 0 <= nx < w + 2 and 0 <= ny < h + 2 and g[ny][nx] == 0: g[ny][nx] = 2; st.append((nx, ny))
            full = [(gx - 1 + x0, gy - 1 + y0) for gy in range(h + 2) for gx in range(w + 2) if g[gy][gx] != 2]
            comps.append({"pts": [(x - (x0 + x1) // 2, y - y1) for x, y in full], "w": w, "h": h, "n": len(full)})
comps.sort(key=lambda c: -c["h"])
print("components", len(comps), "heights", [c["h"] for c in comps])
nT = max(3, len(comps) // 3)
TALL, MID, SMALL = comps[:nT], comps[nT // 2: nT * 2], comps[nT:]
LEVEL = {1: (TALL, 0.95), 5: (TALL + MID, 0.85), 7: (MID + SMALL, 0.75), 11: (MID + SMALL, 0.75)}
# ---- stamp on the iso lattice ----
mask = {k: bytearray(1920 * TOP) for k in (1, 5, 7, 11)}
rnd = random.Random(5)
pts = []
for i in range(-80, 80):
    for j in range(-80, 80):
        if i % 4 == 0 or j % 4 == 0: continue            # street gaps
        x, y = 960 + i * 28 + j * 28, 440 + i * 14 - j * 14
        if 0 <= x < 1920 and 0 <= y < TOP: pts.append((y, x))
pts.sort()
cnt = {1: 0, 5: 0, 7: 0, 11: 0}
for y, x in pts:
    s = side(x, y, 30)
    if s is None: continue
    pool, dens = LEVEL[s]
    if rnd.random() > dens: continue
    c = pool[rnd.randrange(len(pool))]
    ok = all(0 <= x + dx < 1920 and 0 <= y + dy and side(x + dx, y + dy, 8) == s for dx, dy in c["pts"])
    if not ok: continue
    m = mask[s]
    for dx, dy in c["pts"]: m[(y + dy) * 1920 + x + dx] = 1
    cnt[s] += 1
print("buildings stamped", cnt)
# ---- compose layer ----
lay = Image.new("RGBA", (1920, 1080), (0, 0, 0, 0)); P = lay.load()
union = bytearray(1920 * TOP)
for s, m in mask.items():
    for k in range(len(m)):
        if m[k]: union[k] = 1
sel = Image.frombytes("L", (1920, TOP), bytes(255 if v else 0 for v in mask[7]))
ring = sel.filter(ImageFilter.MaxFilter(7)); R = ring.load()
for y in range(TOP):
    for x in range(1920):
        k = y * 1920 + x
        if union[k]: P[x, y] = SIL + (255,)
        elif R[x, y]: P[x, y] = ACC + (255,)
al = set(lay.getchannel("A").tobytes()); assert al <= {0, 255}, al
lay.save(M + "/town-s2-1920.png")
bb = ring.getbbox(); print("Ironfield ring bbox 1920", bb)
bg.save(M + "/bg-s2a-1920.png")
# 1280: map crop at (0,260) + real 1280 dock
OX, OY = 0, 260
b12 = Image.open(M + "/bg-s2-1280.png").convert("RGB")
nb = Image.new("RGB", (1280, 820)); nb.paste(bg.crop((OX, OY, OX + 1280, OY + 624)), (0, 0)); nb.paste(b12.crop((0, 624, 1280, 820)), (0, 624))
nb.save(M + "/bg-s2a-1280.png")
l12 = Image.new("RGBA", (1280, 820), (0, 0, 0, 0)); l12.paste(lay.crop((OX, OY, OX + 1280, OY + 624)), (0, 0))
assert set(l12.getchannel("A").tobytes()) <= {0, 255}
l12.save(M + "/town-s2-1280.png")
T = {"1920x1080": {"sel": [bb[0], bb[1], bb[2] - bb[0], bb[3] - bb[1]]},
     "1280x820": {"sel": [bb[0] - OX, bb[1] - OY, bb[2] - bb[0], min(bb[3] - OY, 624) - (bb[1] - OY)]}, "count": cnt}
open(M + "/towns.js", "w", encoding="utf-8").write("/* generated by prep_towns.py */\nwindow.TOWNS=" + json.dumps(T) + ";\n")
print(T)
