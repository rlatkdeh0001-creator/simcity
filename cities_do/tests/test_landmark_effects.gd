extends SceneTree
## Effects-only integration: seed the same public lot records that placement owns.
const City=preload("res://core/city_model.gd")
var checks:=0
var failed:=0
func check(ok:bool,label:String):
 checks+=1
 if not ok:failed+=1;printerr("FAIL "+label)
func lot(c,asset:String,point:Vector2,enabled:=true)->Dictionary:
 var row:Dictionary={"id":c.next_id,"public_asset_id":asset,"engine":"landmark","effect_enabled":enabled,"position":point,"polygon":c.public_facilities.polygon(point,8,8,0),"front_road_id":-1,"utility_id":-1,"capacity":{}}
 c.next_id+=1;c.public_facilities.lots.append(row);c._simulation_world_changed()
 return row
func town():
 var c=City.new(480,100,42)
 # Centers in cells: near, exactly 375 away (=1500m), outside, and unserved.
 for b in [[75,20,true],[150,384,true],[225,388,true],[300,30,false]]:
  c.buildings.append({"id":b[0],"zone":"residential","x":b[1],"y":9,"size":2,"level":1,"has_power":true,"has_water":b[2],"score":0.0,"asset_id":""})
 c.next_id=301;c.population.sync(c.buildings)
 return c
func step(c):
 c.advance_society(c.config.development_interval_seconds)
 if c.simulation!=null:
  check(c.simulation.validation_publish(),"native publishes accepted society step");c.simulation.resume()
func test_happiness(native:bool):
 var plain=town();var boosted=town();var center:=Vector2(10,10)
 var clock:=lot(boosted,"clock-square",center);var tower:=lot(boosted,"sky-tower",Vector2(440,40))
 if native:boosted.enable_simulation_worker();boosted.simulation.worker.Suspend()
 step(plain);step(boosted)
 var deltas:Array=[]
 for id in [75,150,225,300]:deltas.append(boosted.happiness.inspect(id).actual-plain.happiness.inspect(id).actual)
 print("happiness(native=%s) actual deltas=%s"%[native,deltas]);check(deltas==[8.0,8.0,3.0,0.0],"actual happiness includes radius and city bonuses, never bypasses supply")
 check(boosted.happiness.average_value()==plain.happiness.average_value()+8,"resident-weighted published average uses actual happiness")
 check(boosted.demolish("public_facility",clock.id).ok,"remove active clock")
 step(boosted);check(boosted.happiness.preview(75).factors.get("landmark",0)==3,"clock removal invalidates target without removing tower bonus")
 check(boosted.demolish("public_facility",tower.id).ok,"remove active tower")
 lot(boosted,"clock-square",center,false);step(boosted)
 check(boosted.happiness.preview(75).target==plain.happiness.preview(75).target,"removed tower and disabled clock leave no score bonus")
 if native:boosted.simulation.shutdown()
func test_immigration(native:bool):
 var c=town();var tower:=lot(c,"sky-tower",Vector2(440,40));var counts:Array=[]
 for i in range(4):step(c);counts.append(c.population.stats().households)
 # Booting from this point must carry four successful, tower-eligible admissions.
 if native:c.enable_simulation_worker();c.simulation.worker.Suspend()
 step(c);counts.append(c.population.stats().households)
 print("immigration(native=%s) actual households=%s"%[native,counts]);check(counts==[1,2,3,4,6],"one additional household per five eligible admissions, including checkpoint continuation")
 var population:Dictionary=c.simulation.export_validation_state().population if native else c.population.core.ExportCityCheckpoint()
 check(population.people.size()==12 and population.people.all(func(p):return p.origin=="immigrant"),"bonus creates real immigrant adults, not demand or capacity")
 check(c.public_facilities.remove(tower.id),"remove tower")
 step(c);step(c);step(c);check(c.population.stats().households==8,"existing housing capacity remains binding")
 if native:c.simulation.shutdown()
func trade_city(expo:bool):
 var c=City.new(100,100);var port:Vector2=c.power.ports[0].position;var plant:=Vector2(96,200)
 check(c.power.add_wire(PackedVector2Array([port,plant])).ok and c.water.add_pipe(PackedVector2Array([port,plant])).ok,"actual connected utility exports")
 c.power.add_plant(plant,200);c.water.add_facility(plant,"water",100)
 if expo:lot(c,"world-expo",Vector2(60,60))
 return c
func test_exports(cadence:bool):
 var plain=trade_city(false);var boosted=trade_city(true);var revenues:Array=[]
 for c in [plain,boosted]:
  var before:float=c.treasury_balance()
  if cadence:c.advance_utilities(3600)
  else:c.advance_power(24);c.advance_water(1)
  revenues.append(c.treasury_balance()-before)
 print("exports(cadence=%s) actual treasury revenues=%s"%[cadence,revenues]);check(revenues[0]>0 and is_equal_approx(revenues[1],revenues[0]*1.15),"expo raises actual settled export revenue by 15%")
 check(plain.power.exported_kwh==boosted.power.exported_kwh and plain.power.exported_kwh>0 and plain.water.exported_water_m3==boosted.water.exported_water_m3 and plain.water.exported_water_m3>0,"export quantity and supply unchanged")
 check(plain.water.water_sales_doth>0 and is_equal_approx(boosted.water.water_sales_doth,plain.water.water_sales_doth*1.15),"metered water sale rises by unit price")
 check(boosted.public_facilities.remove(boosted.public_facilities.lots[0].id),"demolish expo between billing intervals")
 var after:float=boosted.treasury_balance()
 if cadence:boosted.advance_utilities(3600)
 else:boosted.advance_power(24);boosted.advance_water(1)
 check(is_equal_approx(boosted.treasury_balance()-after,revenues[0]),"no stale export premium after demolition")
func _initialize():run.call_deferred()
func run():
 for native in [false,true]:
  test_happiness(native);test_immigration(native);test_exports(native)
 print("LANDMARK_EFFECTS checks=%d failed=%d"%[checks,failed]);quit(1 if failed else 0)
