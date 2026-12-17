extends "res://tests/test_campaign.gd"
const G=preload("res://scripts/settlement/Orchard.gd")
const Guard=preload("res://scripts/settlement/SaveGuard.gd")
const Outlook=preload("res://scripts/settlement/Outlook.gd")
const ACTOR:="arisu_maid"
const MATE:="hina_dress"

func location(crop:String,n:int,lot:=0) -> Dictionary:
	return B.make(C.FRUIT[crop].tree,"north",B.lot_origin(lot)+Vector2i(4+5*(n%6),35+floori(n/6.)*5))

func plant(crop:String,n:int,lot:=0) -> String:
	var result:Dictionary=t.decorate(location(crop,n,lot))
	good(result,crop+" planted "+str(n))
	return result.get("target","")

func prepare():
	start()
	unlock()
	build_now("barn")
	t.sea.trips=1
	t.farm.deposit("wheat",70)
	t.weather="sunny"

func begin_day():
	if t.minute>=360.:jump(0)
	t.weather="sunny"
	jump(6)

func care(id:String,job:="water"):
	good(t.orchard.manual(t,id,job),"orchard "+str(t.day)+" "+id+" "+job)

func sites():
	start()
	bad(t.decorate(location("cherry",0)),"needs well")
	unlock()
	bad(t.decorate(location("apple",0)),"apple needs barn")
	bad(t.decorate(location("mandarin",0)),"needs first return")
	bad(t.decorate(location("peach",0,2)),"locked site")
	bad(t.decorate(B.make("apple_tree","home",Vector2i(37,10))),"stone unsuitable")
	bad(t.decorate(B.make("cherry_tree","north",Vector2i(2,111))),"no planting on facility strip")
	var pos:=location("cherry",0)
	var loc:=Vector2i(pos.x+3,pos.y+1)
	var path:=t.decorate(B.make("tile","north",loc))
	good(path)
	bad(t.decorate(pos),"tree over paving")
	good(t.remove(path.target))
	var money:=t.points
	var first:=plant("cherry",0)
	check(t.points==money-120 and t.orchard.trees.size()==1,"sapling price")
	bad(t.decorate(pos),"collision")
	bad(t.decorate(B.make("tile","north",loc)),"paving over roots")
	bad(t.decorate(B.make("peach_tree","home",Vector2i(15,-12))),"canopy across water")
	bad(t.decorate(B.make("peach_tree","home",Vector2i(34,-3))),"rocky site")
	bad(t.renovate({},[],[location("cherry",1)]),"no free trees in mass decoration")
	care(first)
	bad(t.orchard.manual(t,first,"water"),"cannot double-water")
	jump(18)
	check(t.orchard.trees[first].eligible,"wet at close")
	save_load()
	begin_day()
	check(t.orchard.trees[first].age==1 and not t.orchard.trees[first].wet,"age after midnight")
	good(t.remove(first))
	check(t.orchard.active(t).is_empty() and t.orchard.trees.has(first),"stored trees kept")
	save_load()
	begin_day()
	good(t.move(first,location("cherry",1)))
	check(t.orchard.trees[first].age==1,"stored age retained")
	begin_day()
	check(t.orchard.trees[first].age==1,"no water no growth")
	good(t.renovate({first:location("cherry",3)}))
	check(t.orchard.trees[first].age==1,"relocate")
	save_load()
	good(t.remove(first,false))
	check(not t.orchard.trees.has(first) and not t.layout.stored.has(first),"clearing a site")
	check(Guard.town(t.save()),"new data valid")
	var old:=t.save()
	old.erase("orchard")
	for fruit in C.FRUIT:old.farm.storage.erase(fruit)
	check(Guard.town(old),"older storage loads")

func bloom():
	prepare()
	var first:=plant("cherry",0)
	var second:=plant("cherry",1)
	var far:=plant("cherry",5)
	for i in 3:
		for id in [first,second,far]:care(id)
		begin_day()
	check(G.phase(t.orchard.trees[first],t.day)=="flower","blooms three watered days later")
	check(t.orchard.neighbors(t,first,true)==[second] and not t.orchard.neighbors(t,far,true),"pollination range")
	care(first,"manure")
	bad(t.orchard.manual(t,first,"manure"),"no double compost")
	care(far,"dust")
	bad(t.orchard.manual(t,far,"dust"),"no repeated pollination")
	for i in 3:
		for id in [first,second,far]:care(id)
		begin_day()
		if i==0:
			check(t.orchard.trees[first].pollinated and t.orchard.trees[second].pollinated,"same-night pollen")
			check(G.phase(t.orchard.trees[first],t.day)=="green","fruit set")
			save_load()
	check(t.orchard.stats(t).ripe==3,"three harvests ready")
	check(t.orchard.trees[first].grade==2 and t.orchard.trees[second].grade==1 and t.orchard.trees[far].grade==1,"grades from care")
	var initial:=t.farm.count()
	care(first,"harvest")
	check(t.farm.grade_count("cherry",2)==4 and t.farm.count()==initial+4,"grade and bins")
	bad(t.orchard.manual(t,first,"harvest"),"no re-harvest")
	care(far,"harvest")
	good(t.reserve("cherry",4))
	bad(t.offer("cherry",5),"reservation respected")
	var quote:=t.farm.quote("cherry",4,true)
	var bank:=t.points
	good(t.offer("cherry",4,true))
	check(t.points==bank+quote.payment and t.farm.quantity("cherry")==4 and t.farm.grade_count("cherry",1)==4,"high grades sold first")
	save_load()
	check(t.farm.reserves.cherry==4 and t.farm.sold.cherry==4 and t.orchard.records.cherry.total==8,"stock, ledger and grade records persist")
	bad(t.manual(["plot3"],"sow","apple"),"fruit is never a seed")
	var receipt:=t.pay({"cherry":3},true)
	check(t.farm.quantity("cherry")==1 and t.farm.reserves.cherry==1,"recipe reservation")
	t.refund(receipt)
	check(t.farm.quantity("cherry")==4 and t.farm.reserves.cherry==4,"rollback exact")
	t.farm.deposit("wheat",t.capacity()-t.farm.count())
	bad(t.orchard.manual(t,second,"harvest"),"overfull leaves fruit")
	check(t.orchard.trees[second].ripe==4,"fruit untouched")
	while t.day<15:begin_day()
	check(G.phase(t.orchard.trees[second],t.day)=="ripe","ripe crosses season")
	t.farm.take("wheat",10)
	care(second,"harvest")
	check(G.phase(t.orchard.trees[second],t.day)=="leaf","no out-of-season production")

func run():
	SLOT="user://qa_orchard.json"
	sites()
	bloom()
	run_year()
	resource_flow()
	duty()
	specimens()
	for path in [SLOT,SLOT+".previous",SLOT+".writing"]:
		if FileAccess.file_exists(path):DirAccess.remove_absolute(path)
	if is_instance_valid(sim):sim.free()
	print("FAIL" if errors else "PASS"," orchard ",tests-errors,"/",tests)
	quit(1 if errors else 0)

func run_year():
	prepare()
	var ids:=[]
	var soonest:={}
	t.farm.irrigated.append("n0")
	t.staff.learn(t,MATE,"水利",5)
	for i in 4:
		var crop:String=C.FRUIT.keys()[i]
		var id:=plant(crop,i)
		ids.append(id)
		soonest[id]=G.next_pick(t.orchard.trees[id],t.day)
		care(id)
		care(id,"drip")
	var receipt:={}
	for day in range(2,114):
		begin_day()
		check(t.day==day,"no skipped dates")
		for id:String in ids:
			var p:Dictionary=t.orchard.trees[id]
			var spec:Dictionary=C.FRUIT[p.crop]
			var stage:=G.phase(p,t.day)
			if p.ripe:
				if id not in receipt:
					receipt[id]=day
					check(soonest[id]==day,"earliest harvest "+id)
				check(C.season(t.day)==spec.season or (day-1)%14==0,"ripe in season or eve")
				var yield_:int=spec["yield"]+int(p.trained>0)
				check(p.ripe==yield_,"pruning increases yield")
				care(id,"harvest")
				if G.needs(p,day) and not p.wet:care(id)
			elif stage in ["winter","leaf"]:
				if not p.trained and p.age>=spec.nursery:care(id,"prune")
				check(not p.wet,"irrigation stops off-season")
			else:check(p.wet,"irrigated active plants")
		if day in [14,29,48,56,57,78,109]:save_load()
	check(t.orchard.records.size()==4,"four fruit care records")
	for id in ids:
		var p:Dictionary=t.orchard.trees[id]
		check(p.matured<=7 and p.batches>=5,"matured before second spring and harvested twice "+p.crop)
		check(p.picked==t.farm.quantity(p.crop),"no lost or duplicated fruit "+p.crop)
		check(t.farm.quantity(p.crop)==t.orchard.records[p.crop].total,"journal annual "+p.crop)

func resource_flow():
	prepare()
	var id:=plant("cherry",0)
	bad(t.orchard.manual(t,id,"drip"),"qualification")
	t.staff.learn(t,MATE,"水利",5)
	bad(t.orchard.manual(t,id,"drip"),"missing canal")
	t.farm.irrigated.append("n0")
	var before:=t.items.wood as int
	care(id,"drip")
	check(not t.orchard.trees[id].wet and before-t.items.wood==1,"drip installation consumes but does not water today")
	var W=preload("res://scripts/settlement/WaterGrid.gd")
	t.farm.sprinklers.append(W.unit("n0","spray16",Vector2i.ZERO,false,2))
	begin_day()
	check(t.ledger.spray==16 and not t.orchard.trees[id].wet,"root cannot double-use the annual quota")
	care(id)
	save_load()
	t.farm.sprinklers[0].on=false
	begin_day()
	check(t.ledger.spray==0 and t.ledger.drip==1 and t.orchard.trees[id].wet,"root receives spare quota")
	t.orchard.morning(t)
	check(t.ledger.drip==1,"no double drain on a repeated bell")
	jump(0)
	t.weather="rainy"
	jump(6)
	check(t.ledger.tree_rain==1 and t.ledger.drip==0,"rain saves drip")
	t.farm.irrigated.clear()
	begin_day()
	check(not t.orchard.trees[id].wet,"disconnected root no water")
	jump(18)
	check(t.ledger.tree_dry==1,"late watering warning")
	bad(t.orchard.manual(t,id,"water"),"water after closing")
	var at:=t.orchard.trees[id].age as int
	t.orchard.dusk(t)
	check(t.ledger.tree_dry==1 and t.orchard.trees[id].age==at,"idempotent dusk")

func duty():
	prepare()
	var ids:=[]
	t.staff.learn(t,ACTOR,"农艺",5)
	for i in 6:ids.append(plant("cherry",i))
	t.orchard.trees[ids[0]].age=3
	t.orchard.trees[ids[0]].ripe=4
	t.orchard.trees[ids[1]].age=3
	t.orchard.trees[ids[0]].grade=2
	good(t.staff.assign(t,ACTOR,t.day,0,{"job":"orchard","group":"n0"}))
	good(t.staff.assign(t,MATE,t.day,0,{"job":"orchard","group":"n0"}))
	bad(t.staff.assign(t,MATE,t.day,1,{"job":"orchard","group":"n9"}),"empty orchard group")
	var before:=t.save()
	var report:=Outlook.plan(t,t.day,t.day)
	check(report.ok and report.days[0].ledger.fruit==4 and report.days[0].ledger.tree_water==5,"estimate includes the crew")
	check(t.save()==before,"forecast is read-only")
	t.start_day()
	var primary:=t.staff.active_job(ACTOR)
	var mate:=t.staff.active_job(MATE)
	check(primary.plots.size()==5 and mate.plots.size()==1,"no duplicated workers")
	check(primary.incoming==4 and t.sea.free_bins(t)==t.capacity()-t.farm.count()-4,"jobs protect remaining capacity")
	bad(t.orchard.manual(t,ids[0],"harvest"),"worker pickup locked")
	bad(t.remove(ids[1]),"cannot store in progress")
	bad(t.move(ids[1],location("cherry",7)),"cannot move in progress")
	save_load()
	check(t.staff.field_locked(ids[1]),"locked across save")
	jump(12)
	check(t.farm.grade_count("cherry",2)==4,"worker delivers same grade")
	check(t.orchard.trees[ids[1]].pollinated,"trained helper pollinates")
	check(t.ledger.tree_water==5 and t.staff.xp(ACTOR,"农艺")>5,"labour develops skill")
	check(t.ledger.fruit==4 and t.ledger.harvest==4,"report aggregates")
	jump(18)
	check(report.days[0].ledger.tree_dry==t.ledger.tree_dry,"estimated dry matches actual")
	check(not t.staff.field_locked(ids[2]),"crew released")

func specimens():
	var Art=preload("res://scripts/settlement/view/SeasonModels.gd")
	var View=preload("res://scripts/settlement/view/OrchardView.gd")
	var models=Art.new()
	for fruit in C.FRUIT:
		for step in G.STAGES:
			if step=="winter" and fruit=="mandarin":continue
			var sample:Node3D=models.spawn(root,View.asset(fruit,step))
			for turn in 4:
				sample.rotation.y=turn*PI*.5
				var b:AABB=Art.bounds(sample)
				check(b.size.y>.88 and b.size.y<3.5,"lifelike height "+fruit+" "+step)
				check(b.position.x>=-1.25 and b.position.z>=-1.25 and b.end.x<=1.25 and b.end.z<=1.25,"canopy inside parcel "+fruit+" "+step)
			sample.free()
		var produce:Node3D=models.spawn(root,"sample_"+fruit)
		check(Art.bounds(produce).size.length()>.15,"fruit detailed sample")
		produce.free()
