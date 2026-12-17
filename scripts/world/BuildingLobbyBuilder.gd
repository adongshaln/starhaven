class_name BuildingLobbyBuilder
extends Node3D

## V4.1 Cutaway Multi-Floor 3D Apartment & Academy Club Building Lobby Builder
## - Supports all 3 multi-unit buildings aligned with WorldCatalog.gd:
##   1. bldg_apt_redbrick (3F): 1F exit/mailboxes/bench + stairs -> 2F (apt_red_201, apt_red_202) -> 3F (apt_red_301 + lounge)
##   2. bldg_apt_emerald (3F): 1F garden atrium/exit + stairs -> 2F (apt_green_201, apt_green_202) -> 3F (apt_green_301, apt_green_302 Kisaki vermilion double door + red lanterns)
##   3. bldg_academy_main (2F): 1F glass sliding exit/shoe lockers/chalkboard + club_gamedev + stairs -> 2F (trophy display + club_prefect)
## - Clean sandstone cutaway edge (#DDD3C5), 0 WorldEnvironment, <= 2 real-time Light3D
## - Dedicated ray picking layer LOBBY_DOOR_PICK_LAYER = 16, floor/wall/stairs on layer 1
## - Smooth door hinge peek (12 deg) & click open (68 deg) with warm interior alcove backing
## - Stair elevation sampling (sample_stair_height_at) and hallway NavigationRegion3D

const WorldCatalogScript = preload("res://scripts/world/WorldCatalog.gd")

const LOBBY_DOOR_PICK_LAYER: int = 16
const WORLD_COLLISION_LAYER: int = 1
const EXIT_DOOR_ID: String = "__exit_to_street__"

const DOOR_HOVER_ANGLE_DEG: float = 12.0
const DOOR_OPEN_ANGLE_DEG: float = 68.0
const DOOR_ANIM_SPEED: float = 10.5

const CUTAWAY_EDGE_COLOR: Color = Color("#DDD3C5")
const REVEAL_TRIM_COLOR: Color = Color("#F7F3EC")

const MULTI_UNIT_BUILDINGS: PackedStringArray = [
	"bldg_apt_redbrick",
	"bldg_apt_emerald",
	"bldg_academy_main",
]

var _current_building_id: String = ""
var _lobby_active: bool = false
var _hour: float = 12.0
const Lighting = preload("res://scripts/world/TownLighting.gd")
var view_environment: Environment
var _lighting := Lighting.new()
var _spill: ShaderMaterial
var _weather_id: String = "sunny"

var _lobby_root: Node3D = null
var _nav_region: NavigationRegion3D = null
var _key_light: DirectionalLight3D = null
var _fill_light: OmniLight3D = null

var _door_ids: PackedStringArray = PackedStringArray()
var _unit_space_ids: PackedStringArray = PackedStringArray()
var _doors: Dictionary = {}            # door_id (String) -> Dictionary record
var _floor_heights: Dictionary = {}    # floor_idx (int 1..3) -> float Y
var _hallway_patrols: Dictionary = {}  # floor_idx (int 1..3) -> Array[Vector3]
var _stair_flights: Array[Dictionary] = []
var _static_bodies: Array[StaticBody3D] = []
var _door_areas: Array[Area3D] = []
var _emissive_lantern_mats: Array[StandardMaterial3D] = []
var _window_glass_mats: Array[StandardMaterial3D] = []
var _hovered_door_id: String = ""
var _hall_width: float = 10.6
var _hall_depth: float = 3.2
var _floor_count: int = 3


static func is_multi_unit_building(building_id: String) -> bool:
	return MULTI_UNIT_BUILDINGS.has(building_id.strip_edges())


func _ready() -> void:
	if name.is_empty():
		name = "BuildingLobbyBuilder"


func _process(delta: float) -> void:
	if not _lobby_active or _lobby_root == null:
		return
	step_animations(delta)


func build_lobby(building_id: String) -> bool:
	var bid: String = building_id.strip_edges()
	if not is_multi_unit_building(bid):
		return false

	_clear_lobby()
	_current_building_id = bid

	_lobby_root = Node3D.new()
	_lobby_root.name = "LobbyRoot_%s" % bid
	add_child(_lobby_root)

	_nav_region = NavigationRegion3D.new()
	_nav_region.name = "LobbyNavigationRegion"
	_lobby_root.add_child(_nav_region)

	match bid:
		"bldg_apt_redbrick":
			_build_redbrick_apartment()
		"bldg_apt_emerald":
			_build_emerald_apartment()
		"bldg_academy_main":
			_build_academy_clubhouse()
		_:
			_clear_lobby()
			return false

	_build_lobby_lights(bid)
	_build_lobby_navmesh()
	update_time_of_day(_hour)
	set_weather(_weather_id)
	set_lobby_active(true)
	return true


func get_current_building_id() -> String:
	return _current_building_id


func set_lobby_active(active: bool) -> void:
	_lobby_active = active
	visible = active
	if _lobby_root != null:
		_lobby_root.visible = active
	if _nav_region != null:
		_nav_region.enabled = active
	if _key_light != null:
		_key_light.visible = active
	if _fill_light != null:
		_fill_light.visible = active
	for body: StaticBody3D in _static_bodies:
		if is_instance_valid(body):
			body.collision_layer = WORLD_COLLISION_LAYER if active else 0
	for area: Area3D in _door_areas:
		if is_instance_valid(area):
			area.collision_layer = LOBBY_DOOR_PICK_LAYER if active else 0
			area.input_ray_pickable = active
			area.monitorable = active
	if not active:
		_hovered_door_id = ""


func is_lobby_active() -> bool:
	return _lobby_active


func get_door_ids() -> PackedStringArray:
	return _door_ids.duplicate()


func get_unit_space_ids() -> PackedStringArray:
	return _unit_space_ids.duplicate()


func get_door_floor(door_id: String) -> int:
	var rec: Variant = _doors.get(door_id, null)
	if rec is Dictionary:
		return int((rec as Dictionary).get("floor", 1))
	return 1


func get_door_focus_anchor(door_id: String) -> Vector3:
	var rec: Variant = _doors.get(door_id, null)
	if rec is Dictionary:
		var local_pos: Vector3 = (rec as Dictionary).get("focus_anchor", Vector3.ZERO) as Vector3
		return to_global(local_pos) if is_inside_tree() else local_pos
	return global_position if is_inside_tree() else Vector3.ZERO


func get_door_pin_anchor_world_pos(door_id: String) -> Vector3:
	var rec: Variant = _doors.get(door_id, null)
	if rec is Dictionary:
		var local_pos: Vector3 = (rec as Dictionary).get("pin_anchor", Vector3.ZERO) as Vector3
		return to_global(local_pos) if is_inside_tree() else local_pos
	return global_position if is_inside_tree() else Vector3.ZERO


func get_hallway_floor_pos(floor_idx: int, x_offset: float = 0.0) -> Vector3:
	var clamped_floor: int = clampi(floor_idx, 1, maxi(1, _floor_count))
	var fy: float = float(_floor_heights.get(clamped_floor, 0.0))
	var half_walk: float = maxf(1.2, _hall_width * 0.5 - 0.85)
	var local_pos: Vector3 = Vector3(clampf(x_offset, -half_walk, half_walk), fy, 0.25)
	return to_global(local_pos) if is_inside_tree() else local_pos


func get_hallway_patrol_points(floor_idx: int) -> Array[Vector3]:
	var clamped_floor: int = clampi(floor_idx, 1, maxi(1, _floor_count))
	var out: Array[Vector3] = []
	var raw_pts: Variant = _hallway_patrols.get(clamped_floor, null)
	if raw_pts is Array:
		for raw_pt: Variant in (raw_pts as Array):
			if raw_pt is Vector3:
				var pt: Vector3 = raw_pt as Vector3
				out.append(to_global(pt) if is_inside_tree() else pt)
	return out


func pick_door_from_ray(ray_origin: Vector3, ray_dir: Vector3, max_dist: float = 80.0) -> String:
	if not _lobby_active or _doors.is_empty():
		return ""
	var dir_len_sq: float = ray_dir.length_squared()
	if dir_len_sq <= 0.000001:
		return ""
	var dir_n: Vector3 = ray_dir / sqrt(dir_len_sq)

	# 1. Primary path: physics ray query strictly against LOBBY_DOOR_PICK_LAYER (16)
	if is_inside_tree():
		var world: World3D = get_world_3d()
		if world != null and world.direct_space_state != null:
			var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
				ray_origin,
				ray_origin + dir_n * max_dist,
				LOBBY_DOOR_PICK_LAYER
			)
			query.collide_with_areas = true
			query.collide_with_bodies = false
			var hit: Dictionary = world.direct_space_state.intersect_ray(query)
			if not hit.is_empty():
				var collider: Variant = hit.get("collider", null)
				if collider is Area3D:
					var area: Area3D = collider as Area3D
					if area.has_meta("door_id"):
						return String(area.get_meta("door_id", ""))

	# 2. Deterministic geometric AABB fallback (e.g. first frame before physics broadphase refresh)
	var local_origin: Vector3 = to_local(ray_origin) if is_inside_tree() else ray_origin
	var local_end: Vector3 = to_local(ray_origin + dir_n * max_dist) if is_inside_tree() else (ray_origin + dir_n * max_dist)
	var local_dir: Vector3 = (local_end - local_origin).normalized()
	var best_id: String = ""
	var best_dist: float = max_dist + 1.0
	for did_var: Variant in _doors.keys():
		var did: String = String(did_var)
		var rec: Dictionary = _doors[did] as Dictionary
		var box: AABB = rec.get("pick_aabb", AABB()) as AABB
		var hit_pt: Variant = box.intersects_ray(local_origin, local_dir)
		if hit_pt is Vector3:
			var d: float = local_origin.distance_to(hit_pt as Vector3)
			if d <= max_dist and d < best_dist:
				best_dist = d
				best_id = did
	return best_id


func set_door_hovered(door_id: String) -> void:
	var target: String = door_id.strip_edges()
	if target == _hovered_door_id:
		return
	if not _hovered_door_id.is_empty() and _doors.has(_hovered_door_id):
		var old_rec: Dictionary = _doors[_hovered_door_id] as Dictionary
		if not bool(old_rec.get("opened", false)):
			old_rec["target_angle"] = 0.0
	_hovered_door_id = target if _doors.has(target) else ""
	if not _hovered_door_id.is_empty():
		var new_rec: Dictionary = _doors[_hovered_door_id] as Dictionary
		if not bool(new_rec.get("opened", false)):
			new_rec["target_angle"] = DOOR_HOVER_ANGLE_DEG


func play_door_open_anim(door_id: String) -> void:
	if not _doors.has(door_id):
		return
	var rec: Dictionary = _doors[door_id] as Dictionary
	rec["opened"] = true
	rec["target_angle"] = DOOR_OPEN_ANGLE_DEG


func reset_all_doors() -> void:
	_hovered_door_id = ""
	for did_var: Variant in _doors.keys():
		var did: String = String(did_var)
		var rec: Dictionary = _doors[did] as Dictionary
		rec["opened"] = false
		rec["target_angle"] = 0.0
		rec["angle"] = 0.0
		_apply_door_hinge_angles(rec, 0.0)


func step_animations(delta: float) -> void:
	var dt: float = clampf(delta, 0.0, 0.25)
	if dt <= 0.0:
		return
	var blend: float = clampf(1.0 - exp(-DOOR_ANIM_SPEED * dt), 0.0, 1.0)
	for did_var: Variant in _doors.keys():
		var did: String = String(did_var)
		var rec: Dictionary = _doors[did] as Dictionary
		var cur_ang: float = float(rec.get("angle", 0.0))
		var tgt_ang: float = float(rec.get("target_angle", 0.0))
		if absf(cur_ang - tgt_ang) > 0.02:
			cur_ang = lerpf(cur_ang, tgt_ang, blend)
			if absf(cur_ang - tgt_ang) <= 0.05:
				cur_ang = tgt_ang
			rec["angle"] = cur_ang
			_apply_door_hinge_angles(rec, cur_ang)


func get_door_open_angle_deg(door_id: String) -> float:
	var rec: Variant = _doors.get(door_id, null)
	if rec is Dictionary:
		return float((rec as Dictionary).get("angle", 0.0))
	return 0.0


func set_door_occupied(door_id: String, occupied: bool) -> void:
	if not _doors.has(door_id):
		return
	var rec: Dictionary = _doors[door_id] as Dictionary
	rec["occupied"] = occupied
	_refresh_door_transom_material(rec)


func get_door_transom_energy(door_id: String) -> float:
	var rec: Variant = _doors.get(door_id, null)
	if rec is Dictionary:
		var mat_var: Variant = (rec as Dictionary).get("transom_mat", null)
		if mat_var is StandardMaterial3D:
			var mat: StandardMaterial3D = mat_var as StandardMaterial3D
			return mat.emission_energy_multiplier if mat.emission_enabled else 0.0
	return 0.0


func get_camera_framing_preset(building_id: String = "") -> Dictionary:
	var bid: String = building_id.strip_edges()
	if bid.is_empty():
		bid = _current_building_id
	var binfo: Dictionary = WorldCatalogScript.get_building(bid)
	var bname: String = String(binfo.get("display_name", "公寓大厅"))
	match bid:
		"bldg_academy_main":
			var tgt_a: Vector3 = Vector3(0.0, 2.75, -0.15)
			return {
				"anchor": tgt_a,
				"target": tgt_a,
				"yaw_deg": 0.0,
				"pitch_deg": -10.5,
				"distance": 15.2,
				"min_distance": 7.5,
				"max_distance": 17.5,
				"fov": 33.0,
				"building_name": bname,
			}
		"bldg_apt_emerald":
			var tgt_e: Vector3 = Vector3(0.0, 3.88, -0.15)
			return {
				"anchor": tgt_e,
				"target": tgt_e,
				"yaw_deg": 0.0,
				"pitch_deg": -9.5,
				"distance": 17.6,
				"min_distance": 8.0,
				"max_distance": 20.0,
				"fov": 34.0,
				"building_name": bname,
			}
		_:
			var tgt_r: Vector3 = Vector3(0.0, 3.88, -0.15)
			return {
				"anchor": tgt_r,
				"target": tgt_r,
				"yaw_deg": 0.0,
				"pitch_deg": -9.5,
				"distance": 17.6,
				"min_distance": 8.0,
				"max_distance": 20.0,
				"fov": 34.0,
				"building_name": bname,
			}


func update_time_of_day(hour: float) -> void:
	_hour = fposmod(hour, 24.0)
	_lighting.sample(_hour, _weather_id, view_environment, true)
	var dusk := _lighting.gold
	var lamps := _lighting.lamps
	if _key_light != null:
		_key_light.light_color = _lighting.key_color
		_key_light.light_energy = 0.76 * _lighting.key_power
		_key_light.rotation_degrees = Vector3(-22.0 - _lighting.day * 8.0, _lighting.angle.y * 0.47, 0.0)
		_key_light.shadow_opacity = 0.75 - 0.32 * _lighting.cloud
		_key_light.shadow_blur = 2.5
	if _fill_light != null:
		_fill_light.light_color = Color("#feebcd").lerp(Color("#ffbc73"), lamps)
		_fill_light.light_energy = 0.29 + 0.86 * lamps
	if _spill != null:
		_spill.set_shader_parameter("strength", lamps)
	for lmat: StandardMaterial3D in _emissive_lantern_mats:
		if is_instance_valid(lmat):
			lmat.emission_energy_multiplier = 0.23 + 2.14 * lamps
	var win_col := Color("#576fab").lerp(Color("#bce6ff"), _lighting.day)
	win_col = win_col.lerp(Color("#ffa660"), dusk).lerp(Color("#8ca1bc"), _lighting.cloud * 0.6)
	var win_energy := 0.17 + 0.39 * _lighting.day
	for wmat: StandardMaterial3D in _window_glass_mats:
		if is_instance_valid(wmat):
			wmat.albedo_color = win_col
			wmat.emission = win_col
			wmat.emission_energy_multiplier = win_energy

	for did_var: Variant in _doors.keys():
		var rec: Dictionary = _doors[String(did_var)] as Dictionary
		_refresh_door_transom_material(rec)


func set_weather(weather_id: String) -> void:
	var w: String = weather_id.strip_edges().to_lower()
	if w != "sunny" and w != "cloudy" and w != "rainy" and w != "sakura":
		w = "sunny"
	_weather_id = w
	update_time_of_day(_hour)


func get_navigation_region() -> NavigationRegion3D:
	return _nav_region


func sample_stair_height_at(world_pos: Vector3) -> Dictionary:
	var local_pos: Vector3 = to_local(world_pos) if is_inside_tree() else world_pos
	var best_match: Dictionary = {
		"on_stair": false,
		"height": world_pos.y,
		"floor_from": 0,
		"floor_to": 0,
		"progress": 0.0,
	}
	var best_y_err: float = INF
	var origin_y: float = global_position.y if is_inside_tree() else 0.0

	for flight: Dictionary in _stair_flights:
		var x_start: float = float(flight.get("x_start", 0.0))
		var x_end: float = float(flight.get("x_end", 0.0))
		var z_min: float = float(flight.get("z_min", 0.0))
		var z_max: float = float(flight.get("z_max", 0.0))
		var x_lo: float = minf(x_start, x_end) - 0.12
		var x_hi: float = maxf(x_start, x_end) + 0.12
		if local_pos.x < x_lo or local_pos.x > x_hi:
			continue
		if local_pos.z < z_min - 0.12 or local_pos.z > z_max + 0.12:
			continue
		var denom: float = x_end - x_start
		if absf(denom) < 0.001:
			continue
		var t: float = clampf((local_pos.x - x_start) / denom, 0.0, 1.0)
		var y_from: float = float(flight.get("y_from", 0.0))
		var y_to: float = float(flight.get("y_to", 0.0))
		var h_local: float = lerpf(y_from, y_to, t)
		var y_err: float = absf(local_pos.y - h_local)
		if y_err < best_y_err:
			best_y_err = y_err
			best_match = {
				"on_stair": true,
				"height": origin_y + h_local,
				"floor_from": int(flight.get("floor_from", 1)),
				"floor_to": int(flight.get("floor_to", 2)),
				"progress": t,
			}
	return best_match


# =============================================================================
# Internal Building Construction
# =============================================================================
func _clear_lobby() -> void:
	if _lobby_root != null and is_instance_valid(_lobby_root):
		remove_child(_lobby_root)
		_lobby_root.free()
	_lobby_root = null
	_nav_region = null
	_key_light = null
	_fill_light = null
	_door_ids = PackedStringArray()
	_unit_space_ids = PackedStringArray()
	_doors.clear()
	_floor_heights.clear()
	_hallway_patrols.clear()
	_stair_flights.clear()
	_static_bodies.clear()
	_door_areas.clear()
	_emissive_lantern_mats.clear()
	_window_glass_mats.clear()
	_hovered_door_id = ""
	_current_building_id = ""


func _build_redbrick_apartment() -> void:
	_hall_width = 10.8
	_hall_depth = 3.2
	_floor_count = 3
	var fh: float = 2.65
	_floor_heights = {1: 0.0, 2: fh, 3: fh * 2.0}

	var shell_col: Color = Color("#B76E5D")
	var wall_col: Color = Color("#F5ECE2")
	var wainscot_col: Color = Color("#B67B60")
	var floor_col: Color = Color("#D7B58C")
	var stair_wood: Color = Color("#A57452")

	_build_cutaway_shell(3, fh, shell_col, wall_col, wainscot_col, floor_col)

	# 1F lobby details: redbrick accent panel, mailbox bank, noticeboard, bench, plants
	_add_box(_lobby_root, "RedbrickAccent1F", Vector3(3.1, 2.2, 0.08), Vector3(-3.3, 1.15, -1.52), Color("#A95E4F"), 0.85)
	_build_mailbox_bank(Vector3(-4.1, 0.0, -1.28))
	_build_noticeboard(Vector3(-2.35, 1.45, -1.48), Color("#7D5A44"), Color("#FBF6EC"))
	_build_hallway_bench(Vector3(-3.3, 0.0, 0.72), Color("#9B6B49"), Color("#E6C8A5"))
	_build_potted_plant(Vector3(-4.85, 0.0, 0.65), Color("#5D9464"))
	_build_potted_plant(Vector3(1.15, 0.0, -1.15), Color("#5A9162"))

	# 1F glass exit double-door
	_build_door(EXIT_DOOR_ID, 1, Vector3(-0.45, 0.0, -1.46), true, Color("#E7F3FA"), Color("#6C5242"), Color("#D7EEF8"), "1F 大门", false)

	# Solid wooden stairs 1F->2F and 2F->3F (non-overlapping Z lanes or cleanly stacked with disambiguation)
	_build_stair_flight(1, 2, 0.0, fh, 1.65, 4.75, -1.32, -0.22, stair_wood, Color("#7A5238"))
	_build_stair_flight(2, 3, fh, fh * 2.0, 1.65, 4.75, -1.32, -0.22, stair_wood, Color("#7A5238"))

	# 2F doors: 201 Yuuka (blue-white academy), 202 Noa (misty-blue French)
	_build_door("apt_red_201", 2, Vector3(-3.35, fh, -1.46), false, Color("#4D82BA"), Color("#F5F8FC"), Color("#FFE7B8"), "201", true)
	_build_door("apt_red_202", 2, Vector3(-0.35, fh, -1.46), false, Color("#8BAAC9"), Color("#F2F6FA"), Color("#FFE7B8"), "202", true)
	_build_wall_sconce(Vector3(-1.85, fh + 1.85, -1.46), Color("#FFE1A6"))
	_build_potted_plant(Vector3(-4.82, fh, -1.10), Color("#659A6C"))

	# 3F door: 301 Aru (burgundy-gold PS68) + scenic wide window & lounge bench
	_build_door("apt_red_301", 3, Vector3(-3.35, fh * 2.0, -1.46), false, Color("#7F283B"), Color("#D9B262"), Color("#FFE5B0"), "301", true)
	_build_hallway_window(Vector3(-0.25, fh * 2.0 + 1.38, -1.50), Vector2(2.6, 1.48), Color("#7F5A45"))
	_build_hallway_bench(Vector3(-0.25, fh * 2.0, -0.78), Color("#8B5B42"), Color("#EED5B7"))
	_build_wall_sconce(Vector3(-1.95, fh * 2.0 + 1.85, -1.46), Color("#FFE1A6"))
	_build_potted_plant(Vector3(-4.82, fh * 2.0, -1.10), Color("#699E70"))

	_hallway_patrols[1] = [Vector3(-4.0, 0.0, 0.25), Vector3(-1.6, 0.0, 0.25), Vector3(0.8, 0.0, 0.25)]
	_hallway_patrols[2] = [Vector3(-4.1, fh, 0.30), Vector3(-1.8, fh, 0.30), Vector3(0.6, fh, 0.30)]
	_hallway_patrols[3] = [Vector3(-4.1, fh * 2.0, 0.30), Vector3(-1.6, fh * 2.0, 0.30), Vector3(0.6, fh * 2.0, 0.30)]


func _build_emerald_apartment() -> void:
	_hall_width = 11.2
	_hall_depth = 3.2
	_floor_count = 3
	var fh: float = 2.65
	_floor_heights = {1: 0.0, 2: fh, 3: fh * 2.0}

	var shell_col: Color = Color("#6D9E87")
	var wall_col: Color = Color("#F4F6F1")
	var wainscot_col: Color = Color("#8EB49F")
	var floor_col: Color = Color("#E1C7A3")
	var stair_wood: Color = Color("#C9A57C")

	_build_cutaway_shell(3, fh, shell_col, wall_col, wainscot_col, floor_col)

	# 1F garden atrium: rattan seating, lush plants, glass garden exit door
	_build_hallway_bench(Vector3(-3.6, 0.0, 0.72), Color("#C49A6C"), Color("#F5EDE0"))
	_build_potted_plant(Vector3(-4.95, 0.0, -1.05), Color("#4D8F5A"))
	_build_potted_plant(Vector3(-4.95, 0.0, 0.72), Color("#5DA06A"))
	_build_potted_plant(Vector3(-2.15, 0.0, -1.15), Color("#579763"))
	_build_potted_plant(Vector3(1.10, 0.0, -1.15), Color("#4E8D5B"))
	_build_hallway_window(Vector3(-3.55, 1.38, -1.50), Vector2(2.1, 1.46), Color("#5F846F"))
	_build_door(EXIT_DOOR_ID, 1, Vector3(-0.45, 0.0, -1.46), true, Color("#E4F6EE"), Color("#5C826D"), Color("#D6F4E7"), "1F 花园大门", false)

	# Light-wood conservatory stairs 1F->2F and 2F->3F
	_build_stair_flight(1, 2, 0.0, fh, 1.85, 4.95, -1.32, -0.22, stair_wood, Color("#987754"))
	_build_stair_flight(2, 3, fh, fh * 2.0, 1.85, 4.95, -1.32, -0.22, stair_wood, Color("#987754"))

	# 2F doors: 201 Mika (sakura-pink ribbon princess), 202 Mari (ivory arched chapel)
	_build_door("apt_green_201", 2, Vector3(-3.55, fh, -1.46), false, Color("#F3B9CC"), Color("#FFF7FA"), Color("#FFE5C8"), "201", true)
	# Princess ribbon ornament above Mika's door frame
	_add_box(_lobby_root, "MikaDoorRibbon", Vector3(0.42, 0.14, 0.08), Vector3(-3.55, fh + 1.98, -1.36), Color("#EC8BB0"), 0.55)
	_build_door("apt_green_202", 2, Vector3(-0.35, fh, -1.46), false, Color("#EFE9DC"), Color("#D4C29B"), Color("#FFF0C9"), "202", true)
	_build_wall_sconce(Vector3(-1.95, fh + 1.85, -1.46), Color("#FFE9BE"))
	_build_potted_plant(Vector3(-5.0, fh, -1.08), Color("#599665"))

	# 3F doors: 301 Kazusa (cool-purple rock), 302 Kisaki (Shanhaijing vermilion carved double-door + red lanterns + golden knockers)
	_build_door("apt_green_301", 3, Vector3(-3.75, fh * 2.0, -1.46), false, Color("#564873"), Color("#C3B4DF"), Color("#EBD9FF"), "301", true)
	_build_kisaki_shanhaijing_door("apt_green_302", 3, Vector3(-0.25, fh * 2.0, -1.46))
	_build_potted_plant(Vector3(-5.02, fh * 2.0, -1.08), Color("#518B5D"))

	_hallway_patrols[1] = [Vector3(-4.2, 0.0, 0.25), Vector3(-1.6, 0.0, 0.25), Vector3(0.9, 0.0, 0.25)]
	_hallway_patrols[2] = [Vector3(-4.2, fh, 0.30), Vector3(-1.9, fh, 0.30), Vector3(0.7, fh, 0.30)]
	_hallway_patrols[3] = [Vector3(-4.3, fh * 2.0, 0.30), Vector3(-2.0, fh * 2.0, 0.30), Vector3(0.8, fh * 2.0, 0.30)]


func _build_academy_clubhouse() -> void:
	_hall_width = 10.6
	_hall_depth = 3.3
	_floor_count = 2
	var fh: float = 2.85
	_floor_heights = {1: 0.0, 2: fh}

	var shell_col: Color = Color("#7194B8")
	var wall_col: Color = Color("#F5F7FA")
	var wainscot_col: Color = Color("#A8BDCF")
	var floor_col: Color = Color("#D8C2A2")
	var stair_wood: Color = Color("#B58E69")

	_build_cutaway_shell(2, fh, shell_col, wall_col, wainscot_col, floor_col)

	# 1F: glass sliding school exit door, shoe lockers (getabako), club recruitment chalkboard, club_gamedev pixel-poster double door
	_build_shoe_lockers(Vector3(-4.25, 0.0, -1.24))
	_build_noticeboard(Vector3(-4.15, 1.85, -1.48), Color("#7D5C43"), Color("#2E5341"))
	_build_door(EXIT_DOOR_ID, 1, Vector3(-2.15, 0.0, -1.46), true, Color("#DFF0FC"), Color("#5D7690"), Color("#CFE8FA"), "1F 校舍大门", false)
	_build_door("club_gamedev", 1, Vector3(0.35, 0.0, -1.46), true, Color("#56B8D4"), Color("#F5FBFF"), Color("#C9F3FF"), "游戏开发部", true)
	# Pixel-poster accent cards beside Game Development Dept door
	_add_box(_lobby_root, "GameDevPosterL", Vector3(0.36, 0.48, 0.04), Vector3(-0.66, 1.55, -1.48), Color("#FF7CA8"), 0.72)
	_add_box(_lobby_root, "GameDevPosterR", Vector3(0.36, 0.48, 0.04), Vector3(1.36, 1.55, -1.48), Color("#6ED0F6"), 0.72)

	# Wide school staircase 1F->2F
	_build_stair_flight(1, 2, 0.0, fh, 1.85, 4.75, -1.36, -0.14, stair_wood, Color("#74879B"))

	# 2F: sunlit long windows, trophy cabinet, club_prefect deep mahogany & gold-emblem double door
	_build_hallway_window(Vector3(-3.45, fh + 1.48, -1.52), Vector2(2.7, 1.58), Color("#5D7690"))
	_build_trophy_cabinet(Vector3(-1.35, fh, -1.28))
	_build_door("club_prefect", 2, Vector3(0.55, fh, -1.46), true, Color("#5B242B"), Color("#D6B15C"), Color("#FFE2A6"), "风纪委员会", true)
	# Gold crest badge above Prefect Team door
	_add_box(_lobby_root, "PrefectGoldCrest", Vector3(0.46, 0.24, 0.07), Vector3(0.55, fh + 2.18, -1.36), Color("#E0B85A"), 0.28, 0.72)
	_build_wall_sconce(Vector3(-0.55, fh + 1.95, -1.46), Color("#FFE2A8"))

	_hallway_patrols[1] = [Vector3(-3.8, 0.0, 0.35), Vector3(-1.4, 0.0, 0.35), Vector3(0.9, 0.0, 0.35)]
	_hallway_patrols[2] = [Vector3(-3.8, fh, 0.35), Vector3(-1.2, fh, 0.35), Vector3(1.0, fh, 0.35)]


func _build_cutaway_shell(
	floors: int,
	floor_h: float,
	shell_col: Color,
	wall_col: Color,
	wainscot_col: Color,
	floor_col: Color
) -> void:
	var total_h: float = float(floors) * floor_h
	var slab_t: float = 0.16
	var wall_t: float = 0.18
	var half_w: float = _hall_width * 0.5
	var half_d: float = _hall_depth * 0.5

	# Plinth foundation
	_add_box(_lobby_root, "LobbyPlinth", Vector3(_hall_width + 0.65, 0.24, _hall_depth + 0.65),
		Vector3(0.0, -0.12, 0.0), Color("#CFC4B4"), 0.88)

	# Back wall + left/right side walls with sandstone cutaway front edges
	_add_static_box(_lobby_root, "BackWall", Vector3(_hall_width + wall_t * 2.0, total_h, wall_t),
		Vector3(0.0, total_h * 0.5, -half_d - wall_t * 0.5), wall_col, 0.86)
	_add_static_box(_lobby_root, "LeftWall", Vector3(wall_t, total_h, _hall_depth),
		Vector3(-half_w - wall_t * 0.5, total_h * 0.5, 0.0), wall_col, 0.86)
	_add_static_box(_lobby_root, "RightWall", Vector3(wall_t, total_h, _hall_depth),
		Vector3(half_w + wall_t * 0.5, total_h * 0.5, 0.0), wall_col, 0.86)

	# Exterior facade side/roof accents & V4.1 sandstone cutaway poche edges
	_add_box(_lobby_root, "LeftCutawayEdge", Vector3(wall_t + 0.02, total_h + slab_t, 0.06),
		Vector3(-half_w - wall_t * 0.5, (total_h + slab_t) * 0.5, half_d), CUTAWAY_EDGE_COLOR, 0.90)
	_add_box(_lobby_root, "RightCutawayEdge", Vector3(wall_t + 0.02, total_h + slab_t, 0.06),
		Vector3(half_w + wall_t * 0.5, (total_h + slab_t) * 0.5, half_d), CUTAWAY_EDGE_COLOR, 0.90)
	_add_box(_lobby_root, "RoofSlab", Vector3(_hall_width + wall_t * 2.0 + 0.24, slab_t + 0.08, _hall_depth + 0.34),
		Vector3(0.0, total_h + (slab_t + 0.08) * 0.5, 0.0), shell_col, 0.78)
	_add_box(_lobby_root, "RoofCutawayTrim", Vector3(_hall_width + wall_t * 2.0 + 0.26, 0.10, 0.06),
		Vector3(0.0, total_h + 0.05, half_d + 0.16), CUTAWAY_EDGE_COLOR, 0.90)

	# Per-floor slabs, wainscot trim, cutaway front sill strips, and slim safety rails on upper floors
	for f: int in range(1, floors + 1):
		var fy: float = float(_floor_heights.get(f, 0.0))
		_add_static_box(_lobby_root, "FloorSlab_%dF" % f, Vector3(_hall_width, slab_t, _hall_depth),
			Vector3(0.0, fy - slab_t * 0.5, 0.0), floor_col, 0.76)
		_add_box(_lobby_root, "FloorCutawayEdge_%dF" % f, Vector3(_hall_width + wall_t * 2.0, slab_t + 0.01, 0.06),
			Vector3(0.0, fy - slab_t * 0.5, half_d), CUTAWAY_EDGE_COLOR, 0.90)
		_add_box(_lobby_root, "Wainscot_%dF" % f, Vector3(_hall_width, 0.88, 0.04),
			Vector3(0.0, fy + 0.44, -half_d + 0.02), wainscot_col, 0.82)
		_add_box(_lobby_root, "ChairRail_%dF" % f, Vector3(_hall_width, 0.05, 0.06),
			Vector3(0.0, fy + 0.90, -half_d + 0.03), REVEAL_TRIM_COLOR, 0.78)
		# Upper floor slim transparent safety rail along cutaway edge so characters stay visible
		if f > 1:
			_add_box(_lobby_root, "UpperRailTop_%dF" % f, Vector3(_hall_width - 0.15, 0.045, 0.045),
				Vector3(0.0, fy + 0.78, half_d - 0.08), Color("#C9B7A2"), 0.52)
			var rail_glass: StandardMaterial3D = StandardMaterial3D.new()
			rail_glass.albedo_color = Color(0.88, 0.94, 0.98, 0.18)
			rail_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			rail_glass.roughness = 0.18
			var glass_mi: MeshInstance3D = MeshInstance3D.new()
			glass_mi.name = "UpperRailGlass_%dF" % f
			var gm: BoxMesh = BoxMesh.new()
			gm.size = Vector3(_hall_width - 0.20, 0.72, 0.02)
			glass_mi.mesh = gm
			glass_mi.material_override = rail_glass
			glass_mi.position = Vector3(0.0, fy + 0.39, half_d - 0.08)
			glass_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_lobby_root.add_child(glass_mi)


func _build_stair_flight(
	floor_from: int,
	floor_to: int,
	y_from: float,
	y_to: float,
	x_start: float,
	x_end: float,
	z_min: float,
	z_max: float,
	step_color: Color,
	rail_color: Color
) -> void:
	var stair_node: Node3D = Node3D.new()
	stair_node.name = "Stairs_%dF_to_%dF" % [floor_from, floor_to]
	_lobby_root.add_child(stair_node)

	var steps: int = 12
	var run_x: float = x_end - x_start
	var rise_y: float = y_to - y_from
	var width_z: float = z_max - z_min
	var center_z: float = (z_min + z_max) * 0.5
	var step_w: float = absf(run_x) / float(steps)
	var step_h: float = rise_y / float(steps)

	for i: int in range(steps):
		var frac: float = (float(i) + 0.5) / float(steps)
		var sx: float = lerpf(x_start, x_end, frac)
		var top_y: float = y_from + float(i + 1) * step_h
		var tread_h: float = step_h + 0.06
		_add_box(stair_node, "Step_%d" % i, Vector3(step_w + 0.03, tread_h, width_z),
			Vector3(sx, top_y - tread_h * 0.5, center_z), step_color, 0.74)

	# Smooth diagonal collider ramp for physics grounding (layer 1)
	var diag_len: float = sqrt(run_x * run_x + rise_y * rise_y)
	var ramp_angle: float = atan2(rise_y, run_x)
	var ramp_body: StaticBody3D = StaticBody3D.new()
	ramp_body.name = "StairRampBody_%d_%d" % [floor_from, floor_to]
	ramp_body.collision_layer = WORLD_COLLISION_LAYER
	ramp_body.collision_mask = 0
	ramp_body.position = Vector3((x_start + x_end) * 0.5, (y_from + y_to) * 0.5 - 0.08, center_z)
	ramp_body.rotation.z = ramp_angle
	var col: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(diag_len, 0.16, width_z)
	col.shape = shape
	ramp_body.add_child(col)
	stair_node.add_child(ramp_body)
	_static_bodies.append(ramp_body)

	# Diagonal handrail along front edge of stairs
	var rail_mi: MeshInstance3D = _make_box_mesh_instance("Handrail_%d_%d" % [floor_from, floor_to],
		Vector3(diag_len, 0.055, 0.055), rail_color, 0.55)
	rail_mi.position = Vector3((x_start + x_end) * 0.5, (y_from + y_to) * 0.5 + 0.78, z_max - 0.04)
	rail_mi.rotation.z = ramp_angle
	stair_node.add_child(rail_mi)

	# Baluster posts at start, mid, end
	for p_idx: int in range(3):
		var t: float = float(p_idx) * 0.5
		var px: float = lerpf(x_start, x_end, t)
		var py: float = lerpf(y_from, y_to, t)
		_add_box(stair_node, "Post_%d" % p_idx, Vector3(0.05, 0.80, 0.05),
			Vector3(px, py + 0.40, z_max - 0.04), rail_color, 0.58)

	_stair_flights.append({
		"floor_from": floor_from,
		"floor_to": floor_to,
		"y_from": y_from,
		"y_to": y_to,
		"x_start": x_start,
		"x_end": x_end,
		"z_min": z_min,
		"z_max": z_max,
	})


func _build_kisaki_shanhaijing_door(door_id: String, floor_idx: int, base_pos: Vector3) -> void:
	_build_door(door_id, floor_idx, base_pos, true, Color("#B4292B"), Color("#DFB459"), Color("#FFDE9E"), "302 妃咲", true)
	var decor: Node3D = Node3D.new()
	decor.name = "KisakiShanhaijingDecor"
	decor.position = base_pos
	_lobby_root.add_child(decor)

	# Carved golden lintel beam & knockers accent frame
	_add_box(decor, "ShanhaijingLintel", Vector3(1.88, 0.14, 0.14), Vector3(0.0, 2.26, 0.05), Color("#8B1E22"), 0.58)
	_add_box(decor, "ShanhaijingGoldTrim", Vector3(1.76, 0.045, 0.16), Vector3(0.0, 2.26, 0.06), Color("#E3B957"), 0.28, 0.78)

	# Golden door knockers/rings mounted on the hinged panels
	var rec: Dictionary = _doors.get(door_id, {}) as Dictionary
	var hinge_l: Node3D = rec.get("hinge", null) as Node3D
	var hinge_r: Node3D = rec.get("hinge_right", null) as Node3D
	if hinge_l != null:
		_add_box(hinge_l, "KisakiGoldKnockerL", Vector3(0.11, 0.11, 0.05), Vector3(0.56, 1.02, 0.055), Color("#E7BF5C"), 0.24, 0.85)
	if hinge_r != null:
		_add_box(hinge_r, "KisakiGoldKnockerR", Vector3(0.11, 0.11, 0.05), Vector3(-0.56, 1.02, 0.055), Color("#E7BF5C"), 0.24, 0.85)

	# Pair of warm red emissive Chinese lanterns flanking the doorway (0 extra Light3D!)
	for side: int in [-1, 1]:
		var lx: float = float(side) * 1.04
		var l_root: Node3D = Node3D.new()
		l_root.name = "KisakiRedLantern_%s" % ("L" if side < 0 else "R")
		l_root.position = Vector3(lx, 1.88, 0.18)
		decor.add_child(l_root)
		_add_box(l_root, "Bracket", Vector3(0.06, 0.05, 0.22), Vector3(0.0, 0.20, -0.09), Color("#5E221D"), 0.60)
		_add_box(l_root, "CapTop", Vector3(0.16, 0.05, 0.16), Vector3(0.0, 0.15, 0.0), Color("#D8AE52"), 0.30, 0.72)
		_add_box(l_root, "CapBot", Vector3(0.14, 0.05, 0.14), Vector3(0.0, -0.15, 0.0), Color("#D8AE52"), 0.30, 0.72)
		_add_box(l_root, "Tassel", Vector3(0.04, 0.16, 0.04), Vector3(0.0, -0.24, 0.0), Color("#D43934"), 0.80)

		var globe: MeshInstance3D = MeshInstance3D.new()
		globe.name = "LanternGlobe"
		var sm: SphereMesh = SphereMesh.new()
		sm.radius = 0.14
		sm.height = 0.28
		globe.mesh = sm
		var lmat: StandardMaterial3D = StandardMaterial3D.new()
		lmat.albedo_color = Color("#E8473C")
		lmat.emission_enabled = true
		lmat.emission = Color("#FF6A48")
		lmat.emission_energy_multiplier = 1.65
		lmat.roughness = 0.42
		globe.material_override = lmat
		globe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		l_root.add_child(globe)
		_emissive_lantern_mats.append(lmat)


func _build_door(
	door_id: String,
	floor_idx: int,
	base_pos: Vector3,
	is_double: bool,
	leaf_color: Color,
	frame_color: Color,
	alcove_glow: Color,
	plaque_name: String,
	is_unit_door: bool
) -> void:
	var door_w: float = 1.50 if is_double else 1.04
	var door_h: float = 1.94
	var frame_t: float = 0.09

	var root: Node3D = Node3D.new()
	root.name = "Door_%s" % door_id
	root.position = base_pos
	_lobby_root.add_child(root)

	# Warm interior backing alcove behind doorway so 68-degree open swing never reveals void
	var alcove_mi: MeshInstance3D = MeshInstance3D.new()
	alcove_mi.name = "InteriorAlcove"
	var am: BoxMesh = BoxMesh.new()
	am.size = Vector3(door_w - 0.04, door_h - 0.04, 0.05)
	alcove_mi.mesh = am
	var amat: StandardMaterial3D = StandardMaterial3D.new()
	amat.albedo_color = alcove_glow
	amat.emission_enabled = true
	amat.emission = alcove_glow
	amat.emission_energy_multiplier = 0.85
	amat.roughness = 0.65
	alcove_mi.material_override = amat
	alcove_mi.position = Vector3(0.0, door_h * 0.5, -0.055)
	alcove_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(alcove_mi)

	# Door frame surround
	_add_box(root, "FrameLeft", Vector3(frame_t, door_h + frame_t, 0.14), Vector3(-door_w * 0.5 - frame_t * 0.5, (door_h + frame_t) * 0.5, 0.02), frame_color, 0.65)
	_add_box(root, "FrameRight", Vector3(frame_t, door_h + frame_t, 0.14), Vector3(door_w * 0.5 + frame_t * 0.5, (door_h + frame_t) * 0.5, 0.02), frame_color, 0.65)
	_add_box(root, "FrameTop", Vector3(door_w + frame_t * 2.0, frame_t, 0.14), Vector3(0.0, door_h + frame_t * 0.5, 0.02), frame_color, 0.65)

	# Emissive transom window above door
	var transom_mi: MeshInstance3D = MeshInstance3D.new()
	transom_mi.name = "DoorTransom"
	var tm: BoxMesh = BoxMesh.new()
	tm.size = Vector3(door_w * 0.84, 0.22, 0.06)
	transom_mi.mesh = tm
	var tmat: StandardMaterial3D = StandardMaterial3D.new()
	tmat.albedo_color = Color("#B5C4D4")
	tmat.roughness = 0.30
	tmat.emission_enabled = true
	tmat.emission = Color("#FFE3A8")
	tmat.emission_energy_multiplier = 0.12
	transom_mi.material_override = tmat
	transom_mi.position = Vector3(0.0, door_h + frame_t + 0.13, 0.04)
	transom_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(transom_mi)

	# Hinged door leaf / double leaves
	var hinge_l: Node3D = Node3D.new()
	hinge_l.name = "DoorHinge"
	hinge_l.position = Vector3(-door_w * 0.5, 0.0, 0.04)
	root.add_child(hinge_l)

	var hinge_r: Node3D = null
	if is_double:
		var leaf_w: float = door_w * 0.5 - 0.015
		_add_box(hinge_l, "DoorLeafL", Vector3(leaf_w, door_h - 0.03, 0.06),
			Vector3(leaf_w * 0.5, door_h * 0.5, 0.0), leaf_color, 0.45 if door_id == EXIT_DOOR_ID else 0.62)
		_add_box(hinge_l, "HandleL", Vector3(0.04, 0.18, 0.05),
			Vector3(leaf_w - 0.10, 0.96, 0.05), Color("#E3C26E"), 0.26, 0.80)

		hinge_r = Node3D.new()
		hinge_r.name = "DoorHingeRight"
		hinge_r.position = Vector3(door_w * 0.5, 0.0, 0.04)
		root.add_child(hinge_r)
		_add_box(hinge_r, "DoorLeafR", Vector3(leaf_w, door_h - 0.03, 0.06),
			Vector3(-leaf_w * 0.5, door_h * 0.5, 0.0), leaf_color, 0.45 if door_id == EXIT_DOOR_ID else 0.62)
		_add_box(hinge_r, "HandleR", Vector3(0.04, 0.18, 0.05),
			Vector3(-leaf_w + 0.10, 0.96, 0.05), Color("#E3C26E"), 0.26, 0.80)
	else:
		_add_box(hinge_l, "DoorLeaf", Vector3(door_w - 0.02, door_h - 0.03, 0.06),
			Vector3(door_w * 0.5 - 0.01, door_h * 0.5, 0.0), leaf_color, 0.62)
		_add_box(hinge_l, "DoorPanelInset", Vector3(door_w * 0.68, door_h * 0.34, 0.02),
			Vector3(door_w * 0.5 - 0.01, door_h * 0.68, 0.035), leaf_color.lightened(0.12), 0.58)
		_add_box(hinge_l, "Handle", Vector3(0.05, 0.14, 0.05),
			Vector3(door_w - 0.14, 0.96, 0.05), Color("#E3C26E"), 0.25, 0.80)

	# Dedicated ray-picking Area3D on LOBBY_DOOR_PICK_LAYER (16)
	var area: Area3D = Area3D.new()
	area.name = "PickArea_%s" % door_id
	area.collision_layer = LOBBY_DOOR_PICK_LAYER
	area.collision_mask = 0
	area.input_ray_pickable = true
	area.monitorable = true
	area.monitoring = false
	area.set_meta("door_id", door_id)
	area.position = Vector3(0.0, door_h * 0.5, 0.08)
	var col: CollisionShape3D = CollisionShape3D.new()
	var box_shape: BoxShape3D = BoxShape3D.new()
	box_shape.size = Vector3(door_w + 0.22, door_h + 0.34, 0.42)
	col.shape = box_shape
	area.add_child(col)
	root.add_child(area)
	_door_areas.append(area)

	var half_pick: Vector3 = box_shape.size * 0.5
	var pick_center: Vector3 = base_pos + area.position
	var pick_aabb: AABB = AABB(pick_center - half_pick, box_shape.size)

	_door_ids.append(door_id)
	if is_unit_door:
		_unit_space_ids.append(door_id)

	_doors[door_id] = {
		"door_id": door_id,
		"floor": floor_idx,
		"plaque": plaque_name,
		"is_unit": is_unit_door,
		"hinge": hinge_l,
		"hinge_right": hinge_r,
		"transom_mat": tmat,
		"occupied": false,
		"opened": false,
		"angle": 0.0,
		"target_angle": 0.0,
		"focus_anchor": base_pos + Vector3(0.0, door_h * 0.52, 0.35),
		"pin_anchor": base_pos + Vector3(0.0, door_h + 0.48, 0.14),
		"pick_aabb": pick_aabb,
	}


func _apply_door_hinge_angles(rec: Dictionary, angle_deg: float) -> void:
	var h_l: Variant = rec.get("hinge", null)
	if h_l is Node3D and is_instance_valid(h_l):
		(h_l as Node3D).rotation_degrees.y = angle_deg
	var h_r: Variant = rec.get("hinge_right", null)
	if h_r is Node3D and is_instance_valid(h_r):
		(h_r as Node3D).rotation_degrees.y = -angle_deg


func _refresh_door_transom_material(rec: Dictionary) -> void:
	var mat_var: Variant = rec.get("transom_mat", null)
	if not (mat_var is StandardMaterial3D):
		return
	var mat: StandardMaterial3D = mat_var as StandardMaterial3D
	var occupied: bool = bool(rec.get("occupied", false))
	var lamps := _lighting.lamps
	if occupied:
		mat.albedo_color = Color("#FFF0C4")
		mat.emission_enabled = true
		mat.emission = Color("#FFD684")
		mat.emission_energy_multiplier = lerpf(1.45, 2.20, lamps)
	else:
		mat.albedo_color = Color("#C4D3E0").lerp(Color("#9FB0C2"), lamps)
		mat.emission_enabled = true
		mat.emission = Color("#A5B6C9")
		mat.emission_energy_multiplier = lerpf(0.12, 0.06, lamps)


func _build_lobby_lights(building_id: String) -> void:
	# Strictly <= 2 real-time Light3D nodes and 0 WorldEnvironment
	_key_light = DirectionalLight3D.new()
	_key_light.name = "LobbyKeyLight"
	_key_light.rotation_degrees = Vector3(-34.0, 26.0, 0.0)
	_key_light.light_energy = 1.15
	_key_light.light_color = Color("#FFF4E2")
	_key_light.shadow_enabled = true
	_key_light.directional_shadow_max_distance = 32.0
	_lobby_root.add_child(_key_light)

	_fill_light = OmniLight3D.new()
	_fill_light.name = "LobbyWarmFillLight"
	_fill_light.position = Vector3(0.0, 3.6 if building_id != "bldg_academy_main" else 2.6, 2.2)
	_fill_light.omni_range = 16.0
	_fill_light.light_energy = 0.90
	_fill_light.light_color = Color("#FFF2DD")
	_fill_light.shadow_enabled = false
	_lobby_root.add_child(_fill_light)
	_spill = Lighting.make_spill_material()
	for sconce: Node3D in _lobby_root.find_children("WallSconce*", "Node3D", true, false):
		Lighting.pool(_lobby_root, _spill, sconce.position + Vector3.BACK * 0.075, Vector2(2.5, 2.5), true)
	for id: String in _door_ids:
		var anchor := to_local(get_door_focus_anchor(id)) if is_inside_tree() else get_door_focus_anchor(id)
		anchor.y = float(_floor_heights[get_door_floor(id)]) + 0.025
		anchor.z = -0.53
		Lighting.pool(_lobby_root, _spill, anchor, Vector2(3.14, 3.6))


func _build_lobby_navmesh() -> void:
	if _nav_region == null:
		return
	var nav_mesh: NavigationMesh = NavigationMesh.new()
	nav_mesh.cell_size = 0.05
	nav_mesh.cell_height = 0.05
	nav_mesh.agent_radius = 0.25
	nav_mesh.agent_height = 1.10
	nav_mesh.agent_max_climb = 0.30

	var verts: PackedVector3Array = PackedVector3Array()
	var polys: Array[PackedInt32Array] = []
	var half_w: float = _hall_width * 0.5 - 0.35
	var z_back: float = -_hall_depth * 0.5 + 0.45
	var z_front: float = _hall_depth * 0.5 - 0.35

	for f: int in range(1, _floor_count + 1):
		var fy: float = float(_floor_heights.get(f, 0.0))
		var base_idx: int = verts.size()
		verts.append(Vector3(-half_w, fy, z_back))
		verts.append(Vector3(half_w, fy, z_back))
		verts.append(Vector3(half_w, fy, z_front))
		verts.append(Vector3(-half_w, fy, z_front))
		polys.append(PackedInt32Array([base_idx, base_idx + 1, base_idx + 2, base_idx + 3]))

	for flight: Dictionary in _stair_flights:
		var x_s: float = float(flight.get("x_start", 0.0))
		var x_e: float = float(flight.get("x_end", 0.0))
		var y_s: float = float(flight.get("y_from", 0.0))
		var y_e: float = float(flight.get("y_to", 0.0))
		var z_lo: float = float(flight.get("z_min", -1.2))
		var z_hi: float = float(flight.get("z_max", -0.2))
		var b_i: int = verts.size()
		verts.append(Vector3(x_s, y_s, z_lo))
		verts.append(Vector3(x_e, y_e, z_lo))
		verts.append(Vector3(x_e, y_e, z_hi))
		verts.append(Vector3(x_s, y_s, z_hi))
		polys.append(PackedInt32Array([b_i, b_i + 1, b_i + 2, b_i + 3]))

	nav_mesh.vertices = verts
	for poly: PackedInt32Array in polys:
		nav_mesh.add_polygon(poly)
	_nav_region.navigation_mesh = nav_mesh


# =============================================================================
# Reusable Lobby Props (Pure Mesh + Emissive Accent, 0 Extra Light3D)
# =============================================================================
func _build_mailbox_bank(pos: Vector3) -> void:
	var n: Node3D = Node3D.new()
	n.name = "MailboxBank"
	n.position = pos
	_lobby_root.add_child(n)
	_add_box(n, "Cabinet", Vector3(1.05, 1.15, 0.34), Vector3(0.0, 0.85, 0.0), Color("#8B5B44"), 0.68)
	for r: int in range(2):
		for c: int in range(3):
			_add_box(n, "Box_%d_%d" % [r, c], Vector3(0.28, 0.36, 0.04),
				Vector3(-0.32 + float(c) * 0.32, 0.62 + float(r) * 0.44, 0.18), Color("#D9B675"), 0.34, 0.65)


func _build_noticeboard(pos: Vector3, frame_col: Color, board_col: Color) -> void:
	var n: Node3D = Node3D.new()
	n.name = "Noticeboard"
	n.position = pos
	_lobby_root.add_child(n)
	_add_box(n, "Frame", Vector3(1.16, 0.78, 0.05), Vector3.ZERO, frame_col, 0.72)
	_add_box(n, "Surface", Vector3(1.04, 0.66, 0.06), Vector3(0.0, 0.0, 0.01), board_col, 0.88)
	_add_box(n, "Note1", Vector3(0.22, 0.24, 0.02), Vector3(-0.26, 0.10, 0.045), Color("#FFF3B0"), 0.86)
	_add_box(n, "Note2", Vector3(0.24, 0.22, 0.02), Vector3(0.18, -0.06, 0.045), Color("#D4EEFF"), 0.86)


func _build_hallway_bench(pos: Vector3, wood_col: Color, cushion_col: Color) -> void:
	var n: Node3D = Node3D.new()
	n.name = "HallwayBench"
	n.position = pos
	_lobby_root.add_child(n)
	_add_box(n, "Seat", Vector3(1.42, 0.10, 0.46), Vector3(0.0, 0.42, 0.0), wood_col, 0.68)
	_add_box(n, "Cushion", Vector3(1.32, 0.07, 0.40), Vector3(0.0, 0.50, 0.0), cushion_col, 0.90)
	_add_box(n, "LegL", Vector3(0.09, 0.40, 0.40), Vector3(-0.58, 0.20, 0.0), wood_col, 0.70)
	_add_box(n, "LegR", Vector3(0.09, 0.40, 0.40), Vector3(0.58, 0.20, 0.0), wood_col, 0.70)


func _build_potted_plant(pos: Vector3, leaf_col: Color) -> void:
	var n: Node3D = Node3D.new()
	n.name = "PottedPlant"
	n.position = pos
	_lobby_root.add_child(n)
	_add_box(n, "Pot", Vector3(0.32, 0.34, 0.32), Vector3(0.0, 0.17, 0.0), Color("#C98E6B"), 0.78)
	var canopy: MeshInstance3D = MeshInstance3D.new()
	canopy.name = "Foliage"
	var sm: SphereMesh = SphereMesh.new()
	sm.radius = 0.28
	sm.height = 0.56
	canopy.mesh = sm
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = leaf_col
	mat.roughness = 0.86
	canopy.material_override = mat
	canopy.position = Vector3(0.0, 0.56, 0.0)
	n.add_child(canopy)


func _build_hallway_window(pos: Vector3, win_size: Vector2, frame_col: Color) -> void:
	var n: Node3D = Node3D.new()
	n.name = "HallwayWindow"
	n.position = pos
	_lobby_root.add_child(n)
	_add_box(n, "Frame", Vector3(win_size.x + 0.16, win_size.y + 0.16, 0.08), Vector3.ZERO, frame_col, 0.65)
	var glass: MeshInstance3D = MeshInstance3D.new()
	glass.name = "Glass"
	var bm: BoxMesh = BoxMesh.new()
	bm.size = Vector3(win_size.x, win_size.y, 0.06)
	glass.mesh = bm
	var wmat: StandardMaterial3D = StandardMaterial3D.new()
	wmat.albedo_color = Color("#DDF0FF")
	wmat.emission_enabled = true
	wmat.emission = Color("#DDF0FF")
	wmat.emission_energy_multiplier = 0.68
	wmat.roughness = 0.22
	glass.material_override = wmat
	glass.position = Vector3(0.0, 0.0, 0.025)
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(glass)
	_window_glass_mats.append(wmat)
	_add_box(n, "MullionV", Vector3(0.05, win_size.y, 0.09), Vector3(0.0, 0.0, 0.03), frame_col, 0.65)
	_add_box(n, "MullionH", Vector3(win_size.x, 0.05, 0.09), Vector3(0.0, 0.0, 0.03), frame_col, 0.65)


func _build_wall_sconce(pos: Vector3, glow_col: Color) -> void:
	var n: Node3D = Node3D.new()
	n.name = "WallSconce"
	n.position = pos
	_lobby_root.add_child(n)
	_add_box(n, "Mount", Vector3(0.10, 0.16, 0.06), Vector3.ZERO, Color("#856D58"), 0.55)
	var bulb: MeshInstance3D = MeshInstance3D.new()
	bulb.name = "Bulb"
	var sm: SphereMesh = SphereMesh.new()
	sm.radius = 0.085
	sm.height = 0.17
	bulb.mesh = sm
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = glow_col
	mat.emission_enabled = true
	mat.emission = glow_col
	mat.emission_energy_multiplier = 1.25
	mat.roughness = 0.35
	bulb.material_override = mat
	bulb.position = Vector3(0.0, 0.04, 0.08)
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(bulb)
	_emissive_lantern_mats.append(mat)


func _build_shoe_lockers(pos: Vector3) -> void:
	var n: Node3D = Node3D.new()
	n.name = "SchoolShoeLockers"
	n.position = pos
	_lobby_root.add_child(n)
	_add_box(n, "Frame", Vector3(1.55, 1.18, 0.42), Vector3(0.0, 0.59, 0.0), Color("#CFA87E"), 0.72)
	for row: int in range(3):
		_add_box(n, "Shelf_%d" % row, Vector3(1.46, 0.04, 0.38), Vector3(0.0, 0.24 + float(row) * 0.34, 0.03), Color("#A67D55"), 0.76)


func _build_trophy_cabinet(pos: Vector3) -> void:
	var n: Node3D = Node3D.new()
	n.name = "TrophyCabinet"
	n.position = pos
	_lobby_root.add_child(n)
	_add_box(n, "Base", Vector3(1.10, 1.68, 0.40), Vector3(0.0, 0.84, 0.0), Color("#7D5942"), 0.62)
	_add_box(n, "Backing", Vector3(0.96, 1.05, 0.04), Vector3(0.0, 1.06, 0.02), Color("#EDE2D1"), 0.82)
	_add_box(n, "Trophy1", Vector3(0.14, 0.26, 0.14), Vector3(-0.24, 0.92, 0.10), Color("#E6C05D"), 0.24, 0.84)
	_add_box(n, "Trophy2", Vector3(0.16, 0.32, 0.16), Vector3(0.02, 0.95, 0.10), Color("#F0CF72"), 0.22, 0.86)
	_add_box(n, "Trophy3", Vector3(0.13, 0.24, 0.13), Vector3(0.28, 0.91, 0.10), Color("#D2DBE5"), 0.26, 0.82)


func _make_box_mesh_instance(
	node_name: String,
	box_size: Vector3,
	color: Color,
	roughness: float = 0.82,
	metallic: float = 0.0
) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	var bm: BoxMesh = BoxMesh.new()
	bm.size = box_size
	mi.mesh = bm
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	mi.material_override = mat
	return mi


func _add_box(
	parent: Node3D,
	node_name: String,
	box_size: Vector3,
	pos: Vector3,
	color: Color,
	roughness: float = 0.82,
	metallic: float = 0.0
) -> MeshInstance3D:
	var mi: MeshInstance3D = _make_box_mesh_instance(node_name, box_size, color, roughness, metallic)
	mi.position = pos
	parent.add_child(mi)
	return mi


func _add_static_box(
	parent: Node3D,
	node_name: String,
	box_size: Vector3,
	pos: Vector3,
	color: Color,
	roughness: float = 0.82
) -> StaticBody3D:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = node_name
	body.position = pos
	body.collision_layer = WORLD_COLLISION_LAYER
	body.collision_mask = 0
	var mi: MeshInstance3D = _make_box_mesh_instance("%sMesh" % node_name, box_size, color, roughness)
	body.add_child(mi)
	var col: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = box_size
	col.shape = shape
	body.add_child(col)
	parent.add_child(body)
	_static_bodies.append(body)
	return body
