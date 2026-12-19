extends "res://tests/test_campaign.gd"

## J (0.22.0): the dawn health batch, sick-leave roster lock and the one-time
## release of unstarted reservations. These fixtures drive the real clock and
## the ordinary scheduling / seafaring commands; no UI or production saves.
const Order=preload("res://scripts/settlement/CounterOrders.gd")
const School=preload("res://scripts/settlement/School.gd")
const Outlook=preload("res://scripts/settlement/Outlook.gd")
const Sleep=preload("res://scripts/settlement/SleepCare.gd")
const MAID:="arisu_maid"
const HINA:="hina_dress"
const AKO:="ako_dress"
const HOSHINO:="hoshino"
const CHECK_IN:="user://qa_sick_roster.json"

func quiet_people():
	for id:String in t.staff.roster:
		var r=t.resident(id)
		r.energy=95
		r.mood=80
		r.stress=10
		t.staff.pupils[id].stop=false
		t.staff.pupils[id].warn=false

func add_dorm():
	var site:Dictionary=t.city.candidate(t,"dorm")
	if site.is_empty():site=t.layout.candidate("dorm")
	t.layout.set_piece("dorm",site)
	t.built.dorm=t.day
	t.modules.beds=4

func activate_fixture(kind:String):
	var site:Dictionary=t.city.candidate(t,kind)
	if site.is_empty():site=t.layout.candidate(kind)
	t.layout.set_piece(kind,site)
	t.built[kind]=t.day

func finish_site(kind:String,where:Dictionary={}) -> String:
	var result:=t.build(kind,where)
	good(result,"build "+kind)
	if not result.ok:return ""
	var id:=str(result.target)
	t.projects[id].remaining=0
	good(t.complete_project(id),"finish "+kind)
	return id

func full_orders_count(id:String) -> int:
	var total:=0
	for order:Dictionary in t.staff.orders.values():
		if str(order.get("who",""))==id and order.get("job","rest")!="rest":total+=1
	return total

func norm_numbers(value:Variant) -> Variant:
	if value is Dictionary:
		var out:Dictionary={}
		for key:Variant in value:out[str(key)]=norm_numbers(value[key])
		return out
	if value is Array:
		var list:Array=[]
		for item:Variant in value:list.append(norm_numbers(item))
		return list
	if value is float and is_finite(value) and value==floorf(value):return int(value)
	return value

func snapshot_of(town) -> Dictionary:
	return norm_numbers({"day":town.day,"minute":town.minute,"health":town.city.health.save(),
		"staff":town.staff.save(),"points":town.points,"items":town.items,"storage":town.farm.storage,
		"trip":town.sea.trip,"counter":town.counter.save(),"projects":town.projects,
		"ledger":town.ledger,"notes":town.notes,"tasks":town.tasks.save()})

func core_snapshot() -> Dictionary:
	return snapshot_of(t)

func force_report_quality(id:String,quality:String) -> void:
	var health=t.city.health
	var report:Dictionary=health.report(id)
	var score:=0 if quality=="restless" else 2 if quality=="light" else 4 if quality=="normal" else 6
	report["score"]=score
	report["quality"]=quality
	report["settled"]=false
	health.latest[id]=report

func wake_state_after(id:String,before:Vector3i) -> Vector3i:
	var delta:=t.city.health.recovery_delta(t,id,t.day-1)
	return (before+School.impact("夜")+delta).clamp(Vector3i.ZERO,Vector3i(100,100,100))

func needs_phrase(lines:PackedStringArray,phrase:String) -> bool:
	for line:String in lines:
		if line.contains(phrase):return true
	return false

func dawn_settlement_and_release():
	start()
	unlock()
	quiet_people()
	for id in ["hall","market_hall"]:
		t.layout.set_piece(id,t.layout.candidate(id))
		t.built[id]=t.day
	build_now("pier")
	t.tasks.milestones["3"]=1
	t.staff.learn(t,AKO,"营造",30,false)
	t.staff.pupils[MAID].pilot=true
	t.staff.pupils[HINA].pilot=true
	t.sea.outfitting=1
	t.staff.auto_feed=true
	t.farm.deposit("wheat",30,1)
	var project_result:=t.build("flower_shop")
	good(project_result,"order a construction site")
	var project:String=str(project_result.get("target",""))
	var packing_day:=2
	var packing_index:=0
	var goods:=Order.demand(t.sea.world_seed,packing_day,packing_index)
	for item:String in goods:
		if item in C.ITEMS:t.items[item]=500
		else:t.farm.deposit(item,int(goods[item])+2,2)
	jump(22)
	quiet_people()
	good(t.lessons.plan(t,"营造",AKO,MAID,2,0),"pair lesson")
	good(t.staff.assign(t,MAID,2,1,{"job":"packing","index":packing_index}),"unstarted packing")
	good(t.staff.assign(t,HINA,2,0,{"job":"wood"}),"healthy student order")
	good(t.staff.assign(t,MAID,4,0,{"job":"construct","target":project}),"future construction")
	good(t.staff.assign(t,MAID,4,1,{"job":"wood"}),"future wood")
	var target:=""
	for id:String in t.sea.options():
		if int(t.sea.islands[id].distance)==1:target=id;break
	check(target!="","a one-day offshore target exists")
	var points_pre_book:=t.points
	var items_pre_book:=t.items.duplicate(true)
	var storage_pre_book:=t.farm.storage.duplicate(true)
	good(t.sea.book_route(t,target,[MAID,HINA],3),"two-person waiting voyage")
	check(not t.sea.trip.is_empty() and not t.sea.trip.at_sea,"voyage waits before departure")
	var escrow:Dictionary=t.sea.trip.escrow.duplicate(true)
	var state_before:=t.staff.state_of(t.resident(MAID))
	var escrow_total:=0
	for n:Variant in escrow.get("items",{}).values():escrow_total+=int(n)
	check(escrow_total>0,"voyage escrow is real")
	check(t.items!=items_pre_book or t.farm.storage!=storage_pre_book,"booking really escrowed materials")
	check(not t.staff.orders.is_empty(),"reservations exist before dawn")
	# Let the night report freeze first, then seed the deterministic sickness
	# threshold without changing the already-frozen quality or score.
	force_report_quality(MAID,"light")
	t.city.health.states[MAID]={"debt":3,"sick_days":0}
	t.city.health.revision+=1
	# 05:59 on day 2 is after midnight, before the 06:00 School.wake.
	jump(359.0/60.0)
	check(t.day==2 and t.minute<360.0,"05:59 clock before dawn")
	check(not t.city.health.is_sick(MAID),"not sick before the dawn batch")
	check(sim.save_to_file(CHECK_IN),"05:59 save written")
	# Apply the crossing exactly as the real clock does.
	jump(6)
	check(t.staff.wake_day==2,"wake receipt written")
	check(t.city.health.morning_settled(2),"health ledger settled once")
	check(t.city.health.is_sick(MAID) and t.city.health.sick_days(MAID)==2,"new sick day is protected")
	check(t.city.health.debt_of(MAID)==4,"light night debt reaches four")
	check(not t.city.health.is_sick(HINA),"other students remain healthy")
	check(t.staff.state_of(t.resident(MAID))==wake_state_after(MAID,state_before),"one night-rest vector applied")
	check(t.points==points_pre_book and t.items==items_pre_book and t.farm.storage==storage_pre_book,"waiting voyage and all unstarted goods fully refunded")
	check(t.sea.trip.is_empty(),"waiting voyage atomically cancelled")
	check(t.counter.booking(t,2).is_empty(),"packing order released")
	check(not t.staff.orders.has(School.key(MAID,2,1)),"sick packing seat removed")
	check(not t.staff.orders.has(School.key(MAID,2,0)) and not t.staff.orders.has(School.key(AKO,2,0)),"both lesson seats released")
	check(not t.staff.orders.has(School.key(MAID,4,0)) and not t.staff.orders.has(School.key(MAID,4,1)),"future construction and wood released")
	check(t.projects.has(project) and int(t.projects[project].held)==0,"pending project keeps its escrow but no held seat")
	check(t.staff.orders.has(School.key(HINA,2,0)) and t.staff.entry(HINA,2,0).job=="wood","healthy student's order survives")
	check(full_orders_count(MAID)==0,"sick student has no unstarted non-rest order")
	var saved_six:=t.save()
	var core_six:=core_snapshot()
	t.staff.wake(t)
	check(core_snapshot()==core_six,"same-day second wake changes nothing")
	check(sim.save_to_file(CHECK_IN+".0600"),"06:00 save written")
	check(sim.load_from_file(CHECK_IN+".0600"),"06:00 save reloads")
	t=sim.township
	check(core_snapshot()==core_six,"06:00 save reload is stable")
	t.staff.wake(t)
	check(core_snapshot()==core_six,"06:00 reload cannot apply wake again")
	check(sim.load_from_file(CHECK_IN),"reload the same 05:59 file")
	t=sim.township
	jump(6)
	check(core_snapshot()==core_six,"05:59 replay reaches the identical settlement")
	check(t.staff.state_of(t.resident(MAID))==wake_state_after(MAID,state_before),"05:59 replay gives the same night rest")
	check(norm_numbers(t.city.health.save())==norm_numbers(saved_six.city.health),"05:59 replay is deterministic")
	var worked_before:=int(t.staff.pupils[HINA].worked)
	jump(8)
	check(t.staff.active_job(MAID).get("job","")=="rest","sick student starts only rest")
	check(t.staff.active_job(HINA).get("job","")=="wood","healthy student starts work")
	jump(12)
	check(int(t.staff.pupils[HINA].worked)==worked_before+1,"healthy student completes real work")
	check(int(t.staff.pupils[MAID].worked)==0,"sick rest is not work or experience")

func sick_lock_paths():
	start()
	unlock()
	quiet_people()
	activate_fixture("hall")
	activate_fixture("market_hall")
	build_now("pier")
	t.tasks.milestones["3"]=1
	t.staff.pupils[MAID].cert=true
	t.staff.learn(t,AKO,"营造",30,false)
	t.city.health.states[MAID]={"debt":0,"sick_days":2}
	t.city.health.revision+=1
	check(not t.city.can_visit(t,MAID),"sick student cannot visit leisure")
	bad(t.staff.assign(t,MAID,1,0,{"job":"wood"}),"manual work rejects sick leave")
	var machine_attempt:=t.staff.assign(t,MAID,1,0,{"job":"reap","group":"n0"})
	check(not machine_attempt.ok and str(machine_attempt.message).contains("病假"),"machine shift rejects sick driver")
	bad(t.staff.review(t,MAID,1,0,{"job":"wood","repeat":true}),"repeat schedule rejects sick leave")
	good(t.staff.assign(t,MAID,1,1,{"job":"rest"}),"rest remains allowed")
	bad(t.lessons.plan(t,"营造",AKO,MAID,1,0,true),"paired lesson rejects sick pupil")
	bad(t.lessons.plan(t,"营造",MAID,AKO,1,0,true),"paired lesson rejects sick teacher")
	bad(t.office.sign_on(t,{"groups":{"garden":{"mode":"gather","crop":"wheat"}},"crew":[MAID],
		"days":1,"min_cash":0,"machine":false,"one_shift":false,"wet_only":false,"leave_room":0,"priority":"garden"}),"farm co-op rejects sick crew")
	check(not MAID in t.office.defaults(t,"garden").crew,"farm co-op defaults omit sick crew")
	check(t.counter.issue(t,{"who":MAID,"day":1,"half":0,"index":0,"job":"packing"}).contains("病假"),"packing issue rejects sick worker")
	good(t.staff.assign(t,HINA,1,0,{"job":"wood"}),"healthy wood shift")
	bad(t.staff.relay(t,HINA,MAID,1,0),"relay rejects sick substitute")
	bad(t.staff.relay(t,MAID,HINA,1,0),"relay rejects sick original")
	t.staff.pupils[MAID].pilot=true
	var target:String=""
	for id:String in t.sea.options():target=id;break
	bad(t.sea.prepare(t,target,[MAID],1),"voyage rejects sick crew")
	var projected:=t.staff.projection(t,MAID,1,0,{"job":"wood","who":MAID,"day":1,"half":0})
	check(projected.note=="病假休养" and projected.load=="休","projection forces rest during sick leave")
	# Directly install an illegal seat, then exercise the final pre-start gate.
	t.staff.orders.clear()
	t.staff.orders[School.key(MAID,1,0)]={"who":MAID,"job":"wood","day":1,"half":0,"started":false}
	t.staff.orders[School.key(HINA,1,0)]={"who":HINA,"job":"wood","day":1,"half":0,"started":false}
	t.staff.start(t,0)
	check(t.staff.entry(MAID,1,0).job=="rest" and t.staff.entry(MAID,1,0).get("started",false),"start gate turns sick work into rest")
	check(str(t.staff.entry(MAID,1,0).get("blocked","")).contains("病假"),"start gate gives evidence")
	check(t.staff.active_job(HINA).get("job","")=="wood","healthy shift still starts")
	check(School.Care.concerns(t,MAID).front().key=="sick","welfare sick concern is first")
	check(needs_phrase(School.Care.needs(t,MAID),"病假还剩 2 日"),"welfare needs states the sick day count")

func countdown_projection_return():
	start()
	unlock()
	add_dorm()
	quiet_people()
	t.city.health.states[MAID]={"debt":4,"sick_days":2}
	t.city.health.revision+=1
	check(School.Care.concerns(t,MAID).front().key=="sick","sick is the leading concern")
	check(School.Care.concerns(t,MAID).size()==2 and School.Care.concerns(t,MAID)[1].key=="bad_sleep","sleep debt is the next leading concern")
	check(t.staff.projection(t,MAID,t.day,0,{"job":"wood","who":MAID,"day":t.day,"half":0}).note=="病假休养","day one is held")
	jump(22)
	jump(6)
	check(t.city.health.is_sick(MAID) and t.city.health.sick_days(MAID)==1,"one full care day leaves one sick day")
	check(t.city.health.debt_of(MAID)==2,"care day lowers debt by two")
	check(needs_phrase(School.Care.needs(t,MAID),"病假还剩 1 日"),"needs follows remaining sick days")
	var predicted:=t.staff.projection(t,MAID,3,0,{"job":"wood","who":MAID,"day":3,"half":0})
	check(predicted.note!="病假休养","projection predicts return for day three")
	jump(22)
	jump(6)
	check(not t.city.health.is_sick(MAID),"second morning returns to health")
	check(bool(t.city.health.report(MAID).get("returned",false)),"return is explicit, not a new sickness")
	check(not bool(t.city.health.report(MAID).get("new_sick",true)),"return does not re-roll sickness")
	check(not needs_phrase(School.Care.needs(t,MAID),"病假还剩"),"needs no longer asks for sick leave")
	check(t.staff.state_of(t.resident(MAID))==predicted.before,"projected return morning equals the actual wake state")
	quiet_people()
	good(t.staff.assign(t,MAID,3,0,{"job":"wood"}),"returned student can be scheduled again")

func overlap_stop_and_strike():
	start()
	unlock()
	add_dorm()
	quiet_people()
	for id:String in [MAID,HINA]:
		var p:Dictionary=t.staff.pupils[id]
		p.stop=true
		p.last_work=t.total_time()-30
		t.staff.requests.erase(id)
	t.staff._collective(t)
	check(not t.staff.strike.is_empty(),"collective stop is active before dawn")
	var strike_before:=t.staff.strike.duplicate(true)
	t.city.health.states[MAID]={"debt":0,"sick_days":2}
	t.city.health.revision+=1
	t.staff.wake(t)
	check(t.city.health.is_sick(MAID),"illness overlaps the stop")
	check(t.staff.pupils[MAID].stop,"sick leave does not clear the existing stop")
	check(t.staff.pupils[HINA].stop,"other stopped student remains stopped")
	check(t.staff.strike==strike_before,"collective stop protocol survives the sick morning")
	check(not t.staff.pupils[MAID].pause>0,"no fake work is recorded for recovery")
	check(School.Care.concerns(t,MAID).front().key=="sick","overlap concern names sickness first")
	t.staff._recover(t)
	check(t.staff.pupils[MAID].stop and t.staff.strike==strike_before,"roster recompute cannot clear sick leave")

func two_new_sick_in_roster_order():
	start()
	unlock()
	quiet_people()
	jump(22)
	quiet_people()
	good(t.staff.assign(t,MAID,2,0,{"job":"wood"}),"first sick student's seat")
	good(t.staff.assign(t,HINA,2,0,{"job":"wood"}),"second sick student's seat")
	force_report_quality(MAID,"light")
	force_report_quality(HINA,"light")
	t.city.health.states[MAID]={"debt":3,"sick_days":0}
	t.city.health.states[HINA]={"debt":3,"sick_days":0}
	t.city.health.revision+=1
	jump(359.0/60.0)
	jump(6)
	check(t.city.health.is_sick(MAID) and t.city.health.is_sick(HINA),"two consecutive students enter sick leave")
	check(bool(t.city.health.report(MAID).get("new_sick",false)) and bool(t.city.health.report(HINA).get("new_sick",false)),"both get a new sick report")
	check(not t.city.health.is_sick(AKO) and not t.city.health.is_sick(HOSHINO),"other students are still well")
	check(full_orders_count(MAID)==0 and full_orders_count(HINA)==0,"both sick students' seats are released")
	check(School.Care.concerns(t,MAID).front().key=="sick" and School.Care.concerns(t,HINA).front().key=="sick","both concerns lead with sick")

func save_clock_windows_and_room_change():
	start()
	unlock()
	add_dorm()
	activate_fixture("bookshop")
	quiet_people()
	jump(1199.0/60.0)
	check(t.day==1 and t.minute==1199.0,"19:59 fixture")
	check(sim.save_to_file(CHECK_IN+".1959"),"19:59 save")
	sim.step(0.5)
	check(t.minute>=1200.0 and t.minute<1201.0,"natural step crosses 20:00")
	check(not t.city.visits.is_empty(),"evening visits happen once at 20:00")
	var natural20:=core_snapshot()
	check(sim.load_from_file(CHECK_IN+".1959"),"reload 19:59 for the jump path")
	t=sim.township
	jump(20)
	check(core_snapshot()==natural20,"jump 20:00 equals natural 20:00")
	check(sim.save_to_file(CHECK_IN+".2000"),"20:00 save")
	var held20:=core_snapshot()
	check(sim.load_from_file(CHECK_IN+".2000"),"20:00 load")
	t=sim.township
	check(core_snapshot()==held20,"20:00 save/load keeps visits")
	var state20:=t.staff.state_of(t.resident(MAID))
	t.city.evening(t)
	check(t.staff.state_of(t.resident(MAID))==state20,"20:00 repeated entry does not pay again")
	jump(1319.0/60.0)
	check(t.minute==1319.0,"21:59 fixture")
	check(sim.save_to_file(CHECK_IN+".2159"),"21:59 save")
	sim.step(0.5)
	check(t.minute>=1320.0 and t.minute<1321.0,"natural step crosses 22:00")
	check(t.city.last.get("day",0)==1 and t.city.health.report(MAID).get("night",0)==1,"22:00 captures the night")
	var natural22:=core_snapshot()
	check(sim.load_from_file(CHECK_IN+".2159"),"reload 21:59 for 22:00 jump")
	t=sim.township
	jump(22)
	check(core_snapshot()==natural22,"jump 22:00 equals natural 22:00")
	check(sim.save_to_file(CHECK_IN+".2200"),"22:00 save")
	var held22:=core_snapshot()
	check(sim.load_from_file(CHECK_IN+".2200"),"22:00 load")
	t=sim.township
	check(core_snapshot()==held22,"22:00 save/load keeps the frozen night")
	var report_before:=t.city.health.report(MAID)
	var delta_before:=t.city.health.recovery_delta(t,MAID,1)
	var home:String=str(t.city.plan(t).address.get(MAID,""))
	quiet_people()
	good(t.remove(home),"midnight room change is allowed after the snapshot")
	check(str(t.city.plan(t).address.get(MAID,""))!=home,"address changed after midnight")
	check(t.city.health.report(MAID)==report_before,"room change cannot rewrite the frozen report")
	check(t.city.health.recovery_delta(t,MAID,1)==delta_before,"room change cannot rewrite recovery")
	check(sim.save_to_file(CHECK_IN+".2200move"),"save after midnight room change")
	check(sim.load_from_file(CHECK_IN+".2200move"),"load after midnight room change")
	t=sim.township
	check(t.city.health.report(MAID)==report_before and t.city.health.recovery_delta(t,MAID,1)==delta_before,"frozen sleep survives the room-change reload")
	var pre_wake:=t.staff.state_of(t.resident(MAID))
	jump(6)
	var expected:Vector3i=(pre_wake+School.impact("夜")+delta_before).clamp(Vector3i.ZERO,Vector3i(100,100,100))
	check(t.staff.state_of(t.resident(MAID))==expected,"wake uses the frozen sleep after the room change")

func outlook_fork_matches_dawn():
	start()
	unlock()
	quiet_people()
	activate_fixture("hall")
	activate_fixture("market_hall")
	build_now("pier")
	t.tasks.milestones["3"]=1
	t.staff.learn(t,AKO,"营造",30,false)
	t.staff.pupils[HINA].pilot=true
	t.sea.outfitting=1
	t.staff.auto_feed=true
	t.farm.deposit("wheat",30,1)
	var project_result:=t.build("flower_shop")
	good(project_result,"escrowed project for the outlook comparison")
	var project:String=str(project_result.get("target",""))
	jump(22)
	quiet_people()
	good(t.lessons.plan(t,"营造",AKO,HOSHINO,2,0,true),"healthy lesson survives dawn")
	good(t.staff.assign(t,MAID,2,1,{"job":"wood"}),"sick student's planned morning")
	var target:=""
	for id:String in t.sea.options():
		if int(t.sea.islands[id].distance)==1:target=id;break
	good(t.sea.book_route(t,target,[HINA,AKO],3),"healthy waiting crew")
	force_report_quality(MAID,"light")
	t.city.health.states[MAID]={"debt":3,"sick_days":0}
	t.city.health.revision+=1
	jump(359.0/60.0)
	check(sim.save_to_file(CHECK_IN+".outlook"),"05:59 comparison save")
	var before:=core_snapshot()
	var clock:=Outlook.fork(t)
	check(core_snapshot()==before,"fork itself never mutates the real town")
	clock.jump_to_hour(12)
	var forecast_t=clock.township
	var forecast_snapshot:=snapshot_of(forecast_t)
	jump(12)
	check(not forecast_t.city.health.is_sick(HINA) and forecast_t.city.health.is_sick(MAID),"fork predicts the same sick roster")
	check(forecast_t.staff.orders.get(School.key(MAID,2,1),{}).is_empty(),"fork predicts the sick reservation release")
	check(forecast_t.lessons.projects.has("营造"),"fork predicts the surviving lesson topic")
	check(forecast_snapshot==core_snapshot(),"same 05:59 save: actual 12:00 equals Outlook.fork")
	check(forecast_t.farm.storage==t.farm.storage,"same remaining food and stores")
	check(forecast_t.projects[project].escrow==t.projects[project].escrow,"same escrowed project materials")
	check(forecast_t.sea.trip.get("crew",[])==t.sea.trip.get("crew",[]) and t.sea.trip.get("crew",[])==[HINA,AKO],"same sailing crew")
	clock.free()

func all_sick_teacher_and_relief():
	start()
	unlock()
	quiet_people()
	for id:String in t.staff.roster:
		t.city.health.states[id]={"debt":0,"sick_days":2}
	t.city.health.revision+=1
	var plot:Dictionary=t.farm.plots.plot0
	plot.crop="wheat";plot.ready=true;plot.days=3;plot.age=3;plot.wet=true;plot.trial=-1.0
	t.farm.rev+=1
	t.staff.wake(t)
	check(t.city.health.is_sick(MAID) and t.city.health.is_sick(HINA) and t.city.health.is_sick(AKO) and t.city.health.is_sick(HOSHINO),"all four students are on sick leave")
	var wheat_before:=t.farm.quantity("wheat")
	good(t.manual(["plot0"],"harvest"),"teacher can still work a bed while all students rest")
	check(t.farm.quantity("wheat")>wheat_before,"teacher harvest actually enters the barn")
	for id:String in t.staff.roster:check(t.staff.active_job(id).get("job","")=="rest","all sick shifts become rest")
	t.joy=10
	good(t.tasks.accept(t,"R01"),"neighbour soup relief is available at low happiness")
	check(t.pots>=t.required_meals() and t.dining.table.size()>=t.required_meals(),"relief fills the full meal count for everyone")
	jump(12)
	var worked:=false
	for line:Dictionary in t.staff.work_log:
		if int(line.get("day",0))==t.day and str(line.get("job","rest"))!="rest":worked=true
	check(not worked,"teacher farming did not create student work credit")
	for id:String in t.staff.roster:check(t.city.health.is_sick(id),"all-day rest does not silently end sick leave")

func already_sailed_trip_keeps_running():
	start()
	unlock()
	quiet_people()
	build_now("pier")
	t.farm.deposit("wheat",30,1)
	var target:String=str(t.sea.options().front())
	good(t.sea.book_route(t,target,[MAID],2),"book a voyage for tomorrow")
	jump(8)
	check(t.day==2 and t.sea.trip.get("at_sea",false),"the booked voyage departed at 08:00")
	check(t.sea.trip.get("crew",[])==[MAID],"crew is already on board")
	# This is a direct guard test: naturally the sea rule excludes at-sea
	# students from the shore health capture, so this state cannot come from
	# the normal dawn and must not cut an underway trip either.
	t.city.health.states[MAID]={"debt":0,"sick_days":2}
	t.city.health.revision+=1
	var voyage:Dictionary=t.sea.trip.duplicate(true)
	var orders_before:=t.staff.orders.duplicate(true)
	t.staff._release_sick_reservations(t)
	check(t.sea.trip==voyage,"an at-sea voyage is not cancelled")
	check(t.staff.orders==orders_before,"started/at-sea sailing seats are kept")
	jump(18)
	check(t.sea.trip.is_empty() and not t.sea.records.is_empty(),"the already-sailed trip returns normally")
	check(t.sea.trips==1,"completed voyage is counted once")

func infirmary_snapshot_is_authoritative():
	# 22:00 without the clinic, then late moves: putting it back cannot rewrite
	# the report or the forecast. A report that captured care keeps it after
	# the building is packed away.
	for late in [false,true]:
		infirmary_dawn_case(false,late,false)
	infirmary_dawn_case(true,false,true)

func infirmary_dawn_case(clinic_at_night:bool,late_change:bool,low_roll:bool):
	start()
	boost()
	t.staff.auto_feed=true
	build_now("kitchen")
	build_now("well")
	build_now("mill")
	t.city.founded_day=maxi(1,t.day)
	t.city.streak=3
	var spot:=B.make("infirmary",B.HOME,Vector2i(25,-17))
	var clinic:=finish_site("infirmary",spot)
	check(clinic!="","clinic exists for the snapshot fixture")
	if not clinic_at_night:good(t.remove(clinic,true),"store clinic before 22:00")
	var seed_value:=1
	for sd in range(1,10000):
		if (Sleep.roll_for(sd,MAID,1)<.5)==low_roll:
			seed_value=sd
			break
	t.sea.world_seed=seed_value
	t.city.health.states[MAID]={"debt":3,"sick_days":0}
	t.city.health.revision+=1
	jump(22)
	var report:Dictionary=t.city.health.report(MAID)
	check(report.get("zone","")==B.HOME,"land student has a same-zone report")
	check(bool(report.get("infirmary",not clinic_at_night))==clinic_at_night,"22:00 freezes the clinic fact")
	if clinic_at_night:
		good(t.remove(clinic,true),"store a clinic that was active at 22:00")
	elif late_change:
		good(t.move(clinic,spot),"put the clinic back after 22:00")
	jump(359.0/60.0)
	var before:=snapshot_of(t)
	var proposal:={"job":"wood","who":MAID,"day":2,"half":0}
	var first:=t.staff.projection(t,MAID,2,0,proposal)
	var second:=t.staff.projection(t,MAID,2,0,proposal)
	check(first==second,"repeated preview is identical")
	check(snapshot_of(t)==before,"preview never mutates the archive")
	check(first.note=="病假休养" and first.load=="休","05:59 forecast matches the frozen night")
	check(sim.save_to_file(CHECK_IN+".clinic"),"05:59 clinic snapshot saved")
	check(sim.load_from_file(CHECK_IN+".clinic"),"05:59 clinic snapshot reloaded")
	t=sim.township
	check(snapshot_of(t)==before,"clinic snapshot keep read is stable")
	check(t.staff.projection(t,MAID,2,0,proposal)==first,"preview survives the reload")
	var clock:=Outlook.fork(t)
	clock.jump_to_hour(6)
	var forecast_t=clock.township
	var expected_days:=1 if clinic_at_night else 2
	check(forecast_t.city.health.is_sick(MAID),"Outlook sees the same sick morning")
	check(forecast_t.city.health.sick_days(MAID)==expected_days,"Outlook sees the same sick length")
	clock.free()
	jump(6)
	check(t.city.health.is_sick(MAID),"actual dawn enters sick leave")
	check(t.city.health.sick_days(MAID)==expected_days,"actual dawn uses the frozen clinic fact")
	check(t.city.health.report(MAID).get("sick_roll",-1.0)==Sleep.roll_for(seed_value,MAID,1),"dawn did not redraw the deterministic roll")

func routebook_sick_captain_uses_healthy_reserve():
	route_fixture()
	var dock=t.sea.service
	good(t.sea.schedule(t,"isle_00",HINA,1,"materials",2),"service line")
	good(dock.standby(t,"isle_00",MAID),"healthy reserve")
	t.city.health.states[HINA]={"debt":3,"sick_days":2}
	t.city.health.revision+=1
	jump(6)
	check(t.city.health.is_sick(HINA),"main captain is on sick leave at 06:00")
	check(not t.city.health.is_sick(MAID),"reserve stays healthy")
	check(not dock.records.is_empty() and dock.records.front().ok,"sick captain's route is dispatched to the reserve")
	check(str(dock.records.front().who)==MAID,"record names the healthy reserve")
	check(t.sea.trip.get("crew",[])==[MAID],"waiting trip crew is the healthy reserve")
	check(t.sea.trip.get("target","")=="isle_00","waiting trip keeps its destination")
	jump(8)
	check(t.sea.trip.get("at_sea",false),"reserve departs at 08:00")
	check(t.sea.trip.get("crew",[])==[MAID],"at-sea crew is the reserve")
	check(t.staff.entry(MAID,2,0).get("job","")=="sail" and t.staff.entry(MAID,2,0).get("started",false),"reserve has the started sailing shift")
	var main_has_sail:=false
	for row:Dictionary in t.staff.orders.values():
		if str(row.get("who",""))==HINA and str(row.get("job",""))=="sail":main_has_sail=true
	check(not main_has_sail,"sick main captain has no sailing seat")
	# Both people sick: atomic failure, no boat, no deducted supplies, no seat.
	route_fixture()
	dock=t.sea.service
	good(t.sea.schedule(t,"isle_00",HINA,1,"materials",2),"second service line")
	good(dock.standby(t,"isle_00",MAID),"second healthy reserve")
	t.city.health.states[HINA]={"debt":3,"sick_days":2}
	t.city.health.states[MAID]={"debt":3,"sick_days":2}
	t.city.health.revision+=1
	var points_before:=t.points
	var storage_before:=t.farm.storage.duplicate(true)
	var items_before:=t.items.duplicate(true)
	var warehouse_before:=int(t.sea.islands.isle_00.warehouse.get("wood",0))
	jump(6)
	check(t.sea.trip.is_empty(),"two sick pilots do not create a trip")
	check(t.staff.orders.is_empty(),"two sick pilots leave no booking seat")
	check(not dock.records.is_empty() and not bool(dock.records.front().ok),"dispatch reports the failed standby")
	check(str(dock.records.front().msg).contains("病假"),"failure names the sick captain or reserve")
	check(t.points==points_before and t.farm.storage==storage_before and t.items==items_before,"failed dispatch deducts no supplies")
	check(int(t.sea.islands.isle_00.warehouse.get("wood",0))>=warehouse_before,"warehouse stock is not charged")
	jump(8)
	check(t.sea.trip.is_empty() and t.sea.records.is_empty(),"no delayed trip or receipt after 08:00")

func route_fixture():
	start()
	unlock()
	build_now("pier")
	build_now("barn")
	build_now("mill")
	build_now("glasshouse")
	build_now("hall")
	build_now("hub")
	t.staff.pupils[HINA].pilot=true
	t.staff.pupils[MAID].pilot=true
	t.farm.deposit("wheat",120,1)
	var port:Dictionary=t.sea.islands.isle_00
	port.seen=1
	port.repaired=1
	port.outpost=true
	port.deed=true
	t.sea.district("isle_00")
	t.sea.islands.isle_00.warehouse={"wood":39}

func run():
	SLOT=CHECK_IN
	dawn_settlement_and_release()
	sick_lock_paths()
	countdown_projection_return()
	overlap_stop_and_strike()
	two_new_sick_in_roster_order()
	save_clock_windows_and_room_change()
	outlook_fork_matches_dawn()
	all_sick_teacher_and_relief()
	already_sailed_trip_keeps_running()
	infirmary_snapshot_is_authoritative()
	routebook_sick_captain_uses_healthy_reserve()
	if is_instance_valid(sim):sim.free()
	for ext in ["",".0600",".0600.previous",".0600.writing",".previous",".writing",
			".1959",".2000",".2159",".2200",".2200move",".outlook",".clinic"]:
		if FileAccess.file_exists(SLOT+ext):DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT+ext))
	print("PASS" if not errors else "FAIL"," sick roster ",tests-errors,"/",tests)
	quit(int(errors>0))
