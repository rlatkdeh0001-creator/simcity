extends SceneTree
## Exact bytes (ordered input indices AND returned records), versus the untouched 2378c96 painter.
const Order = preload("res://core/isometric_order.gd")
const Old = preload("res://tests/fixtures/isometric_order_2378c96.gd")
var checks := 0
var failures := 0

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)

func rect(x: float, y: float, w: float, h: float, angle := 0.0) -> PackedVector2Array:
	var p := PackedVector2Array()
	for v: Vector2 in [Vector2.ZERO,Vector2(w,0),Vector2(w,h),Vector2(0,h)]:
		p.append(v.rotated(angle) + Vector2(x,y))
	return p

func compare(order, p: Array, r: Array, label: String) -> Dictionary:
	var expected := Old.ordered_indices(p,r)
	var rows := []
	for i in expected: rows.append(r[i])
	var before := var_to_bytes([p,r])
	var work := {}
	var got: Array = order.sorted(r,p,work)
	check(var_to_bytes(order.indices)==var_to_bytes(expected),label+" index bytes")
	check(var_to_bytes(rows)==var_to_bytes(got),label+" record bytes")
	check(before==var_to_bytes([p,r]),label+" immutable inputs")
	for i in expected.size():
		if not is_same(got[i],r[expected[i]]): check(false,label+" stale dictionary"); break
	return work

func _initialize():
	var cold := Order.new()
	compare(cold,[],[],"empty")
	for seed_value in [1,2,913,99123,7113,837729,12377,781,922]:
		var rng:=RandomNumberGenerator.new();rng.seed=seed_value
		var p:=[];var r:=[]
		for i in 75:
			p.append(rect(rng.randf_range(-18,18),rng.randf_range(-20,20),rng.randf_range(0.001,10),rng.randf_range(0.002,9),rng.randf_range(-PI,PI)))
			var row:={"level":rng.randi_range(1,55),"slot":i}
			if i%4: row.id = str(rng.randi_range(-5,5)) if i%2 else rng.randi_range(-3,3)
			r.append(row)
		compare(cold,p,r,"mixed rotated %d"%seed_value)
		check(var_to_bytes(Order.ordered_indices(p,r))==var_to_bytes(Old.ordered_indices(p,r)),"static API %d"%seed_value)
		var replacement:=r.duplicate(true);replacement[4].level+=1
		var w:=compare(cold,p,replacement,"new city same geometry")
		check(w.mode=="hit" and w.relation_calls==0,"replaced dictionaries never cached")
		p[4][0]+=Vector2(3,8)
		compare(cold,p,replacement,"in-place vertex mutation")
		p.reverse();replacement.reverse();compare(cold,p,replacement,"reverse rows")
	var edge_polys:=[rect(0,0,1,1),rect(0,0,1,1),rect(2-0.000009,0,1,1),rect(2-0.000011,0,1,1),rect(0,0,0,0),PackedVector2Array(),rect(-90,-60,4000,0.1,-0.23),rect(-5,-5,1,1),rect(-4,-4,1,1),rect(1600000,-1600000,10,8,0.3)]
	var ids:=[]
	for i in edge_polys.size(): ids.append({"slot":i,"id":0})
	compare(cold,edge_polys,ids,"identical/touching/EPS/empty/oversize/large coord")
	# With duplicate/missing ids, moving insertion changes the fallback index used as id.
	ids[3].erase("id");ids.insert(2,{"id":3});edge_polys.insert(2,rect(0,0,1,1))
	compare(cold,edge_polys,ids,"missing and explicit id ties")
	strict_ids_and_cardinality()
	cycle_and_exceptional()
	counterexample()
	work_cases()
	print("RESULT %d/%d E5e painter checks passed"%[checks-failures,checks])
	quit(1 if failures else 0)

func static_case(p: Array,r: Array,want: Array,label: String):
	var expected:=Old.ordered_indices(p,r)
	var work:={}; var got:=Order.ordered_indices(p,r,work)
	check(expected==want,label+" oracle witness")
	check(var_to_bytes(got)==var_to_bytes(expected),"%s static got %s expected %s"%[label,got,expected])

func strict_ids_and_cardinality():
	var p:=[rect(12,0,1,1)]; var r:=[{"id":null}]
	var order:=Order.new(); var oracle:=Old.new(); var work:={}
	static_case(p,r,[0],"null singleton")
	# A fresh dictionary on every call also checks that hits don't return stale records.
	# Absent means the current index; an explicit null is a different signature.
	for step in 5:
		r=[{}] if step in [2,3] else [{"id":null}]
		var expected:=oracle.sorted(r,p); var got:=order.sorted(r,p,work)
		check(oracle.indices==[0] and var_to_bytes(order.indices)==var_to_bytes(oracle.indices),"singleton step %d indices got %s"%[step,order.indices])
		check(var_to_bytes(got)==var_to_bytes(expected) and got.size()==1 and is_same(got[0],r[0]),"singleton step %d current record"%step)
		check((work.get("edit")=="hit")== (step in [1,3]),"singleton step %d signature transition"%step)
	p.append(rect(0,0,1,1)); r.append({"id":Vector2.ZERO})
	static_case(p,r,[1,0],"distinct depths with nonconvertible ids")
	var got:=order.sorted(r,p,work); var expected:=oracle.sorted(r,p)
	check(var_to_bytes(got)==var_to_bytes(expected) and var_to_bytes(order.indices)==var_to_bytes(oracle.indices),"distinct depths instance")
	static_case([p[0]],[],[0],"one polygon no records")
	static_case(p,[{}],[1,0],"two distinct depths one record")
	static_case(p,[],[1,0],"two distinct depths no records")
	static_case([p[0]],[{}, {"id":null}],[0],"extra record ignored")
	static_case([],r,[],"no polygons extra records")

func cycle_and_exceptional():
	var p:=[];var r:=[];var order:=Order.new()
	# Coincident ray sections, consecutive depth differences < EPS, endpoints > EPS.
	# i<j precedence yields A->B->C->A. The unrelated high-priority-number node
	# must be emitted *before* breaking the cycle (legacy's global two-pass rule).
	for d: float in [0.000016,0.000008,0.0]:
		p.append(PackedVector2Array([Vector2(-1+d/2,1+d/2),Vector2(1+d/2,-1+d/2)]));r.append({"id":0})
	p.append(rect(50,30,1,1));r.append({"id":1})
	var w:=compare(order,p,r,"actual EPS cycle and unrelated ready node")
	check(order.indices==[3,2,0,1] and w.cycle_breaks==1,"global ready before min remaining cycle break")
	p.remove_at(1);r.remove_at(1);compare(order,p,r,"remove cycle member")
	p.append(PackedVector2Array([Vector2(NAN,0),Vector2(0,1)]));r.append({"id":0})
	w=compare(order,p,r,"nonfinite vertex")
	check(w.mode=="exceptional","nonfinite input does not enter geometric certificate")
	p.pop_back();r.pop_back();compare(order,p,r,"remove unsafe geometry")

func counterexample():
	var a:=PackedVector2Array([Vector2(5,5),Vector2(7,3),Vector2(7.5,3.5),Vector2(5.5,5.5)])
	var b:=PackedVector2Array([Vector2(8,5),Vector2(9,4),Vector2(9.5,4.5),Vector2(8.5,5.5)])
	var c:=PackedVector2Array([Vector2(12,32),Vector2(1,-1),Vector2(1.5,-0.5),Vector2(12.5,32.5)])
	var p:=[a,b];var r:=[{"id":1},{"id":2}];var order:=Order.new()
	compare(order,p,r,"before inversion")
	p.append(c);r.append({"id":3});var added:=compare(order,p,r,"C blocks A, disjoint-depth A still blocks B")
	check(order.indices==[2,0,1],"explicit counterexample, not [1,2,0]")
	check(added.edit=="insert" and added.mode=="graph" and added.indexed_lots==1,"certificate-to-graph incremental")
	# Append an unrelated empty column while the inversion remains: previously
	# needed far A->B must still block B, but must not invoke relation again.
	p.insert(1,rect(-140,-50,2,2));r.insert(1,{"id":1})
	var w:=compare(order,p,r,"graph insert after cached far blocker")
	check(w.mode=="graph" and w.edit=="insert" and w.indexed_lots==1 and w.relation_calls==0,"fallback reuses survivor pairs despite index shifts")
	p.remove_at(1);r.remove_at(1);w=compare(order,p,r,"graph remove after cached far blocker")
	check(w.mode=="graph" and w.edit=="remove" and w.indexed_lots==0 and w.relation_calls==0,"fallback remove reuses survivor pairs")
	p.pop_back();r.pop_back();var removed:=compare(order,p,r,"after inversion removed")
	check(removed.edit=="remove" and removed.relation_calls==0,"remove inversion without rediscovery")

func work_cases():
	var p:=[];var r:=[];var order:=Order.new()
	for i in 256:
		# Same shared ray has many mandatory *forward* precedences, none need storage.
		p.append(rect(i*3,i*3,2,2));r.append({"id":-i,"level":1+i%33})
	var w:=compare(order,p,r,"dense x sparse depth")
	print("WORK ray-cold ",w)
	check(w.relation_calls<256 and w.stored_edges==0 and w.mode=="certificate" and w.topology_pops==0,"dense forward edges implicit")
	var at:=37;p.insert(at,rect(0.25,0.25,2,2));r.insert(at,{"id":-11})
	w=compare(order,p,r,"middle insertion");print("WORK ray-insert ",w)
	check(w.indexed_lots==1 and w.edit=="insert" and w.candidate_pairs<8 and w.relation_calls<8,"only changed neighbors on insert")
	p.remove_at(12);r.remove_at(12);w=compare(order,p,r,"middle deletion");print("WORK ray-remove ",w)
	check(w.indexed_lots==0 and w.edit=="remove" and w.candidate_pairs==0 and w.relation_calls==0,"no rediscovery on removal")
	p.clear();r.clear()
	for i in 384:
		var x:=i%24;var y:=floori(i/24.0)
		p.append(rect(x*3+(12 if x>=12 else 0),y*3+(12 if y>=9 else 0),2,2));r.append({"id":i+1})
	w=compare(order,p,r,"small scaled corridor lattice");print("WORK grid-cold ",w)
	check(w.mode=="certificate" and w.relation_calls<4*p.size() and w.candidate_pairs<4*p.size(),"grid requires local pairs only")
