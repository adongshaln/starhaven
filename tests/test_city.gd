extends "res://tests/test_campaign.gd"

const Inventory=preload("res://scripts/settlement/SiteInventory.gd")

func finish_site(kind:String,where:Dictionary={}) -> String:
	var result:=t.build(kind,where)
	good(result,kind)
	if not result.ok:return ""
	var id:String=result.target
	t.projects[id].remaining=0
	good(t.complete_project(id),kind)
	return id

func road(kind:String,x:int,y:=103) -> Dictionary:
	return B.make(kind,B.NORTH,Vector2i(x,y))

func construction() -> void:
	start()
	var p:=t.city.plan(t)
	check(p.camp==4 and p.housed==0 and p.overflow.is_empty(),"initial shelter")
	bad(t.build("cottage"),"needs food")
	var data:=t.save()
	data.version=3
	data.erase("city")
	check(Town.valid(data),"old version 3 save")
	t.restore(sim,data)
	check(t.city.plan(t).camp==4 and t.city.streak==0,"migrated shelter")
	unlock()
	var spot:=t.city.candidate(t,"apartments")
	var original:=t.save()
	var forecast:=t.city.forecast(t,"",spot)
	check(forecast.housed==4 and t.save()==original,"survey never edits town")
	bad(t.build("apartments",B.make("apartments","home",Vector2i(-2,-2))),"overlap")
	bad(t.build("cottage",spot),"wrong blueprint")
	check(t.save()==original,"rejected plans don't consume money, materials or ids")
	var project:=t.build("apartments",spot)
	good(project)
	var id:String=project.target
	check(t.points==original.points-300 and t.city.plan(t).beds==0 and not t.active(id),"site reserved, no early beds")
	bad(t.remove(id),"construction cannot be packed")
	good(t.cancel_project(id))
	check(t.points==original.points and t.items==original.items and id not in t.layout.pieces,"cancel and refund")
	var a:String=t.build("apartments",spot).target
	var b:String=t.build("bookshop").target
	assign(0,"construct",0,{"target":a})
	assign(1,"construct",0,{"target":a})
	assign(2,"construct",0,{"target":b})
	assign(3,"construct",0,{"target":b})
	jump(9)
	save_load()
	check(t.city.plan(t).beds==0 and a in t.projects,"load unfinished")
	jump(12)
	p=t.city.plan(t)
	check(t.active(a) and t.active(b) and p.beds==4 and p.covered==4,"real construction and service")
	check(Inventory.section(a,"apartments")==0,"residences are facilities")
	var who:String=t.staff.roster[0]
	jump(19)
	check(t.city.site_for(t,who)==b,"walk to booked recreation")
	var person=t.resident(who)
	person.mood=43
	person.stress=33
	jump(20)
	check(person.mood==47 and person.stress==30 and t.city.visits[who].attend,"real visit gives relief")
	save_load()
	var before:=t.staff.state_of(t.resident(who))
	t.city.evening(t)
	check(t.staff.state_of(t.resident(who))==before,"no repeat effect on load")
	jump(21)
	check(t.city.site_for(t,who)==a,"return to assigned front door")
	jump(22)
	check(t.city.last.guests==4 and t.city.streak==0,"skipped dinner blocks town")
	check(t.city.recovery(t,who,t.day).x==5,"home rest")
	t.resident(who).energy=10
	jump(6)
	check(t.resident(who).energy==65,"home bonus applied at dawn")

func housing() -> void:
	start()
	unlock()
	good(t.invite("shiroko_riding"))
	check(t.city.plan(t).overflow==["shiroko_riding"],"roster preserved on shortage")
	jump(22)
	check(t.city.recovery(t,"shiroko_riding",1).x==-10,"borrowing a bed")
	var a:=finish_site("cottage",road("cottage",31))
	var b:=finish_site("cottage",road("cottage",42))
	var who:String=t.staff.roster[0]
	var guest:String=t.staff.roster[4]
	var roommate:String=t.staff.roster[1]
	good(t.city.assign(t,guest,a,who))
	check(t.city.plan(t).address[who]=="hall" and t.city.plan(t).address[roommate]==a,"from camp swap the named resident only")
	save_load()
	check(t.city.plan(t).address[who]=="hall" and t.city.plan(t).address[roommate]==a,"camp exchange survives load")
	good(t.city.assign(t,who,a,guest))
	var other:String=t.staff.roster[2]
	check(a!=b and t.city.plan(t).camp==1,"multiple lots of same blueprint")
	bad(t.city.assign(t,who,b),"full needs named exchange")
	good(t.city.assign(t,who,b,other))
	save_load()
	check(t.city.plan(t).address[who]==b and t.city.plan(t).address[other]==a,"swap persists")
	var invalid:=t.save()
	invalid.city.preferred[who]="altar"
	check(not Town.valid(invalid),"reject invalid home")
	invalid=t.save()
	invalid.city.order=[who,who]
	check(not Town.valid(invalid),"reject duplicate housing priorities")
	invalid=t.save()
	invalid.city.last.rest[who]=4
	check(not Town.valid(invalid),"reject invalid night")
	invalid=t.save()
	invalid.city.streak=3
	check(not Town.valid(invalid),"no forged streak")
	var site:Dictionary=t.layout.pieces[b].duplicate()
	good(t.remove(b))
	check(t.city.plan(t).beds==2 and t.city.plan(t).address[who]!=b,"packing rehouses")
	save_load()
	good(t.move(b,site))
	check(t.city.plan(t).address[who]==b,"reservation follows stored site")
	good(t.move(b,road("cottage",53)))
	check(t.city.plan(t).address[who]==b,"reservation survives move")
	good(t.remove(b,false))
	check(who not in t.city.preferred and t.staff.roster.size()==5,"demolition clears reservation only")
	build_now("dorm")
	var beds:int=t.city.plan(t).beds
	check(beds==4,"existing dorm counts")
	t.modules.beds=1
	check(t.city.plan(t).beds==6,"modules also add beds")
	save_load()

func streets() -> void:
	start()
	unlock()
	var a:=finish_site("apartments",road("apartments",31))
	var park:=finish_site("commons_park",road("commons_park",61,104))
	var p:=t.city.plan(t)
	check(p.covered==0,"outside park budget")
	for x in range(36,49):good(t.decorate(road("tile",x,111)),"pave")
	p=t.city.plan(t)
	check(p.covered==4 and p.minutes.get(t.staff.roster[0],0)==47,"paved section shortens route")
	t.weather="snow"
	check(t.city.plan(t).covered==2 and t.city.plan(t).seats==2,"snow halves outdoor capacity")
	t.weather="sunny"
	var before:=t.city.plan(t)
	var moved:=t.city.forecast(t,a,road("apartments",-57))
	check(moved.covered==0 and before.covered==4,"preview move and live plan isolated")
	good(t.move(park,road("commons_park",85)))
	check(t.city.plan(t).covered==0,"moved out of range")
	good(t.move(park,t.city.candidate(t,"commons_park")))
	check(t.city.plan(t).covered==0,"no invented cross-map walking")
	var book:=finish_site("bookshop",road("bookshop",52))
	check(t.city.plan(t).covered==4,"indoor service")
	good(t.remove(book))
	jump(20)
	good(t.move(book,road("bookshop",52)))
	jump(22)
	check(t.city.streak==0 and t.city.last.guests==0,"late opening never backdates a visit")
	jump(7)
	t.weather="rainy"
	var score:=t.score
	for i in 3:
		jump(22)
		check(t.city.streak==i+1,"consecutive nights")
		save_load()
		jump(7)
	check(t.city.founded_day==4 and t.score==score+8 and t.staff_limit()==6 and "8" in t.tasks.milestones,"charter and attendance")
	jump(22)
	check(t.score==score+8,"charter paid once")
	good(t.remove(a))
	check(t.city.plan(t).housed==0 and t.city.founded_day==4,"title survives service disruption")

func paving() -> void:
	start()
	unlock()
	var home:=finish_site("apartments",road("apartments",31))
	var park:=finish_site("commons_park",road("commons_park",61,104))
	var who:String=t.staff.roster[0]
	var before:=t.save()
	var q:=t.city.street(t,who,park)
	check(not q.is_empty() and q.minutes>q.limit and q.price==q.tiles.size(),"out-of-range route quote")
	check(q.route.front() in B.doors(t.layout.pieces[home]) and q.route.back() in B.doors(t.layout.pieces[park]),"route joins doors")
	check(t.save()==before,"looking at a street doesn't spend or pave")
	var price:int=t.points
	t.points=0
	bad(t.city.pave(t,q),"check funds first")
	check(t.layout.save()==before.layout,"no partial job")
	t.points=price
	var wrong:=q.duplicate(true)
	wrong.price=0
	bad(t.city.pave(t,wrong),"reject stale quote")
	good(t.city.pave(t,q))
	check(t.points==price-q.price and t.city.plan(t).covered==4,"paved shortcut brings facility into reach")
	var after:=t.city.street(t,who,park)
	check(after.minutes==q.minutes-q.tiles.size() and after.minutes==t.city.plan(t).minutes[who],"charged time matches service distance")
	bad(t.city.pave(t,q),"old quote cannot be paid twice")
	save_load()
	check(t.city.street(t,who,park).tiles.is_empty(),"pavement persists")
	for cell in q.tiles:
		var id:String=t.layout.item_at(q.zone,cell,true)
		check(id!="" and t.layout.pieces[id].kind=="tile","each tile can be managed")
	good(t.remove(t.layout.item_at(q.zone,q.tiles[0],true)))
	check(t.city.street(t,who,park).tiles.size()==1,"one removed tile is repairable")

func matching() -> void:
	start()
	unlock()
	finish_site("cottage",road("cottage",42))
	finish_site("cottage",road("cottage",64))
	var near:=finish_site("commons_park",road("commons_park",53,104))
	var far:=finish_site("commons_park",road("commons_park",28,104))
	t.weather="rainy"
	var p:=t.city.plan(t)
	check(p.covered==4 and p.venues[near].people.size()==2 and p.venues[far].people.size()==2,"reroute to fill both parks")
	good(t.remove(far))
	var first:String=t.staff.roster[0]
	t.staff.pupils[first].stop=true
	check(first not in t.city.plan(t).destinations,"on leave cannot take a scarce recreation seat")
	t.staff.pupils[first].stop=false
	var served:Array=t.city.plan(t).destinations.keys()
	check(served.size()==2,"no overbooking")
	jump(7)
	t.weather="rainy"
	check(served!=t.city.plan(t).destinations.keys(),"limited places rotate")
	build_now("mill")
	var cafe:=finish_site("cafe",road("cafe",31))
	check(t.city.plan(t).venues[cafe].capacity==6,"cafe open")
	good(t.remove("kitchen"))
	check(t.city.plan(t).venues[cafe].capacity==0,"no food supply")

## A complete route using the normal opening balances, one plot per
## teacher action, actual work shifts and one meal per day.
func from_camp() -> void:
	start()
	for i in 4:assign(i,"wood" if i%2 else "stone",0)
	assign(1,"water",1)
	good(t.manual(["plot0"],"harvest"))
	good(t.offer("wheat",3))
	good(t.build("kitchen"))
	good(t.manual(["plot2"],"water"))
	jump(9)
	good(Hands.play(t,["plot1","plot2"],"harvest"))
	good(t.tasks.accept(t,"W01"))
	good(t.tasks.contribute(t,"W01"))
	good(t.cook("carrot"))
	good(t.offer("wheat",3))
	var garden:=t.farm.members("garden")
	good(Hands.play(t,garden,"sow","wheat"))
	good(Hands.play(t,["plot4","plot5"],"water"))
	for d in range(2,7):
		jump(6)
		check(t.farm.ready_count()==6,"wheat crop on day "+str(d))
		good(Hands.play(t,garden,"harvest"))
		good(t.cook("wheat"))
		good(t.offer("wheat",t.farm.available("wheat")))
		if d==2:
			good(t.build("well"))
			assign(0,"construct",0,{"target":"well"})
			for i in range(1,4):assign(i,"wood",0)
		good(Hands.play(t,garden,"sow","wheat"))
		good(Hands.play(t,garden,"water"))
		jump(12)
		if d<=4:
			var kind:="commons_park" if d==4 else "cottage"
			var spot:=Vector2i(25,-17) if d==2 else Vector2i(35,-17) if d==3 else Vector2i(35,-6)
			var result:=t.build(kind,B.make(kind,B.HOME,spot))
			good(result,"starter street")
			if result.ok:assign(d%4,"construct",1,{"target":result.target})
		jump(18)
		if d==4:save_load()
		jump(22)
		print("Spring ",d," points ",t.points," beds ",t.city.last.housed," guests ",t.city.last.guests," streak ",t.city.streak)
	check(t.city.founded_day==6 and t.city.last.housed==4 and t.city.last.guests==4,"farm earnings support town by day six")

func run():
	SLOT="user://qa_city_life.json"
	from_camp()
	construction()
	housing()
	streets()
	paving()
	matching()
	if FileAccess.file_exists(SLOT):DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT))
	sim.free()
	print("PASS" if errors==0 else "FAIL"," city ",tests-errors,"/",tests)
	quit(errors)
