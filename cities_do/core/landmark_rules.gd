extends RefCounted
## Read the current published city only. A connection alone does not establish trade.
static func trading_partners(utilities)->int:
 var partners:Dictionary={}
 for group:Dictionary in utilities.power_snapshot.get("groups",[]):
  if float(group.get("import_kw",0))>0 or float(group.get("export_kw",0))>0:
   var port:Dictionary=group.get("trade_port",{})
   if port.has("id"):partners[port.id]=true
 for group:Dictionary in utilities.water_snapshot.get("groups",[]):
  for flow:String in ["water_import","water_export","sewage_export"]:
   if float(group.get(flow,0))>0:
    var port:Dictionary=group.get(flow+"_port",{})
    if port.has("id"):partners[port.id]=true
 return partners.size()

static func availability(city,entry:Dictionary)->String:
 for lot:Dictionary in city.public_facilities.lots:
  if lot.public_asset_id==entry.id:return "도시에 이미 건설한 랜드마크입니다"
 if int(city.population.stats().population)<int(entry.population):return "인구 %s명부터 건설할 수 있습니다"%city.Economy.format_number(int(entry.population))
 var total:=0
 match entry.requirement:
  "parks":
   for lot:Dictionary in city.public_facilities.lots:
    if str(lot.public_asset_id).begins_with("park-"):total+=1
   if total<int(entry.minimum):return "공원 5곳이 필요합니다"
  "passenger_lines":
   for line:Dictionary in city.transit_lines:
    if line.kind in ["bus","rail","metro"]:total+=1
   if total<int(entry.minimum):return "대중교통 노선이 필요합니다"
  "trading_neighbors":
   if trading_partners(city.utilities)<int(entry.minimum):return "이웃 도시 3곳과 거래해야 합니다"
  "stage_five_buildings":
   for building:Dictionary in city.buildings:
    if int(building.level)==5:total+=1
   if total<int(entry.minimum):return "5단계 건물 20채가 필요합니다"
  _:return "알 수 없는 해금 조건입니다"
 return ""
