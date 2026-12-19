extends "res://tests/test_farm_office.gd"
const R=preload("res://scripts/settlement/Rotation.gd")
const Forecast=preload("res://scripts/settlement/CropOutlook.gd")

func progress(id:String) -> int:
	var p:Dictionary=t.farm.plots[id]
	return int(R.state(t.rotation.plans[p.group],id).step)

func restful_office(lots:=2):
	prepare(lots)
	good(t.remove("smeltery",true),"store smeltery after tractor")
	build_block_now("commons_park")
	build_block_now("apartments")

func permissions():
	start()
	var original:=t.save()
	for regions in [[],["glass"],["loan"],["garden","n0"],["garden","garden"],[5],["n-1"]]:
		bad(t.rotation.set_plan(t,regions,["wheat"]),"area "+str(regions))
	for steps in [[],["typo"],[8],["wheat",null],["wheat","wheat","wheat","wheat","wheat","bean","bean"]]:
		bad(t.rotation.set_plan(t,["garden"],steps),"invalid planting order")
	check(t.save()==original,"no changes to beds or money")
	var order:=["bean","wheat",R.REST]
	good(t.rotation.set_plan(t,["garden"],order,false))
	order[0]="wheat"
	check(t.farm.plots.plot0.ready and t.rotation.plans.garden.steps.front()=="bean","existing crop left intact, private rule")
	good(t.manual(["plot0"],"harvest"))
	check(progress("plot0")==0 and t.rotation.next_seed(t,"plot0")=="bean","the next planting starts it")
	bad(t.office.sign_on(t,book("garden","calendar")),"actual office gate")
	good(t.manual(["plot0"],"sow","wheat"))
	if not t.farm.plots.plot0.wet:good(t.manual(["plot0"],"water"))
	jump(6)
	good(t.manual(["plot0"],"harvest"))
	check(progress("plot0")==0,"manual detour did not consume recipe")
	t.points=200
	good(t.manual(["plot0"],"sow","bean"))
	jump(6)
	check(progress("plot0")==0 and not t.farm.plots.plot0.ready,"missed water")
	for i in 2:
		if not t.farm.plots.plot0.wet:good(t.manual(["plot0"],"water"))
		jump(6)
	good(t.manual(["plot0"],"harvest"))
	check(progress("plot0")==1 and t.rotation.next_seed(t,"plot0")=="wheat","first real crop complete")
	var rule:=t.rotation.save()
	good(t.rotation.set_plan(t,["garden"],["bean","wheat",R.REST],false))
	check(t.rotation.save()==rule,"no reset for the same plan")
	good(t.manual(["plot0"],"sow","wheat"))
	if not t.farm.plots.plot0.wet:good(t.manual(["plot0"],"water"))
	save_load()
	jump(6)
	good(t.manual(["plot0"],"harvest"))
	check(progress("plot0")==2 and t.rotation.next_seed(t,"plot0")=="","requires a full fallow")
	jump(6)
	check(progress("plot0")==2,"harvest day excluded")
	var soil:int=t.farm.plots.plot0.fertility
	jump(6)
	check(t.farm.plots.plot0.fertility==mini(3,soil+1) and progress("plot0")==3 and t.book.has("cycle/garden"),"earned rest step")
	check(t.rotation.next_seed(t,"plot0")=="" and t.rotation.next_seed(t,"plot4")=="bean","one-shot and bed-local")
	save_load()
	check(progress("plot0")==3,"finished still finished")
	good(t.rotation.cancel(t,"garden"))
	bad(t.rotation.cancel(t,"garden"),"idempotence")
	check(not t.rotation.plans,"can clear")

func second_pick():
	prepare(1)
	build_now("glasshouse")
	good(t.rotation.set_plan(t,["glass","n0"],["tomato","bean"],true,true))
	var id:String=t.farm.members("glass")[0]
	check(t.rotation.next_seed(t,id)=="tomato" and t.rotation.next_seed(t,"n0_0")=="wheat","warm room and off-season bridge")
	good(t.manual([id],"sow","tomato"))
	good(t.manual(["n0_0"],"sow","wheat"))
	good(t.manual(["n0_0"],"water"))
	for n in 3:
		good(t.manual([id],"water"))
		jump(6)
	good(t.manual(["n0_0"],"harvest"))
	check(progress("n0_0")==0,"bridge keeps the summer slot")
	good(t.manual([id],"harvest"))
	check(t.farm.plots[id].second and progress(id)==0,"tomato still on its first turn")
	save_load()
	for n in 2:
		good(t.manual([id],"water"))
		jump(6)
	good(t.manual([id],"harvest"))
	check(progress(id)==1 and t.rotation.next_seed(t,id)=="bean","now cycle")
	good(t.rotation.set_plan(t,["n0"],["tomato","wheat"],true,false))
	check(t.rotation.next_seed(t,"n0_0")=="","waiting for a suitable season")
	while t.day<27:jump(6)
	good(t.manual(["n0_0"],"sow","tomato"))
	for n in 3:
		if t.weather!="rainy":good(t.manual(["n0_0"],"water"))
		jump(6)
	good(t.manual(["n0_0"],"harvest"))
	check(not t.farm.plots.n0_0.second and progress("n0_0")==1,"no new outdoor harvest started in autumn")
	check(t.rotation.next_seed(t,"n0_0")=="wheat","second step now enabled")

func relocation():
	prepare()
	good(t.rotation.set_plan(t,["garden","n0"],["wheat","carrot"]))
	good(t.rotation.set_plan(t,["n1"],["bean"]))
	good(Hands.play(t,["n0_0","plot3","plot4","n0_6"],"sow","wheat"))
	good(Hands.play(t,["n0_0","plot3","plot4","n0_6"],"water"))
	jump(6)
	good(Hands.play(t,["n0_0","plot3","plot4","n0_6"],"harvest"))
	var loc:Dictionary=t.layout.pieces.n0_0.duplicate()
	good(t.remove("n0_0"))
	save_load()
	good(t.move("n0_0",loc))
	check(progress("n0_0")==1,"same region retains a stored rule")
	var home:Dictionary=t.layout.pieces.plot3.duplicate()
	good(t.remove("plot3"))
	good(t.move("n0_0",home))
	good(t.move("plot3",loc))
	check(progress("n0_0")==0 and progress("plot3")==0,"moving regions joins new schedule")
	good(t.renovate(t.Edit.swap(t.layout,"plot4","n0_6")))
	check(progress("plot4")==0 and progress("n0_6")==0,"batch swap")
	save_load()
	good(t.manual(["plot4"],"sow","wheat"))
	good(t.remove("plot4",true,true))
	save_load()
	check(t.rotation.plans.n0.beds.plot4.planted==0,"clearing a planted frame abandons that crop")
	good(t.remove("plot4",false))
	check(not "plot4" in t.rotation.plans.n0.beds,"demolition releases cursor")
	check(Town.valid(t.save()),"saves valid after demolition")

func office_rows():
	restful_office()
	var schedule:Dictionary=book("n0","calendar")
	bad(t.office.sign_on(t,schedule),"choose a crop order first")
	good(t.rotation.set_plan(t,["n0"],["wheat","bean",R.REST]))
	good(t.office.sign_on(t,schedule))
	var cash:=t.points
	var old:=t.save()
	var preview:=Outlook.plan(t,t.day,t.day+2)
	good(preview)
	check(old==t.save(),"dispatch preview leaves crops and cursors untouched")
	jump(9)
	var tractor:=t.vehicle_order()
	check(tractor.get("job")=="plant" and tractor.get("who")==DRIVER and tractor.get("calendar",false),"real credential and calendar")
	check(t.points==cash-tractor.get("fee",0),"charged actual equipment fee once")
	save_load()
	jump(12)
	check(t.farm.plots.n0_0.crop=="wheat" and R.state(t.rotation.plans.n0,"n0_0").planted==t.day,"count actual sowing only")
	good(t.rotation.cancel(t,"n0"))
	check(t.office.settings.groups.n0.mode=="gather","cancelled plans cannot silently reseed")
	restful_office(1)
	good(t.rotation.set_plan(t,["n0"],["wheat","bean",R.REST]))
	# Start the bottom two rows one crop ahead of the top half. Both kinds
	# share their field, while the one available driver only takes a valid run.
	var beds:=t.farm.members("n0")
	var half:=beds.slice(8)
	good(Hands.play(t,half,"sow","wheat"))
	good(Hands.play(t,half,"water"))
	jump(6)
	good(Hands.play(t,half,"harvest"))
	check(progress(beds[0])==0 and progress(half[0])==1,"two seed requirements")
	var offers:=t.rotation.eligible(t,"n0")
	check(offers.wheat==beds.slice(0,8) and offers.bean==half,"eligible by bed")
	var next:=t.day+1
	schedule=book("n0","calendar")
	schedule.days=1
	good(t.office.sign_on(t,schedule))
	check(t.office.from_day==t.day,"next open dawn")
	jump(10)
	var visited:=[]
	var metal:=0
	for o:Dictionary in t.staff.orders.values():
		if not o.get("delegated",false):continue
		if o.job=="plant":metal+=1
		for id in o.plots:
			check(id not in visited and id in offers[o.seed],"no mixed or duplicate assignment "+id)
			visited.append(id)
	check(metal==1 and visited.size()==16,"one legal contiguous machine run, hand crew for the remainder")
	var mid:=t.save()
	var forecast:=Forecast.compare(t,"n0",t.rotation.plans.n0,3)
	good(forecast)
	check(mid==t.save() and forecast.tended.pending,"in-progress parcel waits for the shift")
	save_load()
	jump(12)
	for id in visited:check(t.farm.plots[id].crop==("wheat" if id not in half else "bean"),"intended planting "+id)
	check(next==t.day+1,"forecast never advances clock")
	restful_office(1)
	good(t.rotation.set_plan(t,["n0"],[R.REST,"wheat"]))
	good(t.office.sign_on(t,book("n0","calendar")))
	jump(18)
	check(t.office.records.front().orders.is_empty() and t.farm.plots.n0_0.crop=="","rest survives both bells")
	jump(6)
	check(progress("n0_0")==0,"land reclaimed only yesterday")
	jump(6)
	check(progress("n0_0")==1,"rest day passed")
	jump(9)
	check(t.vehicle_order().get("seed")=="wheat","next step assigned")

func simulation(tended:=true):
	prepare(1)
	t.staff.auto_feed=false
	t.farm.take("wheat",20)
	t.farm.deposit("wheat",5)
	good(t.offer("wheat",5))
	var chain:=["wheat","bean",R.REST,"carrot"]
	good(t.rotation.set_plan(t,["n0"],chain))
	var rule:Dictionary=t.rotation.plans.n0
	var snapshot:=t.save()
	var start_money:=t.points
	var elapsed:=Time.get_ticks_usec()
	var forecast:=Forecast.compare(t,"n0",rule,14 if tended else 5)
	good(forecast)
	print("CHECK field estimate ",roundi((Time.get_ticks_usec()-elapsed)*.001)," ms")
	check(snapshot==t.save(),"no writes from money or water forecast")
	if not forecast.ok:return
	check(forecast.tended.count>forecast.passive.count and forecast.tended.missed==0,"quantify water deficit")
	var expected:Dictionary=forecast.tended if tended else forecast.passive
	var before:=t.points
	var harvest_total:=0
	var irrigation:=0
	for line:Dictionary in expected.days:
		var opening_balance:=t.points
		var region:=t.farm.members("n0")
		var ripe:=region.filter(func(id):return t.farm.plots[id].ready)
		if ripe:good(Hands.play(t,ripe,"harvest"))
		var batches:=t.rotation.eligible(t,"n0")
		for crop:String in batches:good(Hands.play(t,batches[crop],"sow",crop))
		var dry:=region.filter(func(id):return t.farm.plots[id].crop!="" and not t.farm.plots[id].wet)
		irrigation+=dry.size()
		if tended and dry:good(Hands.play(t,dry,"water"))
		harvest_total+=t.farm.count()
		var money:=0
		for crop:String in C.CROPS:
			var stock:=t.farm.quantity(crop)
			if stock:
				var prior:=t.points
				good(t.offer(crop,stock))
				money+=t.points-prior
		check(money==line.gross and t.points==opening_balance+line.net,"quote and seed expenses "+str(t.day))
		check(t.day==line.date and t.minute<1080,"manual work fits")
		var record:Dictionary=line.beds
		jump(6)
		for id in region:
			var p:Dictionary=t.farm.plots[id]
			check(p.crop==record[id].crop and p.fertility==record[id].soil,"growth parity "+id+" "+str(line.date))
	check(harvest_total==expected.count and t.points==before+expected.net,"two-week total")
	check(t.points-start_money==expected.balance,"net money with daily tiers")
	check(irrigation<=expected.water,"unrevealed rain is not promised")

func forecast_cases():
	prepare(1)
	var stalled:=R.draft(["tomato"],false,false,t.day)
	var initial:=t.save()
	var scenario:=Forecast.compare(t,"n0",stalled)
	check(scenario.ok and scenario.tended.waiting==14*16,"wait for unlock")
	var option:=Forecast.compare(t,"n0",R.draft(["tomato"],false,true,t.day))
	check(option.tended.crops.get("wheat",0)>0,"temporary wheat")
	bad(Forecast.compare(t,"n1",option),"not yet opened")
	bad(Forecast.compare(t,"n0",{}),"no plan")
	bad(Forecast.compare(t,"n0",stalled,32),"bounded days")
	check(t.save()==initial,"forecast before saving")
	t.farm.irrigated.append("n0")
	t.farm.sprinklers.append(W.unit("n0","spray16",Vector2i.ZERO,false,t.day+1))
	var covered:=Forecast.compare(t,"n0",R.draft([R.REST,"wheat"],true,false,t.day))
	check(covered.tended.water==0 and covered.tended==covered.passive,"same earnings without manual watering")
	jump(19)
	var next:=Forecast.compare(t,"n0",R.draft(["wheat"],true,false,t.day),2)
	check(next.tended.start==t.day+1 and next.tended.days.front().date==t.day+1,"late plan starts tomorrow")
	prepare(1)
	build_now("glasshouse")
	while t.day<27:jump(6)
	var tomato:=R.draft(["tomato"],false,false,t.day)
	var fg:=Forecast.compare(t,"glass",tomato,7)
	var open:=Forecast.compare(t,"n0",tomato,7)
	check(fg.tended.count==32 and open.tended.count==64,"two harvests under glass vs one outside")
	check(fg.tended.seed_cost==72 and open.tended.seed_cost==288,"pay only once for both")
	for line:Dictionary in open.tended.days:
		if line.date>open.tended.through:check(line.weather=="","unknown weather never shown")

func mixed_seed_clicks():
	prepare(1)
	var beds:=t.farm.members("n0")
	var first:=beds.slice(0,8)
	good(t.rotation.set_plan(t,["n0"],["wheat","bean",R.REST]))
	check(t.smart_for(first[0])=="calendar","default tool follows plan")
	good(Hands.play(t,first,"calendar","carrot"))
	good(Hands.play(t,first,"water"))
	jump(6)
	good(Hands.play(t,first,"harvest"))
	var balance:=t.points
	bad(t.manual_quote(beds,"calendar"),"one quote per selected bed")
	for id:String in beds:
		var quote:=t.manual_quote([id],"calendar","carrot")
		check(quote.ok and quote.minutes==5 and quote.cost==(6 if first.has(id) else 0),"separate quotes for each rotation")
	t.points=0
	bad(t.manual_one(first.front(),"calendar"),"bean seed requires funds")
	check(t.manual_quote([beds.back()],"calendar").ok,"free seed remains accessible")
	t.points=balance
	var old_time:=t.minute
	good(Hands.play(t,beds,"calendar","carrot"))
	check(t.minute==old_time+80. and balance-t.points==48,"real mixed planting")
	for id in beds:
		check(t.farm.plots[id].crop==("bean" if first.has(id) else "wheat"),"distinct seeds")
	save_load()
	prepare(1)
	good(t.rotation.set_plan(t,["n0"],[R.REST,"wheat"]))
	check(t.smart_for("n0_0")=="inspect","fallow protected")
	bad(Hands.play(t,t.farm.members("n0"),"calendar"),"no schedule available")
	good(t.manual(["n0_0"],"sow","wheat"),"manual tool remains an explicit override")
	check(R.state(t.rotation.plans.n0,"n0_0").planted==0,"rest not consumed")
	prepare(1)
	good(t.rotation.set_plan(t,["n0"],["bean"]))
	assign(2,"sow",0,{"group":"n0","crop":"wheat"})
	var previous:=t.points
	var user:=Hands.play(t,beds,"calendar")
	good(user)
	var duty:=t.staff.active_job(DRIVER)
	var worker:=t.staff.active_job(t.staff.roster[2])
	check(worker.plots.size()==4 and user.count==12 and t.points==previous-12*6,"claim between clicks protected")
	check(user.ids.filter(func(id):return id in worker.plots).is_empty(),"no overlap with staff")
	check(duty.job=="rest","no extra worker")

func validation():
	prepare(1)
	good(t.rotation.set_plan(t,["n0"],["bean",R.REST],false))
	good(t.manual(["n0_0"],"sow","bean"))
	var doc:=t.save()
	doc.erase("rotation")
	check(Town.valid(doc),"before planting calendars")
	for problem in ["field","status","crop","day","length","dup","cross","type","step","inactive"]:
		doc=t.save()
		var plan:Dictionary=doc.rotation.n0
		match problem:
			"field":plan.beds.unknown=plan.beds.n0_0
			"status":plan.beds.n0_0.planted=2
			"crop":plan.steps[1]="unknown"
			"day":plan.made=-1
			"length":plan.steps=[]
			"dup":doc.rotation.n1=plan.duplicate(true)
			"cross":plan.beds.plot0={"step":0,"planted":0}
			"type":plan.bridge=1
			"step":plan.beds.n0_0.step=34
			"inactive":plan.beds.n0_0.step=1
		check(not Town.valid(doc),"reject bad rotation "+problem)

func run():
	SLOT="user://qa_rotation.json"
	permissions()
	second_pick()
	relocation()
	office_rows()
	simulation()
	simulation(false)
	forecast_cases()
	mixed_seed_clicks()
	validation()
	if is_instance_valid(sim):sim.free()
	print("PASS" if not errors else "FAIL"," rotation ",tests-errors,"/",tests)
	quit(1 if errors else 0)
