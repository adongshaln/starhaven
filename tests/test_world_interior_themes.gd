extends SceneTree

const World = preload("res://scripts/world/WorldCatalog.gd")
const FurnCatalog = preload("res://scripts/FurnitureCatalog.gd")
const Resident = preload("res://scripts/sim/ResidentLifeState.gd")

const WAVE2_MODELS: PackedStringArray = [
	"ba_angel24_checkout",
	"ba_angel24_gondola",
	"ba_angel24_window_bar",
	"ba_aru_boss_desk",
	"ba_bookshop_bakery_rack",
	"ba_bookshop_library_wall",
	"ba_cafe_bistro_booth",
	"ba_cafe_service_counter",
	"ba_gamedev_dev_cluster",
	"ba_hina_upright_piano",
	"ba_hoshino_whale_daybed",
	"ba_kazusa_guitar_corner",
	"ba_kisaki_antique_shelf",
	"ba_kisaki_lacquer_bed",
	"ba_kisaki_oriental_tea_pavilion",
	"ba_mari_chapel_nook",
	"ba_midori_art_easel",
	"ba_mika_canopy_bed",
	"ba_mika_princess_vanity",
	"ba_prefect_archive_wall",
	"ba_prefect_command_desk",
	"ba_shiroko_road_bike_rack",
	"ba_yuuka_accounting_station",
]

const REPRESENTATIVE_SPACES: PackedStringArray = [
	"room_ako",
	"room_hina",
	"apt_red_201",
	"apt_green_201",
	"apt_green_302",
	"club_gamedev",
	"club_prefect",
	"shop_angel24",
	"shop_cafe",
	"shop_bookshop",
	"outdoor_park",
]

const ZONE_RUG_NAMES: Dictionary = {
	"bed": "BedZoneRug",
	"desk": "DeskZoneRug",
	"fridge": "FridgeZoneRug",
	"sofa": "SofaZoneRug",
}

var _room: RoomBuilder = null
var _test_number: int = 0
var _baseline_wall_upper: Color = Color.BLACK
var _baseline_wainscot: Color = Color.BLACK
var _baseline_oak: Color = Color.BLACK
var _baseline_curtain: Color = Color.BLACK
var _baseline_floor_tint: Color = Color.BLACK
var _baseline_floor_uv_scale: Vector3 = Vector3.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_room = RoomBuilder.new()
	root.add_child(_room)
	_room.build_room()
	if not _expect(await _sync_nav_frames(_room.get_world_3d().navigation_map, 0), "Initial NavMesh did not synchronize"):
		_cleanup_and_quit(1)
		return

	# Capture unmodified V4.1 initial material baseline right after build_room()
	_baseline_wall_upper = _room._mat_wall_upper.albedo_color
	_baseline_wainscot = _room._mat_wainscot.albedo_color
	_baseline_oak = _room._mat_oak.albedo_color
	_baseline_curtain = _room._mat_curtain.albedo_color
	_baseline_floor_tint = _room._floor_mat.albedo_color
	_baseline_floor_uv_scale = _room._floor_mat.uv1_scale

	var cases: Array[Callable] = [
		_test_01_catalog_all_six_zones_none_and_compat,
		_test_wave2_imported_furniture,
		_test_02_all_17_spaces_load_and_whitelist_sync,
		_test_03_navmesh_reachability_and_empty_zone_rug_sync,
		_test_04_17_interior_themes_visual_differentiation,
		_test_05_custom_layout_override_and_room_active_toggle,
		_test_06_restore_room_ako_zero_residue,
	]

	for idx: int in range(cases.size()):
		_test_number = idx + 1
		var test_fn: Callable = cases[idx]
		var ok: bool = await test_fn.call()
		if not ok:
			_cleanup_and_quit(1)
			return
		print("[WORLD_INTERIOR %02d/%02d] PASS %s" % [_test_number, cases.size(), test_fn.get_method()])

	print("[WORLD_INTERIOR] %d/%d PASS" % [cases.size(), cases.size()])
	_cleanup_and_quit(0)


func _cleanup_and_quit(code: int) -> void:
	if _room != null and is_instance_valid(_room):
		if _room.get_parent() == root:
			root.remove_child(_room)
		_room.free()
		_room = null
	quit(code)


func _expect(cond: bool, msg: String) -> bool:
	if not cond:
		printerr("[WORLD_INTERIOR %02d] FAIL %s" % [_test_number, msg])
	return cond


func _sync_nav_frames(nav_map: RID, prev_iter: int) -> bool:
	for _i: int in range(24):
		await process_frame
		await physics_frame
		if NavigationServer3D.map_get_iteration_id(nav_map) != prev_iter and _room.navigation_matches_room(nav_map):
			return true
	return false


func _whitelists_equal(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for key: Variant in a:
		if not b.has(key):
			return false
		var acts_a: Array = []
		var raw_a: Variant = a[key]
		if raw_a is Array:
			acts_a = (raw_a as Array).duplicate()
		var acts_b: Array = []
		var raw_b: Variant = b[key]
		if raw_b is Array:
			acts_b = (raw_b as Array).duplicate()
		if acts_a != acts_b:
			return false
	return true


func _test_01_catalog_all_six_zones_none_and_compat() -> bool:
	var zones: PackedStringArray = FurnCatalog.get_zone_ids()
	if not _expect(zones.size() == 6, "Expected 6 zones, got %d" % zones.size()):
		return false

	for zone_id: String in zones:
		var spec: Dictionary = FurnCatalog.get_item_spec(zone_id, "none")
		var raw_actions: Variant = spec.get("actions", null)
		var actions_ok: bool = (raw_actions is PackedStringArray and (raw_actions as PackedStringArray).is_empty())
		if not _expect(
			not spec.is_empty()
			and String(spec.get("item_id", "")) == "none"
			and String(spec.get("zone_id", "")) == zone_id
			and String(spec.get("glb_path", "x")) == ""
			and String(spec.get("furniture_id", "x")) == ""
			and actions_ok,
			"Zone '%s' none spec invalid: %s" % [zone_id, str(spec)]
		):
			return false

	# Verify the 4 newly-emptyable core zones place "none" at the end with description
	for core_zone: String in ["bed", "desk", "fridge", "sofa"]:
		var opts: Array[Dictionary] = FurnCatalog.get_zone_options(core_zone)
		if not _expect(not opts.is_empty(), "Zone '%s' options empty" % core_zone):
			return false
		var last_opt: Dictionary = opts[opts.size() - 1]
		if not _expect(
			String(last_opt.get("item_id", "")) == "none"
			and not String(last_opt.get("description", "")).is_empty(),
			"Zone '%s' must append 'none' spec with description at end, got %s" % [core_zone, str(last_opt)]
		):
			return false

	var presets: Array[Dictionary] = FurnCatalog.get_theme_presets()
	if not _expect(presets.size() == 4, "THEME_PRESETS size must remain 4, got %d" % presets.size()):
		return false

	var default_layout: Dictionary = FurnCatalog.get_preset_layout("default_schale")
	var expected_default: Dictionary = {
		"bed": "bed_default",
		"desk": "desk_default",
		"fridge": "fridge_default",
		"sofa": "sofa_default",
		"decor": "none",
		"feature": "none",
	}
	return _expect(
		default_layout == expected_default,
		"default_schale layout changed: %s" % str(default_layout)
	)


func _test_wave2_imported_furniture() -> bool:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/library/manifest.json"))
	var records: Array = manifest["assets"]
	if not _expect(records.size() == 70 and manifest["summary"]["counts"]["furniture"] == 46, "Expected 70 manifest assets and 46 furniture models"):
		return false
	var new_models: Dictionary = {}
	for record: Dictionary in records.slice(47):
		new_models[record["id"]] = record
	var registered: Dictionary = {}
	for zone: String in FurnCatalog.ZONE_IDS:
		for spec: Dictionary in FurnCatalog.get_zone_options(zone):
			var path: String = spec["glb_path"]
			var model_id: String = path.get_file().get_basename()
			if not WAVE2_MODELS.has(model_id):
				continue
			if not _expect(new_models.has(model_id) and new_models[model_id]["path"] == path, "Missing model manifest entry: " + model_id):
				return false
			var actions: PackedStringArray = spec["actions"]
			if not _expect(Resident.EXTENDED_ACTION_TARGETS.get(actions[0]) == spec["furniture_id"], "Incorrect primary action: " + model_id):
				return false
			var packed: PackedScene = ResourceLoader.load(path, "PackedScene") as PackedScene
			if not _expect(packed != null, "Godot cannot load " + path):
				return false
			var model: Node = packed.instantiate()
			var meshes: int = model.find_children("*", "MeshInstance3D", true, false).size()
			model.free()
			if not _expect(meshes > 0, "Model has no imported mesh: " + path):
				return false
			registered[model_id] = int(registered.get(model_id, 0)) + 1
			var colliders: Array = spec["colliders"]
			var front: float = -INF
			for box: Dictionary in colliders:
				var center: Vector3 = box["offset"]
				var size: Vector3 = box["size"]
				front = maxf(front, center.z + size.z * 0.5)
			var approaches: Array[Vector3] = [spec["interact_local"]]
			for slot: Dictionary in spec["extra_slots"]:
				approaches.append(slot["interact_local"])
			for approach: Vector3 in approaches:
				if not _expect(approach.z - front >= 0.48 and approach.z - front <= 0.58, "Incorrect +Z approach clearance: " + model_id):
					return false
	return _expect(registered.size() == 23 and registered.get("ba_bookshop_bakery_rack") == 2
		and registered.get("ba_cafe_bistro_booth") == 2, "Expected 23 imported GLBs with two reused models")


func _test_02_all_17_spaces_load_and_whitelist_sync() -> bool:
	var all_space_ids: PackedStringArray = World.get_all_space_ids()
	if not _expect(all_space_ids.size() == 17, "Expected 17 spaces in WorldCatalog, got %d" % all_space_ids.size()):
		return false

	var indoor_checked: int = 0
	var saw_outdoor: bool = false

	for space_id: String in all_space_ids:
		var space: Dictionary = World.get_space(space_id)
		var expected_theme: String = String(space.get("interior_theme", ""))
		var space_kind: String = String(space.get("space_kind", ""))
		var expected_wl: Dictionary = space.get("default_whitelist", {}) as Dictionary

		_room.apply_space_profile(space_id, {}, false)

		if not _expect(
			_room.get_active_space_id() == space_id
			and _room.get_active_interior_theme() == expected_theme,
			"Space '%s' active state mismatch: space=%s theme=%s (expected %s)" % [
				space_id, _room.get_active_space_id(), _room.get_active_interior_theme(), expected_theme
			]
		):
			return false

		if space_kind != "outdoor":
			indoor_checked += 1
			var actual_wl: Dictionary = _room.build_active_space_whitelist()
			if not _expect(
				_whitelists_equal(actual_wl, expected_wl),
				"Space '%s' whitelist mismatch!\nactual:   %s\nexpected: %s" % [
					space_id, str(actual_wl), str(expected_wl)
				]
			):
				return false

			if space_id == "club_gamedev":
				if not _expect(
					actual_wl.has("Arcade_01") and not actual_wl.has("Bed_01"),
					"club_gamedev must have Arcade_01 and no Bed_01: %s" % str(actual_wl)
				):
					return false
			elif space_id == "shop_cafe":
				if not _expect(
					actual_wl.has("TeaSet_01") and actual_wl.has("Fridge_01")
					and not actual_wl.has("Bed_01") and not actual_wl.has("Desk_01"),
					"shop_cafe must have TeaSet_01 & Fridge_01 and no Bed_01/Desk_01: %s" % str(actual_wl)
				):
					return false
			elif space_id == "shop_bookshop":
				if not _expect(
					actual_wl.has("Bookcase_01") and actual_wl.has("TeaSet_01")
					and actual_wl.has("Shelf_01") and not actual_wl.has("Desk_01")
					and not actual_wl.has("Bed_01") and not actual_wl.has("Fridge_01"),
					"shop_bookshop must have Bookcase_01, TeaSet_01 and Shelf_01 with no Bed_01/Desk_01/Fridge_01: %s" % str(actual_wl)
				):
					return false
		else:
			saw_outdoor = true
			if not _expect(
				_room.furniture_map.is_empty(),
				"outdoor_park must have empty furniture_map, got %s" % str(_room.furniture_map.keys())
			):
				return false
			for zone_id: String in ["bed", "desk", "fridge", "sofa"]:
				var rug_name: String = String(ZONE_RUG_NAMES[zone_id])
				var rug_outer: Node3D = _room.get_node_or_null(rug_name) as Node3D
				var rug_inner: Node3D = _room.get_node_or_null(rug_name + "Inner") as Node3D
				if not _expect(
					rug_outer != null and not rug_outer.visible
					and rug_inner != null and not rug_inner.visible,
					"outdoor_park must hide %s and %sInner" % [rug_name, rug_name]
				):
					return false

	print("[WORLD_INTERIOR 02] Verified %d indoor spaces + outdoor_park across all 17 spaces" % indoor_checked)
	return _expect(indoor_checked == 16 and saw_outdoor, "Expected 16 indoor + 1 outdoor spaces")


func _test_03_navmesh_reachability_and_empty_zone_rug_sync() -> bool:
	var nav_map: RID = _room.get_world_3d().navigation_map
	var room_center: Vector3 = Vector3(0.05, 0.0, 0.55)
	var total_slots_checked: int = 0

	for space_id: String in REPRESENTATIVE_SPACES:
		var space: Dictionary = World.get_space(space_id)
		var space_kind: String = String(space.get("space_kind", "residence"))
		var prev_iter: int = NavigationServer3D.map_get_iteration_id(nav_map)
		var bake_info: Dictionary = _room.apply_space_profile(space_id, {}, true)
		if not _expect(not _room.navigation_matches_room(nav_map), "Accepted stale floor for " + space_id):
			return false
		if not _expect(await _sync_nav_frames(nav_map, prev_iter), "NavMesh did not synchronize for " + space_id):
			return false

		var polys: int = int(bake_info.get("polygons", 0))
		var min_polys: int = 1 if space_kind == "outdoor" else 10
		if not _expect(polys >= min_polys, "Space '%s' nav polygons=%d (expected >=%d)" % [space_id, polys, min_polys]):
			return false

		var start_snap: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, room_center)
		if space_kind == "outdoor":
			var far_pt: Vector3 = Vector3(-2.0, 0.0, -1.5)
			var far_snap: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, far_pt)
			var park_path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, start_snap, far_snap, true)
			if not _expect(
				start_snap.distance_to(room_center) <= 0.15 and far_snap.distance_to(far_pt) <= 0.15 and park_path.size() >= 2,
				"outdoor_park floor nav unreachable: start_err=%.3f far_err=%.3f pts=%d" % [
					start_snap.distance_to(room_center), far_snap.distance_to(far_pt), park_path.size()
				]
			):
				return false
		for key: Variant in _room.furniture_map:
			var fid: String = String(key)
			var furn: InteractableFurniture = _room.furniture_map[key] as InteractableFurniture
			if not _expect(furn != null and is_instance_valid(furn), "Invalid furniture %s in %s" % [fid, space_id]):
				return false
			for s_idx: int in range(furn.get_slot_count()):
				var goal: Vector3 = furn.get_interact_global_position_for_slot(s_idx)
				var goal_snap: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, goal)
				var snap_err: float = goal_snap.distance_to(goal)
				var path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, start_snap, goal_snap, true)
				if not _expect(
					snap_err <= 0.45 and path.size() >= 2,
					"Space '%s' %s slot %d unreachable! goal=%s snap=%s err=%.3fm pts=%d" % [
						space_id, fid, s_idx, str(goal), str(goal_snap), snap_err, path.size()
					]
				):
					return false
				total_slots_checked += 1

		# Verify rug & wall-prop visibility sync against current_layout and space_kind
		var layout: Dictionary = _room.get_current_layout()
		for zone_id: String in ["bed", "desk", "fridge", "sofa"]:
			var should_show: bool = String(layout.get(zone_id, "none")) != "none"
			var rug_name: String = String(ZONE_RUG_NAMES[zone_id])
			var rug_outer: Node3D = _room.get_node_or_null(rug_name) as Node3D
			var rug_inner: Node3D = _room.get_node_or_null(rug_name + "Inner") as Node3D
			if not _expect(
				rug_outer != null and rug_outer.visible == should_show
				and rug_inner != null and rug_inner.visible == should_show,
				"Space '%s' rug '%s' visible mismatch (expected %s)" % [space_id, rug_name, str(should_show)]
			):
				return false

		var show_home_decor: bool = _room.get_active_shell_style() == "classic_home" and space_kind != "outdoor"
		var expect_bed_props: bool = show_home_decor and String(layout.get("bed", "none")) != "none"
		for prop: Node3D in _room._bed_wall_props:
			if not _expect(prop.visible == expect_bed_props, "Space '%s' bed wall prop '%s' visibility mismatch" % [space_id, prop.name]):
				return false

		var expect_desk_props: bool = show_home_decor and String(layout.get("desk", "none")) != "none"
		for prop: Node3D in _room._desk_wall_props:
			if not _expect(prop.visible == expect_desk_props, "Space '%s' desk wall prop '%s' visibility mismatch" % [space_id, prop.name]):
				return false

		var expect_res_props: bool = show_home_decor
		for prop: Node3D in _room._residential_wall_props:
			if not _expect(prop.visible == expect_res_props, "Space '%s' residential wall prop '%s' visibility mismatch" % [space_id, prop.name]):
				return false

	# Verify direct single-zone HUD toggle also syncs rugs immediately
	_room.apply_space_profile("room_ako", {}, false)
	_room.set_zone_item("sofa", "none", false)
	var sofa_rug: Node3D = _room.get_node_or_null("SofaZoneRug") as Node3D
	if not _expect(sofa_rug != null and not sofa_rug.visible, "set_zone_item('sofa','none') must hide SofaZoneRug"):
		return false
	_room.set_zone_item("sofa", "sofa_default", false)
	if not _expect(sofa_rug != null and sofa_rug.visible, "set_zone_item('sofa','sofa_default') must restore SofaZoneRug"):
		return false

	print("[WORLD_INTERIOR 03] Verified %d furniture slots across %d representative spaces" % [
		total_slots_checked, REPRESENTATIVE_SPACES.size()
	])
	return true


func _test_04_17_interior_themes_visual_differentiation() -> bool:
	var all_space_ids: PackedStringArray = World.get_all_space_ids()
	var seen_signatures: Dictionary = {}
	var tile_themes_verified: Dictionary = {}
	var wood_themes_verified: Dictionary = {}

	for space_id: String in all_space_ids:
		var space: Dictionary = World.get_space(space_id)
		var theme_id: String = String(space.get("interior_theme", ""))
		_room.apply_interior_theme(theme_id)

		var wall_c: Color = _room._mat_wall_upper.albedo_color
		var wain_c: Color = _room._mat_wainscot.albedo_color
		var floor_c: Color = _room._floor_mat.albedo_color
		var is_tile: bool = (_room._floor_tile_tex != null and _room._floor_mat.albedo_texture == _room._floor_tile_tex)
		var is_wood: bool = (_room._floor_maple_tex != null and _room._floor_mat.albedo_texture == _room._floor_maple_tex)

		if not _expect(is_tile != is_wood, "Theme '%s' floor texture must be strictly tile or maple wood" % theme_id):
			return false

		var sig: String = "%s|%s|%s|%s" % [
			wall_c.to_html(false),
			wain_c.to_html(false),
			floor_c.to_html(false),
			"tile" if is_tile else "wood",
		]
		if not _expect(
			not seen_signatures.has(sig),
			"Duplicate visual signature '%s' shared by '%s' and '%s'" % [
				sig, String(seen_signatures.get(sig, "")), theme_id
			]
		):
			return false
		seen_signatures[sig] = theme_id

		if is_tile:
			tile_themes_verified[theme_id] = true
		else:
			wood_themes_verified[theme_id] = true

	for required_tile: String in ["commercial_angel24", "commercial_cafe", "academy_clubroom", "outdoor_park"]:
		if not _expect(tile_themes_verified.has(required_tile), "Theme '%s' must use tile floor texture" % required_tile):
			return false

	for required_wood: String in ["residential_cozy", "residential_oriental", "commercial_bookshop", "academy_prefect"]:
		if not _expect(wood_themes_verified.has(required_wood), "Theme '%s' must use maple wood floor texture" % required_wood):
			return false

	print("[WORLD_INTERIOR 04] Verified %d distinct interior theme signatures (%d tile, %d wood)" % [
		seen_signatures.size(), tile_themes_verified.size(), wood_themes_verified.size()
	])
	return _expect(seen_signatures.size() == 17, "Expected 17 distinct theme signatures, got %d" % seen_signatures.size())


func _test_05_custom_layout_override_and_room_active_toggle() -> bool:
	var default_before: Dictionary = World.get_space("apt_red_201")["default_layout"] as Dictionary
	var prev_feature: String = String(default_before.get("feature", ""))
	if not _expect(prev_feature == "ba_coffee_bar", "Expected apt_red_201 default feature 'ba_coffee_bar', got '%s'" % prev_feature):
		return false

	_room.apply_space_profile("apt_red_201", {"feature": "ba_arcade"}, true)
	var cur_layout: Dictionary = _room.get_current_layout()
	var wl: Dictionary = _room.build_active_space_whitelist()

	if not _expect(
		String(cur_layout.get("feature", "")) == "ba_arcade"
		and String(cur_layout.get("desk", "")) == "ba_yuuka_accounting_station"
		and String(cur_layout.get("decor", "")) == "ba_loaded_bookcase"
		and _room.get_furniture("Arcade_01") != null
		and _room.get_furniture("CoffeeBar_01") == null
		and wl.has("Arcade_01")
		and not wl.has("CoffeeBar_01"),
		"Custom override for apt_red_201 failed: layout=%s wl=%s" % [str(cur_layout), str(wl)]
	):
		return false

	var default_after: Dictionary = World.get_space("apt_red_201")["default_layout"] as Dictionary
	if not _expect(
		String(default_after.get("feature", "")) == "ba_coffee_bar",
		"WorldCatalog default_layout was mutated by override!"
	):
		return false

	# Verify set_room_active(false) and set_room_active(true)
	_room.set_room_active(false)
	if not _expect(
		not _room.visible
		and not _room.nav_region.enabled
		and not _room.sun_light.visible
		and not _room.ceiling_bounce.visible
		and not _room.right_fill.visible
		and not _room.bedside_lamp_light.visible
		and not _room.desk_lamp_light.visible,
		"set_room_active(false) did not disable room, nav_region, or lights"
	):
		return false

	_room.set_room_active(true)
	return _expect(
		_room.visible
		and _room.nav_region.enabled
		and _room.sun_light.visible
		and _room.ceiling_bounce.visible
		and _room.right_fill.visible
		and _room.bedside_lamp_light.visible
		and _room.desk_lamp_light.visible,
		"set_room_active(true) did not re-enable room, nav_region, or lights"
	)


func _test_06_restore_room_ako_zero_residue() -> bool:
	var nav_map: RID = _room.get_world_3d().navigation_map
	var prev_iter: int = NavigationServer3D.map_get_iteration_id(nav_map)
	var bake_info: Dictionary = _room.apply_space_profile("room_ako", {}, true)
	if not _expect(await _sync_nav_frames(nav_map, prev_iter), "Final room navigation did not synchronize"):
		return false

	var keys: Array = _room.furniture_map.keys()
	keys.sort()
	var expected_keys: Array = ["Bed_01", "Desk_01", "Fridge_01", "Sofa_01"]

	if not _expect(
		int(bake_info.get("polygons", 0)) > 10
		and _room.get_active_space_id() == "room_ako"
		and _room.get_active_interior_theme() == "residential_cozy"
		and _room.get_active_preset_id() == "default_schale"
		and keys == expected_keys
		and _room.build_active_space_whitelist() == Resident.DEFAULT_SPACE_WHITELIST,
		"room_ako furniture/preset/whitelist restore mismatch: space=%s theme=%s preset=%s keys=%s" % [
			_room.get_active_space_id(), _room.get_active_interior_theme(), _room.get_active_preset_id(), str(keys)
		]
	):
		return false

	for zone_id: String in ["bed", "desk", "fridge", "sofa"]:
		var rug_name: String = String(ZONE_RUG_NAMES[zone_id])
		var rug_outer: Node3D = _room.get_node_or_null(rug_name) as Node3D
		var rug_inner: Node3D = _room.get_node_or_null(rug_name + "Inner") as Node3D
		if not _expect(
			rug_outer != null and rug_outer.visible and rug_inner != null and rug_inner.visible,
			"room_ako must show %s and %sInner" % [rug_name, rug_name]
		):
			return false

	for prop: Node3D in _room._bed_wall_props:
		if not _expect(prop.visible, "room_ako must show bed wall prop '%s'" % prop.name):
			return false
	for prop: Node3D in _room._desk_wall_props:
		if not _expect(prop.visible, "room_ako must show desk wall prop '%s'" % prop.name):
			return false
	for prop: Node3D in _room._residential_wall_props:
		if not _expect(prop.visible, "room_ako must show residential wall prop '%s'" % prop.name):
			return false

	# Verify exact V4.1 material restoration (matching initial build_room() baseline!)
	return _expect(
		_room._floor_mat.albedo_texture == _room._floor_maple_tex
		and _room._floor_mat.albedo_color.is_equal_approx(Color.WHITE)
		and _room._floor_mat.albedo_color.is_equal_approx(_baseline_floor_tint)
		and _room._floor_mat.uv1_scale.is_equal_approx(_baseline_floor_uv_scale)
		and _room._mat_wall_upper.albedo_color.is_equal_approx(Color("#F8F6F2"))
		and _room._mat_wall_upper.albedo_color.is_equal_approx(_baseline_wall_upper)
		and _room._mat_wainscot.albedo_color.is_equal_approx(Color("#EBE1D5"))
		and _room._mat_wainscot.albedo_color.is_equal_approx(_baseline_wainscot)
		and _room._mat_oak.albedo_color.is_equal_approx(Color("#D4AA7E"))
		and _room._mat_oak.albedo_color.is_equal_approx(_baseline_oak)
		and _room._mat_curtain.albedo_color.is_equal_approx(Color("#F2ECE2"))
		and _room._mat_curtain.albedo_color.is_equal_approx(_baseline_curtain),
		"room_ako materials did not restore exactly to V4.1 baseline! wall=%s wainscot=%s floor=%s" % [
			_room._mat_wall_upper.albedo_color.to_html(false),
			_room._mat_wainscot.albedo_color.to_html(false),
			_room._floor_mat.albedo_color.to_html(false),
		]
	)
