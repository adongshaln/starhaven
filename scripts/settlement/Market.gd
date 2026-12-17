extends RefCounted
## Once a week the class shares a riverside exchange. Five timed requests are
## reproducible from world and date. No new customers are rolled on reopen.
## A slot owns an exact inventory lot and can be taken home intact.
const C=preload("res://scripts/settlement/Charter.gd")
const TONES:=["平价","精选","珍藏"]
const BELLS:=[880,920,960,1000,1040]
const RECIPES:=["cherry_jam","peach_jar","apple_ring","citrus_tea"]
const VALUE:={"cherry_jam":67,"peach_jar":82,"apple_ring":79,"citrus_tea":90}
const GROUPS:=["食堂采购","课间茶点","河岸补给","当季风味","码头礼篮"]
const BUNDLES:=[
	[["wheat","carrot","spinach"],["bean","carrot","wheat"],["wheat","carrot","bean"],["cherry","spinach","bean"],["cherry_jam","cherry","carrot"]],
	[["wheat","corn","bean"],["tomato","bean","wheat"],["corn","wheat","tomato"],["peach","corn","bean"],["peach_jar","peach","cherry_jam"]],
	[["wheat","corn","carrot"],["pumpkin","carrot","wheat"],["corn","pumpkin","carrot"],["apple","carrot","pumpkin"],["apple_ring","apple","peach_jar"]],
	[["wheat","radish","spinach"],["radish","spinach","wheat"],["wheat","spinach","apple"],["mandarin","radish","spinach"],["citrus_tea","mandarin","apple_ring"]]
]
const STOCK_MAX:=8
const LEVELS:=[
	[8,"熟面孔","当季风味多买一份。"],
	[20,"好口碑","食堂与补给组各多接纳一档报价。"],
	[32,"河湾招牌","茶点组多买一份，码头礼篮多买两份。"]
]
var opening_rep:=0
var stalls:Dictionary={}
var date:=0
var receipts:Array=[]
var history:Array=[]
var last_closed:=0
var last_slot:=-1
var profit:=0
var sold:=0
var success:=0
var reputation:=0
var attended:=0
var serial:=0
var at_counter:=-1
var helper_minutes:=0
var rev:=0

static func held_on(day:int) -> bool:
	return posmod(day-1,7)==5

static func upcoming(t) -> int:
	var next:int=t.day+posmod(5-posmod(t.day-1,7),7)
	if next==t.day and t.minute>=1080.:next+=7
	return next

static func open(t) -> bool:
	return held_on(t.day) and t.minute>=840. and t.minute<1080. and t.achieved("kitchen")

static func capacity(t) -> int:
	return 4 if t.active("market_hall") else 3

static func food(id:String) -> bool:
	return id in C.CROPS or id in C.FRUIT

static func price(id:String,q:int,tier:int) -> int:
	var base:int=C.produce_price(id) if food(id) else VALUE.get(id,0)
	return roundi(base*(1.+.25*tier+.16*q))

static func count(t,id:String,grade:int) -> int:
	if id in VALUE:return t.available(id)
	if not food(id) or grade<0 or grade>2:return 0
	return mini(t.farm.grade_count(id,grade),t.farm.available(id))

static func demands(t,day:int) -> Array:
	var result:=[]
	var rng:=RandomNumberGenerator.new()
	rng.seed=int(t.sea.world_seed)*379+day*9239
	var quarter:=C.season(day)
	var known:int=t.market.opening_rep if t.market.date==day else t.market.reputation
	for i in BELLS.size():
		var choices:Array=BUNDLES[quarter][i].duplicate()
		if i in [1,2] and rng.randf()<.48:choices.push_front(choices.pop_at(1))
		var heads:=int(known>=8 and i==3)+int(known>=32 and i==1)+2*int(known>=32 and i==4)
		var increase:=int(known>=20 and i in [0,2])
		result.append({"date":day,"code":i,"title":GROUPS[i],"hour":BELLS[i],"choices":choices,
			"count":heads+(rng.randi_range(3,5) if i<3 else rng.randi_range(2,3)),
			"extra":heads,"loyal":increase,
			"budget":increase+(1 if i in [1,4] else rng.randi_range(0,1)),"grade":int(i==3 and rng.randf()>.618)})
	return result

func _start(day:int) -> void:
	if date==day:return
	date=day
	opening_rep=reputation
	receipts=[]
	last_slot=-1
	profit=0
	sold=0
	success=0

func _permission(t) -> String:
	if not t.achieved("kitchen"):return "先建好露天食堂，大家才有摊位可用。"
	if t.eligible_teacher()!="":return t.eligible_teacher()
	if held_on(t.day) and t.minute>=BELLS.back() and t.minute<1080.:return "今天的客人已经到齐，18 时收摊退回余货。"
	return ""

func consign(t,index:int,id:String,n:int,q:=0,tier:=1) -> Dictionary:
	var issue:=_permission(t)
	if issue!="":return C.fail(issue)
	var day:=upcoming(t)
	if not stalls.is_empty() and date!=day:return C.fail("上一场的余货尚未收回。")
	if index<0 or index>=capacity(t):return C.fail("先建好河湾商廊，才能增加摊位。")
	if not food(id) and id not in VALUE:return C.fail("这件物品不能上架。")
	if tier<0 or tier>=TONES.size() or n<=0 or q<0 or q>2 or id in VALUE and q!=0:return C.fail("请核对数量、品质和定价。")
	var key:=str(index)
	var amount:=0
	if key in stalls:
		var before:Dictionary=stalls[key]
		if before.id!=id or before.grade!=q:return C.fail("先收回这格的其他货品。")
		amount=before.n
	if amount+n>STOCK_MAX:return C.fail("每个摊位最多摆 %d 份。"%STOCK_MAX)
	if n>count(t,id,q):return C.fail("同一品质的可用库存不足，请核对预留。")
	if food(id):t.farm.storage[id][q]-=n
	else:t.items[id]-=n
	_start(day)
	stalls[key]={"id":id,"grade":q,"n":amount+n,"tier":tier}
	rev+=1
	return t.done("consign",C.name_of(id)+" ×%d 已送上摊位。"%n)

func change_price(t,index:int,tier:int) -> Dictionary:
	var issue:=_permission(t)
	if issue!="":return C.fail(issue)
	if tier<0 or tier>=TONES.size() or not str(index) in stalls:return C.fail("请先摆好货物。")
	stalls[str(index)].tier=tier
	rev+=1
	return t.done("consign","摊位改为"+TONES[tier]+"。")

func _return(t,key:String) -> void:
	var lot:Dictionary=stalls[key]
	if food(lot.id):t.farm.deposit(lot.id,lot.n,lot.grade)
	else:t.items[lot.id]+=int(lot.n)
	stalls.erase(key)
	rev+=1

func take_back(t,index:int) -> Dictionary:
	if t.eligible_teacher()!="":return C.fail(t.eligible_teacher())
	if not str(index) in stalls:return C.fail("摊位已经空了。")
	_return(t,str(index))
	return t.done("consign","货物已按原品质收回。")

func clerk(t) -> String:
	if not open(t):return ""
	for who:String in t.staff.roster:
		if t.staff.active_job(who).get("job","")=="vendor":return who
	return ""

func planned_clerk(t) -> String:
	var day:=upcoming(t)
	for who:String in t.staff.roster:
		if t.staff.entry(who,day,1).get("job","")=="vendor":return who
	return ""

func next(t) -> int:
	if not held_on(t.day) or t.minute>=BELLS.back():return -1
	for i in BELLS.size():
		if t.minute<BELLS[i] and (date!=t.day or i>last_slot):return i
	return -1

func proposal(t,who:String,request:Dictionary,stock:Dictionary,slot:=-1) -> Dictionary:
	# One caller buys one lot. Their first choice and top-quality produce
	# support a higher asking price. Keep the acceptance logic in one place
	# for both the preview, the teacher and the automatic counter.
	var value:Dictionary={}
	var score:=-1
	var reason:="这轮需要 "+C.name_of(request.choices[0])+" 或替代品。"
	var rank:int=t.staff.level(who,"商贸") if who!="" else 0
	var canopy:bool=t.active("market_hall")
	for i in capacity(t):
		if slot>=0 and slot!=i:continue
		var key:=str(i)
		if key not in stock:continue
		var lot:Dictionary=stock[key]
		var place:int=request.choices.find(lot.id)
		if place==-1 or lot.n<=0:continue
		if food(lot.id) and lot.grade<request.grade:
			reason="这轮采购要求优良或更好的货。"
			continue
		var maximum:=mini(2,int(request.budget)+int(place==0)+int(lot.grade==2)+int(rank>=2))
		if lot.tier>maximum:
			reason=C.name_of(lot.id)+" 超出预算，调到"+TONES[maximum]+"可成交。"
			continue
		var weather:String=t.weather if request.get("date",t.day)==t.day else t.forecast(request.date)
		if request.get("date",t.day)>t.day+t.districts.range_days(t):weather="sunny"
		var quantity:=int(request.count)+int(lot.tier==0)+int(t.joy>=70)+int(rank>=4)
		if weather in ["rainy","wind","snow"] and not canopy:quantity-=1
		var n:=mini(lot.n,maxi(1,quantity))
		var each:=price(lot.id,lot.grade,lot.tier)
		var revenue:=n*each
		var selection:=int(place==0)*100000+revenue
		if selection>score:
			score=selection
			value={"ok":true,"slot":i,"n":n,"id":lot.id,"grade":lot.grade,"tier":lot.tier,"match":place==0,"amount":revenue,
				"message":"%s ×%d　+%d 点"%[C.name_of(lot.id),n,revenue]}
	if value.is_empty():return C.fail(reason)
	return value

static func deduct(stock:Dictionary,deal:Dictionary) -> void:
	if not deal.ok:return
	var key:=str(deal.slot)
	var lot:Dictionary=stock[key]
	lot.n-=int(deal.n)
	if lot.n<=0:stock.erase(key)

func forecast(t) -> Dictionary:
	var day:=upcoming(t)
	var offers:=demands(t,day)
	var draft:=stalls.duplicate(true)
	var results:=[]
	var total:=0
	var who:=planned_clerk(t)
	var through:int=t.day+t.districts.range_days(t)
	for request:Dictionary in offers:
		if t.day==day and request.hour<=t.minute:continue
		request.date=day
		var plan:=proposal(t,who,request,draft)
		if plan.ok:
			total+=plan.amount
			deduct(draft,plan)
		results.append({"request":request,"offer":plan})
	return {"day":day,"clerk":who,"income":total,"remaining":draft,"rounds":results,"in_range":day<=through}

func ready(t,day:int,half:int) -> String:
	if not held_on(day) or half!=1:return "赶集日（每季第 6、13 日）下午才能值摊。"
	if not t.achieved("kitchen"):return "先建好露天食堂。"
	return ""

func staff_start(t,order:Dictionary) -> String:
	if date!=t.day or stalls.is_empty():return "没有上架的货品，改为休息。"
	order.sales_at_start=profit
	return ""

func staff_finish(_t,order:Dictionary) -> Dictionary:
	var net:=maxi(0,profit-int(order.get("sales_at_start",0)))
	return {"ok":true,"message":"收摊　成交 %d 轮，入账 %d 点。"%[success,net]}

func serve(t,slot:=-1) -> Dictionary:
	var issue:=_permission(t)
	if issue!="":return C.fail(issue)
	var i:=next(t)
	if not open(t) or i==-1:return C.fail("赶集日下午 14 时开市，17 时 20 分为最后一轮。")
	if slot< -1 or slot>=capacity(t):return C.fail("请选择有效摊位。")
	if stalls.is_empty() or date!=t.day:return C.fail("请先把收成或果品摆上货架。")
	var row:Dictionary=demands(t,t.day)[i]
	var check:=proposal(t,clerk(t),row,stalls,slot)
	if not check.ok:return check
	var before:=serial
	helper_minutes=ceili(BELLS[i]-t.minute)
	at_counter=slot+1
	t.skip_to(BELLS[i])
	at_counter=-1
	if serial==before:return C.fail("来客还没有到达。")
	var receipt:Dictionary=receipts.back()
	return {"ok":receipt.ok,"message":receipt.message,"receipt":receipt}

func visit(t,bell:int) -> void:
	if not held_on(t.day) or date!=t.day or bell not in BELLS or t.day<=last_closed:return
	var i:=BELLS.find(bell)
	if i<=last_slot:return
	last_slot=i
	var who:=clerk(t)
	var staffed:=who!="" or at_counter>=0
	var request:Dictionary=demands(t,t.day)[i]
	var result:=C.fail("无人看摊，错过了这轮来客。")
	if staffed:
		if not stalls.is_empty():result=proposal(t,who,request,stalls,at_counter-1 if at_counter>0 else -1)
		else:result=C.fail("摊位没有存货。")
	if result.ok:
		deduct(stalls,result)
		t.points+=int(result.amount)
		t.ledger.income+=int(result.amount)
		t.ledger.market+=int(result.amount)
		profit+=int(result.amount)
		sold+=int(result.n)
		success+=1
		reputation+=1+int(result.match)
		if who=="" and at_counter>=0:t.ledger.teacher+=helper_minutes
		t.notify(request.title+"　"+result.message)
	serial+=1
	result.merge({"who":who,"served":staffed,"code":i,"day":t.day,"at":bell,"serial":serial})
	receipts.append(result)
	rev+=1
	at_counter=-1
	t.pulse("counter",result)

func close(t) -> void:
	if not held_on(t.day) or date!=t.day or last_closed>=t.day:return
	last_closed=t.day
	var left:=0
	for key in stalls.keys():
		left+=int(stalls[key].n)
		_return(t,key)
	if success>0:attended+=1
	var gain:=int(success>=3)+int(success>=5)
	gain=mini(100-t.joy,gain)
	t.joy+=gain
	for perk in LEVELS:
		if opening_rep<perk[0] and reputation>=perk[0]:
			var reward:String="从下场集市开始，"+perk[2]
			t.book.note("exchange/"+str(perk[0]),t.day,perk[1],reward)
			t.notify("集市声望　"+perk[1]+"　"+reward)
	var report:={"day":t.day,"income":profit,"sales":success,"sold":sold,"left":left,"joy":gain,
		"receipts":receipts.duplicate(true),"rep":reputation}
	history.push_front(report)
	if history.size()>24:history.pop_back()
	if success>0 and not t.flags.has("first_market"):
		t.flags.first_market=t.day
		t.book.note("first_market",t.day,"河岸的第一张收据","第一次赶集，卖出 %d 份货物。建设簿里多了一张商廊图纸，货架和雨棚就有着落了。"%sold)
	var note:="集市收摊　成交 %d 轮，收入 %d 点，退回 %d 份。"%[success,profit,left]
	t.ledger.affairs.append(note)
	t.notify(note)
	rev+=1
	t.pulse("market_closed",report)

func save() -> Dictionary:
	return {"date":date,"opening_rep":opening_rep,"stalls":stalls.duplicate(true),"receipts":receipts.duplicate(true),"history":history.duplicate(true),
		"last_closed":last_closed,"last_slot":last_slot,"profit":profit,"sold":sold,"success":success,"serial":serial,
		"reputation":reputation,"attended":attended}

func restore(data:Dictionary) -> void:
	for key in ["date","profit","sold","success","serial","reputation","attended","last_closed"]:set(key,C.clean_int(data.get(key)))
	opening_rep=C.clean_int(data.get("opening_rep"),0,reputation)
	last_slot=clampi(int(data.get("last_slot",-1)),-1,BELLS.size()-1)
	stalls=C.copy_data(data.get("stalls"),{})
	for row:Dictionary in stalls.values():
		for k in ["n","grade","tier"]:row[k]=int(row[k])
	receipts=C.copy_data(data.get("receipts"),[])
	history=C.copy_data(data.get("history"),[])
	for rec:Dictionary in receipts:_integers(rec)
	for report:Dictionary in history:
		_integers(report)
		for rec:Dictionary in report.receipts:_integers(rec)
	at_counter=-1
	rev+=1

static func _integers(row:Dictionary) -> void:
	for key in row:
		if row[key] is float:row[key]=int(row[key])
