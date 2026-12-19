extends "res://tests/test_campaign.gd"
const M=preload("res://scripts/settlement/Market.gd")
const Outlook=preload("res://scripts/settlement/Outlook.gd")
const Guard=preload("res://scripts/settlement/SaveGuard.gd")
const CLERK:="arisu_maid"
const PAL:="hina_dress"

func greet():
	start()
	bad(t.market.consign(t,0,"wheat",1),"market closed before kitchen")
	unlock()
	build_now("barn")
	build_block_now("commons_park")
	build_block_now("apartments")
	t.farm.deposit("wheat",39)
	t.farm.deposit("wheat",17,2)
	for id in C.CROPS:
		if id!="wheat":t.farm.deposit(id,28,1)
	for id in C.FRUIT:t.farm.deposit(id,16,2)
	t.items.cherry_jam=8
	t.staff.auto_feed=false
	t.joy=63
	check(M.upcoming(t)==6 and not M.open(t),"first market date")
	bad(t.build("market_hall"),"must have a transaction")
	bad(t.market.consign(t,3,"wheat",1),"no fourth shelf")
	while t.day<5:jump(6)

func full_cycle():
	greet()
	var original:=t.farm.count()
	good(t.reserve("wheat",55))
	bad(t.market.consign(t,0,"wheat",2,2),"honor reserve")
	good(t.reserve("wheat",2))
	good(t.market.consign(t,0,"wheat",5,2))
	bad(t.market.consign(t,0,"carrot",2,1),"one SKU")
	bad(t.market.consign(t,0,"wheat",1,0),"one grade")
	bad(t.market.consign(t,0,"wheat",4,2),"shelf limit")
	good(t.market.take_back(t,0))
	check(t.farm.grade_count("wheat",2)==17 and original==t.farm.count(),"withdraw exact")
	bad(t.market.take_back(t,0),"no double withdrawal")
	bad(t.market.consign(t,0,"bronze",2),"raw metal excluded")
	bad(t.market.consign(t,0,"cherry_jam",1,1),"grade on jars")
	good(t.market.consign(t,2,"cherry_jam",5))
	good(t.market.take_back(t,2))
	check(t.items.cherry_jam==8,"refund preserves")
	good(t.market.consign(t,0,"wheat",6,2,2))
	good(t.market.consign(t,1,"bean",6,1,0))
	good(t.market.consign(t,2,"cherry",8,2,0))
	bad(t.staff.assign(t,CLERK,5,1,{"job":"vendor"}),"calendar respected")
	bad(t.staff.assign(t,CLERK,6,0,{"job":"vendor"}),"only afternoon")
	good(t.staff.assign(t,CLERK,6,1,{"job":"vendor"}))
	bad(t.staff.assign(t,PAL,6,1,{"job":"vendor"}),"one clerk only")
	var prior:=t.market.save()
	var wishes:=M.demands(t,6)
	var projected:=t.market.forecast(t)
	check(projected.rounds.size()==5 and projected.income>0,"preview customer groups")
	check(prior==t.market.save(),"reading leaves stock and bookings alone")
	check(Guard.town(t.save()),"market save valid")
	save_load()
	check(t.market.forecast(t)==projected and M.demands(t,6)==wishes,"same visitors across saves")
	var next:=Outlook.plan(t,6,6)
	good(next)
	check(prior==t.market.save(),"future operations are private")
	jump(6)
	jump(14)
	var start_value:=t.points
	check(t.market.clerk(t)==CLERK and t.next_bell()==880,"working clerk")
	for i in 5:
		var before:int=t.market.serial
		good(t.skip_to(M.BELLS[i]))
		check(t.market.serial==before+1 and t.market.receipts.size()==i+1,"settle visit "+str(i))
		var entry:Dictionary=t.market.receipts.back()
		var forecast:Dictionary=projected.rounds[i].offer
		check(entry.ok==forecast.ok and entry.get("amount",0)==forecast.get("amount",0),"planned price "+str(i))
		t.market.visit(t,M.BELLS[i])
		check(t.market.serial==before+1,"idempotent check "+str(i))
		if i==2:save_load()
	check(t.market.serial==5 and t.market.profit==t.points-start_value,"all sales exactly once")
	jump(18)
	var report:Dictionary=t.market.history.front()
	check(t.market.stalls.is_empty() and t.farm.count()==original-report.sold,"shelf balance")
	check(t.ledger.market==report.income and t.ledger.market==projected.income and t.points==next.days[0].points,"outlook matches money")
	check(t.staff.xp(CLERK,"商贸")==1 and t.staff.xp(PAL,"商贸")==0,"personal skill")
	check(t.flags.has("first_market") and M.upcoming(t)==13,"estate unlock")
	t.market.close(t)
	check(t.market.history.size()==1,"no double closure")
	build_now("market_hall")
	good(t.market.consign(t,3,"wheat",2,0))
	bad(t.remove("market_hall"),"protect occupied extension")
	good(t.market.take_back(t,3))
	good(t.remove("market_hall"))
	check(M.capacity(t)==3,"stored arcade")
	good(t.move("market_hall",B.recommended("market_hall")))
	check(M.capacity(t)==4,"arcade restored")
	save_load()
	check(t.market.last_closed==6 and t.market.history.front()==report,"sale report retained")

func teacher():
	greet()
	good(t.market.consign(t,0,"wheat",8,0,0))
	good(t.market.consign(t,1,"cherry_jam",6,0,1))
	bad(t.market.serve(t),"too early")
	jump(6)
	jump(15)
	check(t.market.receipts.size()==1 and not t.market.receipts[0].ok,"missed visitor without clerk")
	var before:=t.points
	bad(t.market.serve(t,1),"wrong product")
	check(t.points==before and t.minute==900.,"rejected order costs no time")
	var offered:=t.market.serve(t,0)
	good(offered)
	check(t.points==before+offered.receipt.amount and t.ledger.teacher==20,"teacher covers remaining minutes")
	check(t.minute==920 and t.market.next(t)==2,"arrival stop")
	save_load()
	check(t.market.receipts.size()==2 and t.market.profit==offered.receipt.amount,"resume during event")
	good(t.skip_to(1000))
	good(t.market.serve(t,1))
	bad(t.market.serve(t),"no sixth visitor")
	var items:=t.items.cherry_jam as int
	var receipts:=t.market.receipts.duplicate(true)
	jump(18)
	check(int(t.items.cherry_jam)==8-receipts.back().n and t.items.cherry_jam>items,"remaining jars returned")
	check(t.market.history.front().sales==2,"manual report")

func run():
	SLOT="user://qa_market.json"
	full_cycle()
	teacher()
	repeat_visitors()
	stress_weather()
	for path in [SLOT,SLOT+".previous",SLOT+".writing"]:
		if FileAccess.file_exists(path):DirAccess.remove_absolute(path)
	if is_instance_valid(sim):sim.free()
	print("FAIL" if errors else "PASS"," exchange ",tests-errors,"/",tests)
	quit(1 if errors else 0)

func repeat_visitors():
	greet()
	t.market.reputation=7
	var this_week:=M.demands(t,6)
	var baseline:=M.demands(t,13)
	good(t.market.consign(t,0,"wheat",8,2,0))
	jump(6);jump(14)
	good(t.market.serve(t))
	check(t.market.reputation==9,"credit a preferred product")
	check(this_week==M.demands(t,6),"no change to published schedule")
	var future:=M.demands(t,13)
	check(future[3].count==baseline[3].count+1,"larger seasonal order")
	save_load()
	check(M.demands(t,6)==this_week and M.demands(t,13)==future,"in-flight conditions stable")
	jump(18)
	check(not t.book.get_entry("exchange/8").is_empty(),"receipt for loyal visitor")
	for rank in [0,8,20,32,60]:
		t.market.reputation=rank
		var demo:=M.demands(t,13)
		check(demo[0].budget==baseline[0].budget+int(rank>=20),"loyalty budget")
		check(demo[1].count==baseline[1].count+int(rank>=32),"loyalty snack")
		check(demo[4].count==baseline[4].count+2*int(rank>=32),"loyalty boat")
	var charter:=t.save()
	charter.market.stalls={"8":{"id":"cherry","n":2,"tier":0,"grade":1}}
	check(not Guard.town(charter),"unknown stall")
	for value in [null,-1,1.5,[],100,"?"]:
		var data:=t.save()
		data.market.receipts[0].tier=value
		check(not Guard.town(data),"invalid market tier")
	var gallery:=preload("res://scripts/settlement/view/SeasonModels.gd").new()
	for piece in ["counter_0","counter_1","counter_2","counter_3","market_hall"]:
		var model:Node3D=gallery.spawn(root,piece)
		var b:AABB=gallery.bounds(model)
		check(b.has_volume() and b.size.y>1.7,"model "+piece)
		if piece=="market_hall":
			for k in 4:
				model.rotation.y=-k*PI*.5
				b=gallery.bounds(model)
				var dims:=B.shape(piece,k)
				check(b.position.x>=-dims.x*.25 and b.end.x<=dims.x*.25 and b.position.z>=-dims.y*.25 and b.end.z<=dims.y*.25,"rotated gallery fits")
		model.free()
	for food in C.CROPS.keys()+C.FRUIT.keys()+M.RECIPES:
		var product:Node3D=gallery.spawn(root,C.packaged(food))
		check(gallery.bounds(product).size.length()>.16,"merchandise "+food)
		product.free()

func stress_weather():
	greet()
	good(t.market.consign(t,0,"wheat",8,0,2))
	var buyer:Dictionary=M.demands(t,6)[0]
	buyer.budget=0
	buyer.count=4
	jump(6)
	t.weather="sunny"
	t.joy=60
	bad(t.market.proposal(t,CLERK,buyer,t.market.stalls),"price too high for untrained clerk")
	t.staff.learn(t,CLERK,"商贸",5)
	check(t.market.proposal(t,CLERK,buyer,t.market.stalls).n==4,"skilled clerk knows how to bargain")
	t.weather="rainy"
	check(t.market.proposal(t,CLERK,buyer,t.market.stalls).n==3,"storm affects footfall")
	t.flags.first_market=t.day
	build_now("market_hall")
	check(t.market.proposal(t,CLERK,buyer,t.market.stalls).n==4,"arcade protection")
	t.joy=70
	t.staff.learn(t,CLERK,"商贸",13)
	check(t.market.proposal(t,CLERK,buyer,t.market.stalls).n==6,"higher joy and level four")
	for d in range(1,841):
		var requests:=M.demands(t,d)
		check(requests.size()==5 and requests==M.demands(t,d),"stable requests")
		for q:Dictionary in requests:
			check(q.budget>=0 and q.budget<=2 and q.count>=1 and q.count<=5,"positive terms")
			for product:String in q.choices:
				check(M.price(product,0,0)>0,"no invalid SKU "+product)
