extends "res://tests/test_campaign.gd"
const Press=preload("res://scripts/settlement/FruitHouse.gd")
const Guard=preload("res://scripts/settlement/SaveGuard.gd")
const Forecast=preload("res://scripts/settlement/Outlook.gd")
const Site=preload("res://scripts/settlement/view/SeasonModels.gd")
const JAM:="cherry_jam"
const PEACH:="peach_jar"
const APPLE:="apple_ring"
const TEA:="citrus_tea"

func factory():
	start()
	unlock()
	bad(t.build("fruit_house"),"requires an actual harvest")
	var site:=B.make("cherry_tree","north",B.lot_origin(0)+Vector2i(6,35))
	var result:=t.decorate(site)
	good(result)
	var p:Dictionary=t.orchard.trees[result.target]
	p.age=3;p.growth=3;p.ripe=4
	good(t.orchard.manual(t,result.target,"harvest"))
	t.farm.take("cherry",4)
	for id in Press.BATCHES:
		t.items[id]=0
		t.farm.deposit(Press.BATCHES[id].crop,7)
		t.farm.deposit(Press.BATCHES[id].crop,4,2)
	bad(t.preserves.enqueue(t,JAM),"no uncooked products")
	build_now("fruit_house")
	t.staff.learn(t,"hoshino","料理",16,false)
	jump(8)

func batches():
	factory()
	var line=t.preserves
	check(t.day==2,"base day")
	check(line.plan(t,JAM,true).n==3 and line.plan(t,JAM,false).n==2,"quality calculation")
	bad(line.configure(t,JAM,0),"no standing contract until 3")
	var wood:int=t.items.wood
	good(t.reserve("cherry",9))
	bad(line.enqueue(t,JAM),"do not take protected fruit")
	good(t.reserve("cherry",6))
	var first=line.enqueue(t,JAM,true)
	good(first)
	check(t.farm.quantity("cherry")==8 and t.farm.grade_count("cherry",2)==1 and t.farm.reserves.cherry==6,"bottling takes high grades")
	check(t.items.wood==wood-1,"charged once")
	bad(t.remove("fruit_house"),"cannot store while busy")
	bad(line.cancel(t,first.serial),"already cooking")
	var second=line.enqueue(t,PEACH)
	var third=line.enqueue(t,APPLE)
	good(second)
	good(third)
	bad(line.enqueue(t,TEA),"three orders at most")
	good(line.reorder(t,third.serial))
	check(line.line[1].id==APPLE and line.line[2].id==PEACH,"reshuffle waiting rows")
	jump(10)
	check(line.line[0].left==90,"real processing time")
	check(Guard.town(t.save()),"queue can reload")
	check(Guard.preserves_ok(JSON.parse_string(JSON.stringify(t.preserves.save()))),"roundtrip at "+C.date(t.day)+" "+C.clock(t.minute))
	save_load()
	line=t.preserves
	check(line.line[0].left==90,"mid-batch progress")
	good(line.cancel(t,third.serial))
	bad(line.cancel(t,third.serial),"cannot withdraw twice")
	check(t.farm.storage.apple==[7,0,4] and t.items.wood==wood-2,"refund waiting original grades and wood")
	good(line.enqueue(t,TEA))
	var data:=t.save().duplicate(true)
	for key in ["id","left","n","payment","serial","day"]:
		var badrow:=data.duplicate(true)
		badrow.preserves.line[0][key]=[]
		check(not Guard.town(badrow),"bad preserve "+key)
	var forged:=data.duplicate(true)
	forged.preserves.line[1].payment.crops.peach=[-1,0,4]
	check(not Guard.town(forged),"negative refund")
	var plan:=Forecast.plan(t,t.day,t.day+1)
	good(plan)
	check(data==t.save(),"outlook cannot credit products")
	jump(11.5)
	check(t.items.cherry_jam==3 and line.line[0].id==PEACH and line.line[0].left==300,"batch at boundary")
	jump(21)
	check(line.line.is_empty() and t.items.peach_jar==2 and t.items.citrus_tea==2,"multiple intervening bells")
	check(line.completed==3 and line.reports.size()==3,"three reports")
	check(line.reports[0].at==1440+20*60+30,"accurate completion time")
	check(t.book.get_entry("preserve/"+PEACH)!={},"journal")
	good(line.configure(t,APPLE,6))
	jump(6)
	check(t.farm.quantity("apple")==8 and line.line.size()==1 and line.line[0].auto,"morning top-up")
	line.dawn(t)
	check(t.farm.quantity("apple")==8,"no repeated auto production")
	check(Guard.preserves_ok(JSON.parse_string(JSON.stringify(t.preserves.save()))),"roundtrip at "+C.date(t.day)+" "+C.clock(t.minute))
	save_load()
	jump(13)
	check(t.items.apple_ring==2,"apple dry ready")
	jump(6)
	check(not t.preserves.tolerance.ok and t.farm.quantity("apple")==8 and not t.preserves.line,"fresh reserve floor")
	good(t.remove("fruit_house"))
	t.farm.deposit("apple",7)
	jump(6)
	check(t.preserves.line.is_empty(),"closed factory idle")
	good(t.move("fruit_house",B.recommended("fruit_house")))
	jump(6)
	check(t.preserves.line.size()==1,"resume after return")
	good(t.preserves.stop(t))
	jump(6)
	check(t.items.apple_ring==4 and t.preserves.line.is_empty(),"stop leaves active batch")
	check(Guard.preserves_ok(JSON.parse_string(JSON.stringify(t.preserves.save()))),"roundtrip at "+C.date(t.day)+" "+C.clock(t.minute))
	save_load()
	check(t.preserves.reports.size()==5 and not t.preserves.tolerance,"stopped setting persists")

func overnight():
	factory()
	jump(21.75)
	good(t.preserves.enqueue(t,APPLE))
	good(t.preserves.enqueue(t,TEA,true))
	var forecast=t.preserves.workload()
	check(forecast==660.,"complete line ETA")
	jump(0)
	check(t.preserves.line[0].left==285.,"midnight still cooking")
	check(Guard.preserves_ok(JSON.parse_string(JSON.stringify(t.preserves.save()))),"roundtrip at "+C.date(t.day)+" "+C.clock(t.minute))
	save_load()
	jump(4.75)
	check(t.items.apple_ring==2 and t.preserves.line[0].id==TEA,"overnight completion")
	jump(8.75)
	check(t.items.citrus_tea==3 and t.preserves.line.is_empty(),"second morning completion")
	t.farm.deposit("radish",2)
	t.farm.deposit("carrot",1)
	good(t.dining.cook(t,"apple_stew","table"))
	check(t.items.apple_ring==1 and t.pots==1,"consume actual products")
	check(Guard.preserves_ok(JSON.parse_string(JSON.stringify(t.preserves.save()))),"roundtrip at "+C.date(t.day)+" "+C.clock(t.minute))
	save_load()
	check(t.dining.table[0].id=="apple_stew","new dish persistence")
	jump(22)
	check(t.ledger.menu[0].name==t.dining.MENU.apple_stew.name,"served to the class")

func models():
	var library:=Site.new()
	var shop:=library.spawn(root,"fruit_house")
	library.spawn(shop,"fruit_pulley",Vector3(1.549,2.031,-.344))
	for turn in 4:
		shop.rotation.y=turn*PI*.5
		var b:=Site.bounds(shop)
		var shape:=B.shape("fruit_house",turn)
		check(b.position.x>=-shape.x*.25 and b.end.x<=shape.x*.25,"building width "+str(turn))
		check(b.position.z>=-shape.y*.25 and b.end.z<=shape.y*.25,"building depth "+str(turn))
	shop.free()
	for k in Press.BATCHES:
		for id in ["sample_"+k,Press.BATCHES[k].dish]:
			var model:=library.spawn(root,id)
			check(Site.bounds(model).get_volume()>.027,"model "+id)
			model.free()

func run():
	SLOT="user://qa_preserves.json"
	batches()
	overnight()
	dinner()
	models()
	for path in [SLOT,SLOT+".previous",SLOT+".writing"]:
		if FileAccess.file_exists(path):DirAccess.remove_absolute(path)
	if is_instance_valid(sim):sim.free()
	print("FAIL" if errors else "PASS"," fruit preserves ",tests-errors,"/",tests)
	quit(1 if errors else 0)

func dinner():
	for key:String in Press.BATCHES:
		factory()
		var food:String=Press.BATCHES[key].dish
		t.items[key]=1
		for vegetable in ["wheat","carrot","spinach","bean","radish"]:t.farm.deposit(vegetable,2)
		good(t.staff.assign(t,"hoshino",t.day,1,{"job":"wood"}))
		good(t.dining.cook(t,food,"table",true))
		jump(21.8)
		var person=t.resident("hoshino")
		person.energy=50;person.stress=48;person.mood=54
		var before:=t.staff.state_of(person)
		var extra:Vector3i=t.dining.projected(t,"hoshino")
		check(extra!=Vector3i.ZERO,"attending and tasting")
		save_load()
		check(t.dining.projected(t,"hoshino")==extra,"no benefit lost in saved "+food)
		jump(22)
		check("hoshino" in t.ledger.menu[0].guests and t.dining.effect_for("hoshino")==extra,"correct eater "+food)
		var after:=t.staff.state_of(t.resident("hoshino"))
		check(after-before==t.staff.impact("餐")+extra,"real dinner bonus "+food)
		check(t.dining.effect_for("arisu_maid")==Vector3i.ZERO,"only served students")
