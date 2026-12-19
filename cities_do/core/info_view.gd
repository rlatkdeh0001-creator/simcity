extends Node2D
## F6a information views (docs/concepts/info-views-20261209/DECISION_KO.md, B2 bar + B3-2 paint).
## A child of the cached world renderer, so it draws in the renderer's iso space and follows pan/zoom
## without redrawing. Opaque traffic-light paint only (#2e9e4f #f2c230 #f08a24 #d63a2f), never on
## empty land except pollution, which paints only where pollution exists. Values are re-read at most
## once per REFRESH_SECONDS and redrawn only when a level changes (10만 p95: optimisation stage).
const RoadHeight=preload("res://core/road_height.gd")
const RoadGeometry=preload("res://core/road_geometry.gd")
const Waste=preload("res://core/waste.gd")
const WasteRules=preload("res://data/waste.json")
const LEVEL_COLORS:Array[Color]=[Color("2e9e4f"),Color("f2c230"),Color("f08a24"),Color("d63a2f")]
const ASPHALT:=Color("4c5659")
## Bar order (B2). The four service ranges and problem notices come in F6b.
const VIEWS:=["happiness","police","fire","health","education","traffic","waste","pollution","power","water"]
const SERVICES:=["police","fire","health","education"]
const PAINTED:=["traffic","happiness","pollution","waste"]
const NAMES:={"happiness":"행복","police":"경찰","fire":"소방","health":"의료","education":"교육","traffic":"교통","waste":"쓰레기","pollution":"오염","power":"전기","water":"수도"}
## Legend: title, row names, first colour index (pollution has no green).
const LEGENDS:={"traffic":["교통 혼잡",["원활","보통","혼잡","정체"],0],"happiness":["행복도",["높음","보통","낮음","매우 낮음"],0],
	"pollution":["오염",["약함","보통","심함"],1],"waste":["쓰레기",["깨끗","보통","쌓임","넘침"],0]}
const REFRESH_SECONDS:=1.0
const VEHICLE_GAP_M:=2.0 # traffic_simulation min_gap: a lane is full at length+gap per car.
const POLLUTION_ROW_M:=1.0
signal changed(id:String)

var view
var renderer
var current:=""
var ground_layer:Node2D
var road_layer:Node2D
var levels:Dictionary={} # traffic: road index -> level; happiness/waste: building id -> level
var shapes:Dictionary={} # building id -> projected lot polygon
var pollution_runs:Array=[] # [projected quad, level]
var _pollution_key:Variant=null
var _road_key:Variant=null
var _road_shapes:Dictionary={} # road index -> Array[PackedVector2Array] (projected)
var _junctions:Array[PackedVector2Array]=[]
var _timer:=0.0
var redraws:=0

static func traffic_level(ratio:float)->int:
	return 0 if ratio<.5 else (1 if ratio<.75 else (2 if ratio<.9 else 3))
static func happiness_level(value:float)->int:
	return 0 if value>=70 else (1 if value>=50 else (2 if value>=30 else 3))
## Penalty magnitude 0..15 (HappinessCore.World.cs Pollution): none / 1~5 / 6~10 / 11~15.
static func pollution_level(penalty:float)->int:
	return -1 if penalty<=0 else (1 if penalty<=5 else (2 if penalty<=10 else 3))
## Stored waste over the building's storage limit; a full bin is always red.
static func waste_level(amount:float,limit:float,full:bool)->int:
	if full:return 3
	if limit<=0:return -1
	var ratio:=amount/limit
	return 0 if ratio<.25 else (1 if ratio<.5 else (2 if ratio<.75 else 3))
## Straight-line sources in metres, the same distances as HappinessCore.World.cs Pollution():
## industrial buildings 10 within 100 m and 5 within 200 m, heavy plants 15 within 300 m and 8 within 600 m.
static func pollution_at(point:Vector2,light:PackedVector2Array,heavy:PackedVector2Array)->float:
	var penalty:=0.0
	for p in light:
		var d:=point.distance_to(p)
		penalty+=10.0 if d<=100 else (5.0 if d<=200 else 0.0)
	for p in heavy:
		var d:=point.distance_to(p)
		penalty+=15.0 if d<=300 else (8.0 if d<=600 else 0.0)
	return minf(15.0,penalty)
## Rows of [y0,y1,x0,x1,level] in metres. Exact circle spans per row (no cell staircase in x).
static func pollution_rows(light:PackedVector2Array,heavy:PackedVector2Array,bounds:Vector2,step:float=POLLUTION_ROW_M)->Array:
	var rings:Array=[]
	for p in light:rings.append([p,100.0,5.0]);rings.append([p,200.0,5.0])
	for p in heavy:rings.append([p,300.0,7.0]);rings.append([p,600.0,8.0])
	if rings.is_empty():return []
	var top:=INF;var bottom:=-INF
	for ring in rings:top=minf(top,ring[0].y-ring[1]);bottom=maxf(bottom,ring[0].y+ring[1])
	top=maxf(0.0,floorf(top/step)*step);bottom=minf(bounds.y,bottom)
	var result:Array=[]
	var y:=top
	while y<bottom:
		var center:=y+step/2
		var events:Array=[]
		for ring in rings:
			var dy:float=center-ring[0].y
			if absf(dy)>ring[1]:continue
			var half:=sqrt(ring[1]*ring[1]-dy*dy)
			events.append([ring[0].x-half,ring[2]]);events.append([ring[0].x+half,-ring[2]])
		events.sort_custom(func(a,b):return a[0]<b[0])
		var sum:=0.0;var start:=0.0;var level:=-1
		for event in events:
			var x:float=clampf(event[0],0.0,bounds.x)
			if level>=0 and x>start:
				if not result.is_empty() and result[-1][0]==y and result[-1][4]==level and absf(result[-1][3]-start)<.0001:result[-1][3]=x
				else:result.append([y,minf(y+step,bounds.y),start,x,level])
			sum+=event[1];start=x;level=pollution_level(minf(15.0,sum)) if sum>.0001 else -1
		y+=step
	return result

func setup(owner_view,world_renderer)->void:
	view=owner_view;renderer=world_renderer;name="InfoView"
	ground_layer=_layer("InfoGround",2,_draw_ground)
	road_layer=_layer("InfoRoads",5,_draw_roads)
	world_renderer.add_child(self)

func _layer(layer_name:String,z:int,callback:Callable)->Node2D:
	var layer:=Node2D.new();layer.name=layer_name;layer.z_index=z
	layer.draw.connect(callback);add_child(layer)
	return layer

func hides_vehicles()->bool:return current!=""
func painted()->bool:return current in PAINTED

func set_view(id:String)->void:
	if id!="" and not id in VIEWS:return
	if id==current:return
	current=id
	levels.clear();shapes.clear();pollution_runs.clear();_pollution_key=null
	refresh_now()
	changed.emit(id)

func toggle(id:String)->void:set_view("" if current==id else id)

func _process(delta:float)->void:
	# Views and the underground view never show together: entering it (metro tool, demolition
	# below, route overlay) ends the view. Opening a view leaves it (bottom_ui.toggle_info_view).
	if current!="" and view!=null and view.transit_view!=null and view.transit_view.underground:set_view("")
	if not painted():return
	_timer+=delta
	if _timer>=REFRESH_SECONDS:refresh_now()

## Re-read the values for the current view; redraw only when a level or shape changed.
func refresh_now()->void:
	_timer=0.0
	if view==null or not painted():
		ground_layer.queue_redraw();road_layer.queue_redraw();return
	var before:=levels.duplicate()
	var before_runs:=pollution_runs.size()
	match current:
		"traffic":levels=traffic_levels();_sync_roads()
		"happiness":levels=happiness_levels();_sync_shapes()
		"waste":levels=waste_levels();_sync_shapes()
		"pollution":levels={};_sync_pollution()
	if levels!=before or before_runs!=pollution_runs.size() or redraws==0:
		redraws+=1
		ground_layer.queue_redraw();road_layer.queue_redraw()

## Live lane occupancy per road (vehicles' length + min gap over lane length), the only per-road
## load the product has until the E5j road ledger lands (optimisation stage).
func traffic_ratios()->Dictionary:
	var result:={}
	var sim=view.traffic.simulation if view.traffic!=null else null
	if sim==null:return result
	var lanes:Array=sim.network.lanes
	var capacity:={}
	for lane:Dictionary in lanes:
		var road:=int(lane.get("road",-1))
		if road<0 or lane.get("junction",-1)>=0:continue
		capacity[road]=float(capacity.get(road,0.0))+float(lane.length)
	var used:={}
	for vehicle:Dictionary in sim.vehicles:
		if int(vehicle.lane)<0 or int(vehicle.lane)>=lanes.size():continue
		var lane:Dictionary=lanes[vehicle.lane]
		var road:=int(lane.get("road",-1))
		if road<0 or not capacity.has(road):continue
		used[road]=float(used.get(road,0.0))+float(vehicle.length)+VEHICLE_GAP_M
	for road in capacity:result[road]=float(used.get(road,0.0))/maxf(1.0,capacity[road])
	return result

func traffic_levels()->Dictionary:
	var ratios:=traffic_ratios()
	var result:={}
	for i in range(view.city.roads.size()):
		if _ground_road(view.city.roads[i]):result[i]=traffic_level(float(ratios.get(i,0.0)))
	return result

func _ground_road(road:Dictionary)->bool:
	return road.get("kind","")!="rail" and not road.has("rail_route_id") and not RoadHeight.off_ground(road)

## Building happiness: the published value when scored, otherwise the row value; unknown stays unpainted.
func building_happiness(b:Dictionary)->Variant:
	var values:Dictionary=view.city.happiness.inspect(b.id) if view.city.happiness!=null else {}
	if values.get("initialized",false):return float(values.actual)
	return float(b.happiness) if b.has("happiness") else null

func happiness_levels()->Dictionary:
	var result:={}
	for b:Dictionary in view.city.buildings:
		var value:Variant=building_happiness(b)
		if value!=null:result[b.id]=happiness_level(value)
	return result

func waste_levels()->Dictionary:
	var result:={}
	var w:Dictionary=view.city.service_events.state.get("waste",{})
	var bins:Dictionary=w.get("bins",{});var full:Dictionary=w.get("full",{})
	for b:Dictionary in view.city.buildings+view.city.public_facilities.lots:
		var level:=waste_level(float(bins.get(b.id,0.0)),Waste.daily(b)*float(WasteRules.data.storage_days),full.has(b.id))
		if level>=0:result[b.id]=level
	return result

func lot_polygon(b:Dictionary)->PackedVector2Array:
	return b.polygon if b.has("public_asset_id") else view.city.footprint(b)

## Building sprites cover their whole footprint with a base pad, so the lot paint is grown by a
## band (LOT_MARGIN cells) that shows around each building, under it and under the roads.
const LOT_MARGIN:=0.75
func painted_lot(b:Dictionary)->PackedVector2Array:
	var grown:=Geometry2D.offset_polygon(lot_polygon(b),LOT_MARGIN,Geometry2D.JOIN_MITER)
	return grown[0] if not grown.is_empty() else lot_polygon(b)

func _sync_shapes()->void:
	var rows:Dictionary={}
	for b:Dictionary in view.city.buildings+view.city.public_facilities.lots:rows[b.id]=b
	for id in shapes.keys():
		if not levels.has(id):shapes.erase(id)
	for id in levels:
		if not shapes.has(id) and rows.has(id):shapes[id]=renderer.project(painted_lot(rows[id]))

func pollution_sources()->Dictionary:
	var light:=PackedVector2Array();var heavy:=PackedVector2Array()
	for b:Dictionary in view.city.buildings:
		if b.get("zone","")!="industrial":continue
		var center:=Vector2.ZERO
		for p in view.city.footprint(b):center+=p
		light.append(center/4*4.0)
	for f:Dictionary in view.city.public_facilities.lots:
		if f.get("effect_enabled",true) and f.public_asset_id in ["power-coal","power-oil","waste-incinerator"]:heavy.append(f.position*4.0)
	return {"light":light,"heavy":heavy}

func _sync_pollution()->void:
	var sources:=pollution_sources()
	var key:=hash([view.city.get_instance_id(),sources.light,sources.heavy,view.city.width,view.city.height])
	if key==_pollution_key:return
	_pollution_key=key;pollution_runs.clear()
	for row in pollution_rows(sources.light,sources.heavy,Vector2(view.city.width,view.city.height)*4.0):
		var quad:=PackedVector2Array([Vector2(row[2],row[0]),Vector2(row[3],row[0]),Vector2(row[3],row[1]),Vector2(row[2],row[1])])
		for i in 4:quad[i]=renderer.iso(quad[i]/4.0)
		pollution_runs.append([quad,row[4]])
	redraws=0

func _sync_roads()->void:
	var key:=[view.city.get_instance_id(),renderer.road_generation]
	if key==_road_key:return
	_road_key=key;_road_shapes.clear();_junctions.clear()
	var bounds:=Vector2(view.city.width,view.city.height)
	var visuals:Array=view.city.road_visuals if view.city.road_visuals.size()==view.city.roads.size() else view.city.roads
	for i in range(view.city.roads.size()):
		if not _ground_road(view.city.roads[i]):continue
		var projected:Array[PackedVector2Array]=[]
		for shape in RoadGeometry.clip_to_map(RoadGeometry.asphalt_ribbons(visuals[i]),bounds):projected.append(renderer.project(shape))
		_road_shapes[i]=projected
	for polygon in view.city.junction_asphalt:_junctions.append(renderer.project(polygon))
	redraws=0

## B2 leaves junction boxes as asphalt: road ribbons reach into them, so repaint them last.
func _draw_roads()->void:
	if current!="traffic":return
	for i in levels:
		for shape:PackedVector2Array in _road_shapes.get(i,[]):road_layer.draw_colored_polygon(shape,LEVEL_COLORS[levels[i]])
	for shape in _junctions:road_layer.draw_colored_polygon(shape,ASPHALT)

func _draw_ground()->void:
	match current:
		"pollution":
			for run in pollution_runs:ground_layer.draw_colored_polygon(run[0],LEVEL_COLORS[run[1]])
		"happiness","waste":
			for id in levels:
				if shapes.has(id):ground_layer.draw_colored_polygon(shapes[id],LEVEL_COLORS[levels[id]])

## Level shown at a world cell point in the current view (tests and captures); -1 means unpainted.
func level_at(point:Vector2)->int:
	match current:
		"pollution":
			var sources:=pollution_sources()
			return pollution_level(pollution_at(point*4.0,sources.light,sources.heavy))
		"happiness","waste":
			for b:Dictionary in view.city.buildings+view.city.public_facilities.lots:
				if levels.has(b.id) and Geometry2D.is_point_in_polygon(point,painted_lot(b)):return levels[b.id]
	return -1
