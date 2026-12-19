extends "res://tests/test_campaign.gd"

const Office=preload("res://scripts/settlement/FarmOffice.gd")
const Outlook=preload("res://scripts/settlement/Outlook.gd")
const S=preload("res://scripts/settlement/School.gd")
const W=preload("res://scripts/settlement/WaterGrid.gd")
const DRIVER:="hina_dress"
const FIRST:="arisu_maid"

func prepare(lots:=2):
	start()
	unlock()
	t.tasks.milestones["3"]=1
	build_now("barn")
	build_now("shed")
	build_now("smeltery")
	good(t.make_tractor())
	t.staff.pupils[DRIVER].cert=true
	t.staff.drivers.append(DRIVER)
	t.staff.auto_feed=true
	t.farm.deposit("wheat",20)
	for i in range(1,lots):lot_now(i)
	for who in t.staff.roster:
		var r=t.resident(who)
		r.energy=96;r.mood=89;r.stress=10
	t.farm.intake=12

func fill(group:String,crop:String,ready:=false,wet:=false):
	for id in t.farm.members(group):
		var row:Dictionary=t.farm.plots[id]
		row.crop=crop
		row.wet=wet;row.ready=ready
		row.days=C.CROPS[crop].days if crop!="" else 0
		row.age=row.days if ready else 0;row.trial=-1.
	t.farm.rev+=1

func book(pick:String,mode:="seed",crop:="wheat"):
	var data:=t.office.defaults(t,pick)
	data.groups[pick]={"mode":mode,"crop":crop}
	data.days=3
	data.one_shift=false
	return data

func license_and_budget():
	start()
	bad(t.office.sign_on(t,t.office.defaults(t,"garden")),"locked until delegation")
	prepare()
	var data:Dictionary=book("n0","seed","carrot")
	data.groups.n1={"mode":"gather","crop":"wheat"}
	var bad_entry:=data.duplicate(true)
	bad_entry.groups.n0.crop="invalid"
	bad(t.office.sign_on(t,bad_entry),"no invented seeds")
	var threshold:=t.points-43
	data.min_cash=threshold
	data.crew=[FIRST,DRIVER]
	var base:=t.farm.count()
	good(t.office.sign_on(t,data))
	data.crew.clear()
	check(t.office.settings.crew.size()==2,"holds own copy")
	jump(10)
	check(t.staff.active_job(DRIVER).job!="plant","withhold a machine if minimum cash would prevent eight beds")
	check(t.points>=threshold and t.points==threshold+1,"seven seeds within cash")
	check(t.farm.count()==base,"not harvested at booking")
	var chosen:int=t.office.records[0].orders.size()
	check(chosen==2,"rounded hand batches")
	save_load()
	jump(12)
	check(t.office.records[0].sow==7 and t.office.records[0].cost==42,"seven sown after reload")
	check(t.ledger.seeds==42 and t.points==threshold+1,"no double debit")
	check(t.office.records[0].finished,"receipt settled")
	good(t.office.suspend(t))
	jump(18)
	check(t.office.records.size()==1,"suspension at noon")
	prepare()
	fill("n0","wheat",true,true)
	fill("n1","corn",true,true)
	data=book("n0","gather")
	data.groups.n1={"mode":"gather","crop":"wheat"}
	assign(1,"reap",0,{"group":"n1"})
	assign(2,"rest",0)
	t.staff.requests.append("hoshino")
	good(t.office.sign_on(t,data))
	jump(10)
	check(t.vehicle_order().group=="n1" and not t.vehicle_order().has("delegated"),"player control")
	check(t.staff.active_job("ako_dress").job=="rest" and t.staff.active_job("hoshino").job=="rest","explicit rest and requests")
	check(t.office.records[0].orders.size()==1 and t.office.records[0].orders[0].who==FIRST and t.office.records[0].orders[0].job=="harvest","unlicensed fallback")
	check(t.staff.active_job(FIRST).group=="n0","not a duplicate plot")

func priorities():
	prepare()
	fill("n0","wheat",true,true)
	fill("n1","bean",false,false)
	var data:Dictionary=book("n0","gather")
	data.groups.n1={"mode":"tend","crop":"wheat"}
	data.crew=[DRIVER]
	data.one_shift=true
	good(t.office.sign_on(t,data))
	jump(10)
	check(t.staff.active_job(DRIVER).job=="water","dry crops before pinned harvest")
	good(t.office.suspend(t))
	var assigned_count:int=t.staff.active_job(DRIVER).plots.size()
	jump(12)
	check(t.office.records[0].water==assigned_count,"suspending does not interrupt a shift")
	check(t.ledger.student==assigned_count,"recorded irrigated count")
	prepare()
	fill("n0","wheat",true,true)
	data=book("n0")
	data.crew=[DRIVER]
	data.days=1
	data.one_shift=true
	good(t.office.sign_on(t,data))
	jump(10)
	check(t.vehicle_order().who==DRIVER and t.vehicle_order().job=="reap","qualified real route")
	save_load()
	check(t.vehicle_order().drive.has("rows"),"route still held")
	jump(18)
	check(t.office.records[1].harvest==16 and t.office.records[0].orders.is_empty(),"one shift limit, no second launch")
	jump(6)
	check(not t.office.running(t),"one day expiry")
	prepare()
	t.resident(DRIVER).stress=56
	fill("n0","wheat",true,true)
	data=book("n0")
	data.crew=[DRIVER]
	good(t.office.sign_on(t,data))
	jump(10)
	check(t.office.records[0].orders.is_empty(),"do not stack stressful work")

func full_harvest():
	prepare(24)
	good(t.remove("smeltery",true),"park the noisy smeltery after making the tractor")
	build_now("dorm")
	build_block_now("commons_park")
	t.modules.beds=4;t.modules.storage=6
	for who in C.STUDENTS:
		if who not in t.staff.roster:good(t.invite(who))
		for skill in C.SKILLS:t.staff.pupils[who].xp[skill]=18
		var person=t.resident(who)
		person.energy=95;person.mood=83;person.stress=6
	build_block_now("apartments")
	var data:Dictionary=book("n0","rotate")
	data.leave_room=2
	data.days=7
	for i in 24:
		var group:="n"+str(i)
		fill(group,["wheat","carrot","bean"][i%3],true,true)
		t.farm.irrigated.append(group)
		t.farm.sprinklers.append(W.unit(group,"spray16",Vector2i.ZERO,false,t.day))
		data.groups[group]={"mode":"rotate","crop":"wheat"}
	for id in t.farm.members("n23"):
		t.farm.plots[id].fertility=1
		t.farm.plots[id].last="grain"
	t.farm.gear_revision+=1
	var saved:=t.save()
	var r0=t.resident(DRIVER).to_dict()
	var start_at:=Time.get_ticks_usec()
	var forecast:=Outlook.plan(t,t.day,t.day+3,{},data)
	print("CHECK farm forecast ",(Time.get_ticks_usec()-start_at)/1000.," ms")
	good(forecast)
	check(t.save()==saved and r0==t.resident(DRIVER).to_dict() and t.minute==480,"no projection effects")
	good(t.office.sign_on(t,data))
	var bought:=0
	var actual:=0
	for step in 4:
		var expected:Dictionary=forecast.days[step]
		if step>0:jump(6)
		if step==1:
			jump(9)
			save_load()
		jump(18)
		check(t.points==expected.points,"day "+str(step)+" precise seed and fuel budget")
		check(t.farm.count()==expected.home,"exact harvest")
		check(t.farm.ready_count()==expected.ready,"exact ready")
		check(t.ledger.missed==expected.ledger.missed,"exact missed")
		check(t.ledger.seeds==expected.ledger.seeds and t.ledger.harvest==expected.ledger.harvest,"cumulative harvest")
		for shift in 2:
			var daily:Dictionary=t.office.records[1-shift]
			var target:Dictionary=expected.duties[shift]
			check(daily.cost==target.cost and daily.harvest==target.harvest and daily.sow==target.sow and daily.water==target.water,"both shift reports")
			check(daily.orders.size()==target.orders.size(),"same crew count")
			check(daily.held==target.held,"same reason for unassigned work")
			var used:={}
			var tractor:=0
			for i in daily.orders.size():
				var job:Dictionary=daily.orders[i]
				if i>=target.orders.size():break
				var plan:Dictionary=target.orders[i]
				check(job.who==plan.who and job.job==plan.job and job.group==plan.group and job.count==plan.count,"same assigned work")
				check(job.outlook==plan.outlook,"pressure and mood projections in handoff "+str([step,shift,job.who,job.outlook,plan.outlook]))
				var actual_logs:=t.staff.work_log.filter(func(l):return l.who==job.who and l.day==daily.day and l.half==daily.half)
				check(actual_logs.size()==1 and actual_logs.front().has_all(["mood","stress","energy","delta_stress"]),"actual worker state in handoff")
				check(job.who not in used and job.done and job.count>0,"productive one assignment per half-day")
				used[job.who]=true
				if job.job in S.MACHINES:
					tractor+=1
					check(job.who==DRIVER,"individual license")
			check(tractor<=1,"one actuator")
			actual+=int(daily.harvest)
			bought+=int(daily.sow)
		check(t.staff.workers_in(t.day).size()<=12,"leave two seats free")
		for who in t.staff.roster:
			var status:=S.state_of(t.resident(who))
			var person:Dictionary=expected.people[who]
			check(status==Vector3i(person.energy,person.mood,person.stress),"person "+who)
		jump(22)
		check(t.joy==expected.after_supper and t.ledger.get("missed_meals",[])==expected.hungry,"evening follows forecast")
	print("CHECK four days harvest ",actual," beds, sow ",bought," beds at ",t.points," joy ",t.joy)
	check(actual>=200 and bought>=120 and t.staff.strike.is_empty(),"meaningful throughput without strikes")
	# Day seven expires, leaving all actual shift records on file.
	for d in 4:jump(6)
	check(not t.office.running(t) and t.office.records.size()==14,"seven days then pause")
	save_load()
	check(t.office.settings.days==7 and t.office.records.size()==14,"bounded persistent history")
	check(t.staff.workers_in(t.day).is_empty(),"never queue beyond the term")

func restrictions():
	prepare()
	fill("n0","",false,false)
	for id in t.farm.members("n0"):
		t.farm.plots[id].fertility=0
		t.farm.plots[id].last="grain"
	check(Office.rotation(t,"n0",Office.fields(t,"n0"),0)=="bean","legume after depletion")
	check(Office.rotation(t,"n0",Office.fields(t,"n0"),t.points)=="wheat","no seed money")
	jump(12.5)
	var data:Dictionary=book("n0","rotate")
	good(t.office.sign_on(t,data))
	jump(16)
	check(t.office.records[0].orders.is_empty(),"late sow needs wet ground")
	jump(18)
	jump(6)
	good(t.remove("shed"))
	jump(10)
	check(t.vehicle_order().is_empty(),"stored shed disables machines")
	var farmed:=0
	for task:Dictionary in t.staff.orders.values():
		if task.get("delegated",false):
			check(task.crop=="bean","smart rotation")
			farmed+=task.plots.size()
	check(farmed>=8,"hand sow still possible")
	jump(12)
	t.staff.strike={"day":t.day,"people":[FIRST,DRIVER],"agreed":false,"fed":false,"at":t.total_time(),"concerns":[]}
	jump(14.5)
	check(t.office.records[0].orders.is_empty(),"stand down during dispute")

func depot_savings():
	for state in 3:
		prepare(11)
		fill("n0","wheat",true,true)
		if state:
			for id in ["glasshouse","mill","hall","engine_yard"]:build_now(id)
		if state==2:t.districts.rolls.engine_yard={"day":t.day,"who":DRIVER,"count":1,"last":DRIVER,"latest":t.day}
		var expected:int=[24,16,12][state]
		var data:Dictionary=book("n0","gather")
		data.crew=[DRIVER]
		data.min_cash=t.points-expected
		var plan:=Outlook.plan(t,t.day,t.day,{},data)
		good(plan)
		good(t.office.sign_on(t,data))
		jump(10)
		var driver:=t.staff.active_job(DRIVER)
		check(driver.get("job")=="reap" and driver.get("fee")==expected,"depot fee "+str(state))
		check(t.points==data.min_cash,"pay exact protected amount")
		save_load()
		jump(12)
		check(t.office.records[0].cost==expected and t.points==data.min_cash,"receipt survives reload")
		check(plan.days[0].points==t.points,"forecast applies discount")

func schedule_tomorrow():
	prepare()
	jump(15)
	var start_day:=t.day
	var cfg:Dictionary=book("n0","gather")
	cfg.days=1
	good(t.office.sign_on(t,cfg))
	check(not t.office.running(t) and t.office.status(t)=="queued" and t.office.from_day==start_day+1,"visible before start")
	save_load()
	check(t.office.status(t)=="queued" and t.office.period(t).contains("起"),"queue survives evening reload")
	good(t.office.suspend(t))
	check(t.office.status(t)=="off" and t.office.settings==cfg,"cancel without erasing the previous draft")
	save_load()
	jump(10)
	check(not t.office.running(t) and t.office.records.is_empty(),"no phantom shift")
	good(t.office.sign_on(t,cfg))
	check(t.office.status(t)=="active","enabled before afternoon")
	jump(18)
	check(t.office.status(t)=="off","completed at last bell, not midnight")

func run():
	SLOT="user://qa_north_office.json"
	schedule_tomorrow()
	depot_savings()
	license_and_budget()
	priorities()
	full_harvest()
	restrictions()
	for path in [SLOT,SLOT+".previous",SLOT+".writing"]:
		if FileAccess.file_exists(path):DirAccess.remove_absolute(path)
	if is_instance_valid(sim):sim.free()
	print("PASS" if not errors else "FAIL"," farm office ",tests-errors,"/",tests)
	quit(1 if errors else 0)
