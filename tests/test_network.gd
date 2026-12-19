extends "res://tests/test_campaign.gd"
const Council=preload("res://scripts/settlement/Council.gd")
const S=preload("res://scripts/settlement/School.gd")
const A:="isle_00"
const BETA:="isle_01"
const E:="isle_02"
const P1:="hina_dress"
const P2:="arisu_maid"

func wake():
	for who in t.staff.roster:
		var r=t.resident(who)
		r.energy=99;r.mood=90;r.stress=8
		t.staff.pupils[who].stop=false
		t.staff.pupils[who].warn=false

func anchor(id:String,ship:=false):
	var port:Dictionary=t.sea.islands[id]
	port.seen=1;port.repaired=1
	if ship:
		port.outpost=true
		port.deed=true
		t.sea.district(id)

func prepare():
	start()
	unlock()
	build_now("pier");build_now("barn");build_now("mill");build_now("glasshouse")
	build_now("hall");build_now("hub")
	build_block_now("commons_park")
	build_block_now("apartments")
	t.staff.pupils[P1].pilot=true
	t.staff.pupils[P2].pilot=true
	t.farm.deposit("wheat",120,1)
	anchor(A,true)
	t.sea.islands[A].cargo=2
	t.tasks.check(t)
	check("7" in t.tasks.milestones,"council available")
	wake()

func charter():
	start()
	bad(Council.propose(t,BETA),"unearned")
	prepare()
	var code:=Council.CODE+BETA
	bad(Council.propose(t,A),"first already settled")
	bad(Council.propose(t,t.sea.shoals.keys()[0]),"temporary land")
	bad(Council.propose(t,BETA),"repair missing")
	anchor(BETA)
	good(Council.propose(t,BETA))
	bad(t.tasks.contribute(t,code),"physical delivery required")
	bad(t.tasks.finish(t,code),"no direct handover")
	bad(t.sea.book_route(t,A,[P1],1,code),"correct destination")
	var materials:int=t.items.wood
	good(t.sea.book_route(t,BETA,[P1],1,code))
	check(materials-t.items.wood==6,"loaded")
	bad(t.tasks.cancel(t,code),"receipt is on boat")
	good(t.sea.cancel(t))
	check(materials==t.items.wood,"refund on cancellation")
	good(t.sea.book_route(t,BETA,[P1],1,code))
	jump(10)
	# The island can be visited without making the proposed commitment.
	good(t.sea.work(t,"gather"))
	var gained:=int(t.sea.trip.cargo.get("wood",0))
	jump(18)
	check(t.items.wood==materials+gained and not t.sea.islands[BETA].deed and code in t.tasks.accepted,"unloaded boxes returned if unsigned")
	jump(6);wake()
	good(t.sea.book_route(t,BETA,[P1],2,code))
	jump(11)
	save_load()
	good(t.sea.work(t,"commission"))
	check(t.sea.islands[BETA].deed and t.sea.camps.size()==2,"second camp")
	check(t.sea.trip.used==0 and t.sea.district(BETA).farm.plots.size()==4,"unloads exact materials")
	bad(t.sea.work(t,"commission"),"only once")
	jump(18)
	good(t.expand("outpost",BETA))
	check(t.projects.has("outpost:"+BETA),"independent project")
	t.projects["outpost:"+BETA].remaining=0
	good(t.complete_project("outpost:"+BETA))
	check(t.sea.depot(BETA) and "outpost" in t.tasks.council.stamps,"new warehouse and milestone")
	bad(t.expand("outpost",BETA),"no duplicate")
	t.sea.district(A).farm.deposit("tomato",2,2)
	t.sea.district(BETA).farm.deposit("corn",5)
	save_load()
	check(t.sea.district(A).farm.count()==2 and t.sea.district(BETA).farm.count()==5,"distinct stock")
	bad(Council.propose(t,BETA),"no second deed")
	check(t.sea.district(A).layout!=t.sea.district(BETA).layout,"distinct ground")

func rotations():
	prepare()
	anchor(BETA,true)
	anchor(E,true)
	t.sea.islands[A].warehouse={"wood":45}
	t.sea.islands[BETA].warehouse={"stone":30}
	t.sea.islands[E].warehouse={"water":45}
	t.sea.district(BETA).farm.deposit("tomato",11,2)
	good(t.sea.schedule(t,A,P1,1,"materials",2))
	good(t.sea.schedule(t,BETA,P2,6,"crops",3))
	good(t.sea.schedule(t,E,P1,1,"materials",7))
	check(t.sea.service.lines.size()==3,"one schedule per island")
	bad(t.sea.schedule(t,A,P1,0,"materials",2),"threshold")
	bad(t.sea.schedule(t,A,P1,1,"materials",1),"unsupported interval")
	var inventory:=t.farm.quantity("wheat")
	jump(6)
	check(t.sea.trip.target==A and t.sea.trip.delivery,"oldest first")
	check(t.sea.service.lines[A].next==4 and t.sea.service.lines[BETA].next==2,"second waits with original due date")
	check(t.farm.quantity("wheat")==inventory-2 and t.staff.workers_in(2)==[P1],"one reservation")
	var stock:Dictionary=t.sea.islands[A].warehouse.duplicate()
	t.sea.dawn(t) # A duplicate dispatch must not launch another boat.
	check(t.farm.quantity("wheat")==inventory-2 and stock==t.sea.islands[A].warehouse,"no duplicate ration or warehouse yield")
	jump(18);wake()
	jump(6)
	check(t.sea.trip.target==BETA,"next oldest")
	save_load()
	good(t.sea.service.stop(t,BETA))
	check(t.sea.trip.target==BETA and t.sea.trip.priority=="crops","manifest survives stopping line")
	jump(11)
	check(t.sea.trip.cargo.get("tomato",0)==11,"first load is produce")
	jump(18)
	check(t.farm.grade_count("tomato",2)==11,"quality on arrival")
	check(t.sea.service.lines.size()==2 and "service" in t.tasks.council.stamps,"two working services")
	wake();jump(6)
	check(t.sea.trip.target==E,"no starvation by faster route")
	jump(18);wake()
	jump(6)
	check(t.sea.trip.target==A,"cycle resumes")
	save_load()
	check(t.sea.service.lines[E].next==11 and t.sea.service.lines[A].next==7,"due dates retained")
	good(t.sea.service.stop(t,E))
	check(t.sea.route.isle==A,"one route survives")

func run():
	SLOT="user://qa_coast_network.json"
	charter()
	rotations()
	awards()
	obstructions()
	estimates()
	for path in [SLOT,SLOT+".previous",SLOT+".writing"]:
		if FileAccess.file_exists(path):DirAccess.remove_absolute(path)
	if is_instance_valid(sim):sim.free()
	print("PASS" if not errors else "FAIL"," ship network ",tests-errors,"/",tests)
	quit(1 if errors else 0)

func beacon_site() -> Dictionary:
	for y in range(104,119,4):
		for x in range(14,99,5):
			var item:=B.make("island_light","north",Vector2i(x,y))
			if t.layout.can_place("",item).ok:return item
	check(false,"no free land")
	return {}

func awards():
	prepare()
	var def:=beacon_site()
	check(def.has("x"),"suitable plot")
	bad(t.decorate(def),"blueprint must be earned")
	check(not t.amenity("island_light"),"no unearned benefit")
	var cap:=t.sea.freight_limit(t,A)
	var model:=preload("res://scripts/settlement/view/SeasonModels.gd")
	var library=model.new()
	var tower:Node3D=library.spawn(root,"island_light")
	for i in 4:
		tower.rotation.y=i*PI*.5
		var bounds=AABB(model.bounds(tower))
		check(bounds.position.x>=-1.0001 and bounds.end.x<=1.0001 and bounds.position.z>=-1.0001 and bounds.end.z<=1.0001,"lighthouse within footprint in rotation "+str(i))
	tower.free()
	var desk:=t.tasks.council
	t.sea.outfitting=2
	for id in t.sea.islands:
		anchor(id,true)
		t.sea.islands[id].cargo=1
	desk.landed(t,A,true)
	check(not "service" in desk.stamps,"two different automatic destinations")
	desk.landed(t,BETA,true)
	check(desk.stamps.size()==4 and desk.totals(t).shapes==6 and t.sea.options().size()==18,"six shapes and all four records")
	check(t.sea.freight_limit(t,A)==cap+4,"cargo reward")
	for id:String in t.sea.islands:
		good(t.sea.schedule(t,id,P1,1,"materials",1))
		check(t.sea.service.lines[id].period==1,"one-day refills earned")
	var initial:=t.sea.delivery_rations(t)
	var put:=t.decorate(def)
	good(put)
	var put2:=t.decorate(beacon_site())
	good(put2)
	check(initial==2 and t.sea.delivery_rations(t)==1,"lighthouse is global and non-stacking")
	good(t.remove(put2.target,true))
	check(t.sea.delivery_rations(t)==1,"one still lit")
	save_load()
	check(t.amenity("island_light"),"survives reload")
	check(t.sea.service.lines.size()==18 and t.sea.service.lines[A].period==1 and t.sea.service.pending()[0].isle==A,"18 ports in order")
	var stock:=t.farm.count()
	jump(6)
	var first=t.sea.islands[A]
	check(t.farm.count()==stock-1 and t.sea.trip.target==A,"one ration actually reserved")
	check(first.warehouse[first.stock]==first["yield"]+1+2*int(first.shape==4),"daily extra at port")
	check(t.sea.trip.capacity==cap+4,"first cargo increase")
	good(t.remove(put.target,true))
	check(t.sea.delivery_rations(t)==2,"last tower removed")
	good(t.sea.cancel(t))
	check(stock==t.farm.count(),"exact refund despite closing the beacon")
	check(t.sea.itinerary(t,A,[P1],t.day).fee.grain==2,"ordinary trips still require two")
	good(t.move(put.target,def))
	check(t.sea.delivery_rations(t)==1,"restoring the tower")
	var receipts:=t.tasks.council.stamps.duplicate()
	save_load()
	check(t.tasks.council.stamps==receipts and t.sea.service.records.size()==18,"no duplicate tasks, records persist")
	var quiet:=t.notes.size()
	t.tasks.council.check(t)
	check(t.notes.size()==quiet,"checking twice does not retrigger rewards")

func obstructions():
	prepare()
	t.sea.outfitting=2
	var far:="isle_06"
	anchor(far,true)
	anchor(BETA,true)
	t.sea.islands[BETA].warehouse={"stone":48}
	t.sea.islands[far].warehouse={"wood":40}
	good(t.sea.schedule(t,A,P1,20,"materials"))
	good(t.sea.schedule(t,BETA,P2,1,"materials"))
	good(t.sea.schedule(t,far,P1,1,"materials"))
	var dock:=t.sea.service
	var before:Dictionary=dock.save()
	# Corrupt one optional row and keep healthy neighbors. JSON can contain
	# nulls, arrays, bad dates and interrupted migration snapshots.
	var bad_data:Dictionary=before.duplicate(true)
	bad_data.lines[A].isle=[]
	bad_data.lines[far].next=null
	bad_data.lines[BETA].last="?"
	bad_data.records=[true,{},{"id":A,"msg":"","who":44}]
	dock.restore(bad_data,{},t.sea.islands)
	check(dock.lines.size()==2 and dock.records.is_empty() and dock.pending().size()==2,"partial data handled without losing healthy ports")
	dock.restore({},{"who":P2,"isle":A,"next":4},t.sea.islands)
	check(dock.primary().period==2 and dock.primary().minimum==1,"classic save restored")
	dock.restore(before,{},t.sea.islands)
	t.weather="wind"
	check(dock._reason(t,dock.lines[far]).contains("长风"),"wind blocks remote service")
	t.weather="sunny"
	t.staff.pupils[P1].stop=true
	check(dock._reason(t,dock.lines[A])!="","stop day respected")
	t.staff.pupils[P1].stop=false
	t.staff.pupils[P1].warn=true
	check(dock._reason(t,dock.lines[A])!="","warning respected")
	t.staff.pupils[P1].warn=false
	t.staff.strike={"day":t.day}
	check(dock._reason(t,dock.lines[A])!="","strike respected")
	t.staff.strike={}
	var today:=S.key(P1,t.day,0)
	t.staff.orders[today]={"who":P1,"job":"rest","day":t.day,"half":0}
	check(dock._reason(t,dock.lines[A])!="","explicit rest respected")
	t.staff.orders.erase(today)
	t.staff.pupils[P1].pilot=false
	check(dock._reason(t,dock.lines[A])!="","lost certificate respected")
	t.staff.pupils[P1].pilot=true
	t.built.erase("hub")
	check(dock._reason(t,dock.lines[A])!="","missing hub respected")
	t.built.hub=1
	var batch:=t.farm.count()
	jump(6)
	check(not t.sea.trip.is_empty() and t.sea.trip.target==BETA,"low stock skipped without blocking next port")
	check(t.farm.count()==batch-2 and t.staff.workers_in(t.day)==[P2],"one departure, one crew")
	check(dock.lines[A].status.contains("起运") and dock.lines[far].next<=t.day,"deferred due date for ship in use")
	good(t.sea.cancel(t))
	var picked:=t.sea.district(A).farm
	picked.deposit("tomato",24,2)
	t.sea.islands[A].warehouse.clear()
	t.farm.deposit("wheat",t.capacity()-t.farm.count())
	bad(t.sea.prepare(t,A,[P1],t.day,"",true),"full home granary")
	check(picked.grade_count("tomato",2)==24 and t.sea.trip.is_empty(),"no spoiled stock or stuck ship")

func estimates():
	var outlook=preload("res://scripts/settlement/Outlook.gd")
	prepare()
	var dock:=t.sea.service
	anchor(BETA,true)
	anchor(E,true)
	t.sea.islands[A].warehouse={"wood":39}
	t.sea.islands[BETA].warehouse={"stone":22}
	t.sea.islands[E].warehouse={"water":15}
	bad(dock.standby(t,A,P1),"requires route")
	good(t.sea.schedule(t,A,P1,1,"materials",2))
	bad(dock.standby(t,A,P1),"cannot back up self")
	bad(dock.standby(t,A,"ako_dress"),"uncertified")
	good(dock.standby(t,A,P2))
	good(t.sea.schedule(t,A,P1,8,"materials",2))
	check(dock.lines[A].reserve==P2,"editing keeps reserve")
	good(t.sea.schedule(t,BETA,P1,6,"materials",2))
	good(t.sea.schedule(t,E,P2,6,"materials",2))
	good(t.staff.assign(t,P1,t.day+1,0,{"job":"rest"}))
	save_load()
	dock=t.sea.service
	check(dock.lines[A].reserve==P2,"backup survives save")
	var short=outlook.dispatches(t)
	check(short.size()==1 and short[0].reserve and short[0].who==P2 and short[0].id==A,"next day forecast")
	t.sea.trips=1
	build_now("observatory")
	var snapshot=t.save().duplicate(true)
	var metrics:=t.staff.state_of(t.resident(P2))
	var info:Array=outlook.dispatches(t)
	check(info.size()==3,"weather station")
	check(snapshot==t.save() and metrics==t.staff.state_of(t.resident(P2)),"forecast cannot reserve the real boat or students")
	check(outlook.dispatches(t)==info,"repeatable forecast")
	for row:Dictionary in info:
		jump(6)
		check(row.day==t.day and row.weather==t.weather,"weather "+str(row.day))
		check(row.planned==not t.sea.trip.is_empty(),"sailing "+str(row.day))
		if row.planned:
			check(t.sea.trip.target==row.id and t.sea.trip.crew[0]==row.who and t.sea.trip.need==row.food,"correct sailor and supplies")
		if row.reserve:
			check(t.staff.entry(P1,t.day,0).job=="rest","primary rests as promised")
			var actual=dock.records.filter(func(r):return r.day==t.day and r.ok)
			check(actual.size()==1 and actual[0].who==P2 and actual[0].msg.contains("候补"),"report actual substitute")
		jump(18)
		if row.planned:check(t.sea.records[0].cargo==row.cargo,"today's cargo")
		check(row.bins==t.farm.count(),"return stock "+str(row.day))
	good(dock.standby(t,A,""))
	check(not dock.lines[A].has("reserve"),"withdrawal")
	prepare()
	good(t.sea.schedule(t,A,P1))
	good(t.sea.book_route(t,A,[P2],t.day+1))
	var ordinary=outlook.dispatches(t)
	check(ordinary.size()==1 and ordinary[0].manual and ordinary[0].checks[0].msg.contains("预约"),"human voyage excluded")
