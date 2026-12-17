extends "res://tests/test_campaign.gd"

const Road=preload("res://scripts/settlement/DriveGrid.gd")
const Path=preload("res://scripts/settlement/DrivePath.gd")
const DRIVER:="arisu_maid"
const OP:={"who":DRIVER,"job":"plant","crop":"wheat","group":"n0"}

func prepare():
	start()
	unlock()
	build_now("shed")
	build_now("smeltery")
	good(t.make_tractor())
	t.staff.pupils[DRIVER].cert=true
	t.staff.drivers.append(DRIVER)

func enclosure(horizontal:int,opening:int) -> Array:
	var list:=[]
	for x in range(-108,108):
		if x>=-80 and x< -80+opening:continue
		var id:="wall"+str(x)
		t.layout.pieces[id]=B.make("fence","north",Vector2i(x,horizontal))
		list.append(id)
	t.layout.reindex()
	return list

func clear_barrier(ids:Array):
	for id in ids:t.layout.pieces.erase(id)
	t.layout.reindex()

func path_on_all_lots():
	prepare()
	build_now("barn")
	build_now("hub")
	for i in range(1,24):lot_now(i)
	var time:=Time.get_ticks_usec()
	var longest:=0.
	for lot in 24:
		var key:="n"+str(lot)
		var r:=t.road_plan(key)
		good(r,"plot "+key)
		if not r.ok:continue
		check(r.n==(8 if B.lot_type(lot)==2 else 16),"capacity "+key)
		var path:=Path.new()
		path.build(r.drive)
		longest=maxf(longest,path.length)
		check(path.arrive>0 and path.leave>path.arrive and path.leave<path.length,"three sections")
		check(path.points[0]==path.points[-1],"starts and ends at shed")
		var clipped:=false
		for piece:String in t.layout.pieces:
			var feature:Dictionary=t.layout.pieces[piece]
			if feature.zone!=B.NORTH or piece in r.plots:continue
			if path.touches(B.bounds(feature)):
				clipped=true
				print("FAIL clip ",piece," to ",lot)
				break
		check(not clipped,"full swept shape avoids all other buildings and beds")
		var visited:={}
		var prev:Vector3
		var continuous:=true
		var n:=ceili(path.length/.18)
		var min_dot:=1.
		for i in range(n+1):
			var pose:=path.sample(path.length*i/n)
			var dir:Vector3=pose.dir
			if i>0:min_dot=minf(min_dot,dir.dot(prev))
			if i>0 and dir.dot(prev)<-.1:continuous=false
			prev=dir
			if pose.work:
				var p:Vector3=pose.point
				var id=t.layout.item_at(B.NORTH,B.cell(p))
				if id!="":visited[id]=true
		check(continuous,"no direction flips "+key+" min "+str(min_dot))
		check(visited.has_all(r.plots),"covered all assigned beds "+key)
		check(path.distance_at(.5)>=path.arrive and path.distance_at(.5)<=path.leave,"in field at halfway")
	print("CHECK 24 layouts incl swept-body samples took %d ms, longest %.1f m"%[(Time.get_ticks_usec()-time)*.001,longest])

func fences():
	prepare()
	var opening:=enclosure(98,3)
	var people:=t.layout.access(B.NORTH)
	check(people.reachable(B.lot_origin(0)+Vector2i(15,31)),"pedestrian connection through narrow gate")
	bad(t.road_plan("n0"),"three cells too narrow")
	bad(t.field_plan(OP),"narrow gate does not launch machine")
	var fee:=t.points
	assign(0,"plant",0,{"group":"n0","crop":"wheat"})
	jump(9)
	check(t.staff.active_job(DRIVER).job=="rest" and t.points==fee,"no machine fee when launch blocked")
	good(t.manual(["n0_0"],"sow","wheat"),"manual fallback")
	clear_barrier(opening)
	opening=enclosure(98,4)
	var through:=t.road_plan("n0")
	good(through,"four cells in line")
	clear_barrier(opening)
	var aisle:=Road.yard(t.layout.pieces.shed)
	check(aisle.size==Vector2i(4,4),"16 apron cells")
	bad(t.decorate(B.make("fence",B.NORTH,aisle.position)),"4x4 shed apron protected")
	good(t.decorate(B.make("tile",B.NORTH,aisle.position)),"paving permitted")
	var pts:=[]
	for i in 4:
		var loc:=B.field_loc(0,i)+Vector2i(2,5)
		var id:="ridge"+str(i)
		t.layout.pieces[id]=B.make("fence",B.NORTH,loc)
		pts.append(id)
	t.layout.reindex()
	var split:=t.road_plan("n0")
	good(split,"second block remains")
	check(split.get("n",0)==12,"a fence between rows divides workable block")
	for i in 4:
		var loc:=B.field_loc(0,i+8)+Vector2i(2,5)
		var id:="ridge2"+str(i)
		t.layout.pieces[id]=B.make("fence",B.NORTH,loc)
		pts.append(id)
	t.layout.reindex()
	var sub:=t.road_plan("n0")
	good(sub)
	check(sub.get("n",0)==8,"largest connected block")
	clear_barrier(pts)
	for i in 8:t.layout.pieces[B.field_id(0,i)].turn=1
	t.layout.reindex()
	check(t.road_plan("n0").get("n",0)==8,"rotated beds do not count towards same block")
	for i in 16:t.layout.pieces[B.field_id(0,i)].turn=1
	t.layout.reindex()
	check(t.road_plan("n0").get("n",0)==16,"all rotated together")
	t.layout.set_piece("shed",B.make("shed",B.HOME,Vector2i(27,-14)))
	bad(t.road_plan("n0"),"isolated shed")

func active():
	prepare()
	var before:=t.points
	assign(0,"plant",0,{"group":"n0","crop":"carrot"})
	jump(9)
	var first:=t.vehicle_order()
	check(first.get("plots",[]).size()==16,"full shift leased")
	check(t.points==before-24-16*6,"machine + seed bill")
	var path:=t.driving_path()
	if path.length<=0.:check(false,"track created");return
	var marker:Vector3=path.sample(path.arrive*.5).point
	for i in range(1,60):
		var p:Vector3=path.sample(path.arrive*i/60.).point
		var cell:=B.cell(p)
		if cell.y>=102 and cell.x< -6 and t.layout.item_at(B.NORTH,cell)=="":
			marker=p
			break
	print("CHECK active lane barrier ",B.cell(marker)," ",t.layout.geology(B.NORTH,B.cell(marker)))
	var obs:=B.make("fence","north",B.cell(marker))
	var tile:=B.make("tile","north",B.cell(marker))
	bad(t.decorate(obs),"cannot erect on return lane")
	bad(t.renovate({},[],[obs]),"cannot batch into active route")
	good(t.decorate(tile),"safe paving")
	var spot:Vector3=path.sample(path.distance_at(.3)).point
	save_load()
	var reloaded:=t.driving_path()
	check(reloaded.length==path.length and spot.is_equal_approx(reloaded.sample(reloaded.distance_at(.3)).point),"same machine location after load")
	bad(t.decorate(obs),"lease survives reload")
	jump(12)
	check(t.vehicle_order().is_empty() and t.driving_path().points.is_empty(),"return releases lane")
	good(t.decorate(obs),"safe after shift")
	for i in t.farm.members("n0"):check(t.farm.plots[i].crop=="carrot","actually sown")
	var reap:Dictionary=OP.duplicate()
	reap.job="reap"
	for i in t.farm.members("n0"):t.farm.plots[i].ready=true
	bad(t.field_plan(reap),"carrots cannot be mechanically harvested")

func cash_limits():
	prepare()
	var seed:Dictionary=OP.duplicate()
	seed.crop="carrot"
	t.points=24+8*6-1
	bad(t.field_plan(seed),"no partial seven")
	t.points+=1
	var plan:=t.field_plan(seed)
	good(plan)
	check(plan.get("plots",[]).size()==8,"eight on tight budget")
	seed.crop="wheat"
	t.points=24
	good(t.field_plan(seed),"free seed + hire fee")
	t.points=23
	bad(t.field_plan(seed),"hire fee missing")
	t.staff.learn(t,DRIVER,"机械",18,false)
	t.points=20
	good(t.field_plan(seed),"trained discount")
	for i in 16:
		var field:Dictionary=t.farm.plots[B.field_id(0,i)]
		field.crop="wheat"
		field.ready=true
	seed.job="reap"
	t.farm.deposit("wheat",t.capacity()-23)
	bad(t.field_plan(seed),"need space for eight")
	t.farm.take("wheat",1)
	plan=t.field_plan(seed)
	good(plan)
	check(plan.get("incoming",-1)==24,"selected by remaining room")

func planning_warning():
	prepare()
	var audit=preload("res://scripts/settlement/RoadAudit.gd").new()
	var near_shed=B.make("fence",B.NORTH,Vector2i(-1,118))
	good(t.preview("",near_shed),"allowed outside protected apron")
	audit.single(t.layout,"",near_shed)
	check(audit.invalid==["A1"] and audit.message().contains("暂停"),"warning before placement")
	audit.single(t.layout,"",B.make("tile",B.NORTH,Vector2i(-1,118)))
	check(audit.invalid.is_empty(),"safe paving needs no warning")
	var change=t.plan_edit({},[],[near_shed])
	good(change)
	audit.review(t.layout,change.board,change.remove,change.destinations)
	check(audit.invalid==["A1"],"whole brush knows about lost gate")
	good(t.renovate({},[],[near_shed]),"allowed while idle")
	bad(t.road_plan("n0"),"disabled route after commitment")
	good(t.manual(["n0_1"],"sow","carrot"))
	good(t.remove(t.layout.item_at(B.NORTH,Vector2i(-1,118))))
	good(t.road_plan("n0"),"free after undo")
	check(t.layout._cells.north.size()>0,"audit cannot mutate live occupancy")

func player_and_machine_boundaries():
	start()
	# Player inputs cannot encode a sweep. One tap leaves the neighboring bed unchanged.
	var untouched:Dictionary=t.farm.plots.plot1.duplicate(true)
	bad(t.manual_one("plot0,plot1","harvest"),"reject a combined bed identifier")
	good(t.manual_one("plot0","harvest"))
	check(t.farm.plots.plot1.crop==untouched.crop and t.farm.plots.plot1.wet==untouched.wet,"manual harvest only changes the selected bed")
	good(t.manual_one("plot0","sow","wheat"))
	check(t.farm.plots.plot1.crop==untouched.crop and t.farm.plots.plot1.wet==untouched.wet,"manual sow only changes the selected bed")
	t.items.water=2
	var dry:=t.bottle_one_quote("garden","plot2")
	good(dry,"stored water offers one bed")
	check(dry.get("ids",[])==["plot2"],"no stored-water row sweep")
	good(t.bottled_water_one("garden","plot2"))
	var remaining:int=t.items.water
	bad(t.bottled_water_one("garden","plot2"),"stale confirmation cannot move to another bed")
	check(t.items.water==remaining and remaining==1 and not t.farm.plots.plot4.wet,"one stored water, one bed, one hand-water record")
	check(t.ledger.hand==1 and t.ledger.student==0,"stored water counts as player hand watering")

	start()
	unlock()
	build_now("shed")
	var before:int=t.points
	bad(t.make_tractor(),"cannot manufacture without a smeltery")
	check(not t.tractor and t.points==before,"blocked manufacture spends nothing")
	build_now("smeltery")
	for job:String in ["plant","reap"]:
		var request:={"job":job,"crop":"wheat","group":"n0"}
		check(t.staff.qualification(t,DRIVER,request).contains("驾驶证"),"unlicensed "+job)
		t.staff.pupils[DRIVER].cert=true
		check(t.staff.qualification(t,DRIVER,request).contains("拖拉机"),"licensed but no machine "+job)
		t.staff.pupils[DRIVER].cert=false
	before=t.points
	good(t.make_tractor())
	check(t.tractor and before-t.points==int(C.TRANSFORM.tractor.cost),"manufacture pays once")
	bad(t.make_tractor(),"duplicate manufacture rejected")
	check(t.points==before-int(C.TRANSFORM.tractor.cost),"no duplicate manufacturing charge")
	save_load()
	check(t.tractor,"owned tractor survives reload")
	for job:String in ["plant","reap"]:
		check(t.staff.qualification(t,DRIVER,{"job":job,"crop":"wheat","group":"n0"}).contains("驾驶证"),"owned machine without license "+job)

func run():
	SLOT="user://qa__tractor.json"
	player_and_machine_boundaries()
	path_on_all_lots()
	fences()
	active()
	cash_limits()
	planning_warning()
	sim.free()
	for path in [SLOT,SLOT+".previous",SLOT+".writing"]:
		if FileAccess.file_exists(path):DirAccess.remove_absolute(path)
	print("PASS" if not errors else "FAIL"," tractor ",tests-errors,"/",tests)
	quit(int(errors>0))
