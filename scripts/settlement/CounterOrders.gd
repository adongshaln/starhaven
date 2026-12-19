extends RefCounted

## Neighbours visit the exchange once a week. Between markets, one person
## can pack one wholesale order from real unreserved stock. The bill is
## frozen only at dispatch and its quality breakdown follows the job.
const C=preload("res://scripts/settlement/Charter.gd")
const M=preload("res://scripts/settlement/Market.gd")
const KINDS:=["磨坊备货","当季菜篮","果坊礼盒"]
const VEG:=[["carrot","spinach","bean"],["bean","tomato","corn"],["carrot","corn","pumpkin"],["radish","spinach"]]
const EXTRA:=[18,28,37]
const KEEP:=28
var records:Array=[]
var count:=0
var revenue:=0

static func demand(seed_value:int,day:int,index:int) -> Dictionary:
	if day<=0 or index not in [0,1,2] or M.held_on(day):return {}
	var quarter:=C.season(day)
	var bag:={}
	var draw:=RandomNumberGenerator.new()
	draw.seed=seed_value*5557+day*827+index*821
	var available:Array=VEG[quarter]
	var vegetable:String=available[draw.randi_range(0,available.size()-1)]
	match index:
		0:bag.wheat=draw.randi_range(4,8)
		1:
			bag[vegetable]=draw.randi_range(2,4)
			bag.wheat=draw.randi_range(1,3)
		2:
			bag[M.RECIPES[quarter]]=draw.randi_range(1,2)
			bag[vegetable]=2
	return bag

static func amount(bag:Dictionary,lots:Dictionary,extra:int) -> int:
	var value:=0
	for id:String in bag:
		if id in M.VALUE:value+=M.VALUE[id]*int(bag[id])
		else:
			for grade in 3:value+=M.price(id,grade,0)*int(lots[id][grade])
	return roundi(value*(100+extra)*.01)

static func rate(index:int,rank:int,reputation:int) -> int:
	return EXTRA[index]+rank*3+int(reputation>=20)*4

func booking(t,day:int) -> Dictionary:
	for row:Dictionary in t.staff.orders.values():
		if row.job=="packing" and row.day==day:return row
	return {}

func completed(day:int) -> bool:
	return not records.is_empty() and records[0].day>=day

func issue(t,order:Dictionary) -> String:
	if not t.active("market_hall"):return "先建好河湾商廊。"
	if str(order.get("who",""))!="" and t.city.health.is_sick(str(order.who)):return "正在病假休养，只排休息班。"
	var date:int=order.get("day",t.day)
	if M.held_on(date):return "这是赶集日，请到集市安排值摊。"
	if completed(date):return "当天的订单已经发走。"
	if order.get("index",-1) not in [0,1,2]:return "请先在商廊选择订单。"
	if order.get("repeat",false):return "每天的采购单不同，请单独接单。"
	var other:=booking(t,date)
	if other and (other.who!=order.get("who","") or other.half!=order.get("half",-1)):return "一天只能接一份订单。"
	return ""

func quote(t,day:int,index:int,who:="") -> Dictionary:
	var bag:=demand(t.sea.world_seed,day,index)
	if not bag:return C.fail("没有这张采购单。")
	var lots:={}
	var shortage:={}
	var level:int=t.staff.level(who,"商贸") if who!="" else 0
	var extra:=rate(index,level,t.market.reputation)
	for id:String in bag:
		var n:int=bag[id]
		var left:=maxi(0,n-t.available(id))
		if left:shortage[id]=left
		if not M.food(id):continue
		lots[id]=[0,0,0]
		var want:=n-left
		for grade in 3:
			var units:=mini(want,t.farm.grade_count(id,grade))
			lots[id][grade]=units
			want-=units
		# Unfilled portions are estimated at the lowest grade, never invoiced.
		lots[id][0]+=left
	var price:=amount(bag,lots,extra)
	return {"ok":true,"day":day,"index":index,"who":who,"goods":bag,"lots":lots,"extra":extra,"amount":price,
		"missing":shortage,"message":"还缺 "+C.pretty(shortage) if shortage else "货物充足。"}

func dispatch(t,order:Dictionary) -> String:
	var err:=issue(t,order)
	if err!="":return err
	var bill:=quote(t,t.day,order.index,order.who)
	if not bill.ok or bill.missing:return bill.message
	var held:Dictionary=t.pay(bill.goods)
	if not held:return "今天没有足够的货可装箱。"
	if bill.lots!=held.crops:
		t.refund(held)
		return "货品的批次有变动，先清点仓库。"
	bill.erase("ok")
	bill.erase("missing")
	bill.erase("message")
	bill.half=order.half
	order.parcel=bill
	return ""

func settle(t,order:Dictionary) -> Dictionary:
	if completed(t.day) or not order.has("parcel"):return C.fail("这份订单已经处理过。")
	var bill:Dictionary=order.parcel
	var income:=int(bill.amount)
	records.push_front(bill.duplicate(true))
	if records.size()>KEEP:records.pop_back()
	count+=1
	revenue+=income
	t.points+=income
	t.ledger.income+=income
	t.ledger.wholesale+=income
	var msg:String=KINDS[bill.index]+"交付　+"+str(income)+" 点"
	t.ledger.affairs.append(C.name_of(bill.who)+" · "+msg)
	if count==1:
		t.book.note("counter/first",t.day,"集市以外的第一单",C.name_of(bill.who)+"把"+C.pretty(bill.goods)+"装好，送出了小镇。")
	return t.done("parcel",msg,{"amount":income,"index":bill.index,"who":order.who})

func cancel(t,date:int) -> Dictionary:
	var row:=booking(t,date)
	if not row:return C.fail("这一天没有预约的订单。")
	if row.started:return C.fail("货物已拿出仓库，收工后结算。")
	t.staff.orders.erase(t.staff.key(row.who,row.day,row.half))
	return t.done("schedule","已撤下该班订单。没有扣除货物。")

func save() -> Dictionary:
	return {"records":records.duplicate(true),"count":count,"revenue":revenue}

func restore(data:Dictionary) -> void:
	count=C.clean_int(data.get("count"))
	revenue=C.clean_int(data.get("revenue"))
	records=data.get("records",[]).duplicate(true)
	for bill in records:normalize(bill)

static func normalize(bill:Dictionary) -> void:
	for key in ["index","amount","extra","day","half"]:bill[key]=int(bill[key])
	for id in bill.goods:bill.goods[id]=int(bill.goods[id])
	for row in bill.lots.values():
		for grade in 3:row[grade]=int(row[grade])
