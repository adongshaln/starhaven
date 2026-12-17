extends SceneTree

const V = preload("res://scripts/sim/ValleyState.gd")
const EngineScript = preload("res://scripts/sim/LifeSimEngine.gd")
const MainScript = preload("res://scripts/Main.gd")
const World = preload("res://scripts/world/ValleyWorld.gd")
var count := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func check(condition: bool, description: String) -> bool:
	count += 1
	if not condition:
		failures += 1
		printerr("FAIL ",description)
	return condition


func _run() -> void:
	_agriculture()
	_calendar_and_save()
	_complete_story()
	await _scene()
	print("Valley checks %d/%d PASS" % [count-failures,count])
	quit(0 if failures==0 else 1)


func _agriculture() -> void:
	var v := V.new()
	check(not v.started() and v.construction()==0 and v.points==0,"start with an unbuilt settlement")
	check(not v.act_on_field(0,"wheat","sunny").ok,"prologue gates actions")
	v.intro=V.NARRATIVE.size()
	check(v.plot_count()==6 and v.ready_count()==1,"six plots with one first harvest")
	check(not v.act_on_field(-1,"wheat","sunny").ok and not v.act_on_field(8,"wheat","sunny").ok,"plot bounds")
	check(not v.act_on_field(3,"tomato","sunny").ok and not v.act_on_field(3,"carrot","sunny").ok,"seed restrictions and funds")
	check(v.act_on_field(3,"wheat","sunny").ok,"wheat can always restart economy")
	v.advance(70.0,"sunny")
	check(v.stage(3)==0,"dry soil does not grow")
	check(v.act_on_field(3,"wheat","sunny").kind=="water","watering is separate")
	v.advance(10.0,"sunny")
	check(v.stage(3)==2 and is_equal_approx(v.plots[3].age,14.0),"Alice boosts only time she leads")
	v.set_leader("hoshino")
	v.advance(12.9,"sunny")
	check(v.stage(3)==2,"crop not ready before threshold")
	v.advance(.11,"cloudy")
	check(v.stage(3)==3 and v.act_on_field(3,"wheat","sunny").kind=="harvest","maturity and collection")
	check(v.stock.wheat==3 and v.stage(3)==-1,"one yield per crop")
	var before := v.to_dict()
	for n in [-1,0,4,100]:
		check(not v.offer("wheat",n,1).ok and v.to_dict()==before,"invalid offering is atomic")
	check(not v.offer("other",1,1).ok and not v.build("kitchen").ok,"invalid key and insufficient funds")
	check(v.offer("wheat",1,1).earned==13 and v.stock.wheat==2,"partial offering with blessing")
	check(v.offer("wheat",2,2).earned==20 and v.points==33,"normal price and exact debit")
	check(v.build("kitchen").ok and v.points==3 and v.construction()==10,"build first kitchen")
	check(not v.build("kitchen").ok and v.construction()==10,"no duplicate construction")
	check(not v.cook("tomato",1).ok,"insufficient ingredients")
	v.act_on_field(1,"wheat","cloudy")
	var joy := v.joy
	check(v.cook("carrot",1).ok and v.joy-joy==8,"Hoshino cooking bonus")
	v.set_leader("hina_dress")
	v.act_on_field(5,"wheat","sunny")
	v.advance(3.9,"sunny")
	check(v.stage(5)==0,"irrigation delay")
	v.advance(1.1,"sunny")
	check(v.stage(5)==1 and is_equal_approx(v.plots[5].age,1.0),"no retroactive growth")
	v.set_leader("ako_dress")
	check(v.build_cost("well")==64,"Ako discount")
	v.act_on_field(3,"wheat","sunny")
	v.advance(0.0,"rainy")
	check(v.stage(3)==1 and v.plots[3].age==0,"rain waters without aging")
	v.points=1000
	check(not v.build("hall").ok,"points alone cannot finish")
	v.act_on_field(4,"wheat","sunny")
	check(v.build("well").ok and v.stage(4)==1,"well irrigates existing fields")
	check(v.build("glasshouse").ok and v.act_on_field(1,"tomato","sunny").ok and v.stage(1)==1,"greenhouse unlocks tomatoes with irrigation")
	check(v.build("barn").ok and v.plot_count()==9 and v.act_on_field(8,"pumpkin","sunny").ok,"barn unlocks south row and pumpkins")
	check(v.build("mill").ok and v.quantity("wheat")==5,"mill improves wheat")
	check(v.construction()==72 and v.joy<75 and not v.build("hall").ok,"happiness requirement")
	var team := V.new()
	team.intro=4
	var r := team.collaborate("wheat","sunny")
	check(r.ok and r.jobs==4 and team.stage(0)==-1 and team.stage(2)==1 and team.stage(3)==0,"harvest then water then sow")
	check(not team.collaborate("wheat","sunny").ok,"no concurrent work orders")
	team.advance(12,"sunny")
	check(team.help_in==0.0 and team.collaborate("wheat","sunny").ok,"cooldown expires")
	team.points=5
	team.advance(150,"rainy")
	team.collaborate("pumpkin","rainy")
	check(team.points>=0,"team cannot overdraw")
	for i in 20:
		team.act_on_field(i%6,"wheat","rainy")
		team.advance(30,"rainy")
	check(team.stock.wheat>0,"repeat farm cycle")


func _calendar_and_save() -> void:
	var e := EngineScript.new()
	root.add_child(e)
	e.planner.api_key = ""
	e.enable_world_simulation()
	var v := e.valley
	v.intro=4
	e.set_weather("rainy")
	check(v.stage(2)==1,"engine weather to farm")
	e.set_weather("sunny")
	v.act_on_field(0,"wheat","sunny")
	var rel := e.rel_graph.get_affinity(e.PLAYER_ID,"yuuka_pajama")
	check(v.fulfill(1,0).ok and v.stock.wheat==1,"first daily wish")
	check(e.rel_graph.get_affinity(e.PLAYER_ID,"yuuka_pajama")==rel+4 and e.get_resident("yuuka_pajama").long_term_memories.size()>0,"wish changes actual resident")
	check(not v.fulfill(1,0).ok,"no repeated daily reward")
	e.step(4.0,0.0,{},true)
	check(is_equal_approx(v.plots[2].age,11.2),"growth outside farm")
	e.jump_to_hour(9.0)
	check(v.stage(2)==3,"clock jump")
	v.collaborate("wheat","sunny")
	v.offer("wheat",3,1)
	v.build("kitchen")
	v.set_leader("hoshino")
	v.selected_seed="carrot"
	check(v.ledger.income-v.ledger.building_cost-v.ledger.seed_cost==v.points,"ledger reconciles")
	e.journal.stamps=8
	var file := "user://test_valley_%d_%d.json" % [OS.get_process_id(),Time.get_ticks_usec()]
	var copy := EngineScript.new()
	root.add_child(copy)
	copy.planner.api_key=""
	check(e.save_to_file(file) and copy.load_from_file(file),"write and reload")
	var other := copy.valley
	check(other.to_dict()==v.to_dict() and other.built==["kitchen"] and copy.journal.stamps==8,"farm, team, cooldown and postal stamps round trip")
	check(not other.fulfill(1,0).ok,"reload prevents reward replay")
	copy.jump_to_hour(6)
	check(copy.current_day==2 and other.fulfilled.is_empty() and other.wish(2,0)!=v.wish(1,0),"overnight wish rotation")
	check(other.help_in==0,"recovery across midnight")
	check(other.selected_seed=="carrot" and other.ledger.income==0 and other.last_day.income==v.ledger.income,"new ledger and stored seed")
	check(other.last_day.joy_change==other.joy-32 and other.joy==v.joy-2,"ledger includes all daytime gains and missed meal penalty")
	check(copy.save_to_file(file) and copy.load_from_file(file) and other.last_day.day==1,"previous day survives restart")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(file))
	data.erase("valley")
	var handle := FileAccess.open(file,FileAccess.WRITE)
	handle.store_string(JSON.stringify(data))
	handle.close()
	check(copy.load_from_file(file) and copy.journal.stamps==8 and not other.started() and other.points==0,"migrate old town")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	e.free()
	copy.free()


func _complete_story() -> void:
	# No save edits, free money or debug unlocks. Start with the one golden plot.
	var v := V.new()
	v.intro = V.NARRATIVE.size()
	for round_id in 14:
		for i in v.plot_count():
			if v.stage(i)==3: v.act_on_field(i,"wheat","sunny")
		if "kitchen" in v.built:
			while v.joy<75 and v.stock.wheat>=2:
				v.cook("wheat",1)
		for key: String in V.CROPS:
			if v.stock[key]>0: v.offer(key,v.stock[key],1)
		for plan: String in ["kitchen","well","glasshouse","mill","barn","hall"]:
			if v.blocked(plan)=="": v.build(plan)
		if v.chapter()==5: break
		for i in v.plot_count():
			var seed := "pumpkin" if "barn" in v.built and v.points>=16 else "wheat"
			if v.stage(i)==-1: v.act_on_field(i,seed,"sunny")
			if v.stage(i)==0: v.act_on_field(i,seed,"sunny")
		v.advance(90.0,"sunny")
	print("Harvest festival: points=%s, harvests=%s, meals=%s, joy=%d, construction=%d" % [v.points,v.harvests,v.meals,v.joy,v.construction()])
	check(v.ledger.income==v.points+v.ledger.building_cost+v.ledger.seed_cost,"entire story balances")
	check(v.points>=0 and v.construction()==100 and v.joy>=75 and v.chapter()==5,"zero-point start to harvest festival")
	check(v.act_on_field(0,"wheat","rainy").ok,"post-story farming remains playable")


func _scene() -> void:
	var main := MainScript.new()
	main.auto_run_smoke_test = false
	root.add_child(main)
	main.audio_manager.set_muted(true,false)
	main.sim_engine.planner.api_key=""
	main.enable_big_world_mode(false,true)
	var hud := main.valley_hud
	var view := main.valley_world
	var v := main.sim_engine.valley
	check(hud.mode=="story" and main.view_mode==main.ViewMode.VIEW_VALLEY,"new town defaults to story")
	for i in 4: hud._advance_intro(false)
	check(v.started() and hud.mode=="","continue to map")
	for i in 9:
		await physics_frame
		await process_frame
	check(view.students.size()==4 and view.sites.size()==6,"team and six locations in scene")
	_check_sites(view, false)
	check(view.pick(view.camera.unproject_position(view.gem.position))=="altar","floating crystal opens altar")
	check(view.pick(view.camera.unproject_position(World.BRIDGE))=="bridge","bridge opens street")
	var map := view.get_world_3d().navigation_map
	var origin := view.students[v.leader].global_position as Vector3
	for i in 9:
		var point := World.plot_pos(i)
		var screen := view.camera.unproject_position(point+Vector3.UP*.23)
		check(view.pick(screen)=="plot%d"%i,"pick plot %d"%i)
		var destination := point+Vector3.BACK*1.53
		var path := NavigationServer3D.map_get_path(map,origin,destination,true)
		check(not path.is_empty() and path[-1].distance_to(destination)<.46,"reachable field %d"%i)
	hud._click("plot0")
	hud._click("altar")
	check(v.stock.wheat==3 and hud.mode=="altar","harvest into altar")
	hud._offer("wheat",3)
	hud._build("kitchen")
	check(v.points==9 and view.sites.kitchen.get_meta("asset")=="kitchen","site replacement")
	hud._work_plan()
	hud._start_work()
	check(v.help_rounds==1,"cooperate")
	hud._wishes()
	hud.close()
	hud._skip(60)
	main._leave_valley()
	await process_frame
	check(main.view_mode==main.ViewMode.VIEW_DISTRICT and not main.sim_engine.valley_active and main.hud.visible,"return to streets")
	main.enter_valley()
	check(main.valley_hud.mode=="" and main.valley_world.sites.kitchen.get_meta("asset")=="kitchen","town survives return")
	_check_models(main.valley_world)
	main.set_process(false)
	main.audio_manager.stop_all_and_release()
	await create_timer(.2).timeout
	main.queue_free()
	await process_frame
	await process_frame
	check(get_nodes_in_group("chibi_agents").is_empty(),"no duplicate agents after teardown")


func _check_sites(view: World, built: bool) -> void:
	for key: String in V.PLANS:
		var id: String = key if built else V.PLANS[key].old
		var model: Node3D = view.sites[key]
		var center := World.Models.bounds(model).get_center()
		check(model.scene_file_path.ends_with("/"+id+".glb") and
				view.pick(view.camera.unproject_position(center)) == key, "click %s at its mesh center" % id)


func _check_models(view: World) -> void:
	# Load a completed town with one plot of each crop halfway through growth.
	var data := view.state.to_dict()
	data.built.assign(V.PLANS.keys())
	for i in V.CROPS.size():
		var crop: String = V.CROPS.keys()[i]
		data.plots[i] = {"crop":crop,"age":V.CROPS[crop].minutes*.5,"wet":true,"dry":0.0}
	view.state.restore(data)
	view.update_layout()
	_check_sites(view, true)
	check(view.blades.get_parent()==view.sites.mill and view.blades.position.is_equal_approx(Vector3(0,2.99,1.59)),"mill blade pivot")
	for stage in [2,3]:
		for i in V.CROPS.size():
			var id: String = V.CROPS.keys()[i] + ("_young" if stage==2 else "")
			var plot := view._plots[i]
			check(plot.get_child(0).scene_file_path.ends_with("/watered.glb") and
					plot.get_child(1).scene_file_path.ends_with("/"+id+".glb"),"field swaps to "+id)
		if stage==2:
			view.state.advance(90,"sunny")
			view.update_layout()
	view.sim.set_weather("sunny")
	view.sim.jump_to_hour(12.0)
	view.tick(.1,1,false)
	check(view._lanterns.size()==14 and view._lanterns.all(func(lamp): return not lamp.visible),"daylight switches off post and bridge lights")
	var angle := view.blades.rotation.z
	view.sim.jump_to_hour(21.0)
	view.tick(.1,1,false)
	check(view._lanterns.all(func(lamp): return lamp.visible and lamp.light_energy>0.0),"night lighting reaches the bridge")
	check(not is_equal_approx(view.blades.rotation.z,angle),"windmill turns")
