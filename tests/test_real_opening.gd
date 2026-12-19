extends "res://tests/test_first_year.gd"

## Real new-game opening under the 0.22 health rules. No boosts, free stock,
## injected pressure or housing levels: only the normal initial camp, the
## intro skip, player commands and ordinary waiting through two sick mornings.
## A second control week builds two real cottages on days 2 and 3 with normal
## gathered resources, cooks every day and farms continuously, recording the
## daily available roster, housing, crops and settled night rest.
const Outlook=preload("res://scripts/settlement/Outlook.gd")
const REAL_SLOT:="user://qa_real_opening.json"
const WEEK_SLOT:="user://qa_housed_week.json"
const STEP_SLOT:="user://qa_first_week_step.json"
var rows:Array=[]
var week_rows:Array=[]
var day4_forecast:Array=[]

func _initialize():
	run.call_deferred()

func daily_record(day:int) -> Dictionary:
	var bad:Array=[]
	var debts:Array=[]
	var working:Array=[]
	for id:String in t.staff.roster:
		debts.append(t.city.health.debt_of(id))
		working.append(t.staff.pupils[id].worked)
		if t.city.health.is_sick(id):bad.append(id)
	var row:={"day":day,"debt":debts,"sick":bad,"worked":working,"points":t.points,
		"joy":t.joy,"score":t.score,"pots":t.pots,"wheat":t.farm.quantity("wheat"),
		"wood":t.items.wood,"stone":t.items.stone,"meal":t.ledger.get("missed_meals",[]).is_empty()}
	rows.append(row)
	print("REAL_OPENING d",day," debt ",debts," sick ",bad," worked ",working,
		" points ",t.points," joy ",t.joy," pots ",t.pots," wheat ",t.farm.quantity("wheat"),
		" wood ",t.items.wood," stone ",t.items.stone)
	return row

func home_snapshot() -> Dictionary:
	var p:Dictionary=t.city.plan(t)
	var homes:Dictionary={}
	for hid:String in p.homes:
		homes[hid]={"kind":str(t.layout.pieces.get(hid,{}).get("kind","camp")),
			"people":p.homes[hid].people.duplicate()}
	var cottages:=0
	for pid:String in t.layout.pieces:
		if str(t.layout.pieces[pid].kind)=="cottage" and t.active(pid):cottages+=1
	return {"housed":p.housed,"total":p.total,"beds":p.beds,"camp":p.camp,
		"active_cottages":cottages,"homes":homes}

func crop_snapshot() -> Dictionary:
	var groups:Dictionary={}
	var planted:=0
	var ready:=0
	var wet:=0
	for id:String in t.farm.plots:
		var p:Dictionary=t.farm.plots[id]
		if p.locked:continue
		if p.crop!="":
			planted+=1
			if not groups.has(p.group):groups[p.group]={}
			groups[p.group][p.crop]=int(groups[p.group].get(p.crop,0))+1
			if p.wet:wet+=1
		if p.ready:ready+=1
	return {"planted":planted,"ready":ready,"wet":wet,"groups":groups,
		"stored":{"wheat":t.farm.quantity("wheat"),"carrot":t.farm.quantity("carrot"),"bean":t.farm.quantity("bean")}}

func worked_snapshot() -> Array:
	var out:Array=[]
	for id:String in t.staff.roster:out.append(int(t.staff.pupils[id].worked))
	return out

func housed_record(day_index:int,available:Array) -> Dictionary:
	var sick:Array=[]
	for id:String in t.staff.roster:
		if t.city.health.is_sick(id):sick.append(id)
	var construct_shifts:=0
	for line:Dictionary in t.staff.work_log:
		if int(line.get("day",0))==day_index and str(line.get("job",""))=="construct":construct_shifts+=1
	return {"day":day_index,"available":available.size(),"healthy":t.staff.roster.size()-sick.size(),
		"limit":t.staff_limit(),"sick":sick,"homes":home_snapshot(),"crops":crop_snapshot(),
		"pots":t.pots,"due":t.required_meals(),"harvest":int(t.ledger.harvest),
		"worked":worked_snapshot(),"construct_shifts":construct_shifts,
		"points":t.points,"wood":t.items.wood,"stone":t.items.stone,"joy":t.joy}

func housed_finish_night(day_index:int,row:Dictionary) -> void:
	var rest:Dictionary={}
	var debts:Array=[]
	var sick:Array=[]
	for id:String in t.staff.roster:
		var rep:Dictionary=t.city.health.report(id)
		rest[id]={"quality":str(rep.get("quality","")),"debt":t.city.health.debt_of(id)}
		debts.append(t.city.health.debt_of(id))
		if t.city.health.is_sick(id):sick.append(id)
	row["night_rest"]=rest
	row["morning_debt"]=debts
	row["morning_sick"]=sick
	var ledger:Dictionary=t.reports.front() if not t.reports.is_empty() else {}
	row["supper"]=str(ledger.get("supper",""))
	row["missed_meals"]=ledger.get("missed_meals",[]).duplicate()
	week_rows.append(row)
	print("FIRST_WEEK d",day_index," available ",row.available,"/",row.limit,
		" housed ",row.homes.housed,"/",row.homes.total," cottages ",row.homes.active_cottages,
		" crops ",row.crops.groups," ready ",row.crops.ready," wet ",row.crops.wet,
		" debt ",debts," night ",rest," supper ",row.supper)

func state_signature() -> String:
	return str([t.day,t.minute,t.points,t.joy,t.score,t.items,t.farm.storage,
		t.city.health.save(),t.staff.save()])

func check_time_skip_parity():
	check(sim.save_to_file(STEP_SLOT),"time-skip checkpoint saved")
	check(sim.load_from_file(STEP_SLOT),"time-skip checkpoint loaded")
	t=sim.township
	sim.step(180.0)
	var by_step:=state_signature()
	check(sim.load_from_file(STEP_SLOT),"step checkpoint reloaded")
	t=sim.township
	sim.jump_to_hour(0)
	var by_jump:=state_signature()
	check(by_step==by_jump,"jump and natural step reach the same midnight state")
	check(sim.load_from_file(STEP_SLOT),"checkpoint restored after skip comparison")
	t=sim.township

func run_bare_camp():
	housed_opening=false
	sim=Sim.new()
	root.add_child(sim)
	sim.begin_four_seasons(838293,"星穗镇")
	t=sim.township
	finish_story()
	starter=t.farm.members("garden")
	for step in 7:
		day=t.day
		if day==4:
			var all:=t.farm.members("n0")
			wheat=all.slice(0,8)
			roots=all.slice(8,12)
			peas=all.slice(12,16)
		if day<=3:
			# The established early playthrough: real sowing, harvesting,
			# selling, offering, cooking and building with initial resources.
			morning()
			afternoon()
		if day==7:
			# Everyone returned this morning; one ordinary player command
			# proves the town can work again after the two sick days.
			assign(0,"wood",0)
		until(18)
		var row:=daily_record(day)
		if day<=3:
			check(t.pots>0,"cooked meal on normal day "+str(day))
			check(int(row.points)>0,"earned points on normal day "+str(day))
		if day==3:
			# Forecast the fourth dawn from 05:59's parent state without
			# touching the live town, then compare with the real wake.
			var before_fork:=str(t.save())
			var clock:=Outlook.fork(t)
			clock.jump_to_hour(6)
			day4_forecast=[]
			for id:String in t.staff.roster:
				if clock.township.city.health.is_sick(id):day4_forecast.append(id)
			clock.free()
			check(str(t.save())==before_fork,"forecast fork leaves the live camp unchanged")
		if day==4:
			check(not row.sick.is_empty(),"sickness appears on the fourth dawn in the camp")
			check(row.sick==day4_forecast,"forecast sick roster matches the real fourth dawn")
		if day==5:check(row.sick.size()==4,"all four are resting on the second sick morning")
		if day==7:
			check(t.city.health.debt_of("arisu_maid")==0,"sleep debt recovered by the seventh dawn")
			check(row.sick.is_empty(),"all four returned on the seventh dawn")
			check(int(row.worked[0])>int(rows[5].worked[0]),"work resumes after recovery")
		sim.jump_to_hour(6)
	check(t.day==8,"seven full mornings passed")
	check(t.active("kitchen") and t.active("well") and t.score==22,"real buildings completed in the first days")
	check(t.flags.has("offered") and t.tasks.finished.has("W01"),"first offering and family commission completed")
	check(int(rows[2].pots)==1,"the last normal day fed the crew")
	check(rows[3].sick.has("ako_dress") or rows[3].sick.has("arisu_maid"),"recorded actual sick roster on day four")
	check(rows[4].sick.size()==4 and rows[5].sick.size()==3,"recovery is staggered, not disabled")
	check(rows[6].sick.is_empty() and rows[6].debt[0]==0 and rows[6].debt[2]==1,"debts are receding by the seventh morning")
	check(rows[5].worked==rows[3].worked,"all-sick days record rest, not work credit")
	check(int(rows[5].points)==int(rows[3].points) and int(rows[5].wood)==int(rows[3].wood) and int(rows[5].stone)==int(rows[3].stone),"in-place recovery needs no extra resources")
	if is_instance_valid(sim):sim.free()

func run_housed_week():
	housed_opening=true
	sim=Sim.new()
	root.add_child(sim)
	sim.begin_four_seasons(838293,"星穗镇")
	t=sim.township
	finish_story()
	starter=t.farm.members("garden")
	wheat=[]
	roots=[]
	peas=[]
	campaign_file=WEEK_SLOT
	week_rows=[]
	var last_worked:Array=[]
	for step in 7:
		day=t.day
		var available:Array=[]
		for id:String in t.staff.roster:
			if not t.city.health.is_sick(id):available.append(id)
		morning()
		afternoon()
		until(18)
		check(is_equal_approx(sim.game_minutes,t.minute),"clock and town time stay aligned day "+str(day))
		check(t.staff.strike.is_empty(),"no overwork in housed week day "+str(day))
		check(t.ledger.missed==0,"no irrigation shortfall in housed week day "+str(day))
		check(t.ledger.warnings.is_empty(),"no blocked order in housed week day "+str(day))
		var row:=housed_record(day,available)
		check(int(row.available)==4 and int(row.healthy)==4,"all four can work day "+str(day))
		check(int(row.pots)>=int(row.due),"meal prepared on time day "+str(day))
		check(int(row.harvest)>0 and int(row.crops.planted)>0,"farming continues day "+str(day))
		if not last_worked.is_empty():
			var gained:=false
			for i in 4:
				if int(row.worked[i])>int(last_worked[i]):gained=true
			check(gained,"real dispatch credited work day "+str(day))
		last_worked=row.worked.duplicate()
		if day==1:
			check(int(row.homes.active_cottages)==0 and int(row.homes.housed)==0,"day one still starts in the bare camp")
		if day==2:
			check(int(row.homes.active_cottages)==1 and int(row.homes.housed)==2,"first cottage batch houses two on day two")
			check(int(row.construct_shifts)>0,"day-two construction is an actual shift")
		if day==3:
			check(int(row.homes.active_cottages)==2 and int(row.homes.housed)==4,"second cottage batch houses four on day three")
			check(int(row.construct_shifts)>0,"day-three construction is an actual shift")
		if day==3 or day==5:
			roundtrip()
		if day==7:
			check_time_skip_parity()
		sim.jump_to_hour(6)
		housed_finish_night(day,row)
		check(row.morning_sick.is_empty(),"no sickness in housed week after day "+str(day))
		check(row.supper=="大家吃饱了" and row.missed_meals.is_empty(),"supper actually served day "+str(day))
		if day==1:
			for id:String in t.staff.roster:
				check(str(row.night_rest[id].quality)=="light","bare-camp sleep is light on night one "+id)
			check(row.morning_debt==[1,1,1,1],"first light night records one debt each")
		if day==2:
			var normal:=0
			var light:=0
			for id:String in t.staff.roster:
				if str(row.night_rest[id].quality)=="normal":normal+=1
				elif str(row.night_rest[id].quality)=="light":light+=1
			check(normal==2 and light==2,"one completed cottage gives two normal and two light nights")
			check(row.morning_debt==[0,0,2,2],"housed pair clears debt, camp pair rises to two")
		if day>=3:
			for id:String in t.staff.roster:
				check(str(row.night_rest[id].quality)=="normal","both cottage batches give normal sleep "+id+" day "+str(day))
		if day>=4:
			for debt in row.morning_debt:check(int(debt)==0,"normal cottage sleep clears debt by day four")
	check(t.day==8,"seven housed mornings passed")
	check(week_rows.size()==7,"daily housing, crop and night rows recorded")
	check(t.active("kitchen") and t.active("well"),"kitchen and well completed with normal resources")
	check(int(t.city.health.debt_of("arisu_maid"))==0 and int(t.city.health.debt_of("ako_dress"))==0,"no debt carried out of the housed week")
	# Old campaign saves have no health ledger. They must still load and keep
	# a clean default health state instead of inventing sickness or debt.
	var old:=Sim.new()
	root.add_child(old)
	old.begin_four_seasons(1,"旧档")
	check(old.load_from_file("res://assets/campaign/campus.town"),"legacy campaign save loads")
	check(Town.valid(old.township.save()),"legacy campaign save remains valid")
	check(old.township.city.health.debt_of("arisu_maid")==0 and not old.township.city.health.is_sick("arisu_maid"),"legacy save starts with a clean health ledger")
	old.free()
	if is_instance_valid(sim):sim.free()

func run():
	rows=[]
	run_bare_camp()
	var bare_total:=checks
	var bare_errors:=errors
	run_housed_week()
	for path in [REAL_SLOT,WEEK_SLOT,WEEK_SLOT+".previous",WEEK_SLOT+".writing",
			STEP_SLOT,STEP_SLOT+".previous",STEP_SLOT+".writing"]:
		if FileAccess.file_exists(path):DirAccess.remove_absolute(path)
	print("BARE_OPENING ",bare_total-bare_errors,"/",bare_total," HOUSED_WEEK ",checks-bare_total,"/",checks-bare_total)
	print("PASS" if errors==0 else "FAIL"," real opening ",checks-errors,"/",checks)
	quit(int(errors>0))
