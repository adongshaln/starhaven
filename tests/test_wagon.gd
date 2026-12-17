extends "res://tests/test_campaign.gd"

func setup_mines():
	start()
	boost()
	build_now("kitchen")
	build_now("well")
	build_now("smeltery")
	build_now("mine_station")
	t.staff.pupils.hina_dress.xp["矿务"]=19
	for key in ["loam","copper","iron","coal","stone","quartz","bronze","steel"]:t.items[key]=0

func route(code:String,path:String):
	setup_mines()
	var before:=t.save()
	var quote:=t.mine_quote(code,path)
	good(quote,"estimate "+code+" / "+path)
	check(t.save()==before and quote.minutes=={"main":90,"soil":75,"full":105}[path],"unspent quote")
	good(t.enter_mine(code,path))
	var end:float=quote.finish
	for step in 2:
		good(t.mine_action(["left","right"][step]))
		check(t.wagon_plan().finish==end and not t.wagon_plan().complete,"arrival while moving")
		check(t.items[code]==0 and t.items.loam==0,"cargo stays in cart")
	if path!="main":
		good(t.mine_action("detour"))
		check(t.mine.ore.loam==C.FRAME_LOAM and t.mine.ore.stone==2,"soil and rock in cart")
		bad(t.mine_action("detour"),"branch once")
	save_load()
	check(t.mine.route==path and t.wagon_plan().finish==end,"route survives a save")
	if path!="soil":good(t.mine_action("left"))
	check(t.wagon_plan().complete and t.wagon_plan().minutes==0,"plan reached")
	good(t.mine_action("return"))
	check(t.minute==end and t.mine_uses==1,"actual berth time")
	for key in ["loam","copper","iron","coal","stone","quartz"]:
		check(t.items[key]==quote.items.get(key,0),"inventory matches "+key)
	bad(t.mine_action("return"),"no second unloading")
	check(t.wagon_plan().is_empty(),"no lingering trip")

func optional_route():
	start()
	bad(t.mine_quote("copper","soil"),"offer first")
	t.flags.offered=1
	bad(t.enter_mine("copper","missing"),"unknown route")
	check(t.mine_uses==0,"invalid route uses no trips")
	good(t.enter_mine("copper","soil"))
	for i in 3:good(t.mine_action("left"))
	check(t.wagon_plan().complete and not t.mine.detour,"skip a planned detour")
	good(t.mine_action("return"))
	check(t.items.copper==4 and t.items.loam==C.START_LOAM and t.flags.has("copper"),"no silent compensation")
	good(t.enter_mine("copper","full"))
	good(t.mine_action("left"))
	var old:=t.save()
	old.mine.erase("route")
	check(Town.valid(old),"legacy wagon")
	t.restore(sim,old)
	check(t.wagon_plan().route=="main","default to ordinary route")
	var malformed:=t.save()
	malformed.mine.step=8
	check(not Town.valid(malformed),"reject impossible station")
	malformed=t.save()
	malformed.mine.detour=true
	check(not Town.valid(malformed),"reject early side path")
	good(t.mine_action("return"))
	check(t.items.copper==5 and t.items.coal==1,"partial load only")
	bad(t.enter_mine("copper"),"two trips")

func furnace():
	setup_mines()
	t.items.copper=9
	t.items.coal=4
	var q:=t.process_plan("smelt_c","hina_dress",2)
	check(q.ok and q.output.bronze==2 and q.price=={"coal":2,"copper":8},"two-batch price")
	assign(1,"smelt_c",0,{"count":2})
	bad(t.staff.assign(t,t.staff.roster.front(),1,0,{"job":"can"}),"one furnace")
	jump(10)
	check(t.items.copper==1 and t.items.coal==2 and t.items.bronze==0,"charge at launch")
	save_load()
	jump(12)
	check(t.items.bronze==2 and t.items.copper==1,"collect after reload")
	jump(23)
	bad(t.mine_quote("copper","soil"),"too late to take wagon")

func run():
	SLOT="user://qa_wagon_stops.json"
	for code:String in C.MINES:
		for path:String in Town.EXCURSIONS:route(code,path)
	optional_route()
	furnace()
	if is_instance_valid(sim):sim.free()
	for ext in ["",".previous",".writing"]:
		if FileAccess.file_exists(SLOT+ext):DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT+ext))
	print("PASS" if not errors else "FAIL"," wagon ",tests-errors,"/",tests)
	quit(int(errors>0))
