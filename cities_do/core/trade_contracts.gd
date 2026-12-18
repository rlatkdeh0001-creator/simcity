extends RefCounted
## F5c regular supply contracts (user decision 2026-12-18). Public goods are zero-sum:
## the city pays first, warehouse lots sell to citizens/businesses at their own purchase
## price, and sell contracts buy business stock at the contract price and pass it on.
## Money is kept in integer tenths of a doth so every month reconciles exactly.
const Rules=preload("res://data/trade_goods.json")
const KEYS:=["purchase","sales","export_income","export_purchase","penalty"]
const INCOME:=["sales","export_income"]
const SIDES:=["buy","sell"]
static var _neighbors:Array=[]

static func ledger()->Dictionary:
	var d:={}
	for k in KEYS:d[k]=0
	return d

static func initial()->Dictionary:
	# day = last month boundary already settled; never settle a boundary twice.
	return {"contracts":[],"next_id":1,"stock":{},"open":ledger(),"days":{},"totals":ledger(),"carry10":0,"day":-1}

static func goods()->Array:return Rules.data.goods
static func good(id:String)->Dictionary:
	for g:Dictionary in Rules.data.goods:
		if g.id==id:return g
	return {}

static func neighbors()->Array:
	if _neighbors.is_empty():
		var defs:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://maps/region_neighbors.json"))
		for n:Dictionary in defs.neighbors:
			var row:Dictionary=Rules.data.neighbors.get(n.id,{"cheap":[],"normal":[],"buys":[]}).duplicate(true)
			row.id=n.id;row.name=n.development_name;row.edge=n.edge
			_neighbors.append(row)
	return _neighbors

static func neighbor(id:String)->Dictionary:
	for n:Dictionary in neighbors():
		if n.id==id:return n
	return {}

## Price in tenths of a doth; 0 = this neighbour does not trade the good on that side.
static func price10(nid:String,gid:String,side:String)->int:
	var n:=neighbor(nid);var g:=good(gid)
	if n.is_empty() or g.is_empty():return 0
	var f:Dictionary=Rules.data.factors
	var utility:bool=gid in Rules.data.utility_goods
	var factor:=0.0
	if side=="buy":
		if gid in n.cheap:factor=f.cheap
		elif utility or gid in n.normal:factor=f.normal
	elif side=="sell" and (utility or gid in n.buys):factor=f.buys
	return roundi(float(g.base)*factor*10.0)

static func population(city)->int:
	return int(city.population.stats().get("population",0)) if city.population!=null else 0

## Provisional monthly demand for imported public goods (no goods simulation exists yet).
static func demand(city,gid:String)->int:
	var o:Dictionary=city.get_meta(&"trade_demand",{}) # deterministic test hook
	if o.has(gid):return int(o[gid])
	var g:=good(gid)
	return floori(float(g.demand_per_person)*population(city)+float(g.demand_per_building)*city.buildings.size())

## Provisional monthly business stock available to a sell contract.
static func supply(city,gid:String)->int:
	var o:Dictionary=city.get_meta(&"trade_supply",{})
	if o.has(gid):return int(o[gid])
	var count:=0
	for b:Dictionary in city.buildings:
		if b.get("zone","") in ["commercial","industrial"]:count+=1
	return floori(float(good(gid).supply_per_building)*count)

static func post(city,t:Dictionary,tenths:int):
	t.carry10+=tenths
	var whole:int=t.carry10/10 # truncates toward zero; remainder stays in treasury_balance
	t.carry10-=whole*10
	city.funds+=whole

static func monthly10(c:Dictionary)->int:return int(c.quantity)*int(c.price10)

static func funds_error(city,side:String)->String:
	if city.loans.bankrupt:return "파산 · 게임 오버"
	# Same admission as public facilities: no new paid commitment below zero funds.
	if side=="buy" and city.treasury_balance()<0:return "자금 부족"
	return ""

static func draft_error(city,t:Dictionary,nid:String,gid:String,side:String,quantity:Variant,months:Variant)->Dictionary:
	if not side in SIDES or neighbor(nid).is_empty() or good(gid).is_empty():return {"code":"invalid_contract","reason":"잘못된 계약"}
	if price10(nid,gid,side)<=0:return {"code":"not_traded","reason":"거래하지 않는 물자"}
	if not (quantity is int or quantity is float) or not (months is int or months is float):return {"code":"invalid_contract","reason":"잘못된 계약"}
	if int(quantity)!=quantity or int(quantity)<1 or int(quantity)>int(good(gid).max_quantity):return {"code":"invalid_quantity","reason":"잘못된 물량"}
	if int(months)!=months or int(months)<1 or int(months)>int(Rules.data.max_months):return {"code":"invalid_months","reason":"잘못된 기간"}
	for c:Dictionary in t.contracts:
		if c.neighbor==nid and c.good==gid and c.side==side:return {"code":"duplicate","reason":"이미 계약 중"}
	var money:=funds_error(city,side)
	if money!="":return {"code":"bankrupt" if city.loans.bankrupt else "insufficient_funds","reason":money}
	return {}

static func sign(city,t:Dictionary,nid:String,gid:String,side:String,quantity:Variant,months:Variant)->Dictionary:
	var error:=draft_error(city,t,nid,gid,side,quantity,months)
	if not error.is_empty():
		error.ok=false;return error
	var c:={"id":int(t.next_id),"neighbor":nid,"good":gid,"side":side,"quantity":int(quantity),"price10":price10(nid,gid,side),
		"months":int(months),"remaining":int(months),"signed_day":int(city.clock.day())}
	t.next_id+=1
	t.contracts.append(c)
	return {"ok":true,"contract":c.duplicate()}

static func cancel(city,t:Dictionary,id:int)->Dictionary:
	if city.loans.bankrupt:return {"ok":false,"code":"bankrupt","reason":"파산 · 게임 오버"}
	for i in t.contracts.size():
		var c:Dictionary=t.contracts[i]
		if int(c.id)!=id:continue
		var penalty:=monthly10(c) # one month's amount, charged once
		t.contracts.remove_at(i)
		t.open.penalty+=penalty
		post(city,t,-penalty)
		return {"ok":true,"penalty":penalty/10.0}
	return {"ok":false,"code":"unknown_contract","reason":"계약이 없습니다"}

## Settle every month boundary in (max(previous, t.day), current]. Returns true when anything changed.
static func settle(city,t:Dictionary,previous:int,current:int)->bool:
	var first:int=maxi(previous,int(t.day))
	if current<=first:return false
	var months:int=current-first
	t.day=current
	if t.contracts.is_empty() and t.stock.is_empty() and t.open==ledger():return false
	for m in months:
		for c:Dictionary in t.contracts.duplicate():
			if c.side=="buy":
				var amount:=monthly10(c)
				t.open.purchase+=amount
				post(city,t,-amount)
				var lots:Array=t.stock.get(c.good,[])
				lots.append([int(c.quantity),int(c.price10)])
				t.stock[c.good]=lots
			else:
				# The city buys business stock at the contract price and sells it on: net 0.
				var paid:int=mini(int(c.quantity),supply(city,c.good))*int(c.price10)
				t.open.export_purchase+=paid
				t.open.export_income+=paid
			c.remaining-=1
			if c.remaining<=0:t.contracts.erase(c) # the last month is included
		for gid:String in t.stock.keys():
			var want:=demand(city,gid)
			var lots:Array=t.stock[gid]
			var income:=0
			while want>0 and not lots.is_empty():
				var take:int=mini(want,int(lots[0][0]))
				income+=take*int(lots[0][1])
				lots[0][0]=int(lots[0][0])-take
				want-=take
				if int(lots[0][0])<=0:lots.remove_at(0)
			if lots.is_empty():t.stock.erase(gid)
			t.open.sales+=income
			post(city,t,income)
	var row:={}
	for k in KEYS:
		row[k]=float(t.open[k])/10.0/months
		t.totals[k]+=t.open[k]
	t.days[current]=row
	t.open=ledger()
	for day in t.days.keys():
		if int(day)<current-3:t.days.erase(day)
	return true

static func net(row:Dictionary)->float:
	var total:=0.0
	for k in KEYS:total+=float(row.get(k,0.0))*(1.0 if k in INCOME else -1.0)
	return total

static func stock_quantity(t:Dictionary,gid:String)->int:
	var total:=0
	for lot in t.stock.get(gid,[]):total+=int(lot[0])
	return total

static func stock_value10(t:Dictionary)->int:
	var total:=0
	for lots in t.stock.values():
		for lot in lots:total+=int(lot[0])*int(lot[1])
	return total

## Running totals including the still-open month (penalties paid since the last boundary).
static func cumulative10(t:Dictionary)->Dictionary:
	var d:={}
	for k in KEYS:d[k]=int(t.totals[k])+int(t.open[k])
	return d

static func month(t:Dictionary)->Dictionary:
	return t.days.get(int(t.day),{}) if int(t.day)>=0 else {}

static func active(t:Dictionary)->bool:
	return not t.contracts.is_empty() or not t.stock.is_empty() or cumulative10(t)!=ledger()

static func valid(t:Variant)->bool:
	if not t is Dictionary:return false
	if not t.get("contracts") is Array or not t.get("stock") is Dictionary or not t.get("days") is Dictionary:return false
	for key in ["next_id","carry10","day"]:
		if not t.get(key) is int:return false
	if absi(t.carry10)>=10 or t.next_id<1:return false
	for key in ["open","totals"]:
		var row:Variant=t.get(key)
		if not row is Dictionary or row.size()!=KEYS.size():return false
		for k in KEYS:
			if not row.get(k) is int or row[k]<0:return false
	for c:Variant in t.contracts:
		if not c is Dictionary or not c.get("id") is int or c.id>=t.next_id:return false
		if not c.get("side") in SIDES or not c.get("neighbor") is String or not c.get("good") is String:return false
		if not c.get("price10") is int or c.price10!=price10(c.neighbor,c.good,c.side) or c.price10<=0:return false
		if not c.get("quantity") is int or c.quantity<1 or c.quantity>int(good(c.good).max_quantity):return false
		if not c.get("months") is int or not c.get("remaining") is int or c.remaining<1 or c.remaining>c.months:return false
	for gid in t.stock:
		if not gid is String or good(gid).is_empty() or not t.stock[gid] is Array or t.stock[gid].is_empty():return false
		for lot in t.stock[gid]:
			if not lot is Array or lot.size()!=2 or not lot[0] is int or not lot[1] is int or lot[0]<=0 or lot[1]<=0:return false
	return true
