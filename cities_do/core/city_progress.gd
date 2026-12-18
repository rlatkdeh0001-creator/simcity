extends RefCounted
## Index 0 describes the initial settlement, not a payable milestone.
const Milestones = preload("res://data/milestones.json")
const Policies = preload("res://data/policy_cards.json")
const Waste = preload("res://data/waste.json")

static func initial() -> Dictionary:
	return {"stage":0, "paid":[], "slots":[]}

static func facility_stage(id:String) -> int:
	for stage in range(1,Milestones.data.size()):
		if id in Milestones.data[stage].facilities: return stage
	return 0

static func advance(state:Dictionary,residents:int) -> int:
	var grant := 0
	for stage in range(state.stage+1,Milestones.data.size()):
		var row:Dictionary = Milestones.data[stage]
		if residents < row.residents: break
		state.stage = stage
		state.paid.append(stage)
		grant += int(row.grant)
		while state.slots.size() < row.slots:
			state.slots.append({"id":"", "active":false, "remaining":0})
	return grant

static func preferred_rate(stage:int,residents:int,base:float) -> float:
	var rate := base
	for index in range(1,Milestones.data.size()):
		var row:Dictionary = Milestones.data[index]
		if index > stage and row.residents > residents: break
		if row.has("annual_rate"): rate = row.annual_rate
	return rate

static func has_passengers(lines:Array) -> bool:
	for line:Dictionary in lines:
		if line.kind in ["bus","rail","metro"]: return true
	return false

static func is_benefit(key:String,value:float) -> bool:
	match key:
		"health","happiness": return value>0.0
		"growth_threshold": return value<0.0
		"power","import_price","pollution","crime","waste","traffic","illness": return value<1.0
		"business_growth","business_tax","school_capacity","immigration","recycled_material": return value>1.0
	return false

static func has_benefit(card:Dictionary) -> bool:
	for key:String in card.effects:
		if is_benefit(key,card.effects[key]): return true
	return false

static func _card(id:String) -> Dictionary:
	# The UI and detached city share the JSON resources, never their mutable copies.
	var card:Dictionary = Policies.data.cards.get(id,{}).duplicate(true)
	if id=="recycling" and not card.is_empty():
		card.effects.merge(Waste.data.policy)
	return card

static func eligibility(id:String,lines:Array) -> String:
	return _blocked(_card(id),lines)

static func _blocked(card:Dictionary,lines:Array) -> String:
	if card.is_empty(): return "unknown_policy"
	if card.get("passenger_service",false) and not has_passengers(lines): return "requires_transit"
	return "" if has_benefit(card) else "pending"

static func catalog(lines:Array) -> Dictionary:
	var cards := {}
	for id:String in Policies.data.cards:
		var card := _card(id)
		card.blocked = _blocked(card,lines)
		card.status = "대기" if not has_benefit(card) else ("연결" if card.pending.is_empty() else "일부 대기")
		cards[id] = card
	return cards

static func edit(slots:Array,index:int,id:String,lines:Array) -> Dictionary:
	if index<0 or index>=slots.size(): return {"ok":false,"code":"slot_locked"}
	var slot:Dictionary = slots[index]
	# Off is always available. Retain the old card so off→different is still a swap.
	if id.is_empty():
		slot.active = false
		return {"ok":true}
	var error := eligibility(id,lines)
	if not error.is_empty(): return {"ok":false,"code":error}
	for i in slots.size():
		if i!=index and slots[i].active and slots[i].id==id: return {"ok":false,"code":"duplicate_policy"}
	if slot.id!="" and slot.id!=id:
		if slot.remaining>0: return {"ok":false,"code":"replacement_locked"}
		slot.remaining = int(Policies.data.replacement_months)
	slot.id = id
	slot.active = true
	return {"ok":true}

static func modifiers(slots:Array) -> Dictionary:
	var result := {"upkeep":0}
	for slot:Dictionary in slots:
		if not slot.active: continue
		var card := _card(slot.id)
		if not has_benefit(card): continue
		result.upkeep += int(card.upkeep)
		for key:String in card.effects:
			var value:float = card.effects[key]
			if key in ["happiness","health","growth_threshold"]:
				result[key] = result.get(key,0.0)+value
			else:
				result[key] = result.get(key,1.0)*value
	result.make_read_only()
	return result

static func valid(state:Variant,lines:Array,loading:bool=false) -> bool:
	if not state is Dictionary or state.size()!=3 or not state.get("stage") is int: return false
	if state.stage<0 or state.stage>=Milestones.data.size(): return false
	if not state.get("paid") is Array or state.paid.size()!=state.stage: return false
	for i in state.stage:
		if not state.paid[i] is int or state.paid[i]!=i+1: return false
	if not state.get("slots") is Array or state.slots.size()!=Milestones.data[state.stage].slots: return false
	var seen := {}
	for slot:Variant in state.slots:
		if not slot is Dictionary or slot.size()!=3 or not slot.get("id") is String: return false
		if not slot.get("active") is bool or not slot.get("remaining") is int: return false
		if slot.remaining<0 or slot.remaining>Policies.data.replacement_months: return false
		if slot.id.is_empty():
			if slot.active or slot.remaining!=0: return false
		elif not Policies.data.cards.has(slot.id): return false
		if slot.active:
			if seen.has(slot.id): return false
			if not eligibility(slot.id,lines).is_empty() and not (loading and slot.id in ["patrol","recycling"]): return false
			seen[slot.id] = true
	return true
