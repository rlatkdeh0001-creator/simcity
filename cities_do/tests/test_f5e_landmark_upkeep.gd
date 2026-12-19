extends SceneTree
## F5e: landmark monthly operating cost (temporary 0.5% of construction, ECONOMY_BALANCE.csv)
## joins the public facility upkeep flow: real debit, the existing budget upkeep row and the
## building info upkeep row. Track inside the central station stays part of the station (0).
const City=preload("res://core/city_model.gd")
const Save=preload("res://core/save_game.gd")
const Info=preload("res://core/asset_money_info.gd")
const IDS=["clock-square","central-station","world-expo","sky-tower"]
const UPKEEP=[250,750,1500,3000]
const COST=[50000,150000,300000,600000]
var checks:=0
var failures:=0
class Census extends "res://core/population.gd":
 func stats()->Dictionary:
  var result:=super.stats();result.population=25000;return result
func check(ok:bool,label:String)->bool:
 checks+=1
 if ok:print("PASS "+label)
 else:failures+=1;push_error("FAIL "+label)
 return ok
func _initialize():run.call_deferred()
func run():
 test_amounts()
 test_billing_and_demolition()
 test_station_track()
 test_budget_row()
 test_save_load()
 print("RESULT %d/%d F5e landmark upkeep checks passed"%[checks-failures,checks])
 quit(1 if failures>0 else 0)
func lot(c,asset:String,point:Vector2)->Dictionary:
 var row:Dictionary={"id":c.next_id,"public_asset_id":asset,"engine":"landmark","effect_enabled":true,"position":point,"polygon":c.public_facilities.polygon(point,8,8,0),"front_road_id":-1,"utility_id":-1,"capacity":{}}
 c.next_id+=1;c.public_facilities.lots.append(row);c._simulation_world_changed()
 return row
func test_amounts():
 var c=City.new(120,100,42);var pub=c.public_facilities
 for i in IDS.size():
  var id:String=IDS[i]
  check(pub.upkeep(id)==UPKEEP[i] and is_equal_approx(UPKEEP[i],COST[i]*0.005),"%s upkeep %d = 0.5%% of %d"%[id,UPKEEP[i],COST[i]])
  check(pub.balance.number("landmark.%s.upkeep"%id)==UPKEEP[i],id+" upkeep comes from ECONOMY_BALANCE.csv")
  var rows:Array=Info.rows(c,id)
  check(rows.any(func(r):return r.id=="upkeep" and r.value==UPKEEP[i] and r.text=="−"+c.Economy.format_amount(UPKEEP[i])+"/월"),id+" building info shows the upkeep row")
 var packaged=preload("res://core/public_balance.gd").new()
 packaged.reload("res://assets/economy/ECONOMY_BALANCE.csv.txt")
 check(IDS.all(func(id):return packaged.number("landmark.%s.upkeep"%id)==pub.balance.number("landmark.%s.upkeep"%id)),"packaged CSV copy carries the same landmark upkeep rows")
func test_billing_and_demolition():
 for i in IDS.size():
  var c=City.new(120,100,42);var pub=c.public_facilities
  var infra:int=c.infrastructure_upkeep()
  check(pub.monthly_upkeep()==0,IDS[i]+": no landmark -> landmark upkeep 0")
  var funds:int=c.funds;pub.bill_months(0,1)
  check(c.funds==funds-infra,IDS[i]+": no landmark charges nothing extra")
  var row:=lot(c,IDS[i],Vector2(60,60))
  check(pub.monthly_upkeep()==UPKEEP[i],IDS[i]+" joins monthly_upkeep: %d"%pub.monthly_upkeep())
  funds=c.funds;pub.bill_months(1,2)
  check(c.funds==funds-UPKEEP[i]-infra and is_equal_approx(c._upkeep_per_day,UPKEEP[i]+infra),IDS[i]+" debited once at the month boundary on the upkeep line")
  funds=c.funds;pub.bill_months(2,2)
  check(c.funds==funds,IDS[i]+" same day bills nothing")
  check(pub.remove(row.id) and pub.monthly_upkeep()==0,IDS[i]+" demolition -> upkeep 0")
  funds=c.funds;pub.bill_months(2,3)
  check(c.funds==funds-infra,IDS[i]+" no charge after demolition")
func station_city():
 var c=City.new(120,120,42)
 c.population_enabled=false;c.happiness_enabled=false
 c.add_road(PackedVector2Array([Vector2(10,60),Vector2(110,60)]),"local",true,4)
 c.population=Census.new();c.evaluate_milestones(25000);c.funds=1000000
 var prerequisite:Dictionary={"id":99,"kind":"bus"}
 c.transit_lines.append(prerequisite)
 var placed:Dictionary=c.public_facilities.place("central-station",Vector2(60,49),0,true)
 c.transit_lines.erase(prerequisite)
 return [c,placed]
func test_station_track():
 var pair:Array=station_city();var c=pair[0];var placed:Dictionary=pair[1]
 if not check(placed.ok,"central station placed: %s"%placed.get("reason","")):return
 var internal:Array=c.transit_routes.filter(func(r):return r.has("station_id"))
 check(internal.size()>0,"station has internal track")
 check(preload("res://core/infrastructure_cost.gd").monthly_upkeep([],internal)==0,"track inside the central station stays 0")
 check(c.public_facilities.monthly_upkeep()==750,"central station charges 750 through the station")
func fixture():
 var c=City.new(100,100);c.happiness_enabled=false
 c.buildings.append({"id":1,"x":20,"y":48,"size":2,"level":1,"zone":"residential","power_demand_kw":80.0,"water_demand_m3_day":20.0,"sewage_return_ratio":.8})
 c.next_id=2
 var port:Vector2=c.power.ports[0].position;var end:=Vector2(96,200)
 c.power.add_wire(PackedVector2Array([port,end]));c.water.add_pipe(PackedVector2Array([port,end]))
 c.enable_taxation()
 return c
func test_budget_row():
 var c=fixture();lot(c,"sky-tower",Vector2(60,60))
 var expected:int=c.public_facilities.monthly_upkeep()+c.infrastructure_upkeep()
 for i in range(3600):c.advance_utilities(1)
 var funds:int=c.funds
 c.clock.game_seconds=86400;c._assess_tax_boundary()
 var s:Dictionary=c.economic_status()
 check(s.get("available",false) and is_equal_approx(s.facility_upkeep,expected) and expected>=3000,"economic facility upkeep includes the landmark: %s vs %d"%[s.get("facility_upkeep"),expected])
 var budget=preload("res://core/budget_window.gd").new();root.add_child(budget);budget.open(c)
 var policy:int=s.get("policy_upkeep",0)
 check(budget.values.upkeep.text==budget.amount(expected+policy),"existing upkeep row shows the landmark total: %s"%budget.values.upkeep.text)
 check(not budget.values.keys().any(func(k):return "landmark" in str(k)),"no new budget row")
 budget.queue_free()
func test_save_load():
 var pair:Array=station_city();var c=pair[0]
 if not check(pair[1].ok,"station for save"):return
 var charge:int=c.public_facilities.monthly_upkeep()+c.infrastructure_upkeep()
 c.clock.game_seconds=5*86400.0+100.0
 var path:=ProjectSettings.globalize_path("res://.godot/f5e-upkeep-%s.cdsave"%Crypto.new().generate_random_bytes(8).hex_encode())
 var saved:Dictionary=Save.save(c,path)
 var loaded:Dictionary=Save.load_game(path) if saved.ok else {"ok":false}
 if check(loaded.ok and loaded.city.funds==c.funds,"save->load (also a pre-F5e save: no upkeep field) charges no lump sum"):
  var l=loaded.city;var before:int=l.funds
  check(l.public_facilities.monthly_upkeep()==750,"loaded station keeps 750 upkeep")
  l.clock.game_seconds=6*86400.0+100.0
  check(l.funds==before-charge,"next month boundary bills exactly once: %d vs %d"%[before-l.funds,charge])
  l.clock.game_seconds=6*86400.0+200.0
  check(l.funds==before-charge,"no second debit within the same month")
 for suffix in ["",".tmp",".bak"]:
  if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
