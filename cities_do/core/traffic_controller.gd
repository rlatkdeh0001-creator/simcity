extends Node
## Scene-facing facade. One simulation state serves 2D sprites and GLB views.
const Network = preload("res://core/traffic_network.gd")
const Simulation = preload("res://core/traffic_simulation.gd")
const Bridge = preload("res://core/road_generator_traffic.gd")
var network = Network.new()
var simulation
var bridge
var catalog: Array = []
var status := ""
var running := false
var resume_on_road_edit := false
var _paused_while_waiting := false
var textures := {}
var render_entries := {}
var street=preload("res://core/street_controls.gd").new()
var street_layout_key:Variant=null
var street_stamp:Variant=null
var street_bindings:Dictionary={}

func _ready():
	catalog = JSON.parse_string(FileAccess.get_file_as_string("res://assets/vehicles/catalog.json")).vehicles
	var manifest = JSON.parse_string(FileAccess.get_file_as_string("res://assets/vehicles/render_manifest.json"))
	for entry in manifest.vehicles: render_entries[entry.id] = entry

func rebuild(roads: Array) -> bool:
	stop()
	network = Network.new()
	if not network.build(roads) or not network.errors.is_empty():
		status = network.errors[0] if not network.errors.is_empty() else "도로 경로를 확인해 주세요"
		return false
	if network.lanes.is_empty():
		status = "도로를 먼저 그려 주세요"
		return false
	simulation = Simulation.new(network)
	bridge = Bridge.new()
	add_child(bridge)
	bridge.setup(network)
	running = true
	status = "" # Successful driving needs no explanatory HUD text.
	return true

## Call after committed road edits, not on preview or on unacknowledged worker intents.
func refresh_roads(roads: Array):
	if not running and not resume_on_road_edit: return
	# Synthetic traffic has no persistent trips. Drop old lane IDs and seed the new graph.
	var paused: bool = simulation.paused if simulation != null else _paused_while_waiting
	if rebuild(roads):
		simulation.paused = paused
		seed_traffic()
	else:
		# Demolishing the last road should not cancel the active traffic session.
		resume_on_road_edit = true
		_paused_while_waiting = paused

func seed_traffic():
	var civilian_assets := catalog.filter(func(asset): return asset.category=="civilian")
	if civilian_assets.is_empty(): return
	for lane in network.lanes:
		if lane.length < 24 or lane.get("junction",-1)>=0: continue
		var route := [lane.id]
		var cursor: int = lane.id
		while not network.lanes[cursor].next.is_empty():
			var next: int = network.lanes[cursor].next[0]
			if next in route: break
			route.append(next)
			cursor = next
		while route.size()>1 and network.lanes[route[-1]].get("junction",-1)>=0:route.pop_back()
		var loop: bool = route[0] in network.lanes[route[-1]].next
		var count := mini(4, int(lane.length/35.0))
		for i in range(count):
			var asset: Dictionary = civilian_assets[(i+lane.id)%civilian_assets.size()].duplicate()
			asset.max_speed = 7.0 if i == count-1 else 14.0
			simulation.spawn(asset, route, 8.0+i*25.0, loop)
	bridge.sync(simulation.vehicles)

func update(delta: float):
	if not running or simulation == null: return
	simulation.update(delta)
	# The facade owns these actors. Between fixed steps use the pose the
	# bridge actually applied, not elapsed time (paused edits still count).
	for vehicle: Dictionary in simulation.vehicles:
		if bridge.last_lane.get(vehicle.id) != vehicle.lane or bridge.last_progress.get(vehicle.id) != vehicle.progress:
			bridge.sync(simulation.vehicles)
			return

func update_city(city,delta:float):
	if not running:return
	var stamp:=[network.get_instance_id(),city.get_instance_id(),city.road_topology_revision,city.transit_state.seconds]
	if stamp!=street_stamp:
		street_stamp=stamp
		var key:=[network.get_instance_id(),city.get_instance_id(),city.road_topology_revision,hash(city.transit_routes)]
		if key!=street_layout_key:
			street_layout_key=key;street.build(city);street_bindings=street.bind(network)
		street.apply(simulation,street_bindings,city.transit_state.get("street_controls",{}))
	update(delta)

func stop():
	running = false
	resume_on_road_edit = false
	_paused_while_waiting = false
	if is_instance_valid(bridge):
		remove_child(bridge)
		bridge.free()
	bridge = null
	simulation = null

## Rebuild once per visible fleet pass. The public catalog may be edited in place.
func sprite_directories() -> Dictionary:
	var directories := {}
	for asset: Dictionary in catalog:
		if asset.has("preview") and not directories.has(asset.id):
			directories[asset.id] = str(asset.preview).get_base_dir()
	return directories

func sprite_path(asset_id:String,heading:Vector2,directories:Variant=null)->String:
	var azimuth:=wrapf(heading.angle()-deg_to_rad(45.0),0,TAU)
	var angle:=(int(round(rad_to_deg(azimuth)/45.0))*45)%360
	var directory:="res://assets/vehicles/sprites/"+asset_id
	if directories != null:
		directory = directories.get(asset_id, directory)
	else:
		for asset:Dictionary in catalog:
			if asset.id==asset_id and asset.has("preview"):directory=str(asset.preview).get_base_dir();break
	return "%s/%03d.png"%[directory,angle]
func texture_for(asset_id: String, heading: Vector2, directories: Variant = null) -> Texture2D:
	var path:=sprite_path(asset_id,heading,directories)
	if not textures.has(path):
		if FileAccess.file_exists(path+".import") and ResourceLoader.exists(path):
			textures[path]=load(path);return textures[path]
		var image:=Image.load_from_file(ProjectSettings.globalize_path(path))
		if image==null or image.is_empty():return null
		image.generate_mipmaps();textures[path]=ImageTexture.create_from_image(image)
	return textures[path]

func sprite_rect(asset_id: String, position: Vector2, pixels_per_metre: float) -> Rect2:
	var ppm: float = render_entries[asset_id].pixels_per_metre
	var scale := pixels_per_metre/ppm
	var asset: Dictionary = catalog.filter(func(item): return item.id == asset_id)[0]
	# Blender capture points at body mid-height, not the ground origin.
	var anchor := Vector2(215, 122.5+float(asset.height_m)*0.48*ppm*cos(deg_to_rad(30)))
	return Rect2(position-anchor*scale, Vector2(430,245)*scale)
