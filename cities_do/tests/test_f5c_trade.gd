extends SceneTree
## F5c regular supply contracts (user decision 2026-12-18): zero-sum public goods, budget rows,
## cancel penalty, expiry, sell symmetry, funds/bankruptcy admission, save/load, and the s1-C tab.
const City=preload("res://core/city_model.gd")
const Trade=preload("res://core/trade_contracts.gd")
const Save=preload("res://core/save_game.gd")
const State=preload("res://core/save_state.gd")
const Fixture=preload("res://tests/budget_fixture.gd")
const IRON:="neighbor_peer_a"
const FAIR:="neighbor_peer_b"
const BRIGHT:="neighbor_advanced"
const KIND:="neighbor_developed"
var checks:=0
var failures:=0
func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failures+=1;push_error(label);print("FAIL ",label)
	return ok
func month(c,day:int):c.clock.game_seconds=float(day)*86400.0
func cash(c)->float:return float(c.funds)+c.trade.carry10/10.0
func plain(seed_value:int=42):
	var c=City.new(40,40,seed_value);c.funds=100000
	return c

func _initialize():run.call_deferred()
func run():
	prices()
	ledger_rows()
	zero_sum()
	cancel_penalty()
	expiry()
	sell_symmetry()
	admission()
	saves()
	reproducible()
	await screen()
	print("F5C_TRADE checks=",checks," failures=",failures)
	quit(int(failures>0))

func prices():
	check(Trade.neighbors().map(func(n):return n.name)==["Brightvale","Kindbrook","Ironfield","Fairwater"],"four neighbours from region_neighbors.json in mock order")
	check(Trade.price10(FAIR,"coal","buy")==84 and Trade.price10(IRON,"food","buy")==44 and Trade.price10(BRIGHT,"med","buy")==220,"buy prices: base x 1.4 normal / x 1.1 cheap")
	check(Trade.price10(BRIGHT,"coal","buy")==0 and Trade.price10(IRON,"lux","buy")==0,"untraded cells have no price")
	check(Trade.price10(KIND,"power","sell")==360 and Trade.price10(IRON,"appl","sell")==315 and Trade.price10(IRON,"food","sell")==0,"sell price base x 0.9 only for goods they buy and utilities")
	check(Trade.price10(IRON,"water","buy")==168 and Trade.price10(FAIR,"power","buy")==560,"utilities x 1.4 everywhere")

func ledger_rows():
	# Twin real closed-ledger fixtures; only one signs. Every difference is the contract.
	var a=Fixture.create();var b=Fixture.create()
	check(a.economic_status().available and not a.economic_status().has("trade_purchase"),"no contract, no trade rows")
	for c in [a,b]:c.set_meta(&"trade_demand",{"coal":30})
	var r:Dictionary=a.sign_trade_contract(FAIR,"coal","buy",100,6)
	check(r.ok and r.contract.price10==84,"sign Fairwater coal 100/month at fixed 8.4")
	var before:float=a.treasury_balance()-b.treasury_balance()
	for c in [a,b]:
		for i in range(3600):c.advance_utilities(1)
		month(c,2);c._assess_tax_boundary()
	var sa:Dictionary=a.economic_status();var sb:Dictionary=b.economic_status()
	if not check(sa.available and sb.available and sa.day==2,"second fiscal day closed"):return
	check(sa.trade_purchase==840.0 and sa.trade_sales==252.0,"budget rows: purchase 100 x 8.4 = 840, sales 30 x 8.4 = 252")
	check(is_equal_approx(sa.daily_net-sb.daily_net,-588.0),"budget net differs by exactly the trade lines")
	var moved:float=(a.treasury_balance()-b.treasury_balance())-before
	check(absf(moved-(-588.0))<1.0,"treasury moved by the budget lines to 1 doth: %s"%moved)
	check(a.trade_month().purchase==sa.trade_purchase and a.trade_month().sales==sa.trade_sales,"trade tab month = budget rows")

func zero_sum():
	var c=plain();c.set_meta(&"trade_demand",{"food":200})
	var start:=cash(c)
	check(c.sign_trade_contract(IRON,"food","buy",300,3).ok,"Ironfield food 300 x 4.4 for 3 months")
	for d in range(1,4):
		month(c,d)
		var t:Dictionary=c.trade;var total:=Trade.cumulative10(t)
		check(total.purchase-total.sales==Trade.stock_value10(t),"warehouse value = paid - sold, month %d"%d)
		check(absf((start-cash(c))-Trade.stock_value10(t)/10.0)<1e-6,"funds tied up exactly by unsold stock, month %d"%d)
	check(Trade.stock_quantity(c.trade,"food")==300,"overbuy carried over: 900 bought, 600 sold")
	check(c.trade.days[1].purchase==1320.0 and c.trade.days[1].sales==880.0,"month one purchase 1,320 and sales 200 x 4.4 = 880")
	month(c,4);month(c,5)
	check(c.trade.stock.is_empty(),"carried stock sells out later")
	var total:=Trade.cumulative10(c.trade)
	check(total.purchase==39600 and total.sales==39600 and cash(c)==start,"all sold: cumulative profit and loss is zero")
	month(c,6)
	check(Trade.cumulative10(c.trade).purchase==39600 and cash(c)==start,"nothing more after stock and contract are gone")

func cancel_penalty():
	var c=plain()
	var id:int=c.sign_trade_contract(IRON,"coal","buy",80,6).contract.id
	var start:=cash(c)
	var r:Dictionary=c.cancel_trade_contract(id)
	check(r.ok and r.penalty==528.0 and cash(c)==start-528.0,"cancel penalty = one month 80 x 6.6 = 528")
	check(not c.cancel_trade_contract(id).ok and cash(c)==start-528.0,"penalty charged once only")
	month(c,1)
	check(c.trade.days[1].penalty==528.0 and c.trade.days[1].purchase==0.0 and c.trade.contracts.is_empty(),"penalty on the month's budget row, no delivery")
	month(c,2)
	check(cash(c)==start-528.0 and not c.trade.days.get(2,{}).has("penalty"),"no later charge")

func expiry():
	var c=plain();c.set_meta(&"trade_demand",{"oil":0})
	c.sign_trade_contract(FAIR,"oil","buy",10,2)
	month(c,1)
	check(c.trade.contracts.size()==1 and c.trade.contracts[0].remaining==1,"one month left after first delivery")
	month(c,2)
	check(c.trade.contracts.is_empty() and Trade.cumulative10(c.trade).purchase==2*10*99,"last month included, then ends automatically")
	month(c,3)
	check(Trade.cumulative10(c.trade).purchase==2*10*99,"no third delivery")
	var j=plain();j.set_meta(&"trade_demand",{"oil":0})
	j.sign_trade_contract(FAIR,"oil","buy",10,2)
	month(j,5)
	check(j.trade.contracts.is_empty() and Trade.cumulative10(j.trade).purchase==2*10*99,"a multi-month jump still delivers exactly the contract length")

func sell_symmetry():
	var c=plain();c.set_meta(&"trade_supply",{"power":50})
	var start:=cash(c)
	check(c.sign_trade_contract(KIND,"power","sell",30,4).ok,"sell 30 MWh to Kindbrook at 36")
	month(c,1)
	check(c.trade.days[1].export_income==1080.0 and c.trade.days[1].export_purchase==1080.0 and cash(c)==start,"sell: buys business stock and sells on at the contract price, net 0")
	c.set_meta(&"trade_supply",{"power":10})
	month(c,2)
	check(c.trade.days[2].export_income==360.0 and c.trade.days[2].export_purchase==360.0 and cash(c)==start,"short business stock delivers what exists, still net 0")

func admission():
	var c=plain()
	c.funds=-1
	var r:Dictionary=c.sign_trade_contract(FAIR,"coal","buy",100,6)
	check(not r.ok and r.code=="insufficient_funds" and c.trade.contracts.is_empty(),"negative funds: no new buy contract")
	check(c.sign_trade_contract(KIND,"power","sell",30,4).ok,"selling needs no funds")
	c.funds=0
	check(c.sign_trade_contract(FAIR,"coal","buy",100,6).ok,"zero funds is not below zero")
	check(c.sign_trade_contract(FAIR,"coal","buy",50,3).code=="duplicate","one contract per neighbour, good and side")
	check(c.sign_trade_contract(BRIGHT,"coal","buy",50,3).code=="not_traded","no contract on a '—' cell")
	check(c.sign_trade_contract(IRON,"food","buy",0,3).code=="invalid_quantity" and c.sign_trade_contract(IRON,"food","buy",10,25).code=="invalid_months","slider ranges enforced")
	c.loans.bankrupt=true
	var id:int=c.trade.contracts[0].id
	check(c.sign_trade_contract(IRON,"food","buy",10,3).code=="bankrupt" and c.sign_trade_contract(IRON,"appl","sell",10,3).code=="bankrupt","bankrupt: no new contract")
	check(not c.cancel_trade_contract(id).ok,"bankrupt: no mutation")

func saves():
	var c=plain();c.set_meta(&"trade_demand",{"food":100})
	c.sign_trade_contract(IRON,"food","buy",300,4);month(c,1)
	var saved:=Save.capture_sections(c)
	var restored:=State.restore(saved,false)
	if not check(restored.ok,"restore with contracts"):return
	var d=restored.city;d.set_meta(&"trade_demand",{"food":100})
	check(d.funds==c.funds and d.trade==c.trade,"contracts, warehouse and totals roundtrip without a second charge")
	month(c,2);month(d,2)
	check(d.funds==c.funds and d.trade==c.trade,"next month after load charged once")
	var old:=Save.capture_sections(plain())
	old.model.erase("trade")
	var legacy:=State.restore(old,false)
	check(legacy.ok and legacy.city.trade==Trade.initial(),"pre-F5c save opens with no contracts")
	var bad:=Save.capture_sections(c);bad.model.trade.contracts[0].price10=1
	check(not State.restore(bad,false).ok,"tampered contract price rejected")
	# Worker game: contracts settle on main and the save takes them from main.
	var booted:=State.restore(Save.capture_sections(c),true)
	if not check(booted.ok,"worker boot with contracts"):return
	var w=booted.city
	w.simulation.suspend()
	check(w.sign_trade_contract(FAIR,"oil","buy",20,2).ok,"sign on the worker game")
	var funds:int=w.funds
	var capture:=Save.capture_sections(w)
	check(not capture.is_empty() and capture.model.trade.contracts.size()==2 and capture.model.funds==funds,"worker save carries main contracts and funds")
	w.simulation.shutdown()

func reproducible():
	var runs:Array=[]
	for i in 2:
		var c=plain(7);c.set_meta(&"trade_demand",{"food":120,"med":15})
		c.sign_trade_contract(IRON,"food","buy",200,3);c.sign_trade_contract(BRIGHT,"med","buy",20,5)
		month(c,1);c.cancel_trade_contract(1);month(c,3)
		runs.append([c.funds,c.trade.duplicate(true)])
	check(runs[0]==runs[1],"same seed and actions give the same ledger")

func click(point:Vector2):
	var motion:=InputEventMouseMotion.new();motion.position=point;root.push_input(motion);await process_frame
	for pressed in [true,false]:
		var event:=InputEventMouseButton.new();event.position=point;event.button_index=MOUSE_BUTTON_LEFT;event.pressed=pressed;root.push_input(event);await process_frame
func frames(n:int=3):
	for i in n:await process_frame
func layout(budget,size:Vector2i):
	var panel:Rect2=budget.panel.get_global_rect()
	var trade=budget.trade_panel
	for i in trade.headers.size():
		var head:Rect2=trade.headers[i].get_global_rect()
		for g in Trade.goods():
			var cell:Rect2=trade.cells[Trade.neighbors()[i].id+"/"+g.id].get_global_rect()
			check(is_equal_approx(cell.position.x,head.position.x) and is_equal_approx(cell.size.x,head.size.x),"price cell aligned with neighbour column %d %s %s"%[i,g.id,size])
			check(panel.encloses(cell) and cell.size.y>=40,"all eight rows inside the window %s %s"%[g.id,size])
	var edit:Rect2=trade.edit.get_global_rect()
	var table:Rect2=trade.grid.get_global_rect()
	check(panel.encloses(edit) and edit.position.y>=table.end.y,"edit box inside, below the table %s"%size)
	check(absf(trade.edit_right.get_global_rect().position.x-trade.list_column.get_global_rect().position.x)<=1.0,"edit right half starts under the contract list %s %s vs %s"%[size,trade.edit_right.get_global_rect(),trade.list_column.get_global_rect()])
	check(trade.headers[0].vertical==(size.x<1600),"header icon above name only when narrow %s"%size)
	for s in [trade.quantity,trade.months]:check(s.get_theme_icon("grabber").get_height()==40 and s.get_global_rect().size.y>=40,"40px slider handle %s"%size)
	for b in trade.find_children("*","Button",true,false):
		if b.is_visible_in_tree():check(b.get_global_rect().size.y>=40,"button >=40px: %s %s"%[b.name,size])
	for l in trade.find_children("*","Label",true,false):check(l.get_theme_font_size("font_size")>=18,"label >=18px: "+l.text)

func screen():
	root.size=Vector2i(1280,820)
	var game=load("res://main.tscn").instantiate();game.paused=true;root.add_child(game)
	await frames()
	game.open_budget();await frames()
	var budget=game.budget_window;var city=game.city
	city.funds=100000
	check(not budget.tabs[1].disabled and budget.tabs[2].disabled,"trade tab enabled, materials still disabled")
	await click(budget.tabs[1].get_global_rect().get_center());await frames()
	var trade=budget.trade_panel
	check(trade.is_visible_in_tree() and not budget.scroll.is_visible_in_tree() and budget.heading.text=="교역","tab click shows the trade table")
	for size in [Vector2i(1920,1080),Vector2i(1280,820)]:
		root.size=size;await frames(4);layout(budget,size)
	var cell:Button=trade.cells[FAIR+"/coal"]
	await click(cell.get_global_rect().get_center());await frames()
	check(trade.selected=={"neighbor":FAIR,"good":"coal"} and trade.title.text=="Fairwater · 석탄 · 사기","cell click selects the draft")
	var q:HSlider=trade.quantity;var r:Rect2=q.get_global_rect()
	await click(Vector2(r.end.x-3,r.get_center().y));await frames()
	check(q.value==q.max_value and trade.quantity_value.text=="500 단위","quantity slider by mouse")
	var m:HSlider=trade.months;r=m.get_global_rect()
	await click(Vector2(r.position.x+3,r.get_center().y));await frames()
	check(m.value==1 and trade.months_value.text=="1달","months slider by mouse")
	m.value=6;q.value=100;await frames()
	check(trade.monthly_label.text=="= 840 "+trade.Economy.CURRENCY_SYMBOL+"/월" and trade.total_label.text=="6달 합계 5,040 "+trade.Economy.CURRENCY_SYMBOL,"draft amounts")
	await click(trade.sign_button.get_global_rect().get_center());await frames()
	check(city.trade.contracts.size()==1 and city.trade.contracts[0].quantity==100 and city.trade.contracts[0].months==6,"sign button creates the contract")
	check(trade.cards.size()==1 and trade.count_label.text=="계약 1" and cell.text=="8.4 · 100","contract listed and cell marked")
	check(trade.sign_button.disabled,"same cell cannot be signed twice")
	var id:int=city.trade.contracts[0].id
	var before:int=city.funds
	await click(trade.cards[id].button.get_global_rect().get_center());await frames()
	check(trade.cards[id].button.text=="확인" and city.trade.contracts.size()==1,"first press asks for red confirmation")
	await click(trade.cards[id].button.get_global_rect().get_center());await frames()
	check(city.trade.contracts.is_empty() and trade.cards.is_empty() and city.funds==before-840,"confirm cancels with one month penalty")
	await click(trade.side_buttons.sell.get_global_rect().get_center());await frames()
	check(trade.side=="sell" and trade.cells[KIND+"/power"].text=="36.0" and trade.cells[FAIR+"/coal"].disabled,"sell toggle swaps the price table")
	await click(budget.tabs[0].get_global_rect().get_center());await frames()
	check(budget.scroll.is_visible_in_tree() and not trade.is_visible_in_tree() and budget.rows.trade_penalty.visible,"budget tab back, trade rows shown after trading")
	game.queue_free();await frames()
