extends SceneTree

const Catalog = preload("res://scripts/world/WorldCatalog.gd")
const Builder = preload("res://scripts/world/DistrictBuilder.gd")

const DISTRICTS: Array[String] = [Catalog.RESIDENTIAL, Catalog.COMMERCIAL, Catalog.ACADEMY]
const EXPECTED_BATCHES: Dictionary = {Catalog.RESIDENTIAL: 3, Catalog.COMMERCIAL: 4, Catalog.ACADEMY: 3}
const EPSILON: float = 0.0001

var _builder: Builder
var _case_number: int = 0
var _failed_assertions: int = 0
var _baseline_nodes: int
var _results: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_baseline_nodes = get_node_count()
	_builder = Builder.new()
	root.add_child(_builder)
	var cases: Array[Callable] = [
		_test_build_and_switch, _test_multimesh_batches, _test_backdrop_budget, _test_navigation,
		_test_camera_clearance, _test_building_feedback, _test_day_night, _test_cleanup,
	]
	for test: Callable in cases:
		_case_number += 1
		var before: int = _failed_assertions
		await test.call()
		if before == _failed_assertions:
			print("[%d/8] PASS %s" % [_case_number, test.get_method()])
	for district_id: String in DISTRICTS:
		print("%s %s" % [district_id, _results.get(district_id, {})])
	if _failed_assertions == 0:
		print("8/8 PASS")
	else:
		printerr("%d failed assertions" % _failed_assertions)
	quit(0 if _failed_assertions == 0 else 1)


func _expect(condition: bool, message: String) -> bool:
	if not condition:
		_failed_assertions += 1
		printerr("[%d/8] FAIL %s" % [_case_number, message])
	return condition


func _test_build_and_switch() -> void:
	var sequence: Array[String] = [Catalog.RESIDENTIAL, Catalog.COMMERCIAL, Catalog.ACADEMY, Catalog.RESIDENTIAL]
	for district_id: String in sequence:
		var old_ids: Array[int] = []
		for child: Node in _builder.find_children("*", "", true, false):
			old_ids.append(child.get_instance_id())
		var report: Dictionary
		if _builder.active_district_id.is_empty():
			report = _builder.build_district(district_id)
		else:
			report = _builder.switch_district(district_id)
		for id: int in old_ids:
			_expect(not is_instance_id_valid(id), "Previous district node freed: %d" % id)

		var buildings: Array[Dictionary] = Catalog.get_enterable_buildings(district_id)
		var district_bounds: Rect2 = Catalog.get_district(district_id)["bounds"]
		_expect(_builder.active_district_id == district_id and report.get("district_id") == district_id,
			"Active district matches request: " + district_id)
		_expect(_builder.hero_buildings.size() == buildings.size() and report.get("hero_count") == buildings.size(),
			"Core building total: " + district_id)
		_expect(int(report.get("nav_verts", 0)) > 0 and int(report.get("nav_polys", 0)) > 0,
			"Synchronous navigation bake: " + district_id)

		var fitted: Array[AABB] = []
		for record: Dictionary in buildings:
			var building_id: String = record["building_id"]
			var hero: Node3D = _builder.hero_buildings.get(building_id)
			if not _expect(hero != null, "Core model present: " + building_id):
				continue
			var bounds: AABB = _model_bounds(hero.get_node("Model"))
			var pos: Vector3 = record["pos"]
			var door: Vector3 = record["door_world_pos"]
			var footprint: Rect2 = Rect2(bounds.position.x, bounds.position.z, bounds.size.x, bounds.size.z)
			_expect(district_bounds.encloses(footprint) and bounds.position.x >= -13.5 - EPSILON
				and bounds.end.x <= 13.5 + EPSILON, "Core footprint within bounds: " + building_id)
			_expect(is_zero_approx(bounds.position.y), "Core model sits on grade: " + building_id)
			_expect(bounds.end.z <= door.z - 0.42 + EPSILON, "Full door clearance: " + building_id)
			_expect(_builder.get_door_world_pos(building_id).is_equal_approx(door), "Exact catalog door: " + building_id)
			var pin: Vector3 = _builder.get_building_pin_anchor_world_pos(building_id)
			_expect(pin.is_equal_approx(Vector3(pos.x, bounds.end.y + 0.65, pos.z)), "Pin above roof: " + building_id)
			var collider: CollisionShape3D = _builder.nav_region.get_node(
				"HeroCollider_" + building_id + "/CollisionShape3D"
			)
			var expected_size: Vector3 = bounds.size * Vector3(0.92, 1.0, 0.92)
			if record["building_type"] == "outdoor_plaza":
				expected_size = Vector3(1.5, 3.0, 1.5)
				var gazebo: MeshInstance3D = hero.get_node("Model").find_child("GazeboRoofLower", true, false)
				var gazebo_center: Vector3 = (gazebo.global_transform * gazebo.get_aabb()).get_center()
				_expect(Vector2(collider.global_position.x, collider.global_position.z).is_equal_approx(
					Vector2(gazebo_center.x, gazebo_center.z)), "Plaza obstacle centered beneath the gazebo")
			_expect((collider.shape as BoxShape3D).size.is_equal_approx(expected_size),
				"Single correctly fitted hero obstacle: " + building_id)

			for previous: AABB in fitted:
				var horizontal_gap: float = maxf(bounds.position.x - previous.end.x, previous.position.x - bounds.end.x)
				_expect(not bounds.intersects(previous) and horizontal_gap >= 0.55 - EPSILON,
					"Core models keep the required lateral gap: " + building_id)
			fitted.append(bounds)
		_test_grade(district_id)
		_results[district_id] = {
			"hero": buildings.size(), "nav_verts": report.get("nav_verts"), "nav_polys": report.get("nav_polys"),
		}

	var region_id: int = _builder.nav_region.get_instance_id()
	var summary: Dictionary = _builder.switch_district(Catalog.RESIDENTIAL)
	_expect(_builder.nav_region.get_instance_id() == region_id and summary.get("hero_count") == 5,
		"Switching to the active district reuses its nodes and statistics")


func _test_grade(district_id: String) -> void:
	var floor_shape: CollisionShape3D = _builder.nav_region.get_node("WalkableFloor/CollisionShape3D")
	var floor_size: Vector3 = (floor_shape.shape as BoxShape3D).size
	_expect(is_zero_approx(floor_shape.global_position.y + floor_size.y * 0.5)
		and Vector2(floor_size.x, floor_size.z) == Builder.PLINTH_SIZE, "Continuous collider at grade: " + district_id)
	var ground: Node3D = _builder.get_node("Ground")
	for node_name: String in ["NorthSidewalk", "SouthSidewalk"]:
		var sidewalk: MeshInstance3D = ground.get_node(node_name)
		_expect(is_zero_approx((sidewalk.global_transform * sidewalk.get_aabb()).end.y), "Sidewalk at grade: " + node_name)
	var road: MeshInstance3D = ground.get_node("Road")
	_expect(is_equal_approx((road.global_transform * road.get_aabb()).end.y, -0.032), "Recessed asphalt")
	var plinth: MeshInstance3D = ground.get_node("Plinth")
	var plinth_bounds: AABB = plinth.global_transform * plinth.get_aabb()
	_expect(plinth_bounds.end.y < -0.04 and Vector2(plinth_bounds.size.x, plinth_bounds.size.z) == Builder.PLINTH_SIZE,
		"Plinth dimensions and below-grade top")
	var stripes: Array[Node] = ground.find_children("CrosswalkStripe*", "MeshInstance3D", false, false)
	_expect(stripes.size() == 12, "Two six-stripe crosswalks")
	for stripe: MeshInstance3D in stripes:
		_expect(is_zero_approx((stripe.global_transform * stripe.get_aabb()).end.y), "Crosswalk stripe at grade")


func _test_multimesh_batches() -> void:
	for district_id: String in DISTRICTS:
		var summary: Dictionary = _builder.switch_district(district_id)
		var stats: Dictionary = _builder.get_performance_stats()
		var records: Array[Dictionary] = Catalog.get_backdrop_buildings(district_id)
		var expected_by_path: Dictionary = {}
		for record: Dictionary in records:
			var path: String = record["glb_path"]
			expected_by_path[path] = int(expected_by_path.get(path, 0)) + 1
		var backdrop_root: Node3D = _builder.get_node("BackdropBuildingsRoot")
		var batches: Array[Node] = backdrop_root.get_children()
		_expect(batches.size() == EXPECTED_BATCHES[district_id] and batches.size() < records.size(),
			"Fewer true batches than models: " + district_id)
		var total: int = 0
		for batch: Node in batches:
			if not _expect(batch is MultiMeshInstance3D, "Backdrop child is a MultiMesh instance"):
				continue
			var mesh_batch: MultiMeshInstance3D = batch as MultiMeshInstance3D
			var multimesh: MultiMesh = mesh_batch.multimesh
			var path: String = mesh_batch.get_meta("glb_path")
			_expect(expected_by_path.get(path) == multimesh.instance_count, "Exactly one batch for " + path)
			expected_by_path.erase(path)
			total += multimesh.instance_count
			var material: StandardMaterial3D = mesh_batch.material_override
			_expect(multimesh.mesh != null and multimesh.use_colors
				and multimesh.transform_format == MultiMesh.TRANSFORM_3D, "Colored 3D instancing: " + path)
			_expect(material.vertex_color_use_as_albedo and material.albedo_color == Color.WHITE
				and is_equal_approx(material.roughness, 0.90) and is_zero_approx(material.metallic),
				"Matte tintable backdrop material: " + path)
		_expect(expected_by_path.is_empty() and total == records.size(), "Every backdrop rendered once: " + district_id)
		_expect(stats["backdrop_instance_count"] == total and summary["backdrop_count"] == total
			and stats["backdrop_multimesh_count"] == batches.size() and summary["multimesh_count"] == batches.size(),
			"Backdrop statistics agree with the scene: " + district_id)
		_results[district_id]["backdrop"] = total
		_results[district_id]["multimesh"] = batches.size()


func _test_backdrop_budget() -> void:
	for district_id: String in DISTRICTS:
		_builder.switch_district(district_id)
		var backdrop_root: Node3D = _builder.get_node("BackdropBuildingsRoot")
		var visual_nodes: Array[Node] = [backdrop_root]
		visual_nodes.append_array(backdrop_root.find_children("*", "", true, false))
		for node: Node in visual_nodes:
			_expect(node.get_script() == null and not node is Light3D and not node is Area3D
				and not node is CollisionObject3D and not node is CollisionShape3D,
				"Backdrop subtree holds display nodes only: " + str(node.name))
			if node is MultiMeshInstance3D:
				_expect(node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
					"Backdrop batch does not cast shadows: " + str(node.name))

		var lights: Array[Node] = _builder.find_children("*", "Light3D", true, false)
		_expect(lights.size() == 1 and lights[0] == _builder.district_sun_light
			and _builder.district_sun_light.shadow_enabled, "Single shadow-casting directional light")
		_expect(_builder.find_children("*", "WorldEnvironment", true, false).is_empty(), "Shares the scene environment")

		var expected_colliders: int = 0
		var colliders: Node3D = _builder.nav_region.get_node("BackdropColliders")
		for record: Dictionary in Catalog.get_backdrop_buildings(district_id):
			var backdrop_id: String = record["backdrop_id"]
			var body: StaticBody3D = colliders.get_node_or_null(backdrop_id)
			if record["has_street_collider"]:
				expected_colliders += 1
				if _expect(body != null and body.get_child_count() == 1 and body.collision_layer == 1,
						"Single street backdrop body: " + backdrop_id):
					var shape: CollisionShape3D = body.get_child(0)
					_expect(shape.shape is BoxShape3D, "Street backdrop uses a box: " + backdrop_id)
			else:
				_expect(body == null, "Rear backdrop has no collision: " + backdrop_id)
		var stats: Dictionary = _builder.get_performance_stats()
		_expect(colliders.get_child_count() == expected_colliders and stats["backdrop_collider_count"] == expected_colliders
			and stats["backdrop_light_count"] == 0 and stats["backdrop_area_count"] == 0
			and stats["backdrop_script_count"] == 0 and stats["district_realtime_light_count"] == lights.size(),
			"Backdrop physics and rendering budget: " + district_id)
		var hero_count: int = Catalog.get_enterable_buildings(district_id).size()
		var static_bodies: Array[Node] = _builder.find_children("*", "StaticBody3D", true, false)
		_expect(static_bodies.size() == 5 + hero_count + expected_colliders,
			"Exactly the floor, four bounds, hero and street backdrop colliders")


func _test_navigation() -> void:
	for district_id: String in DISTRICTS:
		_builder.switch_district(district_id)
		var map: RID = _builder.get_world_3d().get_navigation_map()
		var region: RID = _builder.nav_region.get_rid()
		var station: Vector3 = _builder.get_transit_stop_world_pos()
		var synchronized: bool = false
		for frame: int in 60:
			await physics_frame
			await process_frame
			if NavigationServer3D.map_get_iteration_id(map) > 0 and NavigationServer3D.map_get_closest_point_owner(map, station) == region:
				synchronized = true
				break
		if not _expect(synchronized, "District nav region synchronized: " + district_id):
			continue

		var start: Vector3 = NavigationServer3D.map_get_closest_point(map, station)
		_expect(station.distance_to(start) <= 0.45 and is_zero_approx(start.y), "Transit stop at grade on NavMesh")
		for vertex: Vector3 in _builder.nav_region.navigation_mesh.get_vertices():
			_expect(is_zero_approx(vertex.y), "Walkable NavMesh stays on the ground plane")
		var reached: int = 0
		var buildings: Array[Dictionary] = Catalog.get_enterable_buildings(district_id)
		for record: Dictionary in buildings:
			var building_id: String = record["building_id"]
			var door: Vector3 = _builder.get_door_world_pos(building_id)
			if _expect(_can_walk_to(map, start, door), "Reachable from station: " + building_id):
				reached += 1
		for crosswalk_x: float in [-7.5, 3.5]:
			_expect(_can_walk_to(map, start, Vector3(crosswalk_x, 0.0, 2.6)),
				"Reachable south sidewalk via crosswalk at x=%s" % crosswalk_x)
		_results[district_id]["reachable_doors"] = "%d/%d" % [reached, buildings.size()]


func _can_walk_to(map: RID, start: Vector3, goal: Vector3) -> bool:
	var closest: Vector3 = NavigationServer3D.map_get_closest_point(map, goal)
	var path: PackedVector3Array = NavigationServer3D.map_get_path(map, start, closest, true)
	return closest.distance_to(goal) <= 0.45 and path.size() >= 2 and path[-1].distance_to(closest) <= 0.05


func _test_camera_clearance() -> void:
	for district_id: String in DISTRICTS:
		_builder.switch_district(district_id)
		var preset: Dictionary = _builder.get_district_camera_preset(district_id)
		_expect(preset == {"anchor": Vector3(0.0, 0.45, -1.0), "fov": 34.0, "yaw_deg": 0.0,
			"pitch_deg": -44.0, "distance": 27.0, "min_distance": 13.5, "max_distance": 31.0},
			"District camera matches CameraRig framing")
		var anchor: Vector3 = preset["anchor"]
		var yaw: Basis = Basis(Vector3.UP, deg_to_rad(float(preset["yaw_deg"])))
		var pitch: Basis = Basis(Vector3.RIGHT, deg_to_rad(float(preset["pitch_deg"])))
		var eye: Vector3 = anchor + yaw * pitch * Vector3.BACK * float(preset["distance"])
		var fitted_backdrops: Dictionary[String, AABB] = _backdrop_bounds(district_id)
		var obstructed: int = 0
		var buildings: Array[Dictionary] = Catalog.get_enterable_buildings(district_id)
		for record: Dictionary in Catalog.get_backdrop_buildings(district_id):
			var id: String = record["backdrop_id"]
			if not _expect(fitted_backdrops.has(id), "Rendered backdrop fitted AABB: " + id):
				continue
			var bounds: AABB = fitted_backdrops[id]
			var original_pos: Vector3 = record["pos"]
			var frontage: bool = original_pos.z > 2.0 and original_pos.z < 6.5
			var maximum_height: float = 2.45 if frontage else 4.0
			var expected_z: float = original_pos.z + 0.55 if frontage else original_pos.z
			_expect(bounds.size.y <= maximum_height + EPSILON and is_zero_approx(bounds.position.y)
				and is_equal_approx(bounds.get_center().z, expected_z),
				"Backdrop ground, height limit and placement: " + id)
			if frontage:
				_expect(bounds.position.z >= 3.6 - EPSILON, "Frontage clears the south sidewalk: " + id)
			for hero: Dictionary in buildings:
				var building_id: String = hero["building_id"]
				var target: Vector3 = _builder.get_door_world_pos(building_id) + Vector3.UP * 0.5
				if not _expect(not _segment_hits_aabb(eye, target, bounds), id + " leaves the view of " + building_id + " clear"):
					obstructed += 1
		_results[district_id]["occlusions"] = obstructed


func _backdrop_bounds(district_id: String) -> Dictionary[String, AABB]:
	var output: Dictionary[String, AABB] = {}
	var records: Array[Dictionary] = Catalog.get_backdrop_buildings(district_id)
	for batch: MultiMeshInstance3D in _builder.get_node("BackdropBuildingsRoot").get_children():
		var index: int = 0
		var placements: Array[Transform3D] = batch.get_meta("instance_transforms")
		for record: Dictionary in records:
			if record["glb_path"] != batch.get_meta("glb_path"):
				continue
			var multimesh: MultiMesh = batch.multimesh
			# The dummy renderer does not retain per-instance transforms.
			var placement: Transform3D
			if DisplayServer.get_name() == "headless":
				placement = placements[index]
			else:
				placement = multimesh.get_instance_transform(index)
			output[record["backdrop_id"]] = batch.global_transform * placement * multimesh.mesh.get_aabb()
			index += 1
	return output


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


func _test_building_feedback() -> void:
	for district_id: String in DISTRICTS:
		_builder.switch_district(district_id)
		var records: Array[Dictionary] = Catalog.get_enterable_buildings(district_id)
		for record: Dictionary in records:
			var building_id: String = record["building_id"]
			var pos: Vector3 = record["pos"]
			var area: Area3D = _builder.hero_pick_areas[building_id]
			_expect(area.collision_layer == Builder.BUILDING_PICK_LAYER and area.collision_mask == 0
				and not area.monitoring and area.monitorable and area.input_ray_pickable
				and area.get_meta("building_id") == building_id, "Dedicated hero pick area: " + building_id)
			var hero: Node3D = _builder.hero_buildings[building_id]
			var nameplate: MeshInstance3D = hero.get_node("AccentNameplate")
			_expect((nameplate.material_override as StandardMaterial3D).albedo_color == record["accent_color"],
				"Catalog accent on the nameplate: " + building_id)
			_expect(_builder.pick_building_from_ray(pos + Vector3.UP * 12.0, Vector3.DOWN) == building_id,
				"Core building picked by downward ray: " + building_id)
			_expect(_builder.pick_building_from_ray(pos + Vector3.UP * 12.0, Vector3.UP).is_empty(),
				"Ray aimed away from the building misses: " + building_id)
		for backdrop: Dictionary in Catalog.get_backdrop_buildings(district_id):
			var pos: Vector3 = backdrop["pos"]
			_expect(_builder.pick_building_from_ray(pos + Vector3.UP * 12.0, Vector3.DOWN).is_empty(),
				"Backdrop remains unpickable: " + str(backdrop["backdrop_id"]))

		var first: String = records[0]["building_id"]
		var second: String = records[1]["building_id"]
		var first_hero: Node3D = _builder.hero_buildings[first]
		var second_hero: Node3D = _builder.hero_buildings[second]
		var first_hover: MeshInstance3D = first_hero.get_node("DoorHover")
		var second_hover: MeshInstance3D = second_hero.get_node("DoorHover")
		_builder.set_building_hovered(first, true)
		_expect(first_hover.visible and not second_hover.visible, "Hover reveals only the selected door")
		_builder.set_building_hovered(second, true)
		_builder.set_building_hovered(first, false)
		_expect(not first_hover.visible and second_hover.visible, "Hover change clears the previous door")
		_builder.set_building_hovered(second, false)
		_expect(not second_hover.visible, "Cleared hover hides its marker")

		_builder.update_time_of_day(22.5)
		var window: MeshInstance3D = first_hero.get_node("WindowLight")
		_builder.set_building_window_lit(first, true)
		_expect(window.visible, "Occupied building has a warm night marker")
		_builder.set_building_window_lit(first, false)
		_expect(not window.visible, "Unoccupied building has a dark marker")
		_builder.set_district_active(false)
		_expect(not _builder.nav_region.enabled and not _builder.visible and not _builder.district_sun_light.visible,
			"Deactivation hides district and sun and disables navigation")
		_expect(_builder.pick_building_from_ray(first_hero.global_position + Vector3.UP * 12.0, Vector3.DOWN).is_empty(),
			"Inactive district cannot be picked")
		for area: Area3D in _builder.hero_pick_areas.values():
			_expect(not area.monitorable and not area.input_ray_pickable, "Inactive pick area is disabled")
		var floor_body: StaticBody3D = _builder.nav_region.get_node("WalkableFloor")
		_expect(floor_body.collision_layer == 0, "Inactive district leaves room physics clear")
		_builder.set_district_active(true)
		_expect(_builder.nav_region.enabled and _builder.visible and _builder.district_sun_light.visible,
			"Reactivation restores visuals and navigation")
		for area: Area3D in _builder.hero_pick_areas.values():
			_expect(area.monitorable and area.input_ray_pickable, "Reactivated pick area")
		_expect(floor_body.collision_layer == 1, "Reactivated district restores walking collisions")


func _test_day_night() -> void:
	_builder.switch_district(Catalog.RESIDENTIAL)
	var fixtures: Array[Node] = _builder.find_children("LampGlobe*", "MeshInstance3D", true, false)
	var lamp: MeshInstance3D = fixtures[0]
	var shared: StandardMaterial3D = lamp.material_override
	for fixture: MeshInstance3D in fixtures:
		_expect(fixture.material_override == shared, "All street globes share one emissive material")
	var sun: DirectionalLight3D = _builder.district_sun_light
	var building_id: String = Catalog.get_enterable_buildings(Catalog.RESIDENTIAL)[0]["building_id"]
	var hero: Node3D = _builder.hero_buildings[building_id]
	var window: MeshInstance3D = hero.get_node("WindowLight")
	_builder.update_time_of_day(12.0)
	_builder.set_building_window_lit(building_id, true)
	var noon_energy: float = sun.light_energy
	var noon_color: Color = sun.light_color
	var noon_rotation: Vector3 = sun.rotation_degrees
	_expect(is_equal_approx(shared.emission_energy_multiplier, 0.15) and not window.visible,
		"Street and resident emissions dim at noon")

	_builder.update_time_of_day(18.0)
	var dusk_color: Color = sun.light_color
	_expect(dusk_color.r > dusk_color.b and shared.emission_energy_multiplier > 0.15
		and shared.emission_energy_multiplier < 2.8, "Golden dusk with interpolated lamp intensity")

	_builder.update_time_of_day(22.5)
	_expect(is_equal_approx(shared.emission_energy_multiplier, 2.8) and window.visible,
		"Street and resident emissions brighten at night")
	_expect(noon_energy > sun.light_energy * 2.0 and noon_color.r > noon_color.b
		and sun.light_color.b > sun.light_color.r and not noon_rotation.is_equal_approx(sun.rotation_degrees),
		"Directional light changes energy, color and direction between day and night")


func _test_cleanup() -> void:
	var builder_id: int = _builder.get_instance_id()
	var descendants: Array[int] = []
	for child: Node in _builder.find_children("*", "", true, false):
		descendants.append(child.get_instance_id())
	root.remove_child(_builder)
	_builder.free()
	_builder = null
	await process_frame
	_expect(not is_instance_id_valid(builder_id), "Builder explicitly freed")
	for id: int in descendants:
		_expect(not is_instance_id_valid(id), "Final district node freed: %d" % id)

	var detached: Builder = Builder.new()
	detached.set_district_active(false)
	var report: Dictionary = detached.build_district(Catalog.ACADEMY)
	_expect(int(report.get("nav_polys", 0)) > 0 and not detached.nav_region.enabled,
		"Detached district bakes synchronously and stays inactive")
	root.add_child(detached)
	root.remove_child(detached)
	detached.free()
	_expect(get_node_count() == _baseline_nodes, "SceneTree restored to its initial node count")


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
