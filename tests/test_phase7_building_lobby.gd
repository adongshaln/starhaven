extends SceneTree

const LobbyScript = preload("res://scripts/world/BuildingLobbyBuilder.gd")
const WorldCatalogScript = preload("res://scripts/world/WorldCatalog.gd")

var _failed: int = 0


func _init() -> void:
	call_deferred("_run")


func _assert(cond: bool, label: String, detail: String = "") -> void:
	if cond:
		print("[PASS] %s" % label)
	else:
		_failed += 1
		push_error("[FAIL] %s %s" % [label, detail])


func _run() -> void:
	print("=== Phase 7 BuildingLobbyBuilder Test Suite ===")
	var root_holder: Node3D = Node3D.new()
	root_holder.name = "LobbyTestRoot"
	root.add_child(root_holder)

	var lobby: Node3D = LobbyScript.new()
	root_holder.add_child(lobby)

	# Test 1: Multi-unit detection & exact WorldCatalog space ID alignment + Kisaki door details
	_assert(LobbyScript.is_multi_unit_building("bldg_apt_redbrick"), "T1a redbrick is multi-unit")
	_assert(LobbyScript.is_multi_unit_building("bldg_apt_emerald"), "T1b emerald is multi-unit")
	_assert(LobbyScript.is_multi_unit_building("bldg_academy_main"), "T1c academy is multi-unit")
	_assert(not LobbyScript.is_multi_unit_building("bldg_villa_ako"), "T1d villa_ako is single-unit")
	_assert(not LobbyScript.is_multi_unit_building("bldg_shop_cafe"), "T1e shop_cafe is single-unit")

	for bid: String in ["bldg_apt_redbrick", "bldg_apt_emerald", "bldg_academy_main"]:
		var built: bool = lobby.build_lobby(bid)
		_assert(built and lobby.get_current_building_id() == bid, "T1 build %s" % bid)
		var b_rec: Dictionary = WorldCatalogScript.get_building(bid)
		var expected_units: PackedStringArray = b_rec.get("unit_space_ids", PackedStringArray()) as PackedStringArray
		var actual_units: PackedStringArray = lobby.get_unit_space_ids()
		var actual_doors: PackedStringArray = lobby.get_door_ids()
		_assert(actual_units == expected_units, "T1 units match WorldCatalog for %s" % bid, "got=%s exp=%s" % [str(actual_units), str(expected_units)])
		_assert(actual_doors.has(LobbyScript.EXIT_DOOR_ID), "T1 has EXIT_DOOR_ID for %s" % bid)
		_assert(actual_doors.size() == expected_units.size() + 1, "T1 total door count for %s" % bid)

		# Test 2: Strict budget (0 WorldEnvironment, <= 2 Light3D) & collision layers
		var env_count: int = lobby.find_children("*", "WorldEnvironment", true, false).size()
		var light_count: int = lobby.find_children("*", "Light3D", true, false).size()
		_assert(env_count == 0, "T2 0 WorldEnvironment in %s" % bid, "got=%d" % env_count)
		_assert(light_count <= 2 and light_count >= 1, "T2 Light3D budget <= 2 in %s" % bid, "got=%d" % light_count)

		var areas: Array[Node] = lobby.find_children("*", "Area3D", true, false)
		var areas_layer_ok: bool = not areas.is_empty()
		for a_node: Node in areas:
			var a: Area3D = a_node as Area3D
			if a.collision_layer != LobbyScript.LOBBY_DOOR_PICK_LAYER or a.collision_mask != 0:
				areas_layer_ok = false
		_assert(areas_layer_ok, "T2 door areas strictly on layer 16 in %s" % bid)

		var bodies: Array[Node] = lobby.find_children("*", "StaticBody3D", true, false)
		var bodies_layer_ok: bool = not bodies.is_empty()
		for b_node: Node in bodies:
			var sb: StaticBody3D = b_node as StaticBody3D
			if sb.collision_layer != LobbyScript.WORLD_COLLISION_LAYER:
				bodies_layer_ok = false
		_assert(bodies_layer_ok, "T2 static bodies on layer 1 in %s" % bid)

		if bid == "bldg_apt_emerald":
			var kisaki_decor: Node = lobby.find_child("KisakiShanhaijingDecor", true, false)
			var lantern_l: Node = lobby.find_child("KisakiRedLantern_L", true, false)
			var lantern_r: Node = lobby.find_child("KisakiRedLantern_R", true, false)
			var knocker_l: Node = lobby.find_child("KisakiGoldKnockerL", true, false)
			_assert(kisaki_decor != null and lantern_l != null and lantern_r != null and knocker_l != null,
				"T1f Kisaki Shanhaijing double door + lanterns + knockers present")

	# Rebuild emerald for tests 3..6
	lobby.build_lobby("bldg_apt_emerald")
	await physics_frame
	await process_frame

	# Test 3: Door hinge hover (12 deg), click open (68 deg), reset (0 deg), transom occupancy
	var test_door: String = "apt_green_302"
	lobby.set_door_hovered(test_door)
	for _i: int in range(50):
		lobby.step_animations(0.05)
	var hover_ang: float = lobby.get_door_open_angle_deg(test_door)
	_assert(absf(hover_ang - 12.0) < 0.8, "T3a hover peek reaches ~12 deg", "got=%.2f" % hover_ang)

	lobby.play_door_open_anim(test_door)
	for _j: int in range(60):
		lobby.step_animations(0.05)
	var open_ang: float = lobby.get_door_open_angle_deg(test_door)
	_assert(absf(open_ang - 68.0) < 1.0, "T3b open swing reaches ~68 deg", "got=%.2f" % open_ang)

	lobby.reset_all_doors()
	_assert(is_zero_approx(lobby.get_door_open_angle_deg(test_door)), "T3c reset_all_doors zeroes angle")

	lobby.set_door_occupied(test_door, false)
	var e_unocc: float = lobby.get_door_transom_energy(test_door)
	lobby.set_door_occupied(test_door, true)
	var e_occ: float = lobby.get_door_transom_energy(test_door)
	_assert(e_occ > e_unocc + 0.8, "T3d transom emission clearly brightens when occupied", "unocc=%.2f occ=%.2f" % [e_unocc, e_occ])

	# Test 4: Ray picking when active vs inactive
	var anchor_302: Vector3 = lobby.get_door_focus_anchor("apt_green_302")
	var picked_302: String = lobby.pick_door_from_ray(anchor_302 + Vector3(0.0, 0.0, 6.0), Vector3(0.0, 0.0, -1.0))
	_assert(picked_302 == "apt_green_302", "T4a ray picks apt_green_302", "got='%s'" % picked_302)

	var anchor_exit: Vector3 = lobby.get_door_focus_anchor(LobbyScript.EXIT_DOOR_ID)
	var picked_exit: String = lobby.pick_door_from_ray(anchor_exit + Vector3(0.0, 0.0, 6.0), Vector3(0.0, 0.0, -1.0))
	_assert(picked_exit == LobbyScript.EXIT_DOOR_ID, "T4b ray picks EXIT_DOOR_ID", "got='%s'" % picked_exit)

	var missed: String = lobby.pick_door_from_ray(Vector3(0.0, 20.0, 6.0), Vector3(0.0, 1.0, 0.0))
	_assert(missed.is_empty(), "T4c ray aiming away returns empty")

	lobby.set_lobby_active(false)
	await physics_frame
	var inactive_pick: String = lobby.pick_door_from_ray(anchor_302 + Vector3(0.0, 0.0, 6.0), Vector3(0.0, 0.0, -1.0))
	_assert(inactive_pick.is_empty() and not lobby.is_lobby_active(), "T4d inactive lobby refuses picking")
	lobby.set_lobby_active(true)
	await physics_frame

	# Test 5: Stair height sampling continuous 1F->2F and 2F->3F + NavMesh + patrol points
	var f1_y: float = lobby.get_hallway_floor_pos(1).y
	var f2_y: float = lobby.get_hallway_floor_pos(2).y
	var f3_y: float = lobby.get_hallway_floor_pos(3).y
	var s_low: Dictionary = lobby.sample_stair_height_at(Vector3(2.1, f1_y + 0.2, -0.75))
	var s_mid: Dictionary = lobby.sample_stair_height_at(Vector3(3.4, (f1_y + f2_y) * 0.5, -0.75))
	var s_high: Dictionary = lobby.sample_stair_height_at(Vector3(4.7, f2_y - 0.15, -0.75))
	var s_23_mid: Dictionary = lobby.sample_stair_height_at(Vector3(3.4, (f2_y + f3_y) * 0.5, -0.75))
	_assert(bool(s_low.get("on_stair", false)) and bool(s_mid.get("on_stair", false)) and bool(s_high.get("on_stair", false)),
		"T5a stair sampling detects 1F->2F ramp")
	_assert(float(s_low.get("height", -1.0)) < float(s_mid.get("height", -1.0)) and float(s_mid.get("height", -1.0)) < float(s_high.get("height", -1.0)),
		"T5b stair heights monotonically increase 1F->2F")
	_assert(bool(s_23_mid.get("on_stair", false)) and int(s_23_mid.get("floor_from", 0)) == 2 and float(s_23_mid.get("height", 0.0)) > f2_y,
		"T5c stair sampling disambiguates 2F->3F flight")
	var nav: NavigationRegion3D = lobby.get_navigation_region()
	_assert(nav != null and nav.navigation_mesh != null and nav.navigation_mesh.get_polygon_count() >= 4,
		"T5d NavigationRegion3D has valid baked polygons")
	var patrol_2f: Array[Vector3] = lobby.get_hallway_patrol_points(2)
	_assert(patrol_2f.size() >= 3 and absf(patrol_2f[0].y - f2_y) < 0.01, "T5e 2F patrol points valid")

	# Test 6: Framing presets, time of day, weather, and clean zero-leak teardown
	for bid2: String in ["bldg_apt_redbrick", "bldg_apt_emerald", "bldg_academy_main"]:
		lobby.build_lobby(bid2)
		var preset: Dictionary = lobby.get_camera_framing_preset(bid2)
		_assert(preset.has("anchor") and preset.has("target") and float(preset.get("distance", 0.0)) > 10.0,
			"T6 camera framing preset valid for %s" % bid2)
		lobby.update_time_of_day(22.0)
		lobby.set_weather("rainy")
		lobby.update_time_of_day(11.0)
		lobby.set_weather("sunny")

	root.remove_child(root_holder)
	root_holder.free()
	await process_frame

	if _failed == 0:
		print("=== ALL PHASE 7 BUILDING LOBBY TESTS PASSED ===")
		quit(0)
	else:
		push_error("=== PHASE 7 BUILDING LOBBY TESTS FAILED: %d ===" % _failed)
		quit(1)
