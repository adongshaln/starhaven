extends SceneTree

const Catalog = preload("res://scripts/CharacterCatalog.gd")
const FurnCatalog = preload("res://scripts/FurnitureCatalog.gd")
const Resident = preload("res://scripts/sim/ResidentLifeState.gd")

const EXPECTED_PRESETS: PackedStringArray = [
	"default_schale",
	"millennium_gamedev",
	"trinity_teaparty",
	"peroro_cafe",
]

var _room: RoomBuilder = null
var _actors: Array[ChibiAgent] = []
var _test_number: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_room = RoomBuilder.new()
	root.add_child(_room)
	_room.build_room()
	await _sync_nav_frames(_room.get_world_3d().navigation_map, 1)

	var cases: Array[Callable] = [
		_test_01_catalog_integrity_and_glbs,
		_test_02_theme_presets_hotswap_and_navmesh_reachability,
		_test_03_dynamic_space_whitelist_sync,
		_test_04_four_new_action_micro_theaters,
		_test_05_replacement_double_bed_and_whiteboard_compat,
		_test_06_restore_default_preset_zero_residue,
	]

	for idx: int in range(cases.size()):
		_test_number = idx + 1
		var test_fn: Callable = cases[idx]
		var ok: bool = await test_fn.call()
		_clear_actors()
		if not ok:
			_cleanup_and_quit(1)
			return
		print("[PHASE3_FURN %02d/%02d] PASS %s" % [_test_number, cases.size(), test_fn.get_method()])

	print("[PHASE3_FURN] %d/%d PASS" % [cases.size(), cases.size()])
	_cleanup_and_quit(0)


func _cleanup_and_quit(code: int) -> void:
	_clear_actors()
	if _room != null and is_instance_valid(_room):
		if _room.get_parent() == root:
			root.remove_child(_room)
		_room.free()
		_room = null
	quit(code)


func _expect(cond: bool, msg: String) -> bool:
	if not cond:
		printerr("[PHASE3_FURN %02d] FAIL %s" % [_test_number, msg])
	return cond


func _physics_frames(count: int) -> void:
	for _i: int in range(count):
		await physics_frame


func _sync_nav_frames(nav_map: RID, prev_iter: int) -> void:
	for _i: int in range(24):
		await process_frame
		await physics_frame
		if NavigationServer3D.map_get_iteration_id(nav_map) > prev_iter:
			return


func _until(predicate: Callable, max_frames: int) -> bool:
	for _i: int in range(max_frames):
		if predicate.call():
			return true
		await physics_frame
	return predicate.call()


func _spawn_actor(character_id: String, at_pos: Vector3) -> ChibiAgent:
	var profile: ChibiProfile = Catalog.create_profile(character_id)
	var agent: ChibiAgent = ChibiAgent.new()
	agent.character_profile = profile
	agent.agent_id = character_id
	agent.position = at_pos
	root.add_child(agent)
	_actors.append(agent)
	return agent


func _clear_actors() -> void:
	for agent: ChibiAgent in _actors:
		if agent != null and is_instance_valid(agent):
			if agent.get_parent() != null:
				agent.get_parent().remove_child(agent)
			agent.free()
	_actors.clear()


func _all_held_props_hidden(agent: ChibiAgent) -> bool:
	var props: Array[Node3D] = [
		agent.phone_prop,
		agent.snack_prop,
		agent.spoon_prop,
		agent.pencil_prop,
		agent.tea_mug_prop,
		agent.book_prop,
		agent.gamepad_prop,
	]
	for p: Node3D in props:
		if p != null and p.visible:
			return false
	return true


func _test_01_catalog_integrity_and_glbs() -> bool:
	var zones: PackedStringArray = FurnCatalog.ZONE_IDS
	if not _expect(zones.size() == 6, "Expected 6 zones in FurnitureCatalog, got %d" % zones.size()):
		return false

	var expected_zones: PackedStringArray = ["bed", "desk", "fridge", "sofa", "decor", "feature"]
	if not _expect(zones == expected_zones, "ZONE_IDS mismatch: %s" % str(zones)):
		return false

	var presets: Array[Dictionary] = FurnCatalog.get_theme_presets()
	if not _expect(presets.size() == 4, "Expected 4 theme presets, got %d" % presets.size()):
		return false

	for pid: String in EXPECTED_PRESETS:
		var layout: Dictionary = FurnCatalog.get_preset_layout(pid)
		if not _expect(layout.size() == 6, "Preset '%s' must specify all 6 zones, got %d" % [pid, layout.size()]):
			return false
		for zid: String in zones:
			var iid: String = String(layout.get(zid, ""))
			var spec: Dictionary = FurnCatalog.get_item_spec(zid, iid)
			if not _expect(not spec.is_empty(), "Preset '%s' references invalid item '%s' in zone '%s'" % [pid, iid, zid]):
				return false

	var loaded_models: int = 0
	for zid: String in zones:
		var options: Array[Dictionary] = FurnCatalog.get_zone_options(zid)
		if not _expect(options.size() >= 2, "Zone '%s' should have >=2 options" % zid):
			return false
		for opt: Dictionary in options:
			var iid: String = String(opt.get("item_id", ""))
			if iid == "none":
				continue
			var glb_path: String = String(opt.get("glb_path", ""))
			var fid: String = String(opt.get("furniture_id", ""))
			if not _expect(not glb_path.is_empty() and ResourceLoader.exists(glb_path),
					"Missing GLB for %s/%s: %s" % [zid, iid, glb_path]):
				return false
			# Verify every action targets the right EXTENDED_ACTION_TARGETS furniture_id (at least primary action aligns)
			var raw_acts: Variant = opt.get("actions", PackedStringArray())
			if not _expect(raw_acts is PackedStringArray and not (raw_acts as PackedStringArray).is_empty(),
					"Item %s/%s must declare actions" % [zid, iid]):
				return false
			var primary_act: String = (raw_acts as PackedStringArray)[0]
			var expected_fid: String = String(Resident.EXTENDED_ACTION_TARGETS.get(primary_act, ""))
			if not _expect(fid == expected_fid,
					"Item %s/%s furniture_id='%s' does not match EXTENDED_ACTION_TARGETS['%s']='%s'" % [
						zid, iid, fid, primary_act, expected_fid
					]):
				return false

			var probe: InteractableFurniture = InteractableFurniture.new()
			var ok: bool = probe.setup(
				fid,
				String(opt.get("display_name", fid)),
				glb_path,
				raw_acts as PackedStringArray,
				opt.get("colliders", []) as Array,
				opt.get("interact_local", Vector3.ZERO) as Vector3,
				opt.get("action_anchor_local", Vector3.ZERO) as Vector3,
				float(opt.get("action_facing_yaw_deg", 0.0)),
				String(opt.get("interaction_pose", "stand"))
			)
			var mc: int = probe.mesh_count
			probe.free()
			if not _expect(ok and mc > 0, "Failed to load GLB or mesh_count==0 for %s/%s (%s)" % [zid, iid, glb_path]):
				return false
			loaded_models += 1

	print("[PHASE3_FURN 01] Verified %d furniture GLBs across 6 zones & 4 presets" % loaded_models)
	return _expect(loaded_models >= 15, "Expected >=15 furniture models in catalog, got %d" % loaded_models)


func _test_02_theme_presets_hotswap_and_navmesh_reachability() -> bool:
	var nav_map: RID = _room.get_world_3d().navigation_map
	var room_center: Vector3 = Vector3(0.05, 0.0, 0.55)

	for pid: String in EXPECTED_PRESETS:
		var prev_iter: int = NavigationServer3D.map_get_iteration_id(nav_map)
		var bake_info: Dictionary = _room.apply_theme_preset(pid, true)
		await _sync_nav_frames(nav_map, prev_iter)
		var polys: int = int(bake_info.get("polygons", 0))
		if not _expect(polys > 10, "Preset '%s' NavMesh polygons=%d (expected >10)" % [pid, polys]):
			return false
		if not _expect(_room.get_active_preset_id() == pid,
				"Active preset expected '%s', got '%s'" % [pid, _room.get_active_preset_id()]):
			return false

		var start_snap: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, room_center)
		var checked_slots: int = 0
		for key: Variant in _room.furniture_map:
			var fid: String = String(key)
			var furn: InteractableFurniture = _room.furniture_map[key] as InteractableFurniture
			if not _expect(furn != null and is_instance_valid(furn), "Invalid furniture node for %s in %s" % [fid, pid]):
				return false
			var slot_count: int = furn.get_slot_count()
			for s_idx: int in range(slot_count):
				var goal: Vector3 = furn.get_interact_global_position_for_slot(s_idx)
				var goal_snap: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, goal)
				var snap_err: float = goal_snap.distance_to(goal)
				var path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, start_snap, goal_snap, true)
				if not _expect(snap_err <= 0.45 and path.size() >= 2,
						"Preset '%s' %s slot %d unreachable! goal=%s snap=%s err=%.3fm pts=%d" % [
							pid, fid, s_idx, str(goal), str(goal_snap), snap_err, path.size()
						]):
					return false
				checked_slots += 1
		print("[PHASE3_FURN 02] Preset '%s': polys=%d, all %d furniture slots reachable" % [pid, polys, checked_slots])

	# Also verify extra non-preset items (kk_mint_fridge, ba_tv_console, kk_bistro_table) bake & stay reachable!
	var extra_swaps: Array[Array] = [
		["fridge", "kk_mint_fridge"],
		["feature", "ba_tv_console"],
		["feature", "kk_bistro_table"],
	]
	for pair: Array in extra_swaps:
		var zid: String = String(pair[0])
		var iid: String = String(pair[1])
		var prev_iter: int = NavigationServer3D.map_get_iteration_id(nav_map)
		var info: Dictionary = _room.set_zone_item(zid, iid, true)
		await _sync_nav_frames(nav_map, prev_iter)
		if not _expect(int(info.get("polygons", 0)) > 10, "Extra item %s/%s failed nav bake" % [zid, iid]):
			return false
		var start_snap: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, room_center)
		var spec: Dictionary = FurnCatalog.get_item_spec(zid, iid)
		var fid: String = String(spec.get("furniture_id", ""))
		var furn: InteractableFurniture = _room.get_furniture(fid)
		if not _expect(furn != null, "Missing spawned extra item %s (%s)" % [iid, fid]):
			return false
		for s_idx: int in range(furn.get_slot_count()):
			var goal: Vector3 = furn.get_interact_global_position_for_slot(s_idx)
			var snap: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, goal)
			var err: float = snap.distance_to(goal)
			var path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, start_snap, snap, true)
			if not _expect(err <= 0.45 and path.size() >= 2,
					"Extra item %s/%s slot %d unreachable (err=%.3fm, pts=%d)" % [zid, iid, s_idx, err, path.size()]):
				return false

	return true


func _test_03_dynamic_space_whitelist_sync() -> bool:
	_room.apply_theme_preset("millennium_gamedev", true)
	await _physics_frames(3)
	var wl_gamedev: Dictionary = _room.build_active_space_whitelist()
	if not _expect(
		wl_gamedev.get("Arcade_01", []) == ["play_arcade"]
		and wl_gamedev.get("Bookcase_01", []) == ["read_book"]
		and not wl_gamedev.has("CoffeeBar_01")
		and not wl_gamedev.has("TeaSet_01"),
		"millennium_gamedev whitelist mismatch: %s" % str(wl_gamedev)
	):
		return false

	_room.apply_theme_preset("peroro_cafe", true)
	await _physics_frames(3)
	var wl_cafe: Dictionary = _room.build_active_space_whitelist()
	if not _expect(
		wl_cafe.has("CoffeeBar_01")
		and (wl_cafe["CoffeeBar_01"] as Array).has("brew_coffee")
		and not wl_cafe.has("Arcade_01")
		and wl_cafe.get("Bookcase_01", []) == ["read_book"],
		"peroro_cafe whitelist mismatch: %s" % str(wl_cafe)
	):
		return false

	_room.apply_theme_preset("default_schale", true)
	await _physics_frames(3)
	var wl_default: Dictionary = _room.build_active_space_whitelist()
	return _expect(
		wl_default == Resident.DEFAULT_SPACE_WHITELIST,
		"default_schale whitelist must exactly match ResidentLifeState.DEFAULT_SPACE_WHITELIST, got %s" % str(wl_default)
	)


func _test_04_four_new_action_micro_theaters() -> bool:
	var arisu: ChibiAgent = _spawn_actor("arisu_maid", Vector3(0.0, 0.0, 0.6))
	var mika: ChibiAgent = _spawn_actor("mika", Vector3(0.6, 0.0, 0.6))
	await _physics_frames(4)

	# 1. play_arcade (Arcade_01) & read_book (Bookcase_01) in millennium_gamedev
	_room.apply_theme_preset("millennium_gamedev", true)
	await _physics_frames(3)
	var arcade: InteractableFurniture = _room.get_furniture("Arcade_01")
	var bookcase: InteractableFurniture = _room.get_furniture("Bookcase_01")
	if not _expect(arcade != null and bookcase != null, "Missing Arcade_01 or Bookcase_01 in millennium_gamedev"):
		return false

	arisu.global_position = arcade.get_interact_global_position_for_slot(0)
	mika.global_position = bookcase.get_interact_global_position_for_slot(0)
	await _physics_frames(2)

	var ok_arcade: bool = arisu.enter_furniture_interaction(arcade, "play_arcade")
	var ok_book: bool = mika.enter_furniture_interaction(bookcase, "read_book")
	if not _expect(ok_arcade and ok_book, "Failed to enter play_arcade or read_book"):
		return false
	if not _expect(arcade.get_occupant_ids() == ["arisu_maid"] and bookcase.get_occupant_ids() == ["mika"],
			"Slot occupancy mismatch on Arcade_01/Bookcase_01"):
		return false

	await _physics_frames(28)
	if not _expect(arisu._interaction_pose_mode == "play_arcade"
			and (mika._interaction_pose_mode == "read_book_pick" or mika._interaction_pose_mode == "read_book"),
			"Unexpected pose modes: arisu=%s mika=%s" % [arisu._interaction_pose_mode, mika._interaction_pose_mode]):
		return false

	arisu.set_idle()
	mika.set_idle()
	var freed_1: bool = await _until(func() -> bool:
		return arcade.has_free_slot() and bookcase.has_free_slot(), 90)
	if not _expect(freed_1 and _all_held_props_hidden(arisu) and _all_held_props_hidden(mika),
			"Failed to release Arcade_01/Bookcase_01 slots or hide props on set_idle()"):
		return false

	# 2. brew_coffee (CoffeeBar_01) in peroro_cafe
	_room.apply_theme_preset("peroro_cafe", true)
	await _physics_frames(3)
	var coffee_bar: InteractableFurniture = _room.get_furniture("CoffeeBar_01")
	if not _expect(coffee_bar != null, "Missing CoffeeBar_01 in peroro_cafe"):
		return false

	arisu.global_position = coffee_bar.get_interact_global_position_for_slot(0)
	await _physics_frames(2)
	if not _expect(arisu.enter_furniture_interaction(coffee_bar, "brew_coffee")
			and coffee_bar.get_occupant_ids() == ["arisu_maid"],
			"Failed to enter brew_coffee on CoffeeBar_01"):
		return false
	await _physics_frames(28)
	if not _expect(arisu._interaction_pose_mode == "brew_coffee_prep" or arisu._interaction_pose_mode == "brew_coffee_sip",
			"Unexpected coffee pose: %s" % arisu._interaction_pose_mode):
		return false
	arisu.set_idle()
	var freed_2: bool = await _until(func() -> bool: return coffee_bar.has_free_slot(), 90)
	if not _expect(freed_2 and _all_held_props_hidden(arisu),
			"Failed to release CoffeeBar_01 or hide props on set_idle()"):
		return false

	# 3. tea_party (TeaSet_01, 2-slot face-to-face!) in trinity_teaparty
	_room.apply_theme_preset("trinity_teaparty", true)
	await _physics_frames(3)
	var tea_set: InteractableFurniture = _room.get_furniture("TeaSet_01")
	if not _expect(tea_set != null and tea_set.get_slot_count() == 2,
			"Missing 2-slot TeaSet_01 in trinity_teaparty"):
		return false

	arisu.global_position = tea_set.get_interact_global_position_for_slot(0)
	mika.global_position = tea_set.get_interact_global_position_for_slot(1)
	await _physics_frames(2)
	var ok_tea_a: bool = arisu.enter_furniture_interaction(tea_set, "tea_party")
	var ok_tea_b: bool = mika.enter_furniture_interaction(tea_set, "tea_party")
	if not _expect(ok_tea_a and ok_tea_b and tea_set.get_occupant_ids().size() == 2 and not tea_set.has_free_slot(),
			"Expected both arisu_maid and mika to occupy TeaSet_01 slots"):
		return false

	await _physics_frames(32)
	if not _expect(arisu._interaction_pose_mode == "tea_party" and mika._interaction_pose_mode == "tea_party"
			and arisu.tea_mug_prop.visible and mika.tea_mug_prop.visible,
			"Tea party actors should hold visible tea mugs in tea_party pose"):
		return false

	arisu.set_idle()
	mika.set_idle()
	var freed_3: bool = await _until(func() -> bool: return tea_set.get_occupant_ids().is_empty(), 90)
	return _expect(freed_3 and _all_held_props_hidden(arisu) and _all_held_props_hidden(mika),
		"Failed to release TeaSet_01 slots or hide tea props on set_idle()")


func _test_05_replacement_double_bed_and_whiteboard_compat() -> bool:
	_room.apply_theme_preset("default_schale", false)
	_room.set_zone_item("bed", "kk_double_bed", false)
	_room.set_zone_item("desk", "ba_schale_whiteboard", false)
	_room.set_zone_item("fridge", "ba_gelato_counter", true)
	await _physics_frames(4)

	var double_bed: InteractableFurniture = _room.get_furniture("Bed_01")
	var whiteboard: InteractableFurniture = _room.get_furniture("Desk_01")
	var gelato: InteractableFurniture = _room.get_furniture("Fridge_01")
	if not _expect(double_bed != null and double_bed.get_quilt_interactive() == null and double_bed.get_slot_count() == 2,
			"kk_double_bed must have 2 slots and null QuiltInteractive"):
		return false
	if not _expect(whiteboard != null and whiteboard._desk_chair_parts.is_empty(),
			"ba_schale_whiteboard must have empty _desk_chair_parts"):
		return false
	if not _expect(gelato != null and gelato._fridge_door_pivot == null,
			"ba_gelato_counter must have null _fridge_door_pivot"):
		return false

	var arisu: ChibiAgent = _spawn_actor("arisu_maid", double_bed.get_interact_global_position_for_slot(0))
	var mika: ChibiAgent = _spawn_actor("mika", double_bed.get_interact_global_position_for_slot(1))
	await _physics_frames(3)

	# Both sleep simultaneously on Bed_01 slots 0 & 1!
	var s0_ok: bool = arisu.enter_furniture_interaction(double_bed, "sleep")
	var s1_ok: bool = mika.enter_furniture_interaction(double_bed, "sleep")
	if not _expect(s0_ok and s1_ok and double_bed.get_occupant_ids().size() == 2 and not double_bed.has_free_slot(),
			"Both agents must occupy kk_double_bed slots 0 & 1 simultaneously"):
		return false

	var both_asleep: bool = await _until(func() -> bool:
		return arisu._interaction_pose_mode == "sleep_bed" and mika._interaction_pose_mode == "sleep_bed", 100)
	if not _expect(both_asleep and arisu.global_position.distance_to(mika.global_position) > 0.65,
			"Both agents should settle into side-by-side sleep_bed pose on kk_double_bed"):
		return false

	# Wake both up cleanly
	arisu.set_idle()
	mika.set_idle()
	var bed_cleared: bool = await _until(func() -> bool:
		return double_bed.get_occupant_ids().is_empty() and not arisu.is_engaged_on_furniture() and not mika.is_engaged_on_furniture(),
		110)
	if not _expect(bed_cleared and absf(arisu.global_position.y) < 0.02 and absf(mika.global_position.y) < 0.02,
			"Both agents must dismount kk_double_bed back to floor cleanly"):
		return false

	# Test standing tactical whiteboard + gelato dessert counter compatibility
	arisu.global_position = whiteboard.get_interact_global_position_for_slot(0)
	mika.global_position = gelato.get_interact_global_position_for_slot(0)
	await _physics_frames(2)

	var wb_ok: bool = arisu.enter_furniture_interaction(whiteboard, "study")
	var gel_ok: bool = mika.enter_furniture_interaction(gelato, "eat_snack")
	if not _expect(wb_ok and gel_ok, "Failed to enter whiteboard study or gelato eat_snack"):
		return false

	var wb_pose_ok: bool = await _until(func() -> bool: return arisu._interaction_pose_mode == "whiteboard_study", 60)
	var gel_pose_ok: bool = await _until(func() -> bool: return mika._interaction_pose_mode == "eat_pudding", 90)
	if not _expect(wb_pose_ok and arisu.pencil_prop.visible and absf(arisu.global_position.y) < 0.02,
			"Whiteboard actor should stand on floor with visible pencil in whiteboard_study pose"):
		return false
	if not _expect(gel_pose_ok and mika.snack_prop.visible and mika.spoon_prop.visible,
			"Gelato counter actor should hold snack_prop & spoon_prop in eat_pudding pose"):
		return false

	arisu.set_idle()
	mika.set_idle()
	var both_freed: bool = await _until(func() -> bool:
		return whiteboard.has_free_slot() and gelato.has_free_slot(), 90)
	return _expect(both_freed and _all_held_props_hidden(arisu) and _all_held_props_hidden(mika),
		"Whiteboard and gelato counter must release cleanly with all props hidden")


func _test_06_restore_default_preset_zero_residue() -> bool:
	var bake_info: Dictionary = _room.apply_theme_preset("default_schale", true)
	await _physics_frames(4)

	var keys: Array = _room.furniture_map.keys()
	keys.sort()
	var expected_keys: Array = ["Bed_01", "Desk_01", "Fridge_01", "Sofa_01"]
	var bed: InteractableFurniture = _room.get_furniture("Bed_01")
	var desk: InteractableFurniture = _room.get_furniture("Desk_01")
	var fridge: InteractableFurniture = _room.get_furniture("Fridge_01")
	var sofa: InteractableFurniture = _room.get_furniture("Sofa_01")

	return _expect(
		int(bake_info.get("polygons", 0)) > 10
		and _room.get_active_preset_id() == "default_schale"
		and keys == expected_keys
		and bed != null and bed.get_quilt_interactive() != null and bed.get_slot_count() == 1
		and desk != null and not desk._desk_chair_parts.is_empty()
		and fridge != null and fridge._fridge_door_pivot != null
		and sofa != null and sofa.get_slot_count() == 2
		and _room.build_active_space_whitelist() == Resident.DEFAULT_SPACE_WHITELIST,
		"Restoring default_schale left residue or wrong default furniture state: keys=%s" % str(keys)
	)
