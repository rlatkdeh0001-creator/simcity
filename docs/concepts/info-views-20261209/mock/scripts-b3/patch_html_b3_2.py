"""B3-2: mockups.html B3 branch only - per-scene cut-out layer (L.objs) and legend swatches by scene level list (S.lv)."""
P = r"D:/project/simcity/docs/concepts/info-views-20261209/mockups.html"
s = open(P, encoding="utf-8").read()
R = [
("fill=\"'+N.colors[i]+'\" stroke=\"#edf4f5\" stroke-width=\"2\"/></svg>", "fill=\"'+N.colors[S.lv?S.lv[i]:i]+'\" stroke=\"#edf4f5\" stroke-width=\"2\"/></svg>"),
("ob.src='mock/'+L.obj;", "ob.src='mock/'+((L.objs&&L.objs[sc])||L.obj);"),
("// B3: opaque paint on lots / ground, then the capture's own roads+houses (binary-alpha cut-out) above it",
 "// B3: opaque paint on lots / ground (s6: also the road bands), then the capture's cut-out (binary alpha) above it;\n// s6 uses a houses-only cut-out so the road bands stay visible and the houses stay on top"),
("// B3 legend: 4 traffic-light swatches (same colours as the map paint), short labels only",
 "// B3 legend: traffic-light swatches (same colours as the map paint; S.lv = level per row), short labels only"),
]
for a, b in R:
    n = s.count(a)
    assert n == 1, (n, a[:60])
    s = s.replace(a, b)
open(P, "w", encoding="utf-8", newline="\n").write(s)
print("patched", len(R))
