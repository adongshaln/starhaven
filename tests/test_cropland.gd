extends "res://tests/test_campaign.gd"

const Farm=preload("res://scripts/settlement/Cropland.gd")
const Rail=preload("res://scripts/settlement/view/FarmRails.gd")

func fingerprint() -> Array:
	return [t.items.duplicate(true),t.points,t.layout.save(),t.farm.save(),t.rotation.save(),t.minute,t.rev]

func vacant() -> void:
	for id:String in t.farm.members("garden",true):good(t.remove(id,false,true))

func start_fields():
	start()
	check(t.items.loam==12,"initial loam")
	var snapshot:=t.save()
	snapshot.items.erase("loam")
	snapshot.layout.pieces.plot0.erase("earth")
	check(Town.valid(snapshot),"old save before earthen fields")
	t.restore(sim,snapshot)
	check(t.items.loam==12 and not t.layout.pieces.plot0.has("earth"),"grant without redoing a legacy garden")
	var state:=t.farm.save()
	var stock:=t.items.duplicate()
	good(t.retrofit_fields("garden"),"switch existing garden")
	check(t.farm.save()==state and t.items==stock,"retrofit preserves crops, trial timers and reserves")
	bad(t.retrofit_fields("garden"),"no repeated retrofit")
	for i in 6:check(t.layout.pieces["plot"+str(i)].get("earth",false),"native "+str(i))
	check(not t.layout.pieces.plot7.has("earth"),"no effect on locked frames")
	check(Rail.town_rails(t,"home").size()>10,"a fenced garden")
	check(Rail.layer(t.layout.pieces.plot0,false)=="field_dry" and Rail.layer(t.layout.pieces.plot0,true)=="field_wet","paired open soils")
	save_load()
	check(t.farm.plots.plot0.ready and t.layout.pieces.plot0.get("earth",false),"preserve native marker and crop")
	good(t.manual(["plot0"],"harvest"))
	good(t.manual(["plot0"],"sow","wheat"))
	good(t.manual(["plot2"],"water"))
	jump(9)
	check(t.farm.plots.plot2.ready,"original trial continues")
	check(t.farm.plots.plot0.crop=="wheat","new seed stays")
	t.items.loam=0
	save_load()
	check(t.items.loam==0,"no refill on real zero")

func paper_plan():
	start()
	vacant()
	var p:=Farm.draft("home",Vector2i(-21,-3),3,2)
	var q:=t.preview("",p)
	check(q.get("survey_ok",false) and not q.ok and q.price.wood==2,"bare terrain and budget are distinct")
	var before:=fingerprint()
	bad(t.decorate(p),"not enough fence wood")
	check(fingerprint()==before,"over-budget transaction unchanged")
	t.items.wood=2
	t.items.loam=0
	before=fingerprint()
	q=t.preview("",p)
	good(q,"contiguous field")
	check(fingerprint()==before,"no IDs, stock or soil consumed on preview")
	check(q.total==6 and q.count==180 and q.plots.size()==6,"full six-bed area")
	var rect:=B.bounds(p)
	check(rect.size==Vector2i(18,10),"site size")
	var panels:=Rail.poses(q.sites)
	check(panels.size()==44,"only outside rails with walking strips")
	var r:=t.decorate(p)
	good(r,"circle garden")
	if not r.ok:return
	check(t.items.wood==0 and t.items.loam==0,"only fence wood spent")
	check(t.farm.members("garden").size()==6,"six separate beds")
	for id:String in r.targets:
		var site:Dictionary=t.layout.pieces[id]
		check(site.earth and rect.encloses(B.bounds(site)),"bounded tilled strip")
		check(t.layout.item_at("home",B.bounds(site).get_center())==id,"world addressing")
	before=fingerprint()
	bad(t.decorate(p),"duplicate foundation")
	check(fingerprint()==before,"no spending again")
	good(Hands.play(t,r.targets,"sow","wheat"))
	good(Hands.play(t,r.targets,"water"))
	jump(6)
	check(t.farm.ready_count("garden")==6,"watering + harvest clock")
	save_load()
	check(t.farm.ready_count("garden")==6 and Rail.town_rails(t,"home").size()>0,"field, fence, growth persist")
	good(Hands.play(t,r.targets,"harvest"))
	var cut:String=r.targets[1]
	good(t.remove(cut))
	check(t.layout.stored[cut].earth and t.layout.item_at("home",Vector2i(-13,-1))=="","pack one without orphaned obstacles")
	good(t.move(cut,t.layout.stored[cut]))
	check(t.layout.pieces[cut].earth and t.items.loam==0,"bare restoration no fill")

func terrain():
	start()
	boost()
	vacant()
	var base:=Vector2i(-21,-3)
	var p:=Farm.draft("home",base,2,2)
	var rock:=Farm.draft("home",Vector2i(32,-4),1,1)
	bad(t.preview("",rock),"rock is not topsoil")
	bad(t.decorate(rock),"cannot directly till rock")
	var frame:=B.make("soil","home",Vector2i(34,-3))
	var fill:=int(t.items.loam)
	var put:=t.decorate(frame)
	good(put,"raised over rock")
	if put.ok:
		check(t.items.loam==fill-6,"fill rock bed once")
		good(t.remove(put.target,false))
	var fixed:=t.layout.ground_key("home",base)
	t.layout.improved[fixed]=3
	bad(t.preview("",p),"even one reinforced square invalidates the field")
	good(t.preview("",B.make("soil","home",base)),"frame on reinforcement")
	t.layout.improved.clear()
	var last:=base+Vector2i(11,9)
	var tile:=t.decorate(B.make("tile","home",last))
	good(tile)
	var snapshot:=fingerprint()
	var estimate:=t.preview("",p)
	bad(estimate,"single covered cell")
	check(last in estimate.bad and estimate.bad[last].contains("预制"),"mark exact cell")
	bad(t.decorate(p),"no partial field on paved soil")
	check(snapshot==fingerprint(),"mixed area atomic")
	var dst:=B.make("soil","home",last-Vector2i(5,4))
	dst.earth=true
	t.items.loam=5
	bad(t.decorate(dst),"no flag forgery or overdraft")
	t.items.loam=6
	put=t.decorate(dst)
	good(put,"frame over pavement")
	if put.ok:
		check(t.items.loam==0 and not t.layout.pieces[put.target].has("earth"),"only genuine fills")
		check(t.layout.item_at("home",last,true)==tile.target,"road layer preserved")
		good(t.remove(put.target,true))
		save_load()
		good(t.move(put.target,dst))
		check(t.items.loam==0,"paid prefab moves without duplicate charge")
		good(t.remove(put.target,false))
		check(t.layout.item_at("home",last)==tile.target,"road comes back")
	for kind in ["soil","cropland"]:
		for pos in [Vector2i(18,-10),Vector2i(-4,-3),Vector2i(-30,-18)]:
			var test:=Farm.draft("home",pos,1,1) if kind=="cropland" else B.make(kind,"home",pos)
			bad(t.decorate(test),kind+" still obeys water, altar and bounds")
	var invalid:=Farm.draft("north",Vector2i(-103,57),4,4)
	bad(t.decorate(invalid),"northern plot still needs clearing")
	invalid.cols=99
	bad(t.decorate(invalid),"oversized plan")
	invalid.cols=0
	bad(t.decorate(invalid),"empty plan")

func relocate():
	start()
	boost()
	good(t.retrofit_fields("garden"))
	var target:Dictionary=t.layout.pieces.plot3.duplicate()
	var tile:=B.make("tile","home",Vector2i(target.x+1,target.y+1))
	good(t.remove("plot3"))
	good(t.decorate(tile))
	t.items.loam=5
	var old:=fingerprint()
	bad(t.move("plot3",target),"storage does not remove fill requirement")
	bad(t.renovate({"plot3":target}),"batch does not bypass material cost")
	check(fingerprint()==old,"zero side effects on missing fill")
	t.items.loam=6
	var bill:=t.plan_edit({"plot3":target})
	good(bill)
	check(bill.loam==6,"same charge in preview")
	good(t.renovate({"plot3":target}))
	check(t.items.loam==0 and not t.layout.pieces.plot3.has("earth"),"filled once")
	bad(t.retrofit_fields("garden"),"mixed floor cannot be retrofitted")
	check(t.layout.pieces.plot4.earth,"failed change leaves original")
	var other:Dictionary=t.layout.pieces.plot5.duplicate()
	good(t.remove("plot5"))
	good(t.decorate(B.make("tile","home",Vector2i(other.x,other.y))))
	t.items.loam=6
	good(t.move("plot5",other))
	check(t.items.loam==0 and not t.layout.pieces.plot5.has("earth"),"individual moves also charge")
	save_load()
	check(not t.layout.pieces.plot5.has("earth") and t.layout.pieces.plot0.earth,"mixed terrains survive load")

func supplies():
	start()
	t.items.loam=0
	bad(t.order_loam(),"unaffordable bag")
	t.points=24
	bad(t.order_loam(0),"no zero purchase")
	bad(t.order_loam(17),"no oversize purchase")
	good(t.order_loam(2))
	check(t.points==0 and t.items.loam==12 and t.ledger.spent==24,"buy once")
	t.flags.offered=1
	good(t.enter_mine("copper"))
	good(t.mine_action("left"))
	good(t.mine_action("right"))
	good(t.mine_action("detour"))
	bad(t.mine_action("detour"),"no double ore")
	check(t.items.loam==12,"mine cargo has not returned")
	good(t.mine_action("return"))
	check(t.items.loam==18,"one extra bag from detour")
	boost()
	build_now("kitchen")
	build_now("well")
	var prior:=int(t.items.loam)
	lot_now()
	check(t.items.loam==prior+6,"reclamation salvages fill")
	for id in t.farm.members("n0"):check(t.layout.pieces[id].get("earth",false),"open plot "+id)
	good(t.renovate({},t.farm.members("n0")))
	var base:=B.lot_origin(0)
	var big:=Farm.draft("north",base+Vector2i(4,5),4,4)
	var cross:=Farm.draft("north",base+Vector2i(21,5),4,4)
	bad(t.decorate(cross),"cannot spill into neighbor")
	for turn in 4:
		big.turn=turn
		var q:=t.preview("",big)
		good(q,"north turn "+str(turn))
		check(q.total==16 and q.count==480,"all cells measured")
		var slots:={}
		for choice:Dictionary in q.plots.values():slots[choice.index]=true
		check(slots.size()==16,"distinct arable addresses")
	good(t.decorate(big),"whole new north field")
	check(t.farm.members("n0").size()==16,"real 16 beds")
	save_load()
	check(t.farm.members("n0").size()==16,"full field reload")

const Water=preload("res://scripts/settlement/WaterGrid.gd")
func dense_routes():
	for turn in 2:
		start()
		boost()
		build_now("kitchen")
		build_now("well")
		good(t.reclaim(0,turn,true))
		save_load()
		check(t.projects["field:0"].get("dense",false),"pending land style saved")
		t.projects["field:0"].remaining=0
		good(t.complete_project("field:0"))
		build_now("shed")
		build_now("smeltery")
		good(t.make_tractor())
		good(t.expand("canal","n0"))
		t.projects["canal:n0"].remaining=0
		good(t.complete_project("canal:n0"))
		var ids:=t.farm.members("n0")
		var first:=B.bounds(t.layout.pieces[ids[0]])
		var last:=B.bounds(t.layout.pieces[ids[15]])
		check(first.merge(last).get_area()==480,"no gaps in dense plot")
		var drive:=t.road_plan("n0")
		good(drive,"four-by-four tractor route")
		if drive.ok:
			check(drive.n==16,"all tractor rows accessible")
			var path:=preload("res://scripts/settlement/DrivePath.gd").new()
			path.build(drive.drive)
			var gates:=[]
			Rail.town_rails(t,"north",gates,path)
			var crossings:=gates.filter(func(g):return g.vehicle)
			check(not crossings.is_empty(),"open gates for the swept tractor width")
			if crossings:
				var g:Dictionary=crossings[0]
				var up:=Rail.transform(g)
				g.amount=1.
				check(up.origin.y-Rail.transform(g).origin.y>.95,"retract the complete panel")
		for config in [["spray4",false],["spray8",false],["spray8",true],["spray16",false]]:
			var kind:String=config[0]
			var option:bool=config[1]
			t.farm.sprinklers.clear()
			for point:Vector2i in Water.slots("n0",kind,option):
				var unit:=Water.unit("n0",kind,point,option,t.day)
				t.farm.sprinklers.append(unit)
				check(Water.inlet_issue(t.layout,unit)=="","inlet on natural ground")
			var cover:=t.farm.coverage(t,t.day,"n0")
			check(cover.size()==16,"dense mode %d %s %s covers %d / 16"%[turn,kind,option,cover.size()])
		check(t.farm.morning(t)==16,"16 freshly watered in real allocator")
		var target:=B.cell(Water.center(t.farm.sprinklers[0]))
		var at:=t.layout.item_at(B.NORTH,target)
		check(at in ids,"sprinkler actually sits in a plot")
		good(t.remove(at))
		var old:Dictionary=t.layout.stored[at].duplicate()
		bad(t.decorate(old),"raised frame cannot hide a nozzle")
		good(t.move(at,old),"unframed soil can surround nozzle")
		check(t.farm.coverage(t,t.day,"n0").size()==16,"no lost irrigation after restoring")
		save_load()
		check(t.farm.coverage(t,t.day,"n0").size()==16,"restored dense plumbing")

const Survey=preload("res://scripts/settlement/FarmSurvey.gd")
func drag_bounds():
	var anchor:=Vector2i(-24,13)
	for turn in 4:
		var unit:=B.shape("soil",turn)
		for sign_x in [-1,1]:
			for sign_z in [-1,1]:
				var direction:=Vector2i(sign_x,sign_z)
				for extent:Vector2i in [Vector2i.ZERO,unit-Vector2i.ONE,unit,unit*Vector2i(2,3),unit*4-Vector2i.ONE,unit*17]:
					var end:=anchor+extent*direction
					var proposal:=Farm.enclose("north",anchor,end,turn)
					var box:=B.bounds(proposal)
					check(Farm.valid(proposal) and box.has_point(anchor),"fixed corner "+str([turn,extent,direction]))
					check(box.size==Vector2i(mini(4,1+floori(float(extent.x)/unit.x)),mini(4,1+floori(float(extent.y)/unit.y)))*unit,"snap to whole beds")
					if extent.x<unit.x*4 and extent.y<unit.y*4:check(box.has_point(end),"inclusive endpoint")
					else:check(proposal.cols*proposal.rows==16 and Farm.cost(proposal).wood==4,"clamp max bill")
					check(Farm.split(proposal).size()==box.get_area()/30,"rotated quantity")

func extra_land():
	start()
	var before:=fingerprint()
	var finder:=Survey.new()
	var fields:=Farm.draft("home",Vector2i(-21,-3))
	var first:=finder.find(t,fields,"garden",true)
	check(not first.is_empty(),"found extra natural lots")
	if not first:return
	var q:=t.preview("",first)
	check(q.get("survey_ok",false) and q.total>=2 and q.group in B.BANKS,"free land beyond original garden")
	var spread:=Water.trial_sprayers(t.layout,q)
	check(spread.usable and spread.covered.size()==q.total,"starter beds can be served by small sprinklers")
	var next:=finder.find(t,first)
	check(next and not B.bounds(first).intersects(B.bounds(next)),"suggest different usable ground")
	var frame:=Survey.new().find(t,B.make("soil","home",Vector2i(-21,-3)),"garden",true)
	check(frame and t.preview("",frame).ok and t.preview("",frame).bed.group in B.BANKS,"frame extras")
	check(before==fingerprint(),"site matching does not mutate farm")
	t.items.wood=1
	var build:=t.decorate(first)
	good(build,"grow outside garden")
	if not build.ok:return
	var group:String=build.group
	check(t.farm.members("garden").size()==6 and t.farm.members(group).size()==2,"independent home parcels")
	good(t.rotation.set_plan(t,[group],["wheat","carrot"]))
	good(Hands.play(t,build.targets,"calendar"))
	for id in build.targets:check(t.farm.plots[id].crop=="wheat","calendar on extension")
	good(t.staff.assign(t,"hina_dress",1,1,{"job":"water","group":group}))
	save_load()
	check(t.farm.members(group).size()==2 and group in t.rotation.plans,"parcel and calendar roundtrip")
	jump(18.)
	for id in build.targets:check(t.farm.plots[id].wet,"student serves "+id)
	jump(6.)
	check(t.farm.ready_count(group)==2,"two additional harvests")
	good(Hands.play(t,t.farm.members(group),"harvest"))
	boost()
	build_now("kitchen")
	build_now("well")
	var unit:=Water.unit(group,"spray16",Vector2i.ZERO,false,t.day)
	check(Water.inlet_issue(t.layout,unit)=="","valid tap")
	t.farm.sprinklers.append(unit)
	var small:=[]
	for here:Vector2i in Water.slots(group,"spray4",false):
		var nozzle:=Water.unit(group,"spray4",here,false,t.day)
		if Water.inlet_issue(t.layout,nozzle)=="":small.append(nozzle)
	check(Water.distribute(t,small,t.day).ids.size()==spread.covered.size(),"first small nozzle survey matches live coverage")
	var cov:=t.farm.coverage(t,t.day,group)
	check(cov.size()==2,"support bank irrigation")
	t.tasks.milestones["3"]=t.day
	var plan:=t.office.defaults(t,group)
	good(t.office.sign_on(t,plan))
	save_load()
	check(group in t.office.settings.groups and t.farm.coverage(t,t.day,group).size()==2,"shared farm and hardware restored")
	check(t.farm.network_capacity(t,group)==t.farm.network_capacity(t,"garden"),"same well budget")
	good(t.decorate(B.make("soil","home",Vector2i(34,-3))),"frame above rock with full original garden")
	check(t.farm.members("lower").size()+t.farm.members("upper").size()==1,"east plots separate")
	start()
	var wide:=Farm.draft("home",Vector2i(-25,-18),4,4)
	check(Survey.new().find(t,wide).is_empty(),"manual size stays fixed")
	var valid:=t.save()
	valid.layout.pieces.plot1.bank="nonexistent"
	check(not Town.valid(valid),"invalid home address rejected")

func run():
	SLOT="user://qa_cropland_slot.json"
	drag_bounds()
	start_fields()
	paper_plan()
	terrain()
	relocate()
	supplies()
	dense_routes()
	extra_land()
	if is_instance_valid(sim):sim.free()
	for ext in ["",".previous",".writing"]:
		if FileAccess.file_exists(SLOT+ext):DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT+ext))
	print("PASS" if not errors else "FAIL"," cropland ",tests-errors,"/",tests)
	quit(int(errors>0))
