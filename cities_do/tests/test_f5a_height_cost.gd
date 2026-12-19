extends SceneTree
## F5a: user-approved height/depth multipliers are charged on construction and upkeep
## (docs/design/COST_HEIGHT_DEPTH_KO.md 3.2-3.4, 4.2; flat prices from ECONOMY_BALANCE.csv).
const City=preload("res://core/city_model.gd")
const Height=preload("res://core/road_height.gd")
const Cost=preload("res://core/infrastructure_cost.gd")
const Save=preload("res://core/save_game.gd")
var checks:=0
var failures:=0
func _initialize():run.call_deferred()
func check(ok:bool,label:String):
 checks+=1
 if ok:print("PASS "+label)
 else:failures+=1;push_error("FAIL "+label)
func rec(kind:String,lanes:int,xs:Array,levels:Array)->Dictionary:
 var points:=PackedVector2Array()
 for x in xs:points.append(Vector2(float(x),0))
 return {"kind":kind,"lanes":lanes,"points":points,"heights_m":PackedFloat64Array(levels)}
func run():
 test_factor_table()
 test_eight_metre_tables()
 test_crossing_one_street()
 test_road_charging()
 test_rail_charging()
 test_upkeep_save_and_legacy()
 print("RESULT %d/%d F5a height cost checks passed"%[checks-failures,checks])
 quit(1 if failures>0 else 0)

func test_factor_table():
 var expected:={0:1.0,5:1.5,10:2.0,15:2.5,20:3.0,25:3.5,-5:2.0,-10:3.0,-15:4.0,-20:5.0,-25:6.0}
 for level:int in expected:
  var road:=Height.depth_cost_factor(rec("local",2,[0,10],[level,level]))
  var rail:=Height.height_cost_factor(rec("rail",1,[0,10],[level,level]))
  check(is_equal_approx(road,expected[level]) and is_equal_approx(rail,expected[level]),"flat %dm factor %.2f (road %.4f, rail %.4f)"%[level,expected[level],road,rail])
 # Doc 3.2 descent rows: road trench 0..-6 / cover -6..-10, rail trench 0..-7 / cover -7..-10.
 check(is_equal_approx(Height.depth_cost_factor(rec("local",2,[0,12],[0,-6])),1.6),"road trench descent 0~-6m = 1.60")
 check(is_equal_approx(Height.depth_cost_factor(rec("local",2,[0,8],[-6,-10])),2.6),"road covered descent -6~-10m = 2.60")
 check(is_equal_approx(Height.height_cost_factor(rec("rail",1,[0,14],[0,-7])),1.7),"rail trench descent 0~-7m = 1.70")
 check(is_equal_approx(Height.height_cost_factor(rec("rail",1,[0,6],[-7,-10])),2.7),"rail covered descent -7~-10m = 2.70")
 # Doc 3.4: a 0->10m ramp is 1.50 however many spans it is split into.
 for parts in [1,2,4,16]:
  var xs:Array=[];var levels:Array=[]
  for i in range(parts+1):xs.append(32.0*i/parts);levels.append(10.0*i/parts)
  check(is_equal_approx(Height.depth_cost_factor(rec("local",2,xs,levels)),1.5),"0->10m ramp in %d spans = 1.50"%parts)
 check(is_equal_approx(Height.depth_cost_factor(rec("local",2,[0,16],[0,-10])),2.0),"0->-10m ramp mid-average = 2.00")
 # A span crossing 0m is split at 0m: +5->-5 is half 1.25, half 1.50.
 check(is_equal_approx(Height.depth_cost_factor(rec("local",2,[0,10],[5,-5])),1.375),"span crossing 0m is split at ground level")
 check(is_equal_approx(Height.depth_cost_factor(rec("local",2,[0,10],[0,0])),1.0) and is_equal_approx(Height.depth_cost_factor({"kind":"local","lanes":2,"points":PackedVector2Array([Vector2.ZERO,Vector2(10,0)])}),1.0),"ground roads, with or without heights, stay 1.00")

func test_eight_metre_tables():
 # Doc 3.3 construction per 8m: flat,+5,+10,+15,+20,-5,-10,-15,-20 (-1 = cannot be flat there).
 var levels:=[0,5,10,15,20,-5,-10,-15,-20]
 var build:={["local",2]:[80,120,160,200,240,-1,240,320,400],["local",3]:[120,180,240,300,360,-1,360,480,600],["local",4]:[160,240,320,400,480,-1,480,640,800],["local",5]:[220,330,440,550,660,-1,660,880,1100],["local",8]:[400,600,800,1000,1200,-1,1200,1600,2000],["highway",2]:[240,360,480,600,720,-1,720,960,1200],["highway",4]:[480,720,960,1200,1440,-1,1440,1920,2400],["rail",1]:[200,300,400,500,600,400,600,800,1000]}
 var upkeep:={["local",2]:[1,1.5,2,2.5,3,-1,3,4,5],["local",3]:[2,3,4,5,6,-1,6,8,10],["local",4]:[2,3,4,5,6,-1,6,8,10],["local",5]:[3,4.5,6,7.5,9,-1,9,12,15],["local",8]:[5,7.5,10,12.5,15,-1,15,20,25],["highway",2]:[1,1.5,2,2.5,3,-1,3,4,5],["highway",4]:[1,1.5,2,2.5,3,-1,3,4,5],["rail",1]:[2,3,4,5,6,4,6,8,10]}
 var balance=preload("res://core/public_balance.gd").new()
 for key:Array in build:
  var built_ok:=true;var upkeep_ok:=true
  for i in levels.size():
   if build[key][i]<0:continue
   var record:=rec(key[0],key[1],[0,2],[levels[i],levels[i]])
   built_ok=built_ok and Cost.construction_cost([record],balance)==build[key][i]
   upkeep_ok=upkeep_ok and is_equal_approx(Cost.raw_amount(record,"upkeep",balance),float(upkeep[key][i]))
  check(built_ok,"8m construction row matches doc 3.3: %s"%[key])
  check(upkeep_ok,"8m upkeep row matches doc 3.3: %s"%[key])
 check(Cost.construction_cost([rec("local",6,[0,2],[0,0])],balance)==280 and Cost.construction_cost([rec("local",7,[0,2],[0,0])],balance)==340,"6/7-lane temporary flat prices 280/340")
 check(Cost.construction_cost([rec("metro",1,[0,2],[-12.7,-12.7])],balance)==600,"metro track is not multiplied (600 per 8m)")
 check(Cost.construction_cost([rec("local",1,[0,2],[0,0])],balance)==80,"one-way 1-lane uses the 2-lane price")
 # Temporary 2026-12-19 (start-deficit guard): the official map's own highway + interchanges
 # still pay upkeep, but about 1,660/month instead of 8,720 (highway 2-4 lanes 1/8m, 5 lanes 2/8m).
 var map_data:Dictionary=preload("res://core/city_map.gd").data
 var map_roads:=preload("res://core/map_highway.gd").plan(int(map_data.size_cells),int(map_data.size_cells),map_data)
 var map_upkeep:=Cost.monthly_upkeep(map_roads,[],balance)
 check(not map_roads.is_empty() and map_upkeep>0 and map_upkeep<=1700,"official map highway+interchange upkeep %d/month (paid, <=1700)"%map_upkeep)
 check(balance.number("road.highway.5.upkeep")==2.0 and balance.number("road.local.2.upkeep")==1.0 and balance.number("road.local.4.upkeep")==2.0,"highway 5-lane upkeep 2/8m, local roads unchanged")

func test_crossing_one_street():
 # Doc 4.2: two ramps plus a flat 32m deck/tunnel at +-10m.
 var cases:=[["local",2,32,4480,6080],["local",4,32,8960,12160],["highway",4,50,39840,53760],["rail",1,72,23200,31200]]
 for item in cases:
  var ramp:float=item[2]
  var xs:=[0,ramp,ramp+8,ramp*2+8]
  var up:=Cost.construction_cost([rec(item[0],item[1],xs,[0,10,10,0])])
  var down:=Cost.construction_cost([rec(item[0],item[1],xs,[0,-10,-10,0])])
  check(up==item[3] and down==item[4],"cross one street %s-%d: raised %d (doc %d), sunken %d (doc %d)"%[item[0],item[1],up,item[3],down,item[4]])

func test_road_charging():
 var city=City.new(100,100)
 var start:int=city.funds
 var authored:Dictionary=city.add_road(PackedVector2Array([Vector2(10,10),Vector2(30,10)]))
 check(authored.ok and city.funds==start and not city.roads[-1].has(Cost.PRICED_KEY),"authored scenario roads stay free and unpriced")
 var stroke:Dictionary=city.add_road(PackedVector2Array([Vector2(10,90),Vector2(30,90)]),"local",true,2,true)
 check(stroke.ok and stroke.construction_cost==800 and city.funds==start-800 and city.roads[-1].get(Cost.PRICED_KEY,false),"player stroke 80m 2-lane pays 800: %s"%stroke.get("construction_cost"))
 var raised_points:=PackedVector2Array([Vector2(20,50),Vector2(52,50),Vector2(80,50)])
 var preview:Dictionary=city.add_elevated_road(raised_points,PackedFloat64Array([0,10,10]),"local",false)
 check(preview.ok and preview.construction_cost==4160 and city.funds==start-800,"+10m preview prices 128m ramp x1.5 + 112m deck x2.0 = 4160 without charging: %s"%preview.get("construction_cost"))
 # Boundary: one doth short is refused with nothing built; exactly enough succeeds.
 var before_roads:=var_to_str(city.roads)
 city.funds=4159
 var short:Dictionary=city.add_elevated_road(raised_points,PackedFloat64Array([0,10,10]))
 check(not short.ok and short.get("code","")=="insufficient_funds" and short.reason=="자금 부족" and city.funds==4159 and var_to_str(city.roads)==before_roads,"one doth short: refused, no charge, no road")
 city.funds=4160
 var raised:Dictionary=city.add_elevated_road(raised_points,PackedFloat64Array([0,10,10]))
 check(raised.ok and city.funds==0 and city.roads.filter(func(r):return Height.raised(r)).all(func(r):return r.get(Cost.PRICED_KEY,false)),"exact funds build the +10m road and reach 0")
 city.funds=-1
 var negative:Dictionary=city.add_road(PackedVector2Array([Vector2(40,90),Vector2(60,90)]),"local",true,2,true)
 check(not negative.ok and negative.get("code","")=="insufficient_funds" and city.funds==-1,"negative funds refuse a paid road")
 city.funds=100000
 var sunk:Dictionary=city.add_elevated_road(PackedVector2Array([Vector2(20,70),Vector2(52,70),Vector2(80,70)]),PackedFloat64Array([0,-10,-10]))
 check(sunk.ok and sunk.construction_cost==5920 and city.funds==100000-5920,"-10m: 128m x2.0 + 112m x3.0 = 5920 charged: %s"%sunk.get("construction_cost"))
 var funds:int=city.funds;var count:int=city.roads.size()
 var clash:Dictionary=city.add_elevated_road(PackedVector2Array([Vector2(20,70),Vector2(52,70),Vector2(80,70)]),PackedFloat64Array([0,-10,-10]))
 check(not clash.ok and city.funds==funds and city.roads.size()==count,"a failed (overlapping) build charges nothing")
 city.loans.bankrupt=true
 check(not city.add_road(PackedVector2Array([Vector2(40,30),Vector2(60,30)]),"local",true,2,true).ok and city.funds==funds,"bankrupt city cannot pay for roads")
 city.loans.bankrupt=false
 var id:int=city.roads[-1].parcel_id
 check(city.demolish("road",id).ok and city.funds==funds,"demolition refunds nothing (no refund rule exists)")

func test_rail_charging():
 var city=City.new(160,100)
 var start:int=city.funds
 var ground:Dictionary=city.add_transit_route(PackedVector2Array([Vector2(20,30),Vector2(60,30)]))
 check(ground.ok and ground.construction_cost==4000 and city.funds==start-4000 and city.transit_routes[-1].get(Cost.PRICED_KEY,false),"160m ground rail pays 4000: %s"%ground.get("construction_cost"))
 var id:int=city.transit_routes[-1].id
 var longer:Dictionary=city.update_transit_route(id,PackedVector2Array([Vector2(20,30),Vector2(80,30)]))
 check(longer.ok and longer.construction_cost==2000 and city.funds==start-6000,"re-edit pays only the added 80m: %s"%longer.get("construction_cost"))
 var viaduct:Dictionary=city.add_transit_route(PackedVector2Array([Vector2(20,60),Vector2(52,60),Vector2(80,60)]),"rail",false,PackedFloat64Array([0,10,10]))
 check(viaduct.ok and viaduct.construction_cost==10400,"rail +10m: 128m x1.5 + 112m x2.0 at 25/m = 10400: %s"%viaduct.get("construction_cost"))
 var tunnel:Dictionary=city.add_transit_route(PackedVector2Array([Vector2(20,80),Vector2(52,80),Vector2(80,80)]),"rail",false,PackedFloat64Array([0,-10,-10]))
 check(tunnel.ok and tunnel.construction_cost==14800,"rail -10m: 128m x2.0 + 112m x3.0 at 25/m = 14800: %s"%tunnel.get("construction_cost"))
 city.funds=10399
 var short:Dictionary=city.add_transit_route(PackedVector2Array([Vector2(20,60),Vector2(52,60),Vector2(80,60)]),"rail",true,PackedFloat64Array([0,10,10]))
 check(not short.ok and short.get("code","")=="insufficient_funds" and city.funds==10399 and city.transit_routes.size()==1,"rail one doth short: refused, no charge")
 city.funds=10400
 check(city.add_transit_route(PackedVector2Array([Vector2(20,60),Vector2(52,60),Vector2(80,60)]),"rail",true,PackedFloat64Array([0,10,10])).ok and city.funds==0,"rail exact funds: built")

func test_upkeep_save_and_legacy():
 var city=City.new(160,100)
 # Authored (scenario/map) road: free to build, but pays monthly upkeep like every road (user 2026-12-18).
 city.add_road(PackedVector2Array([Vector2(10,10),Vector2(90,10)]))
 check(city.add_elevated_road(PackedVector2Array([Vector2(20,50),Vector2(52,50),Vector2(80,50)]),PackedFloat64Array([0,10,10])).ok,"priced +10m road")
 check(city.add_elevated_road(PackedVector2Array([Vector2(20,70),Vector2(52,70),Vector2(80,70)]),PackedFloat64Array([0,-10,-10])).ok,"priced -10m road")
 check(city.add_transit_route(PackedVector2Array([Vector2(20,30),Vector2(80,30)])).ok,"priced ground rail")
 # Authored 320m x 1/8m = 40, raised 24+28, sunken 32+42, rail 240m x 2/8m = 60.
 check(city.infrastructure_upkeep()==226,"monthly upkeep covers every road and track: %d"%city.infrastructure_upkeep())
 var station:={"kind":"rail","points":PackedVector2Array([Vector2(0,0),Vector2(40,0)]),"station_id":7}
 check(Cost.monthly_upkeep([],[station])==0 and Cost.monthly_upkeep([],[{"kind":"rail","points":station.points}])==40,"track inside a station stays 0, the same track outside pays")
 var funds:int=city.funds
 city.public_facilities.bill_months(0,1)
 check(city.funds==funds-226 and is_equal_approx(city._upkeep_per_day,226.0),"one month boundary bills 226 on the upkeep line")
 var path:=ProjectSettings.globalize_path("res://.godot/f5a-cost-%s.cdsave"%Crypto.new().generate_random_bytes(8).hex_encode())
 var saved:Dictionary=Save.save(city,path)
 var loaded:Dictionary=Save.load_game(path) if saved.ok else {"ok":false}
 check(loaded.ok and loaded.city.funds==city.funds and loaded.city.infrastructure_upkeep()==226,"save->load: no construction charge, same upkeep")
 # Legacy records (pre-F5a saves) have no priced mark: loading charges nothing at once, and
 # from the next month boundary they pay upkeep like every other road and track.
 for road:Dictionary in city.roads:road.erase(Cost.PRICED_KEY)
 for route:Dictionary in city.transit_routes:route.erase(Cost.PRICED_KEY)
 city.clock.game_seconds=5*86400.0+100.0 # a later month, so a lump sum on load would show
 saved=Save.save(city,path)
 loaded=Save.load_game(path) if saved.ok else {"ok":false}
 check(loaded.ok and loaded.city.funds==city.funds and loaded.city.infrastructure_upkeep()==226,"legacy save loads without any lump charge, upkeep 226: %s vs %s"%[loaded.get("city",{}).get("funds") if loaded.ok else "-",city.funds])
 if loaded.ok:
  var legacy=loaded.city;var before:int=legacy.funds
  legacy.clock.game_seconds=6*86400.0+100.0
  check(legacy.funds==before-226,"legacy roads and track pay at the next month boundary: %d"%(before-legacy.funds))
 for suffix in ["",".tmp",".bak"]:
  if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(path+suffix)
