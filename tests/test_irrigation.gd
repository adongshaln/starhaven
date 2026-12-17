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

func row_watering():
	open_land()
	var f:=t.farm
	var source:=f.members("n0")
	check(t.row_items("glass0")==["glass0","glass1"] and t.row_items("glass3")==["glass2","glass3"],"indoor beds")
	check(t.row_items("plot1")==["plot0","plot1","plot2"],"starting row")
	t.copper_can=true
	for turn in 4:
		for dense in [false,true]:
			for i in 16:
				t.layout.pieces[source[i]]=Town.Cropland.north_site(0,i,turn,dense)
				f.plots[source[i]].wet=false
			t.layout.reindex()
			var lines:=t.field_rows("n0")
			check(lines.size()==4,"four rows after rotation")
			for k in 4:
				var expected:=[]
				for j in 4:expected.append(source[j*4+k if turn%2 else k*4+j])
				for id in expected:
					check(t.row_items(id)==expected,"row "+str(turn)+" / "+id)
					check(t.bottle_quote("n0",id).ids==expected,"stored water "+id)
				check(t.manual_quote(expected.slice(0,3),"water").minutes==10,"copper can saves 5 minutes")
				expected.reverse()
				check(t.manual_quote(expected,"water").minutes==15,"can sweep backwards")
			check(t.manual_quote(t.water_order("n0",source),"water").minutes==60,"full field efficient both orientations")
	t.copper_can=false
	check(t.manual_quote(t.water_order("n0",source),"water").minutes==80,"full field with basic can")
	t.copper_can=true
	var row:=t.row_items("n0_5")
	check(row==["n0_1","n0_5","n0_9","n0_13"],"column on real ground")
	f.plots.n0_9.crop="wheat"
	f.plots.n0_9.days=2
	var stock:int=t.items.water
	var snapshot:=t.save()
	var plan:=t.bottle_quote("n0")
	check(plan.ids==row and t.save()==snapshot,"prioritise thirsty crops ahead of empty soil")
	t.staff.orders.temporary={"started":true,"plots":["n0_9"]}
	bad(t.bottled_water("n0","n0_5",row),"assignment changed while reviewing")
	check(t.items.water==stock and not f.plots.n0_1.wet,"no spend on stale quote")
	var target:=["n0_1","n0_5","n0_13"]
	check(t.bottle_quote("n0","n0_5").ids==target,"working pupil skipped")
	good(t.bottled_water("n0","n0_5",target))
	t.staff.orders.erase("temporary")
	check(t.items.water==stock-1,"one unit")
	for id:String in source:check(f.plots[id].wet==(id in target),"only selected and available "+id)
	bad(t.bottled_water("n0","n0_5",target),"double submit")
	check(t.items.water==stock-1,"do not charge twice")
	open_land()
	t.copper_can=true
	var barrier:=B.bounds(t.layout.pieces.n0_0)
	var loc:=Vector2i(barrier.end.x,barrier.position.y+1)
	t.layout.set_piece("gap",B.make("fence","north",loc))
	check(t.row_items("n0_0")==["n0_0"],"fence blocks the channel")
	t.layout.set_piece("gap",B.make("tile","north",loc))
	check(t.row_items("n0_0").size()==4,"flat walkway is passable")
	t.layout.set_piece("gap",{})
	good(t.remove("n0_1"))
	check(t.row_items("n0_0")==["n0_0"] and t.row_items("n0_3")==["n0_2","n0_3"],"removed bed breaks row")
	check(t.manual_quote(["n0_0","n0_2","n0_3"],"water").minutes==15,"no long-distance copper bonus")
	good(t.move("n0_1",t.layout.stored.n0_1))
	check(t.row_items("n0_1").size()==4,"restoration rejoins the row")
	save_load()
	check(t.row_items("n0_1").size()==4,"row reconstructed on load")
	jump(19)
	var now:=t.bottle_quote("n0","n0_2")
	good(t.bottled_water("n0","n0_2",now.ids))
	for id:String in t.farm.members("n0"):check(t.farm.plots[id].prewater==(id in now.ids),"overnight water "+id)

func run():
	SLOT="user://qa_irrigation_slot.json"
	row_watering()
	forecast_and_live()
	shared_water()
	install_and_upgrade()
	spatial_truth()
	if is_instance_valid(sim):sim.free()
	for ext in ["",".previous",".writing"]:
		if FileAccess.file_exists(SLOT+ext):DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT+ext))
	print("PASS" if not errors else "FAIL"," irrigation ", tests-errors,"/",tests)
	quit(int(errors>0))
