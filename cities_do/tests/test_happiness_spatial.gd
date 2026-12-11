extends SceneTree
var count:=0
var failed:=0
func check(value:bool,message:String):
 count+=1
 if not value:failed+=1;push_error(message)
func _initialize():run.call_deferred()
func building(id:int,point:Vector2,zone:String="residential")->Dictionary:
 return {"id":id,"road":0,"position":point,"polygon":PackedVector2Array(),"zone":zone,"level":1,"power":true,"water":true,"occupants":4,"eligible":4,"employed":4}
func facility(id:int,point:Vector2,kind:String)->Dictionary:
 return {"id":id,"road":0,"position":point,"polygon":PackedVector2Array([point+Vector2(-8,-8),point+Vector2(8,-8),point+Vector2(8,8),point+Vector2(-8,8)]),"kind":kind,"capacity":15000}
func same(a:Variant,b:Variant)->bool:
 if typeof(a)!=typeof(b):return false
 if a is Dictionary:
  # Historical oracle retains the removed zero commute factor; preserve every
  # other field and numeric comparison under the approved thirteen-factor policy.
  if a.has("base") and b.has("commute") and not a.has("commute") and b.commute==0:
   b=b.duplicate();b.erase("commute")
  if a.size()!=b.size():return false
  for k in a:
   if not b.has(k) or not same(a[k],b[k]):return false
  return true
 if a is Array:
  if a.size()!=b.size():return false
  for i in range(a.size()):
   if not same(a[i],b[i]):return false
  return true
 return a==b
# Only one industrial fixture ID receives a supply loss in each of these comparisons.
# Full same-policy serial equality covers its update presence and all published
# fields. Keep every other ID and result key (including all upgrades and the city
# average) exact against the frozen oracle. In these fixtures the affected ID
# cannot qualify for growth; its hold and score still match on bucket/day updates.
func same_with_outage(actual:Dictionary,frozen:Dictionary,serial:Dictionary,id:int,scheduled:bool)->bool:
 if actual!=serial:return false
 var a:=actual.duplicate();var b:=frozen.duplicate()
 if not a.has("updates") or not b.has("updates"):return false
 a.updates=actual.updates.duplicate();b.updates=frozen.updates.duplicate()
 if scheduled:
  if not a.updates.has(id) or not b.updates.has(id):return false
  for key in ["initialized","housing","target","factors","held_seconds"]:
   if not a.updates[id].has(key) or not b.updates[id].has(key) or not same(a.updates[id][key],b.updates[id][key]):return false
 a.updates.erase(id);b.updates.erase(id)
 return same(a,b)

func run():
 var source:=FileAccess.get_file_as_string("res://simulation/HappinessCore.World.cs")
 check(source.contains("IndexSpatial()"),"production world must build spatial candidate indices")
 var actual=load("res://simulation/HappinessCore.cs").new();var reference=load("res://tests/reference/HappinessReferenceCore.cs").new()
 var serial=load("res://simulation/HappinessCore.cs").new();serial.SetParallelWorkers(0)
 actual.SetParallelWorkers(2)
 var buildings:Array=[];var facilities:Array=[]
 var rng:=RandomNumberGenerator.new();rng.seed=20261116
 for i in range(120):
  var p:=Vector2(rng.randf_range(-1400,1400),rng.randf_range(-1400,1400))
  var b:=building(i+1,p,"industrial" if i%4==0 else "residential");b.level=i%5+1;buildings.append(b)
 for i in range(12):facilities.append(facility(1000+i,Vector2(rng.randf_range(-1200,1200),rng.randf_range(-1200,1200)),["park","health","police","fire","education","pollution"][i%6]))
 # Centres are deliberately distant while their road anchors coincide. Do not cull by lot centres.
 buildings.append(building(751,Vector2(0,12000)));facilities.append(facility(2000,Vector2(0,-12000),"park"))
 var config:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://core/happiness_config.json"))
 var roads:=PackedFloat64Array([0,-2000,0,2000,0])
 for core in [actual,reference,serial]:core.Configure(config);core.SetWorld(buildings,facilities,roads)
 for tick in range(160):
  var seconds:float=86400 if tick in [76,153] else 48
  check(same(actual.Tick(seconds,PackedInt64Array()),reference.Tick(seconds,PackedInt64Array())),"reference tick/update/bucket output exact at %d"%tick)
  serial.Tick(seconds,PackedInt64Array())
 for b in buildings:check(same(actual.Preview(b.id),reference.Preview(b.id)),"spatial result exact for building "+str(b.id))
 # Edit topology, source, park polygon, population fixture, level, power, removal and insertion.
 buildings[1].position+=Vector2(600,-900);buildings[2].employed=0;buildings[3].level=5;buildings[4].power=false;buildings.remove_at(6)
 facilities[0].polygon=PackedVector2Array([Vector2(-1500,-1500),Vector2(1500,-1500),Vector2(1500,1500),Vector2(-1500,1500)])
 facilities.remove_at(5);buildings.append(building(9999,Vector2(-601,-601)))
 roads=PackedFloat64Array([0,-2000,0,0,0,0,0,0,2000,0,1,0,-1000,0,1000])
 for core in [actual,reference,serial]:core.SetWorld(buildings,facilities,roads)
 var edit_outage_id:int=buildings[4].id
 for tick in range(80):
  var scheduled:bool=(160+tick)%75==edit_outage_id%75 # These ticks cross no day boundary.
  check(same_with_outage(actual.Tick(48,PackedInt64Array()),reference.Tick(48,PackedInt64Array()),serial.Tick(48,PackedInt64Array()),edit_outage_id,scheduled),"changed world exact with same-policy outage row at "+str(tick))
 # Public Inspect dictionaries must not let a caller poison the private target cache.
 actual.Inspect(1).factors.goods=-1000.0;reference.Inspect(1).factors.goods=-1000.0
 check(same(actual.Preview(1),reference.Preview(1)),"public factor mutation cannot alter a fresh preview")
 for tick in range(75):
  var scheduled:bool=(240+tick)%75==edit_outage_id%75
  check(same_with_outage(actual.Tick(48,PackedInt64Array()),reference.Tick(48,PackedInt64Array()),serial.Tick(48,PackedInt64Array()),edit_outage_id,scheduled),"bucket restores factors after public mutation "+str(tick))
 # Stable cached preview must not repeat native factor evaluation or source scanning.
 var before:Dictionary=actual.CacheStats()
 for b in buildings:actual.Preview(b.id)
 var after:Dictionary=actual.CacheStats()
 check(before==after,"unchanged cached target inputs perform no extra scoring/source scans")
 for seed_value in [42,20261114]:
  rng.seed=seed_value
  var left=load("res://simulation/HappinessCore.cs").new();var right=load("res://tests/reference/HappinessReferenceCore.cs").new()
  var serial_seed=load("res://simulation/HappinessCore.cs").new();serial_seed.SetParallelWorkers(0)
  left.SetParallelWorkers(2)
  var seeded:Array=[]
  for i in range(36):
   var b:=building(i+1,Vector2(rng.randf_range(-800,800),rng.randf_range(-800,800)),"industrial" if i%5==0 else "residential");b.level=rng.randi_range(1,5);seeded.append(b)
  for core in [left,right,serial_seed]:core.Configure(config);core.SetWorld(seeded,facilities,roads)
  for tick in range(80 if "--t3-short" in OS.get_cmdline_user_args() else 5400):
   var supply:=PackedInt64Array()
   if tick%100==0:supply=PackedInt64Array([1,1,0 if tick%200==0 else 1])
   var scheduled:bool=tick%75==1 or (tick+1)%1800==0
   check(same_with_outage(left.Tick(48,supply),right.Tick(48,supply),serial_seed.Tick(48,supply),1,scheduled),"three-day exact with same-policy outage row seed=%d tick=%d"%[seed_value,tick])
  check(same(left.CityHappiness(),right.CityHappiness()),"three-day weighted average seed="+str(seed_value))
 print("RESULT ",count-failed," passed ",failed," failed");quit(1 if failed else 0)
