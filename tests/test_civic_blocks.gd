extends "res://tests/test_campaign.gd"

const Art=preload("res://scripts/settlement/view/SeasonModels.gd")
const Inventory=preload("res://scripts/settlement/SiteInventory.gd")
const Rounds=preload("res://scripts/settlement/view/Rounds.gd")

const LEGACY_BLOCKS:={
	"cottage":["res://assets/library/buildings/bldg_suburban_villa.glb",.69],
	"apartments":["res://assets/library/buildings/kk_emerald_rooftop_apt.glb",.82],
	"commons_park":["res://assets/library/buildings/bldg_park_gazebo_plaza.glb",.616],
	"bookshop":["res://assets/library/buildings/bldg_bakery_bookshop.glb",.64],
	"cafe":["res://assets/library/buildings/bldg_corner_dessert_cafe.glb",.65]
}

func finish_site(kind:String,where:Dictionary={}) -> String:
	var result:=t.build(kind,where)
	good(result,kind)
	if not result.ok:return ""
	var id:String=result.target
	t.projects[id].remaining=0
	good(t.complete_project(id),kind)
	return id

func road(kind:String,x:int,y:=103,turn:=0) -> Dictionary:
	return B.make(kind,B.NORTH,Vector2i(x,y),turn)

func check_legacy_models(label:String) -> void:
	var art:=Art.new()
	var holder:=Node3D.new()
	root.add_child(holder)
	for kind:String in LEGACY_BLOCKS:
		var expected_path:String=LEGACY_BLOCKS[kind][0]
		var expected_scale:float=LEGACY_BLOCKS[kind][1]
		var resolved:=art.asset_path(kind)
		check(resolved==expected_path,"%s path for %s: %s"%[label,kind,resolved])
		check(ResourceLoader.exists(resolved),"%s exists for %s"%[label,kind])
		var node:=art.spawn(holder,kind)
		var meshes:=node.find_children("*","MeshInstance3D",true,false)
		check(not meshes.is_empty() and node.get_child_count()==1,"%s spawned %s"%[label,kind])
		if node.get_child_count()>0:
			var child:=node.get_child(0) as Node3D
			check(child!=null and is_equal_approx(child.scale.x,expected_scale),"%s scale preserved for %s"%[label,kind])
	holder.free()

func found_town_real(home_pos:Vector2i=Vector2i(31,103),park_pos:Vector2i=Vector2i(42,103)) -> Dictionary:
	var home:=finish_site("apartments",road("apartments",home_pos.x,home_pos.y))
	var park:=finish_site("commons_park",road("commons_park",park_pos.x,park_pos.y))
	t.staff.auto_feed=true
	t.farm.deposit("wheat",24)
	for i in 3:
		t.weather="sunny"
		jump(22)
		check(t.city.streak==i+1,"founding streak "+str(i+1))
		jump(7)
	check(t.city.founded_day>0,"town formally founded")
	return {"home":home,"park":park}

func blueprints_and_models() -> void:
	for kind in ["bakery","flower_shop"]:
		check(kind in C.BLOCKS and kind not in C.PROJECTS and kind not in C.DECOR,"registry separation for "+kind)
		check(kind in B.EXTRAS and kind in B.FOREGROUND and B.has_door(kind),"board profile for "+kind)
	check(C.name_of("bakery")=="奶油蛋糕店","bakery name")
	check(C.name_of("flower_shop")=="四季花房","flower_shop name")
	var bak:Dictionary=C.BLOCKS.bakery
	var flw:Dictionary=C.BLOCKS.flower_shop
	check(C.cost(bak)=={"cost":220,"wood":6,"stone":3} and bak.work==2,"bakery cost and work")
	check(C.cost(flw)=={"cost":180,"wood":5,"stone":2} and flw.work==1,"flower_shop cost and work")
	check(bak.seats==4 and bak.reach==64 and bak.mood==5 and bak.relief==4 and bak.activity=="tea","bakery leisure spec")
	check("beds" not in bak,"bakery has no beds")
	for forbidden in ["beds","seats","reach","mood","relief","activity"]:
		check(forbidden not in flw,"flower_shop passive without "+forbidden)
	var bprof:=B.profile("bakery")
	var fprof:=B.profile("flower_shop")
	check(bprof.w==8 and bprof.h==7 and bprof.grade==2,"bakery footprint 8x7 grade 2")
	check(fprof.w==7 and fprof.h==7 and fprof.grade==2,"flower_shop footprint 7x7 grade 2")
	for turn in 4:
		var bs:=B.make("bakery",B.NORTH,Vector2i(31,103),turn)
		var fs:=B.make("flower_shop",B.NORTH,Vector2i(45,103),turn)
		var expected_b:=Vector2i(7,8) if turn%2 else Vector2i(8,7)
		check(B.shape("bakery",turn)==expected_b,"bakery rotated shape turn "+str(turn))
		check(B.shape("flower_shop",turn)==Vector2i(7,7),"flower_shop rotated shape turn "+str(turn))
		for cell in B.apron(bs):check(not B.bounds(bs).has_point(cell),"bakery apron outside turn "+str(turn))
		for cell in B.apron(fs):check(not B.bounds(fs).has_point(cell),"flower_shop apron outside turn "+str(turn))
	var art:=Art.new()
	check(art.asset_path("bakery")=="res://assets/library/settlement/bakery.glb","bakery settlement path")
	check(art.asset_path("flower_shop")=="res://assets/library/settlement/flower_shop.glb","flower_shop settlement path")
	check(is_equal_approx(float(bak.scale),1.0) and is_equal_approx(float(flw.scale),1.0),"new settlement models scale 1")
	check_legacy_models("before")

func prerequisites_and_founding() -> void:
	start()
	boost()
	var snap:=t.save()
	check(t.requirement("flower_shop")=="先启用露天食堂","flower_shop locked before kitchen")
	check(t.requirement("bakery")=="先启用露天食堂","bakery locked before kitchen")
	bad(t.build("flower_shop"),"cannot bypass flower_shop kitchen lock")
	bad(t.build("bakery"),"cannot bypass bakery kitchen lock")
	check(t.save()==snap,"locked builds leave no side effects")
	build_now("kitchen")
	check(t.requirement("flower_shop")=="","flower_shop unlocks after kitchen")
	check(t.requirement("bakery")=="先完成正式建镇","bakery stays locked before founding")
	snap=t.save()
	bad(t.build("bakery"),"cannot build bakery before founding")
	check(t.save()==snap,"unfounded bakery build leaves no side effects")
	# North placement still requires well even after kitchen enables flower_shop.
	bad(t.build("flower_shop",road("flower_shop",31)),"north locked before well")
	check(t.save()==snap,"north lock failure leaves no side effects")
	var fl:=finish_site("flower_shop",B.make("flower_shop",B.HOME,Vector2i(25,-17)))
	check(t.active(fl),"flower_shop active before founding")
	var p:=t.city.plan(t)
	check(p.beds==0 and p.seats==0 and p.covered==0 and fl not in p.homes and fl not in p.venues,"flower_shop gives zero beds and zero seats")
	bad(t.city.assign(t,t.staff.roster[0],fl),"cannot assign student to flower_shop")
	build_now("well")
	lot_now(0)
	# Verify flower_shop cannot satisfy leisure seats needed for formal town founding.
	var home_only:=finish_site("apartments",B.make("apartments",B.HOME,Vector2i(35,-17)))
	check(t.city.plan(t).housed==4 and t.city.plan(t).seats==0,"flower_shop does not substitute for park seats")
	check(t.city.issue(t,t.city.plan(t)).contains("娱乐座位"),"founding issue reports missing leisure seats")
	good(t.remove(home_only,false))
	var founded:=found_town_real()
	check(t.requirement("bakery")=="","bakery unlocks after kitchen + formal founding")
	var bak:=finish_site("bakery",road("bakery",53))
	check(t.active(bak) and t.city.plan(t).venues[bak].capacity==4,"bakery active with 4 seats after founding")
	# Packing kitchen blocks NEW bakery/flower_shop orders, while existing/stored sites keep rights.
	var kitchen_site:Dictionary=t.layout.pieces.kitchen.duplicate()
	good(t.remove("kitchen",true))
	check(t.requirement("bakery")=="先启用露天食堂","new bakery blocked when kitchen stored")
	check(t.requirement("flower_shop")=="先启用露天食堂","new flower_shop blocked when kitchen stored")
	bad(t.build("bakery",road("bakery",64)),"cannot build new bakery without active kitchen")
	bad(t.build("flower_shop",road("flower_shop",64)),"cannot build new flower_shop without active kitchen")
	check(t.active(bak) and t.city.plan(t).venues[bak].capacity==4,"built bakery retains service")
	var fl_site:Dictionary=t.layout.pieces[fl].duplicate()
	good(t.remove(fl,true))
	good(t.move(fl,fl_site),"stored flower_shop retains return right")
	# An already-reserved in-progress bakery can still finish after kitchen is stored.
	good(t.move("kitchen",kitchen_site))
	var pending_res:=t.build("bakery",road("bakery",64))
	good(pending_res,"start bakery before storing kitchen")
	var pending_id:String=pending_res.target
	good(t.remove("kitchen",true))
	t.projects[pending_id].remaining=0
	good(t.complete_project(pending_id),"in-progress bakery retains completion right")
	check(t.active(pending_id),"completed bakery active")
	good(t.remove(pending_id,false))
	good(t.move("kitchen",kitchen_site))
	check(t.requirement("bakery")=="" and t.requirement("flower_shop")=="","new blueprints reopen with kitchen")
	check(founded.home!="" and founded.park!="","founding fixtures created")

func validation_geology_rotations_and_hazards() -> void:
	start()
	unlock()
	found_town_real(Vector2i(-57,103),Vector2i(-46,103))
	var snap:=t.save()
	# Water foundation
	bad(t.build("bakery",B.make("bakery",B.HOME,Vector2i(16,0))),"bakery in river water")
	bad(t.build("flower_shop",B.make("flower_shop",B.HOME,Vector2i(16,0))),"flower_shop in river water")
	check(t.save()==snap,"water failure leaves no charge or serial")
	# Soft mud (grade 0, unrepairable) on home east-south corner (x=43, y>=10)
	var mud_bak:=B.make("bakery",B.HOME,Vector2i(36,10))
	var mud_flw:=B.make("flower_shop",B.HOME,Vector2i(37,10))
	var mud_q:=t.preview("",mud_bak)
	check(not mud_q.ok and mud_q.repair.is_empty(),"soft mud rejected without repair")
	bad(t.build("bakery",mud_bak),"bakery on soft mud")
	bad(t.build("flower_shop",mud_flw),"flower_shop on soft mud")
	check(t.save()==snap,"soft mud failure leaves no side effects")
	# Loose sand (grade 1 < required 2, repairable) at home Rect2i(37,5,4,3)
	var sand_bak:=B.make("bakery",B.HOME,Vector2i(35,4))
	var sand_flw:=B.make("flower_shop",B.HOME,Vector2i(35,4))
	var sand_q:=t.preview("",sand_bak)
	check(not sand_q.ok and not sand_q.repair.is_empty() and t.improvement(sand_bak).ok,"loose sand requires grade 2 and is repairable")
	bad(t.build("bakery",sand_bak),"bakery on loose sand")
	bad(t.build("flower_shop",sand_flw),"flower_shop on loose sand")
	check(t.save()==snap,"loose sand failure leaves no side effects")
	# Uncleared northern lot
	bad(t.build("bakery",B.make("bakery",B.NORTH,Vector2i(-68,55))),"bakery on uncleared lot")
	bad(t.build("flower_shop",B.make("flower_shop",B.NORTH,Vector2i(-68,55))),"flower_shop on uncleared lot")
	check(t.save()==snap,"uncleared lot failure leaves no side effects")
	# Wrong kind, invalid rotation, and no bypass via decorate or renovate draw
	bad(t.build("bakery",road("flower_shop",31)),"wrong blueprint kind")
	bad(t.build("bakery",{"kind":"bakery","zone":B.NORTH,"x":31,"y":103,"turn":4}),"invalid rotation 4")
	bad(t.decorate(road("bakery",31)),"cannot place bakery via decorate")
	bad(t.decorate(road("flower_shop",31)),"cannot place flower_shop via decorate")
	bad(t.renovate({},[],[road("bakery",31)]),"cannot place bakery via renovate draw")
	bad(t.renovate({},[],[road("flower_shop",31)]),"cannot place flower_shop via renovate draw")
	check(t.save()==snap,"wrong kind/turn/bypass leaves no side effects")
	# Blocked entrance / apron
	var door_spot:=road("bakery",31,103,0)
	var door_cell:Vector2i=B.doors(door_spot)[0]
	var fence_res:=t.decorate(B.make("fence",B.NORTH,door_cell))
	good(fence_res,"place blocking fence")
	var snap_fence:=t.save()
	bad(t.build("bakery",door_spot),"blocked bakery door")
	check(t.save()==snap_fence,"blocked door failure leaves no side effects")
	good(t.remove(fence_res.target,false))
	# Old-site reservation (upgrading hay -> mill at an alternate site reserves hay's old footprint)
	var old_hay:Dictionary=t.layout.pieces.mill.duplicate()
	var alt_mill:=B.make("mill",B.NORTH,Vector2i(31,103),0)
	good(t.build("mill",alt_mill),"start mill at north leaving home hay reserved")
	var over_old:=B.make("flower_shop",B.HOME,Vector2i(old_hay.x,old_hay.y),0)
	var snap_old:=t.save()
	var old_q:=t.preview("",over_old)
	check(not old_q.ok and old_q.message.contains("旧址"),"old-site reservation blocks flower_shop")
	bad(t.build("flower_shop",over_old),"cannot build over reserved old site")
	check(t.save()==snap_old,"old-site failure leaves no side effects")
	good(t.cancel_project("mill"),"cancel mill restores hay")
	# Mill rotor clearance (FOREGROUND in both directions)
	var mill_loc:=B.make("mill",B.NORTH,Vector2i(31,103),0)
	good(t.build("mill",mill_loc))
	t.projects.mill.remaining=0
	good(t.complete_project("mill"))
	var snap_mill:=t.save()
	var near_blade_bak:=road("bakery",39,103,0)
	var near_blade_flw:=road("flower_shop",39,103,0)
	var blade_q:=t.preview("",near_blade_bak)
	check(not blade_q.ok and blade_q.message.contains("风叶"),"bakery blocked by mill blades")
	bad(t.build("bakery",near_blade_bak),"bakery build respects mill blades")
	bad(t.build("flower_shop",near_blade_flw),"flower_shop build respects mill blades")
	check(t.save()==snap_mill,"mill blade failure leaves no side effects")
	# Reverse rotor check: moving mill next to existing flower_shop fails
	good(t.remove("mill",true))
	var fl_rotor:=finish_site("flower_shop",near_blade_flw)
	var rev_q:=t.preview("mill",mill_loc)
	check(not rev_q.ok and rev_q.message.contains("风叶"),"mill rotor checks existing flower_shop")
	good(t.remove(fl_rotor,false))
	# Active tractor return lane protection
	build_now("shed")
	build_now("smeltery")
	good(t.make_tractor())
	var driver:String=t.staff.roster[0]
	t.staff.pupils[driver].cert=true
	if driver not in t.staff.drivers:t.staff.drivers.append(driver)
	good(Hands.play(t,t.farm.members("n0"),"water"))
	assign(0,"plant",1,{"group":"n0","crop":"wheat"})
	jump(15)
	var drive_order:=t.vehicle_order()
	check(not drive_order.is_empty(),"tractor active on north lane")
	var lane_spot:Dictionary={}
	for x in range(-106,30):
		for y in range(101,115):
			var cand:=road("flower_shop",x,y,0)
			if t.occupied_lane(cand) and t.layout.can_place("",cand).ok:
				lane_spot=cand
				break
		if not lane_spot.is_empty():break
	check(not lane_spot.is_empty(),"found valid cell intersecting active tractor return lane")
	if not lane_spot.is_empty():
		var snap_lane:=t.save()
		var lane_q:=t.preview("",lane_spot)
		check(not lane_q.ok and lane_q.message.contains("拖拉机"),"tractor lane blocks flower_shop")
		bad(t.build("flower_shop",lane_spot),"cannot build on active tractor lane")
		var lane_bak:=lane_spot.duplicate()
		lane_bak.kind="bakery"
		if t.layout.can_place("",lane_bak).ok:
			bad(t.build("bakery",lane_bak),"cannot build bakery on active tractor lane")
		check(t.save()==snap_lane,"tractor lane failure leaves no side effects")
	jump(18)
	# Insufficient points / wood / stone never deducts or allocates serial
	for check_case in [
		["bakery",219,500,500],["bakery",10000,5,500],["bakery",10000,500,2],
		["flower_shop",179,500,500],["flower_shop",10000,4,500],["flower_shop",10000,500,1]
	]:
		t.points=check_case[1]
		t.items.wood=check_case[2]
		t.items.stone=check_case[3]
		var before_money:=t.save()
		bad(t.build(check_case[0],road(check_case[0],53)),"insufficient resources "+str(check_case))
		check(t.save()==before_money,"resource shortage leaves state untouched "+str(check_case))
	t.points=100000
	t.items.wood=500
	t.items.stone=500
	# All 4 rotations build validly
	for turn in 4:
		var b_site:=road("bakery",31+turn*11,103,turn)
		var f_site:=road("flower_shop",31+turn*11,113,turn)
		check(t.preview("",b_site).ok,"bakery valid turn "+str(turn))
		check(t.preview("",f_site).ok,"flower_shop valid turn "+str(turn))

func construction_cancel_cross_day_and_repeats() -> void:
	start()
	unlock()
	var founded:=found_town_real(Vector2i(31,103),Vector2i(42,103))
	# Pack the founding park so evening leisure must come from completed bakeries only.
	good(t.remove(founded.park,true))
	# Full refund on cancel before work starts (bakery + flower_shop), clearing unstarted shift orders.
	var before_cancel:=t.save()
	var p_bak:=t.build("bakery",road("bakery",42))
	good(p_bak,"order bakery")
	var bak_cancel_id:String=p_bak.target
	check(t.points==before_cancel.points-220 and t.items.wood==before_cancel.items.wood-6 and t.items.stone==before_cancel.items.stone-3,"bakery escrow charged")
	check(not t.active(bak_cancel_id) and bak_cancel_id not in t.city.plan(t).venues,"unfinished bakery not open")
	bad(t.remove(bak_cancel_id),"cannot pack unfinished bakery")
	bad(t.move(bak_cancel_id,road("bakery",53)),"cannot move unfinished bakery")
	assign(0,"construct",0,{"target":bak_cancel_id})
	good(t.cancel_project(bak_cancel_id),"cancel bakery")
	check(t.points==before_cancel.points and t.items.wood==before_cancel.items.wood and t.items.stone==before_cancel.items.stone,"bakery full refund")
	check(bak_cancel_id not in t.layout.pieces and bak_cancel_id not in t.projects and t.staff.orders.is_empty(),"bakery cancel cleans piece and unstarted shift")
	var before_flw:=t.save()
	var p_flw:=t.build("flower_shop",road("flower_shop",42))
	good(p_flw,"order flower_shop")
	var flw_cancel_id:String=p_flw.target
	check(t.points==before_flw.points-180 and t.items.wood==before_flw.items.wood-5 and t.items.stone==before_flw.items.stone-2,"flower_shop escrow charged")
	good(t.cancel_project(flw_cancel_id),"cancel flower_shop")
	check(t.points==before_flw.points and t.items.wood==before_flw.items.wood and t.items.stone==before_flw.items.stone,"flower_shop full refund")
	check(flw_cancel_id not in t.layout.pieces and flw_cancel_id not in t.projects,"flower_shop cancel cleans piece")
	# Duplicate same-kind builds + cross-day completion + student schedule targeting + V4 save/load
	var bak1_res:=t.build("bakery",road("bakery",42))
	var bak2_res:=t.build("bakery",road("bakery",53))
	var fl1_res:=t.build("flower_shop",road("flower_shop",64))
	var fl2_res:=t.build("flower_shop",road("flower_shop",75))
	good(bak1_res,"build bakery #1")
	good(bak2_res,"build bakery #2")
	good(fl1_res,"build flower_shop #1")
	good(fl2_res,"build flower_shop #2")
	var bak1:String=bak1_res.target
	var bak2:String=bak2_res.target
	var fl1:String=fl1_res.target
	var fl2:String=fl2_res.target
	check(bak1!=bak2 and fl1!=fl2 and bak1!=fl1,"distinct site ids for duplicate builds")
	var day0:=t.day
	assign(0,"construct",1,{"target":bak1},day0)
	assign(0,"construct",0,{"target":bak1},day0+1)
	assign(1,"construct",0,{"target":fl1},day0+1)
	jump(15)
	# Verify student schedule hits exact site and zone while building
	var rounds:=Rounds.new()
	rounds.t=t
	var active_o:=t.staff.active_job(t.staff.roster[0])
	check(rounds.site_for(active_o)==bak1 and rounds.area_for(t.staff.roster[0])==B.NORTH,"builder schedule hits bakery site and north zone")
	bad(t.cancel_project(bak1),"cannot cancel started bakery")
	save_load()
	check(t.save().version==4 and Town.valid(t.save()),"V4 save valid mid-construction")
	check(bak1 in t.projects and t.projects[bak1].held==1 and fl1 in t.projects,"mid-construction projects survive reload")
	jump(18)
	check(bak1 in t.projects and t.projects[bak1].remaining==1 and not t.active(bak1),"half-built bakery stays closed")
	jump(20)
	check(t.city.visits.is_empty(),"no evening visits while bakery unfinished")
	save_load()
	jump(9)
	rounds.t=t
	check(rounds.site_for(t.staff.active_job(t.staff.roster[1]))==fl1 and rounds.area_for(t.staff.roster[1])==B.NORTH,"builder schedule hits flower_shop site")
	jump(12)
	check(t.day==day0+1 and t.active(bak1) and bak1 not in t.projects,"bakery completed across day boundary")
	check(t.active(fl1) and fl1 not in t.projects,"flower_shop completed across day boundary")
	check(bak2 in t.projects and fl2 in t.projects and not t.active(bak2) and not t.active(fl2),"second copies remain independent")
	# Finish second copies via real student shifts on afternoon
	assign(2,"construct",1,{"target":bak2})
	assign(3,"construct",1,{"target":bak2})
	assign(1,"construct",1,{"target":fl2})
	jump(18)
	check(t.active(bak2) and t.active(fl2),"second bakery and flower_shop completed")
	var plan:=t.city.plan(t)
	check(plan.venues.has(bak1) and plan.venues.has(bak2) and plan.seats==8 and plan.covered==4,"two bakeries provide 8 independent seats")
	t.weather="snow"
	check(t.city.plan(t).seats==8,"indoor bakeries keep full seats in snow")
	t.weather="sunny"
	check(fl1 not in plan.homes and fl2 not in plan.homes and fl1 not in plan.venues and fl2 not in plan.venues,"two flower_shops add zero beds and zero seats")
	# SaveGuard rejects forged preferred/visits pointing to passive flower_shop
	var bad_pref:=t.save()
	bad_pref.city.preferred[t.staff.roster[0]]=fl1
	check(not Town.valid(bad_pref),"SaveGuard rejects flower_shop as home")
	var bad_visit:=t.save()
	bad_visit.city.visits[t.staff.roster[0]]={"kind":"flower_shop","attend":true}
	check(not Town.valid(bad_visit),"SaveGuard rejects flower_shop as venue visit")
	# Evening leisure at bakery uses tea activity and applies +5 mood / -4 stress once
	var guest:String=t.staff.roster[0]
	jump(19)
	rounds.t=t
	var dest:String=t.city.site_for(t,guest)
	check(dest in [bak1,bak2] and rounds.area_for(guest)==B.NORTH,"evening schedule targets active bakery")
	check(C.BLOCKS[t.layout.pieces[dest].kind].activity=="tea","bakery uses existing tea action")
	var person=t.resident(guest)
	person.mood=50
	person.stress=40
	jump(20)
	check(person.mood==55 and person.stress==36,"bakery evening gives +5 mood and -4 stress")
	check(t.city.visits.get(guest,{}).get("kind","")=="bakery" and t.city.visits[guest].attend,"bakery visit recorded")
	save_load()
	check(t.save().version==4 and Town.valid(t.save()),"V4 save valid with bakery visit and flower_shop")
	var before_repeat:=t.staff.state_of(t.resident(guest))
	t.city.evening(t)
	check(t.staff.state_of(t.resident(guest))==before_repeat,"no duplicate bakery visit after load")
	# Bakery does not interfere with oven / bread baking
	bad(t.staff.assign(t,guest,t.day+1,0,{"job":"bread"}),"bakery does not replace oven for bread job")
	build_now("mill")
	build_now("oven")
	t.items.flour=4
	var bread_before:int=t.items.bread
	assign(0,"bread",0,{},t.day+1)
	jump(9)
	rounds.t=t
	check(rounds.site_for(t.staff.active_job(guest))=="oven","bread shift still targets oven")
	jump(12)
	check(t.items.bread>bread_before,"oven bread baking unaffected by bakeries")
	# SiteInventory, in-place rotation, move, store, restore, demolish
	check(Inventory.section(bak1,"bakery")==0 and Inventory.section(fl1,"flower_shop")==0,"both classified as facilities")
	var cat:=Inventory.catalog(t,false)
	for id in [bak1,bak2,fl1,fl2]:
		var entry_key:="%s/0/%s"%[B.NORTH,id]
		check(entry_key in cat.items and cat.items[entry_key].ids==[id],"independent inventory stack for "+id)
	# Free in-place rotation
	var pts:=t.points
	var fl1_rot:Dictionary=t.layout.pieces[fl1].duplicate()
	fl1_rot.turn=1
	good(t.move(fl1,fl1_rot),"rotate flower_shop in place")
	check(t.points==pts and t.layout.pieces[fl1].turn==1,"in-place rotation is free")
	var bak1_rot:Dictionary=t.layout.pieces[bak1].duplicate()
	bak1_rot.turn=1
	good(t.move(bak1,bak1_rot),"rotate bakery in place")
	check(t.points==pts and t.layout.pieces[bak1].turn==1,"bakery in-place rotation is free")
	# Cross-zone relocation charges 10% fee
	var home_bak:=B.make("bakery",B.HOME,Vector2i(25,-17),0)
	var home_flw:=B.make("flower_shop",B.HOME,Vector2i(35,-17),0)
	good(t.move(bak1,home_bak),"move bakery to home")
	check(t.points==pts-22 and t.layout.pieces[bak1].zone==B.HOME,"bakery move fee 22")
	good(t.move(fl1,home_flw),"move flower_shop to home")
	check(t.points==pts-40 and t.layout.pieces[fl1].zone==B.HOME,"flower_shop move fee 18")
	# Store and restore via SiteInventory across V4 save/load
	good(Inventory.restore_or_store(t,[bak1,fl1],false),"pack bakery and flower_shop")
	check(not t.active(bak1) and not t.active(fl1) and bak1 in t.layout.stored and fl1 in t.layout.stored,"stored sites inactive")
	check(bak1 not in t.city.plan(t).venues,"stored bakery leaves venues")
	save_load()
	var stored_cat:=Inventory.catalog(t,true)
	check("home/0/"+bak1 in stored_cat.items and "home/0/"+fl1 in stored_cat.items,"stored sites persist in V4 save")
	var restore_pts:=t.points
	good(Inventory.restore_or_store(t,[bak1,fl1],true),"restore bakery and flower_shop")
	check(t.points==restore_pts-40 and t.active(bak1) and t.active(fl1),"restored sites active with exact move fees")
	check(t.city.plan(t).venues.get(bak1,{}).get("capacity",0)==4 and fl1 not in t.city.plan(t).venues,"restored service matches kind")
	# Pack + move restore on second bakery, then demolish 60% wood/stone refund
	var bak2_site:Dictionary=t.layout.pieces[bak2].duplicate()
	good(t.remove(bak2,true),"store bakery #2")
	check(not t.active(bak2),"stored bakery #2 inactive")
	good(t.move(bak2,bak2_site),"restore bakery #2 by move")
	check(t.active(bak2),"bakery #2 active after move restore")
	var w0:int=t.items.wood
	var s0:int=t.items.stone
	good(t.remove(bak2,false),"demolish bakery #2")
	check(t.items.wood==w0+3 and t.items.stone==s0+1 and bak2 not in t.investments,"bakery 60% demolish return")
	bad(t.remove(bak2,false),"no double demolish refund")
	good(t.remove(fl2,false),"demolish flower_shop #2")
	check(t.items.wood==w0+6 and t.items.stone==s0+2 and fl2 not in t.investments,"flower_shop 60% demolish return")
	check_legacy_models("after")

func run():
	SLOT="user://qa_civic_blocks.json"
	blueprints_and_models()
	prerequisites_and_founding()
	validation_geology_rotations_and_hazards()
	construction_cancel_cross_day_and_repeats()
	if is_instance_valid(sim):sim.free()
	for ext in ["",".previous",".writing"]:
		if FileAccess.file_exists(SLOT+ext):DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT+ext))
	print("PASS" if errors==0 else "FAIL"," civic blocks ",tests-errors,"/",tests)
	quit(int(errors>0))
