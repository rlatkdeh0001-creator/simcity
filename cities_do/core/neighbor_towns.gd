extends RefCounted
## F5d neighbour towns (NEIGHBOR_TOWNS_KO.md, user choice s2-A revised 2026-12-18).
## Provisional state: seed-based start values and a slow monthly drift (no goods simulation yet).
## Silhouette layout: ONE input format for both real neighbour cities and the development presets,
## an Array of {"along":int,"out":int,"size":int,"storeys":int[,"asset":String]} in edge cells:
## `along` runs along our map edge from its start corner, `out` is the distance away from the edge
## to the lot's near side. A neighbour entry in region_neighbors.json with a "buildings" array of
## that shape is drawn as is; otherwise the development preset generates it from the seed.
const Trade=preload("res://core/trade_contracts.gd")
const Economy=preload("res://core/economy_config.gd")
const EDGES:=["y_min","x_max","y_max","x_min"] # screen 1, 5, 7, 11 o'clock
const STATES:=["붕괴","침체","안정","호황"]
## Warning stage only (events themselves are post-1.0, roadmap 4절 질문 2); no gameplay effect yet.
const EVENTS:=[["발전소 노후화","전기 공급 불안 · 1~2달"],["광산 노후화","석탄 공급 중단 위험 · 1~2달"],["정수장 노후화","물 공급 축소 위험 · 1~2달"],["파업 예고","공급 지연 위험 · 1~2달"]]
const GROWTH:={"highly_developed":[1.5,8000],"developed":[1.0,5000],"peer":[0.5,3000]}
const DEPENDENCY_PERCENT:=60
## Silhouette presets (임시): taller, bigger and denser with development.
const PRESETS:={
	"highly_developed":{"storeys":[8,18],"density":0.95,"big":0.35,"mid":0.6},
	"developed":{"storeys":[4,10],"density":0.85,"big":0.12,"mid":0.55},
	"peer":{"storeys":[1,5],"density":0.75,"big":0.0,"mid":0.45}}
const BLOCK:=8
const STREET:=2
const ROWS:=3
const MARGIN:=2 # cells between our edge and the first lot
static var _defs:Array=[]

static func defs()->Array:
	if _defs.is_empty():
		var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://maps/region_neighbors.json"))
		_defs=data.neighbors
	return _defs

static func def(id:String)->Dictionary:
	for d:Dictionary in defs():
		if d.id==id:return d
	return {}

static func id_for_edge(edge:String)->String:
	for d:Dictionary in defs():
		if d.edge==edge:return d.id
	return ""

## The edge whose outside contains `p` (world cells); "" inside the map. Beyond a corner the
## larger overshoot wins, so the whole outside belongs to exactly one town.
static func edge_at(p:Vector2,width:int,height:int)->String:
	var over:={"y_min":-p.y,"x_max":p.x-width,"y_max":p.y-height,"x_min":-p.x}
	var best:="";var most:=0.0
	for e:String in EDGES:
		if over[e]>most:most=over[e];best=e
	return best

static func edge_length(edge:String,width:int,height:int)->int:
	return width if edge in ["y_min","y_max"] else height

## World min corner of a lot given in edge cells.
static func world_corner(edge:String,along:float,out:float,size:float,width:int,height:int)->Vector2:
	match edge:
		"y_min":return Vector2(along,-out-size)
		"x_max":return Vector2(width+out,along)
		"y_max":return Vector2(along,height+out)
		_:return Vector2(-out-size,along)

static func layout_seed(id:String,width:int,height:int,map_id:int)->int:
	return hash([id,width,height,map_id])

static func layout(d:Dictionary,length:int,seed_value:int)->Array:
	if d.get("buildings") is Array:return d.buildings
	var p:Dictionary=PRESETS.get(d.get("development","peer"),PRESETS.peer)
	var rng:=RandomNumberGenerator.new();rng.seed=seed_value
	var result:Array=[]
	var add:=func(a:int,o:int,s:int):
		if rng.randf()<float(p.density):result.append({"along":a,"out":o,"size":s,"storeys":rng.randi_range(p.storeys[0],p.storeys[1])})
	var along:=0
	while along+BLOCK<=length:
		for row in ROWS:
			var o:int=MARGIN+row*(BLOCK+STREET)
			if rng.randf()<float(p.big):add.call(along,o,8);continue
			for qa in [0,4]:
				for qo in [0,4]:
					if rng.randf()<float(p.mid):add.call(along+qa,o+qo,4);continue
					for sa in [0,2]:
						for so in [0,2]:add.call(along+qa+sa,o+qo+so,2)
		along+=BLOCK+STREET
	return result

# ---- provisional town state -------------------------------------------------------------

static func initial(seed_value:int)->Dictionary:
	var towns:={}
	for d:Dictionary in defs():
		var h:int=absi(hash([seed_value,d.id]))
		var g:Array=GROWTH.get(d.development,GROWTH.peer)
		towns[d.id]={"population":int(g[1])+h%1500,"health":55+h%25,"relation":50+(h/97)%20,"event":-1,"event_months":0}
	return {"seed":seed_value,"day":-1,"towns":towns}

static func state_name(health:int)->String:
	if health<=0:return STATES[0]
	if health<45:return STATES[1]
	if health<75:return STATES[2]
	return STATES[3]

static func trading_with(city,id:String)->bool:
	for c:Dictionary in city.trade.contracts:
		if c.neighbor==id:return true
	return false

## Settle each month boundary in (max(previous, s.day), current] once (restoring a save fires
## day_changed(0, N)). Population eases toward the NEIGHBOR_TOWNS ① target, health and relation
## drift by at most 1 a month, and a rare warning lasts two months.
static func settle(city,s:Dictionary,previous:int,current:int)->bool:
	var first:int=maxi(previous,int(s.day))
	if current<=first:return false
	s.day=current
	var ours:int=Trade.population(city)
	for month in range(maxi(first+1,current-239),current+1):
		for d:Dictionary in defs():
			var t:Dictionary=s.towns[d.id]
			var g:Array=GROWTH.get(d.development,GROWTH.peer)
			var target:int=int(float(g[0])*ours)+int(g[1])
			var step:int=(target-int(t.population))/20
			if step==0 and target!=int(t.population):step=signi(target-int(t.population))
			t.population=int(t.population)+step
			var r:int=absi(hash([int(s.seed),d.id,month]))
			t.health=clampi(int(t.health)+r%3-1,20,95)
			if trading_with(city,d.id):t.relation=mini(100,int(t.relation)+1)
			else:t.relation=int(t.relation)+signi(50-int(t.relation))
			if int(t.event_months)>0:
				t.event_months=int(t.event_months)-1
				if int(t.event_months)==0:t.event=-1
			elif (r/7)%100<3:
				t.event=(r/701)%EVENTS.size();t.event_months=2
	return true

static func valid(s:Variant)->bool:
	if not s is Dictionary or not s.get("seed") is int or not s.get("day") is int or not s.get("towns") is Dictionary:return false
	if s.towns.size()!=defs().size():return false
	for d:Dictionary in defs():
		var t:Variant=s.towns.get(d.id)
		if not t is Dictionary:return false
		for k in ["population","health","relation","event","event_months"]:
			if not t.get(k) is int:return false
		if t.population<0 or t.health<0 or t.health>100 or t.relation<0 or t.relation>100:return false
		if t.event<-1 or t.event>=EVENTS.size() or t.event_months<0 or (t.event<0)!=(t.event_months==0):return false
	return true

# ---- panel rows --------------------------------------------------------------------------

static func specialties(id:String)->Array:
	var labels:=[]
	for gid in Trade.neighbor(id).get("cheap",[]).slice(0,2):labels.append(Trade.good(gid).label)
	return labels

## Contracts with this town, straight from the F5c contract list.
static func deals(city,id:String)->Array:
	var rows:=[]
	for c:Dictionary in city.trade.contracts:
		if c.neighbor!=id:continue
		var p10:int=int(c.price10)
		rows.append({"id":int(c.id),"text":"%s %s %d × %d.%d"%[Trade.good(c.good).label,"사기" if c.side=="buy" else "팔기",int(c.quantity),p10/10,p10%10],
			"monthly10":Trade.monthly10(c),"amount":Economy.format_amount(roundi(Trade.monthly10(c)/10.0))})
	return rows

## Goods we buy from this town above 60% of our monthly use (NEIGHBOR_TOWNS ③). Exactly 60% is not.
static func dependencies(city,id:String)->Array:
	var rows:=[]
	for c:Dictionary in city.trade.contracts:
		if c.neighbor!=id or c.side!="buy":continue
		var want:int=Trade.demand(city,c.good)
		var q:int=int(c.quantity)
		if want<=0 or q*100>want*DEPENDENCY_PERCENT:
			rows.append({"good":c.good,"percent":100 if want<=0 else roundi(100.0*q/want),"text":"종속 · %s %d%%"%[Trade.good(c.good).label,100 if want<=0 else roundi(100.0*q/want)]})
	return rows

static func event_rows(s:Dictionary,id:String)->Array:
	var t:Dictionary=s.towns.get(id,{})
	if int(t.get("event",-1))<0:return []
	return [EVENTS[int(t.event)]]
