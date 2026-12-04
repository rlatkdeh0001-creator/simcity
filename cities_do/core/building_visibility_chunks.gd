extends RefCounted
## A spatial index, not a CanvasItem hierarchy: the existing shared y-sort and
## sibling tie-break stay authoritative. Members keep the legacy local visible flag.
const CELLS:=16
const OUT:=0
const IN:=1
const EDGE:=2
class Chunk:
 var key:Vector2i
 var members:Dictionary={}
 var bounds:Rect2
 var bins:=Rect2i()
 var trim:=false
 var state:=OUT

var chunks:Dictionary={}
var dirty:Dictionary={}
var grid:Dictionary={} # projected bins -> chunks whose bound ART overlaps them
var nearby:Dictionary={}
var window:=Rect2()
var last_origin:=Vector2.INF
var last_zoom:=-1.0
var last_size:=Vector2.ZERO
var member_visits:=0
var query_visits:=0 # Bin lookups or occupied chunks inspected to rebuild nearby.

static func cell(center:Vector2)->Vector2i:return Vector2i((center/CELLS).floor())

func forget(node):
 var chunk:Chunk=node.visibility_chunk
 if chunk==null:return
 chunk.members.erase(node);chunk.trim=true;dirty[chunk]=true
 node.visibility_chunk=null
 if chunk.members.is_empty():chunks.erase(chunk.key)

func changed(node,old:Rect2):
 var chunk:Chunk=node.visibility_chunk
 if chunk==null or chunk.key!=node.visibility_cell:
  forget(node)
  chunk=chunks.get(node.visibility_cell)
  if chunk==null:
   chunk=Chunk.new();chunk.key=node.visibility_cell;chunks[chunk.key]=chunk;chunk.bounds=node.world_bounds
  chunk.members[node]=true;node.visibility_chunk=chunk
  # Outside the query no member is visited; a new or relocated sprite starts hidden.
  node.hide()
 elif node.world_bounds==old:return
 else:
  # Only a former extremum can shrink the union. Coalesce those rescans across
  # a batch of image arrivals; unchanged binds never invalidate the camera key.
  var bounds:=chunk.bounds;var fresh:Rect2=node.world_bounds
  if (old.position.x==bounds.position.x and fresh.position.x>old.position.x) or (old.position.y==bounds.position.y and fresh.position.y>old.position.y) or (old.end.x>=bounds.end.x and fresh.end.x<old.end.x) or (old.end.y>=bounds.end.y and fresh.end.y<old.end.y):chunk.trim=true
 chunk.bounds=chunk.bounds.merge(node.world_bounds);chunk.state=-1;dirty[chunk]=true

static func span(box:Rect2,bin_size:Vector2)->Rect2i:
 var low:=Vector2i((box.position/bin_size).floor());var high:=Vector2i((box.end/bin_size).floor())
 return Rect2i(low,high-low+Vector2i.ONE)

func reindex(bin_size:Vector2):
 for c:Chunk in dirty:
  var bins:=Rect2i()
  if not c.members.is_empty():
   if c.trim:
    var first:=true
    for n in c.members:
     c.bounds=n.world_bounds if first else c.bounds.merge(n.world_bounds);first=false
    c.trim=false
   bins=span(c.bounds,bin_size)
  if bins==c.bins:continue
  for x in range(c.bins.position.x,c.bins.end.x):
   for y in range(c.bins.position.y,c.bins.end.y):
    var k:=Vector2i(x,y);grid[k].erase(c)
    if grid[k].is_empty():grid.erase(k)
  for x in range(bins.position.x,bins.end.x):
   for y in range(bins.position.y,bins.end.y):
    var k:=Vector2i(x,y)
    if not grid.has(k):grid[k]={}
    grid[k][c]=true
  c.bins=bins
 dirty.clear()

func apply(c:Chunk,state:int,screen:Rect2,origin:Vector2,zoom:float):
 if c.state==state and state!=EDGE:return
 c.state=state;member_visits+=c.members.size()
 for n in c.members:
  var show_it:bool=state==IN
  if state==EDGE:
   var b:Rect2=n.world_bounds
   var projected:=Rect2(origin+b.position*zoom,b.size*zoom)
   if zoom<0.0:
    # Negative extents trigger a Godot debug error in intersects(). Preserve its
    # strict endpoint comparisons, not the different result of normalizing them.
    show_it=screen.position.x<projected.end.x and screen.end.x>projected.position.x and screen.position.y<projected.end.y and screen.end.y>projected.position.y
   else:show_it=screen.intersects(projected)
  if n.visible!=show_it:n.visible=show_it

func update(screen:Rect2,origin:Vector2,zoom:float,tile:Vector2):
 member_visits=0
 query_visits=0
 var edited:=not dirty.is_empty()
 if not edited and origin==last_origin and zoom==last_zoom and screen.size==last_size:return
 # One logical chunk's projected width and height on either side of the screen.
 var bin_size:=2.0*CELLS*tile
 if edited:reindex(bin_size)
 # A collapsed/reversed projection has no usable inverse window. Very small
 # positive scales can also underflow in Vector2 division; use the forward test.
 var spatial:=zoom>0.0 and not is_zero_approx(zoom)
 var query:=Rect2(-origin/zoom,screen.size/zoom).grow(1.0) if spatial else Rect2()
 spatial=spatial and query.is_finite()
 if not spatial or edited or zoom!=last_zoom or screen.size!=last_size or not window.encloses(query):
  window=query.grow_individual(bin_size.x,bin_size.y,bin_size.x,bin_size.y) if spatial else Rect2()
  var next:Dictionary={}
  var low:=(window.position/bin_size).floor();var high:=(window.end/bin_size).floor()
  # Compare scalar widths before narrowing endpoints or multiplying integer extents.
  var area:=(high.x-low.x+1.0)*(high.y-low.y+1.0)
  spatial=spatial and minf(low.x,low.y)>=-2147483648.0 and maxf(high.x,high.y)<2147483647.0
  if not spatial:window=Rect2() # Never reuse an unrepresentable inverse window.
  if spatial and area<=chunks.size():
   for x in range(int(low.x),int(high.x)+1):
    for y in range(int(low.y),int(high.y)+1):
     query_visits+=1
     var bucket:Dictionary=grid.get(Vector2i(x,y),{})
     for c:Chunk in bucket:next[c]=true
  else:
   for key in chunks:
    query_visits+=1
    var c:Chunk=chunks[key]
    if not spatial or window.intersects(c.bounds,true):next[c]=true
  for c:Chunk in nearby:
   if not next.has(c):apply(c,OUT,screen,origin,zoom)
  nearby=next
 for c:Chunk in nearby:
  if not spatial:
   apply(c,EDGE,screen,origin,zoom)
   continue
  # Widen only the broad phase for round-off. Edge members use exactly the
  # original operation order and strict screen-edge semantics, without a margin.
  var box:=Rect2(origin+c.bounds.position*zoom,c.bounds.size*zoom).grow(1.0)
  apply(c,OUT if not screen.intersects(box) else (IN if screen.encloses(box) else EDGE),screen,origin,zoom)
 last_origin=origin;last_zoom=zoom;last_size=screen.size
