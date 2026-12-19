extends SceneTree

## Cross-module checks use the real calendar and player commands, with isolated
## fixtures only for unlocking later chapters. No dependency on scene rendering.
const Hands=preload("res://tests/Hands.gd")
const Sim=preload("res://scripts/sim/LifeSimEngine.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
var SLOT:="user://qa_four_seasons_slot.json"
var tests:=0
var errors:=0
var sim:Sim
var t:Town

func _initialize():
	run.call_deferred()

func check(ok:bool,msg:String):
	tests+=1
	if not ok:
		errors+=1
		printerr("FAIL "+msg)

func good(result:Dictionary,label:=""):
	check(result.get("ok",false),label+"  "+str(result.get("message","")))

func bad(result:Dictionary,label:String):
	check(not result.get("ok",true),label)

func start(skip:=true):
	if is_instance_valid(sim):sim.free()
	sim=Sim.new()
	root.add_child(sim)
	sim.begin_four_seasons(7482,"春田")

	t=sim.township
	if skip:
		t.book.begin()
		t.book.next(-1,true)

func save_load():
	check(sim.save_to_file(SLOT),"write")
	check(sim.load_from_file(SLOT),"read")
	check(sim.township!=null,"campaign preserved")
	t=sim.township

func assign(index:int,job:String,half:int,props:Dictionary={},date:=0):
	var opts:=props.duplicate()
	opts.job=job
	if job in t.staff.FARM_JOBS and not opts.has("group"):opts.group="garden"
	good(t.staff.assign(t,t.staff.roster[index],date if date>0 else t.day,half,opts),job+" / "+str(index))

func jump(hour:float):
	sim.jump_to_hour(hour)
	check(is_equal_approx(sim.game_minutes,t.minute) and sim.current_day==t.day,"synchronized clock")

func boost():
	t.flags.offered=1
	t.flags.copper=1
	t.harvests=1
	t.joy=82
	t.points=100000
	t.tasks.wishes=1
	t.tasks.public_count=1
	for k in t.items:t.items[k]=500

func build_now(key:String):
	good(t.build(key),key)
	if key in t.projects:
		t.projects[key].remaining=0
		good(t.complete_project(key),"finish "+key)
	check(t.active(key),key+" in service")

func build_block_now(kind:String) -> String:
	var result:=t.build(kind)
	good(result,kind)
	if not result.ok:return ""
	var id:=str(result.target)
	t.projects[id].remaining=0
	good(t.complete_project(id),kind)
	check(t.active(id),kind+" in service")
	return id

func build_block_free(kind:String,zone:=B.HOME) -> String:
	for y in range(-31,31,2):
		for x in range(-52,53,2):
			var site:=B.make(kind,zone,Vector2i(x,y))
			if not t.preview("",site).ok:continue
			var result:=t.build(kind,site)
			good(result,kind)
			if not result.ok:continue
			var id:=str(result.target)
			t.projects[id].remaining=0
			good(t.complete_project(id),kind)
			check(t.active(id),kind+" in service")
			return id
	check(false,"no free site for "+kind)
	return ""

func lot_now(index:=0):
	good(t.reclaim(index))
	var key:="field:"+str(index)
	t.projects[key].remaining=0
	good(t.complete_project(key))

func unlock():
	boost()
	build_now("kitchen")
	build_now("well")
	lot_now()

func answer(picks:Array,id:="arisu_maid"):
	for value in picks:good(t.answer(id,value))
	good(t.grade_exam(id))

func intro_and_meals():
	start(false)
	check(t.book.begin(),"opening")
	check(t.book.page().speaker=="narrator","opening caption")
	t.book.next()
	var line:String=t.book.page().text
	save_load()
	check(t.book.page().text==line,"story survives save")
	var choice_seen:=false
	var n:=0
	while not t.book.current.is_empty() and n<30:
		if t.book.page().has("choices"):choice_seen=true
		t.book.next(0)
		n+=1
	check(choice_seen and n>4,"authored prologue")
	var tags:=t.book.tags.duplicate()
	t.book.begin("ST01")
	t.book.next(-1,true)
	check(t.book.tags==tags,"replaying cannot mutate choices")
	for i in 4:assign(i,"wood" if i%2 else "stone",0)
	good(t.manual(["plot0"],"harvest"))
	check(t.points==0 and t.farm.quantity("wheat")==3,"free first harvest")
	good(t.offer("wheat",3))
	check(t.points==39 and t.minute==485,"first offering and work cost")
	good(t.build("kitchen"))
	check(t.points==9 and t.joy==38 and t.score==10,"first service")
	good(t.manual(["plot2"],"water"))
	jump(9)
	good(Hands.play(t,["plot1","plot2"],"harvest"))
	good(t.tasks.accept(t,"W01"))
	good(t.tasks.contribute(t,"W01"))
	bad(t.tasks.contribute(t,"W01"),"one delivery per order")
	good(t.cook("carrot"))
	good(t.offer("wheat",3))
	good(Hands.play(t,t.farm.members("garden"),"sow","wheat"))
	assign(1,"water",1)
	jump(14)
	save_load()
	check(t.items.wood==8 and t.items.stone==8,"AM collection")
	bad(t.manual(["plot3"],"water"),"reserved plot cannot be taken")
	jump(6)
	check(t.farm.ready_count()==6 and t.points==48 and t.joy==43,"first spring projection")
	check(t.staff.xp("hina_dress","水利")==1,"manual water only once")
	check(t.reports[0].student==3 and t.reports[0].income==78,"daily statistics")
	good(Hands.play(t,t.farm.members("garden"),"harvest"))
	good(t.reserve("wheat",2))
	bad(t.offer("wheat",17),"cannot sell reserved stock")
	var sale:=t.offer("wheat",16)
	check(sale.payment==148,"daily bulk threshold")
	good(t.build("well"))
	assign(2,"construct",0,{"target":"well"})
	jump(12)
	check(t.active("well") and t.score==22,"actual capacity unlocks after shift")
	good(t.manual(["plot0"],"sow","wheat"))
	check(not t.farm.plots.plot0.wet,"no automatic watering by well")
	jump(18)
	good(t.manual(["plot0"],"water"))
	jump(6)
	check(not t.farm.plots.plot0.ready and t.farm.plots.plot0.wet,"evening prewater only for next day")
	jump(6)
	check(t.farm.plots.plot0.ready,"midnight maturity")
	check(t.farm.plots.plot0.fertility==1,"previous crop changes soil")
	save_load()

func spacing_and_recovery():
	start()
	bad(t.remove("altar"),"fixed center")
	bad(t.move("altar",B.make("altar","home",Vector2i(2,2))),"cannot move center")
	bad(t.remove("plot1"),"needs consent to lose crop")
	for i in 9:good(t.remove("plot"+str(i),false,true))
	check(t._count_permanent()==0 and t.points==0,"legal zero-acre layout")
	save_load()
	good(t.loan_field())
	good(t.manual(["loan"],"water"))
	jump(9)
	good(t.manual(["loan"],"harvest"))
	good(t.offer("wheat",3))
	check(t.points==39,"restart after clearing every bed")
	good(t.decorate(B.make("soil","home",Vector2i(-21,-3))))
	check(not "loan" in t.layout.pieces,"borrowed field returned")
	start()
	boost()
	build_now("kitchen")
	var p:=t.points
	good(t.build("well"))
	good(t.cancel_project("well"))
	check(not t.active("well") and t.points==p and t.items.wood==500 and t.layout.pieces.well.kind=="spring","project escrow")
	bad(t.build("well",B.make("well","home",Vector2i(1,2))),"invalid bore")
	check(t.points==p,"failed site costs nothing")
	build_now("well")
	lot_now()
	check(t.farm.members("n0").size()==16,"16 northern beds")
	for i in 16:
		var key:=B.field_id(0,i)
		var d:Dictionary=t.layout.pieces[key]
		check(t.layout.can_place(key,d).ok,"legal initial north bed "+key)
	for key in ["glasshouse","mill","barn","pier","smeltery","mine_station","shed","oven","compost","dorm","hub","hall"]:build_now(key)
	check(t.score==100 and t.capacity()==528 and t.staff_limit()==6,"all major amenities")
	var loc:Dictionary=t.layout.pieces.barn.duplicate()
	good(t.remove("barn",true))
	check(t.capacity()==168,"inactive barn pauses service")
	p=t.points
	good(t.move("barn",loc))
	check(t.points==p-78 and t.score==100,"move fee without double score")
	var wood:int=t.items.wood
	good(t.remove("barn",false))
	check(t.items.wood==wood+6 and t.score==100,"60% demolition return")
	bad(t.remove("barn",false),"no double refund")
	build_now("barn")
	check(t.score==100,"rebuilding no milestone duplication")
	save_load()
	check(t.layout.clearings==[0] and t.layout.pieces.has("altar"),"layout persistence")

func mine_and_spray():
	start()
	bad(t.enter_mine("copper"),"cannot mine before first offering")
	unlock()
	for key in ["copper","iron","coal","bronze","steel"]:t.items[key]=0
	good(t.enter_mine("copper"))
	good(t.mine_action("left"))
	good(t.mine_action("right"))
	save_load()
	good(t.mine_action("detour"))
	good(t.mine_action("left"))
	good(t.mine_action("return"))
	check(t.items.copper==4 and t.items.coal==1 and t.minute==585,"90 minutes plus branch")
	bad(t.enter_mine("iron"),"iron requires smeltery")
	build_now("smeltery")
	good(t.enter_mine("iron"))
	for j in 3:good(t.mine_action("left"))
	good(t.mine_action("return"))
	bad(t.enter_mine("iron"),"two passages per day")
	assign(2,"smelt_c",1)
	jump(14)
	check(t.items.copper==0 and t.items.bronze==0,"smelt reserves before production")
	save_load()
	jump(18)
	check(t.items.bronze==1,"smelt completion")
	assign(2,"smelt_i",0,{},2)
	jump(6)
	jump(12)
	check(t.items.steel==1,"iron processed")
	var task:={"job":"spray4","group":"garden","index":0}
	bad(t.staff.assign(t,"hina_dress",t.day,1,task),"water level requirement")
	t.staff.pupils.hina_dress.xp["水利"]=5
	good(t.staff.assign(t,"hina_dress",t.day,1,task))
	jump(18)
	check(t.farm.sprinklers.size()==1 and t.farm.coverage(t,t.day).is_empty(),"never auto-water on installation day")
	jump(6)
	check(t.ledger.spray==4 and t.farm.plots.plot4.wet and not t.farm.plots.plot5.wet,"one sprinkler covers four")
	t.staff.strike={"day":t.day,"at":t.total_time(),"people":["hina_dress","ako_dress"],"agreed":false,"fed":false}
	jump(6)
	check(t.ledger.spray==4,"hardware independent of strike")

func certification():
	start()
	unlock()
	build_now("shed")
	build_now("smeltery")
	good(t.make_tractor())
	good(t.remove("smeltery",true),"store smeltery after making the tractor")
	build_block_now("commons_park")
	build_block_now("apartments")
	bad(t.staff.assign(t,"arisu_maid",1,0,{"job":"plant","group":"n0"}),"nobody is certified yet")
	assign(0,"lesson",0)
	assign(0,"lesson",1)
	jump(18)
	var p:=t.points
	assign(0,"practice",0,{},2)
	jump(12)
	assign(0,"exam",1)
	jump(18)
	check(t.points==p-120 and "arisu_maid" in t.papers,"exam paid once")
	answer([1,0,1])
	check(not t.staff.pupils.arisu_maid.cert and t.book.has("ST06/arisu_maid/fail_first"),"failure branch")
	assign(0,"exam",0,{},3)
	jump(12)
	save_load()
	answer([0,1,2])
	check(t.points==p-120 and t.staff.drivers==["arisu_maid"] and t.book.has("ST06/arisu_maid/pass_retake"),"free retake")
	bad(t.staff.assign(t,"hina_dress",3,1,{"job":"plant","group":"n0"}),"individual license")
	good(Hands.play(t,t.farm.members("n0"),"water"))
	assign(0,"plant",1,{"group":"n0","crop":"wheat"})
	jump(14)
	check(t.points==p-144 and t.staff.field_locked("n0_0"),"machine lease")
	save_load()
	jump(18)
	jump(6)
	check(t.farm.ready_count("n0")==16,"18:00 machine job before field closure")
	t.staff.pupils.hina_dress.practice=true
	assign(1,"coach",0)
	assign(0,"reap",0,{"group":"n0"})
	jump(12)
	check(t.book.has("ST06/hina_dress/pass_second_holder"),"second holder branch")
	check(t.farm.quantity("wheat")==48 and t.flags.driver=="arisu_maid","machine harvest")
	assign(0,"plant",1,{"group":"n0","crop":"wheat"})
	bad(t.staff.assign(t,"hina_dress",t.day,1,{"job":"plant","group":"n0"}),"shared tractor cannot be double-booked")

func routes():
	for kind in ["quiet","normal","blocked"]:
		start()
		unlock()
		build_now("pier")
		var id:String=t.sea.options()[0]
		t.farm.deposit("wheat",2,2)
		good(t.sea.book_route(t,id,["arisu_maid"],1))
		check(t.farm.count()==0,"reserve boat food")
		good(t.sea.cancel(t))
		check(t.farm.grade_count("wheat",2)==2 and t.staff.orders.is_empty(),"boat refund by quality")
		good(t.sea.book_route(t,id,["arisu_maid"],1))
		if kind=="normal":assign(2,"harvest",0)
		if kind=="blocked":assign(2,"harvest",0,{"group":"n0"})
		jump(10)
		check(t.sea.landed(),"land on time")
		bad(t.offer("wheat",1),"no remote offering")
		bad(t.manual(["plot3"],"sow"),"no remote watering")
		save_load()
		good(t.sea.work(t,"repair"))
		check(t.book.has("ST09") and not t.book.leads.is_empty(),"first discovery registered")
		good(t.sea.work(t,"gather"))
		jump(16)
		check(t.sea.away() and not t.sea.landed(),"return trip phase")
		jump(18)
		check(t.book.has("ST08") and t.sea.trips==1,"homecoming story")
		var props:Dictionary=t.book.get_entry("ST08").props
		check(props.branch=={"quiet":"no_shifts","normal":"normal_harvest","blocked":"blocked"}[kind],"return report "+kind)
		if kind=="normal":check(props.keeper=="ako_dress" and props.harvest,"actual reporting team")
		save_load()
		check(t.sea.islands[id].visits==1 and t.sea.islands[id].repaired==1,"persistent island")

func overwork():
	start()
	for id in ["arisu_maid","hina_dress"]:
		var r=t.resident(id)
		r.mood=38
		r.stress=59
		good(t.staff.assign(t,id,1,0,{"job":"stone"}))
		good(t.staff.assign(t,id,1,1,{"job":"wood"}))
	jump(12)
	check(t.staff.requests.size()==2 and t.staff.strike.is_empty(),"warning before refusal")
	jump(18)
	check(not t.staff.strike.is_empty() and t.joy==27,"collective strike")
	bad(t.staff.assign(t,"hoshino",2,0,{"job":"stone"}),"strike stops new work")
	save_load()
	good(t.staff.negotiate(t))
	jump(6)
	jump(18)
	check(not t.staff.strike.is_empty() and t.resident("hina_dress").mood < 45,"two breaks still require recovery")
	jump(6)
	# 0.22 sleep debt adds a little more recovery time before the stop gate
	# clears; let the real clock advance while they keep resting.
	for i in 4:
		if t.staff.strike.is_empty():break
		jump(18)
		jump(6)
	check(t.staff.strike.is_empty() and not t.staff.pupils.hina_dress.stop,"no money needed to recover")
	check(t.staff.pupils.hina_dress.observe==1,"return on light duty after the extra rest wake")

func equivalent_time():
	start()
	assign(1,"water",0)
	assign(0,"stone",1)
	save_load()
	jump(6)
	var a:=[t.day,t.points,t.joy,t.staff.xp("hina_dress","水利"),t.items.stone,t.farm.ready_count(),t.staff.state_of(t.resident("arisu_maid"))]
	check(sim.load_from_file(SLOT),"restore again")
	t=sim.township
	sim.step(11*60)
	var b:=[t.day,t.points,t.joy,t.staff.xp("hina_dress","水利"),t.items.stone,t.farm.ready_count(),t.staff.state_of(t.resident("arisu_maid"))]
	check(a==b,"tick versus jump "+str(a)+" / "+str(b))
	check(is_equal_approx(t.minute,360.0),"step aligned")
	for i in 55:jump(6)
	check(t.day==57 and C.season(t.day)==0 and t.reports.size()==56,"year loop")
	save_load()

func reject_foreign_save():
	start()
	const archive=preload("res://scripts/settlement/SaveArchive.gd")
	check(sim.save_to_file(SLOT),"save a town")
	var record:Dictionary=archive.read(SLOT)
	check(not record.has("valley") and not record.has("registered_spaces"),"only main game data")
	record.erase("seasons")
	record.version=2
	record.valley={}
	check(not archive.Guard.file(record),"reject unrelated game data")
	var other:=SLOT+".other"
	var file:=FileAccess.open(other,FileAccess.WRITE)
	file.store_string(JSON.stringify(record))
	file.close()
	check(not sim.load_from_file(other) and sim.township==t,"invalid data leaves current town intact")
	DirAccess.remove_absolute(other)

func run():
	intro_and_meals()
	spacing_and_recovery()
	mine_and_spray()
	certification()
	routes()
	overwork()
	equivalent_time()
	reject_foreign_save()
	sim.free()
	for path in [SLOT,SLOT+".previous",SLOT+".writing"]:
		if FileAccess.file_exists(path):DirAccess.remove_absolute(path)
	print("PASS" if not errors else "FAIL"," four seasons ",tests-errors,"/",tests)
	quit(int(errors>0))
