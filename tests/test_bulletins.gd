extends "res://tests/test_campaign.gd"

const Models=preload("res://scripts/settlement/view/SeasonModels.gd")
const News=preload("res://scripts/settlement/Bulletins.gd")
const P=preload("res://scripts/settlement/Practicum.gd")
const A:="arisu_maid"
const D:="hina_dress"

func opening():
	start()
	unlock()
	t.tasks.finished.P01=1
	t.meals=1
	t.farm.deposit("wheat",24,1)
	t.farm.deposit("wheat",30,2)
	t.tasks.check(t)
	check(t.tasks.news.public_note.plan=="guest_board","first drawing")

func soak():
	opening()
	build_now("mill")
	build_now("barn")
	build_now("oven")
	build_now("pier")
	build_now("shed")
	build_now("glasshouse")
	build_now("dorm")
	for id in C.STUDENTS:
		if id not in t.staff.roster:good(t.invite(id))
	var offered:={}
	var pupils:={}
	var methods:={}
	var previous:=[]
	for d in range(2,114):
		if t.farm.quantity("wheat")<4:t.farm.deposit("wheat",8)
		jump(6)
		var sample:=t.tasks.news.current(t).filter(func(m):return m.wish)
		check(sample.size()==2,"two daily notices "+str(d))
		if sample.size()<2:break
		var who:=[]
		for row in sample:
			var id:String=row.who
			check(id in t.staff.roster and id not in who and t.resident(id)!=null,"eligible recipient")
			who.append(id)
			pupils[id]=true
			methods[row.activity+row.job]=true
			check(t.tasks.info(t,row.code).until>=d+2,"duration")
			offered[row.title]=true
			if row.has("product"):
				var crop:String=row.product
				check(not previous==[crop,crop],"third repeated order")
				check(not News._supply(t,crop,2).is_empty(),"supply forecast")
		previous.push_front(sample[0].get("product",""))
		if previous.size()>2:previous.pop_back()
		var snapshot:=t.tasks.news.save()
		t.tasks.choices(t)
		t.tasks.check(t)
		check(t.tasks.news.save()==snapshot,"browsing cannot reroll")
		if d in [7,15,30,42,77]:
			var title:String=sample[0].title
			var owner:String=sample[0].who
			save_load()
			check(t.tasks.news.daily[0].title==title and t.tasks.news.daily[0].who==owner,"same notice after reload")
	print("CHECK rotation ",pupils.size()," students ",offered.size()," titles ",methods.keys())
	check(pupils.size()==14 and offered.size()>=20 and methods.size()>=7,"representative rotation")

func trade():
	opening()
	var board:=t.tasks
	good(t.reserve("wheat",50))
	var stock:Array=t.farm.storage.wheat.duplicate()
	var before:int=t.items.wood
	good(board.accept(t,"Q1"))
	bad(board.contribute(t,"Q1"),"activity gate")
	good(board.contribute(t,"Q1",true))
	check(t.items.wood==before-6 and board.accepted.Q1.paid.wheat==4 and t.farm.quantity("wheat")==50,"unreserved portion only")
	check(t.farm.reserves.wheat==50,"reservation safe")
	bad(board.finish(t,"Q1"),"no duplicate or bypass")
	save_load()
	good(t.tasks.cancel(t,"Q1"))
	check(t.farm.storage.wheat==stock and t.items.wood==before and t.farm.reserves.wheat==50,"exact grades and reservation refunded")
	good(t.tasks.accept(t,"Q1"))
	good(t.tasks.contribute(t,"Q1",true))
	for d in 7:jump(6)
	check(t.day==8 and not "Q1" in t.tasks.accepted,"timed out")
	check(t.farm.storage.wheat==stock and t.items.wood==before and t.farm.reserves.wheat==50,"expiry full refund")
	good(t.tasks.accept(t,"Q8"))
	good(t.visit(A))
	check(t.tasks.accepted.Q8.earned==1,"one conversation")
	jump(6)
	good(t.visit(A))
	check(t.tasks.accepted.Q8.earned==1,"same person another day")
	good(t.visit(D))
	check(t.tasks.accepted.Q8.earned==2,"two people")
	good(t.reserve("wheat",0))
	good(t.tasks.contribute(t,"Q8"))
	check(t.tasks.news.known.tea_corner==9,"plan earned")
	bad(t.tasks.contribute(t,"Q8"),"no repeat reward")
	check(not t.amenity("tea_corner"),"no benefit until built")

func rollout():
	opening()
	assign(0,"wood",0)
	jump(9)
	good(t.tasks.accept(t,"Q1"))
	assign(0,"stone",1)
	jump(18)
	check(t.tasks.accepted.Q1.earned==1,"started before signing ignored")
	check_published()
	jump(6)
	assign(1,"wood",0)
	jump(12)
	check(t.tasks.accepted.Q1.earned==2,"second shift")
	good(t.tasks.contribute(t,"Q1"))
	var count:=t.tasks.public_count
	check(not t.amenity("guest_board"),"pre placement")
	save_load()
	bad(t.tasks.finish(t,"Q1"),"one handover only")
	check(t.tasks.public_count==count and t.tasks.news.known.has("guest_board"),"public count")
	var id:=place("guest_board")
	check(t.amenity("guest_board"),"live effect")
	good(t.remove(id))
	check(not t.amenity("guest_board"),"stored inactive")
	good(t.move(id,t.layout.stored[id]))
	check(t.amenity("guest_board"),"placed again")
	for order in t.tasks.news.daily:
		good(t.tasks.accept(t,order.code))
		good(t.tasks.cancel(t,order.code))
	bad(t.tasks.accept(t,"W01"),"signing limit survives cancellation")
	save_load()
	bad(t.tasks.accept(t,"W01"),"signing limit persists")

func check_published():
	check(t.tasks.news.public_note.plan=="guest_board","first plan still available")

func place(kind:String) -> String:
	for y in range(104,119,3):
		for x in range(14,99,5):
			var item:=B.make(kind,"north",Vector2i(x,y))
			var proposal:=t.preview("",item)
			if not proposal.ok:continue
			var result:=t.decorate(item)
			good(result,"place "+kind)
			if result.ok:return str(result.target)
	check(false,"no site for "+kind)
	return ""

func facilities():
	opening()
	build_now("pier")
	build_block_now("commons_park")
	build_block_now("apartments")
	var port:Dictionary=t.sea.itinerary(t,"isle_00",[A],2)
	good(port)
	var initial:=t.capacity()
	var grain:=t.dining.limit(t)
	var models:=Models.new()
	for id:String in News.PROGRAMS:
		var piece:=models.spawn(root,id)
		for k in 4:
			var box:=Models.bounds(piece)
			var dims:=B.shape(id,k)
			check(box.end.x<=dims.x*.25+.0001 and box.position.x>=-dims.x*.25-.0001,"X footprint "+id+" "+str(k))
			check(box.end.z<=dims.y*.25+.0001 and box.position.z>=-dims.y*.25-.0001,"Z footprint "+id+" "+str(k))
			piece.rotation.y-=PI*.5
		piece.free()
		bad(t.decorate(B.make(id,"north",Vector2i(19,114))),"needs drawing "+id)
		t.tasks.news.known[id]=t.day
		place(id)
		check(t.amenity(id),"active "+id)
	place("grain_scale")
	place("rain_barrel")
	check(t.capacity()==initial+48 and t.dining.limit(t)==grain+1,"unique capacity bonuses")
	var changed:=t.sea.itinerary(t,"isle_00",[A],2)
	check(changed.ok and changed.capacity==port.capacity+4,"hull bonus")
	var value:=P.points(t,A,D)
	good(t.tasks.paths.take_break(t,A,D))
	check(P.points(t,A,D)==value+5,"tea corner effect")
	save_load()
	check(t.capacity()==initial+48 and t.dining.limit(t)==grain+1,"effects after load")
	var water:int=t.items.water
	for i in 9:jump(6)
	check(t.weather=="rainy" and t.items.water==water+2,"two barrels collect once")
	for i in 4:t.tasks.check(t)
	check(t.items.water==water+2,"no repeated rain reward")
	var dishes:=t.tasks.news.daily
	check(dishes.size()==2,"fresh notices after time skip")
	t.staff.auto_feed=true
	var r=t.resident(A)
	r.mood=73
	assign(0,"wood",0)
	jump(19)
	var mood:=roundi(r.mood)
	jump(22)
	check(roundi(r.mood)==mood+5,"street light bonus")
	jump(6)
	sim.rel_graph.set_affinity("player",A,35.)
	good(t.start_study(A,"营造"))
	var prior:=t.staff.xp(A,"营造")
	for i in 3:
		assign(0,"stone",0)
		jump(13)
		jump(6)
	check(t.staff.xp(A,"营造")==prior+6,"study desk graduation")

func run():
	SLOT="user://qa_bulletins.json"
	soak()
	trade()
	rollout()
	facilities()
	for name in [SLOT,SLOT+".previous",SLOT+".writing"]:
		if FileAccess.file_exists(name):DirAccess.remove_absolute(name)
	if is_instance_valid(sim):sim.free()
	print("PASS" if not errors else "FAIL"," bulletins ",tests-errors,"/",tests)
	quit(1 if errors else 0)
