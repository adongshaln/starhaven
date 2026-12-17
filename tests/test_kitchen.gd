extends "res://tests/test_campaign.gd"

const D=preload("res://scripts/settlement/Meals.gd")
const Outlook=preload("res://scripts/settlement/Outlook.gd")
const S=preload("res://scripts/settlement/School.gd")

func init_kitchen() -> void:
	start()
	unlock()
	t.items.bento=0
	for crop in C.CROPS:t.farm.deposit(crop,25,2)

func tiny_stove() -> void:
	init_kitchen()
	bad(t.dining.cook(t,"ghost"),"invalid dish")
	bad(t.dining.cook(t,"bento"),"P02 required")
	bad(t.dining.cook(t,"winter"),"oven and level")
	t.staff.learn(t,"hoshino","料理",18,false)
	build_now("mill")
	build_now("oven")
	bad(t.dining.cook(t,"jam_roll"),"needs fruit workshop")
	t.orchard.record("cherry").total=4
	build_now("fruit_house")
	t.tasks.finished.P02=1
	for id in D.MENU:
		var plan:=t.dining.prepare(t,id,"store")
		good(plan,id+" quote")
		for k in plan.cost:check(plan.cost[k]==D.MENU[id].items[k],"cost "+k)
		var before:=t.farm.save()
		var food:=t.items.duplicate()
		good(t.dining.cook(t,id,"store",true),id)
		for k in plan.cost:
			if k in C.CROPS:check(t.farm.grade_count(k,2)==before.storage[k][2]-plan.cost[k],"charged crop "+k)
			else:check(t.items[k]==food[k]-plan.cost[k],"charged "+k)
		check(id in t.dining.learned,"collection")
		if id=="bento":continue
		var mark:int=t.dining.pantry[0].serial
		save_load()
		check(t.dining.pantry[0].id==id and t.dining.pantry[0].excellent and t.dining.pantry[0].serial==mark,"preserve quality")
		good(t.dining.serve(t,mark))
		bad(t.dining.serve(t,mark),"unique pan id")
		check(t.pots==1 and t.dining.table.size()==1,"one table")
		jump(6)
	check(t.items.bento==1 and t.dining.learned.size()==D.MENU.size() and D.MENU.size()>=12,"all dishes")

func prep_shift() -> void:
	init_kitchen()
	build_now("mill")
	build_now("oven")
	t.staff.learn(t,"hoshino","料理",18,false)
	bad(t.staff.assign(t,"ako_dress",1,0,{"job":"chef","count":1,"recipe":"winter"}),"requires this cook's skill")
	bad(t.staff.assign(t,"hoshino",1,0,{"job":"chef","count":4,"recipe":"winter"}),"batch cap")
	assign(3,"chef",0,{"count":2,"recipe":"winter"})
	bad(t.staff.assign(t,"arisu_maid",1,0,{"job":"chef","recipe":"porridge"}),"one burner per shift")
	var grains:=t.farm.grade_count("radish",2)
	jump(9)
	check(t.dining.pantry.is_empty() and t.dining.reserved(t)==2,"pantry reservation")
	check(t.farm.grade_count("radish",2)==grains-4,"prepay once")
	bad(t.dining.cook(t,"garden"),"burner occupied")
	bad(t.remove("kitchen"),"cannot pack active stove")
	save_load()
	jump(12)
	check(t.dining.pantry.size()==2 and t.dining.reserved(t)==0,"both pans made")
	check(t.dining.pantry[0].excellent and t.dining.pantry[0].chef=="hoshino","master bonus")
	check(t.farm.grade_count("radish",2)==grains-4,"no second charge")
	good(t.dining.cook(t,"porridge","store"))
	bad(t.dining.cook(t,"soup","store"),"shelf full")
	t.staff.auto_feed=true
	var expected_serial:int=t.dining.pantry[0].serial
	var start_grain:=t.farm.count()
	var outlook:=Outlook.plan(t,1,1)
	check(outlook.days[0].hungry.is_empty(),"pantry meets demand")
	jump(22)
	check(t.dining.tickets.hoshino.serial==expected_serial,"oldest served")
	check(t.dining.pantry.size()==2 and t.farm.count()==start_grain,"use shelf before raw food")
	var history:=t.dining.history.duplicate(true)
	var prev:=t.joy
	var state:=S.state_of(t.resident("hoshino"))
	t.supper()
	check(t.dining.history==history and t.joy==prev and S.state_of(t.resident("hoshino"))==state,"one dinner")
	save_load()
	t.supper()
	check(t.dining.history.size()==1 and t.joy==prev and S.state_of(t.resident("hoshino"))==state,"no reload exploit")
	check(t.dining.effect_for("hoshino")==Vector3i(10,4,-5),"full bonus")
	check(t.dining.effect_for("ako_dress")==Vector3i.ZERO,"non-worker doesn't receive targeted bonus")

func food_account() -> void:
	init_kitchen()
	build_now("dorm")
	good(t.invite("mika"))
	good(t.invite("kazusa_band"))
	assign(0,"wood",0)
	good(t.cook("wheat"))
	for i in range(1,6):assign(i,"wood",0)
	good(t.cook("carrot",true))
	check(t.pots==2,"mixed tables")
	jump(18)
	var before:={}
	for id in t.staff.roster:
		if id in ["mika","kazusa_band"]:t.resident(id).stress=55
		before[id]=S.state_of(t.resident(id))
	save_load()
	jump(22)
	check(t.ledger.served.size()==6 and t.ledger.missed_meals.is_empty(),"all workers fed")
	var rich:=0
	for id in t.staff.roster:
		var amount:Vector3i=S.state_of(t.resident(id))-before[id]
		check(amount.y==4 and amount.z==-4,"standard meal once")
		if amount.x==10:rich+=1
		else:check(amount.x==0,"no unintended food energy")
	check(rich==4 and t.dining.tickets.mika.id=="rich" and t.dining.tickets.kazusa_band.id=="rich","only four stressed recipients get the bonus")
	check(t.ledger.menu.size()==2 and t.ledger.menu[1].guests.size()==2,"per-pan log")
	jump(6)
	check(t.dining.table.is_empty() and t.dining.tickets.is_empty() and not t.special,"reset all plate state")

func shelf_life() -> void:
	init_kitchen()
	build_now("compost")
	t.items.stalk=0
	t.items.humus=0
	good(t.reserve("wheat",25))
	bad(t.dining.cook(t,"porridge","store"),"pantry work respects reserved grain")
	good(t.dining.cook(t,"porridge","table"))
	check(t.farm.reserves.wheat==23,"same-night table uses reserved grain")
	good(t.dining.cook(t,"garden","store"))
	jump(6)
	jump(6)
	check(t.dining.pantry.size()==1 and t.dining.pantry[0].until==3,"last available day")
	save_load()
	jump(6)
	check(t.dining.pantry.is_empty() and t.items.humus==1,"discard only after third night and compost once")
	jump(6)
	check(t.items.humus==1 and t.dining.table.is_empty(),"no conversion twice")
	var old:Dictionary=t.save()
	old.erase("dining")
	old.pots=2
	old.special=true
	t.restore(sim,old)
	check(t.dining.table.size()==2 and t.dining.table[0].bonus[0]==10,"old save with nutritional pots")

func packed_lunch() -> void:
	init_kitchen()
	build_now("pier")
	t.tasks.finished.P02=1
	good(t.dining.cook(t,"bento","store"))
	var bread:int=t.items.bread
	var grain:=t.farm.count()
	t.staff.pupils.hina_dress.pilot=true
	t.sea.outfitting=2
	var title:="isle_12"
	var pair:=["hina_dress","ako_dress"]
	bad(t.sea.prepare(t,title,pair,1,"",false,"",true),"two days need two boxes")
	good(t.dining.cook(t,"bento"))
	grain=t.farm.count()
	var prepare:=t.sea.prepare(t,title,pair,1,"",false,"",true)
	good(prepare)
	check(prepare.need=={"bento":2},"no hidden second charge")
	var result:=Outlook.plan(t,1,2,prepare)
	good(result)
	check(t.items.bento==2,"forecast only")
	good(t.sea.book_route(t,title,pair,1,"",false,"",true))
	check(t.items.bento==0 and t.items.bread==bread-1 and t.farm.count()==grain,"only bento prepaid")
	save_load()
	good(t.sea.cancel(t))
	check(t.items.bento==2,"exact bento refund")
	good(t.sea.book_route(t,title,pair,1,"",false,"",true))
	jump(15)
	bad(t.dining.cook(t,"garden"),"cannot cook in town from sea")
	jump(6)
	jump(18)
	check(t.items.bento==0 and t.sea.trips==1 and t.farm.count()==grain,"boxes consumed on both days")
	check(t.sea.previous.bento,"voyage record")

func run():
	SLOT="user://qa_kitchen_v1.json"
	tiny_stove()
	prep_shift()
	food_account()
	shelf_life()
	packed_lunch()
	sim.free()
	for path in [SLOT,SLOT+".previous",SLOT+".writing"]:
		if FileAccess.file_exists(path):DirAccess.remove_absolute(path)
	print("PASS" if not errors else "FAIL"," cooking ",tests-errors,"/",tests)
	quit(int(errors>0))
