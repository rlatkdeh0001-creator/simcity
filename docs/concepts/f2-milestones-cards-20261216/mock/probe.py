"""Probe: thumbnail paths/sizes for the facilities shown, and dock/drawer pixels of the base captures."""
import json, os
from PIL import Image
G = r"D:/project/simcity-e5e-merge/cities_do"
man = json.load(open(G + "/assets/ui/thumbnails/manifest.json", encoding="utf-8"))
for k in ["elementary-school", "high-school", "technical-college", "university", "power-coal", "waste-incinerator", "water-water-tower"]:
    e = man.get(k, {})
    p = e.get("thumbnail", "")
    fp = G + "/" + p.replace("res://", "") if p else ""
    sz = Image.open(fp).size if fp and os.path.exists(fp) else None
    print(k, p, sz)
cat = json.load(open(G + "/assets/services/catalog.json", encoding="utf-8"))["facilities"]
for e in cat:
    if e["id"] in ("elementary-school", "high-school", "technical-college", "university"):
        print(e["id"], e.get("name"))
for f in ["assets/economy/public_facilities.json"]:
    d = json.load(open(G + "/" + f, encoding="utf-8"))["facilities"]
    for e in d:
        if e["id"] in ("elementary-school", "high-school", "technical-college", "university", "power-coal", "waste-incinerator", "water-water-tower"):
            print("eco", e["id"], {k: v for k, v in e.items() if k in ("price", "upkeep", "unlock_default", "catalog")})
F1 = r"D:/project/simcity/docs/concepts/f1-unlock-map-20261215/mock"
for n in ["bg-s2-A-1920.png", "bg-s2-A-1280.png"]:
    im = Image.open(F1 + "/" + n).convert("RGB")
    print(n, im.size, [im.getpixel((40, y)) for y in (880, 884, 888)] if im.size[1] == 1080 else [im.getpixel((40, y)) for y in (620, 624, 628)])
s = Image.open(r"D:/project/simcity-f1-map/artifacts/f1-map-20261215/01-start.png").convert("RGB")
print("01-start", s.size, [s.getpixel((40, y)) for y in (880, 884, 888)], s.getpixel((10, 10)), s.getpixel((1900, 10)))
