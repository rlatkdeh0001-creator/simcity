extends "res://tests/test_f3_response.gd"

func _initialize():
	run.call_deferred()

func run():
	var c=district("small-fire-station")
	if c==null:quit(1);return
	var id:int=c.service_events.report(c,"fire",1)
	var view=preload("res://main.tscn").instantiate()
	view.city=c
	root.add_child(view);view.set_process(false)
	c.simulation.suspend()
	for i in 2:
		c.simulation.resume()
		c.advance_society(2)
		check(c.simulation.validation_publish(),"worker published moving response")
		view.world_renderer.sync_transit_cars()
		var sprite:Sprite2D=view.world_renderer.transit_cars.get("service-%d"%id)
		check(sprite!=null and sprite.visible and sprite.texture!=null,"visible fire engine through main renderer")
		if sprite!=null:check(sprite.position.is_equal_approx(view.world_renderer.iso(c.service_events.state.fleet[id].position/4)),"actual route pose")
	var saved:=preload("res://core/save_game.gd").capture_sections(c)
	view.free()
	var restored:=preload("res://core/save_state.gd").restore(saved,true)
	check(restored.ok,"restore live worker fleet")
	if restored.ok:
		var d=restored.city
		d.simulation.suspend()
		for i in 60:
			d.simulation.resume()
			d.advance_society(2)
			if not d.simulation.validation_publish():break
			if d.service_events.state.active.is_empty():break
		check(d.service_events.state.active.is_empty() and d.service_events.state.fleet.is_empty() and not d.find_building(1).is_empty(),"rebooted worker puts out fire")
		d.simulation.shutdown()
	print("F3_FLEET_VIEW checks=",checks," failures=",failures)
	quit(int(failures>0))
