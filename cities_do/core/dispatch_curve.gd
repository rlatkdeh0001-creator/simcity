extends RefCounted
## Integer service policy. Interpolation between bin centres is for the ribbon only.
const Clock=preload("res://core/city_clock.gd")
const HOURS:=24
const SECONDS_PER_GAME_MINUTE:=Clock.REAL_SECONDS_PER_DAY/1440.0

static func valid(values:Variant)->bool:
 if not values is Array or values.size()!=HOURS:return false
 for n:Variant in values:
  if not n is int or n<1:return false
 return true

static func counts(line:Dictionary,maximum_count:int)->Array:
 var values:Array=[];values.resize(HOURS);values.fill(1)
 var stored:Variant=line.get("dispatch_curve")
 if valid(stored):
  for i in HOURS:values[i]=clampi(stored[i],1,maxi(1,maximum_count))
 return values

## Apply one drag relative to its starting curve. Never cascade through neighbours or across midnight.
static func edited(original:Array,hour:int,value:int,maximum_count:int)->Array:
 var result:=counts({"dispatch_curve":original},maximum_count)
 if hour<0 or hour>=HOURS:return result
 var selected:=clampi(value,1,maxi(1,maximum_count))
 var delta:int=selected-result[hour]
 var step:=signi(delta)*ceili(absi(delta)*0.5)
 result[hour]=selected
 for i:int in [hour-1,hour+1]:
  if i>=0 and i<HOURS:result[i]=clampi(result[i]+step,1,maxi(1,maximum_count))
 return result

## Nominal circuit, in accepted 1x simulation seconds. Bus length follows the actual directed loop;
## rail plans already include repeat visits on the terminal return leg. No congestion prediction.
static func lap_seconds(line:Dictionary,plan:Dictionary,config:Dictionary,bus_network=null)->float:
 if not plan.get("ok",false):return 0.0
 var length:=float(plan.get("length",0.0))
 if line.kind=="bus" and not plan.has("length") and bus_network!=null:
  for lane:int in plan.route:length+=float(bus_network.lanes[lane].length)
 if length<=0.0 or plan.stops.is_empty():return 0.0
 var speed:=float(config[line.kind+"_speed_mps"])
 var at_stop:=float(line.dwell_seconds)
 if line.kind!="bus":at_stop+=speed/(2.0*float(config.rail_acceleration_mps2))+speed/(2.0*float(config.rail_braking_mps2))
 return length/speed+plan.stops.size()*at_stop

static func maximum(lap:float,config:Dictionary)->int:
 return maxi(1,floori(lap/(SECONDS_PER_GAME_MINUTE*float(config.min_dispatch_interval_minutes))))

## A day-fraction conversion can put e.g. 03:00:00 one bin early in later years.
static func absolute_hour(clock)->int:
 return floori(clock.game_seconds/(Clock.GAME_SECONDS_PER_DAY/HOURS))

static func target(city,line:Dictionary,plan:Dictionary,config:Dictionary,bus_network=null)->int:
 var limit:=maximum(lap_seconds(line,plan,config,bus_network),config)
 return counts(line,limit)[posmod(absolute_hour(city.clock),HOURS)]

## Timetable gate shared by actual rail departures and the level-crossing predictor.
## Legacy single-consist slots are already included in the dwell deadline.
static func rail_slot_time(train:Dictionary,info:Dictionary)->float:
 if not train.get("departure_pending",false) or info.is_empty() or info.get("custom_slots",false):return -INF
 return float(info.last_departure)+float(info.headway_seconds)
