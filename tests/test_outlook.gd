extends "res://tests/test_campaign.gd"

const O=preload("res://scripts/settlement/Outlook.gd")
const WATER=preload("res://scripts/settlement/WaterGrid.gd")

func observed() -> Array:
	var states:={}
	for id in t.staff.roster:states[id]=t.resident(id).to_dict()
	return [t.save(),t.day,t.minute,states,t.engine.rel_graph.to_dict(),t.rev,t.layout.revision,t.farm.rev]

func preview(start_day:int,end_day:int,order:Dictionary={}) -> Dictionary:
	var before:=observed()
	var info:=O.plan(t,start_day,end_day,order)
	check(before==observed(),"preview cannot change actual time, relationships, plans or inventory")
	good(info,"valid range")
	return info

func compare(report:Dictionary) -> void:
	for r:Dictionary in report.days:
		while t.day<r.day:jump(6)
		if t.minute<1080.:jump(18)
		check(r.day==t.day,"day")
		check(r.points==t.points,"cash")
		check(r.ready==t.farm.ready_count() and r.home==t.farm.count(),"stores and ripe plots at dusk")
		check(r.weather==t.weather,"weather")
		check(r.ledger==t.ledger,"water, income and harvest d%d"%t.day)
		check(r.regions==O._group(t),"deferred growth grouped by field")
		for id:String in t.staff.roster:
			var p:Dictionary=r.people[id]
			var actual:=t.staff.state_of(t.resident(id))
			check(Vector3i(p.energy,p.mood,p.stress)==actual,"d%d 18:00 %s expected %s got %s"%[t.day,id,p,actual])
			check(p.stop==t.staff.pupils[id].stop and p.tired==t.staff.pupils[id].warn,"pressure")
		check(r.blocked==not t.staff.strike.is_empty(),"collective conditions")
		if t.minute<1320:jump(22)
		check(r.supper==t.ledger.supper and r.hungry==t.ledger.missed_meals,"kitchen")
		check(r.evening_stop==not t.staff.strike.is_empty(),"evening dialogue")
		check(r.after_supper==t.joy and r.problems==t.ledger.warnings,"supper happiness and issues")

func trial() -> void:
	start()
	bad(O.plan(t,0,0),"past")
	bad(O.plan(t,2,1),"negative duration")
	bad(O.plan(t,1,8),"too far")
	check(O.visible_through(t)==2,"1 day forecast at start")
	var first:=preview(1,1)
	check(first.days[0].trials==1 and first.days[0].ready==2,"starter wheat blocked on one bed")
	assign(0,"harvest",0)
	assign(1,"water",0)
	assign(3,"harvest",1)
	assign(2,"wood",1)
	var scheduled:=preview(1,2)
	check(scheduled.days[0].trials==0,"hand watering resolves trial")
	check(scheduled.days[0].hungry.size()==4,"all four have worked without a kitchen")
	jump(9)
	save_load()
	var running:=preview(1,2)
	check(running.days==scheduled.days,"active orders result in same forecast")
	compare(running)

func shortage() -> void:
	start()
	unlock()
	build_now("smeltery")
	t.items.copper=4
	t.items.coal=1
	t.staff.auto_feed=true
	t.farm.deposit("carrot",8,2)
	assign(0,"smelt_c",0)
	assign(1,"smelt_c",1)
	assign(3,"harvest",0,{"group":"n0"})
	assign(2,"sow",1,{"group":"n0","crop":"carrot"})
	var predicted:=preview(1,3)
	var today:Dictionary=predicted.days[0]
	check(not today.missed.is_empty() and not today.regions.is_empty(),"missed harvest + late sow")
	check(today.hungry.is_empty(),"auto supper uses stock after shifts")
	compare(predicted)
	var after:=preview(3,3)
	check(after.days[0].supper==t.ledger.supper,"no second dinner")

func storm() -> void:
	start()
	t.flags.offered=1
	t.points=30
	build_now("kitchen")
	t.staff.auto_feed=true
	t.farm.deposit("wheat",12)
	for d in range(1,4):
		for i in 2:
			assign(i,"wood",0,{},d)
			assign(i,"stone",1,{},d)
		for i in [2,3]:assign(i,"hydro" if d<3 else "stone",0,{},d)
	var predicted:=preview(1,3)
	# 0.22 night recovery lowers this curve before the old strike edge; the
	# forecast now has to show the health-aware rest instead of a strike.
	check(not predicted.days[2].blocked,"sleep-aware forecast prevents the old day-three strike")
	check(predicted.days[2].people.hina_dress.stress==54,"sleep-aware overwork curve")
	check(not predicted.days[1].blocked and predicted.days[1].people.hina_dress.tired,"early warning")
	compare(predicted)

func crossing() -> void:
	start()
	unlock()
	build_now("pier")
	t.sea.trips=1
	build_now("observatory")
	check(O.visible_through(t)==4,"3-day observatory forecast")
	t.sea.outfitting=2
	t.staff.pupils.hina_dress.pilot=true
	t.sea.islands.isle_12.deed=true
	t.sea.district("isle_12")
	t.staff.auto_feed=true
	t.farm.deposit("wheat",7,2)
	assign(1,"water",0)
	assign(3,"harvest",0)
	assign(2,"wood",0,{},2)
	assign(2,"water",1,{"group":"n0"},2)
	assign(3,"sow",0,{"group":"n0","crop":"bean"},3)
	var ticket:=t.sea.prepare(t,"isle_12",["hina_dress","arisu_maid"],2,"",false,"pump")
	good(ticket)
	var planned:=preview(2,3,ticket)
	check(not planned.canceled,"able to board")
	good(t.sea.book_route(t,"isle_12",["hina_dress","arisu_maid"],2,"",false,"pump"))
	var booked:=preview(2,3)
	check(planned.days==booked.days,"escrow counted once")
	save_load()
	compare(booked)
	check(t.sea.trip.is_empty() and t.sea.records.size()==1,"safe return")
	check(t.items.bronze==500 and t.items.steel==500,"unused kit back on ship")

func canceled() -> void:
	start()
	unlock()
	build_block_now("commons_park")
	build_block_now("apartments")
	build_now("pier")
	t.sea.outfitting=1
	t.staff.pupils.hina_dress.pilot=true
	for i in 10:jump(6)
	check(t.day==11,"approach first long-wind day")
	var plan:=t.sea.prepare(t,"isle_06",["hina_dress","arisu_maid"],12)
	good(plan)
	var forecast:=preview(12,12,plan)
	check(forecast.canceled and "退" in forecast.reason,"storm refund")
	good(t.sea.book_route(t,"isle_06",["hina_dress","arisu_maid"],12))
	compare(forecast)

func heavy() -> void:
	start()
	unlock()
	for i in range(1,24):lot_now(i)
	for i in 24:
		var zone:="n"+str(i)
		t.farm.irrigated.append(zone)
		t.farm.sprinklers.append(WATER.unit(zone,"spray16",Vector2i.ZERO,false,2))
		for k in 16:
			var p:Dictionary=t.farm.plots[B.field_id(i,k)]
			p.crop="carrot"
			p.days=2
			p.wet=k%2==0
			p.fallow=false
	t.farm.intake=12
	var began:=Time.get_ticks_usec()
	var report:=preview(1,4)
	print("CHECK full north elapsed %.1f ms including snapshots"%((Time.get_ticks_usec()-began)*.001))
	check(report.days[0].ledger.missed==192 and report.days[1].ledger.spray==384,"all parcels")
	compare(report)

func run():
	SLOT="user://qa__outlook.json"
	trial()
	shortage()
	storm()
	crossing()
	canceled()
	heavy()
	sim.free()
	for path in [SLOT,SLOT+".previous",SLOT+".writing"]:
		if FileAccess.file_exists(path):DirAccess.remove_absolute(path)
	print("PASS" if not errors else "FAIL"," outlook ",tests-errors,"/",tests)
	quit(int(errors>0))
