extends SceneTree

const MainScript = preload("res://scripts/Main.gd")
const LobbyScript = preload("res://scripts/world/BuildingLobbyBuilder.gd")
const WorldCatalogScript = preload("res://scripts/world/WorldCatalog.gd")

var _main: Node3D = null
var _case_number: int = 0
var _failed_assertions: int = 0
var _baseline_nodes: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _expect(condition: bool, message: String) -> bool:
	if not condition:
		_failed_assertions += 1
		printerr("[%d/6] FAIL %s" % [_case_number, message])
	return condition


func _run() -> void:
	print("=== Phase 7 Transitions & Building Lobby Flow Test Suite ===")
	_baseline_nodes = get_node_count()

	_main = MainScript.new()
	_main.auto_run_smoke_test = false
	root.add_child(_main)
	await physics_frame
	await process_frame

	_main.set_process(false)
	_main.enable_big_world_mode(true)
	_main.sim_engine.jump_to_hour(13.0)
	_main.sim_engine.set_weather("sunny", "test_phase7_init")
	for st: Variant in _main.sim_engine.residents.values():
		st.idle_decision_timer = 120.0
		_main.sim_engine.set_resident_paused(st.agent_id, true, "test_phase7_fixture")
	await physics_frame
	await process_frame

	var cases: Array[Callable] = [
		_test_all_three_multi_unit_lobbies,
		_test_full_district_lobby_room_roundtrip,
		_test_direct_to_street_and_single_unit_behavior,
		_test_radial_transition_shader_and_uv_projection,
		_test_camera_rig_lobby_framing_and_fov_breathing,
		_test_zero_leak_cleanup_on_quit,
	]
	for test_fn: Callable in cases:
		_case_number += 1
		var before: int = _failed_assertions
		await test_fn.call()
		if before == _failed_assertions:
			print("[%d/6] PASS %s" % [_case_number, test_fn.get_method()])

	if _failed_assertions == 0:
		print("6/6 PASS")
		quit(0)
	else:
		printerr("%d failed assertions" % _failed_assertions)
		quit(1)


func _test_all_three_multi_unit_lobbies() -> void:
	var targets: Array[Dictionary] = [
		{"bid": "bldg_apt_redbrick", "district": WorldCatalogScript.RESIDENTIAL, "expected_units": 3},
		{"bid": "bldg_apt_emerald", "district": WorldCatalogScript.RESIDENTIAL, "expected_units": 4},
		{"bid": "bldg_academy_main", "district": WorldCatalogScript.ACADEMY, "expected_units": 2},
	]
	for item: Dictionary in targets:
		var bid: String = String(item["bid"])
		var dist_id: String = String(item["district"])
		var exp_units: int = int(item["expected_units"])

		_main.enter_district_view(dist_id, true)
		_main._handle_district_building_click(bid, Vector2(640.0, 400.0))
		await physics_frame
		await process_frame

		_expect(_main.view_mode == _main.ViewMode.VIEW_BUILDING_LOBBY,
			"%s enters VIEW_BUILDING_LOBBY" % bid)
		_expect(_main.active_lobby_building_id == bid and _main.lobby_builder.get_current_building_id() == bid,
			"%s active_lobby_building_id matches" % bid)
		_expect(_main.lobby_builder.is_lobby_active() and not _main.district_builder.visible and not _main.room_builder.visible,
			"%s visibility isolation holds" % bid)
		_expect(_main.camera_rig.is_lobby_mode() and not _main.camera_rig.is_district_mode(),
			"%s camera enters lobby mode" % bid)

		var unit_ids: PackedStringArray = _main.lobby_builder.get_unit_space_ids()
		_expect(unit_ids.size() == exp_units, "%s unit count == %d (got %d)" % [bid, exp_units, unit_ids.size()])
		for space_id: String in unit_ids:
			var door_anchor: Vector3 = _main.lobby_builder.get_door_focus_anchor(space_id)
			var picked: String = _main.lobby_builder.pick_door_from_ray(
				door_anchor + Vector3(0.0, 0.0, 6.0),
				Vector3(0.0, 0.0, -1.0)
			)
			_expect(picked == space_id, "%s raycast picks %s (got '%s')" % [bid, space_id, picked])
			_expect(_main.hud._lobby_door_pins.has(space_id), "%s HUD pin created for %s" % [bid, space_id])

		var exit_anchor: Vector3 = _main.lobby_builder.get_door_focus_anchor(LobbyScript.EXIT_DOOR_ID)
		var picked_exit: String = _main.lobby_builder.pick_door_from_ray(
			exit_anchor + Vector3(0.0, 0.0, 6.0),
			Vector3(0.0, 0.0, -1.0)
		)
		_expect(picked_exit == LobbyScript.EXIT_DOOR_ID, "%s raycast picks EXIT_DOOR_ID" % bid)
		_expect(_main.hud._lobby_door_pins.has(LobbyScript.EXIT_DOOR_ID), "%s HUD pin created for EXIT_DOOR_ID" % bid)

		# Verify hallway walkers keep their floor elevation when stepped through wait & walk phases
		var before_ys: Dictionary = {}
		for aid_var: Variant in _main._lobby_agents.keys():
			var aid: String = String(aid_var)
			var ag: ChibiAgent = _main._lobby_agents[aid] as ChibiAgent
			before_ys[aid] = ag.global_position.y
		for _step: int in range(25):
			_main._step_lobby_residents(0.1)
		for aid_var2: Variant in before_ys.keys():
			var aid2: String = String(aid_var2)
			var ag2: ChibiAgent = _main._lobby_agents.get(aid2, null) as ChibiAgent
			if ag2 != null and is_instance_valid(ag2):
				_expect(absf(ag2.global_position.y - float(before_ys[aid2])) < 0.02,
					"%s lobby agent %s preserves floor Y" % [bid, aid2])

		_main.lobby_builder.update_time_of_day(22.0)
		_main.lobby_builder.set_weather("rainy")
		_main.lobby_builder.update_time_of_day(13.0)
		_main.lobby_builder.set_weather("sunny")


func _test_full_district_lobby_room_roundtrip() -> void:
	_main._move_phase6_smoke_resident("yuuka_pajama", "apt_red_201")
	_main._move_phase6_smoke_resident("kisaki", "apt_green_302")
	_main._move_phase6_smoke_resident("hina_dress", "club_prefect")

	# 1. Redbrick: district -> lobby -> apt_red_201 -> lobby -> exit door -> district
	_main.enter_district_view(WorldCatalogScript.RESIDENTIAL, true)
	_main._handle_district_building_click("bldg_apt_redbrick", Vector2(640.0, 400.0))
	await physics_frame

	_expect(_main.view_mode == _main.ViewMode.VIEW_BUILDING_LOBBY, "Redbrick entered lobby")
	_expect(_main.hud.back_to_district_btn.visible and _main.hud.back_to_district_btn.text == "← 返回大街",
		"Lobby back button shows '← 返回大街'")
	_expect(not _main.hud.direct_to_street_btn.visible, "Direct-to-street hidden in lobby")
	_expect(_main.lobby_builder.get_door_transom_energy("apt_red_201") > 1.0,
		"Occupied transom lit for Yuuka in apt_red_201")

	# Hover peek (12 deg) & open swing (68 deg)
	_main._set_lobby_hover("apt_red_201")
	for _h: int in range(45):
		_main.lobby_builder.step_animations(0.05)
	_expect(absf(_main.lobby_builder.get_door_open_angle_deg("apt_red_201") - LobbyScript.DOOR_HOVER_ANGLE_DEG) < 1.0,
		"Door hover peek reaches ~12 deg")

	_main._handle_lobby_door_click("apt_red_201")
	_expect(_main.view_mode == _main.ViewMode.VIEW_INTERIOR and _main.active_space_id == "apt_red_201",
		"Door click entered apt_red_201 interior")
	_expect(not _main.lobby_builder.is_lobby_active(), "Lobby deactivated upon entering interior")
	_expect(_main.hud.back_to_district_btn.text == "← 返回走廊", "Multi-unit room back button shows '← 返回走廊'")
	_expect(_main.hud.direct_to_street_btn.visible and _main.hud.direct_to_street_btn.text == "🗺 直达大街",
		"Direct-to-street pill visible inside multi-unit room")

	# Click back -> returns to building lobby
	_main.hud.back_to_district_btn.pressed.emit()
	_expect(_main.view_mode == _main.ViewMode.VIEW_BUILDING_LOBBY and _main.active_lobby_building_id == "bldg_apt_redbrick",
		"Back button from multi-unit room returns to parent lobby")

	# Click 1F EXIT_DOOR_ID -> returns to district
	_main._handle_lobby_door_click(LobbyScript.EXIT_DOOR_ID)
	_expect(_main.view_mode == _main.ViewMode.VIEW_DISTRICT and _main.active_district_id == WorldCatalogScript.RESIDENTIAL,
		"EXIT_DOOR_ID returns to district_residential")

	# 2. Academy: district -> lobby -> club_prefect -> lobby -> back button -> district
	_main.enter_district_view(WorldCatalogScript.ACADEMY, true)
	_main._handle_district_building_click("bldg_academy_main", Vector2(640.0, 400.0))
	_expect(_main.view_mode == _main.ViewMode.VIEW_BUILDING_LOBBY and _main.active_lobby_building_id == "bldg_academy_main",
		"Academy entered lobby")
	_main._handle_lobby_door_click("club_prefect")
	_expect(_main.view_mode == _main.ViewMode.VIEW_INTERIOR and _main.active_space_id == "club_prefect",
		"Academy door entered club_prefect")
	_main.hud.back_to_district_btn.pressed.emit()
	_expect(_main.view_mode == _main.ViewMode.VIEW_BUILDING_LOBBY and _main.active_lobby_building_id == "bldg_academy_main",
		"Back from club_prefect returns to academy lobby")
	_main.hud.back_to_district_btn.pressed.emit()
	_expect(_main.view_mode == _main.ViewMode.VIEW_DISTRICT and _main.active_district_id == WorldCatalogScript.ACADEMY,
		"Back from academy lobby returns to district_academy")


func _test_direct_to_street_and_single_unit_behavior() -> void:
	# Multi-unit direct-to-street shortcut via HUD capsule + door pin click
	_main.enter_district_view(WorldCatalogScript.RESIDENTIAL, true)
	_main._handle_district_building_click("bldg_apt_emerald", Vector2(640.0, 400.0))
	_expect(_main.view_mode == _main.ViewMode.VIEW_BUILDING_LOBBY and _main.active_lobby_building_id == "bldg_apt_emerald",
		"Emerald entered lobby")

	# Trigger entering apt_green_302 via HUD lobby door pin signal
	_main.hud.lobby_door_pin_clicked.emit("apt_green_302")
	_expect(_main.view_mode == _main.ViewMode.VIEW_INTERIOR and _main.active_space_id == "apt_green_302",
		"HUD door pin signal enters apt_green_302")
	_expect(_main.hud.direct_to_street_btn.visible, "Direct-to-street visible in apt_green_302")

	# Jump straight to street skipping lobby
	_main.hud.direct_to_street_btn.pressed.emit()
	_expect(_main.view_mode == _main.ViewMode.VIEW_DISTRICT and _main.active_district_id == WorldCatalogScript.RESIDENTIAL,
		"Direct-to-street skips lobby back to district_residential")
	_expect(not _main.hud.direct_to_street_btn.visible and not _main.lobby_builder.is_lobby_active(),
		"Direct-to-street cleans up lobby and hides button")

	# Single-unit villa enters interior directly without lobby and hides direct_to_street_btn
	_main._handle_district_building_click("bldg_villa_ako", Vector2(640.0, 400.0))
	_expect(_main.view_mode == _main.ViewMode.VIEW_INTERIOR and _main.active_space_id == "room_ako",
		"Single-unit villa enters room_ako directly")
	_expect(not _main.hud.direct_to_street_btn.visible and _main.hud.back_to_district_btn.text == "← 返回街区",
		"Single-unit villa hides direct_to_street_btn and shows '← 返回街区'")
	_main.hud.back_to_district_btn.pressed.emit()
	_expect(_main.view_mode == _main.ViewMode.VIEW_DISTRICT and _main.active_district_id == WorldCatalogScript.RESIDENTIAL,
		"Back from single-unit villa returns directly to district")


func _test_radial_transition_shader_and_uv_projection() -> void:
	_expect(_main.hud.has_radial_transition_shader(), "HUD transition_veil uses ShaderMaterial")
	var mat: ShaderMaterial = _main.hud.transition_veil.material as ShaderMaterial
	_expect(mat != null and mat.shader != null, "Transition ShaderMaterial has valid Shader")

	# UV clamping bounds [0.06, 0.94]
	_main.hud.set_transition_center_uv(Vector2(-0.4, 1.7))
	_expect(_main.hud.get_transition_center_uv().is_equal_approx(Vector2(0.06, 0.94)),
		"Center UV clamped to [0.06, 0.94]")
	_main.hud.set_transition_center_uv(Vector2(0.28, 0.64))
	_expect(_main.hud.get_transition_center_uv().is_equal_approx(Vector2(0.28, 0.64)),
		"Center UV preserves in-range coordinates")
	var shader_uv: Vector2 = mat.get_shader_parameter("center_uv") as Vector2
	_expect(shader_uv.is_equal_approx(Vector2(0.28, 0.64)), "Shader uniform center_uv synced")

	# Projected 3D focus anchors produce valid clamped UVs
	_main.enter_district_view(WorldCatalogScript.RESIDENTIAL, true)
	var bldg_uv: Vector2 = _main._project_world_to_uv(_main.district_builder.get_building_focus_anchor("bldg_apt_redbrick"))
	_expect(bldg_uv.x >= 0.06 and bldg_uv.x <= 0.94 and bldg_uv.y >= 0.06 and bldg_uv.y <= 0.94,
		"Projected district building UV within [0.06, 0.94]")

	# Progress clamping & visibility/mouse_filter backward compatibility
	_main.hud.set_transition_veil_alpha(1.4, "过渡测试")
	_expect(is_equal_approx(_main.hud.get_transition_progress(), 1.0) and _main.hud.is_transition_veil_active(),
		"Progress clamps to 1.0 and activates veil")
	_expect(_main.hud.transition_veil.mouse_filter == Control.MOUSE_FILTER_STOP,
		"Active transition veil blocks pointer input")
	_main.hud.fade_transition_veil(0.45, 0.0, "半闭", Vector2(0.72, 0.35))
	_expect(is_equal_approx(_main.hud.get_transition_progress(), 0.45)
		and _main.hud.get_transition_center_uv().is_equal_approx(Vector2(0.72, 0.35)),
		"fade_transition_veil instant path updates progress & center_uv")
	_main.hud.set_transition_veil_alpha(-0.3)
	_expect(is_zero_approx(_main.hud.get_transition_progress()) and not _main.hud.is_transition_veil_active(),
		"Progress clamps to 0.0 and hides veil")
	_expect(_main.hud.transition_veil.mouse_filter == Control.MOUSE_FILTER_IGNORE,
		"Inactive transition veil ignores pointer input")


func _test_camera_rig_lobby_framing_and_fov_breathing() -> void:
	var rig: CameraRig = _main.camera_rig
	for bid: String in ["bldg_apt_redbrick", "bldg_apt_emerald", "bldg_academy_main"]:
		var preset: Dictionary = _main.lobby_builder.get_camera_framing_preset(bid)
		rig.apply_lobby_framing(preset, true)
		_expect(rig.is_lobby_mode() and not rig.is_district_mode(),
			"CameraRig enters lobby mode for %s" % bid)
		_expect(rig.get_overview_distance() < CameraRig.DISTRICT_OVERVIEW_DISTANCE - 5.0,
			"Lobby framing does NOT clamp to DISTRICT_OVERVIEW_DISTANCE for %s (got %.2f)" % [bid, rig.get_overview_distance()])
		_expect(is_equal_approx(rig.get_fov(), float(preset["fov"])),
			"Lobby framing applies preset FOV for %s" % bid)

	# FOV clamping API
	rig.set_fov(10.0)
	_expect(is_equal_approx(rig.get_fov(), 18.0), "set_fov clamps lower bound to 18.0")
	rig.set_fov(95.0)
	_expect(is_equal_approx(rig.get_fov(), 75.0), "set_fov clamps upper bound to 75.0")
	rig.set_fov(34.0)
	_expect(is_equal_approx(rig.get_fov(), 34.0), "set_fov applies exact in-range value")

	# Smooth TRANS_QUART transition with FOV breathing
	var start_anchor: Vector3 = rig.get_current_anchor()
	var target_anchor: Vector3 = start_anchor + Vector3(0.5, -0.2, -0.4)
	var tw: Tween = rig.animate_transition_pose(target_anchor, -7.5, 11.0, 0.10, Tween.EASE_IN_OUT, 27.5)
	_expect(tw != null and rig.is_camera_gliding(), "animate_transition_pose returns active Tween")
	if tw != null:
		await tw.finished
	_expect(rig.get_current_anchor().is_equal_approx(target_anchor) and is_equal_approx(rig.get_fov(), 27.5),
		"animate_transition_pose converges anchor and FOV to 27.5")

	rig.snap_current_pose(start_anchor, -9.5, 16.0, 30.0)
	_expect(is_equal_approx(rig.get_fov(), 30.0), "snap_current_pose sets FOV override")
	var tw2: Tween = rig.animate_transition_pose(start_anchor, -9.5, rig.get_overview_distance(), 0.0, Tween.EASE_OUT, 34.0)
	_expect(tw2 == null and is_equal_approx(rig.get_fov(), 34.0),
		"Zero-duration animate_transition_pose snaps FOV cleanly")


func _test_zero_leak_cleanup_on_quit() -> void:
	# Verify lobby audio matches indoor ambience rules (day / night / rain)
	_main.sim_engine.jump_to_hour(13.0)
	_main.sim_engine.set_weather("sunny", "test_audio")
	_main.enter_building_lobby("bldg_apt_redbrick")
	_expect(_main.audio_manager.get_current_track_id() == "room_cozy", "Daytime lobby plays room_cozy")
	_main.sim_engine.set_weather("rainy", "test_audio")
	_expect(_main.audio_manager.get_current_track_id() == "rainy_cafe", "Rainy lobby plays rainy_cafe")
	_main.sim_engine.set_weather("sunny", "test_audio")
	_main.sim_engine.jump_to_hour(22.5)
	_main._sync_world_audio(true)
	_expect(_main.audio_manager.get_current_track_id() == "night_starry", "Night lobby plays night_starry")

	# Rapid clean switch & full teardown
	_main.enter_district_view(WorldCatalogScript.RESIDENTIAL, true)
	_main._clear_world_view_visuals()
	_main.hud.hide_town_toast()
	_main.audio_manager.stop_all_and_release()
	await process_frame
	var drain_until: int = Time.get_ticks_msec() + 200
	while Time.get_ticks_msec() < drain_until:
		await process_frame

	_expect(_main.agents.is_empty() and _main._lobby_agents.is_empty() and _main._street_walkers.is_empty(),
		"All 3D agent pools empty after cleanup")
	_expect(_main.hud._lobby_door_pins.is_empty(), "Lobby door pins empty after cleanup")
	_expect(get_nodes_in_group("chibi_agents").is_empty(), "Zero chibi_agents in scene tree")
	_expect(_main.audio_manager.get_active_bgm_player().stream == null
		and _main.audio_manager.get_inactive_bgm_player().stream == null
		and _main.audio_manager.get_ambient_player("rain").stream == null
		and _main.audio_manager.get_ambient_player("breeze").stream == null,
		"All audio streams released cleanly")

	root.remove_child(_main)
	_main.free()
	_main = null
	await process_frame
	await process_frame
	await process_frame

	var remaining_nodes: int = get_node_count()
	_expect(remaining_nodes == _baseline_nodes,
		"Zero leaked nodes on teardown (remaining=%d baseline=%d)" % [remaining_nodes, _baseline_nodes])
