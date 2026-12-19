extends "res://tests/test_campaign.gd"

## H (0.22.0) focus suite. The pure cases at the top do not need a town, a
## scene or the integrated UI. The later fixtures use the real clock and feed
## the dawn batch exactly the way J will from School.wake.advance(t).
const SleepCare=preload("res://scripts/settlement/SleepCare.gd")
const CHECK_IN:="user://qa_sleep_and_illness.json"

func facts(home:String="prop1",level:int=1,comfort:int=0,raw_noise:int=0,
		sensitivity:float=1.0,warm:bool=true,winter:bool=false,bathhouse:bool=false,
		livable:bool=false,net_pollution:int=0,archetype:String="neutral",
		missed_meal:bool=false,double_heavy:bool=false) -> Dictionary:
	return {"home":home,"level":level,"comfort":comfort,"raw_noise":raw_noise,
		"sensitivity":sensitivity,"warm":warm,"winter":winter,"bathhouse":bathhouse,
		"livable":livable,"net_pollution":net_pollution,"archetype":archetype,
		"missed_meal":missed_meal,"double_heavy":double_heavy}

func has_cause(report:Dictionary,key:String) -> bool:
	for cause:Variant in report.get("causes",[]):
		if cause is Dictionary and str(cause.get("key",""))==key:return true
	return false

func build_block(kind:String,where:Dictionary={}) -> String:
	var result:=t.build(kind,where)
	good(result,"build "+kind)
	if not result.ok:return ""
	var id:=str(result.target)
	t.projects[id].remaining=0
	good(t.complete_project(id),"complete "+kind)
	check(t.active(id),"active "+kind)
	return id

func clamped_after(before:Vector3i,delta:Vector3i) -> Vector3i:
	var change:=t.staff.impact("夜")+delta
	return Vector3i(clampi(before.x+change.x,0,100),clampi(before.y+change.y,0,100),
		clampi(before.z+change.z,0,100))

func find_roll_seed(who:String,night_day:int,low:bool) -> int:
	for seed_value in range(1,20000):
		var hit:=SleepCare.roll_for(seed_value,who,night_day)<.5
		if hit==low:return seed_value
	return -1

func pure_functions():
	for row:Array in [[1,"restless"],[2,"light"],[3,"light"],[4,"normal"],[5,"normal"],[6,"sound"],[99,"sound"]]:
		check(SleepCare.quality_for(int(row[0]))==str(row[1]),"quality boundary %s"%row[0])
	check(SleepCare.total_for_quality("sound")==Vector3i(66,4,-9),"sound total")
	check(SleepCare.total_for_quality("normal")==Vector3i(55,2,-8),"normal total")
	check(SleepCare.total_for_quality("light")==Vector3i(33,1,-7),"light total")
	check(SleepCare.total_for_quality("restless")==Vector3i(14,-1,-3),"restless total")
	check(SleepCare.recovery_for_quality("sound")==Vector3i(16,2,-3),"sound delta")
	check(SleepCare.recovery_for_quality("normal")==Vector3i(5,0,-2),"normal delta")
	check(SleepCare.recovery_for_quality("light")==Vector3i(-17,-1,-1),"light delta")
	check(SleepCare.recovery_for_quality("restless")==Vector3i(-36,-3,3),"restless delta")
	check(SleepCare.recovery_for_quality("normal")+SleepCare.NIGHT_REST==Vector3i(55,2,-8),"base plus delta")
	check(SleepCare.quality_for(int(SleepCare.score_parts(facts()).score))=="normal","default house is normal")
	for level in [1,2,3]:
		var part:=SleepCare.score_parts(facts("house",level))
		check(int(part.base)==3+level,"house base level %d"%level)
	for boundary:Array in [[15,2],[14,1],[5,1],[4,0],[0,0],[-1,-2]]:
		var part:=SleepCare.score_parts(facts("house",1,int(boundary[0])))
		check(int(part.comfort_bonus)==int(boundary[1]),"comfort boundary %d"%boundary[0])
		check(int(part.score)==4+int(boundary[1]),"comfort adds once %d"%boundary[0])
	check(int(SleepCare.score_parts(facts("hall")).base)==2,"hall base")
	check(int(SleepCare.score_parts(facts("",1,15)).score)==0,"overflow ignores zone comforts")
	check(int(SleepCare.score_parts(facts("house",1,0,4)).noise_penalty)==-2,"noise uses roundi(noise*0.5)")
	check(int(SleepCare.score_parts(facts("house",1,0,0,1.0,false,true)).winter_penalty)==-2,"cold winter")
	check(int(SleepCare.score_parts(facts("house",1,0,0,1.0,true,true)).winter_penalty)==0,"warm winter")
	check(int(SleepCare.score_parts(facts("house",1,0,0,1.0,false,false)).winter_penalty)==0,"winter only")
	check(int(SleepCare.score_parts(facts("house",1,0,0,1.0,true,false,false,true)).livable_bonus)==1,"livable bonus")
	var plain:=SleepCare.score_parts(facts("hall"))
	var bath:=SleepCare.score_parts(facts("hall",1,0,0,1.0,true,false,true))
	check(int(plain.score)==2 and int(bath.score)==4,"bathhouse adds two and raises tier")
	check(SleepCare.quality_rank(str(bath.quality))>SleepCare.quality_rank(str(plain.quality)),"bathhouse tier guarantee")
	var cold_before:=SleepCare.score_parts(facts("house",1,-20,20,1.0,false,true))
	var cold_bath:=SleepCare.score_parts(facts("house",1,-20,20,1.0,false,true,true))
	check(str(cold_before.quality)=="restless" and str(cold_bath.quality)=="light","deep negative bath floor")
	check(int(cold_bath.score)==2 and int(cold_bath.bathhouse_bonus)==int(cold_bath.score)-int(cold_before.score),"one tier floor, not a loop")
	var sound_before:=SleepCare.score_parts(facts("house",1,15))
	var sound_bath:=SleepCare.score_parts(facts("house",1,15,0,1.0,true,false,true))
	check(str(sound_before.quality)=="sound" and str(sound_bath.quality)=="sound","sound capped at sound")
	check(int(sound_bath.bathhouse_bonus)==2,"sound gets only the one +2")
	var noisy:=SleepCare.score_parts(facts("house",1,20,10,1.0,true,false,false,false,8,"mixed"))
	check(has_cause(noisy,"noise") and has_cause(noisy,"pollution"),"noise and pollution appear separately")
	check(str(noisy.causes[0].key)=="noise","high noise is the first cause, not a greenery offset")
	check(int(noisy.score)==int(noisy.base)+int(noisy.comfort_bonus)+int(noisy.noise_penalty)+int(noisy.winter_penalty)+int(noisy.livable_bonus)+int(noisy.bathhouse_bonus),"score adds every part")
	check(SleepCare.debt_after(5,"sound")==0,"sound clears debt")
	check(SleepCare.debt_after(0,"normal")==0 and SleepCare.debt_after(3,"normal")==2,"normal lowers debt")
	check(SleepCare.debt_after(0,"light")==1 and SleepCare.debt_after(0,"restless")==2,"light/restless add debt")
	check(SleepCare.mood_penalty_for(1)==0 and SleepCare.mood_penalty_for(2)==-3 and SleepCare.mood_penalty_for(8)==-3,"debt mood threshold")
	check(SleepCare.recovery_day_debt(5)==3 and SleepCare.recovery_day_debt(1)==0,"recovery day lowers by two")
	check(SleepCare.threshold_for(false,false)==4 and SleepCare.threshold_for(true,false)==3 and SleepCare.threshold_for(false,true)==3,"sickness risk threshold")
	check(SleepCare.sick_days_for(false)==2 and SleepCare.sick_days_for(true)==1,"infirmary length")
	var low_seed:=find_roll_seed("arisu_maid",1,true)
	var high_seed:=find_roll_seed("arisu_maid",1,false)
	check(low_seed>0 and high_seed>0,"both deterministic roll branches exist")
	check(SleepCare.roll_for(low_seed,"arisu_maid",1)==SleepCare.roll_for(low_seed,"arisu_maid",1),"roll is repeatable")
	check(SleepCare.roll_for(low_seed,"arisu_maid",1)<.5 and SleepCare.roll_for(high_seed,"arisu_maid",1)>=.5,"roll stays in its branch")
	check(SleepCare.roll_for(low_seed,"arisu_maid",2)!=SleepCare.roll_for(low_seed,"arisu_maid",1),"roll includes the date")
	check(C.season(43)==3,"day 43 is winter")

func capture_contract_and_idempotence():
	start()
	unlock()
	var who:String=t.staff.roster[0]
	var h=t.city.health
	t.city.zones.reset_metrics()
	jump(22)
	check(t.city.zones.cache_misses==1 and t.city.zones.cache_hits==0,"one zone snapshot per zone per night")
	var report:=h.report(who)
	check(int(report.get("night",0))==1,"captured night")
	check(str(report.get("home",""))==str(t.city.plan(t).address.get(who,"")),"true address captured")
	check(str(report.get("zone",""))==B.HOME,"zone captured")
	check(is_equal_approx(float(report.get("sensitivity",0.0)),1.0),"0.22 sensitivity is 1.0")
	check(int(report.get("score",-999))==2 and str(report.get("quality",""))=="light","hall after kitchen/well is score 2")
	check(int(report.get("base",0))+int(report.get("comfort_bonus",0))+int(report.get("noise_penalty",0))+int(report.get("winter_penalty",0))+int(report.get("livable_bonus",0))+int(report.get("bathhouse_bonus",0))==int(report.score),"captured parts sum to score")
	check(str(report.get("causes",[])[0].get("key",""))=="hall","first cause is the hall")
	check(report.get("settled",true)==false and report.get("sick",true)==false,"new capture is unsettled and well")
	check(t.city.last.has("rest") and t.city.last.has("guests") and int(t.city.last.guests)==0,"legacy last keys remain")
	var before:=h.report(who)
	var before_hits:=t.city.zones.cache_hits
	var again:=h.capture(t,t.city.plan(t),t.city.visits)
	check(int(again.captured)==0 and int(again.skipped)==t.staff.roster.size(),"same night capture is a per-person no-op")
	check(h.report(who)==before and t.city.zones.cache_hits==before_hits,"repeat capture neither rewrites nor rereads")
	check(Town.valid(t.save()),"0.21 guard accepts the extra city.health dictionary")
	var saved_report:=h.report(who)
	save_load()
	h=t.city.health
	check(h.report(who)==saved_report,"health report survives JSON save/load")
	check(Town.valid(t.save()),"loaded health save is still valid")
	check(int(h.capture(t,t.city.plan(t),t.city.visits).captured)==0,"capture guard survives load")
	var old:=t.save()
	old.city.erase("health")
	check(not Town.valid(old),"missing health in a V4 save is corruption")
	old.version=3
	old.staff.erase("wake_day")
	check(Town.valid(old),"old save without health remains valid")
	t.restore(sim,old)
	h=t.city.health
	check(h.report(who).is_empty() and not h.is_sick(who) and h.debt_of(who)==0,"old save defaults to no record, debt zero, not sick")
	check(t.city.last.has("guests") and t.city.last.has("rest"),"old last compatibility fields survive")

func two_restless_nights():
	start()
	unlock()
	var who:String="shiroko_riding"
	good(t.invite(who),"invite fifth student")
	var h=t.city.health
	check(t.city.plan(t).overflow.has(who),"fifth student is truly without a bed")
	jump(22)
	var r0:=h.report(who)
	check(str(r0.get("quality",""))=="restless" and int(r0.get("score",99))==0,"overflow base is 0/restless")
	check(str(r0.get("home","x"))=="" and int(r0.get("base",99))==0,"overflow has no home base")
	check(has_cause(r0,"overflow"),"overflow is explained")
	var d0:=h.recovery_delta(t,who,1)
	check(d0==Vector3i(-36,-3,3),"unsettled real recovery delta is read-only")
	var report_before:=h.report(who)
	check(h.recovery_delta(t,who,1)==d0 and h.report(who)==report_before and h.debt_of(who)==0,"recovery is repeatable and pure")
	jump(359.0/60.0)
	var pre_wake:=t.staff.state_of(t.resident(who))
	var newly:=h.advance(t)
	check(newly.is_empty(),"first restless night does not immediately cause sickness")
	check(h.debt_of(who)==2 and not h.is_sick(who),"two debt after first restless night")
	var r1:=h.report(who)
	check(r1.settled and int(r1.debt)==2 and int(r1.mood_penalty)==-3 and not r1.new_sick,"first report settles debt and adds mood cause")
	check(has_cause(r1,"debt"),"debt mood penalty has its own displayed cause")
	var d1:=h.recovery_delta(t,who,1)
	check(d1==Vector3i(-36,-6,3),"mood -3 is in the vector exactly once")
	check(h.advance(t).is_empty() and h.debt_of(who)==2 and h.report(who)==r1,"same-day advance is idempotent")
	check(t.staff.state_of(t.resident(who))==pre_wake,"advance alone does not move resident attributes")
	jump(6)
	check(t.staff.state_of(t.resident(who))==clamped_after(pre_wake,d1),"wake applies the delta once")
	jump(22)
	var r2:=h.report(who)
	check(int(r2.get("night",0))==2 and str(r2.get("quality",""))=="restless","second restless night")
	check(int(r2.get("debt",99))==2 and not bool(r2.get("settled",true)),"second report starts from debt 2")
	jump(359.0/60.0)
	var second:=h.advance(t)
	check(second==[who],"second restless night crosses the default sick threshold")
	check(h.debt_of(who)==4 and h.sick_days(who)==2 and h.is_sick(who),"normal sick leave is two days after first-day protection")
	var r3:=h.report(who)
	check(r3.new_sick and int(r3.sick_days)==2 and int(r3.debt)==4,"new sick report has not dropped day one")
	check(int(r3.mood_penalty)==-3 and has_cause(r3,"debt"),"sick morning still shows the single mood penalty")

func four_light_nights():
	start()
	unlock()
	var h=t.city.health
	var who:String=t.staff.roster[0]
	for n in range(1,5):
		jump(22)
		var report:=h.report(who)
		check(str(report.get("quality",""))=="light" and int(report.get("score",0))==2,"light night %d is score 2"%n)
		check(report.get("missed_meal",true)==false,"light night has a served meal")
		jump(359.0/60.0)
		var newly:=h.advance(t)
		if n<4:
			check(newly.is_empty(),"light night %d is below threshold"%n)
			check(h.debt_of(who)==n and not h.is_sick(who),"light night debt %d"%n)
			if n>=2:check(int(h.report(who).get("mood_penalty",0))==-3,"debt %d adds the morning cause"%n)
		else:
			check(newly==t.staff.roster,"fourth light night sends all four to sick leave")
			check(h.debt_of(who)==4 and h.sick_days(who)==2,"four light nights reach debt 4 and two sick days")
			check(h.report(who).new_sick and not h.report(who).returned,"new sick day is protected")
		if n<4:jump(6)

func heavy_load_lowers_threshold():
	start()
	unlock()
	var who:String="shiroko_riding"
	good(t.invite(who),"invite heavy worker")
	t.farm.deposit("wheat",20)
	t.staff.auto_feed=true
	var person=t.resident(who)
	person.energy=100
	person.mood=80
	person.stress=10
	var h=t.city.health
	h.states[who]={"debt":1,"sick_days":0}
	h.revision+=1
	good(t.staff.assign(t,who,t.day,0,{"job":"stone"}),"heavy morning")
	good(t.staff.assign(t,who,t.day,1,{"job":"wood"}),"heavy afternoon")
	jump(22)
	var report:=h.report(who)
	check(report.double_heavy and not report.missed_meal,"two real heavy shifts and a real meal")
	check(int(report.get("sick_threshold",0))==3,"heavy load lowers sickness threshold to 3")
	check(str(report.get("quality",""))=="restless","heavy day's overflow score remains unchanged")
	jump(359.0/60.0)
	var newly:=h.advance(t)
	check(newly==[who],"debt 3 triggers only because of the heavy-load threshold")
	check(h.debt_of(who)==3 and h.sick_days(who)==2,"heavy load early sickness is real")

func infirmary_seed_branches():
	var who:String="arisu_maid"
	var low_seed:=find_roll_seed(who,1,true)
	var high_seed:=find_roll_seed(who,1,false)
	check(low_seed>0 and high_seed>0,"both infirmary rolls found")
	for row:Array in [[low_seed,true,1],[high_seed,false,0]]:
		start()
		unlock()
		var h=t.city.health
		h.service_probe=func(zone,kind):return zone==B.HOME and kind=="infirmary"
		check(h.service_available(t,B.HOME,"infirmary") and not h.service_available(t,B.NORTH,"infirmary"),"same-district service probe only")
		h.states[who]={"debt":3,"sick_days":0}
		h.revision+=1
		t.sea.world_seed=int(row[0])
		jump(22)
		var report:=h.report(who)
		check(report.infirmary and int(report.sick_threshold)==4,"infirmary is frozen at night")
		check(str(report.quality)=="light" and int(report.debt)==3,"pre-settlement debt is three")
		jump(359.0/60.0)
		var newly:=h.advance(t)
		check(bool(row[1])==(newly==[who]),"infirmary roll branch %s"%row[0])
		check(h.sick_days(who)==int(row[2]),"infirmary branch sick days %s"%row[2])
		check(h.debt_of(who)==4,"threshold reached regardless of the roll")
		var after:=h.report(who)
		check(is_equal_approx(float(after.get("sick_roll",-1.0)),SleepCare.roll_for(int(row[0]),who,1)),"stored roll is deterministic")
		check(bool(after.new_sick)==bool(row[1]),"only one branch enters sick leave")
		check(after.settled and not after.recovering,"first sick morning is not day two")

func bathhouse_actual_attendance():
	start()
	unlock()
	var h=t.city.health
	var attended:String=t.staff.roster[0]
	var seated_only:String=t.staff.roster[1]
	var planned_only:String=t.staff.roster[2]
	var plan:=t.city.plan(t).duplicate(true)
	plan.destinations[attended]="bath_site"
	plan.destinations[seated_only]="bath_site"
	plan.destinations[planned_only]="bath_site"
	plan.venues["bath_site"]={"kind":"bathhouse","capacity":2,"people":[attended,seated_only,planned_only]}
	var visits:Dictionary={
		attended:{"kind":"bathhouse","attend":true,"site":"bath_site","capacity":2},
		seated_only:{"kind":"bathhouse","attend":false,"site":"bath_site","capacity":2}}
	h.capture(t,plan,visits)
	var hit:=h.report(attended)
	var miss:=h.report(seated_only)
	var absent:=h.report(planned_only)
	check(hit.bathhouse and int(hit.bathhouse_bonus)>=2 and int(hit.score)==4,"only attend true gets the bathhouse bonus")
	check(not miss.bathhouse and int(miss.bathhouse_bonus)==0 and int(miss.score)==2,"a reserved seat without attend false adds nothing")
	check(not absent.bathhouse and int(absent.bathhouse_bonus)==0,"a planned destination without a visit is not attendance")
	check(SleepCare.quality_rank(str(hit.quality))>SleepCare.quality_rank(str(miss.quality)),"bathhouse raises at least one tier")
	var again:=h.capture(t,plan,{seated_only:{"kind":"bathhouse","attend":true}})
	check(int(again.captured)==0 and not h.report(seated_only).bathhouse,"same-night attendance cannot be rewritten")
	check(int(hit.score)==int(hit.base)+int(hit.comfort_bonus)+int(hit.noise_penalty)+int(hit.winter_penalty)+int(hit.livable_bonus)+int(hit.bathhouse_bonus),"bathhouse bonus is in the additive parts")

func sea_and_winter():
	start()
	unlock()
	var h=t.city.health
	var who:String=t.staff.roster[0]
	t.sea.trip={"at_sea":true,"crew":[who],"delivery":false}
	var plan:=t.city.plan(t)
	var result:=h.capture(t,plan,{})
	check(h.report(who).is_empty(),"a student at sea gets no shore sleep record")
	check(h.recovery_delta(t,who,t.day)==Vector3i.ZERO and h.preview(t,who,t.day).is_empty(),"a student at sea gets no housing recovery or forecast")
	check(not h.is_sick(who),"sea travel cannot create shore sickness")
	check(int(result.captured)==t.staff.roster.size()-1,"other students are still captured")
	start()
	unlock()
	var spot:=B.make("apartments",B.NORTH,Vector2i(31,103))
	var home:=build_block("apartments",spot)
	check(home!="","north home built for winter")
	h=t.city.health
	t.day=43
	var winter_plan:=t.city.plan(t)
	check(str(winter_plan.address.get(t.staff.roster[0],""))==home,"winter resident lives north")
	h.capture(t,winter_plan,t.city.visits)
	var report:=h.report(t.staff.roster[0])
	check(str(report.get("zone",""))==B.NORTH and bool(report.get("winter",false)),"winter is recorded")
	check(not bool(report.get("warm",true)) and int(report.get("winter_penalty",0))==-2,"unwarmed winter night loses two")
	check(has_cause(report,"cold"),"winter cold is explained")
	check(str(report.get("quality",""))=="light" and int(report.get("score",0))==2,"winter turns a normal level-one home into light sleep")
	check(int(report.get("base",0))==4 and int(report.get("sensitivity",0.0))==1,"level-one formal base stays 4")

func recovery_days():
	start()
	unlock()
	var h=t.city.health
	var who:String=t.staff.roster[0]
	h.states[who]={"debt":6,"sick_days":2}
	h.revision+=1
	jump(22)
	var first_report:=h.report(who)
	check(bool(first_report.sick) and int(first_report.sick_days)==2,"fixture starts on sick day one")
	jump(359.0/60.0)
	var first_new:=h.advance(t)
	check(first_new.is_empty(),"a recovery morning cannot re-enter sickness")
	check(h.debt_of(who)==4 and h.sick_days(who)==1 and h.is_sick(who),"day two decrements sick days and debt by two without quality debt")
	var after_first:=h.report(who)
	check(after_first.recovering and not after_first.returned and not after_first.new_sick,"first decrement is recovery, not a new sickness")
	check(int(after_first.debt)==4 and int(after_first.sick_days)==1,"report echoes recovery ledger")
	check(after_first.debt_before==6 and after_first.debt_after==4,"recovery debt is six to four, not six plus one")
	check(int(after_first.mood_penalty)==-3 and has_cause(after_first,"debt"),"remaining debt four keeps the separate mood cause")
	check(h.recovery_delta(t,who,1)==Vector3i(-17,-4,-1),"recovery day keeps the quality vector and only one mood penalty")
	jump(6)
	jump(22)
	check(int(h.report(who).get("night",0))==2 and h.is_sick(who),"second sick night is captured while still on leave")
	jump(359.0/60.0)
	var second_new:=h.advance(t)
	check(second_new.is_empty(),"sick day two does not re-roll sickness")
	check(h.debt_of(who)==2 and h.sick_days(who)==0 and not h.is_sick(who),"two recovery mornings guarantee return")
	var after_second:=h.report(who)
	check(after_second.returned and not after_second.new_sick and not after_second.sick,"return flag is shown without a new sick event")
	check(int(after_second.debt)==2 and int(after_second.sick_days)==0,"return report has debt two and zero sick days")

func sickness_excludes_leisure_and_keeps_coverage():
	start()
	unlock()
	var venue:=build_block("bookshop")
	check(venue!="","reachable bookshop built")
	var plan:=t.city.plan(t)
	check(int(plan.covered)==t.staff.roster.size(),"bookshop covers all four from the camp")
	var h=t.city.health
	var who:String=t.staff.roster[0]
	var healthy:String=t.staff.roster[1]
	h.states[who]={"debt":0,"sick_days":2}
	h.revision+=1
	check(h.is_sick(who) and not t.city.can_visit(t,who),"sick student cannot visit at 20:00")
	var before:=t.staff.state_of(t.resident(who))
	var healthy_before:=t.staff.state_of(t.resident(healthy))
	t.city.evening(t)
	check(t.city.visits.has(who) and t.city.visits[who].attend==false,"sick student is recorded as absent, not as a planned seat")
	check(t.city.visits.has(healthy) and t.city.visits[healthy].attend==true,"healthy student still actually attends")
	check(str(t.city.visits[who].kind)=="bookshop" and str(t.city.visits[who].site)==venue,"visit records the real venue and kind")
	check(int(t.city.visits[who].capacity)==4,"visit records the venue's available seat capacity")
	check(t.staff.state_of(t.resident(who))==before,"sick student receives no leisure mood or stress change")
	check(t.staff.state_of(t.resident(healthy))!=healthy_before,"healthy student receives the actual leisure effect")
	check(int(t.city.plan(t).covered)==t.staff.roster.size(),"camp-wide coverage is still counted separately from actual attendance")
	check(t.city.last.is_empty(),"20:00 is still not the 22:00 night record")
	var visit_state:=t.city.save()
	save_load()
	check(t.city.save()==visit_state,"capacity/site visit fields survive JSON save/load without int-to-float drift")

func prediction_freeze_and_reload():
	start()
	unlock()
	var home:=build_block("apartments")
	if home=="":return
	var who:String=t.staff.roster[0]
	var h=t.city.health
	var forecast:=h.preview(t,who,t.day)
	check(forecast.predicted and int(forecast.get("night",0))==1,"preview is explicitly marked predicted")
	check(forecast.assumptions.has("meal_assumed_served") and forecast.assumptions.has("known_forecast"),"preview marks meal and forecast assumptions")
	check(str(forecast.get("weather",""))==t.forecast(t.day),"preview uses the known forecast")
	var pre:=t.save()
	var d1:=h.recovery_delta(t,who,t.day)
	var d2:=h.recovery_delta(t,who,t.day)
	check(d1==d2 and d1==Vector3i(5,0,-2),"repeated future recovery is stable and predicts normal rest")
	check(t.save()==pre,"preview and repeated recovery do not touch the real save")
	check(h.report(who).is_empty(),"prediction creates no real night report")
	check(h.preview(t,who,t.day,{"missed_meal":true}).assumptions.has("meal_assumed_missed"),"meal assumption can be changed without mutation")
	jump(22)
	var actual:=h.report(who)
	check(int(actual.score)==int(forecast.score) and str(actual.quality)==str(forecast.quality),"current layout forecast matches actual night")
	check(int(actual.get("night",0))==1 and str(actual.get("home",""))==home and str(actual.get("zone",""))==B.HOME,"real night records address and zone")
	check(int(actual.level)==1 and is_equal_approx(float(actual.sensitivity),1.0),"real night records level and default sensitivity")
	check(not bool(actual.settled),"22:00 record is not settled yet")
	var expected_delta:=h.recovery_delta(t,who,1)
	check(expected_delta==Vector3i(5,0,-2),"normal actual delta is total 55 minus base 50")
	var saved_report:=h.report(who)
	save_load()
	h=t.city.health
	check(h.report(who)==saved_report,"night report round-trips with no score drift")
	check(h.recovery_delta(t,who,1)==expected_delta,"restored report keeps the same recovery delta")
	good(t.remove(home),"store the home after 22:00")
	check(str(t.city.plan(t).address.get(who,""))!=home,"current address actually changed after the snapshot")
	check(h.report(who)==saved_report,"after 22:00 removal cannot rewrite the night's score")
	check(h.recovery_delta(t,who,1)==expected_delta,"frozen recovery does not follow the new address")
	var skip:=h.capture(t,t.city.plan(t),t.city.visits)
	check(int(skip.captured)==0 and h.report(who)==saved_report,"late capture cannot replace the frozen night")
	jump(359.0/60.0)
	check(h.advance(t).is_empty(),"normal frozen night settles without sickness")
	var settled:=h.report(who)
	check(settled.night==1 and int(settled.score)==int(actual.score) and int(settled.debt)==0 and settled.settled,"settlement keeps the 22:00 home and score")
	check(h.recovery_delta(t,who,1)==expected_delta and t.city.recovery(t,who,1)==expected_delta,"settled recovery uses the frozen report")
	var before_next:=t.save()
	var next_forecast:=h.preview(t,who,t.day)
	check(next_forecast.predicted and h.recovery_delta(t,who,t.day)!=Vector3i.ZERO,"next night is still a pure forecast")
	check(t.save()==before_next,"forecast after settlement does not mutate the real save")
	check(not h.report(who).is_empty() and int(h.report(who).night)==1,"forecast did not replace the real report")

func legacy_compatibility():
	start()
	unlock()
	var home:=build_block("apartments")
	if home=="":return
	var who:String=t.staff.roster[0]
	jump(22)
	var normal:=t.city.health
	var current_report:=normal.report(who)
	check(not current_report.is_empty(),"new health snapshot exists before deleting it")
	var old:=t.save()
	old.city.erase("health")
	check(not Town.valid(old),"missing health in a V4 save is corruption")
	old.version=3
	old.staff.erase("wake_day")
	check(Town.valid(old),"pre-health city payload remains valid")
	t.restore(sim,old)
	var h=t.city.health
	check(h.report(who).is_empty() and not h.is_sick(who),"empty health restores to no records")
	check(t.city.last.get("day",-1)==1 and t.city.last.has("guests") and t.city.last.has("rest"),"legacy last stays available")
	check(t.city.recovery(t,who,1)==Vector3i(5,0,-2),"old save keeps old HOME_REST recovery path")
	check(t.city.last.get("guests",-1)==old.city.last.guests,"legacy guest count is unchanged")
	jump(359.0/60.0)
	check(h.advance(t).is_empty(),"an old save without a night report does not create sickness")
	check(t.city.recovery(t,who,1)==Vector3i(5,0,-2),"old save still uses the legacy delta after J's first advance")
	good(t.invite("shiroko_riding"),"a newcomer can join before the first health morning")
	check(h.report("shiroko_riding").is_empty() and not h.is_sick("shiroko_riding"),"a newcomer has no fabricated night record")
	check(t.city.recovery(t,"shiroko_riding",1)==Vector3i.ZERO,"a newcomer without a previous-night record gets the original zero recovery")

func dawn_guard_and_reload():
	start()
	unlock()
	var h=t.city.health
	var who:String=t.staff.roster[0]
	h.states[who]={"debt":3,"sick_days":0}
	h.revision+=1
	jump(22)
	check(str(h.report(who).get("quality",""))=="light","pre-dawn fixture is light")
	jump(359.0/60.0)
	check(sim.save_to_file(CHECK_IN),"05:59 save written")
	var first:=h.advance(t)
	check(first==[who],"05:59 advance makes the first sick entry")
	var after_first:=h.report(who)
	check(h.sick_days(who)==2 and h.debt_of(who)==4,"first sick day is protected at two days")
	var save_after_advance:=t.save()
	check(h.advance(t).is_empty() and t.save()==save_after_advance,"same-morning second advance does nothing")
	jump(6)
	var after_wake:=t.save()
	var state_after_wake:=t.staff.state_of(t.resident(who))
	check(t.city.health.report(who)==after_first,"wake did not rewrite the settled report")
	check(sim.load_from_file(CHECK_IN),"05:59 save re-loads at the cross-day guard")
	t=sim.township
	h=t.city.health
	check(not h.morning_settled(2) and not h.is_sick(who) and h.debt_of(who)==3,"reload puts back the un-settled 05:59 state")
	var replay:=h.advance(t)
	check(replay==[who],"reloaded pre-dawn advance deterministically returns the same sick list")
	check(h.report(who)==after_first and h.debt_of(who)==4 and h.sick_days(who)==2,"replay produces the same settled report")
	check(h.advance(t).is_empty(),"replay's second batch call is a no-op")
	jump(6)
	check(t.staff.state_of(t.resident(who))==state_after_wake,"reload replay reaches identical resident state")
	check(h.save()==after_wake.city.health,"reload replay reaches identical health ledger")
	check(sim.save_to_file(CHECK_IN),"06:00 save written")
	check(sim.load_from_file(CHECK_IN),"06:00 save reloads")
	t=sim.township
	h=t.city.health
	var settled_save:=t.save()
	check(h.advance(t).is_empty(),"a 06:00 reload cannot run the batch again")
	check(t.save()==settled_save,"06:00 reload plus advance leaves the save unchanged")
	var delta1:=h.recovery_delta(t,who,1)
	var delta2:=h.recovery_delta(t,who,1)
	check(delta1==delta2 and delta1!=Vector3i.ZERO,"repeated recovery remains read-only after reload")
	check(t.save()==settled_save,"reading recovery does not add attributes or save changes")
	var dump:=h.save()
	check(dump.has("latest") and dump.has("captured") and dump.has("states") and dump.has("morning_day"),"health sub-dictionary exposes its four persisted parts")
	for raw_value:Variant in dump.latest.values():
		check(raw_value is Dictionary and raw_value.has("causes") and raw_value.has("quality"),"health report is JSON-compatible data")

func run():
	SLOT=CHECK_IN
	pure_functions()
	capture_contract_and_idempotence()
	two_restless_nights()
	four_light_nights()
	heavy_load_lowers_threshold()
	infirmary_seed_branches()
	bathhouse_actual_attendance()
	sea_and_winter()
	recovery_days()
	sickness_excludes_leisure_and_keeps_coverage()
	prediction_freeze_and_reload()
	legacy_compatibility()
	dawn_guard_and_reload()
	if is_instance_valid(sim):sim.free()
	for path in [CHECK_IN,CHECK_IN+".previous",CHECK_IN+".writing"]:
		if FileAccess.file_exists(path):DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("PASS" if not errors else "FAIL"," sleep_and_illness ",tests-errors,"/",tests)
	quit(int(errors>0))
