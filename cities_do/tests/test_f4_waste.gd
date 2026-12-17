extends SceneTree
const Model=preload("res://core/city_model.gd")
var checks:=0
var failures:=0
func check(ok:bool,label:String):
	checks+=1
	if not ok:failures+=1;print("FAIL ",label)
func _initialize():run.call_deferred()
func run():
	var city=Model.new(120,120,831)
	city.add_road(PackedVector2Array([Vector2(5,50.5),Vector2(110,50.5)]))
	city.add_building(32,47)
	var b:Dictionary=city.buildings[0]
	b.size=2
	b.level=4
	city.service_events.advance(city,city.Clock.REAL_SECONDS_PER_DAY/2)
	var w:Dictionary=city.service_events.state.get("waste",{})
	check(is_equal_approx(w.get("bins",{}).get(b.id,-1),0.5),"area, not building level, determines daily waste")
	check(city.service_events.Waste.produce(city,w,5400),"full after two days")
	city.service_events.refresh(city)
	check(w.bins[b.id]==2 and city.service_events.markers.any(func(m):return m.kind=="waste" and m.building_id==b.id),"full bin at two days displays warning")
	var ledger=city.economic_ledger
	for channel in ["power","water"]:ledger.record_utility(channel,86400,0,0)
	var status:Dictionary=ledger.status({"day":1,"tax_collected":0,"interest":0,"facility_upkeep":0,"recycling_income":9.0,"waste_expense":5.0})
	check(status.daily_net==4.0,"net includes material sales and export cost")
	var town=Model.new(160,100,791)
	town.evaluate_milestones(100000);town.funds=2000000
	for rule:Dictionary in [city.service_events.Waste.Rules.data.recycling,city.service_events.Waste.Rules.data.incinerator]:
		var rows:=preload("res://core/asset_money_info.gd").rows(town,rule.asset)
		check(rows.any(func(row):return row.id=="waste_day" and row.value==rule.daily_limit and row.unit=="단위/일"),"live waste throughput in card")
		check(rows.any(func(row):return row.id=="vehicle_bays" and row.value==rule.trucks),"live truck count in card")
		if rule.has("max_kw"):check(rows.any(func(row):return row.id=="rated_generation_kw" and row.value==rule.max_kw),"generation limit in card")
	town.add_road(PackedVector2Array([Vector2(5,50.5),Vector2(150,50.5)]))
	var site:Dictionary=town.public_facilities.place("waste-recycling-center",Vector2(76,45),0,true)
	check(site.ok,"place recycling center")
	if site.ok:
		var events=town.service_events
		var before:int=town.funds
		events.Waste.produce(town,events.state.waste,3600)
		check(events.state.waste.bins[site.record.id]==16.0,"8x8 public service lot produces 16/day")
		events.advance(town,10)
		check(town.funds==before+24 and events.state.waste.income==24,"own 16 units processed on site into 8 sold materials")
	print("F4_WASTE checks=",checks," failures=",failures)
	quit(int(failures!=0))
