extends "res://tests/test_campaign.gd"

const Farm=preload("res://scripts/settlement/Cropland.gd")
const Water=preload("res://scripts/settlement/WaterGrid.gd")
const Survey=preload("res://scripts/settlement/FarmSurvey.gd")
const Soil=preload("res://scripts/settlement/SoilLedger.gd")

func fingerprint() -> Array:
	return [
		t.items.duplicate(true),
		t.points,
		t.layout.save(),
		t.farm.save(),
		t.rotation.save(),
		t.staff.save(),
		t.projects.duplicate(true),
		t.minute,
		t.rev,
	]

func _place_tile_under(id:String,offset:=Vector2i.ZERO) -> String:
	var site:Dictionary=t.layout.pieces[id].duplicate()
	var at:=Vector2i(site.x,site.y)+offset
	good(t.remove(id,true,false))
	var tile:=t.decorate(B.make("tile",site.zone,at))
	good(tile,"place tile under "+id)
	good(t.move(id,site),"restore frame over tile "+id)
	return str(tile.get("target",""))

func strict_compat():
	start()
	var state:=t.farm.save()
	var items_before:=t.items.duplicate(true)
	var pts_before:=t.points
	good(t.retrofit_fields("garden"),"strict retrofit converts pure bare garden")
	check(t.farm.save()==state and t.items==items_before and t.points==pts_before,"strict retrofit keeps crops, timers, items, points")
	for i in 6:
		check(t.layout.pieces["plot"+str(i)].get("earth",false),"strict converted plot"+str(i))
	bad(t.retrofit_fields("garden"),"strict rejects already-earthen garden")

	# Mixed ground and single-bed rejections on strict retrofit_fields
	start()
	boost()
	_place_tile_under("plot3",Vector2i(1,1))
	var before:=fingerprint()
	bad(t.retrofit_fields("garden"),"strict rejects mixed ground")
	check(fingerprint()==before,"strict mixed rejection has zero side effects")

	start()
	boost()
	for id:String in t.farm.members("garden"):
		if id!="plot0":good(t.remove(id,false,true))
	before=fingerprint()
	bad(t.retrofit_fields("garden"),"strict rejects single-bed group")
	check(fingerprint()==before,"strict single-bed rejection has zero side effects")

func mixed_garden_and_partial():
	start()
	boost()
	# Set up mixed ground in garden:
	# plot1: improved ground (with carrot); plot3: tile under bed; plot0,2,4,5: bare natural soil
	var p1_site:Dictionary=t.layout.pieces.plot1
	t.layout.improved[t.layout.ground_key(p1_site.zone,Vector2i(p1_site.x,p1_site.y))]=3
	t.layout.revision+=1
	var tile_id:=_place_tile_under("plot3",Vector2i(1,1))

	# Add sprinkler covering garden and student order on garden
	t.farm.sprinklers.append(Water.unit("garden","spray4",Vector2i(0,0),false,t.day))
	var cov_before:Array=t.farm.coverage(t,t.day,"garden")
	assign(0,"water",0,{"group":"garden"})
	var orders_before:Dictionary=t.staff.orders.duplicate(true)

	# Snapshot crops, timers, fertility, indices
	var p0_before:Dictionary=t.farm.plots.plot0.duplicate(true)
	var p1_before:Dictionary=t.farm.plots.plot1.duplicate(true)
	var p2_before:Dictionary=t.farm.plots.plot2.duplicate(true)
	var items_before:=t.items.duplicate(true)
	var pts_before:=t.points

	var plan:Dictionary=t.retrofit_plan("garden")
	good(plan,"garden mixed plan ok")
	check(plan.mixed,"garden plan marks mixed")
	check(plan.ready==["plot0","plot2","plot4","plot5"],"ready list ordered by index")
	check(plan.kept==["plot1","plot3"],"kept list ordered by index")
	check(plan.busy.is_empty() and plan.earth.is_empty(),"no busy or earth yet")
	check(plan.reasons.plot1.begins_with("地基已加固") and plan.reasons.plot1.ends_with("保留预制框"),"improved ground reason")
	check(plan.reasons.plot3.begins_with("石板铺装") and plan.reasons.plot3.ends_with("保留预制框"),"tile ground reason")
	check(plan.beds.size()==6,"all 6 unlocked garden beds in plan")
	check(plan.beds[0].status=="ready" and plan.beds[0].crop=="wheat" and plan.beds[0].bare,"plot0 status")
	check(plan.beds[1].status=="kept" and plan.beds[1].crop=="carrot" and not plan.beds[1].bare,"plot1 status")

	# Strict retrofit still rejects mixed garden
	bad(t.retrofit_fields("garden"),"strict retrofit rejects mixed garden")

	# Partial subset retrofit (only plot0 and plot2)
	var res:Dictionary=t.retrofit_plots("garden",["plot2","plot0"],plan.stamp)
	good(res,"partial subset retrofit succeeds")
	check(res.count==2 and res.kept==4 and res.ids==["plot0","plot2"],"subset result ordered by index")
	check(t.items==items_before and t.points==pts_before,"zero material refund or spend")
	check(t.layout.pieces.plot0.get("earth",false) and t.layout.pieces.plot2.get("earth",false),"selected plots became earth")
	check(not t.layout.pieces.plot4.get("earth",false) and not t.layout.pieces.plot5.get("earth",false),"unselected ready plots unchanged")
	check(not t.layout.pieces.plot1.get("earth",false) and not t.layout.pieces.plot3.get("earth",false),"kept plots unchanged")
	check(t.layout.item_at(B.HOME,Vector2i(t.layout.pieces.plot3.x+1,t.layout.pieces.plot3.y+1),true)==tile_id,"tile preserved under kept frame")
	check(t.farm.plots.plot0==p0_before and t.farm.plots.plot1==p1_before and t.farm.plots.plot2==p2_before,"crops, progress, timers, fertility, index preserved")
	check(t.farm.coverage(t,t.day,"garden")==cov_before,"sprinkler coverage preserved")
	check(t.staff.orders==orders_before,"student schedule orders preserved")

	# Re-plan after partial retrofit
	var plan2:Dictionary=t.retrofit_plan("garden")
	good(plan2,"garden plan2 still ok with remaining ready beds")
	check(plan2.earth==["plot0","plot2"] and plan2.ready==["plot4","plot5"] and plan2.kept==["plot1","plot3"],"updated plan status")

	# Save/load persistence after partial retrofit
	save_load()
	check(t.layout.pieces.plot0.get("earth",false) and t.layout.pieces.plot2.get("earth",false),"earth survives save/load")
	check(not t.layout.pieces.plot3.get("earth",false) and not t.layout.pieces.plot4.get("earth",false),"kept and un-retrofitted survive save/load")
	check(t.layout.item_at(B.HOME,Vector2i(t.layout.pieces.plot3.x+1,t.layout.pieces.plot3.y+1),true)==tile_id,"tile under frame survives save/load")
	check(t.farm.plots.plot0==p0_before and t.farm.plots.plot1==p1_before and t.farm.plots.plot2==p2_before,"plot state survives save/load")
	check(t.farm.coverage(t,t.day,"garden")==cov_before,"sprinkler coverage survives save/load")

	# Retrofit remaining ready beds after reload
	var plan3:Dictionary=t.retrofit_plan("garden")
	good(t.retrofit_plots("garden",plan3.ready,plan3.stamp),"retrofit remaining ready beds after reload")
	var plan4:Dictionary=t.retrofit_plan("garden")
	bad(plan4,"no ready beds left when only kept frames remain")
	check(plan4.earth.size()==4 and plan4.kept.size()==2 and plan4.ready.is_empty(),"final garden breakdown")
	check(plan4.message.contains("保留预制框"),"clear message when only kept remain")

func single_bed_and_banks_and_north():
	# 1) Single-bed retrofit in garden (5 kept + 1 bare, AND 1-member group)
	start()
	boost()
	for id:String in t.farm.members("garden"):
		if id!="plot0":good(t.remove(id,false,true))
	var p_single:Dictionary=t.retrofit_plan("garden")
	good(p_single,"single bed plan ok")
	check(p_single.ready==["plot0"] and p_single.count==1 and p_single.total==1,"single bed ready")
	var r_single:Dictionary=t.retrofit_plots("garden",p_single.ready,p_single.stamp)
	good(r_single,"single bed retrofit succeeds")
	check(r_single.count==1 and r_single.kept==0 and t.layout.pieces.plot0.get("earth",false),"single bed converted")

	# 2) Mixed ground in home banks (bedrock 岩基 in upper, sand 松砂 in wind, bare in wind)
	start()
	boost()
	# Rock in upper bank
	var rock_put:=t.decorate(B.make("soil",B.HOME,Vector2i(34,-3)))
	good(rock_put,"place frame on rock")
	var upper_plan:=t.retrofit_plan("upper")
	bad(upper_plan,"all-rock bank cannot retrofit")
	check(upper_plan.kept.size()==1 and upper_plan.reasons[rock_put.target].contains("岩基"),"rock reason detected")

	# Sand in wind bank + mixed bare+tile bank via Survey
	var sand_bed:=t.decorate(B.make("soil",B.HOME,Vector2i(7,-3)))
	good(sand_bed,"place frame overlapping sand in wind")
	var wind_plan:=t.retrofit_plan("wind")
	bad(wind_plan,"wind sand-only bank cannot retrofit")
	check(wind_plan.reasons[sand_bed.target].contains("松砂"),"sand reason detected")

	var bank_draft:=Survey.new().find(t,Farm.draft("home",Vector2i(-21,-3)),"garden",true)
	check(not bank_draft.is_empty(),"found two-bed home bank parcel")
	var bank_beds:=Farm.split(bank_draft)
	var bank_tile:=t.decorate(B.make("tile",B.HOME,Vector2i(bank_beds[1].x,bank_beds[1].y)))
	good(bank_tile,"pave second bank bed")
	var bank_bare:=t.decorate(B.make("soil",B.HOME,Vector2i(bank_beds[0].x,bank_beds[0].y),bank_beds[0].turn))
	var bank_kept:=t.decorate(B.make("soil",B.HOME,Vector2i(bank_beds[1].x,bank_beds[1].y),bank_beds[1].turn))
	good(bank_bare,"place bare frame in bank")
	good(bank_kept,"place paved frame in bank")
	var bank_group:=Soil.region(t.layout.pieces[bank_bare.target])
	var bank_plan:=t.retrofit_plan(bank_group)
	good(bank_plan,"bank mixed plan ok")
	check(bank_plan.mixed and bank_plan.ready==[bank_bare.target] and bank_plan.kept==[bank_kept.target],"bank mixed breakdown")
	check(bank_plan.reasons[bank_kept.target].contains("石板铺装"),"bank tile reason detected")
	bad(t.retrofit_fields(bank_group),"strict rejects mixed bank")
	good(t.retrofit_plots(bank_group,bank_plan.ready,bank_plan.stamp),"bank single-bare retrofit succeeds")
	check(t.layout.pieces[bank_bare.target].get("earth",false) and not t.layout.pieces[bank_kept.target].get("earth",false),"only bare bank bed converted")

	# 3) Mixed ground in north (prepare_only lot 0 with sand, tile, improved, and bare)
	start()
	boost()
	build_now("kitchen")
	build_now("well")
	good(t.reclaim(0,0,false,true))
	t.projects["field:0"].remaining=0
	good(t.complete_project("field:0"))
	var orig:=B.lot_origin(0)
	var n_sand:=t.decorate(B.make("soil",B.NORTH,orig+Vector2i(1,5)))
	var n_bare1:=t.decorate(B.make("soil",B.NORTH,orig+Vector2i(10,5)))
	var n_bare2:=t.decorate(B.make("soil",B.NORTH,orig+Vector2i(17,5)))
	var n_tile_bed:=t.decorate(B.make("soil",B.NORTH,orig+Vector2i(24,5)))
	good(n_sand)
	good(n_bare1)
	good(n_bare2)
	good(n_tile_bed)
	var n_tile:=_place_tile_under(n_tile_bed.target)
	var n_plan:=t.retrofit_plan("n0")
	good(n_plan,"north mixed plan ok")
	check(n_plan.mixed and n_plan.ready.size()==2 and n_plan.kept.size()==2,"north mixed counts")
	check(n_plan.reasons[n_sand.target].contains("松砂"),"north sand reason")
	check(n_plan.reasons[n_tile_bed.target].contains("石板铺装"),"north tile reason")
	good(t.retrofit_plots("n0",[n_bare1.target],n_plan.stamp),"north partial retrofit succeeds")
	save_load()
	check(t.layout.pieces[n_bare1.target].get("earth",false),"north converted persists")
	check(not t.layout.pieces[n_bare2.target].get("earth",false) and not t.layout.pieces[n_sand.target].get("earth",false),"north others persist")
	check(t.layout.item_at(B.NORTH,Vector2i(t.layout.pieces[n_tile_bed.target].x,t.layout.pieces[n_tile_bed.target].y),true)==n_tile,"north floor tile persists")

	# Direct check of ground_reason deduplication priority order
	var combo_site:=B.make("soil",B.HOME,Vector2i(10,-3))
	t.layout.pieces[t.layout.uid()]=B.make("tile",B.HOME,Vector2i(10,-3))
	t.layout.improved[t.layout.ground_key(B.HOME,Vector2i(11,-3))]=3
	t.layout.reindex()
	var combo_reason:=Farm.ground_reason(t.layout,combo_site)
	check(combo_reason=="石板铺装、地基已加固、松砂，保留预制框","priority deduplicated ground reason: "+combo_reason)

func atomic_rejections():
	start()
	boost()
	_place_tile_under("plot3",Vector2i(0,0))
	var plan:=t.retrofit_plan("garden")
	good(plan)

	# Empty, duplicates, invalid types, foreign/missing/locked/kept/earth IDs, forbidden groups
	var before:=fingerprint()
	for bad_sel in [[],["plot0","plot0"],[""],[123],["nonexistent"],["plot6"],["plot3"]]:
		bad(t.retrofit_plots("garden",bad_sel),"reject invalid selection "+str(bad_sel))
		check(fingerprint()==before,"atomic zero mutation for "+str(bad_sel))
	for bad_group in ["loan","glass","coast"]:
		bad(t.retrofit_plan(bad_group),"plan rejects "+bad_group)
		bad(t.retrofit_plots(bad_group,["plot0"]),"plots reject "+bad_group)
		check(fingerprint()==before,"zero mutation for forbidden group "+bad_group)

	# Partial batch containing one invalid/kept bed alongside valid ready bed must reject whole batch
	bad(t.retrofit_plots("garden",["plot0","plot3"],plan.stamp),"mixed valid+kept selection rejects whole batch")
	check(fingerprint()==before,"whole-batch rejection leaves plot0 untouched")

	# Stale tile added on ready bed after stamp
	var p4_site:Dictionary=t.layout.pieces.plot4.duplicate()
	good(t.remove("plot4",true,false))
	good(t.decorate(B.make("tile",B.HOME,Vector2i(p4_site.x,p4_site.y))))
	good(t.move("plot4",p4_site))
	before=fingerprint()
	bad(t.retrofit_plots("garden",["plot0"],plan.stamp),"stale tile invalidates stamp even for untouched bed")
	check(fingerprint()==before,"zero mutation on stale tile stamp")

	# Stale improved added under ready bed after stamp
	start()
	boost()
	plan=t.retrofit_plan("garden")
	var p4_cur:Dictionary=t.layout.pieces.plot4
	t.layout.improved[t.layout.ground_key(B.HOME,Vector2i(p4_cur.x,p4_cur.y))]=3
	before=fingerprint()
	bad(t.retrofit_plots("garden",["plot0"],plan.stamp),"stale improved invalidates stamp")
	check(fingerprint()==before,"zero mutation on stale improved stamp")

	# Stale floor tile swapped under kept frame after stamp
	start()
	boost()
	var old_tile:=_place_tile_under("plot3",Vector2i(0,0))
	plan=t.retrofit_plan("garden")
	var p3_site:Dictionary=t.layout.pieces.plot3.duplicate()
	good(t.remove("plot3",true,false))
	good(t.remove(old_tile,false,false))
	good(t.decorate(B.make("tile",B.HOME,Vector2i(p3_site.x,p3_site.y))))
	good(t.move("plot3",p3_site))
	before=fingerprint()
	bad(t.retrofit_plots("garden",["plot0"],plan.stamp),"swapped tile under kept frame invalidates stamp")
	check(fingerprint()==before,"zero mutation on swapped floor tile stamp")

	# Stale occupancy change after stamp (move plot5 elsewhere)
	start()
	boost()
	plan=t.retrofit_plan("garden")
	var p5_new:=Survey.new().find(t,B.make("soil",B.HOME,Vector2i(-21,-3)),"garden",true)
	check(not p5_new.is_empty(),"found destination for plot5")
	good(t.move("plot5",p5_new))
	before=fingerprint()
	bad(t.retrofit_plots("garden",["plot0"],plan.stamp),"moved bed invalidates stamp")
	check(fingerprint()==before,"zero mutation on occupancy/site change")

	# Stale base project & building project reservation
	start()
	boost()
	plan=t.retrofit_plan("garden")
	t.projects["base"]={"id":"base","name":"地基加固","kind":"base","changes":{t.layout.ground_key(B.HOME,Vector2i(t.layout.pieces.plot3.x,t.layout.pieces.plot3.y)):3}}
	var p_base:=t.retrofit_plan("garden")
	check("plot3" in p_base.busy and p_base.reasons.plot3=="地基正在加固中","base project locks bed")
	before=fingerprint()
	bad(t.retrofit_plots("garden",["plot0"],plan.stamp),"stale base project invalidates stamp")
	bad(t.retrofit_plots("garden",["plot3"]),"base project blocks locked bed even without stamp")
	check(fingerprint()==before,"zero mutation on base project lock")
	t.projects.erase("base")

	var old_box:=B.make("camp",B.HOME,Vector2i(t.layout.pieces.plot3.x,t.layout.pieces.plot3.y))
	t.projects["barn"]={"id":"barn","name":"谷仓","kind":"building","old":old_box}
	var p_bld:=t.retrofit_plan("garden")
	check("plot3" in p_bld.busy and p_bld.reasons.plot3=="已为在建工程保留","building old footprint locks bed")
	before=fingerprint()
	bad(t.retrofit_plots("garden",["plot0"],plan.stamp),"stale building project invalidates stamp")
	bad(t.retrofit_plots("garden",["plot3"]),"building old footprint blocks locked bed")
	check(fingerprint()==before,"zero mutation on building reservation lock")
	t.projects.erase("barn")

	# Active student work lock (field_locked)
	start()
	boost()
	good(t.manual(["plot2"],"water"))
	good(t.manual(["plot3"],"sow","wheat"))
	plan=t.retrofit_plan("garden")
	assign(0,"water",1,{"group":"garden"})
	jump(14)
	check(t.staff.field_locked("plot3"),"plot3 actively worked by student")
	var work_plan:=t.retrofit_plan("garden")
	check("plot3" in work_plan.busy and work_plan.reasons.plot3=="同学正在作业，请等收工","active student work reported in plan")
	before=fingerprint()
	bad(t.retrofit_plots("garden",["plot2"],plan.stamp),"active work invalidates prior stamp")
	bad(t.retrofit_plots("garden",["plot3"]),"active work blocks locked bed")
	check(fingerprint()==before,"zero mutation on active work lock")
	good(t.retrofit_plots("garden",["plot2"],work_plan.stamp),"unlocked bed with fresh stamp succeeds")

	# Active tractor lane lock (occupied_lane)
	start()
	boost()
	build_now("kitchen")
	build_now("well")
	good(t.reclaim(0,0,false,true))
	t.projects["field:0"].remaining=0
	good(t.complete_project("field:0"))
	var b0:=t.decorate(B.make("soil",B.NORTH,B.field_loc(0,0)))
	var b1:=t.decorate(B.make("soil",B.NORTH,B.field_loc(0,1)))
	good(b0)
	good(b1)
	build_now("shed")
	build_now("smeltery")
	good(t.make_tractor())
	t.staff.pupils.arisu_maid.cert=true
	t.staff.drivers=["arisu_maid"]
	var lane_plan:=t.retrofit_plan("n0")
	good(lane_plan)
	var b0_site:Dictionary=t.layout.pieces[b0.target]
	t.staff.orders["0/arisu_maid"]={
		"who":"arisu_maid","day":t.day,"half":0,"job":"plant","group":"n0",
		"started":true,"plots":[b1.target],
		"drive":{"rows":[b0_site.x,b0_site.y,b0_site.x+5,b0_site.y+4]},
	}
	check(t.occupied_lane(b0_site) and not t.staff.field_locked(b0.target),"b0 blocked by tractor lane only")
	var lane_busy_plan:=t.retrofit_plan("n0")
	check(b0.target in lane_busy_plan.busy and lane_busy_plan.reasons[b0.target]=="农机正在通行，请等收工","tractor lane reason")
	before=fingerprint()
	bad(t.retrofit_plots("n0",[b0.target],lane_plan.stamp),"stale tractor lane invalidates stamp")
	bad(t.retrofit_plots("n0",[b0.target]),"tractor lane blocks bed")
	check(fingerprint()==before,"zero mutation on tractor lane lock")

	# Ineligible teacher (at sea / in mine)
	start()
	boost()
	t.flags.offered=1
	good(t.enter_mine("copper"))
	var mine_plan:=t.retrofit_plan("garden")
	bad(mine_plan,"plan not ok when teacher in mine")
	check(mine_plan.ready.size()==6 and mine_plan.beds.size()==6 and not mine_plan.stamp.is_empty(),"plan still reports bed breakdown when ineligible")
	before=fingerprint()
	bad(t.retrofit_plots("garden",["plot0"]),"plots fail when teacher in mine")
	check(fingerprint()==before,"zero mutation when teacher in mine")

	# Already-earth bed rejection
	start()
	boost()
	good(t.retrofit_plots("garden",["plot0"]))
	before=fingerprint()
	bad(t.retrofit_plots("garden",["plot0"]),"cannot retrofit already-earth bed")
	check(fingerprint()==before,"zero mutation on repeated single-bed retrofit")

func run():
	SLOT="user://qa_retrofit_mixed.json"
	strict_compat()
	mixed_garden_and_partial()
	single_bed_and_banks_and_north()
	atomic_rejections()
	if is_instance_valid(sim):sim.free()
	for ext in ["",".previous",".writing"]:
		if FileAccess.file_exists(SLOT+ext):DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT+ext))
	print("PASS" if not errors else "FAIL"," retrofit mixed ",tests-errors,"/",tests)
	quit(int(errors>0))
