extends RefCounted
## Painter order for disjoint convex lot footprints, looking along world (-1,-1).
## Keep geometry and indices, never dictionaries from a possibly replaced city.
const EPS := 0.00001
var indices: Array[int] = []

class Lot:
	var polygon: PackedVector2Array
	var has_id: bool
	var raw_id: Variant
	var index: int
	var sort_id: int
	var x: Vector2
	var depth := -INF
	var lo := INF
	var hi := -INF
	var unsafe := false
	# Sorted entries = 2*internal slot + direction bit. No hash writes per pair.
	var slot: int
	var near := PackedInt64Array() # Absence inside the band means no edge.
	var far := PackedInt64Array() # Only pairs requested by a blocked frontier.
	var suspect_fronts := PackedInt64Array()
	var box2: Rect2i
	var box1: Rect2i
	var rank: int

	func matches(record: Dictionary, shape: PackedVector2Array) -> bool:
		return is_same(record.get("id"),raw_id) and has_id==record.has("id") and polygon==shape

# Bounded fan-out grid. Oversize/out-of-range rectangles use a conservative spill
# list, never an unbounded cell loop. In 1D the second cell coordinate is zero.
class Bins:
	const CELL := 8.0
	const MAX_CELLS := 64
	var cells := {}
	var spill := {}
	var all := {}
	var one_d := false
	var entries := 0

	static func box(v: Lot, horizontal_only: bool) -> Rect2i:
		var ymin := 0.0 if horizontal_only else v.lo
		var ymax := 0.0 if horizontal_only else v.hi
		if maxf(maxf(absf(v.x.x),absf(v.x.y)),maxf(absf(ymin),absf(ymax))) > 8e9:
			return Rect2i()
		var a := Vector2i(floori(v.x.x/CELL),floori(ymin/CELL))
		var b := Vector2i(floori(v.x.y/CELL),floori(ymax/CELL))
		var width := b.x-a.x+1; var height := b.y-a.y+1
		if width*height>MAX_CELLS: return Rect2i()
		return Rect2i(a,Vector2i(width,height))

	func update(v: Lot, add: bool):
		if v.x.y-v.x.x<EPS: return
		if add: all[v]=true
		else: all.erase(v)
		var bounds:=v.box1 if one_d else v.box2
		if bounds.size==Vector2i.ZERO:
			if add: spill[v]=true
			else: spill.erase(v)
			return
		for i in range(bounds.position.x,bounds.end.x):
			for j in range(bounds.position.y,bounds.end.y):
				var key:=Vector2i(i,j)
				if add:
					if not cells.has(key): cells[key]={}
					cells[key][v]=true
				else:
					cells[key].erase(v)
					if cells[key].is_empty(): cells.erase(key)

	func query(v: Lot) -> Array:
		if all.is_empty() or v.x.y-v.x.x<EPS: return []
		var bounds:=v.box1 if one_d else v.box2
		if bounds.size==Vector2i.ZERO:
			entries+=all.size()
			return all.keys()
		var found:=spill.keys()
		entries+=spill.size()
		for i in range(bounds.position.x,bounds.end.x):
			for j in range(bounds.position.y,bounds.end.y):
				var key:=Vector2i(i,j)
				if cells.has(key):
					entries+=cells[key].size()
					# A pair sharing several cells belongs to its first common cell.
					for other: Lot in cells[key]:
						var rect:=other.box1 if one_d else other.box2
						if key==bounds.position.max(rect.position): found.append(other)
		return found

var _lots: Array[Lot] = []
var _members := {} # Internal monotonic slot -> live Lot; not a model ID.
var _next_slot := 0
var _bins := Bins.new()
# Only equal-depth or inverted-depth arcs can contradict legacy priority.
var _suspects := {}
var _unsafe_count := 0
var _near_edges := 0
var _far_pairs := 0
var _candidate_pairs := 0
var _relation_calls := 0
var _stored_edges := 0
var _pops := 0
var _cycles := 0
var _indexed := 0
var _frontier_entries := 0
var _mode := "hit"

static func span(polygon: PackedVector2Array) -> Vector2:
	var result:=Vector2(INF,-INF)
	for p in polygon:result.x=minf(result.x,p.x-p.y);result.y=maxf(result.y,p.x-p.y)
	return result

static func ray_interval(polygon: PackedVector2Array,x: float) -> Vector2:
	var result:=Vector2(INF,-INF)
	for i in range(polygon.size()):
		var a: Vector2=polygon[i];var b: Vector2=polygon[(i+1)%polygon.size()]
		var ax: float=a.x-a.y;var bx: float=b.x-b.y
		if absf(bx-ax)<EPS:continue
		var t: float=(x-ax)/(bx-ax)
		if t < -EPS or t > 1+EPS:continue
		var point:=a.lerp(b,clampf(t,0,1));var depth: float=point.x+point.y
		result.x=minf(result.x,depth);result.y=maxf(result.y,depth)
	return result

static func relation(a: PackedVector2Array,b: PackedVector2Array,sa: Vector2,sb: Vector2) -> int:
	var left:=maxf(sa.x,sb.x);var right:=minf(sa.y,sb.y)
	if right-left<EPS:return 0
	# Height moves a pixel vertically, not horizontally. On a shared isometric
	# horizontal ray, the closer ground footprint must paint after the farther lot.
	var da:=ray_interval(a,(left+right)/2);var db:=ray_interval(b,(left+right)/2)
	if not da.is_finite() or not db.is_finite():return 0
	if da.y<=db.x+EPS:return -1
	if db.y<=da.x+EPS:return 1
	return 0 # Overlapping/invalid footprints retain deterministic fallback ordering.

static func _make(record: Variant, polygon: PackedVector2Array, index: int) -> Lot:
	var v:=Lot.new()
	# The legacy static API need not read any record unless an eligible depth ties.
	# Only precompute keys with an unconditional conversion on the ordinary path.
	if record is Dictionary:
		v.has_id=record.has("id"); v.raw_id=record.get("id")
		v.unsafe=v.has_id and not (v.raw_id is int or v.raw_id is String)
	else:
		v.unsafe=true
	v.index=index; v.polygon=polygon.duplicate(); v.x=span(polygon)
	var scale:=1.0
	for p in polygon:
		v.depth=maxf(v.depth,p.x+p.y); v.lo=minf(v.lo,p.x+p.y)
		scale=maxf(scale,maxf(absf(p.x),absf(p.y)))
		if not p.is_finite() or scale>1e35: v.unsafe=true
	# relation uses clamped Vector2.lerp (float32), then stores the depth in
	# Vector2. Bound rounding of subtraction, multiply, add, x+y and storage
	# against absolute input magnitude (not depth, which can cancel to zero).
	var pad:=EPS+scale*0.000008
	v.hi=v.depth+pad; v.lo-=pad
	return v

static func _priority(a: Lot,b: Lot) -> bool:
	if a.depth!=b.depth: return a.depth<b.depth
	if a.sort_id!=b.sort_id: return a.sort_id<b.sort_id
	return a.index<b.index

static func _shared_x(a: Lot,b: Lot) -> bool:
	return minf(a.x.y,b.x.y)-maxf(a.x.x,b.x.x)>=EPS

static func _near(a: Lot,b: Lot) -> bool:
	return a.lo<=b.hi and b.lo<=a.hi

func _exact(a: Lot,b: Lot) -> int:
	_relation_calls+=1
	# Preserve the original i<j call, including the asymmetric EPS tie case.
	if a.index<b.index: return relation(a.polygon,b.polygon,a.x,b.x)
	return -relation(b.polygon,a.polygon,b.x,a.x)

func _add(v: Lot):
	_indexed+=1
	v.slot=_next_slot; _next_slot+=1; _members[v.slot]=v
	if v.unsafe:
		_unsafe_count+=1
		return
	if v.x.y-v.x.x>=EPS:
		v.box2=Bins.box(v,false); v.box1=Bins.box(v,true)
	for other: Lot in _bins.query(v):
		if not _shared_x(v,other) or not _near(v,other): continue
		_candidate_pairs+=1
		var d:=_exact(v,other)
		if d==0: continue
		_near_edges+=1
		v.near.append(other.slot*2+int(d<0)); other.near.append(v.slot*2+int(d>0))
		var back:=v if d<0 else other; var front:=other if d<0 else v
		if back.depth>=front.depth:
			if back.suspect_fronts.is_empty(): _suspects[back]=true
			back.suspect_fronts.append(front.slot)
	v.near.sort(); v.suspect_fronts.sort()
	_bins.update(v,true)

func _remove(v: Lot):
	_members.erase(v.slot)
	if v.unsafe:
		_unsafe_count-=1
		return
	_bins.update(v,false)
	_suspects.erase(v)
	for entry in v.near:
		var other: Lot=_members[entry>>1]
		other.near.remove_at(other.near.bsearch(v.slot*2))
		if _suspects.has(other):
			var pos:=other.suspect_fronts.bsearch(v.slot)
			if pos<other.suspect_fronts.size() and other.suspect_fronts[pos]==v.slot:
				other.suspect_fronts.remove_at(pos)
				if other.suspect_fronts.is_empty(): _suspects.erase(other)
	_near_edges-=v.near.size()
	for entry in v.far:
		var other: Lot=_members[entry>>1]
		other.far.remove_at(other.far.bsearch(v.slot*2))
	_far_pairs-=v.far.size()

# Only a single identical-prefix/suffix insertion or deletion reuses the index.
# ID is intentionally not an identity key. In-place changes and reorder rebuild.
func _diff(records: Array,polygons: Array,n: int) -> String:
	var old:=_lots.size(); var prefix:=0
	while prefix<mini(n,old) and _lots[prefix].matches(records[prefix],polygons[prefix]): prefix+=1
	if prefix==n and n==old: return "hit"
	if absi(n-old)==1:
		var suffix:=0
		while suffix<mini(n,old)-prefix and _lots[old-1-suffix].matches(records[n-1-suffix],polygons[n-1-suffix]): suffix+=1
		if prefix+suffix==mini(n,old):
			if n<old:
				_remove(_lots[prefix]); _lots.remove_at(prefix)
				return "remove"
			var v:=_make(records[prefix] if prefix<records.size() else null,polygons[prefix],prefix)
			_lots.insert(prefix,v)
			for i in range(prefix+1,n): _lots[i].index=i
			_add(v)
			return "insert"
	_lots.clear(); _members.clear(); _next_slot=0; _bins=Bins.new(); _suspects.clear(); _near_edges=0; _far_pairs=0; _unsafe_count=0
	for i in n:
		var v:=_make(records[i] if i<records.size() else null,polygons[i],i)
		_lots.append(v); _add(v)
	return "rebuild"

func sorted(records: Array,polygons: Array,work: Dictionary={}) -> Array:
	_update(records,polygons,work,records.size())
	var result:=[]
	for i in indices: result.append(records[i])
	return result

static func ordered_indices(polygons: Array,records: Array,work: Dictionary={}) -> Array[int]:
	var painter = new()
	painter._update(records,polygons,work,polygons.size())
	return painter.indices

func _update(records: Array,polygons: Array,work: Dictionary,n: int):
	_candidate_pairs=0; _relation_calls=0; _stored_edges=0; _cycles=0; _pops=0
	_indexed=0; _frontier_entries=0; _bins.entries=0; _mode="hit"
	var edit:=_diff(records,polygons,n)
	if edit!="hit": indices=_order(records)
	work.assign({"mode":_mode,"edit":edit,"potential_pairs":n*(n-1)/2,"candidate_pairs":_candidate_pairs,
		"relation_calls":_relation_calls,"stored_edges":_stored_edges,"topology_pops":_pops,"cycle_breaks":_cycles,
		"indexed_lots":_indexed,"bucket_entries":_bins.entries+_frontier_entries,"cached_local_edges":_near_edges,"cached_far_pairs":_far_pairs})

func _order(records: Array) -> Array[int]:
	if _unsafe_count:
		for i in _lots.size(): _lots[i].index=i
		return _exceptional(records)
	for i in _lots.size():
		_lots[i].index=i; _lots[i].sort_id=int(records[i].get("id",i))
	var priority:=_lots.duplicate()
	priority.sort_custom(_priority)
	var result: Array[int]=[]
	var arcs: Dictionary={}; var degrees:=PackedInt32Array(); degrees.resize(priority.size())
	for i in priority.size(): priority[i].rank=i
	for back: Lot in _suspects:
		for slot in back.suspect_fronts:
			var front: Lot=_members[slot]
			if back.rank>front.rank: _arc(back.rank,front.rank,arcs,degrees)
	if arcs.is_empty():
		# All omitted pairs have disjoint x, or separated padded depths (only
		# forward or absent). A topological priority order is exactly legacy Kahn.
		_mode="certificate"
		for v: Lot in priority: result.append(v.index)
		return result
	_mode="graph"
	return _topology(priority,arcs,degrees)

func _arc(back: int,front: int,arcs: Dictionary,degrees: PackedInt32Array):
	if not arcs.has(back): arcs[back]=[]
	arcs[back].append(front); degrees[front]+=1; _stored_edges+=1

func _forward(back: Lot,front: Lot) -> bool:
	var key:=front.slot*2
	if _near(back,front):
		var pos:=back.near.bsearch(key)
		return pos<back.near.size() and back.near[pos]==key+1
	var pos:=back.far.bsearch(key)
	if pos<back.far.size() and (back.far[pos]>>1)==front.slot: return back.far[pos]==key+1
	# Far pairs have distinct depth priority, so its polarity cannot flip on edit.
	var forward:=_exact(back,front)<0
	back.far.insert(pos,key+int(forward)); _far_pairs+=1
	front.far.insert(front.far.bsearch(back.slot*2),back.slot*2+int(forward))
	return forward

# A min-heap of priority ranks released behind the current scan cursor.
static func _push(heap: Array[int],rank: int):
	var i:=heap.size(); heap.append(rank)
	while i>0:
		var parent: int=(i-1)/2
		if heap[parent]<=rank: break
		heap[i]=heap[parent]; i=parent
	heap[i]=rank

static func _pop(heap: Array[int]) -> int:
	var rank:=heap[0]; var last: int=heap.pop_back(); var i:=0
	while i*2+1<heap.size():
		var child:=i*2+1
		if child+1<heap.size() and heap[child+1]<heap[child]: child+=1
		if last<=heap[child]: break
		heap[i]=heap[child]; i=child
	if not heap.is_empty(): heap[i]=last
	return rank

# Exact Kahn with lazy forward arcs. At first inspection of rank i every lower
# rank is emitted or in blocked. Already-emitted predecessors cannot block i;
# all *higher* predecessors were found by the inversion certificate. Check the
# remaining lower ones by x only (including far-depth precedences). Afterwards
# degrees are exact for this node until emission, including across cycle breaks.
func _topology(priority: Array[Lot],arcs: Dictionary,degrees: PackedInt32Array) -> Array[int]:
	var blocked:=Bins.new(); blocked.one_d=true
	var result: Array[int]=[]; var ready: Array[int]=[]
	var done:=PackedByteArray(); done.resize(priority.size())
	var cursor:=0; var first:=0
	while result.size()<priority.size():
		var rank: int
		if not ready.is_empty(): rank=_pop(ready)
		elif cursor<priority.size():
			rank=cursor; cursor+=1
			var front:=priority[rank]
			for back: Lot in blocked.query(front):
				if not _shared_x(back,front): continue
				_candidate_pairs+=1
				if _forward(back,front): _arc(back.rank,rank,arcs,degrees)
			if degrees[rank]>0:
				blocked.update(front,true)
				continue
		else:
			while done[first]: first+=1
			rank=first; _cycles+=1
		var v:=priority[rank]
		if blocked.all.has(v): blocked.update(v,false)
		done[rank]=1; result.append(v.index); _pops+=1
		if arcs.has(rank):
			for next: int in arcs[rank]:
				degrees[next]-=1
				if next<cursor and not done[next] and degrees[next]==0: _push(ready,next)
	_frontier_entries=blocked.entries
	return result

# Nonfinite geometry or an ID without a guaranteed conversion: preserve the
# actual two-pass scan. Even a depth tie only reads IDs between eligible rows.
func _exceptional(records: Array) -> Array[int]:
	_mode="exceptional"
	var arcs: Dictionary={}; var degrees:=PackedInt32Array(); degrees.resize(_lots.size())
	for i in _lots.size():
		for j in range(i+1,_lots.size()):
			_candidate_pairs+=1
			var d:=_exact(_lots[i],_lots[j])
			if d<0: _arc(i,j,arcs,degrees)
			elif d>0: _arc(j,i,arcs,degrees)
	var result: Array[int]=[]; var done:={}
	while result.size()<_lots.size():
		var best:=-1
		for pass_index in 2:
			for i in _lots.size():
				if done.has(i) or (pass_index==0 and degrees[i]!=0): continue
				if best<0 or _lots[i].depth<_lots[best].depth or (_lots[i].depth==_lots[best].depth and int(records[i].get("id",i))<int(records[best].get("id",best))): best=i
			if best>=0: break
			_cycles+=1
		done[best]=true; result.append(best); _pops+=1
		for front: int in arcs.get(best,[]): degrees[front]-=1
	return result
