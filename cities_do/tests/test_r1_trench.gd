extends SceneTree
## R1: construction, clearance and lane connectivity of open -5m roads.
const City=preload("res://core/city_model.gd")
const Height=preload("res://core/road_height.gd")
const Network=preload("res://core/traffic_network.gd")
var passed:=0
var failed:=0

func check(ok:bool,label:String):
 if ok:passed+=1
 else:
  failed+=1
  print("FAIL ",label)

func _initialize():
 call_deferred("run")

func run():
 test_intersections()
 test_ramp_contacts()
 test_clearance()
 test_continuity()
 test_depth_cost()
 print("R1 trench: %d passed, %d failed"%[passed,failed])
 quit(1 if failed else 0)

func test_continuity():
 var city=City.new(120,120)
 var a:=Vector2(24,60)
 var b:=Vector2(40,60)
 var c:=Vector2(72,60)
 var d:=Vector2(88,60)
 check(city.add_elevated_road(PackedVector2Array([a,b]),PackedFloat64Array([0,-5])).ok,"64m descent")
 check(flat(city,b,c,-5).ok,"level extension of a ramp")
 check(city.add_elevated_road(PackedVector2Array([c,d]),PackedFloat64Array([-5,0])).ok,"64m ascent")
 check(city.roads.size()==3 and city.junctions.is_empty(),"straight grade changes keep three authored records and no junctions")
 if city.roads.size()!=3:return
 var network=Network.new()
 check(network.build(city.roads) and connected(network,0,2) and connected(network,2,0),"through lanes continue across both seams")
 for road in city.roads:
  var visible:=Height.open_pieces(road)
  check(Height.covered_pieces(road).is_empty() and visible.size()==1 and visible[0].points==road.points,"entire path stays open")

func test_depth_cost():
 var city=City.new(120,120)
 var a:=Vector2(24,60)
 var b:=Vector2(40,60)
 var c:=Vector2(72,60)
 var ramp:Dictionary=city.add_elevated_road(PackedVector2Array([a,b]),PackedFloat64Array([0,-5]),"local",false)
 var mixed:Dictionary=city.add_elevated_road(PackedVector2Array([a,b,c]),PackedFloat64Array([0,-5,-5]),"local",false)
 check(ramp.ok and mixed.ok and is_equal_approx(mixed.depth_cost_factor,(ramp.depth_cost_factor+2.0*2.0)/3.0),"only flat -5m spans use 2.00 in length-weighted cost")
 for commit in [false,true]:
  var result:=flat(city,b,c,-5,commit)
  check(result.ok and is_equal_approx(result.depth_cost_factor,2.0),"flat trench factor 2.00 commit=%s: %s"%[commit,result.get("depth_cost_factor")])

func flat(city,a:Vector2,b:Vector2,level:float,commit:bool=true,lanes:int=2)->Dictionary:
 return city.add_elevated_road(PackedVector2Array([a,b]),PackedFloat64Array([level,level]),"local",commit,lanes)

func connected(network,first:int,last:int)->bool:
 for a in network.lanes:
  if a.get("road",-1)!=first:continue
  for b in network.lanes:
   if b.get("road",-1)==last and not network.route(a.id,b.id).is_empty():return true
 return false

func test_intersections():
 for arms in [3,4]:
  var city=City.new(120,120)
  var end:=Vector2(60,60 if arms==3 else 100)
  check(flat(city,Vector2(20,60),Vector2(100,60),-5).ok,"flat host")
  for commit in [false,true]:
   var branch:=flat(city,Vector2(60,20),end,-5,commit,4)
   check(branch.ok and city.roads.size()==1+int(commit),"%d arms commit=%s: %s"%[arms,commit,branch.reason])
  if city.roads.size()!=2:continue
  check(city.junctions.size()==1 and city.junctions[0].height_m==-5 and city.junctions[0].arms.size()==arms,"one -5m junction with %d arms"%arms)
  var network=Network.new()
  check(network.build(city.roads) and connected(network,0,1) and connected(network,1,0),"turns in both directions")
  check(flat(city,Vector2(100,60),Vector2(112,60),-5).ok,"extend after intersection")

func test_ramp_contacts():
 for levels in [[0,-5],[-5,0],[-10,0]]:
  var city=City.new(120,120)
  var length:=32 if levels[0]==-10 else 16
  var start:=Vector2(60,78-length)
  var end:=Vector2(60,80)
  check(flat(city,Vector2(20,80),Vector2(100,80),levels[1]).ok,"ramp host")
  var slope:=PackedVector2Array([start,end])
  var blocked:Dictionary=city.add_elevated_road(slope,PackedFloat64Array(levels),"local",false)
  check(not blocked.ok and blocked.reason=="수직 간격 부족","no partial slope overlap at host: %s"%str(levels))
  var profile:=PackedFloat64Array([levels[0],levels[1],levels[1]])
  var ramp:Dictionary=city.add_elevated_road(PackedVector2Array([start,Vector2(60,78),end]),profile)
  check(ramp.ok and city.roads.size()==2 and city.roads[1].heights_m==profile,"%s ramp + flat landing: %s"%[levels,ramp.reason])
  if not ramp.ok:continue
  var network=Network.new()
  check(network.build(city.roads) and connected(network,0,1) and connected(network,1,0),"ramp and host connected: %s"%str(levels))

func test_clearance():
 for other in [0,5,-10,-15]:
  for reverse in [false,true]:
   var city=City.new(120,120)
   var allowed:bool=absf(other+5)>=10
   check(flat(city,Vector2(20,60),Vector2(100,60),other if reverse else -5).ok,"clearance host")
   if reverse and other==5:
    var pier:=flat(city,Vector2(60,20),Vector2(60,100),-5,false)
    check(not pier.ok and pier.reason=="교각과 겹침","10m clearance does not remove an existing pier")
   # Mid-span, not through the existing pier at x=60.
   var crossing:=flat(city,Vector2(64,20),Vector2(64,100),-5 if reverse else other)
   check(crossing.ok==allowed and (allowed or crossing.reason=="수직 간격 부족") and city.roads.size()==1+int(allowed),"-5/%d reverse=%s: %s"%[other,reverse,crossing.reason])
   if allowed and crossing.ok:
    var network=Network.new()
    check(city.junctions.is_empty() and network.build(city.roads) and not connected(network,0,1) and not connected(network,1,0),"separate levels have no turning lanes")
