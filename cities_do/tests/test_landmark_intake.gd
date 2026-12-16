extends SceneTree
const City=preload("res://core/city_model.gd")
const IDS=["clock-square","central-station","world-expo","sky-tower"]
const POP=[5000,25000,50000,100000]
const COST=[50000,150000,300000,600000]
var checks:=0
var failures:=0
# Supply the population read publication, not 100,000 dummy agents.
class Census extends "res://core/population.gd":
 var count:=0
 func stats()->Dictionary:
  var result:=super.stats();result.population=count;return result
func check(ok:bool,label:String)->bool:
 checks+=1
 if not ok:failures+=1;printerr("FAIL ",label)
 return ok
func _initialize():run.call_deferred()
func run():
 for i in IDS.size():
  var id:String=IDS[i];var city=City.new(120,100,42);city.funds=1000000
  var pub=city.public_facilities
  if not check(pub.entries.has(id),id+" exists in the public placement registry"):continue
  city.add_road(PackedVector2Array([Vector2(2,40),Vector2(110,40)]),"local",true,4)
  var point:=Vector2(70,37.5-float(pub.entries[id].depth)/2)
  var census:=Census.new();var population=city.population;city.population=census
  check(pub.price(id)==COST[i],id+" design price")
  census.count=POP[i]-1;city.evaluate_milestones(census.count)
  var before:int=city.funds
  check(not pub.place(id,point,0,true).ok and city.funds==before and pub.locked_reason(id).contains("단계"),id+" one below first crossing")
  census.count=POP[i];city.evaluate_milestones(census.count);before=city.funds
  check(not pub.place(id,point,0,true).ok and city.funds==before,id+" additional condition required at population threshold")
  match id:
   "clock-square":
    for j in 5:
     var park:Dictionary=pub.place("park-pocket-2x2",Vector2(10+j*5,36.5),0,true)
     check(park.ok,"real park "+str(j))
   "central-station":
    city.transit_lines.append({"id":1,"kind":"freight"});check(not pub.place(id,point,0,true).ok,"freight alone is not a passenger line")
    city.transit_lines.append({"id":2,"kind":"bus"})
   "world-expo":
    city.utilities.power_snapshot={"groups":[{"trade_port":{"id":"a"},"export_kw":2.0},{"trade_port":{"id":"b"},"import_kw":1.0}]}
    city.utilities.water_snapshot={"groups":[{"water_export_port":{"id":"a"},"water_export":10.0},{"water_import_port":{"id":"c"},"water_import":0.0}]}
    check(not pub.place(id,point,0,true).ok,"duplicate town and idle port do not count")
    city.utilities.water_snapshot.groups[1].water_import=1.0
   "sky-tower":
    for j in 19:city.buildings.append({"id":200+j,"level":5,"size":2,"x":2+j*3,"y":70,"zone":"commercial"})
    city.buildings.append({"id":220,"level":4,"size":2,"x":62,"y":70,"zone":"commercial"})
    check(not pub.place(id,point,0,true).ok,"nineteen final-stage buildings aren't twenty")
    city.buildings.back().level=5
  census.count=POP[i]-1;before=city.funds;city.evaluate_milestones(census.count)
  check(pub.preview(id,point,0,true).ok and city.funds==before,id+" retains earned stage after decline")
  city.funds=COST[i]-1
  check(pub.place(id,point,0,true).get("code")=="insufficient_funds",id+" cannot place without funds")
  city.funds=COST[i]
  var placed:Dictionary=pub.place(id,point,0,true)
  if check(placed.ok and city.funds==0,id+" places and charges once: "+str(placed.get("reason"))):
   check(not pub.place(id,Vector2(92,point.y),0,true).ok and pub.lots.filter(func(x):return x.public_asset_id==id).size()==1,id+" unique per city")
   check(pub.remove(placed.record.id) and city.funds==0,id+" demolition has no refund")
   city.funds=COST[i];check(pub.preview(id,point,0,true).ok,id+" becomes available after demolition")
  city.population=population
 print("RESULT %d/%d landmark intake checks passed"%[checks-failures,checks]);quit(1 if failures else 0)
