extends SceneTree

## A real playthrough: from an empty purse to the harvest festival.
## No test-only grants, XP injections, weather edits or forced completion.
const Hands=preload("res://tests/Hands.gd")
const Sim=preload("res://scripts/sim/LifeSimEngine.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const S=preload("res://scripts/settlement/School.gd")
const Board=preload("res://scripts/settlement/SiteBoard.gd")
## Old targets: [48,106,74,90,246,722,914,1106,934,1224,656,1280,1624,2604].
## 0.22 health needs real early housing: two cottages are paid on day 2 and
## day 3 with ordinary wood, stone and points (200 points total). Reclaim moves
## from day-3 afternoon to day-4 morning, and the canal moves to day 5 beside
## the smeltery; income is unchanged, so every target from day 5 on is 200
## lower. Day-2/3 targets also include the real cottage outflow.
const TARGETS:=[48,6,54,10,46,522,714,906,734,1024,456,1080,1424,2404]
var campaign_file:="user://qa_starhaven_first_year.json"
## test_real_opening keeps the original bare-camp route; the shared long
## seasons use the early-housing route below.
var housed_opening:=true
var sim:Sim
var t:Town
var checks:=0
var errors:=0
var day:=1
var times:=[]
var earnings:=[]
var first_island:=""
var starter:=[]
var wheat:=[]
var roots:=[]
var peas:=[]
var current:Dictionary={}
var time_cost:=0

func _initialize():run.call_deferred()

func check(condition:bool,label:String):
	checks+=1
	if not condition:
		errors+=1
		printerr("FAIL spring ",day," ",C.clock(t.minute)," ",label)

func go(result:Dictionary,label:="") -> bool:
	check(result.get("ok",false),label+"  "+result.get("message",""))
	return result.get("ok",false)

func finish_story():
	while not t.book.unread.is_empty():
		if t.book.current.is_empty():t.book.begin()
		var limit:=30
		while not t.book.current.is_empty() and limit>0:
			t.book.next(0)
			limit-=1
		check(limit>0,"story ended")
		if limit==0:return

func roundtrip():
	var tally:=[t.points,t.day,t.minute,t.tasks.public_count,t.joy,t.score,t.farm.count(),t.farm.ready_count(),t.staff.orders.size(),t.sea.trips]
	check(sim.save_to_file(campaign_file),"write")
	check(sim.load_from_file(campaign_file),"read")
	t=sim.township
	check(tally==[t.points,t.day,t.minute,t.tasks.public_count,t.joy,t.score,t.farm.count(),t.farm.ready_count(),t.staff.orders.size(),t.sea.trips],"no state lost in restore")

func assign(n:int,job:String,half:int,target:="",crop:="wheat",count:=0) -> void:
	var id:String=t.staff.roster[n]
	var opts:={"job":job,"target":target,"group":target if target!="" else "garden","crop":crop,"count":count}
	go(t.staff.assign(t,id,t.day,half,opts),"%s  %s"%[C.name_of(id),job])

func plant(ids:Array,crop:="wheat"):
	if not ids.is_empty():go(Hands.play(t,ids,"sow",crop),"sow "+crop)

func harvest(ids:Array):
	if not ids.is_empty():go(Hands.play(t,ids,"harvest"),"harvest "+str(ids.size()))

func water(ids:Array):
	for id:String in ids:
		if t.manual_quote([id],"water").ok:go(t.manual_one(id,"water"),"water")

func sell(crop:="wheat",keep:=0):
	var amount:=t.farm.available(crop)-keep
	if amount>0:go(t.offer(crop,amount),"sell "+crop)

func until(hour:int):
	if t.minute<hour*60:sim.jump_to_hour(hour)

func morning():
	if day==1:
		for i in 4:assign(i,["wood","stone","stone","wood"][i],0)
		assign(1,"water",1)
		assign(3,"stone",1)
		harvest(["plot0"])
		sell()
		go(t.build("kitchen"))
		water(["plot2"])
		until(9)
		harvest(["plot1","plot2"])
		go(t.tasks.accept(t,"W01"))
		go(t.tasks.contribute(t,"W01"))
		go(t.cook("carrot"))
		sell()
		plant(starter)
		water(["plot4","plot5"])
		return
	harvest(starter)
	if day>=5 and day<9:harvest(wheat)
	if day>=6 and day%2==0:harvest(roots+peas)
	if day>=5 and day%2==0:
		sell("carrot")
		sell("bean")
	if day==11:
		go(t.tasks.accept(t,"P01"))
		go(t.tasks.contribute(t,"P01"))
	go(t.cook("wheat"))
	sell("wheat",2 if day==10 else 0)
	check(t.minute<480,"sufficient time for AM registration")
	match day:
		2:
			go(t.build("well"))
			if housed_opening:
				var c1r:=t.build("cottage",Board.make("cottage",Board.HOME,Vector2i(24,-17)))
				go(c1r,"build cottage 1")
				assign(0,"construct",0,"well")
				assign(1,"construct",0,str(c1r.get("target","")))
				assign(2,"copper",0)
				assign(3,"wood",0)
				assign(0,"stone",1)
				assign(1,"water",1)
			else:
				assign(0,"construct",0,"well")
				assign(2,"copper",0)
				assign(3,"wood",0)
				assign(0,"stone",1)
				assign(1,"water",1)
		3:
			if housed_opening:
				var c2r:=t.build("cottage",Board.make("cottage",Board.HOME,Vector2i(25,1)))
				go(c2r,"build cottage 2")
				assign(0,"construct",0,str(c2r.get("target","")))
				assign(1,"water",0)
				assign(2,"copper",0)
				assign(3,"wood",0)
				assign(0,"wood",1)
				assign(1,"wood",1)
				assign(2,"water",1)
			else:
				assign(0,"wood",0)
				assign(1,"water",0)
				assign(2,"copper",0)
				assign(3,"stone",0)
				assign(1,"stone",1)
				assign(2,"wood",1)
		4:
			go(t.reclaim(0))
			assign(0,"construct",0,"field:0")
			assign(1,"water",0)
			assign(2,"copper",0)
			assign(3,"wood",0)
		# after noon on day4, reclaim completes and north plots exist
		5:
			go(t.expand("canal","n0"))
			go(t.build("smeltery",Board.make("smeltery",Board.NORTH,Vector2i(20,114))))
			assign(0,"construct",0,"canal:n0")
			assign(1,"water",0)
			assign(2,"construct",0,"smeltery")
			assign(3,"construct",0,"smeltery")
			assign(0,"wood",1)
			assign(1,"wood",1)
			assign(2,"copper",1)
			assign(3,"stone",1)
		6:
			go(t.build("shed"))
			assign(0,"construct",0,"shed")
			assign(1,"water",0)
			assign(2,"construct",0,"shed")
			assign(3,"iron",0)
			assign(1,"water",1,"n0")
			assign(2,"smelt_c",1,"","",2)
			assign(3,"stone",1)
		7:
			assign(0,"lesson",0)
			assign(1,"water",0)
			assign(2,"smelt_i",0,"","",2)
			assign(3,"stone",0)
			assign(2,"wood",1)
		8:
			assign(0,"exam",0)
			assign(1,"water",0)
			assign(2,"wood",0)
			assign(3,"stone",0)
			for i in 3:assign(i,"wood",1)
		9:
			go(t.build("pier"))
			assign(2,"construct",0,"pier")
			assign(3,"construct",0,"pier")
			assign(1,"wood",1)
			assign(2,"wood",1)
			assign(3,"stone",1)
		10:
			go(t.build("mill",Board.make("mill",Board.NORTH,Vector2i(36,114))))
			first_island=t.sea.options()[0]
			go(t.sea.book_route(t,first_island,["hina_dress"],t.day))
			assign(2,"sow",0,"n0","bean",4)
			assign(3,"sow",0,"n0","carrot",4)
			assign(2,"construct",1,"mill")
			assign(3,"construct",1,"mill")
		11:
			go(t.build("barn"))
			assign(2,"construct",0,"P01")
			assign(3,"wood",0)
			assign(2,"construct",1,"barn")
			assign(3,"construct",1,"barn")
		12:
			go(t.build("glasshouse"))
			assign(2,"construct",0,"glasshouse")
			assign(3,"construct",0,"glasshouse")
			assign(1,"wood",1)
			assign(3,"stone",1)
		13,14:
			assign(2,"wood",0)
			assign(3,"stone",0)
			assign(1,"wood",1)
			assign(2,"stone",1)
	if day==4 and housed_opening:
		plant(starter)
		until(12)
		var all:=t.farm.members("n0")
		wheat=all.slice(0,8)
		roots=all.slice(8,12)
		peas=all.slice(12,16)
		assign(0,"wood",1)
		assign(1,"water",1,"n0")
		assign(3,"stone",1)
	if day>=9:
		assign(0,"reap",0,"n0")
		assign(0,"plant",1,"n0")
		if day!=10:assign(1,"water",0)
	if t.minute+30<480 or day==10:plant(starter)

func afternoon():
	if day==1:return
	if day==10:
		until(10)
		check(t.sea.landed(),"arrival")
		roundtrip()
		go(t.sea.work(t,"repair"))
		go(t.sea.work(t,"gather"))
		finish_story()
		until(18)
		check(t.sea.trips==1,"returned")
		return
	if day>=4:
		if day<9:plant(wheat)
		if day%2==0:
			plant(roots,"bean" if day%4==2 else "carrot")
			plant(peas,"carrot" if day%4==2 else "bean")
	until(12)
	if day==3 and not housed_opening:
		go(t.reclaim(0))
		assign(0,"construct",1,"field:0")
	if day==5:assign(2,"iron",1)
	if day==6:assign(0,"lesson",1)
	if day==7:
		assign(0,"practice",1)
		assign(1,"spray4",1,"n0","",2)
	if day==8:
		for idx in 3:go(t.answer("arisu_maid",idx))
		go(t.grade_exam("arisu_maid"))
		go(t.make_tractor())
	if t.farm.plots.plot0.crop=="":plant(starter)
	until(14)
	if day in [4,7,9,14]:roundtrip()
	water(starter)
	if day>=4:water(wheat+roots+peas)

func run():
	sim=Sim.new()
	root.add_child(sim)
	sim.begin_four_seasons(838293,"星穗镇")

	t=sim.township
	finish_story()
	starter=t.farm.members("garden")
	for step in 14:
		day=t.day
		morning()
		afternoon()
		until(18)
		check(t.staff.strike.is_empty(),"no overwork")
		check(t.ledger.missed==0,"irrigation shortfall "+str(t.ledger.missed))
		if day==14:go(t.tasks.celebrate(t,0))
		sell()
		sell("carrot")
		sell("bean")
		finish_story()
		print("CHECK d",day," ",t.points," pts, tables ",t.pots," timber ",t.items.wood," stone ",t.items.stone," copper ",t.items.copper," joy ",t.joy," spray ",t.ledger.spray," min ",t.ledger.teacher," problems ",t.ledger.warnings)
		times.append(t.ledger.teacher)
		earnings.append(t.ledger.income)
		sim.jump_to_hour(6)
		check(t.points==TARGETS[day-1],"spring projected balance")
		check(t.joy==40+3*day,"happiness after supper")
		if day==14:break
		if errors>3:break
		if day in [3,5,10,12]:roundtrip()
	check(t.points>=2400,"can afford hall")
	check(t.score==72,"constructed basic buildings")
	check(t.tasks.public_count==1,"road commission")
	check(t.tractor and t.staff.drivers.size()==1,"farm equipment")
	check(t.farm.sprinklers.size()==2,"automated watering")
	check(t.sea.trips==1,"sea voyage")
	if not errors:
		day=t.day
		harvest(starter)
		go(t.cook("wheat"))
		sell()
		go(t.build("hall"))
		for i in 4:assign(i,"construct",0,"hall")
		until(12)
		finish_story()
		check(t.active("hall") and t.score==100,"harvest festival")
		check(t.tasks.milestones.size()==7,"M0 through M6")
		check(t.book.has("ST10"),"festival story")
		roundtrip()
		check(earnings.reduce(func(a,b):return a+b,0)==7510,"spring gross income")
		if not errors:after_spring()
	sim.free()
	for path in [campaign_file,campaign_file+".previous",campaign_file+".writing"]:
		if FileAccess.file_exists(path):DirAccess.remove_absolute(path)
	print("PASS" if errors==0 else "FAIL"," spring ",checks-errors,"/",checks," income ",earnings.reduce(func(a,b):return a+b,0)," work ",times.reduce(func(a,b):return a+b,0))
	quit(int(errors>0))

func after_spring():
	# Use the same slot to build a freight line, then continue through a full
	# calendar year. Every construction consumes real stock and student shifts.
	var plots:=starter+wheat+roots+peas
	harvest(wheat)
	plant(starter+wheat)
	water(plots)
	sell("wheat",18)
	night()
	harvest(plots)
	sell("bean")
	sell("carrot")
	plant_all(plots)
	go(t.build("oven",Board.make("oven",Board.NORTH,Vector2i(60,114))))
	assign(0,"construct",1,"oven")
	assign(1,"pilot",1)
	assign(3,"flour",1,"","",4)
	night()
	collect(plots)
	assign(1,"pilot",1)
	assign(3,"bread",1,"","",4)
	assign(0,"stone",1)
	assign(2,"wood",1)
	night()
	check(t.items.bread==8,"four batches in the oven")
	collect(plots)
	assign(1,"pilot",1)
	assign(3,"flour",1,"","",4)
	assign(0,"stone",1)
	assign(2,"wood",1)
	night()
	check(t.staff.level("hina_dress","航务")>=2,"navigation lessons")
	collect(plots)
	assign(1,"chart",1)
	assign(3,"bread",1,"","",4)
	assign(0,"stone",1)
	assign(2,"wood",1)
	night()
	check(t.staff.pupils.hina_dress.pilot,"pilot certificate")
	go(t.tasks.accept(t,"P03"))
	delivery("P03")
	go(t.tasks.accept(t,"P04"))
	delivery("P04")
	check(t.sea.islands[first_island].deed,"island concession")
	var jobs:=[["outpost",3],["hub",2],["skiff",2]]
	for item in jobs:
		collect(plots)
		if item[0]=="hub":go(t.build("hub"))
		else:go(t.expand(item[0],first_island if item[0]=="outpost" else ""))
		var name:String=item[0]+(":"+first_island if item[0]=="outpost" else (":" if item[0]=="skiff" else ""))
		for who in int(item[1]):assign(who,"construct",1,name)
		if item[1]==2:assign(2,"stone",1)
		assign(3,"wood",1)
		night()
	check(t.sea.islands[first_island].outpost,"warehouse")
	check(t.sea.outfitting>=1,"skiff")
	check(not t.sea.islands[first_island].warehouse.is_empty(),"warehouse accrues inventory")
	# Let the automatic service reserve the morning and afternoon itself.
	t.sea.route={"who":"hina_dress","isle":first_island,"next":t.day}
	roundtrip()
	for i in 4:
		collect(plots)
		night()
	t.sea.route={}
	check(t.sea.islands[first_island].cargo>=2,"two freight runs")
	check("7" in t.tasks.milestones,"M7")
	if errors>0:return
	if t.weather=="wind":
		collect(plots)
		night()
	middle_or_far(1)
	for i in 2:
		collect(plots)
		for j in 4:assign(j,"stone" if j<2 else "wood",1)
		night()
	for item in [["observatory",2],["cutter",3]]:
		collect(plots)
		if item[0]=="observatory":go(t.build("observatory"))
		else:go(t.expand("cutter"))
		for who in int(item[1]):assign(who,"construct",1,item[0] if item[0]=="observatory" else "cutter:")
		night()
	check(t.sea.outfitting==2,"far sea open")
	check(t.items.bread>=4,"far bread")
	for i in 7:
		if t.weather!="wind":break
		collect(plots)
		night()
	middle_or_far(2)
	print("CHECK year voyage ",t.day," XP ",t.staff.xp("hina_dress","航务")," routes ",t.sea.trips," score ",t.score," items ",t.items)
	while t.day<=56:
		if t.day%14==0:go(t.tasks.celebrate(t,0))
		collect(plots)
		if t.day%3==0:roundtrip()
		night()
	check(C.season(t.day)==0 and t.day==57,"next spring")
	check(t.sea.trips>=7 and t.tasks.milestones.size()==8,"first year progression")
	roundtrip()

func collect(plots:Array):
	day=t.day
	harvest(plots)
	plant_all(plots)

func plant_all(plots:Array):
	plant(plots)
	water(plots)
	go(t.cook("wheat"))
	sell("wheat",20)
	check(t.minute<840,"enough time left for afternoon")

func night():
	day=t.day
	until(22)
	finish_story()
	check(t.staff.strike.is_empty(),"rested students")
	check(t.ledger.warnings.is_empty(),"no blocked job "+str(t.ledger.warnings))
	sim.jump_to_hour(6)
	day=t.day

func delivery(code:String):
	if t.farm.ready_count("garden")>0:harvest(starter)
	plant(starter)
	water(starter)
	go(t.cook("wheat"))
	sell("wheat",8)
	go(t.sea.book_route(t,first_island,["hina_dress"],day,code))
	until(10)
	roundtrip()
	go(t.sea.work(t,"commission"))
	go(t.sea.work(t,"gather"))
	until(18)
	check(code in t.tasks.finished,"commission complete "+code)
	night()

func middle_or_far(depth:int):
	var target:="isle_06" if depth==1 else "isle_12"
	var d:=t.day
	go(t.sea.book_route(t,target,["hina_dress","ako_dress"],t.day))
	until(14)
	check(t.sea.landed(),"arrived "+target)
	go(t.sea.work(t,"repair"))
	go(t.sea.work(t,"gather"))
	roundtrip()
	if depth==2:
		t.skip_to(840)
		check(t.day==d+1 and not t.sea.landed() and t.sea.away(),"two-day return underway")
		roundtrip()
	until(18)
	check(t.sea.trip.is_empty() and t.sea.islands[target].repaired,"safe home")
	night()
