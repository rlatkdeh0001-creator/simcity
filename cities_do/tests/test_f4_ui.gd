extends "res://tests/test_f3_response.gd"
## Native viewport only. Default rehearses; --capture writes three unused files.
const OUT:="D:/tools/validation/f4-waste/"
const SIZE:=Vector2i(1920,1080)
var view
var images:Dictionary={}

func _initialize():run.call_deferred()

func settle_facades():
	# A pending facade awaits two frame_post_draw signals; finish before freeing its view.
	for i in 600:
		await process_frame
		if view.building_views.pending.is_empty() and not view.building_views.busy:return
	check(false,"facade queue drained")

func frame(key:String):
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	var image:=root.get_texture().get_image()
	check(image.get_size()==SIZE and view.dock.is_visible_in_tree(),"live HUD and native resolution")
	images[key]=image

func run():
	if DisplayServer.get_name()=="headless":quit(1);return
	root.size=SIZE
	var c=City.new(160,100,791)
	c.evaluate_milestones(100000);c.funds=2000000
	check(c.add_road(PackedVector2Array([Vector2(0,50.5),Vector2(150,50.5)])).ok,"connected edge")
	for x in [32,36,40]:check(c.add_building(x,47).ok,"street home")
	c.enable_taxation()
	var e=c.service_events
	var w:Dictionary=e.state.waste
	e.Waste.produce(c,w,7200);e.refresh(c)
	for x in [27,30,33,36,39,42,45]:check(c.add_building(x,52).ok,"opposite street")
	if failures==0:await shots(c)
	if view!=null:
		await settle_facades()
		view.free()
	var args:=OS.get_cmdline_user_args()
	if args.has("--capture") and not args.has("--fixture-check") and failures==0:
		check(DirAccess.make_dir_recursive_absolute(OUT)==OK,"output path")
		for key in images:check(not FileAccess.file_exists(OUT+key+".png"),"new output only")
		if failures==0 and images.size()==3:
			for key in images:check(images[key].save_png(OUT+key+".png")==OK,"save "+key)
	print("F4_UI checks=",checks," failures=",failures)
	quit(int(failures>0))

func shots(c):
	view=preload("res://main.tscn").instantiate()
	view.city=c
	root.add_child(view);view.set_process(false)
	c.simulation.suspend()
	view.map_zoom=3.0
	view.origin=Vector2(960,510)-view.world_renderer.iso(Vector2(37,50))*view.map_zoom
	view._process(0)
	await settle_facades()
	view.map_zoom=0.9
	view.event_markers.sync(c.service_events.markers)
	check(view.event_markers.items.size()==3 and view.event_markers.items.all(func(row):return row.icon==null and row.rect.size.x==16),"far dots")
	view.map_zoom=3.0;view._process(0)
	await frame("full")
	var area:=Rect2(0,0,SIZE.x,view.dock.global_position.y)
	check(view.event_markers.items.size()==3 and view.event_markers.items.all(func(row):return row.icon!=null and area.encloses(row.rect)),"three visible full bins")
	var picked:=false
	for i in 90:
		c.simulation.resume();c.advance_society(2)
		if not check(c.simulation.validation_publish(),"worker response publication"):return
		var w:Dictionary=c.service_events.state.waste
		if not picked:
			for id in w.jobs:
				if w.jobs[id].load==0:continue
				view.world_renderer.sync_transit_cars()
				var sprite:Sprite2D=view.world_renderer.transit_cars.get("service-%d"%id)
				if not check(sprite!=null and sprite.is_visible_in_tree() and sprite.texture!=null,"actual truck sprite"):return
				var trip:Dictionary=c.service_events.state.fleet[id]
				check(area.has_point(view.screen(trip.position/4)) and trip.returning and trip.kind=="waste","loaded truck in frame")
				print("pickup ",trip.position/4," cargo=",w.jobs[id].load)
				await frame("collection")
				picked=true
				break
		if w.expense>0:break
	check(picked and c.service_events.state.waste.expense>0,"edge pickup and payment")
	# Continue from a real save with a recycler; settle through the normal tax calendar.
	var saved:=Save.capture_sections(c)
	await settle_facades()
	view.free();view=null
	var result:=State.restore(saved,false)
	if not check(result.ok,"continue export save"):return
	var town=result.city
	var r:Dictionary=town.public_facilities.place("waste-recycling-center",Vector2(76,45),0,true)
	if not check(r.ok,"build recycler"):return
	var events=town.service_events
	events.Waste.produce(town,events.state.waste,3600)
	for i in 55:events.advance(town,2)
	for i in 3600:town.advance_utilities(1)
	town.clock.game_seconds=86400;town._assess_tax_boundary()
	var status:Dictionary=town.economic_status()
	if not check(status.available and status.recycling_income>0 and status.waste_expense>0,"both waste lines settled"):return
	view=preload("res://main.tscn").instantiate();view.city=town
	root.add_child(view);view.set_process(false);town.simulation.suspend()
	view.map_zoom=1.9;view.origin=Vector2(960,520)-view.world_renderer.iso(Vector2(37,50))*view.map_zoom
	view._process(0);view.open_budget()
	await settle_facades()
	await frame("budget")
	var budget=view.budget_window
	for key in ["recycling_income","waste_expense"]:
		var row:Label=budget.values[key]
		print(key," ",row.text," ",row.get_global_rect())
		check(row.text==budget.amount(status[key]) and row.is_visible_in_tree() and budget.scroll.get_global_rect().encloses(row.get_global_rect()),"live row "+key)
