extends "res://tests/test_campaign.gd"
const Order=preload("res://scripts/settlement/CounterOrders.gd")
const Outlook=preload("res://scripts/settlement/Outlook.gd")
const Guard=preload("res://scripts/settlement/SaveGuard.gd")
const A:="arisu_maid"
const H:="hina_dress"
const S=preload("res://scripts/settlement/School.gd")
func fixture():
	start()
	boost()
	bad(t.staff.assign(t,A,1,0,{"job":"packing","index":0}),"no store")
	for id in ["kitchen","market_hall","hall"]:
		t.layout.set_piece(id,t.layout.candidate(id))
		t.built[id]=t.day
	build_block_now("commons_park")
	build_block_now("cottage")
	build_block_now("cottage")
	t.staff.auto_feed=false
func supply(day:int,index:int):
	var goods:=Order.demand(t.sea.world_seed,day,index)
	for id:String in goods:
		if id in C.ITEMS:t.items[id]=8
		else:t.farm.deposit(id,goods[id],posmod(day+index,3))
func pricing():
	fixture()
	for seed_value in [0,1,998,7482,491523]:
		for d in range(1,58):
			for n in 3:
				var offerings:=Order.demand(seed_value,d,n)
				check(offerings==Order.demand(seed_value,d,n),"same order")
				if t.market.held_on(d):
					check(offerings.is_empty(),"day off on market days")
					continue
				check(not offerings.is_empty(),"open on a regular day")
				for id in offerings:
					if id in C.CROPS:check(C.season(d) in C.CROPS[id]["in"],"seasonal basket")
					else:check(id==Order.M.RECIPES[C.season(d)],"seasonal preserve")
		for type in 3:
			check(Order.rate(type,1,1)>Order.rate(type,0,1),"trade skill")
			check(Order.rate(type,4,20)>Order.rate(type,4,19),"market reputation")
	check(Order.demand(1,-1,1).is_empty() and Order.demand(4,1,7).is_empty(),"invalid selection")
func dispatch():
	fixture()
	var gross:=Order.demand(t.sea.world_seed,1,0)
	t.farm.deposit("wheat",1,0)
	t.farm.deposit("wheat",2,1)
	t.farm.deposit("wheat",gross.wheat,2)
	good(t.reserve("wheat",4))
	check(t.counter.quote(t,1,0,A).missing=={"wheat":1},"reserve before quote")
	good(t.reserve("wheat",3))
	var original:=t.save()
	var quote:=t.counter.quote(t,1,0,A)
	check(quote.lots.wheat==[1,2,gross.wheat-3],"lower grade first")
	check(t.save()==original and quote.missing=={},"preview never pays")
	bad(t.staff.assign(t,A,1,0,{"job":"packing","index":5}),"bad index")
	bad(t.staff.assign(t,A,1,0,{"job":"packing","index":2,"repeat":true}),"no repeating orders")
	assign(0,"packing",0,{"index":0})
	bad(t.staff.assign(t,H,1,1,{"job":"packing","index":1}),"one a day")
	check(t.points==original.points and t.farm.quantity("wheat")==gross.wheat+3,"planning does not charge")
	good(t.counter.cancel(t,1))
	bad(t.counter.cancel(t,1),"no duplicate cancellation")
	assign(0,"packing",0,{"index":0})
	save_load()
	var projection:=Outlook.plan(t,1,1)
	good(projection)
	check(t.farm.quantity("wheat")==gross.wheat+3 and t.counter.count==0,"isolated forecast")
	jump(9)
	var live:=t.staff.active_job(A)
	check(live.job=="packing" and live.has("parcel"),"dispatched")
	if live.job!="packing":return
	check(live.parcel.amount==quote.amount and t.farm.quantity("wheat")==3,"exact charge and quality")
	check(t.points==original.points and t.farm.reserves.wheat==3,"neither extra income nor used reserve")
	bad(t.remove("market_hall"),"site locked during dispatch")
	bad(t.counter.cancel(t,1),"cannot withdraw goods after dispatch")
	for issue in ["no_parcel","double","wrong","lot","negative","missing","bad_grade","wrong_worker"]:
		var file:=t.save()
		var role:Dictionary=file.staff.orders[S.key(A,1,0)]
		match issue:
			"no_parcel":role.erase("parcel")
			"double":file.staff.orders[S.key(H,1,0)]=role.duplicate(true)
			"wrong":role.parcel.amount+=1
			"lot":role.parcel.goods.wheat+=1
			"negative":role.parcel.extra=-50
			"missing":role.parcel.lots.clear()
			"bad_grade":role.parcel.lots.wheat[1]=1
			"wrong_worker":role.parcel.who=H
		check(not Guard.town(file),"reject "+issue)
	save_load()
	jump(12)
	var expected:int=original.points+quote.amount
	check(t.points==expected and t.counter.count==1 and t.ledger.market==0,"payment separated from weekly market")
	check(t.counter.revenue==quote.amount and t.ledger.income==quote.amount and t.ledger.wholesale==quote.amount,"accounting")
	check(t.staff.xp(A,"商贸")==1 and t.staff.xp(H,"商贸")==0,"seller only")
	check(projection.days[0].points==t.points and projection.days[0].ledger.wholesale==t.ledger.wholesale,"prediction")
	bad(t.staff.assign(t,H,1,1,{"job":"packing","index":2}),"one delivery after first finished")
	bad(t.counter.settle(t,live),"no second deposit")
	var receipts:=t.counter.save()
	save_load()
	check(t.points==expected and t.counter.save()==receipts,"permanent history")
	for issue in ["sum","count","money","owner","missing","duplicate"]:
		var file:=t.save()
		var counter:Dictionary=file.counter
		match issue:
			"sum":counter.revenue+=1
			"count":counter.count=8
			"money":counter.records[0].amount=0
			"owner":counter.records[0].who="?"
			"missing":counter.records[0].lots.clear()
			"duplicate":counter.count=2;counter.revenue*=2;counter.records.append(counter.records[0])
		check(not Guard.town(file),"reject receipt "+issue)
func cancellations():
	for cause in ["stock","closed","rest","failure","removed"]:
		fixture()
		supply(1,1)
		var bag:=Order.demand(t.sea.world_seed,1,1)
		assign(0,"packing",0,{"index":1})
		match cause:
			"stock":t.farm.take("wheat",bag.wheat)
			"closed":t.staff.pupils[A].stop=true
			"rest":t.staff.requests=[A];good(t.staff.accept_rest(t,A))
			"failure":t.resident(A).energy=20
			"removed":t.layout.set_piece("market_hall",{})
		var start_goods:=t.farm.storage.duplicate(true)
		var money:=t.points
		jump(12)
		check(t.farm.storage==start_goods and t.points==money and t.counter.count==0,"no partial charges "+cause)
		check(t.staff.xp(A,"商贸")==0,"no unearned experience "+cause)
		if cause=="stock":
			supply(1,1)
			assign(1,"packing",1,{"index":1})
			jump(18)
			check(t.counter.count==1,"can retry after a missed shift")
func all_seasons():
	fixture()
	var total:=0
	var money:=t.points
	var number:=0
	for i in 56:
		if t.market.held_on(t.day):
			bad(t.staff.assign(t,H,t.day,0,{"job":"packing","index":0}),"market day")
		else:
			var index:=number%3
			supply(t.day,index)
			var quote:=t.counter.quote(t,t.day,index,H)
			assign(1,"packing",0,{"index":index})
			jump(10)
			if i%9==4:save_load()
			jump(12)
			number+=1
			total+=int(quote.amount)
			check(t.counter.count==number and t.ledger.wholesale==quote.amount,"active day "+str(i))
			check(t.points==money+total and t.counter.revenue==total,"running balance "+str(i))
		jump(6)
	check(t.day==57 and t.counter.count==48,"full year")
	check(t.counter.records.size()==Order.KEEP and t.counter.records.front().day==56,"bounded history")
	check(t.staff.level(H,"商贸")==5,"commercial mastery possible in year one")
	var receipt:=t.counter.save()
	save_load()
	check(t.counter.save()==receipt,"older income retained")
func run():
	SLOT="user://qa_wholesale.json"
	pricing()
	dispatch()
	cancellations()
	all_seasons()
	if is_instance_valid(sim):sim.free()
	print("PASS" if not errors else "FAIL"," counter orders ",tests-errors,"/",tests)
	quit(1 if errors else 0)
