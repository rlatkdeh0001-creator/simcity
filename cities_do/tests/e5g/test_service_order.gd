extends SceneTree
## Even across bucket boundaries, the original first eligible node wins a tie.
const Power = preload("res://core/power_grid.gd")
const Water = preload("res://core/water_grid.gd")
const TARGET := Vector2(96,64)
var checks := 0
var failures := 0

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ",label)

# Both power components have generation; water permits an unserved pipe.
func legacy_node(grid) -> int:
	var nearest := INF
	var selected := -1
	for node in grid.nodes:
		if not node.service or grid.adjacency[node.id].is_empty(): continue
		var distance: float = node.position.distance_squared_to(TARGET)
		if distance <= Power.RANGE * Power.RANGE and distance < nearest:
			nearest = distance
			selected = node.id
	return selected

func exercise(water: bool):
	var label := "water" if water else "power"
	var grid = Water.new() if water else Power.new()
	var geometry = grid.geometry if water else grid
	geometry.ports.clear()
	for x in [64,128]:
		var source := Vector2(x,64)
		var path := PackedVector2Array([source, source + Vector2(0,32)])
		if water:
			check(grid.add_facility(source,"water",0.0 if x==64 else 10.0)>0,label+" capacity")
		else:
			check(grid.add_plant(source,0.25 if x==64 else 10.0)>0,label+" capacity")
		var built: Dictionary = grid.add_pipe(path) if water else grid.add_wire(path)
		check(built.ok,label+" build")
	geometry.rebuild()
	var inputs := [{"id":1,"position":TARGET,"demand_kw":1.0,"demand_m3_day":1.0,"return_ratio":0.8}]
	for step in 3:
		if step>0: geometry.nodes.reverse()
		var expected := legacy_node(geometry)
		check(expected==(2 if step==1 else 0),label+" order fixture")
		var row: Dictionary = grid.solve(inputs).consumers[1]
		check(row.node==expected,label+" node step="+str(step))
		var supplied: bool = row.has_water if water else row.powered
		check(supplied==(step==1),label+" supplied step="+str(step))

func _initialize():
	exercise(false)
	exercise(true)
	print("E5G_TIE checks=",checks," failures=",failures)
	quit(1 if failures else 0)
