extends RefCounted
## Heavy topology/demand/service calculations use game seconds; metering integrates every frame.
const PERIOD:=48.0
const EPS:=.000000001
var owner:WeakRef
var started:=false
var elapsed:=0.0
var next_power:=PERIOD
var next_water:=PERIOD/2
var power_dirty:=true
var water_dirty:=true
var power_generation:=0
var water_generation:=0
var power_snapshot:Dictionary={}
var water_snapshot:Dictionary={}
var returned_demand:Dictionary={}
var export_price_dirty:=true
var _export_multiplier:=1.0
func export_price_multiplier()->float:
 if export_price_dirty:
  _export_multiplier=owner.get_ref().public_facilities.export_price_multiplier();export_price_dirty=false
 return _export_multiplier
# Only the scene's journalled path can retain service rows between publications.
# Read nested service rows as immutable: a cache hit shares them across display latches.
# Use the grid edit APIs for topology changes. A direct change to consumer inputs or
# same-revision nodes/adjacency must call mark_dirty() before the next scene solve.
# Metadata is deliberately main-only: worker checkpoints copy script variables.
class NetworkCache:
 var loads:Array=[]
 var buildings:Array=[]
 var inputs:=PackedByteArray()
 func valid_for(rows:Array)->bool:
  return is_same(buildings,rows) and loads.size()==rows.size()

func _init(city):
 owner=weakref(city)
 set_meta(&"power_cache",NetworkCache.new())
 set_meta(&"water_cache",NetworkCache.new())
func invalidate_power_loads():set_meta(&"power_cache",NetworkCache.new())
func invalidate_water_loads():set_meta(&"water_cache",NetworkCache.new())
func invalidate_mismatched_supply(id:int,supply:Dictionary):
 # Journal overrides last until the affected network's next solve. Loads are unchanged.
 var power:Variant=power_snapshot.consumers.get(id) if power_snapshot.has("consumers") else null
 if power!=null and bool(power.powered)!=bool(supply.has_power):
  var power_cache:NetworkCache=get_meta(&"power_cache")
  power_cache.inputs=PackedByteArray()
 var water:Variant=water_snapshot.consumers.get(id) if water_snapshot.has("consumers") else null
 if water!=null and bool(water.has_water)!=bool(supply.has_water):
  var water_cache:NetworkCache=get_meta(&"water_cache")
  water_cache.inputs=PackedByteArray()
func mark_power_dirty():
 power_dirty=true
 invalidate_power_loads()
func mark_water_dirty():
 water_dirty=true
 invalidate_water_loads()
func mark_dirty():mark_power_dirty();mark_water_dirty();export_price_dirty=true
func refresh_power_demand():
 # Update the next billing basis without charging or moving the cadence deadline.
 mark_power_dirty()
 if started:_power(true)
func start():
 if started:return
 started=true;_power(true);_water(true)

# The service solve has zero duration. A positive balance above EPS permits
# the entire purchase; at/below EPS only free services remain available.
# Never apply this equivalence to the continuous meters or a direct advance.
func _power(live:bool):
 var city=owner.get_ref()
 var cache:NetworkCache=get_meta(&"power_cache")
 var budget:float=city.utility_balance()
 var grid=city.power
 var inputs:=var_to_bytes([grid.get_instance_id(),grid.revision,grid.plants,grid.ports,budget>EPS])
 var prepare:=not live or power_dirty or not cache.valid_for(city.buildings)
 if prepare:
  cache.loads=city.power_consumers()
  cache.buildings=city.buildings
 if prepare or cache.inputs!=inputs or not is_same(power_snapshot,grid.last_state):
  power_snapshot=grid.solve(cache.loads,budget)
  city._apply_power_state(power_snapshot)
  cache.inputs=inputs
 else:
  # Publish a new display latch without mutating the previous frame's root.
  power_snapshot=power_snapshot.duplicate()
  grid.last_state=power_snapshot
 power_generation+=1;power_dirty=false
 power_snapshot.display={"imported_kwh":city.power.imported_kwh,"exported_kwh":city.power.exported_kwh,"pending_doth":city.power.pending_doth}
func _water(live:bool):
 var city=owner.get_ref()
 var cache:NetworkCache=get_meta(&"water_cache")
 var budget:float=city.utility_balance()
 var multiplier:=export_price_multiplier()
 var grid=city.water
 var inputs:=var_to_bytes([grid.get_instance_id(),grid.geometry.revision,grid.geometry.ports,grid.facilities,grid.tariffs,multiplier,budget>EPS])
 var prepare:=not live or water_dirty or not cache.valid_for(city.buildings)
 if prepare:
  cache.loads=city.water_consumers()
  cache.buildings=city.buildings
 if prepare or cache.inputs!=inputs:
  water_snapshot=grid.solve(cache.loads,budget,0.0,multiplier)
  city._apply_water_state(water_snapshot)
  cache.inputs=inputs
  returned_demand.clear()
  for consumer:Dictionary in water_snapshot.consumers.values():
   var id:int=consumer.group
   returned_demand[id]=float(returned_demand.get(id,0))+float(consumer.demand_m3_day)*float(consumer.return_ratio)
 else:
  water_snapshot=water_snapshot.duplicate()
 water_generation+=1;water_dirty=false
 water_snapshot.display={"supplied_m3":city.water.supplied_m3,"treated_m3":city.water.treated_m3,"pending_doth":city.water.pending_doth}
func advance(seconds:float,live:bool=false)->Dictionary:
 start()
 if is_finite(seconds) and seconds>0:
  var city=owner.get_ref();var game_seconds:float=seconds*city.Clock.SCALE
  # Preserve the original power-then-water budget priority and fractional carry per frame.
  _meter_power(city,game_seconds/3600);_meter_water(city,game_seconds/86400)
  var previous_day:=floori(elapsed/86400)
  elapsed+=game_seconds
  if floori(elapsed/86400)!=previous_day:city.economic_changed.emit()
  if elapsed+EPS>=next_power:
   _power(live);next_power+=PERIOD*maxi(1,floori((elapsed-next_power+EPS)/PERIOD)+1)
  if elapsed+EPS>=next_water:
   _water(live);next_water+=PERIOD*maxi(1,floori((elapsed-next_water+EPS)/PERIOD)+1)
 if not live:
  # Public callers may mutate unsignalled loads and returned dictionaries.
  invalidate_power_loads();invalidate_water_loads()
 return {"power":power_snapshot,"water":water_snapshot}
func _settle(city,grid,amount:float):
 grid.pending_doth+=amount
 var nearest:float=roundf(grid.pending_doth)
 if absf(grid.pending_doth-nearest)<EPS:grid.pending_doth=nearest
 var whole:=int(grid.pending_doth)
 grid.pending_doth-=whole;city.funds+=whole
 city._observe_treasury()
func _meter_power(city,hours:float):
 var grid=city.power;var budget:float=city.utility_balance();var cost:=0.0;var revenue:=0.0
 for group:Dictionary in power_snapshot.groups:
  if group.ports.is_empty():continue
  var balance:float=group.generation_kw-group.demand_kw;var rates:Array=grid.RATES[group.trade_port.development]
  if balance<0:
   var price:float=grid.import_price(rates[0])
   var imported:float=0 if budget<=EPS else minf(-balance,budget/(price*hours))
   var charge:float=imported*hours*price;budget=maxf(0,budget-charge);cost+=charge;grid.imported_kwh+=imported*hours
  elif balance>0:
   grid.exported_kwh+=balance*hours;revenue+=balance*hours*(float(rates[1])*export_price_multiplier())
 _settle(city,grid,revenue-cost)
 city.economic_ledger.record_utility("power",hours*3600,revenue,cost,elapsed)
func _meter_water(city,days:float):
 var grid=city.water;var budget:float=city.utility_balance();var total_cost:=0.0;var total_revenue:=0.0
 for group:Dictionary in water_snapshot.groups:
  var external:bool=group.has("water_import_port")
  var import_rate:float=grid.geometry.import_price(grid.tariffs[group.water_import_port.development].water_import) if external else 0.0
  var export_rate:float=grid.tariffs[group.water_export_port.development].water_export*export_price_multiplier() if external else 0.0
  var sewage_rate:float=grid.tariffs[group.sewage_export_port.development].sewage_disposal if external else 0.0
  var exported:float=maxf(0,group.water_capacity-group.demand) if external else 0.0
  var revenue:float=exported*export_rate*days;budget+=revenue
  var imported:float=grid.affordable(maxf(0,group.demand-group.water_capacity),import_rate,days,budget) if external else 0.0
  var purchase:float=imported*import_rate*days;budget=maxf(0,budget-purchase)
  var supplied:float=minf(group.demand,group.water_capacity+imported)
  var ratio:float=supplied/group.demand if group.demand>0 else 1.0
  var sewage:float=float(returned_demand.get(group.id,0))*ratio
  var treated:float=minf(sewage,group.sewage_capacity)
  var exported_sewage:float=grid.affordable(maxf(0,sewage-treated),sewage_rate,days,budget) if external else 0.0
  var disposal:float=exported_sewage*sewage_rate*days;budget=maxf(0,budget-disposal)
  grid.water_purchase_doth+=purchase;grid.sewage_disposal_doth+=disposal;grid.water_sales_doth+=revenue
  grid.supplied_m3+=supplied*days;grid.treated_m3+=treated*days;grid.imported_water_m3+=imported*days;grid.exported_water_m3+=exported*days;grid.exported_sewage_m3+=exported_sewage*days
  total_cost+=purchase+disposal;total_revenue+=revenue
 _settle(city,grid,total_revenue-total_cost)
 city.economic_ledger.record_utility("water",days*86400,total_revenue,total_cost,elapsed)
