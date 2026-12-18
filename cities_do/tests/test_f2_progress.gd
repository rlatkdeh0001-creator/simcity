extends SceneTree
const City = preload("res://core/city_model.gd")
const Save = preload("res://core/save_game.gd")
var failures := 0
var checks := 0
func check(ok:bool, label:String)->bool:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL F2 ", label)
	return ok

func _initialize():
	_run.call_deferred()

func _run():
	var c = City.new()
	if check(c.has_signal("milestone_reached") and c.has_method("evaluate_milestones"),"city tracks milestone rewards"):
		_stages(c)
		_population_crossing()
		if check(c.has_method("set_policy_card"),"policy card edits available"):
			_cards()
			_benefit_gate()
			_recycling()
			_policy_boundary()
			_tax_worker()
		if check(Save.capture_sections(c).model.has("progress"),"S1 classifies progression"): _round_trip()
	print("F2_PROGRESS checks=",checks," failures=",failures)
	quit(int(failures>0))

func _stages(c):
	var events := []
	c.milestone_reached.connect(func(stage,title,grant): events.append([stage,title,grant]))
	var initial:int = c.funds
	c.evaluate_milestones(499)
	check(events.is_empty() and c.funds==initial,"below first threshold")
	c.evaluate_milestones(500)
	c.evaluate_milestones(300)
	c.evaluate_milestones(500)
	check(events==[[1,"마을",5000]] and c.funds==initial+5000,"one award on crossing and re-entry")
	check(c.progress.stage==1 and c.facility_stage("high-school")==1,"stage persists")
	check(c.set_loan_amount(12000).ok,"take preferred-band loan")
	var expected := initial+12000
	var levels := [500,1000,2500,5000,10000,25000,50000,100000]
	var grants := [5000,10000,20000,30000,50000,80000,120000,200000]
	for i in levels.size():
		c.evaluate_milestones(levels[i])
		expected += grants[i]
		check(c.funds==expected and events.size()==i+1 and c.progress.paid.size()==i+1,"award %s"%i)
		check(is_equal_approx(c.loan_status().monthly_interest,[100.0,80.0,80.0,80.0,60.0,60.0,60.0,40.0][i]),"preferred rate %s"%i)
		check(c.loan_status().limit==50000,"loan limit still uses actual residents")
	c.evaluate_milestones(0)
	check(c.progress.stage==8 and c.funds==expected,"high water mark")
	var jump = City.new()
	jump.evaluate_milestones(100000)
	check(jump.funds==expected-12000 and jump.progress.paid==c.progress.paid,"pay every crossed milestone")

func _population_crossing():
	var c = City.new(100,100)
	c.happiness_enabled=false
	c.population.config.households_per_2x2=250
	c.buildings.append({"id":1,"x":20,"y":48,"size":2,"level":1,"zone":"residential"})
	c.next_id=2
	var people:=[]
	var households:=[]
	for i in 249:
		households.append({"id":i+1,"home_id":1})
		for j in 2:
			people.append({"id":people.size()+1,"household_id":i+1,"age_years":30.0,"education":0,"origin":"test","workplace_id":-1,"job_stage":-1})
	c.population.import_fixture_state({"people":people,"households":households,"next_person":499,"next_household":250})
	c.population.sync(c.buildings)
	var events:=[]
	c.milestone_reached.connect(func(stage,title,grant): events.append([stage,title,grant]))
	var before:int=c.funds
	c.enable_simulation_worker(); c.simulation.worker.Suspend()
	check(c.population.stats().population==498,"worker starts below first stage")
	for i in 2:
		c.simulation.resume(); c.advance_society(2)
		check(c.simulation.validation_publish(),"publish real population")
		check(c.population.stats().population==500 and c.progress.stage==1,"immigration unlocks first stage")
		check(c.funds==before+5000 and events==[[1,"마을",5000]],"grant and notification published once")
	c.simulation.shutdown()

func _cards():
	var c = City.new(100,100)
	c.enable_taxation()
	check(c.policy_catalog().size()==12 and not c.set_policy_card(0,"enterprise").ok,"visible before activation")
	c.evaluate_milestones(2500)
	check(c.progress.slots.size()==1 and not c.set_policy_card(1,"enterprise").ok,"one slot at stage three")
	check(not c.set_policy_card(0,"missing").ok and not c.set_policy_card(0,"local").ok,"unknown and wholly pending")
	check(not c.set_policy_card(0,"transit").ok,"no passenger service")
	c.transit_lines.append({"id":1,"kind":"freight"})
	check(not c.set_policy_card(0,"transit").ok,"freight insufficient")
	c.transit_lines.append({"id":2,"kind":"bus"})
	check(c.set_policy_card(0,"transit").get("code")=="pending" and c.policy_modifiers().upkeep==0,"service alone cannot charge for a pending effect")
	c.remove_transit_line(2)
	check(not c.progress.slots[0].active,"passenger service removed")
	c.evaluate_milestones(25000)
	check(c.progress.slots.size()==2,"second slot")
	c.evaluate_milestones(50000)
	check(c.progress.slots.size()==3,"third slot")
	check(c.set_policy_card(1,"power").ok and not c.set_policy_card(2,"power").ok,"no stacking duplicate")
	c.buildings.append({"id":1,"x":20,"y":48,"size":2,"level":1,"zone":"residential","power_demand_kw":80.0,"water_demand_m3_day":20.0,"sewage_return_ratio":.8})
	check(is_equal_approx(c.power_consumers()[0].demand_kw,64.0),"power campaign affects demand")
	check(c.set_policy_card(1,"").ok and c.power_consumers()[0].demand_kw==80.0,"immediate off")
	check(c.set_policy_card(1,"enterprise").ok and c.progress.slots[1].remaining==3,"off/on cannot bypass swap timer")
	check(not c.set_policy_card(1,"education").ok,"no early replacement")
	var port:Vector2=c.power.ports[0].position
	var link:=PackedVector2Array([port,Vector2(96,200)])
	check(c.power.add_wire(link).ok and c.water.add_pipe(link).ok,"connected import fixture")
	var prior:float=c.power.solve(c.power_consumers(),INF,1.0).cost_doth
	var water:Dictionary=c.water.solve(c.water_consumers(),INF,1.0)
	check(c.set_policy_card(2,"trade").ok,"unlocked other slot")
	var reduced:Dictionary=c.water.solve(c.water_consumers(),INF,1.0)
	check(water.water_purchase_doth>0 and is_equal_approx(reduced.water_purchase_doth,water.water_purchase_doth*.85),"water import reduced")
	check(water.sewage_disposal_doth>0 and reduced.sewage_disposal_doth==water.sewage_disposal_doth,"sewage is not an import")
	check(prior>0 and is_equal_approx(c.power.solve(c.power_consumers(),INF,1.0).cost_doth,prior*.85),"discounted electric import")
	var balance:float=c.treasury_balance()
	var cost:int=c.policy_modifiers().upkeep
	for i in 3600: c.advance_utilities(1)
	c.clock.game_seconds=86400
	c._assess_tax_boundary(); c._assess_loan_boundary(); c._assess_loan_boundary()
	var fiscal:Dictionary=c.economic_status()
	check(fiscal.available and fiscal.policy_upkeep==cost and cost>0,"monthly cards on ledger")
	check(is_equal_approx(fiscal.daily_net,c.treasury_balance()-balance),"net and actual funds reconcile")
	check(is_equal_approx(fiscal.power_expense,prior*.85*24),"meter uses discount")
	check(is_equal_approx(fiscal.water_expense,water.water_purchase_doth*.85+water.sewage_disposal_doth),"meter only discounts purchased water")
	check(c.progress.slots[1].remaining==2,"only one month elapsed")
	check(c.set_policy_card(1,"").ok and not c.set_policy_card(1,"education").ok,"can disable but cannot swap")
	for day in [2,3]:
		c.clock.game_seconds=86400*day
		c._assess_loan_boundary()
	check(c.set_policy_card(1,"education").ok,"replacement after three months")

func _benefit_gate():
	var c=City.new()
	c.evaluate_milestones(2500)
	var catalog:Dictionary=c.policy_catalog()
	for id in catalog:
		var held:bool=id in ["local","transit"]
		check(catalog[id].blocked.is_empty()!=held,"benefit availability "+id)
		if not held: continue
		var original:Array=c.progress.slots.duplicate(true)
		check(not c.set_policy_card(0,id).ok and c.progress.slots==original and c.policy_modifiers().upkeep==0,"blocked without fee or slot edit "+id)
		var sections:=Save.capture_sections(c)
		var slot:Dictionary={"id":id,"active":true,"remaining":2}
		sections.model.progress.slots[0]=slot
		check(City.Progress.modifiers([slot])=={"upkeep":0},"no orphan penalties or upkeep "+id)
		var result:=preload("res://core/save_state.gd").restore(sections,false)
		check(not result.ok and slot.active,"invalid active pending policy rejected without changing input "+id)

func _recycling():
	var c=City.new()
	c.evaluate_milestones(2500)
	var card:Dictionary=c.policy_catalog().recycling
	var effects:={"waste":0.7,"recycled_material":1.5,"happiness":-2.0}
	check(card.status=="연결" and card.pending.is_empty() and card.effects==effects,"recycling catalog shows both benefits and penalty")
	var enabled:=effects.merged({"upkeep":1200})
	check(c.set_policy_card(0,"recycling").ok and c.policy_modifiers()==enabled,"enable recycling with benefits, penalty and upkeep")
	check(c.set_policy_card(0,"").ok and c.policy_modifiers()=={"upkeep":0},"recycling off removes all effects immediately")
	for active in [true,false]:
		var sections:=Save.capture_sections(c)
		var slot:={"id":"recycling","active":active,"remaining":2}
		sections.model.progress.slots[0]=slot.duplicate()
		var result:=preload("res://core/save_state.gd").restore(sections,false)
		if not check(result.ok,"saved recycling slot still loads"):continue
		var loaded=result.city
		check(loaded.progress.slots[0]==slot and sections.model.progress.slots[0]==slot,"keep recycling state and cooldown without changing input")
		check(loaded.policy_modifiers()==(enabled if active else {"upkeep":0}),"restored recycling effects follow saved state")
		var funds:int=loaded.funds
		loaded.clock.game_seconds=86400
		loaded._assess_loan_boundary()
		check(funds-loaded.funds==(1200 if active else 0),"charge only active recycling at month end")

func _policy_boundary():
	var c=City.new(100,100)
	c.evaluate_milestones(2500)
	c.buildings.append({"id":1,"x":20,"y":48,"size":2,"level":1,"zone":"residential","power_demand_kw":80.0})
	c.next_id=2
	c.power.add_wire(PackedVector2Array([c.power.ports[0].position,Vector2(96,200)]))
	c.utilities.start()
	for pair in [["power",64.0],["",80.0]]:
		var previous:float=c.power.imported_kwh
		c.set_policy_card(0,pair[0]); c.advance_utilities(0.1)
		check(is_equal_approx(c.power.imported_kwh-previous,pair[1]*0.1/150.0),"first interval follows new power demand: "+pair[0])
	var worker=City.new()
	worker.evaluate_milestones(2500);worker.set_policy_card(0,"enterprise")
	worker.advance_society(2.0)
	var sections:=Save.capture_sections(worker)
	var restored:=preload("res://core/save_state.gd").restore(sections,false)
	check(not worker.happiness.dirty and restored.ok and not restored.city.happiness.dirty,"restore does not change persisted dirty state")
	worker.enable_simulation_worker();worker.simulation.worker.Suspend()
	worker.set_policy_card(0,"");worker.advance_society(2.0)
	check(worker.simulation.validation_publish(),"running policy edit acknowledged")
	worker.simulation.resume();worker.advance_society(2.0);worker.simulation.worker.Suspend()
	var clock:float=worker.clock.game_seconds
	worker.advance_society(0.0)
	check(worker.clock.game_seconds==clock and worker.simulation.has_pending(),"paused frame leaves unrelated tick unpublished")
	worker.simulation.shutdown()

func _tax_worker():
	var c=City.new(100,100)
	c.population_enabled=false; c.happiness_enabled=false
	c.buildings.append({"id":1,"x":20,"y":48,"size":2,"level":1,"zone":"residential"})
	c.buildings.append({"id":2,"x":24,"y":48,"size":2,"level":1,"zone":"commercial"})
	c.next_id=3; c.enable_taxation()
	c.population.configure_labor_policy({"enabled":false})
	c.population.import_fixture_state({"people":[{"id":1,"household_id":1,"education":0,"age_years":25.0,"origin":"fixture","workplace_id":2,"job_stage":0}],"households":[{"id":1,"home_id":1}],"next_person":2,"next_household":2,"tax_policy":c.population.core.ExportTaxCheckpoint()})
	c.population.sync(c.buildings)
	c.evaluate_milestones(2500)
	c.clock.game_seconds=86400-48
	c.enable_simulation_worker(); c.simulation.worker.Suspend()
	var before:float=c.treasury_balance()
	check(c.set_policy_card(0,"enterprise").ok,"activate before real fiscal worker step")
	c.advance_society(2)
	check(c.simulation.validation_publish(),"policy month published")
	var tax:Dictionary=c.tax_status()
	var cell:Dictionary=tax.cells[3]
	check(cell.basis>0 and cell.zone=="commercial" and is_equal_approx(cell.collected,cell.basis*cell.rate/100.0*.85),"card reduces actual collected business tax")
	check(c._tax_day_economy.policy_upkeep==500 and is_equal_approx(c.treasury_balance()-before,tax.collected-500),"worker deducts fee and posts fractional taxes once")
	c.simulation.shutdown()

func _round_trip():
	var c = City.new()
	c.enable_taxation()
	c.evaluate_milestones(2500)
	c.population_enabled=false; c.happiness_enabled=false
	c.clock.game_seconds=86400-48
	c.enable_simulation_worker(); c.simulation.worker.Suspend()
	c.simulation.worker.SetValidationGate(true)
	c.advance_society(2)
	check(c.set_policy_card(0,"power").get("queued",false),"edit deferred behind gated tick")
	check(c.simulation.validation_publish(),"publish month before edit")
	check(c._tax_day_economy.get("policy_upkeep",-1)==0,"no retroactive fee")
	c.simulation.resume(); c.advance_society(2)
	check(c.simulation.validation_publish() and c.progress.slots[0].active,"worker publishes card")
	c.simulation.resume(); c.set_policy_card(0,"enterprise")
	var path:=ProjectSettings.globalize_path("res://.godot/f2-%s.cdsave"%Crypto.new().generate_random_bytes(16).hex_encode())
	var saved:=Save.save(c,path)
	c.simulation.shutdown()
	if not check(saved.ok,"save drains outstanding edit"): return
	var loaded:=Save.load_game(path,true)
	check(DirAccess.remove_absolute(path)==OK,"delete owned fixture")
	if not check(loaded.ok,"restart from disk"): return
	var restored=loaded.city
	check(restored.progress==c.progress and restored.progress.slots[0].remaining==3 and restored.progress.slots[0].id=="enterprise","stage paid cards cooldown restored")
	check(restored.funds==c.funds,"no grant replay")
	restored.advance_society(2)
	check(restored.simulation.validation_publish() and restored.progress==c.progress,"next publication preserves restored cards")
	var sections:=Save.capture_sections(restored)
	restored.simulation.shutdown()
	var restore=preload("res://core/save_state.gd")
	for bad in [{"stage":9},{"paid":[1,1,3]},{"slots":[{"id":"bogus","active":true,"remaining":3}]},{"slots":[{"id":"enterprise","active":true,"remaining":4}]}]:
		var damaged:=sections.duplicate(true)
		damaged.model.progress.merge(bad,true)
		check(not restore.restore(damaged,false).ok,"corrupt progress rejected")
	sections.model.erase("progress")
	var legacy:Dictionary=restore.restore(sections,false)
	check(legacy.ok and legacy.city.progress.stage==0,"legacy save receives fresh progression")
