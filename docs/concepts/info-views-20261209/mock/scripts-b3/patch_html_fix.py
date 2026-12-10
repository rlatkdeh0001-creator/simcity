"""B3 review fix: add s=5b and smooth (non-crisp) paint edges for s5/s5b/s6 in mockups.html (s4 keeps crispEdges)."""
P = r"D:/project/simcity/docs/concepts/info-views-20261209/mockups.html"
s = open(P, encoding="utf-8").read()
R = [
("(isB3?['4','5','6']:['1','2','3'])", "(isB3?['4','5','5b','6']:['1','2','3'])"),
("'5':'오염 보기 켬','6':'소방 범위 보기 켬'};", "'5':'오염 보기 켬','5b':'오염 보기 켬 · 도로 둘레만 칠','6':'소방 범위 보기 켬'};"),
("if(isB3){m='<g shape-rendering=\"crispEdges\" fill=", "if(isB3){m='<g shape-rendering=\"'+(sc==='4'?'crispEdges':'geometricPrecision')+'\" fill="),
]
for a, b in R:
    n = s.count(a)
    assert n == 1, (n, a[:60])
    s = s.replace(a, b)
open(P, "w", encoding="utf-8", newline="\n").write(s)
print("patched", len(R))
