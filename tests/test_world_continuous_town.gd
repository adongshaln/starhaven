extends SceneTree

const Catalog = preload("res://scripts/world/WorldCatalog.gd")
const Builder = preload("res://scripts/world/DistrictBuilder.gd")

const EPSILON: float = 0.0001

var _builder: Builder
var _case_number: int = 0
var _failed_assertions: int = 0
var _baseline_nodes: int = 0
var _summary: Dictionary = {}
var _path_stats: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_baseline_nodes = get_node_count()
	_builder = Builder.new()
	root.add_child(_builder)
	var cases: Array[Callable] = [
		_test_continuous_build_and_no_overlap,
		_test_continuous_navigation_88m,
		_test_backdrop_five_layer_firewall,
		_test_camera_zero_occlusion,
		_test_coordinate_mapping_and_picking,
		_test_single_district_fallback_and_cleanup,
	]
	for test: Callable in cases:
		_case_number += 1
		var before: int = _failed_assertions
		await test.call()
		if before == _failed_assertions:
			print("[%d/6] PASS %s" % [_case_number, test.get_method()])
	print("Continuous summary: %s" % str(_summary))
	print("Path stats: %s" % str(_path_stats))
	if _failed_assertions == 0:
		print("6/6 PASS")
	else:
		printerr("%d failed assertions" % _failed_assertions)
	quit(0 if _failed_assertions == 0 else 1)


func _expect(condition: bool, message: String) -> bool:
	if not condition:
		_failed_assertions += 1
		printerr("[%d/6] FAIL %s" % [_case_number, message])
	return condition


func _test_continuous_build_and_no_overlap() -> void:
	var report: Dictionary = _builder.build_continuous_world()
	_summary = report
	_expect(_builder.is_continuous_world and bool(report.get("is_continuous_world", false)),
		"Continuous world flag enabled")
	_expect(_builder.active_district_id == Catalog.RESIDENTIAL,
		"Default active district is residential")
	_expect(_builder.hero_buildings.size() == 11 and int(report.get("hero_count", 0)) == 11,
		"All 11 core buildings constructed across three districts")
	_expect(int(report.get("backdrop_count", 0)) == 15,
		"All 15 backdrop buildings constructed")
	var batch_count: int = int(report.get("multimesh_count", 0))
	_expect(batch_count > 0 and batch_count <= 6,
		"Backdrops merged across all districts into <= 6 MultiMesh batches (got %d)" % batch_count)
	_expect(int(report.get("nav_verts", 0)) > 0 and int(report.get("nav_polys", 0)) > 0,
		"Synchronous 88m NavMesh baked")
	_expect(_builder.district_sun_light != null
		and is_equal_approx(_builder.district_sun_light.directional_shadow_max_distance, 115.0),
		"Single directional sun light configured for 115m shadow span")

	var nav_mesh: NavigationMesh = _builder.nav_region.navigation_mesh
	_expect(nav_mesh.cell_size > 0.0 and nav_mesh.cell_size <= 0.14 + EPSILON
		and nav_mesh.cell_height > 0.0 and nav_mesh.cell_height <= 0.08 + EPSILON
		and is_equal_approx(nav_mesh.agent_radius, 0.35) and is_equal_approx(nav_mesh.agent_height, 1.10),
		"Continuous NavMesh voxel precision and agent dimensions match spec")

	var cam_bounds: Dictionary = _builder.get_continuous_camera_bounds()
	_expect(cam_bounds.get("min", Vector3.ZERO) == Vector3(-34.0, 0.45, -4.5)
		and cam_bounds.get("max", Vector3.ZERO) == Vector3(34.0, 0.45, 5.0),
		"Continuous camera panning bounds match spec")

	var ground: Node3D = _builder.get_node("Ground")
	var plinth: MeshInstance3D = ground.get_node("Plinth")
	var plinth_bounds: AABB = plinth.global_transform * plinth.get_aabb()
	_expect(Vector2(plinth_bounds.size.x, plinth_bounds.size.z).is_equal_approx(Builder.CONTINUOUS_WORLD_BOUNDS.size),
		"Unified 88m x 22m plinth dimensions")

	var fitted_boxes: Array[AABB] = []
	var fitted_ids: Array[String] = []
	for district_id: String in Builder.CONTINUOUS_DISTRICT_ORDER:
		var offset_x: float = _builder.get_district_offset_x(district_id)
		var expected_stop: Vector3 = Vector3(-12.6 + offset_x, 0.0, -1.3)
		_expect(_builder.get_transit_stop_world_pos(district_id).is_equal_approx(expected_stop),
			"Transit stop world pos shifted for " + district_id)
		for record: Dictionary in Catalog.get_enterable_buildings(district_id):
			var building_id: String = record["building_id"]
			var hero: Node3D = _builder.hero_buildings.get(building_id)
			if not _expect(hero != null, "Hero exists: " + building_id):
				continue
			var bounds: AABB = _model_bounds(hero.get_node("Model"))
			var footprint: Rect2 = Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z)
			_expect(Builder.CONTINUOUS_WORLD_BOUNDS.encloses(footprint),
				"Hero footprint inside 88m bounds: " + building_id)
			_expect(is_zero_approx(bounds.position.y),
				"Hero sits on grade: " + building_id)
			var base_door: Vector3 = record["door_world_pos"]
			var expected_door: Vector3 = base_door + Vector3(offset_x, 0.0, 0.0)
			var actual_door: Vector3 = _builder.get_door_world_pos(building_id)
			_expect(actual_door.is_equal_approx(expected_door),
				"Shifted door position matches catalog: " + building_id)
			_expect(bounds.end.z <= actual_door.z - 0.42 + EPSILON,
				"Full door clearance maintained: " + building_id)
			var focus: Vector3 = _builder.get_building_focus_anchor(building_id)
			_expect(focus.is_equal_approx(Vector3(actual_door.x, 1.5, actual_door.z - 1.2)),
				"Focus anchor computed from actual world door: " + building_id)
			for i: int in fitted_boxes.size():
				_expect(not bounds.intersects(fitted_boxes[i]),
					"No world AABB overlap between %s and %s" % [building_id, fitted_ids[i]])
			fitted_boxes.append(bounds)
			fitted_ids.append(building_id)

	# Verify east academy plaza stays clear of bldg_dorm_gamedev.
	var dorm_hero: Node3D = _builder.hero_buildings.get("bldg_dorm_gamedev")
	var dorm_bounds: AABB = _model_bounds(dorm_hero.get_node("Model"))
	var plaza_node: Node3D = _builder.get_node_or_null("StreetFurniture/AcademyEastSakuraPlaza")
	_expect(plaza_node != null, "East academy sakura rest plaza built")
	if plaza_node != null:
		var plaza_paving: MeshInstance3D = plaza_node.get_node("PlazaPaving")
		var plaza_bounds: AABB = plaza_paving.global_transform * plaza_paving.get_aabb()
		_expect(dorm_bounds.end.x < plaza_bounds.position.x,
			"East academy sakura plaza clears dorm building (dorm end_x=%.2f, plaza start_x=%.2f)" % [
				dorm_bounds.end.x, plaza_bounds.position.x])


func _test_continuous_navigation_88m() -> void:
	var map: RID = _builder.get_world_3d().get_navigation_map()
	var region: RID = _builder.nav_region.get_rid()
	var probe_door: Vector3 = _builder.get_door_world_pos("bldg_villa_ako")
	var synchronized: bool = false
	for frame: int in 60:
		await physics_frame
		await process_frame
		if NavigationServer3D.map_get_iteration_id(map) > 0 \
				and NavigationServer3D.map_get_closest_point_owner(map, probe_door) == region:
			synchronized = true
			break
	if not _expect(synchronized, "88m NavRegion synchronized with NavigationServer3D"):
		return

	for vertex: Vector3 in _builder.nav_region.navigation_mesh.get_vertices():
		_expect(is_zero_approx(vertex.y), "All NavMesh vertices lie on y=0 ground plane")

	for district_id: String in Builder.CONTINUOUS_DISTRICT_ORDER:
		var stop: Vector3 = _builder.get_transit_stop_world_pos(district_id)
		var snapped_stop: Vector3 = NavigationServer3D.map_get_closest_point(map, stop)
		_expect(stop.distance_to(snapped_stop) <= 0.45,
			"Transit stop snaps to NavMesh within 0.45m: " + district_id)
		for record: Dictionary in Catalog.get_enterable_buildings(district_id):
			var building_id: String = record["building_id"]
			var door: Vector3 = _builder.get_door_world_pos(building_id)
			var snapped: Vector3 = NavigationServer3D.map_get_closest_point(map, door)
			_expect(door.distance_to(snapped) <= 0.45 and is_zero_approx(snapped.y),
				"Door snaps to NavMesh within 0.45m: %s (dist=%.3f)" % [building_id, door.distance_to(snapped)])

	var door_ako: Vector3 = _builder.get_door_world_pos("bldg_villa_ako")
	var door_cafe: Vector3 = _builder.get_door_world_pos("bldg_shop_cafe")
	var door_dorm: Vector3 = _builder.get_door_world_pos("bldg_dorm_gamedev")

	var path_a: PackedVector3Array = _query_walk_path(map, door_ako, door_cafe)
	var path_b: PackedVector3Array = _query_walk_path(map, door_cafe, door_dorm)
	var path_c: PackedVector3Array = _query_walk_path(map, door_ako, door_dorm)
	var path_c_opt: PackedVector3Array = NavigationServer3D.map_get_path(
		map,
		NavigationServer3D.map_get_closest_point(map, door_ako),
		NavigationServer3D.map_get_closest_point(map, door_dorm),
		true
	)

	var len_a: float = _path_length(path_a)
	var len_b: float = _path_length(path_b)
	var len_c: float = _path_length(path_c)
	_path_stats = {
		"path_a_pts": path_a.size(), "path_a_len": snappedf(len_a, 0.01),
		"path_b_pts": path_b.size(), "path_b_len": snappedf(len_b, 0.01),
		"path_c_pts": path_c.size(), "path_c_len": snappedf(len_c, 0.01),
		"path_c_opt_pts": path_c_opt.size(),
	}

	_expect(path_a.size() >= 3 and path_a[-1].distance_to(door_cafe) <= 0.45,
		"Path A (ako -> cafe) connected (pts=%d, end_err=%.3f)" % [
			path_a.size(), path_a[-1].distance_to(door_cafe) if not path_a.is_empty() else INF])
	_expect(path_b.size() >= 3 and path_b[-1].distance_to(door_dorm) <= 0.45,
		"Path B (cafe -> dorm) connected (pts=%d, end_err=%.3f)" % [
			path_b.size(), path_b[-1].distance_to(door_dorm) if not path_b.is_empty() else INF])
	_expect(path_c.size() >= 3 and path_c[-1].distance_to(door_dorm) <= 0.45,
		"Path C (ako -> dorm) connected (pts=%d, end_err=%.3f)" % [
			path_c.size(), path_c[-1].distance_to(door_dorm) if not path_c.is_empty() else INF])
	_expect(len_c >= 60.0,
		"Full-town traversal path C length >= 60m (got %.2fm)" % len_c)
	_expect(_path_crosses_x_on_navmesh(map, path_c, -15.0) and _path_crosses_x_on_navmesh(map, path_c, 15.0),
		"Path C genuinely traverses both x=-15 and x=+15 connector zones")


func _query_walk_path(map: RID, from_pos: Vector3, to_pos: Vector3) -> PackedVector3Array:
	var start: Vector3 = NavigationServer3D.map_get_closest_point(map, from_pos)
	var goal: Vector3 = NavigationServer3D.map_get_closest_point(map, to_pos)
	var optimized: PackedVector3Array = NavigationServer3D.map_get_path(map, start, goal, true)
	if optimized.size() >= 3:
		return optimized
	# On an unobstructed straight sidewalk, funnel string-pulling collapses collinear portals to 2 endpoints;
	# fall back to the polygon corridor path to inspect every traversed NavMesh portal along the 88m street.
	return NavigationServer3D.map_get_path(map, start, goal, false)


func _path_length(path: PackedVector3Array) -> float:
	var total: float = 0.0
	for i: int in range(1, path.size()):
		total += path[i - 1].distance_to(path[i])
	return total


func _path_crosses_x_on_navmesh(map: RID, path: PackedVector3Array, target_x: float) -> bool:
	for i: int in range(1, path.size()):
		var a: Vector3 = path[i - 1]
		var b: Vector3 = path[i]
		if (a.x <= target_x and b.x >= target_x) or (a.x >= target_x and b.x <= target_x):
			var dx: float = b.x - a.x
			var t: float = 0.0 if is_zero_approx(dx) else (target_x - a.x) / dx
			var cross_pt: Vector3 = a.lerp(b, clampf(t, 0.0, 1.0))
			var snapped: Vector3 = NavigationServer3D.map_get_closest_point(map, cross_pt)
			if cross_pt.distance_to(snapped) <= 0.45 and absf(cross_pt.z) <= 10.5:
				return true
	return false


func _test_backdrop_five_layer_firewall() -> void:
	var stats: Dictionary = _builder.get_performance_stats()
	var backdrop_root: Node3D = _builder.get_node("BackdropBuildingsRoot")
	var visual_nodes: Array[Node] = [backdrop_root]
	visual_nodes.append_array(backdrop_root.find_children("*", "", true, false))

	var batch_count: int = 0
	var instance_total: int = 0
	for node: Node in visual_nodes:
		_expect(node.get_script() == null and not node is Light3D and not node is Area3D
			and not node is CollisionObject3D and not node is CollisionShape3D,
			"Backdrop subtree node passes zero-logic/light/area/physics firewall: " + str(node.name))
		if node is MultiMeshInstance3D:
			var batch: MultiMeshInstance3D = node as MultiMeshInstance3D
			batch_count += 1
			instance_total += batch.multimesh.instance_count
			_expect(batch.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
				"Backdrop MultiMesh disables shadows: " + str(batch.name))

	_expect(instance_total == 15 and int(stats["backdrop_instance_count"]) == 15,
		"Total backdrop instances across 3 districts == 15")
	_expect(batch_count > 0 and batch_count <= 6 and int(stats["backdrop_multimesh_count"]) == batch_count,
		"Merged backdrop MultiMesh batch count in (0, 6]: %d" % batch_count)
	_expect(int(stats["backdrop_light_count"]) == 0 and int(stats["backdrop_area_count"]) == 0
		and int(stats["backdrop_script_count"]) == 0,
		"Zero backdrop lights, areas, and scripts")
	_expect(int(stats["district_realtime_light_count"]) == 1,
		"Single realtime directional light reported")

	var lights: Array[Node] = _builder.find_children("*", "Light3D", true, false)
	_expect(lights.size() == 1 and lights[0] == _builder.district_sun_light,
		"Exactly one Light3D in entire continuous town")

	var colliders: Node3D = _builder.nav_region.get_node("BackdropColliders")
	var expected_street: int = 0
	var expected_rear: int = 0
	for district_id: String in Builder.CONTINUOUS_DISTRICT_ORDER:
		for record: Dictionary in Catalog.get_backdrop_buildings(district_id):
			var backdrop_id: String = record["backdrop_id"]
			var body: StaticBody3D = colliders.get_node_or_null(backdrop_id)
			if bool(record["has_street_collider"]):
				expected_street += 1
				if _expect(body != null and body.get_child_count() == 1,
						"Street backdrop has single static collider: " + backdrop_id):
					var shape_node: CollisionShape3D = body.get_child(0)
					_expect(shape_node.shape is BoxShape3D, "Street collider uses BoxShape3D: " + backdrop_id)
			else:
				expected_rear += 1
				_expect(body == null, "Rear backdrop has zero physics collider: " + backdrop_id)

	_expect(expected_street == 10 and expected_rear == 5
		and colliders.get_child_count() == 10 and int(stats["backdrop_collider_count"]) == 10,
		"Exactly 10 street colliders and 5 rear zero-physics backdrops")

	var all_static_bodies: Array[Node] = _builder.find_children("*", "StaticBody3D", true, false)
	_expect(all_static_bodies.size() == 5 + 11 + 10,
		"Exactly 1 floor + 4 outer perimeter walls + 11 heroes + 10 street backdrops (no divider walls)")


func _test_camera_zero_occlusion() -> void:
	var all_backdrop_bounds: Dictionary[String, AABB] = _all_backdrop_bounds()
	_expect(all_backdrop_bounds.size() == 15, "Collected fitted world AABBs for all 15 backdrops")

	for district_id: String in Builder.CONTINUOUS_DISTRICT_ORDER:
		for record: Dictionary in Catalog.get_backdrop_buildings(district_id):
			var id: String = record["backdrop_id"]
			if not all_backdrop_bounds.has(id):
				continue
			var bounds: AABB = all_backdrop_bounds[id]
			var original_pos: Vector3 = record["pos"]
			var frontage: bool = original_pos.z > 2.0 and original_pos.z < 6.5
			var max_h: float = 2.45 if frontage else 4.0
			_expect(bounds.size.y <= max_h + EPSILON and is_zero_approx(bounds.position.y),
				"Backdrop height capped and grounded: " + id)
			if frontage:
				_expect(bounds.position.z >= 3.6 - EPSILON,
					"Foreground backdrop clears south sidewalk: " + id)

	var total_occlusions: int = 0
	for district_id: String in Builder.CONTINUOUS_DISTRICT_ORDER:
		var preset: Dictionary = _builder.get_district_camera_preset(district_id)
		var expected_anchor: Vector3 = Vector3(_builder.get_district_offset_x(district_id), 0.45, -1.0)
		var anchor: Vector3 = preset["anchor"]
		_expect(anchor.is_equal_approx(expected_anchor),
			"Continuous camera preset anchor centered on " + district_id)
		var yaw: Basis = Basis(Vector3.UP, deg_to_rad(float(preset["yaw_deg"])))
		var pitch: Basis = Basis(Vector3.RIGHT, deg_to_rad(float(preset["pitch_deg"])))
		var cam_eye: Vector3 = anchor + yaw * pitch * Vector3.BACK * float(preset["distance"])

		for hero_record: Dictionary in Catalog.get_enterable_buildings(district_id):
			var building_id: String = hero_record["building_id"]
			var target: Vector3 = _builder.get_door_world_pos(building_id) + Vector3(0.0, 0.5, 0.0)
			for backdrop_id: String in all_backdrop_bounds:
				var bounds: AABB = all_backdrop_bounds[backdrop_id]
				if _segment_hits_aabb(cam_eye, target, bounds):
					total_occlusions += 1
					_expect(false, "Backdrop %s occluded %s from %s camera" % [
						backdrop_id, building_id, district_id])
	_expect(total_occlusions == 0, "Zero foreground camera occlusions across all 3 districts")


func _test_coordinate_mapping_and_picking() -> void:
	_expect(_builder.get_district_at_world_x(-30.0) == Catalog.RESIDENTIAL,
		"x=-30.0 maps to district_residential")
	_expect(_builder.get_district_at_world_x(0.0) == Catalog.COMMERCIAL,
		"x=0.0 maps to district_commercial")
	_expect(_builder.get_district_at_world_x(30.0) == Catalog.ACADEMY,
		"x=30.0 maps to district_academy")
	_expect(_builder.get_district_at_world_x(-15.01) == Catalog.RESIDENTIAL
		and _builder.get_district_at_world_x(-15.0) == Catalog.COMMERCIAL
		and _builder.get_district_at_world_x(15.0) == Catalog.COMMERCIAL
		and _builder.get_district_at_world_x(15.01) == Catalog.ACADEMY,
		"Connector boundary thresholds map cleanly at x = ±15.0")

	var sample_ids: Array[String] = [
		"bldg_villa_ako", "bldg_apt_emerald",
		"bldg_shop_cafe", "bldg_plaza_park",
		"bldg_academy_main", "bldg_dorm_gamedev",
	]
	for building_id: String in sample_ids:
		var hero: Node3D = _builder.hero_buildings[building_id]
		var picked: String = _builder.pick_building_from_ray(hero.global_position + Vector3.UP * 12.0, Vector3.DOWN)
		_expect(picked == building_id, "Downward ray picks core building: " + building_id)

	for district_id: String in Builder.CONTINUOUS_DISTRICT_ORDER:
		var offset_x: float = _builder.get_district_offset_x(district_id)
		for backdrop: Dictionary in Catalog.get_backdrop_buildings(district_id):
			var base_pos: Vector3 = backdrop["pos"]
			var world_pos: Vector3 = base_pos + Vector3(offset_x, 0.0, 0.0)
			var picked: String = _builder.pick_building_from_ray(world_pos + Vector3.UP * 12.0, Vector3.DOWN)
			_expect(picked.is_empty(), "Backdrop building returns empty pick id: " + str(backdrop["backdrop_id"]))

	# Verify shared lamp material across all 88m street furniture lamps + connector/plaza lamps.
	var furniture_root: Node3D = _builder.get_node("StreetFurniture")
	var globes: Array[Node] = furniture_root.find_children("LampGlobe*", "MeshInstance3D", true, false)
	_expect(globes.size() > 24, "All three districts plus connectors/plaza lamps built (%d)" % globes.size())
	if not globes.is_empty():
		var first_globe: MeshInstance3D = globes[0] as MeshInstance3D
		var shared_mat: StandardMaterial3D = first_globe.material_override as StandardMaterial3D
		for globe: MeshInstance3D in globes:
			_expect(globe.material_override == shared_mat, "All 88m lamp globes share one emissive material")


func _test_single_district_fallback_and_cleanup() -> void:
	var old_ids: Array[int] = []
	for child: Node in _builder.find_children("*", "", true, false):
		old_ids.append(child.get_instance_id())

	var report: Dictionary = _builder.build_district(Catalog.RESIDENTIAL)
	for id: int in old_ids:
		_expect(not is_instance_id_valid(id), "Previous continuous world node freed on single-district switch: %d" % id)

	_expect(not _builder.is_continuous_world and not bool(report.get("is_continuous_world", true)),
		"Switching back to single district resets is_continuous_world to false")
	_expect(_builder.active_district_id == Catalog.RESIDENTIAL,
		"Active district is residential")
	_expect(_builder.hero_buildings.size() == 5 and int(report.get("hero_count", 0)) == 5,
		"Single district has exactly 5 residential heroes with zero leftovers")
	_expect(is_zero_approx(_builder.get_district_offset_x(Catalog.ACADEMY)),
		"Single district offset returns 0.0")
	_expect(_builder.get_district_at_world_x(30.0) == Catalog.RESIDENTIAL,
		"Single district world_x mapping returns active_district_id")
	var single_preset: Dictionary = _builder.get_district_camera_preset(Catalog.ACADEMY)
	var single_anchor: Vector3 = single_preset["anchor"]
	_expect(single_anchor == Vector3(0.0, 0.45, -1.0),
		"Single district camera preset restores origin anchor")

	var builder_id: int = _builder.get_instance_id()
	var descendants: Array[int] = []
	for child: Node in _builder.find_children("*", "", true, false):
		descendants.append(child.get_instance_id())
	root.remove_child(_builder)
	_builder.free()
	_builder = null
	await process_frame
	_expect(not is_instance_id_valid(builder_id), "DistrictBuilder freed cleanly")
	for id: int in descendants:
		_expect(not is_instance_id_valid(id), "Remaining child node freed cleanly: %d" % id)
	_expect(get_node_count() == _baseline_nodes,
		"SceneTree node count restored to baseline (0 leaks)")


func _all_backdrop_bounds() -> Dictionary[String, AABB]:
	var output: Dictionary[String, AABB] = {}
	var backdrop_root: Node3D = _builder.get_node("BackdropBuildingsRoot")
	for child: Node in backdrop_root.get_children():
		var batch: MultiMeshInstance3D = child as MultiMeshInstance3D
		var multimesh: MultiMesh = batch.multimesh
		var placements: Array[Transform3D] = batch.get_meta("instance_transforms")
		var ids: PackedStringArray = batch.get_meta("backdrop_ids")
		for index: int in ids.size():
			var placement: Transform3D
			if DisplayServer.get_name() == "headless":
				placement = placements[index]
			else:
				placement = multimesh.get_instance_transform(index)
			output[ids[index]] = batch.global_transform * placement * multimesh.mesh.get_aabb()
	return output


func _model_bounds(model: Node3D) -> AABB:
	var meshes: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D:
		meshes.push_front(model)
	var bounds: AABB
	var first: bool = true
	for mesh: MeshInstance3D in meshes:
		var world: AABB = mesh.global_transform * mesh.get_aabb()
		bounds = world if first else bounds.merge(world)
		first = false
	return bounds


func _segment_hits_aabb(origin: Vector3, target: Vector3, aabb: AABB) -> bool:
	var direction: Vector3 = target - origin
	var near: float = 0.0
	var far: float = 1.0
	for axis: int in 3:
		if is_zero_approx(direction[axis]):
			if origin[axis] < aabb.position[axis] or origin[axis] > aabb.end[axis]:
				return false
			continue
		var first: float = (aabb.position[axis] - origin[axis]) / direction[axis]
		var second: float = (aabb.end[axis] - origin[axis]) / direction[axis]
		near = maxf(near, minf(first, second))
		far = minf(far, maxf(first, second))
		if near > far:
			return false
	return true
