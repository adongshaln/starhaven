extends "res://tests/test_campaign.gd"
const Districts=preload("res://scripts/settlement/Districts.gd")
const Outlook=preload("res://scripts/settlement/Outlook.gd")
const S=preload("res://scripts/settlement/School.gd")
const F=preload("res://scripts/settlement/Fields.gd")
const LOTS:=[0,1,8,10,18,21]
var marker:=B.make("six_paths","north",Vector2i(-63,115))

func setup_sites() -> void:
	start()
	unlock()
	bad(t.build("river_wheel"),"requires hall")
	bad(t.decorate(marker),"badge not discovered")
	for id in ["mill","glasshouse","barn","hall","dorm","shed","smeltery","mine_station","pier"]:build_now(id)
	t.sea.trips=1
	build_now("observatory")
	t.tractor=true
	bad(t.build("signal_house"),"no cleared cape")
	for i in [1,2,3,4,6,8,9,10,12,15,18,21]:lot_now(i)
	for n in C.STATIONS.size():
		var id:String=C.STATIONS[n]
		var loc:=t.layout.candidate(id)
		check(B.at_lot(B.bounds(loc).get_center())==LOTS[n],"suggested south strip "+id)
		var expense:=int(C.PROJECTS[id].cost)
		var other:=B.station_site(id,LOTS[(n+1)%6])
		var balance:=t.points
		bad(t.build(id,other),"reject other district")
		check(t.points==balance and id not in t.layout.pieces,"rejected placement is free")
		good(t.build(id,loc),id)
		check(t.points==balance-expense and not t.active(id),"charge once while unfinished")
		if id=="river_wheel":
			save_load()
			good(t.cancel_project(id))
			check(not id in t.layout.pieces and t.points==balance,"cancel releases the budget")
			good(t.build(id))
		if not id in t.projects:continue
		t.projects[id].remaining=0
		good(t.complete_project(id))
		check(t.active(id) and not t.districts.trained(t,id),"basic service only")
	bad(t.preview("river_wheel",B.make("river_wheel","home",Vector2i(27,7))),"do not move out of district")
	bad(t.preview("river_wheel",B.make("river_wheel","north",B.lot_origin(0)+Vector2i(30,37))),"footprint crosses two regions")
	bad(t.preview("river_wheel",B.make("river_wheel","north",Vector2i(-89,111))),"service corridor is not a parcel")
	# A matching destination can be packed temporarily and service resumes on return.
	good(t.move("river_wheel",B.station_site("river_wheel",2)))
	save_load()

func qualification():
	var pupil:String=t.staff.roster[0]
	for id in C.STATIONS:
		bad(t.staff.review(t,pupil,t.day,0,{"job":"seminar","target":id}),"short skill "+id)
	for who in t.staff.roster:
		for skill in C.SKILLS:t.staff.pupils[who].xp[skill]=5
	bad(t.staff.review(t,pupil,t.day,0,{"job":"seminar","target":"engine_yard"}),"one driver's qualification")
	bad(t.staff.review(t,pupil,t.day,0,{"job":"seminar","target":"signal_house"}),"one navigator's qualification")
	for who in t.staff.roster:
		t.staff.pupils[who].cert=true
		t.staff.pupils[who].pilot=true
		t.staff.drivers.append(who)
	bad(t.staff.review(t,pupil,t.day,0,{"job":"seminar","target":"sun_nursery","repeat":true}),"no infinite unattended budget")
	bad(t.staff.review(t,pupil,t.day,0,{"job":"seminar","target":"well"}),"off-site")
	bad(t.staff.review(t,pupil,t.day,0,{"job":"seminar"}),"requires site")

func base_services():
	t.farm.irrigated=["n0","n1","n2","n3"]
	check(t.farm.beds(t,"n2") and not t.farm.beds(t,"n3"),"two extra canals")
	check(t.farm.network_capacity(t,"n0")==16,"pre-certification capacity")
	check(t.districts.rest(t)==Vector3i(5,0,0),"reading room")
	check(t.districts.savings(t)==8 and t.districts.range_days(t)==4,"cold start")
	var p:=F.empty("garden",0)
	p.last="legume"
	check(t.farm.planting(t,p,"tomato")=={"days":3,"quality":2},"rotate for premium without shorter growth")
	p.fertility=0
	check(t.farm.planting(t,p,"tomato").quality==0,"exhaustion overrides breeding")
	var amount:int=t.items.water
	t.weather="rainy"
	t.districts.dawn(t)
	check(t.items.water==amount+3,"rain collection")
	t.weather=t.forecast(t.day)

func school_days():
	for half in 2:
		var first:=half*3
		var bill:=0
		var goods:={}
		for i in 3:
			var id:String=C.STATIONS[first+i]
			var row:Dictionary=Districts.COURSES[id]
			assign(i,"seminar",half,{"target":id})
			bill+=int(row.price.cost)
			var expected:=Districts.harvest(id,t.weather)
			for k:String in expected:goods[k]=int(goods.get(k,0))+expected[k]
			bad(t.staff.review(t,t.staff.roster[3],t.day,half,{"job":"seminar","target":id}),"one class per site")
		var before:=t.points
		var outsider:String=t.staff.roster[3]
		t.resident(outsider).energy=40
		t.resident(outsider).mood=46
		t.resident(outsider).stress=38
		var preview:Vector3i=t.staff.forecast(t,outsider,t.day,half)
		jump(9 if half==0 else 15)
		check(t.points==before-bill,"prepaid working class")
		for i in 3:
			var id:String=C.STATIONS[first+i]
			bad(t.remove(id),"active station")
			bad(t.remove(Districts.COURSES[id].partner),"active partner")
		var data:=t.save()
		check(Town.valid(data),"active seminar save")
		var k:=S.key(t.staff.roster[0],t.day,half)
		data.staff.orders[k].target="other"
		check(not Town.valid(data),"quarantine bad target")
		save_load()
		var resources:=t.items.duplicate()
		jump(12 if half==0 else 18)
		check(t.points==before-bill,"no double charge")
		for key in goods:check(t.items[key]==resources[key]+goods[key],"yield "+key)
		for i in 3:
			var id:String=C.STATIONS[first+i]
			check(t.districts.trained(t,id) and t.districts.rolls[id].who==t.staff.roster[i],"first cohort "+id)
			check(t.staff.xp(t.staff.roster[i],Districts.COURSES[id].skill)==6,"right specialty")
			check(t.book.has("district/"+id),"archive")
		check(S.state_of(t.resident(outsider))==preview,"rest projection unaffected by roster order")
	check(t.districts.all_done() and t.book.has("district/all"),"six courses")
	good(t.decorate(marker))
	save_load()
	var copy:=t.save()
	copy.districts.river_wheel.who="absent"
	check(not Town.valid(copy),"quarantine wrong founder")

func advances():
	check(t.farm.network_capacity(t,"n0")==20 and t.farm.network_capacity(t,"garden")==13,"connected beds")
	check(t.farm.network_capacity(t,"n3")==0,"retains need for inlet")
	check(t.districts.rest(t)==Vector3i(5,2,-2),"student wellbeing")
	check(t.districts.savings(t)==12 and t.districts.range_days(t)==6,"advanced fees and outlook")
	check(Outlook.visible_through(t)==t.day+6,"forecast week")
	var simulation:=Outlook.plan(t,t.day+1,t.day+6)
	check(simulation.ok and simulation.days.size()==6 and t.day==1,"full week in private forecast")
	var p:=F.empty("garden",0)
	check(t.farm.planting(t,p,"tomato").days==2,"accelerated first planting")
	check(t.farm.planting(t,p,"carrot").days==2,"no effect on two-day crop")
	p.fertility=1
	check(t.farm.planting(t,p,"pumpkin").days==4,"exhausted soil")
	var entrance:Dictionary=t.layout.pieces.river_wheel.duplicate()
	good(t.remove("river_wheel"))
	check(t.farm.network_capacity(t,"n0")==16 and not t.farm.beds(t,"n1"),"shut off when packed")
	good(t.move("river_wheel",entrance))
	check(t.farm.network_capacity(t,"n0")==20 and t.farm.beds(t,"n1"),"service restored")
	var qty:int=t.items.water
	t.weather="sunny"
	t.districts.dawn(t)
	check(t.items.water==qty+1,"dry weather bonus")
	t.weather=t.forecast(t.day)
	t.staff.auto_feed=true
	t.farm.deposit("wheat",12)
	good(t.cook("wheat"))
	jump(6)
	var who:String=t.staff.roster[0]
	var other:String=t.staff.roster[1]
	assign(1,"seminar",0,{"target":"river_wheel"})
	var stamp:Dictionary=t.districts.rolls.river_wheel.duplicate()
	var cost_before:=t.points
	t.items.wood=0
	jump(12)
	check(t.districts.rolls.river_wheel==stamp and t.points==cost_before,"missing materials stop dispatch")
	t.items.wood=5
	assign(1,"seminar",1,{"target":"river_wheel"})
	jump(18)
	var entry:Dictionary=t.districts.rolls.river_wheel
	check(entry.who==who and entry.last==other and entry.count==2,"preserve named first class")
	good(t.remove("signal_house",false))
	check(t.districts.range_days(t)==3 and t.districts.all_done(),"history retained after demolition")
	bad(t.build("signal_house"),"salvage alone cannot cover reconstruction")
	t.items.wood+=5
	build_now("signal_house")
	check(t.districts.range_days(t)==6,"recommission without repeating ceremony")
	save_load()

func run():
	setup_sites()
	qualification()
	base_services()
	school_days()
	advances()
	if is_instance_valid(sim):sim.free()
	print("FAIL" if errors else "PASS"," north campus ",tests-errors,"/",tests)
	quit(1 if errors else 0)
