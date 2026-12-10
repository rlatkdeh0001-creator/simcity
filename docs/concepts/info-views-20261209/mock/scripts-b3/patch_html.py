"""Add v=B3 (s=4|5|6) to mockups.html with exact-string replacements (each must match once)."""
P = r"D:/project/simcity/docs/concepts/info-views-20261209/mockups.html"
s = open(P, encoding="utf-8").read()
R = [
("var v=(q.get('v')||'A').toUpperCase();if(['A','B','C','B2'].indexOf(v)<0)v='A';\nvar sc=q.get('s');if(['1','2','3'].indexOf(sc)<0)sc='1';",
 "var v=(q.get('v')||'A').toUpperCase();if(['A','B','C','B2','B3'].indexOf(v)<0)v='A';\nvar isB3=(v==='B3');\nvar sc=q.get('s');if((isB3?['4','5','6']:['1','2','3']).indexOf(sc)<0)sc=isB3?'4':'1';"),
("var L=isB2?LAYOUT_B2.sizes[key]:LAYOUT.sizes[key],O=L[v],N=isB2?window.NUM_B2:window.NUM,TOP=L.dock_top;",
 "var L=isB3?LAYOUT_B3.sizes[key]:isB2?LAYOUT_B2.sizes[key]:LAYOUT.sizes[key],O=L[v],N=isB3?window.NUM_B3:isB2?window.NUM_B2:window.NUM,TOP=L.dock_top;"),
("B2:'B2 오른쪽 세로 막대(수정안)'};", "B2:'B2 오른쪽 세로 막대(수정안)',B3:'B3 신호등 색 시험'};"),
("'3':'문제 알림 · ‘화재 발생’ 누름'};", "'3':'문제 알림 · ‘화재 발생’ 누름','4':'행복도 보기 켬','5':'오염 보기 켬','6':'소방 범위 보기 켬'};"),
("var SEL=N.selected_view,on2=(sc==='2'),h='';", "var SEL=isB3?N.scenes[sc].view:N.selected_view,on2=(sc==='2'||isB3),h='';"),
("// ---- alerts: problem notices only",
 "// B3 legend: 4 traffic-light swatches (same colours as the map paint), short labels only\n"
 "function legendB3(R){var S=N.scenes[sc],s='<div class=\"t h2\" style=\"left:14px;top:10px\">'+S.title+'</div>';\n"
 " S.labels.forEach(function(lb,i){var y=48+i*48;s+='<div class=\"t\" style=\"left:14px;top:'+(y+14)+'px;height:20px;width:56px\"><svg class=\"ic\" width=\"56\" height=\"20\" viewBox=\"0 0 56 20\"><rect x=\"0\" y=\"0\" width=\"56\" height=\"20\" fill=\"'+N.colors[i]+'\" stroke=\"#edf4f5\" stroke-width=\"2\"/></svg></div><div class=\"t lab\" style=\"left:84px;top:'+(y+11)+'px;width:132px\">'+lb+'</div>'});\n"
 " return top('pnl',R,s,'legend')}\n"
 "// ---- alerts: problem notices only"),
("if(v==='B'||v==='B2'){var B=O.bar,bi='';", "if(v==='B'||v==='B2'||v==='B3'){var B=O.bar,bi='';"),
(" if(on2)h+=legendCol(O.legend);\n if(sc==='3')h+=alerts(O.alerts)}\nif(v==='C')",
 " if(isB3)h+=legendB3(O.legends[sc]);else if(on2)h+=legendCol(O.legend);\n if(sc==='3')h+=alerts(O.alerts)}\nif(v==='C')"),
("var tg='<b>'+VN[v]+'</b>'+SCN[sc]+' · HTML 시안 · 점선 칸 = 자리표시';",
 "var tg='<b>'+VN[v]+'</b>'+SCN[sc]+' · HTML 시안 · '+(isB3?'칠 값은 시안용 가정값 · ':'')+'점선 칸 = 자리표시';"),
("map.innerHTML=m;",
 "// B3: opaque paint on lots / ground, then the capture's own roads+houses (binary-alpha cut-out) above it\n"
 "if(isB3){m='<g shape-rendering=\"crispEdges\" fill=\"'+N.colors[0]+'\">';L.paint[sc].forEach(function(p){m+='<polygon points=\"'+p.pts.map(function(q){return q.join(',')}).join(' ')+'\" fill=\"'+N.colors[p.lv]+'\"/>'});m+='</g>';\n"
 " var ob=document.getElementById('obj');ob.src='mock/'+L.obj;ob.style.display='block';\n"
 " var mt=document.getElementById('mapTop');mt.setAttribute('width',W);mt.setAttribute('height',H);mt.setAttribute('viewBox','0 0 '+W+' '+H);\n"
 " if(sc==='6'){var stn=L.station,c=stn.c;mt.innerHTML='<polygon points=\"'+stn.pts.map(function(q){return q.join(',')}).join(' ')+'\" fill=\"#142b37\" stroke=\"#edf4f5\" stroke-width=\"2\"/><g transform=\"translate('+(c[0]-11)+','+(c[1]-11)+') scale(0.92)\" fill=\"#edf4f5\">'+IC.fire+'</g>'}}\n"
 "map.innerHTML=m;"),
("function okcCong(c,e){return okc(c)||(isB2&&", "function okcCong(c,e){return okc(c)||((isB2||isB3)&&"),
("document.querySelectorAll('#ui *, #map *').forEach(", "document.querySelectorAll('#ui *, #map *, #mapTop *').forEach("),
("document.querySelectorAll('#map polygon, #map line')", "document.querySelectorAll('#map polygon, #map line, #mapTop polygon')"),
(" document.getElementById('selfcheck').textContent=",
 " if(isB3){var ob=document.getElementById('obj');if(parseFloat(getComputedStyle(ob).opacity)<1||ob.naturalWidth!==W||ob.naturalHeight!==H)issues.push('obj layer '+ob.naturalWidth+'x'+ob.naturalHeight)}\n"
 " document.getElementById('selfcheck').textContent="),
("document.fonts.ready.then(function(){setTimeout(check,150)});",
 "(isB3?Promise.all([document.fonts.ready,document.getElementById('obj').decode()]):document.fonts.ready).then(function(){setTimeout(check,150)});"),
]
for a, b in R:
    n = s.count(a)
    assert n == 1, (n, a[:60])
    s = s.replace(a, b)
open(P, "w", encoding="utf-8", newline="\n").write(s)
print("patched", len(R))
