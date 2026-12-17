class_name DistrictBuilder
extends Node3D

const Life = preload("res://scripts/world/StreetLife.gd")
var street_life: Life

const Lighting = preload("res://scripts/world/TownLighting.gd")
const STREET_SCENES = {
	"district_residential": preload("res://assets/library/streets/residential.glb"),
	"district_commercial": preload("res://assets/library/streets/commercial.glb"),
	"district_academy": preload("res://assets/library/streets/academy.glb"),
}
const IMPROVEMENTS = {
	"flowers": ["district_residential", preload("res://assets/library/streets/flowers.glb")],
	"lanterns": ["district_commercial", preload("res://assets/library/streets/lanterns.glb")],
	"fair": ["district_academy", preload("res://assets/library/streets/fair.glb")],
}
var view_environment: Environment
var lighting := Lighting.new()
var _glass: Dictionary = {}
var _backdrop_materials: Array[StandardMaterial3D] = []
var _spill: ShaderMaterial
var _projects: Dictionary = {}
var _built: Array[String] = []

const Catalog = preload("res://scripts/world/WorldCatalog.gd")
const Materials = preload("res://scripts/ToonMaterialHelper.gd")

const BUILDING_PICK_LAYER: int = 8
const PLINTH_SIZE: Vector2 = Vector2(28.0, 22.0)
const CONTINUOUS_DISTRICT_ORDER: PackedStringArray = [
	"district_residential",
	"district_commercial",
	"district_academy",
]
const CONTINUOUS_DISTRICT_OFFSETS: Dictionary = {
	"district_residential": -30.0,
	"district_commercial": 0.0,
	"district_academy": 30.0,
}
const CONTINUOUS_WORLD_BOUNDS: Rect2 = Rect2(-44.0, -11.0, 88.0, 22.0)

const _WORLD_LAYER: int = 1
const _TRANSIT_STOP: Vector3 = Vector3(-12.6, 0.0, -1.3)
const _DOOR_CLEARANCE: float = 0.42
const _HERO_GAP: float = 0.55
const _SOUTH_WALK_END: float = 3.6
const _SINGLE_SUN_SHADOW_DISTANCE: float = 48.0
const _CONTINUOUS_SUN_SHADOW_DISTANCE: float = 115.0

var is_continuous_world: bool = false
var active_district_id: String = ""
var nav_region: NavigationRegion3D = null
var district_sun_light: DirectionalLight3D = null
var hero_buildings: Dictionary = {}
var hero_pick_areas: Dictionary = {}
var hero_door_positions: Dictionary = {}
var hero_pin_anchors: Dictionary = {}

var _district_active: bool = true
var _hour: float = 12.0
var _darkness: float = 0.0
var _street_lamp_material: StandardMaterial3D
var _window_light_material: StandardMaterial3D
var _hovered_building: MeshInstance3D
var _lit_buildings: Dictionary[String, bool] = {}
var _weather_id: String = "sunny"
var _rain_particles: GPUParticles3D = null
var _sakura_particles: GPUParticles3D = null
var _road_asphalt_mat: StandardMaterial3D = null
var _sidewalk_mats: Array[StandardMaterial3D] = []
var _event_highlighted_building_id: String = ""
var _event_badge_meshes: Dictionary = {}


func _enter_tree() -> void:
	set_notify_transform(true)
	_sync_world_positions()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		_sync_world_positions()


func build_district(district_id: String) -> Dictionary:
	var district: Dictionary = Catalog.get_district(district_id)
	if district.is_empty():
		return {}

	_clear_district()
	is_continuous_world = false
	active_district_id = district_id
	var bounds: Rect2 = district["bounds"]
	var heroes: Array[Dictionary] = Catalog.get_enterable_buildings(district_id)
	_create_navigation_region()
	_build_ground(district_id)
	_build_street_furniture(district_id)
	_window_light_material = _emissive_material(Color("#ffd59d"))
	var hero_root: Node3D = _add_group(self, "HeroBuildings")
	for record: Dictionary in heroes:
		_build_hero(hero_root, record, heroes, bounds)
	_build_backdrops(Catalog.get_backdrop_buildings(district_id))
	_build_sun(_SINGLE_SUN_SHADOW_DISTANCE)
	_build_weather_effects(PLINTH_SIZE.x)
	_bake_navigation()
	_sync_world_positions()
	update_time_of_day(_hour)
	set_district_active(_district_active)
	return _build_summary()


func build_continuous_world() -> Dictionary:
	_clear_district()
	is_continuous_world = true
	active_district_id = Catalog.RESIDENTIAL
	# Match project.godot's 0.05m shared navigation map grid and evenly divide
	# agent_radius (0.35), agent_height (1.10) and agent_max_climb (0.15) for 0 warnings.
	_create_navigation_region(0.05, 0.05)
	_build_continuous_ground()
	_build_continuous_street_furniture()
	street_life = Life.new()
	street_life.name = "StreetLife"
	add_child(street_life)
	street_life.build(_street_lamp_material, _spill)
	_window_light_material = _emissive_material(Color("#ffd59d"))

	var hero_root: Node3D = _add_group(self, "HeroBuildings")
	var all_backdrops: Array[Dictionary] = []
	for district_id: String in CONTINUOUS_DISTRICT_ORDER:
		var offset_x: float = get_district_offset_x(district_id)
		var district_info: Dictionary = Catalog.get_district(district_id)
		var base_bounds: Rect2 = district_info["bounds"]
		var segment_bounds: Rect2 = Rect2(
			base_bounds.position + Vector2(offset_x, 0.0),
			base_bounds.size
		)
		var shifted_heroes: Array[Dictionary] = _offset_building_records(
			Catalog.get_enterable_buildings(district_id), offset_x
		)
		for record: Dictionary in shifted_heroes:
			_build_hero(hero_root, record, shifted_heroes, segment_bounds)
		var shifted_backdrops: Array[Dictionary] = _offset_backdrop_records(
			Catalog.get_backdrop_buildings(district_id), offset_x
		)
		all_backdrops.append_array(shifted_backdrops)

	_build_backdrops(all_backdrops)
	_build_sun(_CONTINUOUS_SUN_SHADOW_DISTANCE)
	_build_weather_effects(CONTINUOUS_WORLD_BOUNDS.size.x)
	_bake_navigation()
	_sync_world_positions()
	update_time_of_day(_hour)
	set_district_active(_district_active)
	return _build_summary()


func switch_district(district_id: String) -> Dictionary:
	if not is_continuous_world and district_id == active_district_id and nav_region != null:
		return _build_summary()
	return build_district(district_id)


func get_district_offset_x(district_id: String) -> float:
	if not is_continuous_world:
		return 0.0
	return float(CONTINUOUS_DISTRICT_OFFSETS.get(district_id, 0.0))


func get_district_at_world_x(world_x: float) -> String:
	if not is_continuous_world:
		return active_district_id
	if world_x < -15.0:
		return Catalog.RESIDENTIAL
	if world_x > 15.0:
		return Catalog.ACADEMY
	return Catalog.COMMERCIAL


func get_continuous_camera_bounds() -> Dictionary:
	return {
		"min": Vector3(-34.0, 0.45, -4.5),
		"max": Vector3(34.0, 0.45, 5.0),
	}


func get_building_focus_anchor(building_id: String) -> Vector3:
	if not hero_door_positions.has(building_id):
		return Vector3.ZERO
	var door: Vector3 = hero_door_positions[building_id]
	return Vector3(door.x, 1.5, door.z - 1.2)


func set_district_active(active: bool) -> void:
	_district_active = active
	visible = active
	if nav_region != null:
		nav_region.enabled = active
		for body: StaticBody3D in nav_region.find_children("*", "StaticBody3D", true, false):
			body.collision_layer = _WORLD_LAYER if active else 0
	if district_sun_light != null:
		district_sun_light.visible = active
	for area: Area3D in hero_pick_areas.values():
		area.input_ray_pickable = active
		area.monitorable = active
	_sync_weather_particles()


func set_weather(weather_id: String) -> void:
	var normalized: String = weather_id.strip_edges().to_lower()
	if normalized != "sunny" and normalized != "cloudy" and normalized != "rainy" and normalized != "sakura":
		normalized = "sunny"
	_weather_id = normalized
	_sync_weather_particles()
	_apply_weather_surface_materials()
	update_time_of_day(_hour)


func get_weather() -> String:
	return _weather_id


func set_event_highlight_building(
	building_id: String,
	active: bool,
	accent_color: Color = Color("#FF9E5E")
) -> void:
	if not active:
		if building_id.is_empty() or building_id == _event_highlighted_building_id:
			_set_event_banner_visible(_event_highlighted_building_id, false, accent_color)
			_event_highlighted_building_id = ""
		elif _event_badge_meshes.has(building_id):
			_set_event_banner_visible(building_id, false, accent_color)
		return

	if not _event_highlighted_building_id.is_empty() and _event_highlighted_building_id != building_id:
		_set_event_banner_visible(_event_highlighted_building_id, false, accent_color)

	if not _event_badge_meshes.has(building_id):
		_event_highlighted_building_id = ""
		return

	_event_highlighted_building_id = building_id
	_set_event_banner_visible(building_id, true, accent_color)


func get_event_highlighted_building_id() -> String:
	return _event_highlighted_building_id


func get_district_camera_preset(district_id: String = "") -> Dictionary:
	var anchor_x: float = 0.0
	if is_continuous_world:
		var target_did: String = district_id if not district_id.is_empty() else active_district_id
		anchor_x = get_district_offset_x(target_did)
	return {
		"anchor": Vector3(anchor_x, 0.45, -1.0),
		"fov": 34.0,
		"yaw_deg": 0.0,
		"pitch_deg": -44.0,
		"distance": 27.0,
		"min_distance": 13.5,
		"max_distance": 31.0,
	}


func update_time_of_day(hour_float: float) -> void:
	if not is_finite(hour_float):
		return
	_hour = fposmod(hour_float, 24.0)
	lighting.sample(_hour, _weather_id, view_environment)
	_darkness = lighting.night
	if district_sun_light != null:
		district_sun_light.rotation_degrees = lighting.angle
		district_sun_light.light_color = lighting.key_color
		district_sun_light.light_energy = lighting.key_power
		district_sun_light.shadow_opacity = 0.87 - lighting.cloud * 0.47
		district_sun_light.shadow_blur = 1.8 + lighting.cloud * 1.6
	if _spill != null:
		_spill.set_shader_parameter("strength", lighting.lamps)
		_spill.set_shader_parameter("wet", lighting.wet)
	for bid: String in _glass:
		_update_glass(bid)
	for mat: StandardMaterial3D in _backdrop_materials:
		mat.emission_energy_multiplier = 0.56 * lighting.lamps
	if _street_lamp_material != null:
		var base_lamp: float = lerpf(0.15, 2.8, _darkness)
		_street_lamp_material.emission_energy_multiplier = maxf(base_lamp, 1.45) if _weather_id == "rainy" else base_lamp
	if _window_light_material != null:
		var base_window: float = 2.2 * _darkness
		_window_light_material.emission_energy_multiplier = maxf(base_window, 1.35) if _weather_id == "rainy" else base_window
		var show_lit_window: bool = _darkness > 0.0 or _weather_id == "rainy"
		for building_id: String in _lit_buildings:
			var hero: Node3D = hero_buildings[building_id]
			hero.get_node("WindowLight").visible = show_lit_window
	_apply_weather_surface_materials()
	_sync_weather_particles()


func set_building_hovered(building_id: String, hovered: bool) -> void:
	var hero: Node3D = hero_buildings.get(building_id)
	if hero == null:
		return
	var indicator: MeshInstance3D = hero.get_node("DoorHover")
	if hovered:
		if _hovered_building != null:
			_hovered_building.hide()
		_hovered_building = indicator
		indicator.show()
	elif _hovered_building == indicator:
		indicator.hide()
		_hovered_building = null


func set_building_window_lit(building_id: String, lit: bool) -> void:
	var hero: Node3D = hero_buildings.get(building_id)
	if hero == null:
		return
	if lit:
		_lit_buildings[building_id] = true
	else:
		_lit_buildings.erase(building_id)
	_update_glass(building_id)
	hero.get_node("WindowLight").visible = lit and (_darkness > 0.0 or _weather_id == "rainy")


func pick_building_from_ray(ray_origin: Vector3, ray_dir: Vector3) -> String:
	if not _district_active or ray_dir.is_zero_approx():
		return ""
	var district_inverse: Transform3D = _district_transform().affine_inverse()
	var local_origin: Vector3 = district_inverse * ray_origin
	var local_dir: Vector3 = district_inverse.basis * ray_dir
	var nearest_id: String = ""
	var nearest_distance: float = INF
	for building_id: String in hero_pick_areas:
		var area: Area3D = hero_pick_areas[building_id]
		if not area.input_ray_pickable:
			continue
		var hero: Node3D = hero_buildings[building_id]
		var collider: CollisionShape3D = area.get_child(0)
		var pick_transform: Transform3D = hero.transform * area.transform * collider.transform
		var inverse: Transform3D = pick_transform.affine_inverse()
		var origin: Vector3 = inverse * local_origin
		var direction: Vector3 = inverse.basis * local_dir
		var size: Vector3 = (collider.shape as BoxShape3D).size
		var box: AABB = AABB(-size * 0.5, size)
		var hit: Variant = origin if box.has_point(origin) else box.intersects_ray(origin, direction)
		if hit is Vector3:
			# A shared ray parameter keeps distances comparable in each pick box's space.
			var distance: float = ((hit as Vector3) - origin).dot(direction) / direction.length_squared()
			if distance >= 0.0 and distance < nearest_distance:
				nearest_id = building_id
				nearest_distance = distance
	return nearest_id


func get_door_world_pos(building_id: String) -> Vector3:
	return hero_door_positions.get(building_id, Vector3.ZERO)


func get_building_pin_anchor_world_pos(building_id: String) -> Vector3:
	return hero_pin_anchors.get(building_id, Vector3.ZERO)


func get_transit_stop_world_pos(district_id: String = "") -> Vector3:
	var offset_x: float = 0.0
	if is_continuous_world:
		var target_did: String = district_id if not district_id.is_empty() else active_district_id
		offset_x = get_district_offset_x(target_did)
	return _district_transform() * (_TRANSIT_STOP + Vector3(offset_x, 0.0, 0.0))


func get_performance_stats() -> Dictionary:
	var stats: Dictionary = {
		"district_id": active_district_id,
		"is_continuous_world": is_continuous_world,
		"hero_building_count": hero_buildings.size(),
		"backdrop_instance_count": 0,
		"backdrop_multimesh_count": 0,
		"backdrop_collider_count": 0,
		"backdrop_light_count": 0,
		"backdrop_area_count": 0,
		"backdrop_script_count": 0,
		"district_realtime_light_count": int(district_sun_light != null),
	}
	var backdrop_root: Node3D = get_node_or_null("BackdropBuildingsRoot")
	if backdrop_root != null:
		var nodes: Array[Node] = [backdrop_root]
		while not nodes.is_empty():
			var node: Node = nodes.pop_back()
			stats["backdrop_script_count"] += int(node.get_script() != null)
			stats["backdrop_light_count"] += int(node is Light3D)
			stats["backdrop_area_count"] += int(node is Area3D)
			if node is MultiMeshInstance3D:
				stats["backdrop_multimesh_count"] += 1
				stats["backdrop_instance_count"] += node.multimesh.instance_count
			nodes.append_array(node.get_children())
	if nav_region != null:
		stats["backdrop_collider_count"] = nav_region.get_node("BackdropColliders").get_child_count()
	return stats


func _build_summary() -> Dictionary:
	var stats: Dictionary = get_performance_stats()
	stats["is_continuous_world"] = is_continuous_world
	stats["hero_count"] = stats["hero_building_count"]
	stats["backdrop_count"] = stats["backdrop_instance_count"]
	stats["multimesh_count"] = stats["backdrop_multimesh_count"]
	stats["nav_verts"] = nav_region.navigation_mesh.get_vertices().size()
	stats["nav_polys"] = nav_region.navigation_mesh.get_polygon_count()
	return stats


func _clear_district() -> void:
	is_continuous_world = false
	_hovered_building = null
	hero_buildings.clear()
	hero_pick_areas.clear()
	hero_door_positions.clear()
	hero_pin_anchors.clear()
	_glass.clear()
	_backdrop_materials.clear()
	_projects.clear()
	_spill = null
	street_life = null
	_lit_buildings.clear()
	nav_region = null
	district_sun_light = null
	_street_lamp_material = null
	_window_light_material = null
	_rain_particles = null
	_sakura_particles = null
	_road_asphalt_mat = null
	_sidewalk_mats.clear()
	_event_badge_meshes.clear()
	_event_highlighted_building_id = ""
	for child: Node in get_children():
		remove_child(child)
		child.free()


func _district_transform() -> Transform3D:
	return global_transform if is_inside_tree() else transform


func _sync_world_positions() -> void:
	var world_from_district: Transform3D = _district_transform()
	for building_id: String in hero_buildings:
		var hero: Node3D = hero_buildings[building_id]
		var door: Vector3 = hero.get_meta("door_position")
		var pin: Vector3 = hero.get_meta("pin_position")
		hero_door_positions[building_id] = world_from_district * door
		hero_pin_anchors[building_id] = world_from_district * pin


func _build_hero(parent: Node3D, record: Dictionary, neighbors: Array[Dictionary], bounds: Rect2) -> void:
	var building_id: String = record["building_id"]
	var pos: Vector3 = record["pos"]
	var door: Vector3 = record["door_world_pos"]
	var yaw: float = deg_to_rad(float(record["rot_y"]))
	var scene: PackedScene = load(record["glb_path"])
	var model: Node3D = scene.instantiate()
	var is_plaza: bool = record["building_type"] == "outdoor_plaza"
	if is_plaza:
		_level_plaza_paving(model)
	var mesh_transforms: Dictionary[MeshInstance3D, Transform3D] = {}
	_collect_mesh_transforms(model, Transform3D.IDENTITY, mesh_transforms)
	var raw: AABB
	var first_mesh: bool = true
	var gazebo_center: Vector3 = Vector3.ZERO
	for mesh: MeshInstance3D in mesh_transforms:
		var mesh_bounds: AABB = mesh_transforms[mesh] * mesh.get_aabb()
		raw = mesh_bounds if first_mesh else raw.merge(mesh_bounds)
		first_mesh = false
		if is_plaza and mesh.name == "GazeboRoofLower":
			gazebo_center = mesh_bounds.get_center()

	var fit: float = _compute_hero_fit_scale(record, raw.size, neighbors, bounds)
	var fitted_size: Vector3 = raw.size * fit
	var raw_ground_center: Vector3 = Vector3(raw.get_center().x, raw.position.y, raw.get_center().z)
	model.transform = Transform3D(Basis.from_scale(Vector3.ONE * fit), -raw_ground_center * fit) * model.transform
	model.name = "Model"
	Materials.apply_stylized_pbr_recursive(model, false, true)
	for part: MeshInstance3D in mesh_transforms:
		_bind_facade(part, building_id)
	if not is_plaza:
		Lighting.pool(self, _spill, door + Vector3(0, 0.022, -0.45), Vector2(3.55, 3.4))

	var hero: Node3D = _add_group(parent, building_id)
	hero.position = pos
	hero.rotation.y = yaw
	hero.add_child(model)
	hero.set_meta("door_position", door)
	hero.set_meta("pin_position", pos + Vector3.UP * (fitted_size.y + 0.65))

	var pick_area: Area3D = Area3D.new()
	pick_area.name = "BuildingPickArea"
	pick_area.collision_layer = BUILDING_PICK_LAYER
	pick_area.collision_mask = 0
	pick_area.monitoring = false
	pick_area.monitorable = _district_active
	pick_area.input_ray_pickable = _district_active
	pick_area.set_meta("building_id", building_id)
	hero.add_child(pick_area)
	var center_height: Vector3 = Vector3.UP * fitted_size.y * 0.5
	_add_box_shape(pick_area, center_height, fitted_size)

	var collider_size: Vector3 = fitted_size * Vector3(0.92, 1.0, 0.92)
	var collider_offset: Vector3 = Vector3.ZERO
	if is_plaza:
		collider_size = Vector3(1.5, 3.0, 1.5)
		collider_offset = (gazebo_center - raw_ground_center) * fit
	collider_offset.y = collider_size.y * 0.5
	_add_static_box(nav_region, "HeroCollider_" + building_id,
		hero.transform * collider_offset, collider_size, yaw)
	_build_door_details(hero, door, fitted_size, record["accent_color"])
	hero_buildings[building_id] = hero
	hero_pick_areas[building_id] = pick_area


func _compute_hero_fit_scale(record: Dictionary, raw_size: Vector3, neighbors: Array[Dictionary], bounds: Rect2) -> float:
	var pos: Vector3 = record["pos"]
	var door: Vector3 = record["door_world_pos"]
	var base_scale: Vector3 = record["scale"]
	var yaw: float = deg_to_rad(float(record["rot_y"]))
	var rotation_transform: Transform3D = Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO)
	var rotated_size: Vector3 = (rotation_transform * AABB(-raw_size * 0.5, raw_size)).size
	var min_dx: float = INF
	for neighbor: Dictionary in neighbors:
		if neighbor["building_id"] != record["building_id"]:
			var other_pos: Vector3 = neighbor["pos"]
			min_dx = minf(min_dx, absf(other_pos.x - pos.x))
	var edge_width: float = 2.0 * minf(pos.x - bounds.position.x - 0.5, bounds.end.x - 0.5 - pos.x)
	var max_scale_x: float = minf(edge_width, min_dx - _HERO_GAP) / rotated_size.x
	var max_depth: float = 2.0 * minf(door.z - pos.z - _DOOR_CLEARANCE, pos.z - bounds.position.y)
	var max_scale_z: float = max_depth / rotated_size.z
	return minf(base_scale.x, minf(max_scale_x, max_scale_z))


func _build_door_details(hero: Node3D, door: Vector3, fitted_size: Vector3, accent: Color) -> void:
	var sign_base: Vector3 = Vector3(0.58, 0.0, fitted_size.z * 0.5 + 0.08)
	_visual_box(hero, "NameplatePost", sign_base + Vector3.UP * 0.38,
		Vector3(0.075, 0.76, 0.075), _material(accent.darkened(0.25)))
	_visual_box(hero, "AccentNameplate", sign_base + Vector3.UP * 0.77,
		Vector3(0.62, 0.23, 0.055), _material(accent))
	var light: MeshInstance3D = _visual_box(hero, "WindowLight", sign_base + Vector3(0.0, 0.80, 0.03),
		Vector3(0.42, 0.075, 0.018), _window_light_material)
	light.hide()

	var hover_material: StandardMaterial3D = _material(Color(0.37, 0.75, 1.0, 0.7))
	hover_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hover_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ring: TorusMesh = TorusMesh.new()
	ring.inner_radius = 0.32
	ring.outer_radius = 0.39
	ring.rings = 32
	ring.ring_segments = 8
	var door_local: Vector3 = hero.transform.affine_inverse() * door
	var indicator: MeshInstance3D = _visual_mesh(hero, "DoorHover", door_local + Vector3.UP * 0.037, ring, hover_material)
	indicator.hide()

	var banner_mat: StandardMaterial3D = _emissive_material(Color("#FF9E5E"))
	banner_mat.emission_energy_multiplier = 2.1
	banner_mat.roughness = 0.45
	var banner_width: float = clampf(fitted_size.x * 0.62, 1.15, 2.25)
	var banner_y: float = clampf(fitted_size.y * 0.56, 1.35, 2.35)
	var banner_pos: Vector3 = Vector3(0.0, banner_y, fitted_size.z * 0.5 + 0.12)
	var banner: MeshInstance3D = _visual_box(hero, "EventBanner", banner_pos,
		Vector3(banner_width, 0.16, 0.075), banner_mat)
	var bead_mesh: SphereMesh = _sphere(0.055, 0.11)
	for i: int in range(5):
		var frac: float = (float(i) / 4.0) - 0.5
		_visual_mesh(banner, "EventBead_%d" % i, Vector3(frac * (banner_width - 0.22), -0.11, 0.015), bead_mesh, banner_mat)
	banner.hide()
	_event_badge_meshes[String(hero.name)] = banner


func _level_plaza_paving(model: Node3D) -> void:
	# The imported park has a raised base and cobbles. Keep the walkable outer
	# plaza at grade and lower the attached landscape pieces with the base.
	for part: Node in model.get_children():
		if not part is MeshInstance3D:
			continue
		var mesh_part: MeshInstance3D = part as MeshInstance3D
		var bounds: AABB = mesh_part.transform * mesh_part.get_aabb()
		if part.name == "ParkBase" or part.name == "CobblePlaza":
			var thickness: float = 0.003 if part.name == "ParkBase" else 0.005
			var vertical_scale: float = thickness / bounds.size.y
			var stretch: Basis = Basis.from_scale(Vector3(1.0, vertical_scale, 1.0))
			mesh_part.transform = Transform3D(stretch, Vector3.DOWN * bounds.position.y * vertical_scale) * mesh_part.transform
		else:
			mesh_part.position.y -= clampf(bounds.position.y, 0.0, 0.16)


func _collect_mesh_transforms(node: Node, parent_transform: Transform3D,
		meshes: Dictionary[MeshInstance3D, Transform3D]) -> void:
	var relative: Transform3D = parent_transform
	if node is Node3D:
		relative = parent_transform * node.transform
	if node is MeshInstance3D and node.mesh != null:
		meshes[node as MeshInstance3D] = relative
	for child: Node in node.get_children():
		_collect_mesh_transforms(child, relative, meshes)


func _build_backdrops(records: Array[Dictionary]) -> void:
	var root: Node3D = _add_group(self, "BackdropBuildingsRoot")
	var colliders: Node3D = _add_group(nav_region, "BackdropColliders")
	# The lower left tile of the shared CityBits UV palette is window glass.
	# A single mask allows all instanced windows to glow without more passes.
	var mask := Image.create_empty(128, 128, false, Image.FORMAT_RGBA8)
	mask.fill(Color.BLACK)
	mask.fill_rect(Rect2i(3, 97, 26, 30), Color.WHITE)
	mask.generate_mipmaps()
	var windows := ImageTexture.create_from_image(mask)
	var groups: Dictionary[String, Array] = {}
	for record: Dictionary in records:
		var path: String = record["glb_path"]
		if not groups.has(path):
			groups[path] = []
		groups[path].append(record)

	for path: String in groups:
		var scene: PackedScene = load(path)
		var temporary: Node3D = scene.instantiate()
		var mesh_transforms: Dictionary[MeshInstance3D, Transform3D] = {}
		_collect_mesh_transforms(temporary, Transform3D.IDENTITY, mesh_transforms)
		var source: MeshInstance3D = mesh_transforms.keys()[0]
		var mesh: Mesh = source.mesh
		var source_material: StandardMaterial3D = source.get_active_material(0) as StandardMaterial3D
		var relative: Transform3D = mesh_transforms[source]
		var raw: AABB = relative * mesh.get_aabb()
		mesh_transforms.clear()
		temporary.free()

		var material: StandardMaterial3D = source_material.duplicate()
		material.emission_enabled = true
		material.emission = Color("#ffbb6e")
		material.emission_texture = windows
		material.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		_backdrop_materials.append(material)
		material.vertex_color_use_as_albedo = true
		material.albedo_color = Color.WHITE
		material.roughness = 0.90
		material.metallic = 0.0

		var group: Array = groups[path]
		var multimesh: MultiMesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.mesh = mesh
		multimesh.instance_count = group.size()

		var placements: Array[Transform3D] = []
		var backdrop_ids: PackedStringArray = PackedStringArray()
		for i: int in group.size():
			var record: Dictionary = group[i]
			var instance: Transform3D = _fit_backdrop(record, raw) * relative
			placements.append(instance)
			backdrop_ids.append(str(record["backdrop_id"]))
			multimesh.set_instance_transform(i, instance)
			multimesh.set_instance_color(i, Color.WHITE.lerp(record["tint_color"], 0.38))
			if record["has_street_collider"]:
				var fitted: AABB = instance * mesh.get_aabb()
				_add_static_box(colliders, record["backdrop_id"], fitted.get_center(),
					fitted.size * Vector3(0.92, 1.0, 0.92))

		var batch: MultiMeshInstance3D = MultiMeshInstance3D.new()
		batch.name = path.get_file().get_basename()
		batch.set_meta("glb_path", path)
		# The headless renderer discards transforms sent to the MultiMesh.
		batch.set_meta("instance_transforms", placements)
		batch.set_meta("backdrop_ids", backdrop_ids)
		batch.multimesh = multimesh
		batch.material_override = material
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(batch)


func _offset_building_records(records: Array[Dictionary], offset_x: float) -> Array[Dictionary]:
	var shifted: Array[Dictionary] = []
	var offset: Vector3 = Vector3(offset_x, 0.0, 0.0)
	for record: Dictionary in records:
		var copy: Dictionary = record.duplicate(true)
		var pos: Vector3 = copy["pos"]
		var door: Vector3 = copy["door_world_pos"]
		copy["pos"] = pos + offset
		copy["door_world_pos"] = door + offset
		shifted.append(copy)
	return shifted


func _offset_backdrop_records(records: Array[Dictionary], offset_x: float) -> Array[Dictionary]:
	var shifted: Array[Dictionary] = []
	var offset: Vector3 = Vector3(offset_x, 0.0, 0.0)
	for record: Dictionary in records:
		var copy: Dictionary = record.duplicate(true)
		var pos: Vector3 = copy["pos"]
		copy["pos"] = pos + offset
		shifted.append(copy)
	return shifted


func _fit_backdrop(record: Dictionary, raw: AABB) -> Transform3D:
	var pos: Vector3 = record["pos"]
	var scale: Vector3 = record["scale"]
	if pos.z > 2.0:
		var height_limit: float = 4.0
		if pos.z < 6.5:
			height_limit = 2.45
			pos.z += 0.55
			# Keep the fitted frontage behind the full width of the south sidewalk.
			scale.z = minf(scale.z, 2.0 * (pos.z - _SOUTH_WALK_END) / raw.size.z)
		scale.y = minf(scale.y, height_limit / maxf(raw.size.y, 0.1))
	var basis: Basis = Basis(Vector3.UP, deg_to_rad(float(record["rot_y"]))) * Basis.from_scale(scale)
	var ground_center: Vector3 = Vector3(raw.get_center().x, raw.position.y, raw.get_center().z)
	return Transform3D(basis, pos - basis * ground_center)


func _get_district_ground_palette(district_id: String) -> Dictionary:
	var palette: Dictionary = {
		"paving": Color("#e2cbb0"),
		"lawn": Color("#8fb96e"),
		"edging": Color("#c5b69f"),
		"asphalt": Color("#6b7781"),
	}
	match district_id:
		Catalog.COMMERCIAL:
			palette["paving"] = Color("#dba994")
			palette["lawn"] = Color("#93bb71")
			palette["edging"] = Color("#ebc0ab")
			palette["asphalt"] = Color("#697786")
		Catalog.ACADEMY:
			palette["paving"] = Color("#e4dacb")
			palette["lawn"] = Color("#87b77c")
			palette["edging"] = Color("#dfaab7")
			palette["asphalt"] = Color("#727887")
	return palette


func _build_ground(district_id: String) -> void:
	var root: Node3D = _add_group(self, "Ground")
	var palette: Dictionary = _get_district_ground_palette(district_id)
	var paving: Color = palette["paving"]
	var lawn: Color = palette["lawn"]
	var edging: Color = palette["edging"]
	var asphalt: Color = palette["asphalt"]

	_visual_box(root, "Plinth", Vector3(0.0, -0.345, 0.0),
		Vector3(PLINTH_SIZE.x, 0.56, PLINTH_SIZE.y), _material(Color("#DDD3C5")))
	_ground_band(root, "NorthLawn", -11.0, -7.97, 0.0, _material(lawn))
	_ground_band(root, "NorthSidewalk", -7.8, -0.9, 0.0, _paving_material(paving, 6.9))
	_road_asphalt_mat = _material(asphalt)
	_road_asphalt_mat.roughness = 0.88
	_road_asphalt_mat.metallic_specular = 0.25
	_ground_band(root, "Road", -0.9, 1.7, -0.032, _road_asphalt_mat)
	_ground_band(root, "SouthSidewalk", 1.7, _SOUTH_WALK_END, 0.0, _paving_material(paving, 1.9))
	_ground_band(root, "SouthLawn", _SOUTH_WALK_END, 11.0, 0.0, _material(lawn))
	_ground_band(root, "NorthCurb", -0.9, -0.81, 0.0, _material(edging))
	_ground_band(root, "SouthCurb", 1.61, 1.7, 0.0, _material(edging))
	_ground_band(root, "LawnEdging", -7.97, -7.80, 0.0, _material(edging))

	var markings: StandardMaterial3D = _material(Color("#f6efe2"))
	var crosswalk_centers: PackedFloat32Array = [-7.5, 3.5]
	for x: float in crosswalk_centers:
		for stripe: int in 6:
			_visual_box(root, "CrosswalkStripe", Vector3(x - 1.0 + stripe * 0.40, -0.008, 0.4),
				Vector3(0.40 if stripe == 0 or stripe == 5 else 0.26, 0.016, 2.38), markings)
	for i: int in 19:
		var x: float = -12.6 + 1.4 * i
		if absf(x - crosswalk_centers[0]) > 1.5 and absf(x - crosswalk_centers[1]) > 1.5:
			_visual_box(root, "LaneDash", Vector3(x, -0.03, 0.4), Vector3(0.70, 0.004, 0.065), markings)

	_add_static_box(nav_region, "WalkableFloor", Vector3(0.0, -0.16, 0.0),
		Vector3(PLINTH_SIZE.x, 0.32, PLINTH_SIZE.y))
	for side: float in [-1.0, 1.0]:
		_add_static_box(nav_region, "BoundaryX", Vector3(side * 13.95, 0.65, 0.0),
			Vector3(0.10, 1.30, PLINTH_SIZE.y))
		_add_static_box(nav_region, "BoundaryZ", Vector3(0.0, 0.65, side * 10.95),
			Vector3(PLINTH_SIZE.x, 1.30, 0.10))


func _build_continuous_ground() -> void:
	var root: Node3D = _add_group(self, "Ground")
	var total_width: float = CONTINUOUS_WORLD_BOUNDS.size.x
	var total_depth: float = CONTINUOUS_WORLD_BOUNDS.size.y
	var half_width: float = total_width * 0.5
	var half_depth: float = total_depth * 0.5

	_visual_box(root, "Plinth", Vector3(0.0, -0.345, 0.0),
		Vector3(total_width, 0.56, total_depth), _material(Color("#DDD3C5")))
	_road_asphalt_mat = _material(Color("#697786"))
	_road_asphalt_mat.roughness = 0.88
	_road_asphalt_mat.metallic_specular = 0.25
	_ground_band(root, "Road", -0.9, 1.7, -0.032, _road_asphalt_mat, 0.0, total_width)

	for district_id: String in CONTINUOUS_DISTRICT_ORDER:
		var offset_x: float = get_district_offset_x(district_id)
		var palette: Dictionary = _get_district_ground_palette(district_id)
		_build_ground_segment(root, district_id, offset_x, PLINTH_SIZE.x, palette)

	var res_palette: Dictionary = _get_district_ground_palette(Catalog.RESIDENTIAL)
	var com_palette: Dictionary = _get_district_ground_palette(Catalog.COMMERCIAL)
	var aca_palette: Dictionary = _get_district_ground_palette(Catalog.ACADEMY)
	_build_ground_segment(root, "connector_west_mid", -15.0, 2.0, _blend_palettes(res_palette, com_palette))
	_build_ground_segment(root, "connector_mid_east", 15.0, 2.0, _blend_palettes(com_palette, aca_palette))

	var markings: StandardMaterial3D = _material(Color("#f6efe2"))
	var crosswalk_centers: PackedFloat32Array = [-37.5, -26.5, -15.0, -7.5, 3.5, 15.0, 22.5, 33.5]
	for x: float in crosswalk_centers:
		for stripe: int in 6:
			_visual_box(root, "CrosswalkStripe", Vector3(x - 1.0 + stripe * 0.40, -0.008, 0.4),
				Vector3(0.40 if stripe == 0 or stripe == 5 else 0.26, 0.016, 2.38), markings)
	for i: int in 62:
		var x: float = -42.6 + 1.4 * i
		var near_crosswalk: bool = false
		for cw_x: float in crosswalk_centers:
			if absf(x - cw_x) <= 1.5:
				near_crosswalk = true
				break
		if not near_crosswalk:
			_visual_box(root, "LaneDash", Vector3(x, -0.03, 0.4), Vector3(0.70, 0.004, 0.065), markings)

	_add_static_box(nav_region, "WalkableFloor", Vector3(0.0, -0.16, 0.0),
		Vector3(total_width, 0.32, total_depth))
	for side: float in [-1.0, 1.0]:
		_add_static_box(nav_region, "BoundaryX", Vector3(side * (half_width - 0.05), 0.65, 0.0),
			Vector3(0.10, 1.30, total_depth))
		_add_static_box(nav_region, "BoundaryZ", Vector3(0.0, 0.65, side * (half_depth - 0.05)),
			Vector3(total_width, 1.30, 0.10))


func _build_ground_segment(root: Node3D, segment_tag: String, center_x: float, width_x: float,
		palette: Dictionary) -> void:
	var paving: Color = palette["paving"]
	var lawn: Color = palette["lawn"]
	var edging: Color = palette["edging"]
	var lawn_mat: StandardMaterial3D = _material(lawn)
	var edging_mat: StandardMaterial3D = _material(edging)
	_ground_band(root, "NorthLawn_" + segment_tag, -11.0, -7.97, 0.0, lawn_mat, center_x, width_x)
	_ground_band(root, "NorthSidewalk_" + segment_tag, -7.8, -0.9, 0.0,
		_paving_material(paving, 6.9, width_x), center_x, width_x)
	_ground_band(root, "SouthSidewalk_" + segment_tag, 1.7, _SOUTH_WALK_END, 0.0,
		_paving_material(paving, 1.9, width_x), center_x, width_x)
	_ground_band(root, "SouthLawn_" + segment_tag, _SOUTH_WALK_END, 11.0, 0.0, lawn_mat, center_x, width_x)
	_ground_band(root, "NorthCurb_" + segment_tag, -0.9, -0.81, 0.0, edging_mat, center_x, width_x)
	_ground_band(root, "SouthCurb_" + segment_tag, 1.61, 1.7, 0.0, edging_mat, center_x, width_x)
	_ground_band(root, "LawnEdging_" + segment_tag, -7.97, -7.80, 0.0, edging_mat, center_x, width_x)


func _blend_palettes(first: Dictionary, second: Dictionary) -> Dictionary:
	var paving_a: Color = first["paving"]
	var paving_b: Color = second["paving"]
	var lawn_a: Color = first["lawn"]
	var lawn_b: Color = second["lawn"]
	var edging_a: Color = first["edging"]
	var edging_b: Color = second["edging"]
	var asphalt_a: Color = first["asphalt"]
	var asphalt_b: Color = second["asphalt"]
	return {
		"paving": paving_a.lerp(paving_b, 0.5),
		"lawn": lawn_a.lerp(lawn_b, 0.5),
		"edging": edging_a.lerp(edging_b, 0.5),
		"asphalt": asphalt_a.lerp(asphalt_b, 0.5),
	}


func _ground_band(parent: Node3D, band_name: String, start_z: float, end_z: float, top_y: float,
		material: StandardMaterial3D, center_x: float = 0.0, width_x: float = PLINTH_SIZE.x) -> void:
	const BOTTOM: float = -0.065
	_visual_box(parent, band_name, Vector3(center_x, (top_y + BOTTOM) * 0.5, (start_z + end_z) * 0.5),
		Vector3(width_x, top_y - BOTTOM, end_z - start_z), material)


func _paving_material(color: Color, depth: float, width_x: float = PLINTH_SIZE.x) -> StandardMaterial3D:
	var tiles: Image = Image.create_empty(128, 128, false, Image.FORMAT_RGBA8)
	tiles.fill(color.darkened(0.13))
	for row: int in 2:
		for column: int in 2:
			var tile_color: Color = color.lerp(Color.WHITE, 0.015 + 0.028 * (row * 2 + column))
			tiles.fill_rect(Rect2i(column * 64 + 1, row * 64 + 1, 62, 62), tile_color)
	tiles.generate_mipmaps()
	var result: StandardMaterial3D = _material(Color.WHITE)
	result.albedo_texture = ImageTexture.create_from_image(tiles)
	# Each top face occupies one cell of the BoxMesh UV atlas.
	result.uv1_scale = Vector3(3.0 * width_x / 1.6, 2.0 * depth / 1.6, 1.0)
	_sidewalk_mats.append(result)
	return result


func set_improvements(built: Array[String]) -> void:
	_built = built.duplicate()
	for key: String in _projects:
		_projects[key].visible = key in _built


func _place_street_scene(root: Node3D, scene: PackedScene, offset: Vector3) -> Node3D:
	var block: Node3D = scene.instantiate()
	root.add_child(block)
	block.position = offset
	var meshes: Array[Node] = block.find_children("*", "MeshInstance3D", true, false)
	if block is MeshInstance3D:
		meshes.append(block)
	for mesh: MeshInstance3D in meshes:
		_bind_facade(mesh, "")
	return block


func _bind_facade(mesh: MeshInstance3D, bid: String) -> void:
	for surface in mesh.mesh.get_surface_count():
		var mat := mesh.get_active_material(surface) as StandardMaterial3D
		if mat == null:
			continue
		# The original shop and classroom assets put a solid frame across the
		# entire pane. Lift the glass above it and keep mullions in front.
		if surface == 0 and bid in ["bldg_shop_cafe", "bldg_shop_bookshop", "bldg_academy_main"]:
			var part := String(mesh.name)
			if part.ends_with("_Glass") or part in ["DoorGlass", "EntryGlassL", "EntryGlassR"]:
				mesh.position += (Vector3.RIGHT if part.begins_with("SideWin") else Vector3.BACK) * 0.022
			elif "_MH_" in part or "_MV_" in part:
				mesh.position += (Vector3.RIGHT if part.begins_with("SideWin") else Vector3.BACK) * 0.033
		var key: String = (mesh.mesh as ArrayMesh).surface_get_name(surface) if mesh.mesh is ArrayMesh else ""
		if key.is_empty():
			key = mat.resource_name
		match key:
			"Pigment":
				mat = mat.duplicate()
				mat.vertex_color_use_as_albedo = true
				mat.roughness = 0.91
				mesh.set_surface_override_material(surface, mat)
			"Lantern", "LampGlobe", "LanternGlow":
				mesh.set_surface_override_material(surface, _street_lamp_material)
			"TownGlass", "A24Glass", "CafeWarmGlass", "ShopWarmGlass", "AcadGlass":
				if not _glass.has(bid):
					var pane := _material(Color("#518195"))
					pane.emission_enabled = true
					pane.emission = Color("#ffb456")
					pane.roughness = 0.33
					_glass[bid] = pane
				mesh.set_surface_override_material(surface, _glass[bid])


func _update_glass(bid: String) -> void:
	if not _glass.has(bid):
		return
	var occupied := _lit_buildings.has(bid)
	var open_shop := false
	if bid.begins_with("bldg_shop") or bid == "bldg_academy_main":
		for space: String in Catalog.get_building(bid)["unit_space_ids"]:
			open_shop = open_shop or Catalog.is_space_open(space, _hour)
	var mat: StandardMaterial3D = _glass[bid]
	mat.albedo_color = Color("#324b71").lerp(Color("#56859b"), lighting.day)
	mat.emission_energy_multiplier = (1.16 if occupied or open_shop else 0.025) * lighting.lamps


func _build_street_furniture(district_id: String) -> void:
	var root: Node3D = _add_group(self, "StreetFurniture")
	_street_lamp_material = _emissive_material(Color("#ffd895"))
	_spill = Lighting.make_spill_material()
	_build_district_street_furniture(root, district_id, 0.0)


func _build_continuous_street_furniture() -> void:
	var root: Node3D = _add_group(self, "StreetFurniture")
	_street_lamp_material = _emissive_material(Color("#ffd895"))
	_spill = Lighting.make_spill_material()
	for district_id: String in CONTINUOUS_DISTRICT_ORDER:
		var segment_root: Node3D = _add_group(root, "Furniture_" + district_id)
		_build_district_street_furniture(segment_root, district_id, get_district_offset_x(district_id))
	_build_west_mid_connector(root)
	_build_mid_east_connector(root)
	_build_academy_east_plaza(root)


func _build_district_street_furniture(root: Node3D, district_id: String, offset_x: float) -> void:
	var offset: Vector3 = Vector3(offset_x, 0.0, 0.0)
	_place_street_scene(root, STREET_SCENES[district_id], offset)
	for key: String in IMPROVEMENTS:
		if IMPROVEMENTS[key][0] == district_id:
			var prop := _place_street_scene(root, IMPROVEMENTS[key][1], offset)
			prop.visible = key in _built
			_projects[key] = prop
	var metal: StandardMaterial3D = _material(Color("#625c5c"))
	var trunk: StandardMaterial3D = _material(Color("#967966"))
	var leaf_color: Color = Color("#89a47c")
	if district_id == Catalog.ACADEMY:
		leaf_color = Color("#e9aab9")
	var leaves: StandardMaterial3D = _material(leaf_color)
	var leaf_highlight: StandardMaterial3D = _material(leaf_color.lightened(0.18))
	var globe: SphereMesh = _sphere(0.15, 0.29)
	var pole: CylinderMesh = _make_lamp_pole_mesh()
	var canopy: SphereMesh = _sphere(0.53, 0.93)
	for ground: Vector3 in [Vector3(-12.9, 0.0, 1.98), Vector3(-8.9, 0.0, 1.98),
			Vector3(-2.1, 0.0, 1.98), Vector3(5.75, 0.0, 1.98), Vector3(10.8, 0.0, 1.98),
			Vector3(13.1, 0.0, 1.98), Vector3(-11.65, 0.0, -0.99), Vector3(12.1, 0.0, -0.99)]:
		var lamp_pos: Vector3 = ground + offset
		Lighting.pool(root, _spill, lamp_pos + Vector3.UP * 0.044, Vector2(4.65, 4.5))
		_visual_mesh(root, "LampPole", lamp_pos + Vector3.UP * 0.83, pole, metal)
		_visual_mesh(root, "LampGlobe", lamp_pos + Vector3.UP * 1.79, globe, _street_lamp_material)
	for tree_pos: Vector3 in [Vector3(-13.0, 0.0, -5.7), Vector3(13.0, 0.0, -6.8),
			Vector3(-11.7, 0.0, -8.65), Vector3(-6.5, 0.0, -8.7), Vector3(0.6, 0.0, -8.55),
			Vector3(7.0, 0.0, -8.7), Vector3(11.75, 0.0, -8.65)]:
		_build_tree(root, tree_pos + offset, trunk, leaves, leaf_highlight, canopy)

	_build_bench(root, Vector3(9.4, 0.0, 3.19) + offset, trunk, metal)
	if district_id == Catalog.COMMERCIAL:
		var pink: StandardMaterial3D = _material(Color("#e5a6b7"))
		var blue: StandardMaterial3D = _material(Color("#98b9d4"))
		var ceramic: StandardMaterial3D = _material(Color("#f7ede2"))
		var flowers: SphereMesh = _sphere(0.15, 0.22)
		for x: float in [-11.6, 12.5]:
			_build_flower_planter(root, Vector3(x, 0.0, 3.17) + offset, ceramic, blue, pink, flowers)
	_build_transit_sign(root, offset_x)


func _build_west_mid_connector(parent: Node3D) -> void:
	var group: Node3D = _add_group(parent, "ConnectorWestMid")
	var ivory: StandardMaterial3D = _material(Color("#faf3e6"))
	var stone_base: StandardMaterial3D = _material(Color("#d8cec0"))
	var sky_blue: StandardMaterial3D = _material(Color("#5f91bd"))
	var sky_accent: StandardMaterial3D = _material(Color("#79bad2"))
	var ceramic: StandardMaterial3D = _material(Color("#f7ede2"))
	var pink: StandardMaterial3D = _material(Color("#e5a6b7"))
	var blue: StandardMaterial3D = _material(Color("#98b9d4"))
	var trunk: StandardMaterial3D = _material(Color("#967966"))
	var green_leaves: StandardMaterial3D = _material(Color("#89a47c"))
	var green_hi: StandardMaterial3D = _material(Color("#89a47c").lightened(0.18))
	var sakura_leaves: StandardMaterial3D = _material(Color("#e9aab9"))
	var sakura_hi: StandardMaterial3D = _material(Color("#e9aab9").lightened(0.18))
	var canopy: SphereMesh = _sphere(0.53, 0.93)
	var flowers: SphereMesh = _sphere(0.15, 0.22)
	var lantern: SphereMesh = _sphere(0.13, 0.24)

	# Welcome archway spanning road at y = 3.8m; pillars stand clear of north/south sidewalks.
	const ARCH_X: float = -15.0
	const NORTH_Z: float = -5.6
	const SOUTH_Z: float = 3.9
	for pillar_z: float in [NORTH_Z, SOUTH_Z]:
		_visual_box(group, "ArchBase", Vector3(ARCH_X, 0.18, pillar_z), Vector3(0.52, 0.36, 0.52), stone_base)
		_visual_box(group, "ArchPillar", Vector3(ARCH_X, 1.90, pillar_z), Vector3(0.36, 3.80, 0.36), ivory)
		_visual_box(group, "ArchBand", Vector3(ARCH_X, 2.75, pillar_z), Vector3(0.40, 0.14, 0.40), sky_blue)
		_visual_box(group, "ArchCap", Vector3(ARCH_X, 3.74, pillar_z), Vector3(0.48, 0.18, 0.48), stone_base)
		var lantern_z: float = pillar_z + (0.32 if pillar_z < 0.0 else -0.32)
		_visual_mesh(group, "LampGlobe", Vector3(ARCH_X, 3.10, lantern_z), lantern, _street_lamp_material)

	var span_z: float = SOUTH_Z - NORTH_Z
	var mid_z: float = (NORTH_Z + SOUTH_Z) * 0.5
	_visual_box(group, "ArchBeamMain", Vector3(ARCH_X, 3.86, mid_z), Vector3(0.28, 0.30, span_z + 0.55), ivory)
	_visual_box(group, "ArchBeamBlueStripe", Vector3(ARCH_X, 3.96, mid_z), Vector3(0.32, 0.10, span_z + 0.45), sky_blue)
	_visual_box(group, "ArchBeamLowerTrim", Vector3(ARCH_X, 3.72, mid_z), Vector3(0.31, 0.06, span_z + 0.25), sky_accent)
	_visual_box(group, "ArchCrest", Vector3(ARCH_X, 4.12, mid_z), Vector3(0.22, 0.32, 1.45), ivory)
	_visual_box(group, "ArchCrestTrim", Vector3(ARCH_X, 4.14, mid_z), Vector3(0.25, 0.14, 1.25), sky_blue)

	# Bilateral flower planters flanking the connector pillars, kept clear of sidewalks.
	for planter_pos: Vector3 in [
		Vector3(-15.65, 0.0, -5.6), Vector3(-14.35, 0.0, -5.6),
		Vector3(-15.65, 0.0, 4.15), Vector3(-14.35, 0.0, 4.15),
	]:
		_build_flower_planter(group, planter_pos, ceramic, blue, pink, flowers)

	_build_tree(group, Vector3(-15.5, 0.0, -8.5), trunk, green_leaves, green_hi, canopy)
	_build_tree(group, Vector3(-14.4, 0.0, -8.5), trunk, sakura_leaves, sakura_hi, canopy)


func _build_mid_east_connector(parent: Node3D) -> void:
	var group: Node3D = _add_group(parent, "ConnectorMidEast")
	var cream_stone: StandardMaterial3D = _material(Color("#f1eadf"))
	var stone_trim: StandardMaterial3D = _material(Color("#d4c9b8"))
	var academy_navy: StandardMaterial3D = _material(Color("#6b8db3"))
	var sakura_rose: StandardMaterial3D = _material(Color("#dfaab7"))
	var metal: StandardMaterial3D = _material(Color("#625c5c"))
	var trunk: StandardMaterial3D = _material(Color("#967966"))
	var sakura_leaves: StandardMaterial3D = _material(Color("#e9aab9"))
	var sakura_hi: StandardMaterial3D = _material(Color("#e9aab9").lightened(0.18))
	var canopy: SphereMesh = _sphere(0.53, 0.93)
	var globe: SphereMesh = _sphere(0.15, 0.29)
	var pole: CylinderMesh = _make_lamp_pole_mesh()
	var lantern: SphereMesh = _sphere(0.13, 0.24)

	# Academy main gate archway spanning the road; pillars kept outside north/south sidewalks.
	const GATE_X: float = 15.0
	const NORTH_Z: float = -5.6
	const SOUTH_Z: float = 3.9
	for pillar_z: float in [NORTH_Z, SOUTH_Z]:
		_visual_box(group, "GatePedestal", Vector3(GATE_X, 0.24, pillar_z), Vector3(0.58, 0.48, 0.58), stone_trim)
		_visual_box(group, "GateColumn", Vector3(GATE_X, 1.92, pillar_z), Vector3(0.38, 3.84, 0.38), cream_stone)
		_visual_box(group, "GateColumnRing", Vector3(GATE_X, 3.45, pillar_z), Vector3(0.45, 0.14, 0.45), sakura_rose)
		_visual_box(group, "GateCapital", Vector3(GATE_X, 3.78, pillar_z), Vector3(0.54, 0.20, 0.54), stone_trim)
		var lantern_z: float = pillar_z + (0.34 if pillar_z < 0.0 else -0.34)
		_visual_mesh(group, "LampGlobe", Vector3(GATE_X, 3.12, lantern_z), lantern, _street_lamp_material)

	var span_z: float = SOUTH_Z - NORTH_Z
	var mid_z: float = (NORTH_Z + SOUTH_Z) * 0.5
	_visual_box(group, "GateLowerLintel", Vector3(GATE_X, 3.88, mid_z), Vector3(0.30, 0.24, span_z + 0.65), cream_stone)
	_visual_box(group, "GateRoseTrim", Vector3(GATE_X, 4.02, mid_z), Vector3(0.34, 0.08, span_z + 0.55), sakura_rose)
	_visual_box(group, "GateUpperCornice", Vector3(GATE_X, 4.18, mid_z), Vector3(0.36, 0.22, span_z + 0.85), stone_trim)
	_visual_box(group, "GateEmblem", Vector3(GATE_X, 4.38, mid_z), Vector3(0.24, 0.26, 1.75), academy_navy)
	_visual_box(group, "GateEmblemFrame", Vector3(GATE_X, 4.38, mid_z), Vector3(0.28, 0.08, 1.85), cream_stone)

	# Sakura tree avenue and vintage street lamps framing the transition to the academy.
	for tree_pos: Vector3 in [
		Vector3(14.35, 0.0, -8.55), Vector3(15.65, 0.0, -8.55),
		Vector3(14.35, 0.0, -6.85), Vector3(15.65, 0.0, -6.85),
	]:
		_build_tree(group, tree_pos, trunk, sakura_leaves, sakura_hi, canopy)
	for lamp_pos: Vector3 in [Vector3(14.35, 0.0, 1.98), Vector3(15.65, 0.0, -0.99)]:
		_visual_mesh(group, "LampPole", lamp_pos + Vector3.UP * 0.83, pole, metal)
		_visual_mesh(group, "LampGlobe", lamp_pos + Vector3.UP * 1.79, globe, _street_lamp_material)


func _build_academy_east_plaza(parent: Node3D) -> void:
	var group: Node3D = _add_group(parent, "AcademyEastSakuraPlaza")
	var plaza_stone: StandardMaterial3D = _material(Color("#eee6d8"))
	var stone_rail: StandardMaterial3D = _material(Color("#d5cab9"))
	var sakura_trim: StandardMaterial3D = _material(Color("#dfaab7"))
	var wood: StandardMaterial3D = _material(Color("#967966"))
	var metal: StandardMaterial3D = _material(Color("#625c5c"))
	var sakura_leaves: StandardMaterial3D = _material(Color("#e9aab9"))
	var sakura_hi: StandardMaterial3D = _material(Color("#e9aab9").lightened(0.18))
	var blossom_pink: StandardMaterial3D = _material(Color("#ecaec0"))
	var blossom_white: StandardMaterial3D = _material(Color("#fbf5f0"))
	var canopy: SphereMesh = _sphere(0.53, 0.93)
	var flowers: SphereMesh = _sphere(0.16, 0.22)
	var globe: SphereMesh = _sphere(0.15, 0.29)
	var pole: CylinderMesh = _make_lamp_pole_mesh()

	# Flush ornamental plaza inlay inside x ∈ [37.2, 43.0], z ∈ [-7.2, -2.7] (clear of north sidewalk).
	_visual_box(group, "PlazaPaving", Vector3(40.1, 0.003, -4.95), Vector3(5.8, 0.006, 4.5), plaza_stone)
	_visual_box(group, "PlazaTrimSouth", Vector3(40.1, 0.005, -2.72), Vector3(5.8, 0.008, 0.14), sakura_trim)

	# Low decorative stone balustrades on north, east, and back-west edges (south open to sidewalk).
	_visual_box(group, "PlazaRailNorth", Vector3(40.1, 0.20, -7.22), Vector3(5.8, 0.40, 0.18), stone_rail)
	_visual_box(group, "PlazaRailEast", Vector3(42.95, 0.20, -4.95), Vector3(0.18, 0.40, 4.55), stone_rail)
	_visual_box(group, "PlazaRailWest", Vector3(37.25, 0.20, -5.75), Vector3(0.18, 0.40, 2.95), stone_rail)
	for post_pos: Vector3 in [
		Vector3(37.25, 0.26, -7.22), Vector3(40.1, 0.26, -7.22), Vector3(42.95, 0.26, -7.22),
		Vector3(42.95, 0.26, -2.72), Vector3(37.25, 0.26, -4.28),
	]:
		_visual_box(group, "PlazaPost", post_pos, Vector3(0.28, 0.52, 0.28), sakura_trim)

	# Raised central sakura flowerbed.
	_visual_box(group, "PlazaFlowerbedCurb", Vector3(40.1, 0.12, -5.25), Vector3(1.65, 0.24, 1.65), stone_rail)
	_visual_box(group, "PlazaFlowerbedSoil", Vector3(40.1, 0.18, -5.25), Vector3(1.40, 0.16, 1.40), wood)
	for offset_p: Vector3 in [
		Vector3(-0.48, 0.28, -0.45), Vector3(0.48, 0.28, -0.45),
		Vector3(-0.48, 0.28, 0.45), Vector3(0.48, 0.28, 0.45),
		Vector3(0.0, 0.28, 0.52), Vector3(0.0, 0.28, -0.52),
	]:
		var mat: StandardMaterial3D = blossom_pink if offset_p.x < 0.0 else blossom_white
		_visual_mesh(group, "PlazaBlossom", Vector3(40.1, 0.0, -5.25) + offset_p, flowers, mat)

	# Sakura trees, wooden benches, and a warm lamp anchoring the east end of the street.
	for tree_pos: Vector3 in [
		Vector3(40.1, 0.0, -5.25),
		Vector3(38.05, 0.0, -6.35),
		Vector3(42.15, 0.0, -6.25),
		Vector3(40.1, 0.0, -8.65),
	]:
		_build_tree(group, tree_pos, wood, sakura_leaves, sakura_hi, canopy)

	_build_bench(group, Vector3(38.55, 0.0, -3.45), wood, metal)
	_build_bench(group, Vector3(41.65, 0.0, -3.45), wood, metal)
	var plaza_lamp: Vector3 = Vector3(40.1, 0.0, -2.65)
	_visual_mesh(group, "LampPole", plaza_lamp + Vector3.UP * 0.83, pole, metal)
	_visual_mesh(group, "LampGlobe", plaza_lamp + Vector3.UP * 1.79, globe, _street_lamp_material)


func _make_lamp_pole_mesh() -> CylinderMesh:
	var pole: CylinderMesh = CylinderMesh.new()
	pole.top_radius = 0.044
	pole.bottom_radius = 0.065
	pole.height = 1.66
	pole.radial_segments = 10
	return pole


func _build_tree(parent: Node3D, tree_pos: Vector3, trunk: StandardMaterial3D,
		leaves: StandardMaterial3D, leaf_highlight: StandardMaterial3D, canopy: SphereMesh) -> void:
	_visual_box(parent, "TreeTrunk", tree_pos + Vector3.UP * 0.61, Vector3(0.13, 1.22, 0.13), trunk)
	_visual_mesh(parent, "TreeCrown", tree_pos + Vector3(-0.19, 1.34, 0.0), canopy, leaves)
	_visual_mesh(parent, "TreeCrown", tree_pos + Vector3(0.21, 1.60, -0.11), canopy, leaf_highlight)
	_visual_mesh(parent, "TreeCrown", tree_pos + Vector3(0.20, 1.26, 0.16), canopy, leaves)


func _build_flower_planter(parent: Node3D, planter: Vector3, ceramic: StandardMaterial3D,
		blue: StandardMaterial3D, pink: StandardMaterial3D, flowers: SphereMesh) -> void:
	_visual_box(parent, "FlowerPlanter", planter + Vector3.UP * 0.11, Vector3(0.95, 0.22, 0.42), ceramic)
	for i: int in 4:
		var flower_color: StandardMaterial3D = blue if i % 2 == 0 else pink
		_visual_mesh(parent, "Flowers", planter + Vector3(-0.33 + i * 0.22, 0.25, 0.0), flowers, flower_color)


func _build_bench(parent: Node3D, pos: Vector3, wood: StandardMaterial3D, metal: StandardMaterial3D) -> void:
	for leg_x: float in [-0.46, 0.46]:
		_visual_box(parent, "BenchLeg", pos + Vector3(leg_x, 0.16, 0.0), Vector3(0.055, 0.32, 0.27), metal)
		_visual_box(parent, "BenchBackPost", pos + Vector3(leg_x, 0.43, 0.16), Vector3(0.05, 0.51, 0.05), metal)
	_visual_box(parent, "BenchSeat", pos + Vector3.UP * 0.33, Vector3(1.16, 0.07, 0.37), wood)
	_visual_box(parent, "BenchBack", pos + Vector3(0.0, 0.56, 0.16), Vector3(1.16, 0.16, 0.055), wood)


func _build_transit_sign(parent: Node3D, offset_x: float = 0.0) -> void:
	var blue: StandardMaterial3D = _material(Color("#5f91bd"))
	var white: StandardMaterial3D = _material(Color("#faf3e6"))
	var base: Vector3 = _TRANSIT_STOP + Vector3(offset_x, 0.0, -0.63)
	_visual_box(parent, "TransitSignPost", base + Vector3.UP * 0.77, Vector3(0.095, 1.54, 0.095), blue)
	_visual_box(parent, "TransitSign", base + Vector3.UP * 1.66, Vector3(1.86, 0.37, 0.10), blue)
	_visual_box(parent, "TransitSignTrim", base + Vector3(0.0, 1.51, 0.056), Vector3(1.76, 0.038, 0.01), white)
	var label: Label3D = Label3D.new()
	label.name = "TransitSignLabel"
	label.text = "基沃托斯电车站"
	label.font_size = 34
	label.outline_size = 0
	label.pixel_size = 0.006
	label.modulate = Color("#fff7ed")
	label.position = base + Vector3(0.0, 1.69, 0.057)
	parent.add_child(label, true)


func _build_sun(shadow_max_distance: float = _SINGLE_SUN_SHADOW_DISTANCE) -> void:
	district_sun_light = DirectionalLight3D.new()
	district_sun_light.name = "DistrictSun"
	district_sun_light.shadow_enabled = true
	district_sun_light.directional_shadow_split_1 = 0.15
	district_sun_light.directional_shadow_split_2 = 0.29
	district_sun_light.directional_shadow_split_3 = 0.46
	district_sun_light.directional_shadow_blend_splits = true
	district_sun_light.shadow_bias = 0.027
	district_sun_light.shadow_normal_bias = 0.76
	district_sun_light.directional_shadow_max_distance = shadow_max_distance
	add_child(district_sun_light)


func _build_weather_effects(span_width: float) -> void:
	var weather_root: Node3D = _add_group(self, "WeatherEffectsRoot")
	var half_w: float = span_width * 0.5

	var rain: GPUParticles3D = GPUParticles3D.new()
	rain.name = "RainParticles"
	rain.position = Vector3(0.0, 9.5, 0.0)
	rain.amount = 420 if is_continuous_world else 180
	rain.lifetime = 1.15
	rain.preprocess = 0.5
	rain.emitting = false
	rain.visible = false
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain.visibility_aabb = AABB(Vector3(-half_w - 2.0, -10.5, -13.0), Vector3(span_width + 4.0, 13.0, 26.0))

	var rain_proc: ParticleProcessMaterial = ParticleProcessMaterial.new()
	rain_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	rain_proc.emission_box_extents = Vector3(half_w, 0.5, 10.5)
	rain_proc.particle_flag_align_y = true
	rain_proc.direction = Vector3(0.14, -1.0, 0.04).normalized()
	rain_proc.spread = 3.0
	rain_proc.gravity = Vector3(1.2, -9.8, 0.3)
	rain_proc.initial_velocity_min = 9.5
	rain_proc.initial_velocity_max = 12.0
	rain.process_material = rain_proc

	var rain_mesh: BoxMesh = BoxMesh.new()
	rain_mesh.size = Vector3(0.014, 0.42, 0.014)
	var rain_mat: StandardMaterial3D = StandardMaterial3D.new()
	rain_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rain_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	rain_mat.albedo_color = Color(0.76, 0.88, 1.0, 0.46)
	rain_mesh.material = rain_mat
	rain.draw_pass_1 = rain_mesh
	weather_root.add_child(rain)
	_rain_particles = rain

	var sakura: GPUParticles3D = GPUParticles3D.new()
	sakura.name = "SakuraParticles"
	sakura.position = Vector3(0.0, 8.2, 0.0)
	sakura.amount = 260 if is_continuous_world else 110
	sakura.lifetime = 5.2
	sakura.preprocess = 1.5
	sakura.emitting = false
	sakura.visible = false
	sakura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sakura.visibility_aabb = AABB(Vector3(-half_w - 3.0, -9.5, -13.0), Vector3(span_width + 6.0, 12.5, 26.0))

	var sakura_proc: ParticleProcessMaterial = ParticleProcessMaterial.new()
	sakura_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	sakura_proc.emission_box_extents = Vector3(half_w, 1.2, 10.5)
	sakura_proc.direction = Vector3(0.45, -0.85, 0.15).normalized()
	sakura_proc.spread = 28.0
	sakura_proc.gravity = Vector3(0.32, -0.55, 0.10)
	sakura_proc.initial_velocity_min = 0.8
	sakura_proc.initial_velocity_max = 1.6
	sakura_proc.angular_velocity_min = -95.0
	sakura_proc.angular_velocity_max = 95.0
	sakura_proc.angle_min = -180.0
	sakura_proc.angle_max = 180.0
	sakura_proc.damping_min = 0.15
	sakura_proc.damping_max = 0.35
	sakura_proc.scale_min = 0.75
	sakura_proc.scale_max = 1.25
	var petal_grad: Gradient = Gradient.new()
	petal_grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	petal_grad.colors = PackedColorArray([
		Color(1.0, 0.94, 0.97, 0.95),
		Color(1.0, 0.78, 0.86, 0.88),
		Color(1.0, 0.86, 0.91, 0.0),
	])
	var petal_ramp: GradientTexture1D = GradientTexture1D.new()
	petal_ramp.gradient = petal_grad
	sakura_proc.color_ramp = petal_ramp
	sakura.process_material = sakura_proc

	var sakura_mesh: QuadMesh = QuadMesh.new()
	sakura_mesh.size = Vector2(0.11, 0.08)
	var sakura_mat: StandardMaterial3D = StandardMaterial3D.new()
	sakura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sakura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sakura_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	sakura_mat.vertex_color_use_as_albedo = true
	sakura_mat.albedo_color = Color(1.0, 0.78, 0.86, 0.88)
	sakura_mesh.material = sakura_mat
	sakura.draw_pass_1 = sakura_mesh
	weather_root.add_child(sakura)
	_sakura_particles = sakura


func _sync_weather_particles() -> void:
	var show_rain: bool = _district_active and _weather_id == "rainy"
	var show_sakura: bool = _district_active and _weather_id == "sakura"
	if _rain_particles != null and is_instance_valid(_rain_particles):
		_rain_particles.emitting = show_rain
		_rain_particles.visible = show_rain
	if _sakura_particles != null and is_instance_valid(_sakura_particles):
		_sakura_particles.emitting = show_sakura
		_sakura_particles.visible = show_sakura


func _apply_weather_surface_materials() -> void:
	var is_rainy: bool = (_weather_id == "rainy")
	if _road_asphalt_mat != null:
		_road_asphalt_mat.roughness = 0.26 if is_rainy else 0.88
		_road_asphalt_mat.metallic_specular = 0.65 if is_rainy else 0.25
	for mat: StandardMaterial3D in _sidewalk_mats:
		if mat != null:
			mat.roughness = 0.45 if is_rainy else 0.90
			mat.metallic_specular = 0.50 if is_rainy else 0.20


func _set_event_banner_visible(building_id: String, show_banner: bool, accent_color: Color) -> void:
	if building_id.is_empty() or not _event_badge_meshes.has(building_id):
		return
	var raw_banner: Variant = _event_badge_meshes.get(building_id, null)
	if not (raw_banner is MeshInstance3D):
		return
	var banner: MeshInstance3D = raw_banner as MeshInstance3D
	if not is_instance_valid(banner):
		return
	if show_banner and banner.material_override is StandardMaterial3D:
		var mat: StandardMaterial3D = banner.material_override as StandardMaterial3D
		mat.albedo_color = accent_color.lerp(Color.WHITE, 0.25)
		mat.emission_enabled = true
		mat.emission = accent_color
		mat.emission_energy_multiplier = 2.1
	banner.visible = show_banner


func _create_navigation_region(cell_size: float = 0.05, cell_height: float = 0.05) -> void:
	nav_region = NavigationRegion3D.new()
	nav_region.name = "NavigationRegion3D"
	var mesh: NavigationMesh = NavigationMesh.new()
	# District and interior regions share the project's navigation map.
	mesh.cell_size = cell_size
	mesh.cell_height = cell_height
	mesh.agent_radius = 0.35
	mesh.agent_height = 1.10
	mesh.agent_max_climb = 0.15
	mesh.agent_max_slope = 30.0
	mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	mesh.geometry_collision_mask = _WORLD_LAYER
	mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	nav_region.navigation_mesh = mesh
	nav_region.enabled = _district_active
	add_child(nav_region)


func _bake_navigation() -> void:
	var mesh: NavigationMesh = nav_region.navigation_mesh
	var source: NavigationMeshSourceGeometryData3D = NavigationMeshSourceGeometryData3D.new()
	if nav_region.is_inside_tree():
		NavigationServer3D.parse_source_geometry_data(mesh, source, nav_region)
	else:
		# Detached construction uses the same region-local box shapes.
		var box: BoxMesh = BoxMesh.new()
		for body: StaticBody3D in nav_region.find_children("*", "StaticBody3D", true, false):
			var collider: CollisionShape3D = body.get_child(0)
			box.size = (collider.shape as BoxShape3D).size
			source.add_mesh_array(box.get_mesh_arrays(), body.transform * collider.transform)
	NavigationServer3D.bake_from_source_geometry_data(mesh, source)

	# Recast can generate paths on collider roofs. Keep the ground polygons and
	# put their voxel-offset vertices back on the single walkable plane.
	var baked_vertices: PackedVector3Array = mesh.get_vertices()
	var vertices: PackedVector3Array = []
	var polygons: Array[PackedInt32Array] = []
	var ground_indices: Dictionary[int, int] = {}
	var ground_tolerance: float = mesh.cell_height * 2.0 + 0.001
	for polygon_index: int in mesh.get_polygon_count():
		var polygon: PackedInt32Array = mesh.get_polygon(polygon_index)
		var is_ground: bool = true
		for vertex_index: int in polygon:
			if absf(baked_vertices[vertex_index].y) > ground_tolerance:
				is_ground = false
				break
		if not is_ground:
			continue
		for i: int in polygon.size():
			var baked_index: int = polygon[i]
			if not ground_indices.has(baked_index):
				ground_indices[baked_index] = vertices.size()
				var point: Vector3 = baked_vertices[baked_index]
				point.y = 0.0
				vertices.append(point)
			polygon[i] = ground_indices[baked_index]
		polygons.append(polygon)
	mesh.clear_polygons()
	mesh.set_vertices(vertices)
	for polygon: PackedInt32Array in polygons:
		mesh.add_polygon(polygon)
	NavigationServer3D.region_set_navigation_mesh(nav_region.get_rid(), mesh)


func _add_static_box(parent: Node3D, body_name: String, center: Vector3, size: Vector3,
		yaw: float = 0.0) -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = body_name
	body.position = center
	body.rotation.y = yaw
	body.collision_layer = _WORLD_LAYER
	body.collision_mask = 0
	_add_box_shape(body, Vector3.ZERO, size)
	parent.add_child(body, true)


func _add_box_shape(parent: CollisionObject3D, center: Vector3, size: Vector3) -> void:
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = size
	var collider: CollisionShape3D = CollisionShape3D.new()
	collider.name = "CollisionShape3D"
	collider.position = center
	collider.shape = shape
	parent.add_child(collider)


func _add_group(parent: Node3D, group_name: String) -> Node3D:
	var group: Node3D = Node3D.new()
	group.name = group_name
	parent.add_child(group)
	return group


func _visual_box(parent: Node3D, mesh_name: String, pos: Vector3, size: Vector3,
		material: StandardMaterial3D) -> MeshInstance3D:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	return _visual_mesh(parent, mesh_name, pos, mesh, material)


func _visual_mesh(parent: Node3D, mesh_name: String, pos: Vector3, mesh: Mesh,
		material: StandardMaterial3D) -> MeshInstance3D:
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.name = mesh_name
	instance.position = pos
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance, true)
	return instance


func _material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material


func _emissive_material(color: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = _material(color)
	material.emission_enabled = true
	material.emission = color
	return material


func _sphere(radius: float, height: float) -> SphereMesh:
	var mesh: SphereMesh = SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 6
	return mesh
