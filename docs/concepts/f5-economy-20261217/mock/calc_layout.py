"""F5 mockups -> mock/layout.js. All money numbers in the mockups come from here (temporary values, M-xxx: user to confirm).

Contract model drawn (recommendation, NOT confirmed by the user): 'regular supply contract'
  neighbour + good + buy/sell + fixed amount per month + fixed unit price at signing; cancel any time, penalty = 1 month's amount.
Unit price (ECONOMY_LOOP_SPEC_KO.md 5-1): buy = base x 1.1 (sells cheaply) or x 1.4 (normal); sell = base x 0.9 (goods they buy).
Electricity / water (NEIGHBOR_TOWNS_KO.md: every neighbour buys and sells them): assumed buy x 1.4, sell x 0.9 for all four.
Base prices (doth per unit / MWh / 1,000 m3) are placeholders.
Geometry (probe.py on the real captures):
  budget window panel (24,20)-(1895,967) at 1920, (24,20)-(1255,707) at 1280 (budget_window.gd:51 offsets 24/20/-24/-112);
  tabs x 43..162, y 34+60i, h 54 (budget_window.gd:53-55 width 120, min height 52, separation 8); divider x 184; main x 206.
  dock top 884 (1920) / 624 (1280) on the city captures; dock money group x 833..1086, y 1000..1061 (1920) = -320/-260 at 1280.
"""
import json
D = r"D:/project/simcity-e5e-merge/docs/concepts/f5-economy-20261217/mock"
GOODS = [("food", "식량", "", 4.0), ("coal", "석탄", "", 6.0), ("oil", "석유", "", 9.0), ("med", "의료품", "", 20.0),
         ("appl", "가전", "", 35.0), ("lux", "사치품", "", 60.0), ("power", "전기", "MWh", 40.0), ("water", "물", "천m³", 12.0)]
G = {g[0]: g for g in GOODS}
NEIGH = [
 {"id": "bright", "name": "Brightvale", "clock": "1시", "kind": "엄청 발전", "pop": 24600, "state": "호황", "health": 91, "rel": 58,
  "special": ["med", "appl"], "cheap": ["med", "appl", "lux"], "normal": ["food"], "buys": ["food"], "events": []},
 {"id": "kind", "name": "Kindbrook", "clock": "5시", "kind": "발전", "pop": 9800, "state": "안정", "health": 77, "rel": 66,
  "special": ["appl", "med"], "cheap": ["appl", "med"], "normal": ["food", "lux"], "buys": ["food"], "events": []},
 {"id": "iron", "name": "Ironfield", "clock": "7시", "kind": "비슷 A", "pop": 4120, "state": "안정", "health": 64, "rel": 72,
  "special": ["food", "coal"], "cheap": ["food", "coal"], "normal": ["oil", "med"], "buys": ["appl"],
  "events": [{"t": "warn", "text": "광산 노후화", "sub": "석탄 중단 위험 · 1~2달"}]},
 {"id": "fair", "name": "Fairwater", "clock": "11시", "kind": "비슷 B", "pop": 3950, "state": "침체", "health": 41, "rel": 55,
  "special": ["food", "oil"], "cheap": ["food", "oil"], "normal": ["coal", "med"], "buys": ["appl"],
  "events": [{"t": "warn", "text": "흉년", "sub": "식량 단가 상승 · 2달"}]}]
N = {n["id"]: n for n in NEIGH}
OUR_POP = 3120
OUR_USE = {"food": 420, "coal": 150, "oil": 160, "med": 60, "power": 0}   # our monthly use (dependency %)

def price(nid, good, side):
    n = N[nid]; base = G[good][3]
    if side == "buy":
        if good in ("power", "water"): return round(base * 1.4, 1)
        if good in n["cheap"]: return round(base * 1.1, 1)
        if good in n["normal"]: return round(base * 1.4, 1)
        return None
    if good in ("power", "water") or good in n["buys"]: return round(base * 0.9, 1)
    return None

CONTRACTS = [("iron", "food", "buy", 300), ("iron", "coal", "buy", 80), ("fair", "oil", "buy", 120),
             ("bright", "med", "buy", 40), ("kind", "power", "sell", 30)]
contracts = []
for nid, g, side, q in CONTRACTS:
    p = price(nid, g, side); assert p is not None, (nid, g, side)
    amt = round(p * q); contracts.append({"n": nid, "name": N[nid]["name"], "g": g, "gn": G[g][1], "unit": G[g][2], "side": side,
                                          "q": q, "p": p, "amt": amt, "penalty": amt})
spend = sum(c["amt"] for c in contracts if c["side"] == "buy"); earn = sum(c["amt"] for c in contracts if c["side"] == "sell")
net = earn - spend
# draft contract being signed in every s1 variant: Fairwater coal, buy 100/month
DRAFT = {"n": "fair", "name": "Fairwater", "g": "coal", "gn": "석탄", "side": "buy", "q": 100, "p": price("fair", "coal", "buy")}
DRAFT["amt"] = round(DRAFT["p"] * DRAFT["q"])
CANCEL = 1   # index of the contract whose cancel confirm is open (Ironfield coal)
# per-neighbour dependency (share of our monthly use bought from one neighbour); > 60% = dependent
dep = {}
for c in contracts:
    if c["side"] == "buy" and OUR_USE.get(c["g"]):
        dep.setdefault(c["n"], []).append({"g": c["gn"], "pct": round(100 * c["q"] / OUR_USE[c["g"]])})
for n in NEIGH:
    n["deals"] = [c for c in contracts if c["n"] == n["id"]]
    n["dep"] = [d for d in dep.get(n["id"], []) if d["pct"] > 60]
    n["offers"] = ([{"g": g, "gn": G[g][1], "side": "buy", "p": price(n["id"], g, "buy")} for g in n["cheap"] if not any(c["g"] == g and c["side"] == "buy" for c in n["deals"])] +
                   [{"g": g, "gn": G[g][1], "side": "sell", "p": price(n["id"], g, "sell")} for g in n["buys"]])[:3]
# matrix for s1-C: price per (good, neighbour, side)
matrix = {side: [[price(n["id"], g[0], side) for n in NEIGH] for g in GOODS] for side in ("buy", "sell")}
assert N["iron"]["dep"] and N["iron"]["dep"][0]["pct"] == 71, N["iron"]["dep"]

# ---- bankruptcy (LOAN_RULES_KO.md 30-36: 3 months negative = warning, 6 = bankrupt) ----
funds0, months, f = 1596, [], 1596
loan, limit = 112400, 50000 + OUR_POP * 20
for i in range(1, 7):
    f = f + net - 120 * i - 280          # trade net + growing interest + other deficit (placeholder)
    months.append(f)
assert all(m < 0 for m in months)
BANK = {"months": months, "funds": months[-1], "warn_funds": months[2], "loan": limit, "limit": limit, "monthly": net - 120 * 6 - 280,
        "pop": OUR_POP, "date_warn": "1년 4일", "date_bank": "1년 7일",
        "saves": [{"name": "자동 저장", "date": "1년 6일"}, {"name": "자동 저장", "date": "1년 3일"}, {"name": "내 도시 1", "date": "1년 2일"}]}

# s3 inset crops of the undimmed capture (prep_bg.py cuts the same rects): A = dock centre (money), B = top centre, C = dock right (budget button)
CROPS = {1920: {"A": [560, 990, 800, 84], "B": [560, 0, 800, 100], "C": [1120, 990, 800, 84]},
         1280: {"A": [240, 730, 700, 84], "B": [290, 0, 700, 100], "C": [580, 730, 700, 84]}}
sizes = {}
for key in ("1920x1080", "1280x820"):
    W, H = map(int, key.split("x")); small = W == 1280
    top = 884 if not small else 624
    pb = 967 if not small else 707                         # budget panel bottom border
    S = {"W": W, "H": H, "dock_top": top,
         "budget": {"panel": [24, 20, W - 48, pb - 20 + 1], "tabs": [[43, 34 + 60 * i, 120, 54] for i in range(4)],
                    "navcover": [38, 28, 140, 250], "main": [204, 30, W - 24 - 18 - 204 + 1, pb - 14 - 30 - 1], "tag_y": pb + 6},
         "money": {"erase": [826 - (320 if small else 0), 1022 - (260 if small else 0), 274, 46],
                   "pop": [833 - (320 if small else 0), 1026 - (260 if small else 0)], "cash": [899 - (320 if small else 0), 1022 - (260 if small else 0)]}}
    # s2: neighbour placeholder (dashed, no art) + panels
    town = {"A": [40, 560, 220, 150], "B": [40, 560, 220, 150], "C": [40, 360, 220, 150]} if not small else \
           {"A": [16, 380, 200, 140], "B": [16, 380, 200, 140], "C": [16, 96, 200, 140]}
    s2 = {"town": town,
          "A": [W - 16 - (500 if not small else 440), 16, 500 if not small else 440, top - 28],
          "B": [300, 250, 560, 470] if not small else [240, 136, 520, 470],
          "C": [16, top - 12 - (300 if not small else 330), W - 32, 300 if not small else 330]}
    for v in "ABC":
        r = s2[v]; assert r[0] >= 0 and r[1] >= 0 and r[0] + r[2] <= W and r[1] + r[3] <= top - 8, (key, v, r)
        t = town[v]; assert t[0] + t[2] <= r[0] or t[1] + t[3] <= r[1] or t[0] >= r[0] + r[2] or t[1] >= r[1] + r[3], (key, v, "town hidden")
    S["s2"] = s2
    # s3: inset = 1:1 crop of the undimmed capture showing the 3-month warning
    S["s3"] = {"crop": CROPS[W], "inset": [16, 60],
               "A": [W // 2 - 330, (H - 470) // 2 + (40 if small else 0), 660, 470],
               "B": [W - 600, 0, 600, H] if not small else [W - 540, 0, 540, H],
               "C": [0, H - 380, W, 380]}
    sizes[key] = S
    print(key, "budget main", S["budget"]["main"], "s2", {v: s2[v] for v in "ABC"})
out = {"sizes": sizes, "goods": [{"id": g[0], "n": g[1], "u": g[2], "base": g[3]} for g in GOODS], "neigh": NEIGH, "contracts": contracts,
       "spend": spend, "earn": earn, "net": net, "draft": DRAFT, "cancel": CANCEL, "matrix": matrix, "bank": BANK, "our_pop": OUR_POP}
print("contracts", [(c["name"], c["gn"], c["side"], c["q"], c["p"], c["amt"]) for c in contracts])
print("spend", spend, "earn", earn, "net", net, "draft", DRAFT, "dep", {n["name"]: n["dep"] for n in NEIGH})
print("bank", BANK["months"], "monthly", BANK["monthly"], "loan", BANK["loan"])
with open(D + "/layout.js", "w", encoding="utf-8") as fh:
    fh.write("/* generated by calc_layout.py */\nwindow.LAYOUT=" + json.dumps(out, ensure_ascii=False) + ";\n")
json.dump({"contracts": contracts, "spend": spend, "earn": earn, "net": net, "draft": DRAFT, "bank": BANK}, open(D + "/numbers.json", "w", encoding="utf-8"), ensure_ascii=False, indent=1)
