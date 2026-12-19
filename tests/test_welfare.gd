extends "res://tests/test_campaign.gd"

const Staff=preload("res://scripts/settlement/School.gd")
const Care=preload("res://scripts/settlement/Welfare.gd")
const PAIR:=["arisu_maid","hina_dress"]
func state(id:String) -> Vector3i:
	return Staff.state_of(t.resident(id))

func pressure_curve(keep:bool):
	start()
	t.flags.offered=1
	t.points=30
	build_now("kitchen")
	t.farm.deposit("wheat",12)
	t.staff.auto_feed=true
	for d in range(1,4):
		for i in 2:
			assign(i,"stone",0)
			if d<3 or keep:assign(i,"wood",1)
		for i in [2,3]:assign(i,"hydro" if d<3 else "stone",0)
		jump(12)
		if d==3:
			check(state(PAIR[0])==Vector3i(19,45,64),"third noon")
			var forecast:=t.staff.forecast(t,PAIR[0],3,1)
			check(forecast==Vector3i(44,51,54),"predict the new-rest curve before taking action")
		jump(18)
		var expected:Vector3i=[Vector3i(28,60,50),Vector3i(11,49,65),Vector3i(44,51,54)][d-1]
		for who in PAIR:check(state(who)==expected,"d%d %s actual %s expected %s"%[d,who,state(who),expected])
		if d==2:check(t.staff.requests.size()==2,"exactly two people ask")
		if d<3:
			jump(6)
			check(t.reports.front().supper=="大家吃饱了" and t.farm.quantity("wheat")==12-2*d,"automatic meal actually cooked at 22:00")
	# 0.22 night recovery: the same workload now bottoms out in a forced
	# rest before reaching the old pressure-strike threshold. Its forecast
	# must match that new, health-aware outcome; the original strike
	# negotiation and observation assertions are restored in strike_cycle below.
	check(t.staff.strike.is_empty() and t.staff.requests.is_empty(),"new sleep recovery prevents the old day-three strike")
	check(t.city.health.debt_of(PAIR[0])==2 and str(t.city.health.report(PAIR[0]).get("quality",""))=="light","the curve records its real sleep debt")

## Restored coverage from the original welfare script. Under 0.22 sleep the
## old hall-camp workload forced rest before the strike edge (see pressure_curve),
## so this fixture gives the same two students ordinary normal sleep via two
## real cottages, then drives real shifts until the collective threshold.
func strike_cycle():
	start()
	unlock()
	build_block_now("cottage")
	build_block_now("cottage")
	t.flags.offered=1
	t.farm.deposit("wheat",20)
	t.staff.auto_feed=true
	for d in range(1,4):
		for i in 2:
			assign(i,"stone",0)
			assign(i,"wood",1)
		for i in [2,3]:assign(i,"hydro" if d<3 else "stone",0)
		jump(12)
		jump(18)
		jump(6)
	# Day 4 starts with ordinary watering, then the afternoon heavy shift
	# pushes stress to 81 (>=80) while all four worked recently.
	for i in 2:
		assign(i,"water",0)
		assign(i,"wood",1)
	for i in [2,3]:assign(i,"stone",0)
	jump(12)
	jump(18)
	check(t.staff.strike.active==4 and t.staff.strike.threshold==2 and t.staff.strike.people==PAIR,"two of four stop, snapshot at threshold")
	check(t.staff.strike.concerns.size()==2 and t.staff.strike.concerns.front().key=="double","two supported concerns")
	var before:=t.joy
	t.staff._collective(t)
	save_load()
	t.staff._collective(t)
	check(t.joy==before and t.staff.strike_serial==1,"no second happiness loss")
	good(t.staff.negotiate(t))
	bad(t.staff.negotiate(t),"cannot negotiate twice")
	jump(6)
	jump(12)
	check(not t.staff.strike.is_empty() and t.staff.pupils.arisu_maid.pause==1,"one real shift is not enough")
	save_load()
	jump(18)
	check(t.staff.strike.is_empty() and t.staff.settlements.size()==1,"two true breaks start observation")
	# Old hall-camp curve ended at (100,58,52); with normal 0.22 sleep and
	# the same rest days the measured state is (100,56,49), observe 2.
	check(state(PAIR[0])==Vector3i(100,56,49) and t.staff.pupils.arisu_maid.observe==2,"recovery evening matches the health-aware pressure model")
	good(t.staff.assign(t,PAIR[0],t.day+1,0,{"job":"wood"}))
	jump(6)
	jump(9)
	check(t.staff.active_job(PAIR[0]).job=="rest","observation prohibits heavy work")
	check(str(t.staff.entry(PAIR[0],t.day,0).get("blocked","")).contains("复工期间"),"blocked heavy shift carries observation evidence")
	jump(18)
	check(t.staff.pupils.arisu_maid.observe==0,"two observed shifts")
	check(t.staff.pupils.arisu_maid.diary.size()>=12,"work/sleep/meal history saved")

func limits():
	start()
	var id:String=PAIR[0]
	var r=t.resident(id)
	var p:Dictionary=t.staff.pupils[id]
	for v in [59,60,79,80]:
		r.stress=v
		r.mood=41
		p.last_work=t.total_time()
		t.staff._pressure(t,id,true)
		check(p.warn==(v>=60),"stress warning "+str(v))
		check(not p.stop,"negative sentinel never means work")
	p.last_heavy=t.total_time()
	t.staff._pressure(t,id,true)
	check(p.stop and t.staff.strike.is_empty(),"one genuine stop")
	check(Care.recent(2880,0) and not Care.recent(2880.01,0) and not Care.recent(0,-1),"exact 48 hours")
	start()
	r=t.resident(id)
	p=t.staff.pupils[id]
	p.last_double=t.total_time()
	for v in [41,40,26,25]:
		r.mood=v
		r.stress=32
		t.staff._pressure(t,id,true)
		check(p.warn==(v<=40) and p.stop==(v<=25),"mood boundary "+str(v))
	start()
	t.resident(id).energy=24
	assign(0,"stone",0)
	jump(12)
	check(t.staff.xp(id,"营造")==0 and t.staff.pupils[id].worked==0 and not t.staff.pupils[id].stop,"low energy is a rest, no XP or stop")
	start()
	t.resident(id).stress=74
	t.staff.pupils[id].last_heavy=t.total_time()
	t.tasks.milestones["3"]=1
	assign(0,"stone",0,{"repeat":true})
	jump(12)
	check(t.staff.pupils[id].worked==0,"automatic repetition does not tip into strike")

func protected_break():
	start()
	unlock()
	build_now("pier")
	var id:String=PAIR[0]
	var r=t.resident(id)
	r.stress=60
	t.staff._pressure(t,id,false)
	var initial:=t.affinity(id)
	good(t.staff.accept_rest(t,id))
	check(t.affinity(id)==initial,"promise alone does not increase affinity")
	bad(t.staff.assign(t,id,1,0,{"job":"stone"}),"cannot override acknowledged break")
	t.farm.deposit("wheat",9)
	bad(t.sea.book_route(t,t.sea.options().front(),[id],1),"journey honors break")
	save_load()
	jump(12)
	check(t.affinity(id)==initial+1 and t.staff.requests.is_empty(),"actual break has social effect")

func handoffs():
	start()
	unlock()
	build_now("shed")
	build_now("smeltery")
	good(t.make_tractor())
	t.staff.pupils.arisu_maid.cert=true
	var id:String=PAIR[0]
	assign(0,"plant",0,{"group":"n0","crop":"wheat"})
	bad(t.staff.relay(t,id,PAIR[1],1,0,true),"unlicensed replacement")
	t.staff.pupils.hina_dress.cert=true
	var before:=t.staff.orders.duplicate(true)
	good(t.staff.relay(t,id,PAIR[1],1,0))
	check(before==t.staff.orders,"relay preview is pure")
	good(t.staff.relay(t,id,PAIR[1],1,0,true))
	check(t.staff.entry(id,1,0).job=="rest" and t.staff.entry(PAIR[1],1,0).job=="plant","only the new driver is working")
	jump(12)
	check(t.flags.driver==PAIR[1] and t.staff.pupils[PAIR[1]].friends.has(id),"real driver and paired memory")
	start()
	unlock()
	t.staff.pupils.arisu_maid.xp["营造"]=18
	for i in 4:
		assign(i,"wood",0)
		assign(i,"wood",1)
	jump(18)
	var extra:=0
	for who:String in t.staff.roster:
		extra+=int(t.staff.pupils[who].study_days)
	check(extra==1 and t.staff.pupils[PAIR[0]].mentored==1,"one student per mentor per day")
	check(t.staff.pupils.ako_dress.skill_interest==2,"extra learning is not another shift")

func self_help():
	start()
	unlock()
	build_now("pier")
	t.farm.deposit("wheat",2,2)
	good(t.sea.book_route(t,t.sea.options().front(),["hoshino"],2))
	for i in 2:
		t.resident(PAIR[i]).stress=79
		assign(i,"wood",0)
	jump(12)
	check(not t.staff.strike.is_empty() and t.sea.trip.is_empty(),"unstarted trip cancelled")
	check(t.farm.grade_count("wheat",2)==2,"all prepaid food refunded at original grade")
	good(t.manual(["plot0"],"harvest"))
	for i in 3:jump(6)
	check(t.staff.strike.is_empty() and t.staff.settlements.front().automatic,"automatic relief after two days")
	start()
	unlock()
	t.farm.deposit("wheat",6)
	build_now("mill")
	jump(18)
	var person:String=PAIR[0]
	var begin:=t.joy
	var before:=state(person)
	var n:int=t.items.flour
	good(t.evening_work(person,"flour","garden"))
	check(state(person)==before and t.joy==begin,"offer is pure")
	good(t.evening_work(person,"flour","garden",true))
	check(t.items.flour==n+1 and t.minute==1140 and state(person)==before+Staff.impact("急") and t.joy==begin-2,"one volunteered batch costs an hour")
	save_load()
	bad(t.evening_work(person,"flour","garden",true),"one volunteer per week per student")
	t.resident(PAIR[1]).mood=30
	bad(t.evening_work(PAIR[1],"flour","garden",true),"volunteers may decline")
	good(t.evening_work("hoshino","flour","garden",true))
	bad(t.evening_work("ako_dress","flour","garden",true),"two maximum")
	check(t.joy==begin-4 and t.staff.workers_in(1).size()==2,"week limit and meal counts")
	start()
	unlock()
	jump(18)
	good(t.manual(["plot3"],"sow","carrot"))
	good(t.evening_work(person,"water","garden",true))
	check(t.farm.plots.plot3.prewater and not t.farm.plots.plot3.eligible,"evening prewater cannot rewrite 18:00 cutoff")

func run():
	SLOT="user://qa_welfare_slot.json"
	pressure_curve(true)
	pressure_curve(false)
	strike_cycle()
	limits()
	protected_break()
	handoffs()
	self_help()
	if is_instance_valid(sim):sim.free()
	for ext in ["",".previous",".writing"]:
		if FileAccess.file_exists(SLOT+ext):DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT+ext))
	print("PASS" if not errors else "FAIL"," welfare ",tests-errors,"/",tests)
	quit(int(errors>0))
