extends SceneTree

const World = preload("res://scripts/world/WorldCatalog.gd")
const Furniture = preload("res://scripts/FurnitureCatalog.gd")

const ARCHETYPE_COUNTS: Dictionary = {
	"classic_residence": 3,
	"mirrored_suite": 4,
	"dorm_lounge": 4,
	"academy_club": 2,
	"commercial_shop": 3,
	"outdoor_courtyard": 1,
}
const FIXTURE_GROUPS: Dictionary = {
	"mirrored_suite": "MirroredDividerGroup",
	"dorm_lounge": "DormBuntingGroup",
	"academy_club": "ClubFixturesGroup",
	"outdoor_courtyard": "CourtyardEdgingGroup",
}
const SHELLS_BY_SPACE: Dictionary = {
	"shop_angel24": "convenience_store",
	"shop_cafe": "patisserie_cafe",
	"shop_bookshop": "artisan_bookshop",
	"apt_green_302": "shanhaijing_oriental",
	"club_gamedev": "academy_club",
	"club_prefect": "academy_club",
}
const SPECIAL_FURNITURE: Dictionary = {
	"shop_angel24": ["Checkout_01", "Shelf_01", "Sofa_01", "CoffeeBar_01"],
	"apt_green_302": ["Bed_01", "Bookcase_01", "TeaSet_01"],
	"room_hina": ["Piano_01"],
	"room_abydos": ["BikeRack_01"],
	"apt_green_301": ["Guitar_01"],
	"apt_green_201": ["Vanity_01"],
	"dorm_gamedev": ["Desk_01", "Easel_01"],
	"apt_red_201": ["Desk_01", "Fitness_01"],
}
const CLASSIC_RUGS: Dictionary = {
	"BedZoneRug": [Vector3(-2.05, 0.005, -1.65), Vector3(2.05, 1.0, 2.15)],
	"DeskZoneRug": [Vector3(1.15, 0.005, -1.95), Vector3(1.88, 1.0, 1.50)],
	"FridgeZoneRug": [Vector3(2.85, 0.005, -0.60), Vector3(1.18, 1.0, 1.92)],
	"SofaZoneRug": [Vector3(-2.36, 0.005, 0.82), Vector3(2.25, 1.0, 2.25)],
}
const ROOM_LIGHTS: Array[String] = [
	"WindowSunLight", "InteriorWarmBounce", "RightZoneFill", "BedsideLampLight", "DeskLampLight",
]
const DOOR_POINT: Vector3 = Vector3(3.16, 0.0, 1.68)
const DOOR_CLEARANCE: Rect2 = Rect2(2.65, 1.10, 1.15, 1.25)
const WINDOW_CLEARANCE: Rect2 = Rect2(-3.80, -0.35, 0.35, 1.90)
const OVERLAP_TOLERANCE: float = 0.01

var _room: RoomBuilder
var _nav_map: RID
var _classic_wall_decor: Dictionary


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_room = RoomBuilder.new()
	root.add_child(_room)
	_room.build_room()
	_nav_map = _room.get_world_3d().navigation_map
	await _wait_for_nav_iteration(0)
	_classic_wall_decor = _wall_decor_snapshot()
	var cases: Array[Callable] = [
		_test_archetype_distribution_and_fixtures,
		_test_special_furniture_and_slots,
		_test_store_proximity_door,
		_test_all_space_navigation,
		_test_all_space_collision_clearance,
		_test_rugs_and_fixture_collision_switching,
		_test_light_count,
		_test_exact_classic_restoration,
	]
	for i: int in range(cases.size()):
		var test: Callable = cases[i]
		var ok: bool = await test.call()
		if not ok:
			_room.free()
			quit(1)
			return
		print("[PHASE55 %d/%d] PASS %s" % [i + 1, cases.size(), test.get_method()])
	_room.free()
	_room = null
	print("[PHASE55] %d/%d PASS" % [cases.size(), cases.size()])
	quit(0)


func _expect(passed: bool, message: String) -> bool:
	if not passed:
		printerr("[PHASE55] FAIL %s" % message)
	return passed


func _node(node_name: String) -> Node3D:
	return _room.find_child(node_name, true, false) as Node3D


func _test_archetype_distribution_and_fixtures() -> bool:
	var counts: Dictionary = {}
	var spaces: PackedStringArray = World.get_all_space_ids()
	if not _expect(spaces.size() == 17 and RoomBuilder.SPACE_LAYOUT_ARCHETYPES.size() == 17, "Expected 17 mapped spaces"):
		return false
	var seen_shells: Dictionary = {}
	for space_id: String in spaces:
		var archetype: String = _room.get_archetype_for_space(space_id)
		counts[archetype] = int(counts.get(archetype, 0)) + 1
		_room.apply_space_profile(space_id, {}, false)
		if not _expect(RoomBuilder.SPACE_LAYOUT_ARCHETYPES.has(space_id) and _room.get_active_layout_archetype() == archetype, "Incorrect active archetype in %s" % space_id):
			return false
		for key: String in FIXTURE_GROUPS:
			var group: Node3D = _node(FIXTURE_GROUPS[key])
			var expected_visible: bool = archetype == key and space_id != "apt_green_302"
			if not _expect(group != null and group.is_visible_in_tree() == expected_visible, "%s fixture visibility in %s" % [FIXTURE_GROUPS[key], space_id]):
				return false
		var shell: String = SHELLS_BY_SPACE.get(space_id, "classic_home")
		if not _expect(_room.get_active_shell_style() == shell, "Incorrect shell for " + space_id):
			return false
		if space_id != "outdoor_park":
			seen_shells[shell] = true
		for style: String in RoomBuilder.SPACE_SHELL_STYLES:
			if style == "classic_home":
				continue
			var group: Node3D = _node(RoomBuilder.SPACE_SHELL_STYLES[style])
			if not _expect(group != null and group.is_visible_in_tree() == (style == shell), "%s shell visibility in %s" % [style, space_id]):
				return false
		if shell != "classic_home":
			for prop_name: String in ["BackPrintBedFrame", "BackPrintCenterFrame", "DeskPegboard", "CoatRackBar", "HangingTote", "ClockRim", "CurtainRod", "SillPot", "WinMullionV"]:
				var prop: Node3D = _node(prop_name)
				if not _expect(prop != null and not prop.is_visible_in_tree(), "%s must be hidden in %s" % [prop_name, space_id]):
					return false
			if not _expect(_node("DoorLeaf").is_visible_in_tree() == (shell == "academy_club"), "%s entrance visibility" % space_id):
				return false
		var shell_details: Array = {
			"shop_angel24": ["AisleNumber-1", "SlidingDoorLeft", "Welcome24H", "Angel24Sign",
				"BackWallAngel24", "StorefrontStreetView", "ChilledDrinksWall", "CheckoutRetailDisplay"],
			"shop_cafe": ["ArchedMuntin0_1", "PatisserieChalkMenu", "OpenSign", "CafePendantLeft"],
			"shop_bookshop": ["BookshopIllustration", "BrassPendant"],
			"apt_green_302": ["CopperRing-1", "ShanhaijingLandscapeScroll", "KeyFret0_0_0"],
			"club_gamedev": ["GamedevPennant", "ClubChalkboard", "ClubLockers", "BlindSlat0"],
			"club_prefect": ["PrefectPennant", "ClubChalkboard", "ClubLockers", "BlindSlat0"],
		}.get(space_id, [])
		for detail: String in shell_details:
			var prop: Node3D = _node(detail)
			if not _expect(prop != null and prop.is_visible_in_tree(), "Missing visible fixture %s in %s" % [detail, space_id]):
				return false

	_room.apply_space_profile("room_ako", {}, false)
	var ako_bed: InteractableFurniture = _room.get_furniture("Bed_01")
	var ako_x: float = ako_bed.position.x
	var ako_divider_visible: bool = _node("MirroredDividerGroup").visible
	_room.apply_space_profile("room_hina", {}, false)
	var hina_bed: InteractableFurniture = _room.get_furniture("Bed_01")
	return _expect(
		counts == ARCHETYPE_COUNTS and seen_shells.size() == 6
		and ako_x < 0.0 and hina_bed.position.x > 0.0
		and not ako_divider_visible and _node("MirroredDividerGroup").visible,
		"Expected five indoor archetypes, one courtyard, six shell styles and beds on opposite sides")


func _test_special_furniture_and_slots() -> bool:
	for space_id: String in SPECIAL_FURNITURE:
		_room.apply_space_profile(space_id, {}, false)
		for fid: String in SPECIAL_FURNITURE[space_id]:
			if not _expect(_room.get_furniture(fid) != null, "Missing %s in %s" % [fid, space_id]):
				return false
	_room.apply_space_profile("apt_red_201", {}, false)
	if not _expect(_room.get_furniture("Desk_01").get_seat_surface(0) != null, "Yuuka needs the imported office seat"):
		return false
	var desk: InteractableFurniture = _room.get_furniture("Desk_01")
	var mat: InteractableFurniture = _room.get_furniture("Fitness_01")
	if not _expect(desk.claim_slot("accountant") == 0 and mat.claim_slot("gymnast") == 0
		and desk.get_slot_count() == 1 and mat.get_slot_count() == 1
		and desk.supports_action("study") and not desk.supports_action("stretch_exercise")
		and mat.supports_action("stretch_exercise")
		and mat.get_action_anchor_global_position().distance_to(desk.get_action_anchor_global_position()) > 0.8,
		"Desk and yoga mat must have independent occupancy, anchors and actions"):
		return false
	_room.set_zone_item("desk", "desk_default", false)
	if not _expect(_room.get_furniture("Fitness_01") == null, "Changing the desk must remove its yoga target"):
		return false
	_room.apply_space_profile("dorm_gamedev", {}, false)
	desk = _room.get_furniture("Desk_01")
	if not _expect(desk.get_slot_count() == 2 and desk.get_seat_surface(0) != null
		and desk.get_seat_surface(1) != null and desk.get_seat_surface(0) != desk.get_seat_surface(1),
		"Both game-dev slots must use their own imported chair"):
		return false
	_room.apply_space_profile("apt_green_302", {}, false)
	var oriental_models: PackedStringArray = ["ba_kisaki_lacquer_bed", "ba_kisaki_antique_shelf", "ba_kisaki_oriental_tea_pavilion"]
	if not _expect(_room.furniture_map.size() == oriental_models.size(), "Unexpected furniture in the Shanhaijing suite"):
		return false
	for item: InteractableFurniture in _room.furniture_map.values():
		if not _expect(oriental_models.has(item.glb_path.get_file().get_basename()), "Non-Shanhaijing furniture in the suite"):
			return false
	return true


func _test_store_proximity_door() -> bool:
	_room.apply_space_profile("shop_angel24", {}, false)
	var panel: Node3D = _node("SlidingDoorLeft")
	var resident: CharacterBody3D = CharacterBody3D.new()
	resident.collision_layer = ChibiAgent.RESIDENT_COLLISION_LAYER
	resident.collision_mask = 0
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = SphereShape3D.new()
	resident.add_child(collision)
	resident.position = DOOR_POINT + Vector3.UP * 0.5
	root.add_child(resident)
	await create_timer(0.42).timeout
	var opened: bool = panel.position.x <= -0.70
	resident.free()
	await create_timer(0.42).timeout
	return _expect(opened and is_equal_approx(panel.position.x, -0.295), "Store door must open at the threshold and close when the resident leaves")


func _apply_and_wait_for_nav(space_id: String) -> bool:
	var before: int = NavigationServer3D.map_get_iteration_id(_nav_map)
	var info: Dictionary = _room.apply_space_profile(space_id, {}, true)
	if not _expect(int(info.get("polygons", 0)) > 0, "%s baked an empty NavMesh" % space_id):
		return false
	return _expect(await _wait_for_nav_iteration(before), "%s NavMesh did not synchronize" % space_id)


func _wait_for_nav_iteration(before: int) -> bool:
	for i: int in range(24):
		await process_frame
		await physics_frame
		if NavigationServer3D.map_get_iteration_id(_nav_map) != before:
			await physics_frame
			await process_frame
			return true
	return false


func _has_complete_path(start: Vector3, goal: Vector3) -> bool:
	var path: PackedVector3Array = NavigationServer3D.map_get_path(_nav_map, start, goal, true)
	return path.size() >= 2 and path[0].distance_to(start) <= 0.05 and path[-1].distance_to(goal) <= 0.05


func _test_all_space_navigation() -> bool:
	var checked_slots: int = 0
	var worst_slot_snap: float = 0.0
	var worst_slot_horizontal_snap: float = 0.0
	var worst_door_snap: float = 0.0
	var reachable_slots: int = 0
	var connected_doors: int = 0
	var spaces: PackedStringArray = World.get_all_space_ids()
	for space_id: String in spaces:
		if not await _apply_and_wait_for_nav(space_id):
			return false
		var start: Vector3 = NavigationServer3D.map_get_closest_point(_nav_map, DOOR_POINT)
		var center: Vector3 = NavigationServer3D.map_get_closest_point(_nav_map, Vector3.ZERO)
		var door_snap: float = start.distance_to(DOOR_POINT)
		worst_door_snap = maxf(worst_door_snap, door_snap)
		if _expect(door_snap <= 0.13 and center.length() <= 0.35 and _has_complete_path(start, center), "%s door-to-center path failed (door snap %.3f m, center snap %.3f m)" % [space_id, door_snap, center.length()]):
			connected_doors += 1
		for id: String in _room.furniture_map:
			var item: InteractableFurniture = _room.get_furniture(id)
			for slot: int in range(item.get_slot_count()):
				var point: Vector3 = item.get_interact_global_position_for_slot(slot)
				var goal: Vector3 = NavigationServer3D.map_get_closest_point(_nav_map, point)
				var snap_error: float = goal.distance_to(point)
				var horizontal_snap: float = Vector2(goal.x - point.x, goal.z - point.z).length()
				worst_slot_snap = maxf(worst_slot_snap, snap_error)
				worst_slot_horizontal_snap = maxf(worst_slot_horizontal_snap, horizontal_snap)
				if _expect(horizontal_snap <= 0.05 and snap_error <= 0.13 and _has_complete_path(start, goal), "%s %s slot %d unreachable at %s (snap %.3f m, horizontal %.3f m)" % [space_id, id, slot, str(point), snap_error, horizontal_snap]):
					reachable_slots += 1
				checked_slots += 1
	print("[PHASE55] Reachable slots %d/%d · Door paths %d/%d · Max snap %.3f m (slot), %.3f m (door)" % [reachable_slots, checked_slots, connected_doors, spaces.size(), worst_slot_snap, worst_door_snap])
	print("[PHASE55] Max horizontal slot snap %.3f m" % worst_slot_horizontal_snap)
	return checked_slots > spaces.size() and reachable_slots == checked_slots and connected_doors == spaces.size()


func _world_collision_boxes(owner_node: Node3D) -> Array[AABB]:
	var boxes: Array[AABB] = []
	for child: Node in owner_node.find_children("*", "CollisionShape3D", true, false):
		var collision: CollisionShape3D = child as CollisionShape3D
		var body: CollisionObject3D = collision.get_parent() as CollisionObject3D
		var box: BoxShape3D = collision.shape as BoxShape3D
		if body != null and body.collision_layer != 0 and box != null and not collision.disabled:
			boxes.append(collision.global_transform * AABB(-box.size * 0.5, box.size))
	return boxes


func _footprint(box: AABB) -> Rect2:
	return Rect2(box.position.x, box.position.z, box.size.x, box.size.z)


func _test_all_space_collision_clearance() -> bool:
	var owners_checked: int = 0
	var box_pairs: int = 0
	var max_depth: float = 0.0
	var spaces: PackedStringArray = World.get_all_space_ids()
	for space_id: String in spaces:
		_room.apply_space_profile(space_id, {}, false)
		var owners: Array[Node3D] = []
		for id: String in _room.furniture_map:
			var item: InteractableFurniture = _room.get_furniture(id)
			# The yoga target shares its parent model and nav obstacle.
			if item.get_parent() is not InteractableFurniture:
				owners.append(item)
		var fixture_groups: Array[String] = [
			String(FIXTURE_GROUPS.get(_room.get_active_layout_archetype(), "")),
			String(RoomBuilder.SPACE_SHELL_STYLES.get(_room.get_active_shell_style(), "")),
		]
		for group_name: String in fixture_groups:
			if group_name.is_empty():
				continue
			var group: Node3D = _node(group_name)
			for body: Node in group.find_children("*", "StaticBody3D", true, false):
				if (body as StaticBody3D).collision_layer != 0:
					owners.append(body as StaticBody3D)
		var world_boxes: Array[Array] = []
		for owner_node: Node3D in owners:
			var boxes: Array[AABB] = _world_collision_boxes(owner_node)
			if not _expect(not boxes.is_empty(), "%s %s has no enabled box collider" % [space_id, owner_node.name]):
				return false
			world_boxes.append(boxes)
			for box: AABB in boxes:
				var footprint: Rect2 = _footprint(box)
				if not _expect(Rect2(-3.8, -3.0, 7.6, 6.0).encloses(footprint), "%s %s clips a perimeter wall" % [space_id, owner_node.name]):
					return false
				if not _expect(not footprint.intersects(DOOR_CLEARANCE), "%s %s clips door clearance: %s" % [space_id, owner_node.name, str(footprint)]):
					return false
				if not _expect(box.end.y <= 0.98 or not footprint.intersects(WINDOW_CLEARANCE), "%s %s clips window clearance" % [space_id, owner_node.name]):
					return false
			owners_checked += 1
		for i: int in range(owners.size()):
			for j: int in range(i + 1, owners.size()):
				for a: AABB in world_boxes[i]:
					for b: AABB in world_boxes[j]:
						var overlap: AABB = a.intersection(b)
						var depth: float = minf(overlap.size.x, minf(overlap.size.y, overlap.size.z))
						max_depth = maxf(max_depth, depth)
						box_pairs += 1
						if not _expect(depth <= OVERLAP_TOLERANCE, "%s %s / %s overlap by %.3f m" % [space_id, owners[i].name, owners[j].name, depth]):
							return false
	print("[PHASE55] %d spaces · %d furniture/fixture placements · %d AABB pairs · 0 overlaps above %.2f m (max %.3f m) · doors/windows clear" % [spaces.size(), owners_checked, box_pairs, OVERLAP_TOLERANCE, max_depth])
	return true


func _test_rugs_and_fixture_collision_switching() -> bool:
	var bed_rug: Node3D = _node("BedZoneRug")
	var rug_inner: Node3D = _node("BedZoneRugInner")
	var divider: StaticBody3D = _node("DividerObstacle") as StaticBody3D
	var lockers: StaticBody3D = _node("LockerObstacle") as StaticBody3D
	if not await _apply_and_wait_for_nav("room_hina"):
		return false
	var divider_floor: Vector3 = divider.global_position
	if not _expect(
		bed_rug.position.x > 0.0 and bed_rug.scale != CLASSIC_RUGS["BedZoneRug"][1]
		and rug_inner.position.is_equal_approx(bed_rug.position + Vector3(0.0, 0.001, 0.0))
		and rug_inner.scale == bed_rug.scale and divider.collision_layer == 1 and lockers.collision_layer == 0
		and NavigationServer3D.map_get_closest_point(_nav_map, divider_floor).distance_to(divider_floor) >= 0.30,
		"Mirror rug and divider must move into the room and block the active NavMesh"):
		return false
	if not await _apply_and_wait_for_nav("club_gamedev"):
		return false
	if not _expect(divider.collision_layer == 0 and lockers.collision_layer == 1, "Club must enable lockers and disable the divider before baking"):
		return false
	if not await _apply_and_wait_for_nav("room_ako"):
		return false
	var former_divider: Vector3 = NavigationServer3D.map_get_closest_point(_nav_map, divider_floor)
	var snap_error: float = former_divider.distance_to(divider_floor)
	var connected: bool = _has_complete_path(NavigationServer3D.map_get_closest_point(_nav_map, DOOR_POINT), former_divider)
	return _expect(
		bed_rug.position == CLASSIC_RUGS["BedZoneRug"][0] and bed_rug.scale == CLASSIC_RUGS["BedZoneRug"][1]
		and divider.collision_layer == 0 and lockers.collision_layer == 0
		and snap_error <= 0.10 and connected,
		"Classic restore failed: rug=%s scale=%s layers=%d/%d old divider snap=%s (%.3f m) connected=%s" % [
			bed_rug.position, bed_rug.scale, divider.collision_layer, lockers.collision_layer, former_divider, snap_error, connected
		])


func _test_light_count() -> bool:
	for space_id: String in World.get_all_space_ids():
		_room.apply_space_profile(space_id, {}, false)
		var expected: Array[String] = ROOM_LIGHTS.duplicate()
		if _room.get_current_layout()["fridge"] == "fridge_default":
			expected.append("FridgeInteriorLight")
		var actual: Array[String] = []
		for child: Node in _room.find_children("*", "Light3D", true, false):
			actual.append(String(child.name))
		actual.sort()
		expected.sort()
		if not _expect(actual == expected, "%s Light3D changed: %s" % [space_id, str(actual)]):
			return false
	return true


func _wall_decor_snapshot() -> Dictionary:
	var snapshot: Dictionary = {}
	for node: Node in _node("ResidentialWallDecor").find_children("*", "MeshInstance3D", true, false):
		var prop: MeshInstance3D = node as MeshInstance3D
		var material: StandardMaterial3D = prop.material_override as StandardMaterial3D
		snapshot[prop.name] = [prop.global_transform, prop.is_visible_in_tree(), material.albedo_color]
	return snapshot


func _test_exact_classic_restoration() -> bool:
	_room.apply_space_profile("room_hina", {}, false)
	_room.apply_space_profile("room_ako", {}, false)
	var default_layout: Dictionary = Furniture.get_preset_layout("default_schale")
	if not _expect(
		_room.get_active_layout_archetype() == "classic_residence"
		and _room.get_active_interior_theme() == "residential_cozy"
		and _room.get_current_layout() == default_layout
		and _room.get_active_preset_id() == "default_schale"
		and not _classic_wall_decor.is_empty() and _wall_decor_snapshot() == _classic_wall_decor,
		"room_ako must restore V4.1 layout, preset and wall props"):
		return false

	for rug_name: String in CLASSIC_RUGS:
		var expected: Array = CLASSIC_RUGS[rug_name]
		var outer: Node3D = _node(rug_name)
		var inner: Node3D = _node(rug_name + "Inner")
		var outer_pos: Vector3 = expected[0]
		if not _expect(
			outer.position == outer_pos and outer.scale == expected[1] and outer.is_visible_in_tree()
			and inner.position == outer_pos + Vector3(0.0, 0.001, 0.0) and inner.scale == expected[1] and inner.is_visible_in_tree(),
			"room_ako changed V4.1 rug %s" % rug_name):
			return false
	for layout: Dictionary in [default_layout, Furniture.get_preset_layout("millennium_gamedev")]:
		_room.apply_layout(layout, false)
		if not _assert_catalog_transforms(layout):
			return false
	_room.apply_theme_preset("default_schale", false)
	return _assert_catalog_transforms(default_layout) and _expect(_wall_decor_snapshot() == _classic_wall_decor, "Applying a preset must restore classic wall decor")


func _assert_catalog_transforms(layout: Dictionary) -> bool:
	for zone_id: String in layout:
		var item_id: String = layout[zone_id]
		if item_id == "none":
			continue
		var spec: Dictionary = Furniture.get_item_spec(zone_id, item_id)
		var item: InteractableFurniture = _room.get_furniture(spec["furniture_id"])
		var rotation: Vector3 = Vector3(0.0, spec["rot_y"], 0.0)
		if not _expect(
			_room.get_active_layout_archetype() == "classic_residence"
			and item != null and item.position == spec["pos"] and item.rotation_degrees.is_equal_approx(rotation),
			"Classic layout changed catalog pose for %s" % item_id):
			return false
	return true
