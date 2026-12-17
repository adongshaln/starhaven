extends "res://tests/test_campaign.gd"

const W=preload("res://scripts/settlement/WaterGrid.gd")

func open_land():
	start()
	unlock()
	build_now("smeltery")
	build_now("barn")
	build_now("glasshouse")
	good(t.expand("canal","n0"))
	t.projects["canal:n0"].remaining=0
	good(t.complete_project("canal:n0"))
	t.staff.pupils.hina_dress.xp["水利"]=34
	t.staff.pupils.ako_dress.xp["机械"]=30
	t.sea.trips=1

func shared_water():
	open_land()
	var farm=t.farm
	for pos:Vector2i in W.slots("garden","spray4",false):
		farm.sprinklers.append(W.unit("garden","spray4",pos,false,1))
	farm.sprinklers.append(W.unit("glass","spray4",Vector2i.ZERO,false,1))
	var all:=W.distribute(t,farm.sprinklers,1)
	check(all.ids.size()==9 and all.linked.size()==13 and all.quota.size()==4 and all.overlap.size()==5,"13 connections, 9 feeds, 4 deferred")
	check(farm.coverage(t,1,"garden").size()+farm.coverage(t,1,"glass").size()==9,"per-area projection shares same well")
	good(t.configure_head(4,"priority"))
	check(farm.coverage(t,1,"glass").size()==4,"priority wins over ripening time")
	for id in farm.members("glass"):farm.plots[id].prewater=true
	var report:Dictionary=farm.water_report(t,2)
	check(report.groups.get("glass",[]).size()==0 and report.groups.garden.size()==9,"prewater releases flow to garden")
	for id in farm.members("glass"):farm.plots[id].prewater=false
	report=farm.water_report(t,10)
	check(report.ids.size()==4 and report.groups.glass.size()==4 and report.wet.size()==9,"rain only outdoors")
	for row in farm.plots.values():row.wet=false
	farm.plots.plot1.wet=true
	farm.plots.glass0.wet=true
	farm.plots.glass3.wet=true
	check(farm.morning(t)==9 and farm.plots.plot1.watered_by!="spray","live allocation excludes wet beds")
	good(t.remove("well"))
	check(farm.coverage(t,2).size()==0 and farm.plots.glass1.wet,"no pump, today's water is retained")
	good(t.move("well",t.layout.stored.well.duplicate()))
	good(t.remove("glasshouse"))
	check(farm.coverage(t,2).size()==9 and farm.coverage(t,2,"glass").is_empty(),"inactive greenhouse releases quota")
	good(t.move("glasshouse",t.layout.stored.glasshouse.duplicate()))
	save_load()
	check(t.farm.sprinklers[4].priority and t.farm.coverage(t,3,"glass").size()==4,"saved priority")

func install_and_upgrade():
	open_land()
	var first:={"job":"spray4","group":"n0","index":0,"count":2}
	var proposal:=t.spray_plan(first)
	good(proposal)
	if not proposal.ok:return
	check(proposal.affected.size()==8 and proposal.cost=={"cost":40,"bronze":2,"steel":2},"batch cost")
	check(t.farm.sprinklers.is_empty(),"preview no writes")
	var before:=t.points
	good(t.staff.assign(t,"hina_dress",1,0,first))
	jump(9)
	check(t.points==before-40 and t.farm.sprinklers.is_empty(),"launch holds materials")
	var inlet:=B.cell(W.center(proposal.units[0]))
	var intrusion:=B.make("fence","north",inlet)
	bad(t.decorate(intrusion),"pending nozzle locks tile")
	save_load()
	jump(12)
	check(t.farm.sprinklers.size()==2 and t.farm.coverage(t,2,"n0").size()==8,"save while assembling")
	check(t.farm.coverage(t,1,"n0").is_empty(),"no water on installation day")
	bad(t.decorate(intrusion),"physical occupied cell preserved")
	bad(t.renovate({},[],[intrusion]),"bulk construction checks same reservation")
	var strip:={"job":"spray8","group":"n0","index":0}
	var q:=t.spray_plan(strip)
	good(q)
	if q.ok:check(q.stow.size()==1 and q.remove.size()==1 and q.affected.is_empty(),"upgrade consumes one nozzle and saves spare")
	good(t.staff.assign(t,"hina_dress",1,1,strip))
	jump(15)
	bad(t.toggle_spray(0),"cannot modify source nozzle during conversion")
	save_load()
	jump(18)
	var stored:=[]
	for i in t.farm.sprinklers.size():
		if t.farm.sprinklers[i].stored:stored.append(i)
	check(stored.size()==1 and t.farm.sprinklers.size()==2,"no duplicates after reload")
	if stored.is_empty():return
	var extra:int=stored[0]
	var main:=1-extra
	bad(t.rewire(main,"n0",0,false,true),"no move to original socket")
	check(t.farm.sprinklers[main].type=="spray8","strip in service")
	good(t.rewire(main,"n0",0,true,true))
	good(t.rewire(extra,"n0",1,false,true))
	check(t.farm.coverage(t,2,"n0").size()==12,"vertical 8 plus northeast 4")
	good(t.configure_head(extra,"stow"))
	good(t.rewire(extra,"garden",0,false,true))
	check(t.farm.coverage(t,2,"garden").size()==4,"equipment can move between districts")
	jump(6)
	check(t.ledger.spray==12,"real dawn follows projected coverage")
	var sector:={"group":"n0","job":"spray16","index":0}
	good(t.staff.assign(t,"hina_dress",t.day,0,sector))
	jump(12)
	check(t.farm.coverage(t,t.day+1,"n0").size()==16,"full parcel system")
	bad(t.spray_plan(first),"avoid buying redundant nozzles")
	save_load()
	check(t.farm.coverage(t,t.day+1).size()==20,"20 working beds after reload")

func spatial_truth():
	open_land()
	var u:=W.unit("n0","spray4",Vector2i.ZERO,false,1)
	t.farm.sprinklers=[u]
	var center:=W.center(u)
	var site:Dictionary=t.layout.pieces.n0_0.duplicate()
	var current:=t.farm.coverage(t,1)
	check(current.size()==4,"four targets on original land")
	var vacant:=B.make("soil","north",Vector2i(-104,83))
	good(t.move("n0_0",vacant))
	check(t.farm.coverage(t,1).size()==3 and W.center(u)==center,"moved frame no longer in spray")
	good(t.remove("n0_0"))
	var planted:=t.decorate(site)
	good(planted)
	if planted.ok:check(planted.target in t.farm.coverage(t,1),"replacement at original site gets water")
	good(t.configure_head(0,"stow"))
	var gate:=B.make("fence","north",B.cell(center))
	good(t.decorate(gate))
	bad(t.rewire(0,"n0",0,false,true),"nozzle cannot overlap fence")
	lot_now(1)
	good(t.expand("canal","n1"))
	t.projects["canal:n1"].remaining=0
	good(t.complete_project("canal:n1"))
	check(t.farm.beds(t,"n0") and not t.farm.beds(t,"n1"),"first intake cannot serve both")
	good(t.prioritize_canal("n1"))
	check(not t.farm.beds(t,"n0") and t.farm.beds(t,"n1"),"switch supply")
	good(t.rewire(0,"n1",2,false,true))
	good(t.expand("intake"))
	t.projects["intake:"].remaining=0
	good(t.complete_project("intake:"))
	check(t.farm.beds(t,"n0") and t.farm.beds(t,"n1"),"intake upgrade")
	save_load()
	check(t.farm.irrigated.front()=="n1" and t.farm.coverage(t,2).size()==4,"source priority persists")

func forecast_and_live():
	open_land()
	var f=t.farm
	for pos:Vector2i in W.slots("garden","spray4",false):
		f.sprinklers.append(W.unit("garden","spray4",pos,false,1))
	f.sprinklers.append(W.unit("glass","spray4",Vector2i.ZERO,false,1))
	f.plots.plot1.trial=1440.-t.minute+10.
	f.plots.plot1.trial_duration=f.plots.plot1.trial
	f.plots.plot3.prewater=true
	f.plots.plot4.crop="carrot"
	f.plots.plot4.days=1
	f.plots.plot4.wet=true
	f.plots.plot5.crop="bean"
	f.plots.plot5.days=3
	f.plots.plot5.wet=true
	var fp:=f.save()
	var dry:=W.difference(t,[],[],"garden",2)
	check(dry.by_hand==["plot2","plot5"] and dry.need==2,"empty ground, wet trials and ripe beds require no hand water")
	var expected:=f.water_report(t,2)
	check("plot1" in expected.wet and "plot3" in expected.wet and expected.ids.size()==9,"wet overnight trials leave quota free")
	check(f.save()==fp,"forecast is read-only")
	jump(19)
	check(W.dawn(t,f.plots.plot4,2).ripe and not W.dawn(t,f.plots.plot5,2).ripe,"today's dusk results determine ripeness")
	jump(6)
	var actual:=[]
	for id in f.plots:
		if f.plots[id].watered_by=="spray":actual.append(id)
	var planned:Array=expected.ids.duplicate()
	actual.sort()
	planned.sort()
	check(f.plots.plot1.ready and f.plots.plot4.ready and actual==planned,"exact dawn water destinations "+str(actual)+" vs "+str(planned))

func hand_watering():
	open_land()
	var f:=t.farm
	var source:=f.members("n0")
	for turn in 4:
		for dense in [false,true]:
			for i in source.size():
				t.layout.pieces[source[i]]=Town.Cropland.north_site(0,i,turn,dense)
				f.plots[source[i]].wet=false
			t.layout.reindex()
			var before:=t.save()
			bad(t.manual(source,"water"),"reject multi-bed input")
			bad(t.manual_quote(source,"water"),"no row discount")
			check(t.save()==before,"rejected input costs nothing")
			t.copper_can=dense
			for id:String in source:
				check(t.manual_quote([id],"water").minutes==(4 if dense else 5),"cost per bed "+id)
				check(t.bottle_one_quote("n0",id).ids==[id],"single target "+id)
			var stamp:=t.minute
			good(t.manual_one("n0_5","water"))
			check(t.minute-stamp==(4 if dense else 5),"actual minutes")
			for id:String in source:check(f.plots[id].wet==(id=="n0_5"),"rotation keeps target "+id)
	f.plots.n0_9.crop="wheat"
	f.plots.n0_9.days=2
	var stock:int=t.items.water
	var snapshot:=t.save()
	check(t.bottle_one_quote("n0").ids==["n0_9"] and t.save()==snapshot,"prioritize the dry crop without applying")
	t.staff.orders.temporary={"started":true,"plots":["n0_9"]}
	bad(t.bottled_water_one("n0","n0_9"),"student took the bed")
	check(t.items.water==stock and not f.plots.n0_9.wet,"no spend on stale quote")
	t.staff.orders.erase("temporary")
	good(t.bottled_water_one("n0","n0_9"))
	bad(t.bottled_water_one("n0","n0_9"),"double submit")
	check(t.items.water==stock-1,"one unit for one bed")
	for id:String in source:check(f.plots[id].wet==(id in ["n0_5","n0_9"]),"only chosen beds "+id)
	good(t.remove("n0_1"))
	bad(t.manual_one("n0_1","water"),"stored bed unavailable")
	good(t.move("n0_1",t.layout.stored.n0_1))
	save_load()
	jump(19)
	good(t.bottled_water_one("n0","n0_2"))
	for id:String in t.farm.members("n0"):check(t.farm.plots[id].prewater==(id=="n0_2"),"overnight water "+id)

func run():
	SLOT="user://qa_irrigation_slot.json"
	hand_watering()
	forecast_and_live()
	shared_water()
	install_and_upgrade()
	spatial_truth()
	if is_instance_valid(sim):sim.free()
	for ext in ["",".previous",".writing"]:
		if FileAccess.file_exists(SLOT+ext):DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT+ext))
	print("PASS" if not errors else "FAIL"," irrigation ", tests-errors,"/",tests)
	quit(int(errors>0))
