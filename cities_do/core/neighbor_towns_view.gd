extends Node2D
## F5d: neighbour towns as opaque one-colour city silhouettes outside the map diamond. The shapes
## are the game's own building sprites (assets/buildings) painted #38515e (lit faces) / #2a3e48
## (shaded faces); the selected town gets a #36b7ff 3px outline. Built once per map and cached
## in chunk canvas items; the camera only moves this node. Hidden in the underground view.
const Towns=preload("res://core/neighbor_towns.gd")
const CHUNK:=60 # cells along an edge per canvas item (engine culls items off screen)
const PAD:=24.0 # outline room around each sprite in local units (>=3px at zoom 0.125)
const FILL_SHADER:="""
shader_type canvas_item;
uniform vec2 tile=vec2(14.0,7.0);
uniform vec2 map_size=vec2(100.0);
uniform vec4 lit:source_color=vec4(0.2196,0.3176,0.3686,1.0);
uniform vec4 shade:source_color=vec4(0.1647,0.2431,0.2824,1.0);
varying vec2 local;
void vertex(){local=VERTEX;}
bool inside_map(){
	vec2 w=vec2((local.x/tile.x+local.y/tile.y)*0.5,(local.y/tile.y-local.x/tile.x)*0.5);
	return w.x>=0.0&&w.y>=0.0&&w.x<=map_size.x&&w.y<=map_size.y;
}
void fragment(){
	if(inside_map())discard;
	vec4 t=texture(TEXTURE,UV);
	if(t.a<0.5)discard;
	COLOR=dot(t.rgb,vec3(0.299,0.587,0.114))>0.42?lit:shade;
}
"""
const OUTLINE_SHADER:="""
shader_type canvas_item;
uniform vec2 tile=vec2(14.0,7.0);
uniform vec2 map_size=vec2(100.0);
uniform vec4 ring:source_color=vec4(0.2118,0.7176,1.0,1.0);
varying vec2 local;
void vertex(){local=VERTEX;}
#define ALPHA(uv) ((uv.x<0.0||uv.y<0.0||uv.x>1.0||uv.y>1.0)?0.0:texture(TEXTURE,uv).a)
void fragment(){
	vec2 w=vec2((local.x/tile.x+local.y/tile.y)*0.5,(local.y/tile.y-local.x/tile.x)*0.5);
	if(w.x>=0.0&&w.y>=0.0&&w.x<=map_size.x&&w.y<=map_size.y)discard;
	vec2 px=fwidth(UV);
	float a=ALPHA(UV);
	for(int i=0;i<16;i++){
		float angle=6.2831853*float(i)/16.0;
		vec2 dir=vec2(cos(angle),sin(angle));
		vec2 p_far=UV+dir*px*3.0;
		vec2 p_near=UV+dir*px*1.5;
		a=max(a,ALPHA(p_far));
		a=max(a,ALPHA(p_near));
	}
	if(a<0.5)discard;
	COLOR=ring;
}
"""

class Chunk extends Node2D:
	var items:Array=[] # [texture, rect, src]
	func _draw():
		for item in items:draw_texture_rect_region(item[0],item[1],item[2],Color.WHITE,false,false)

var view
var selected:="":
	set(value):
		selected=value
		for id in outlines:outlines[id].visible=id==selected
var outlines:={} # town id -> Node2D holding outline chunks
var fills:={} # town id -> Node2D holding fill chunks
var layouts:={} # town id -> Array (unified building list)
var counts:={} # town id -> drawn sprite count
var key:Array=[]
var fill_material:=ShaderMaterial.new()
var outline_material:=ShaderMaterial.new()

func setup(owner_view):
	view=owner_view;name="NeighborTowns";z_index=-11
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var fs:=Shader.new();fs.code=FILL_SHADER;fill_material.shader=fs
	var os:=Shader.new();os.code=OUTLINE_SHADER;outline_material.shader=os
	rebuild()

func signature()->Array:
	return [view.city.get_instance_id(),view.city.width,view.city.height,view.city.map_id]

## Build every chunk once per map (new game, load). Never called per frame.
func rebuild():
	key=signature()
	for child in get_children():remove_child(child);child.queue_free()
	outlines.clear();fills.clear();layouts.clear();counts.clear()
	var w:int=view.city.width;var h:int=view.city.height
	for m in [fill_material,outline_material]:
		m.set_shader_parameter("tile",view.tile);m.set_shader_parameter("map_size",Vector2(w,h))
	var by_size:={}
	for entry:Dictionary in view.city.catalog.entries:
		if int(entry.storeys)<1 or int(entry.footprint[0])!=int(entry.footprint[1]) or not view.building_textures.has(entry.id):continue
		var s:int=int(entry.footprint[0]);if not by_size.has(s):by_size[s]=[]
		by_size[s].append(entry)
	for d:Dictionary in Towns.defs():
		var length:=Towns.edge_length(d.edge,w,h)
		var list:Array=Towns.layout(d,length,Towns.layout_seed(d.id,w,h,view.city.map_id))
		layouts[d.id]=list
		var chunks:={}
		for b:Dictionary in list:
			var asset:Dictionary=pick_asset(b,by_size)
			if asset.is_empty():continue
			var s:float=float(b.size)
			var corner:=Towns.world_corner(d.edge,float(b.along),float(b.out),s,w,h)
			var front:=iso(corner+Vector2(s,s))
			var texture:Texture2D=view.building_textures[asset.id]
			var rect:Rect2=view.city.catalog.sprite_rect(asset,front,view.tile.x*2)
			var k:int=int(b.along)/CHUNK
			if not chunks.has(k):chunks[k]=[]
			chunks[k].append([texture,rect,front.y])
		var fill:=Node2D.new();fill.name="Fill_"+d.id;fill.z_index=1
		var ring:=Node2D.new();ring.name="Outline_"+d.id;ring.visible=d.id==selected
		add_child(ring);add_child(fill)
		var total:=0
		var ordered:Array=chunks.keys();ordered.sort()
		for k in ordered:
			var rows:Array=chunks[k];rows.sort_custom(func(a,b):return a[2]<b[2])
			var a:=Chunk.new();a.material=fill_material
			var o:=Chunk.new();o.material=outline_material
			for row in rows:
				var texture:Texture2D=row[0];var rect:Rect2=row[1]
				var src:=Rect2(Vector2.ZERO,texture.get_size())
				a.items.append([texture,rect,src])
				var pad:Vector2=Vector2(PAD,PAD)*src.size/rect.size
				o.items.append([texture,rect.grow(PAD),Rect2(-pad,src.size+pad*2)])
			total+=rows.size()
			fill.add_child(a);ring.add_child(o)
		fills[d.id]=fill;outlines[d.id]=ring;counts[d.id]=total

## Explicit asset id when the layout names one (real neighbour data); else the catalog building
## of that footprint closest in storeys, chosen by the lot's own hash (same seed, same shape).
func pick_asset(b:Dictionary,by_size:Dictionary)->Dictionary:
	if b.has("asset"):
		var named:Dictionary=view.city.catalog.get_asset(str(b.asset))
		return named if view.building_textures.has(named.get("id","")) else {}
	var pool:Array=by_size.get(int(b.size),[])
	if pool.is_empty():return {}
	var best:=999;var picks:=[]
	for e:Dictionary in pool:
		var gap:=absi(int(e.storeys)-int(b.storeys))
		if gap<best:best=gap;picks.clear()
		if gap==best:picks.append(e)
	return picks[absi(hash([b.along,b.out,b.size]))%picks.size()]

func iso(p:Vector2)->Vector2:return Vector2((p.x-p.y)*view.tile.x,(p.x+p.y)*view.tile.y)

func _process(_delta:float):
	if view==null:return
	if key!=signature():rebuild()
	var shown:bool=not view.transit_view.underground
	if visible!=shown:visible=shown
	if position!=view.origin:position=view.origin
	if scale!=Vector2.ONE*view.map_zoom:scale=Vector2.ONE*view.map_zoom
