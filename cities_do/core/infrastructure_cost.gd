extends RefCounted
## F5a road/rail construction and upkeep (user-approved multipliers 2026-12-18,
## docs/design/COST_HEIGHT_DEPTH_KO.md 3.2). Money = flat price per 8m x length x
## height/depth factor. Flat prices are the balance-sheet rows (temporary values).
## Only records built under this rule carry `priced` (construction was charged). Monthly upkeep
## applies to EVERY road and track (user 2026-12-18): map highways and roads from older saves too,
## from the next month boundary on (loading never charges a lump sum). Station track stays 0.
const Height=preload("res://core/road_height.gd")
const Balance=preload("res://core/public_balance.gd")
const PRICE_UNIT_M:=8.0
const CELL_M:=4.0
const PRICED_KEY:="priced"

static func price_key(record:Dictionary,item:String)->String:
 var kind:=str(record.get("kind","local"))
 if kind=="rail" or kind=="metro":return "%s.track.%s"%[kind,item]
 var lanes:=maxi(2,int(record.get("lanes",2)))
 if kind=="highway":return "road.highway.%d.%s"%[lanes,item]
 return "road.local.%d.%s"%[lanes,item]

## Metro track has a single depth and uses its own track price (factor 1).
static func factor(record:Dictionary)->float:
 var kind:=str(record.get("kind","local"))
 if kind=="metro":return 1.0
 if kind=="rail":return Height.height_cost_factor(record)
 return Height.depth_cost_factor(record)

static func length_m(record:Dictionary)->float:
 var points:PackedVector2Array=record.get("points",PackedVector2Array())
 var total:=0.0
 for i in range(1,points.size()):total+=points[i-1].distance_to(points[i])
 return total*CELL_M

## Unrounded cost; sum several records first, then round once.
static func raw_amount(record:Dictionary,item:String,balance=null)->float:
 if balance==null:balance=Balance.new()
 var price:float=balance.number(price_key(record,item))
 if not is_finite(price) or price<0:return 0.0
 return price*length_m(record)/PRICE_UNIT_M*factor(record)

static func construction_cost(records:Array,balance=null)->int:
 if balance==null:balance=Balance.new()
 var total:=0.0
 for record:Dictionary in records:total+=raw_amount(record,"construction",balance)
 return int(roundf(total))

static func monthly_upkeep(roads:Array,transit_routes:Array,balance=null)->int:
 if balance==null:balance=Balance.new()
 var total:=0.0
 for record:Dictionary in roads:
  total+=raw_amount(record,"upkeep",balance)
 for record:Dictionary in transit_routes:
  if not record.has("station_id"):total+=raw_amount(record,"upkeep",balance) # track inside a station is part of the station
 return int(roundf(total))
