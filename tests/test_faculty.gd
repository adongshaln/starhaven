extends "res://tests/test_cohort.gd"

## Fourth year follows the same calendar and inventory as the first three.
## No scenario grants. Work from the real skill mix left by those seasons.
const Games=preload("res://scripts/settlement/ClubTable.gd")
const Classes=preload("res://scripts/settlement/OpenLessons.gd")
const FRESHMAN:="yuuka_pajama"
const GARDENER:="midori_maid"
const FACULTY:={"营造":0,"农艺":4,"水利":1,"机械":0,"矿务":0,"料理":3,"商贸":2,"航务":1}
var first_term:=[]
var cargo_days:=0

func _initialize():
	campaign_file="user://qa_starhaven_faculty.json"
	run.call_deferred()

func specialists(n:int) -> void:
	if n<=7:assign(0,"copper",0)
	elif n<=20:assign(0,"reap",0,"n0")
	if n<=8:assign(1,"seminar",0,"river_wheel")
	elif n<=17:assign(1,"seminar",0,"signal_house")
	if not Market.held_on(day):
		go(t.staff.assign(t,t.staff.roster[2],day,0,{"job":"packing","index":0}),"packing")
		cargo_days+=1
	if n<=20:
		var baking:bool=n in [5,10,12,14,17,19]
		assign(3,"bread" if baking else "flour",0,"","",3 if baking else 1)
	if n<=25:assign(4,"harvest",0,"garden")

func gathering(n:int) -> void:
	var which:String=t.club.NIGHTS.keys()[(n-1)%4]
	var game:=Games.new()
	game.begin(which,t.sea.world_seed,day)
	for i in 42:
		if game.done:break
		for key in game.hint():game.press(key)
	if not game.done:check(false,"finish actual "+which);return
	go(t.club.settle(t,which,t.club.suggestion(t,which),game.rating(),game.score_text()),"evening game")

func practicum(skill:String):
	match skill:
		"营造":assign(5,"wood",0)
		"农艺":assign(5,"harvest",0,"garden")
		"水利":
			var glass:=t.farm.members("glass")
			plant(glass.slice(0,2))
			assign(5,"water",0,"glass")
		"机械":assign(5,"practice",0)
		"矿务":assign(5,"iron",0)
		"料理":assign(5,"flour",0,"","",1)
		"商贸":go(t.staff.assign(t,FRESHMAN,day,0,{"job":"packing","index":0}),"graduate with commercial sale")
		"航务":go(t.sea.book_route(t,first_island,[FRESHMAN],day),"first independent voyage")

func school_year() -> void:
	check(t.day==169 and t.minute==360,"earned fourth spring")
	go(t.invite(GARDENER))
	go(t.invite(FRESHMAN))
	var plots:=t.farm.members("n0").slice(0,8)
	for n in range(1,57):
		day=t.day
		var topic:=""
		if n<=26:specialists(n)
		elif n<=42:
			topic=FACULTY.keys()[int((n-27)/2)]
			if n%2==1:
				var teacher:String=t.staff.roster[FACULTY[topic]]
				go(t.lessons.plan(t,topic,teacher,FRESHMAN,day,0,true),topic+" paired booking")
				first_term.append([day,topic,teacher])
			else:practicum(topic)
		if errors:break
		until(10)
		if n in [4,18,27,37,40,42]:roundtrip()
		until(12)
		if n!=42:
			harvest(garden.filter(func(id):return t.farm.plots[id].ready))
			if n!=41:
				plant(garden)
				water(garden)
			if n>=7 and n<20:
				plant(plots)
				water(plots)
		until(18)
		if topic!="":
			var p:Dictionary=t.lessons.projects.get(topic,{})
			check(not p.is_empty() and p.pupil==FRESHMAN,"entered project "+topic)
			if p.is_empty():break
			if n%2:
				for i in Classes.QUESTIONS:
					var q:=t.lessons.question(topic)
					if q.is_empty():check(false,"missing question");break
					go(t.lessons.answer(t,topic,i,q.right))
					if i==0 and n%4==1:roundtrip()
			else:
				go(t.lessons.sign(t,topic),"graduate "+topic)
				check(t.lessons.earned(topic,FRESHMAN),"signed diploma")
				check(not t.staff.pupils[FRESHMAN].cert and not t.staff.pupils[FRESHMAN].pilot,"credentials remain personal")
		go(t.cook("wheat"))
		sell("wheat",42)
		if n<=12:gathering(n)
		if n==12:
			for who in t.staff.roster:
				if t.club.ready(t,who):go(t.club.fit(t,who))
		if n%7==0 or n==26 or errors:
			var ranks:={}
			for key in FACULTY:ranks[key]=t.staff.xp(t.staff.roster[FACULTY[key]],key)
			print("CHECK faculty ",n," ",ranks,"  orders ",t.counter.count,"  bread ",t.items.bread,"  wheat ",t.farm.quantity("wheat"),"  lessons ",t.lessons.graduates()," warnings ",t.ledger.warnings)
		if n%9==0:roundtrip()
		night()
		if errors:break
	if errors:return
	roundtrip()
	check(t.day==225 and t.joy>=75 and not t.staff.strike,"fifth spring with rested class")
	check(t.counter.count==cargo_days+1,"no duplicates across market days")
	check(t.lessons.diplomas.size()==8 and t.lessons.graduates()==8 and t.book.has("open/all"),"all eight earned")
	check(t.club.best.size()==4 and t.club.count==12 and t.club.furniture.size()>=4,"real after-school budget")
	check(t.farm.count()<=t.capacity() and t.points>0,"inventory and bank book intact")
	print("CHECK earned courses ",first_term,"  balance ",t.points,"  joy ",t.joy,"  club ",t.club.count,"  revenue ",t.counter.revenue)

func after_spring():
	super()
	if not errors:school_year()
