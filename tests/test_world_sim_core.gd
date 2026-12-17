extends SceneTree

const World = preload("res://scripts/world/WorldCatalog.gd")
const Furniture = preload("res://scripts/FurnitureCatalog.gd")
const Catalog = preload("res://scripts/CharacterCatalog.gd")
const Resident = preload("res://scripts/sim/ResidentLifeState.gd")
const EngineUnderTest = preload("res://scripts/sim/LifeSimEngine.gd")

const YUUKA: String = "yuuka_pajama"
const NOA: String = "noa_pajama"
const MIKA: String = "mika"
const HINA: String = "hina_dress"
const RED_201: String = "apt_red_201"
const RED_202: String = "apt_red_202"
const GREEN_201: String = "apt_green_201"
const CAFE: String = "shop_cafe"
const GAMEDEV: String = "club_gamedev"

var engine: EngineUnderTest
var _engines: Array[EngineUnderTest] = []
var _save_path: String
var _case: int = 0
var _failures: int = 0


func _initialize() -> void:
	_save_path = "user://test_world_w1_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	_run.call_deferred()


func _run() -> void:
	var cases: Array[Callable] = [
		_test_catalog, _test_backdrops, _test_personal_layouts, _test_population,
		_test_commute, _test_destination_tasks, _test_return_home, _test_offscreen_reflection,
		_test_encounters, _test_invites, _test_layout_isolation, _test_save_roundtrip,
	]
	for test: Callable in cases:
		_case += 1
		var before: int = _failures
		engine = _make_engine()
		test.call()
		for instance: EngineUnderTest in _engines:
			instance.free()
		_engines.clear()
		if _failures == before:
			print("[%02d/12] PASS %s" % [_case, test.get_method()])
	if FileAccess.file_exists(_save_path):
		_expect(DirAccess.remove_absolute(_save_path) == OK, "Remove temporary save")
	print("%d/12 PASS" % (cases.size() - _failures) if _failures == 0 else "%d failed assertions" % _failures)
	quit(0 if _failures == 0 else 1)


func _expect(condition: bool, message: String) -> bool:
	if not condition:
		_failures += 1
		printerr("[%02d/12] FAIL %s" % [_case, message])
	return condition


func _make_engine() -> EngineUnderTest:
	var instance: EngineUnderTest = EngineUnderTest.new()
	root.add_child(instance)
	instance.planner.api_key = ""
	_engines.append(instance)
	return instance


func _register(id: String) -> Resident:
	return engine.register_resident(id, Catalog.create_profile(id), World.get_home_space_for_character(id))


func _test_catalog() -> void:
	var districts: PackedStringArray = World.get_all_district_ids()
	_expect(districts.size() == 3 and World.get_all_districts().size() == 3, "Three districts")
	var spaces: PackedStringArray = World.get_all_space_ids()
	_expect(spaces.size() == 17 and spaces.has("outdoor_park"), "All 16 interiors and the separately listed park")
	var seen: Dictionary = {}
	var owners: Dictionary = {}
	var expected_buildings: Dictionary = {World.RESIDENTIAL: 5, World.COMMERCIAL: 4, World.ACADEMY: 2}
	for district_id: String in districts:
		var bounds: Rect2 = World.get_district(district_id)["bounds"]
		_expect(bounds == Rect2(-14.0, -11.0, 28.0, 22.0), "District coordinates: " + district_id)
		var buildings: Array[Dictionary] = World.get_enterable_buildings(district_id)
		_expect(buildings.size() == expected_buildings[district_id], "Core building count: " + district_id)
		for building: Dictionary in buildings:
			var pos: Vector3 = building["pos"]
			var door: Vector3 = building["door_world_pos"]
			_expect(bounds.has_point(Vector2(pos.x, pos.z)) and bounds.has_point(Vector2(door.x, door.z)), "Building and door within bounds")
			_expect(building["enterable"] and FileAccess.file_exists(building["glb_path"]), "Core GLB exists: " + str(building["glb_path"]))
			_expect(World.get_building(building["building_id"]) == building, "Building lookup returns its metadata")
			for id: String in building["unit_space_ids"]:
				var space: Dictionary = World.get_space(id)
				_expect(not seen.has(id) and space.get("building_id") == building["building_id"]
					and World.get_district_for_space(id) == district_id, "Unique unit linked to its building: " + id)
				seen[id] = true
				for owner: String in space["owner_char_ids"]:
					_expect(not owners.has(owner), "Unique home for " + owner)
					owners[owner] = id
		for space: Dictionary in World.get_spaces_in_district(district_id):
			_expect(seen.has(space["space_id"]), "District space is addressable by its building")
	_expect(seen.size() == spaces.size() and owners.size() == 16, "Every registered space and all 16 owners are linked")
	for id: String in Catalog.get_all_character_ids():
		_expect(owners.get(id) == World.get_home_space_for_character(id), "Canonical address for " + id)
	_expect(not World.is_space_open(CAFE, 8.499) and World.is_space_open(CAFE, 8.5)
		and not World.is_space_open(CAFE, 22.0) and World.is_space_open(RED_201, 23.99), "Open hours use inclusive opening and exclusive closing")
	_expect(World.get_preferred_outing_spaces(HINA, 10.0).front() == "club_prefect"
		and World.get_preferred_outing_spaces(HINA, 15.0).front() == CAFE
		and World.get_preferred_outing_spaces("arisu_maid", 13.0).front() == GAMEDEV, "Character and time drive outing preferences")


func _test_backdrops() -> void:
	var total: int = 0
	for district_id: String in World.get_all_district_ids():
		var bounds: Rect2 = World.get_district(district_id)["bounds"]
		var district_backdrops: Array[Dictionary] = World.get_backdrop_buildings(district_id)
		var street_side: int = 0
		for building: Dictionary in district_backdrops:
			var path: String = building["glb_path"]
			var pos: Vector3 = building["pos"]
			_expect(FileAccess.file_exists(path) and path.get_file().begins_with("kk_"), "Lightweight GLB exists: " + path)
			_expect(bounds.has_point(Vector2(pos.x, pos.z)) and building["district_id"] == district_id, "Backdrop is in its district")
			_expect(not building["enterable"] and not building["cast_shadow"]
				and building["use_multimesh_batch"] and not building["allow_realtime_light"], "Backdrop rendering budget: " + str(building["backdrop_id"]))
			_expect(building["has_street_collider"] == (pos.z < 6.0), "Only sidewalk fronts have collision")
			street_side += int(building["has_street_collider"])
			total += 1
		_expect(street_side > 0 and street_side < district_backdrops.size(), "Street and rear backdrops are both represented")
	_expect(total >= 15, "At least 15 background buildings")


func _test_personal_layouts() -> void:
	var expected: Dictionary = {
		"room_ako": ["bed_default", "desk_default", "fridge_default", "sofa_default", "none", "none"],
		"room_hina": ["kk_double_bed", "desk_default", "none", "kk_plush_sofa", "ba_prefect_archive_wall", "ba_hina_upright_piano"],
		"room_abydos": ["ba_hoshino_whale_daybed", "desk_default", "fridge_default", "ba_peroro_sofa", "ba_loaded_bookcase", "ba_shiroko_road_bike_rack"],
		RED_201: ["bed_default", "ba_yuuka_accounting_station", "kk_mint_fridge", "sofa_default", "ba_loaded_bookcase", "ba_coffee_bar"],
		RED_202: ["bed_default", "desk_default", "kk_mint_fridge", "kk_plush_sofa", "ba_bookshop_library_wall", "kk_bistro_table"],
		"apt_red_301": ["kk_double_bed", "ba_aru_boss_desk", "none", "kk_plush_sofa", "kk_dresser_cabinet", "ba_tv_console"],
		GREEN_201: ["ba_mika_canopy_bed", "none", "ba_gelato_counter", "ba_peroro_sofa", "kk_dresser_cabinet", "ba_mika_princess_vanity"],
		"apt_green_202": ["bed_default", "none", "kk_mint_fridge", "sofa_default", "ba_mari_chapel_nook", "kk_bistro_table"],
		"apt_green_301": ["bed_default", "desk_default", "ba_gelato_counter", "kk_plush_sofa", "kk_dresser_cabinet", "ba_kazusa_guitar_corner"],
		"apt_green_302": ["ba_kisaki_lacquer_bed", "none", "none", "none", "ba_kisaki_antique_shelf", "ba_kisaki_oriental_tea_pavilion"],
		"dorm_gamedev": ["kk_double_bed", "ba_gamedev_dev_cluster", "fridge_default", "ba_peroro_sofa", "ba_loaded_bookcase", "ba_midori_art_easel"],
		GAMEDEV: ["none", "ba_gamedev_dev_cluster", "fridge_default", "ba_peroro_sofa", "ba_loaded_bookcase", "ba_arcade"],
		"club_prefect": ["none", "ba_prefect_command_desk", "none", "kk_plush_sofa", "ba_prefect_archive_wall", "ba_coffee_bar"],
		"shop_angel24": ["none", "ba_angel24_checkout", "ba_angel24_gondola", "ba_angel24_window_bar", "none", "ba_coffee_bar"],
		CAFE: ["none", "none", "ba_gelato_counter", "ba_cafe_bistro_booth", "ba_bakery_rack_decor", "ba_cafe_service_counter"],
		"shop_bookshop": ["none", "none", "ba_bookshop_bakery_rack", "kk_plush_sofa", "ba_bookshop_library_wall", "ba_bookshop_bistro"],
		"outdoor_park": ["none", "none", "none", "none", "none", "none"],
	}
	var themes: Dictionary = {}
	var zones: PackedStringArray = Furniture.get_zone_ids()
	for id: String in World.get_all_space_ids():
		var space: Dictionary = World.get_space(id)
		var layout: Dictionary = space["default_layout"]
		var whitelist: Dictionary = space["default_whitelist"]
		var derived: Dictionary = {"Window_01": ["window_gaze"], "Room": ["wander"]}
		_expect(layout.size() == zones.size(), "Six slots: " + id)
		_expect(not themes.has(space["interior_theme"]), "Distinct theme: " + id)
		themes[space["interior_theme"]] = true
		for i: int in zones.size():
			var zone: String = zones[i]
			var item_id: String = str(layout.get(zone, ""))
			_expect(item_id == expected[id][i], "Personal furnishing in %s / %s" % [id, zone])
			if item_id == "none":
				continue
			var spec: Dictionary = Furniture.get_item_spec(zone, item_id)
			if _expect(not spec.is_empty(), "Catalog furniture exists: " + item_id):
				_expect(not derived.has(spec["furniture_id"]), "Unique furniture ID in %s / %s" % [id, zone])
				derived[spec["furniture_id"]] = Array(spec["actions"])
		if id == RED_201:
			derived["Desk_01"] = ["study"]
			derived["Fitness_01"] = ["stretch_exercise"]
		if id == "outdoor_park":
			derived["Sofa_01"] = ["rest", "play_phone"]
		_expect(whitelist == derived, "Whitelist matches furniture exactly: " + id)
	var club: Dictionary = World.get_space(GAMEDEV)["default_whitelist"]
	_expect(club.get("Arcade_01") == ["play_arcade"] and not club.has("Bed_01"), "Club has the arcade and zero beds")


func _test_population() -> void:
	_expect(not engine.world_mode_enabled, "World is explicitly opt-in")
	var noa: Resident = engine.register_resident(NOA, Catalog.create_profile(NOA))
	noa.in_room = false
	noa.add_long_term_memory("旧记忆")
	noa.add_diary_entry(1, "旧手账", "明天见")
	engine.rel_graph.set_affinity(engine.PLAYER_ID, NOA, 47.0)
	engine.enable_world_simulation()
	_expect(engine.residents.size() == 16 and engine.space_layouts.size() == 17, "Every resident and layout initialized")
	for id: String in Catalog.get_all_character_ids():
		var state: Resident = engine.get_resident(id)
		if _expect(state != null, "Resident exists: " + id):
			var home: String = World.get_home_space_for_character(id)
			_expect(state.current_space_id == home and state.home_space_id == home and state.in_room, "Resident active at home: " + id)
			_expect(state.day_plan[0]["space"] == home, "Default daily plan rebased: " + id)
	_expect(noa == engine.get_resident(NOA) and noa.long_term_memories == ["旧记忆"]
		and noa.diary_entries[0]["summary"] == "旧手账"
		and engine.rel_graph.get_affinity(engine.PLAYER_ID, NOA) == 47.0, "Existing V2 resident progress survives activation")
	var residential: Dictionary = engine.get_district_occupancy_summary(World.RESIDENTIAL)
	var academy: Dictionary = engine.get_district_occupancy_summary(World.ACADEMY)
	_expect(residential["total_residents"] == 13 and academy["total_residents"] == 3
		and residential["buildings"].size() == 5 and academy["buildings"].size() == 2, "Home occupancy follows the address table")

	var mika: Resident = engine.get_resident(MIKA)
	engine.jump_to_hour(14.0)
	mika.day_plan.clear()
	engine.step(0.25, 0.0)
	_expect(mika.is_commuting and mika.commute_target_space == CAFE
		and is_equal_approx(mika.outing_cooldown_until_min, 14.0 * 60.0 + 90.0), "Daytime outings pick an open favorite and set a 90-minute cooldown")
	engine.enable_world_simulation()
	_expect(mika.is_commuting and mika.commute_target_space == CAFE, "Repeated activation preserves live commutes")


func _test_commute() -> void:
	engine.enable_world_simulation(false)
	var yuuka: Resident = _register(YUUKA)
	var starts: Array[Dictionary] = []
	var arrivals: Array[Dictionary] = []
	engine.resident_commute_started.connect(func(id: String, from: String, to: String, minutes: float, reason: String) -> void:
		starts.append({"id": id, "from": from, "to": to, "minutes": minutes, "reason": reason}))
	engine.resident_space_changed.connect(func(id: String, from: String, to: String) -> void:
		arrivals.append({"id": id, "from": from, "to": to}))
	_expect(not engine.start_resident_commute(YUUKA, RED_201) and not engine.start_resident_commute(YUUKA, "invalid"), "No-op and invalid destinations are rejected")
	engine.notify_sleep_entered(YUUKA)
	yuuka.task_queue.append(Resident.make_task("study", "Desk_01", 10.0, "", "test"))
	yuuka.pending_negotiation = {"created_total_min": engine.get_total_game_minutes()}
	var energy: float = yuuka.energy
	var hunger: float = yuuka.hunger
	_expect(engine.start_resident_commute(YUUKA, RED_202, "串门"), "Start same-district walk")
	_expect(yuuka.is_commuting and yuuka.commute_total_min == 6.0 and yuuka.current_space_id == RED_201
		and starts == [{"id": YUUKA, "from": RED_201, "to": RED_202, "minutes": 6.0, "reason": "串门"}], "Six-minute walking state and departure signal")
	_expect(yuuka.active_task.is_empty() and yuuka.task_queue.is_empty() and yuuka.pending_negotiation.is_empty(), "Departure clears room activities")
	_expect(engine.get_residents_in_space(RED_201).is_empty() and engine.get_residents_in_space(RED_202).is_empty(), "Commuters excluded from both rooms")
	engine.step(2.5, 0.0)
	var commuters: Array[Dictionary] = engine.get_commuting_residents()
	_expect(yuuka.is_commuting and yuuka.commute_remaining_min == 1.0 and arrivals.is_empty()
		and commuters.size() == 1 and is_equal_approx(commuters[0]["progress"], 5.0 / 6.0), "No early arrival, with render-ready progress")
	_expect(yuuka.energy < energy and yuuka.hunger < hunger and yuuka.active_task.is_empty(), "Simulate walking needs without assigning furniture")
	engine.step(0.5, 0.0)
	_expect(not yuuka.is_commuting and arrivals == [{"id": YUUKA, "from": RED_201, "to": RED_202}]
		and engine.get_residents_in_space(RED_202) == [YUUKA], "Arrive and signal at exactly six minutes")
	_expect(engine.start_resident_commute(YUUKA, CAFE, "搭电车"), "Start cross-district tram")
	_expect(starts.size() == 2 and starts[1]["minutes"] == 16.0
		and engine.get_district_occupancy_summary(World.COMMERCIAL)["commuting_count"] == 1, "Sixteen-minute tram and inbound district count")
	engine.step(7.5, 0.0)
	_expect(yuuka.is_commuting and yuuka.commute_remaining_min == 1.0 and arrivals.size() == 1, "Tram is still in transit at minute 15")
	engine.step(0.5, 0.0)
	_expect(not yuuka.is_commuting and arrivals.size() == 2 and arrivals[1]["to"] == CAFE
		and yuuka.today_events.back().contains("搭电车"), "Tram arrives at minute 16 and records the event")


func _test_destination_tasks() -> void:
	engine.enable_world_simulation(false)
	var yuuka: Resident = _register(YUUKA)
	engine.jump_to_hour(13.0)
	yuuka.day_plan = [
		Resident.make_plan_item(13.0, CAFE, "tea_party", "TeaSet_01", 6.0, "下午茶"),
		Resident.make_plan_item(14.0, GAMEDEV, "play_arcade", "Arcade_01", 6.0, "打街机"),
	]
	engine.step(8.1, 0.0)
	_expect(yuuka.current_space_id == CAFE and yuuka.active_task.get("action") == "tea_party"
		and yuuka.active_task.get("target") == "TeaSet_01", "Due café plan runs at the café after commuting")
	var rejected: Dictionary = engine.submit_direct_action(YUUKA, "Bed_01", "sleep")
	engine.notify_sleep_entered(YUUKA)
	_expect(rejected.get("verdict") == "refuse" and yuuka.active_task.get("action") != "sleep", "The café cannot dispatch sleep")
	engine.step(6.0, 0.0)
	_expect(yuuka.day_plan[0]["done"], "Complete the plan at its destination")
	engine.jump_to_hour(14.0)
	engine.step(8.1, 0.0)
	_expect(yuuka.current_space_id == GAMEDEV and yuuka.active_task.get("action") == "play_arcade"
		and yuuka.active_task.get("target") == "Arcade_01", "Open club plan uses its own arcade whitelist")


func _test_return_home() -> void:
	engine.enable_world_simulation(false)
	var noa: Resident = _register(NOA)
	engine.jump_to_hour(21.5)
	engine.start_resident_commute(NOA, "shop_bookshop", "", true)
	engine.step(0.5, 0.0)
	_expect(noa.is_commuting and noa.commute_target_space == RED_202 and noa.commute_reason.contains("打烊"), "Closing alone triggers a return before curfew")
	engine.unregister_resident(NOA)
	var mika: Resident = _register(MIKA)
	engine.jump_to_hour(22.25)
	engine.start_resident_commute(MIKA, CAFE, "", true)
	engine.step(0.5, 0.0)
	_expect(mika.is_commuting and mika.commute_target_space == GREEN_201 and mika.commute_reason.contains("夜深"), "Curfew has priority at 22:15")
	engine.step(7.5, 0.0)
	_expect(not mika.is_commuting and mika.current_space_id == GREEN_201, "Mika arrives at her own apartment")
	engine.step(16.0, 0.0)
	_expect(mika.last_reflected_day == engine.current_day and mika.diary_entries.size() == 1
		and mika.diary_entries[0]["summary"].contains("森绿公寓"), "Sleeping at home writes a diary that includes the trip")


func _test_offscreen_reflection() -> void:
	engine.enable_world_simulation(false)
	var hina: Resident = _register(HINA)
	engine.set_active_view_space("room_ako")
	engine.jump_to_hour(22.75)
	engine.planner.api_key = "fake_key_should_not_be_called"
	engine.planner.base_url = "http://127.0.0.1:1"
	var http_nodes: Array[String] = []
	var used_online: Array[bool] = []
	engine.planner.child_entered_tree.connect(func(child: Node) -> void:
		if child is HTTPRequest:
			http_nodes.append(str(child.name)))
	engine.planner.sleep_reflection_ready.connect(func(_request_id: int, id: String, _day: int, _reflection: Dictionary, online: bool, _note: String) -> void:
		if id == HINA:
			used_online.append(online))
	engine.notify_sleep_entered(HINA)
	engine.step(4.0, 0.0)
	_expect(used_online == [false] and hina.diary_entries.size() == 1, "Offscreen Hina reflects synchronously while an API key is configured")
	_expect(http_nodes.is_empty() and engine.planner.get_child_count() == 0, "No HTTPRequest was ever created")
	_expect(hina.pending_tomorrow_plan.size() >= 3 and hina.pending_tomorrow_plan.back()["space"] == "room_hina"
		and hina.pending_tomorrow_plan.back()["action"] == "sleep", "Offline next-day plan uses Hina's home and its furniture")
	var proposed: Dictionary = {"next_day_plan": [
		Resident.make_plan_item(12.0, CAFE, "tea_party", "TeaSet_01", 10.0, ""),
		Resident.make_plan_item(14.0, GAMEDEV, "play_arcade", "Arcade_01", 10.0, ""),
		Resident.make_plan_item(16.0, CAFE, "sleep", "Bed_01", 10.0, ""),
	]}
	var sanitized: Dictionary = engine.planner.sanitize_sleep_reflection(proposed,
		{"home_space_id": "room_hina", "space_whitelists": engine.space_whitelists}, engine.get_space_whitelist("room_hina"))
	var valid_actions: Array[String] = []
	for item: Dictionary in sanitized["next_day_plan"]:
		_expect(Resident.is_allowed_action(item["action"], item["target"], engine.get_space_whitelist(item["space"])),
			"Sleep reflection validates each plan item against its own space")
		valid_actions.append(item["action"])
	_expect(valid_actions.has("tea_party") and valid_actions.has("play_arcade"), "Sanitizer preserves valid cross-space activities")


func _test_encounters() -> void:
	engine.enable_world_simulation(false)
	var noa: Resident = _register(NOA)
	var mika: Resident = _register(MIKA)
	noa.day_plan.clear()
	mika.day_plan.clear()
	engine.jump_to_hour(12.0)
	engine.set_active_view_space("")
	engine.start_resident_commute(NOA, CAFE, "", true)
	engine.start_resident_commute(MIKA, CAFE, "", true)
	var affinity: float = engine.rel_graph.get_affinity(NOA, MIKA)
	var noa_social: float = noa.social
	var mika_social: float = mika.social
	engine.step(1.0, 0.0)
	_expect(noa.social > noa_social and mika.social > mika_social, "Residents in the same public space gain social need")
	_expect(engine.rel_graph.get_affinity(NOA, MIKA) == affinity + 1.0
		and engine.rel_graph.get_affinity(MIKA, NOA) == affinity + 1.0
		and noa.today_events.back().contains("偶遇") and mika.today_events.back().contains("偶遇"), "Symmetric +1 and events for the pair")
	engine.step(1.0, 0.0)
	_expect(engine.rel_graph.get_affinity(NOA, MIKA) == affinity + 1.0, "Encounter cannot repeat before its cooldown")
	engine.jump_to_hour(14.05)
	engine.step(1.0, 0.0)
	_expect(engine.rel_graph.get_affinity(NOA, MIKA) == affinity + 2.0, "Pair can encounter again after 120 minutes")


func _test_invites() -> void:
	engine.enable_world_simulation(false)
	var noa: Resident = _register(NOA)
	var mika: Resident = _register(MIKA)
	engine.rel_graph.set_affinity(engine.PLAYER_ID, NOA, 45.0)
	engine.rel_graph.set_affinity(engine.PLAYER_ID, MIKA, -50.0)
	var response: Dictionary = engine.invite_resident_to_space(NOA, CAFE)
	_expect(response["accepted"] and response["verdict"] == "accept" and noa.is_commuting
		and noa.commute_target_space == CAFE and noa.commute_reason == "应玩家邀请前往", "Friendly Noa accepts and departs")
	response = engine.invite_resident_to_space(MIKA, CAFE, true)
	_expect(not response["accepted"] and response["verdict"] == "refuse" and not mika.is_commuting
		and mika.current_space_id == GREEN_201, "Guarded Mika refuses and stays home")
	engine.rel_graph.set_affinity(engine.PLAYER_ID, MIKA, -20.0)
	response = engine.invite_resident_to_space(MIKA, CAFE, true)
	_expect(response["accepted"] and not mika.is_commuting and mika.current_space_id == CAFE, "Threshold is inclusive and instant invitations arrive immediately")


func _test_layout_isolation() -> void:
	engine.enable_world_simulation(false)
	var neighbor: Dictionary = engine.get_space_layout(RED_202)
	var ako: Dictionary = engine.get_space_layout("room_ako")
	var neighbor_actions: Dictionary = engine.get_space_whitelist(RED_202)
	var ako_actions: Dictionary = engine.get_space_whitelist("room_ako")
	var layout: Dictionary = engine.get_space_layout(RED_201)
	layout["feature"] = "ba_arcade"
	var emitted: Array[Dictionary] = []
	engine.space_layout_changed.connect(func(id: String, changed: Dictionary) -> void:
		emitted.append({"id": id, "layout": changed}))
	engine.set_space_layout(RED_201, layout)
	_expect(emitted == [{"id": RED_201, "layout": layout}], "Emits the updated layout once")
	layout["feature"] = "none"
	var updated: Dictionary = engine.get_space_layout(RED_201)
	var updated_actions: Dictionary = engine.get_space_whitelist(RED_201)
	_expect(updated["feature"] == "ba_arcade" and updated_actions.get("Arcade_01") == ["play_arcade"]
		and not updated_actions.has("CoffeeBar_01"), "Owner layout is independent and whitelist is kept in sync")
	_expect(engine.get_space_layout(RED_202) == neighbor and engine.get_space_layout("room_ako") == ako
		and engine.get_space_whitelist(RED_202) == neighbor_actions
		and engine.get_space_whitelist("room_ako") == ako_actions, "The neighboring unit and Ako's room stay unchanged")


func _test_save_roundtrip() -> void:
	engine.enable_world_simulation()
	engine.set_active_view_space("")
	engine.start_resident_commute(MIKA, CAFE, "", true)
	engine.start_resident_commute(NOA, "shop_bookshop", "读档续行")
	engine.step(2.0, 0.0)
	var layout: Dictionary = engine.get_space_layout(RED_201)
	layout["feature"] = "ba_trinity_tea"
	engine.set_space_layout(RED_201, layout, {"TeaSet_01": ["tea_party"], "Room": ["wander"]})
	engine.rel_graph.set_affinity(engine.PLAYER_ID, NOA, 44.0)
	if not _expect(engine.save_to_file(_save_path), "Save the populated world"):
		return
	var loaded: EngineUnderTest = _make_engine()
	if not _expect(loaded.load_from_file(_save_path), "Load the populated world"):
		return
	_expect(loaded.world_mode_enabled and loaded.active_view_space_id.is_empty()
		and loaded.space_layouts == engine.space_layouts and loaded.space_whitelists == engine.space_whitelists, "World flag, view, layouts and overridden whitelists round trip")
	_expect(loaded.residents.size() == 16 and loaded.current_day == engine.current_day
		and loaded.game_minutes == engine.game_minutes and loaded.get_commuting_residents() == engine.get_commuting_residents(), "Clock and in-progress commute round trip")
	for id: String in Catalog.get_all_character_ids():
		_expect(JSON.stringify(loaded.get_resident_snapshot(id)) == JSON.stringify(engine.get_resident_snapshot(id)), "Complete resident snapshot round trips: " + id)
	loaded.step(6.0, 0.0)
	var noa: Resident = loaded.get_resident(NOA)
	_expect(noa.current_space_id == "shop_bookshop" and not noa.is_commuting, "Restored commute resumes with its remaining minutes")

	var legacy: EngineUnderTest = _make_engine()
	var ako: Resident = legacy.register_resident("ako_dress", Catalog.create_profile("ako_dress"))
	ako.add_long_term_memory("来自旧版 V2")
	if not _expect(legacy.save_to_file(_save_path), "Create a V2 save fixture"):
		return
	var old_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_save_path))
	for key: String in ["world_mode_enabled", "active_view_space_id", "space_layouts"]:
		old_data.erase(key)
	var old_ako: Dictionary = old_data["residents"]["ako_dress"]
	for key: String in ["is_commuting", "commute_from_space", "commute_target_space", "commute_remaining_min",
			"commute_total_min", "commute_reason", "outing_cooldown_until_min"]:
		old_ako.erase(key)
	var file: FileAccess = FileAccess.open(_save_path, FileAccess.WRITE)
	if not _expect(file != null and file.store_string(JSON.stringify(old_data)), "Write the pre-W1 V2 fixture"):
		return
	file.close()
	if _expect(loaded.load_from_file(_save_path), "Load legacy V2 over an active world"):
		var restored_ako: Resident = loaded.get_resident("ako_dress")
		_expect(not loaded.world_mode_enabled and loaded.active_view_space_id == "room_ako"
			and loaded.space_layouts.is_empty() and loaded.residents.size() == 1 and not restored_ako.is_commuting
			and restored_ako.long_term_memories == ["来自旧版 V2"], "Absent world fields reset safely and preserve old resident data")
