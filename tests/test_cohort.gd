extends "res://tests/test_enterprise.gd"

## Continue into the third year using the same founding pupils and bank book.
## Purchase every lot and ingredient. One shift per person per day, with real
## mining limits, licenses, meals, plant growth, weather and cross-season stock.
const LOADS:=[
	["iron","iron","stone","wood"],
	["smelt_i","copper","copper","stone"],
	["smelt_c","station","station","stone"],
	["quartz","quartz","harvest","wood"],
	["quartz","quartz","harvest","stone"],
	["smelt_i","iron","harvest","wood"],
	["iron","iron","harvest","stone"],
	["smelt_i","iron","stone","wood"],
	["smelt_i","iron","stone","wood"],
	["last_steel","iron","stone","wood"],
	["copper","copper","wood","stone"],
	["smelt_c","copper","stone","wood"],
	["copper","iron","stone","flour"],
	["stone","wood","stone","bread"]]
const LEAD:={"river_wheel":1,"birch_retreat":3,"sun_nursery":2,"engine_yard":0,"reed_basin":2,"signal_house":1}
const QUEUE:=["dorm",6,"river_wheel",1,"birch_retreat",7,8,"sun_nursery",9,15,"engine_yard",12,18,"reed_basin",21,"signal_house"]
var position:=0
var outlay:=0
var spent_total:=0
var finished_third:=-1
var firsts:=[]

func _initialize():
	campaign_file="user://qa_starhaven_cohort.json"
	run.call_deferred()

func order_work(n:int) -> void:
	if n==3:go(t.build("mine_station"))
	for i in 4:
		var task:String=LOADS[n-1][i]
		match task:
			"station":assign(i,"construct",0,"mine_station")
			"last_steel":assign(i,"smelt_i",0,"","wheat",1)
			"harvest":assign(i,"harvest",0,"garden")
			_:assign(i,task,0)

func opening() -> String:
	for key:String in C.STATIONS:
		if t.active(key) and key not in t.districts.rolls:return key
	return ""

func fund_project() -> void:
	var step=QUEUE[position]
	var capital:=t.points
	if step is int:
		if not go(t.reclaim(step),"official parcel "+str(step)):return
	else:
		var at:Dictionary=B.station_site("river_wheel",6) if step=="river_wheel" else {}
		if not go(t.build(step,at),step):return
	outlay+=capital-t.points
	position+=1

func works() -> void:
	var course:=opening()
	var keep:=int(LEAD.get(course,-1))
	if not t.projects and position<QUEUE.size():fund_project()
	var project:String=t.projects.keys()[0] if t.projects else ""
	var remaining:=int(t.projects[project].remaining) if project!="" else 0
	var timber:int=t.items.wood
	var stone:int=t.items.stone
	for i in 4:
		if i==keep:continue
		if remaining>0:
			assign(i,"construct",0,project)
			remaining-=1
		elif stone<48 and (stone<=timber or timber>52):
			assign(i,"stone",0)
			stone+=5
		elif timber<63:
			assign(i,"wood",0)
			timber+=5
	if course!="":
		# Reed basin's partner is the mine station. Put it back only for that
		# required class, then store it again after the shift.
		if course=="reed_basin" and not t.active("mine_station"):
			go(t.move("mine_station",t.layout.stored.mine_station),"put mine station back for reed basin")
		assign(keep,"seminar",1,course)
		firsts.append([day,course])

func third_year():
	var capital:=t.points
	check(t.day==113 and t.layout.clearings==[0] and t.staff.roster.size()==4,"continue working farm")
	check(t.staff.pupils[t.staff.roster[0]].cert and t.staff.pupils[t.staff.roster[1]].pilot,"real licenses still valid")
	for n in range(1,57):
		day=t.day
		if n<=LOADS.size():order_work(n)
		else:works()
		if errors:break
		until(12)
		# Quartz for the two mined loads is done by noon on day 117. Storing
		# the noisy mine station afterwards is a normal player move: with
		# kitchen + mine station in the home zone, 0.22 sleep falls to light.
		if n==5:go(t.remove("mine_station",true),"store mine station after quartz")
		var standing:Array=garden.filter(func(id):return t.farm.plots[id].ready)
		harvest(standing)
		plant(garden)
		water(garden)
		check(t.minute<840,"on time for afternoon class")
		sell("wheat",25)
		until(15)
		if n%8==0 or firsts and firsts.back()[0]==t.day:roundtrip()
		until(18)
		if firsts and firsts.back()[0]==t.day:check(firsts.back()[1] in t.districts.rolls,"qualified class "+firsts.back()[1])
		if firsts and firsts.back()[0]==t.day and firsts.back()[1]=="reed_basin" and t.active("mine_station"):
			go(t.remove("mine_station",true),"store mine station after reed basin")
		go(t.cook("wheat"))
		spent_total+=int(t.ledger.spent)
		if n%7==0:print("CHECK campus ",n," cash ",t.points," stage ",position," groups ",t.layout.clearings.size()," classes ",t.districts.rolls.size()," wood ",t.items.wood," stone ",t.items.stone)
		if errors:
			print("CHECK warning ",t.ledger.warnings," items ",t.items)
			break
		if t.districts.all_done() and finished_third<0:
			finished_third=t.day
			go(t.decorate(B.make("six_paths","north",Vector2i(-29,115))))
		night()
		if errors:break
	print("CHECK stations ",firsts," initial cash ",capital," construction ",outlay," total spent ",spent_total," final ",t.points," d ",t.day)
	check(t.districts.all_done() and finished_third>=113,"six classes in one year")
	check(t.layout.clearings.size()==10 and t.joy>=75,"sustainable expansion")
	check(t.staff.level(t.staff.roster[2],"农艺")>=2,"harvest turns into specialist study")
	check(t.farm.count()<=t.capacity() and t.day==169 and t.points>0,"fourth spring with sufficient reserves")
	roundtrip()

func after_spring():
	super()
	if not errors:third_year()
