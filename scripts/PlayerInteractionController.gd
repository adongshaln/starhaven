class_name PlayerInteractionController
extends Node

## Non-invasive left-button & hover 3D player interaction controller supporting
## arbitrary numbers of ChibiAgents ("chibi_agents" group):
## 1. Real-time cursor world ray -> soft gaze tracking & furniture hover micro-glow
## 2. Buttonless head-sphere brushing -> head-pat combo & shy transition (>= 3 pats)
## 3. LMB long-press / drag -> gentle pickup, sky-blue drop-ring preview & drop-to-furniture/floor
## 4. LMB single-click chibi -> focus switch & body poke; double-click chibi -> smooth close-up focus
## 5. LMB single-click 3D furniture -> HUD frosted-glass quick-action capsule popup
## 6. LMB single-click empty room -> collapse open HUD drawers; double-click empty room -> reset camera overview
## Never intercepts RMB, MMB, or Mouse Wheel so CameraRig stays 100% undisturbed.

signal agent_head_patted(agent: ChibiAgent, consecutive_count: int)
signal agent_clicked(agent: ChibiAgent)
signal agent_body_poked(agent: ChibiAgent)
signal agent_double_clicked(agent: ChibiAgent)
signal empty_space_double_clicked()
signal agent_pickup_started(agent: ChibiAgent)
signal agent_dropped_on_furniture(agent: ChibiAgent, furniture: InteractableFurniture, action_name: String)
signal agent_dropped_on_floor(agent: ChibiAgent, world_pos: Vector3)
signal furniture_clicked(furniture: InteractableFurniture, screen_pos: Vector2)

const LONG_PRESS_SEC: float = 0.22
const DRAG_START_PX: float = 13.0
const CLICK_MAX_MOVE_PX: float = 12.0
const DOUBLE_CLICK_WINDOW_SEC: float = 0.36

const PAT_BRUSH_THRESHOLD_PX: float = 64.0
const PAT_COOLDOWN_SEC: float = 0.65
const PAT_COMBO_RESET_SEC: float = 4.6
const DROP_SNAP_RADIUS_M: float = 1.18

var camera_rig: CameraRig = null
var room_builder: RoomBuilder = null
var hud: HUD = null

# Left-button press / drag state
var _lmb_active: bool = false
var _press_screen_pos: Vector2 = Vector2.ZERO
var _press_time_sec: float = 0.0
var _pressed_agent: ChibiAgent = null
var _pressed_furniture: InteractableFurniture = null
var _dragging_agent: ChibiAgent = null
var _drop_target_furniture: InteractableFurniture = null
var _drag_plane_y: float = 0.72
var _drag_grab_offset_xz: Vector2 = Vector2.ZERO
var _drag_elapsed_sec: float = 0.0

# Double-click tracking (agents & empty space)
var _last_click_time_sec: float = -10.0
var _last_clicked_agent: ChibiAgent = null
var _last_empty_click_time_sec: float = -10.0
var _last_empty_click_pos: Vector2 = Vector2.ZERO

# Hover & head-pat brushing state
var _hovered_furniture: InteractableFurniture = null
var _pat_agent: ChibiAgent = null
var _pat_brush_px: float = 0.0
var _pat_cooldown_map: Dictionary = {}      # agent_id (String) -> float (next allowed timestamp)
var _pat_combo_count_map: Dictionary = {}   # agent_id (String) -> int
var _pat_combo_last_map: Dictionary = {}    # agent_id (String) -> float (last pat timestamp)
var _hover_ray_accum: float = 0.0


func setup(p_camera_rig: CameraRig, p_room_builder: RoomBuilder, p_hud: HUD) -> void:
	camera_rig = p_camera_rig
	room_builder = p_room_builder
	hud = p_hud


func _ready() -> void:
	name = "PlayerInteractionController"
	get_window().focus_exited.connect(_cancel_drag_state)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_dragging_agent) or not is_instance_valid(room_builder) or not is_instance_valid(camera_rig) or not is_instance_valid(camera_rig.camera):
		return
	_drag_elapsed_sec += delta
	if _drag_elapsed_sec >= 0.14:
		_drag_grab_offset_xz = Vector2.ZERO
	elif _drag_grab_offset_xz.length_squared() > 0.0:
		_drag_grab_offset_xz = _drag_grab_offset_xz.lerp(Vector2.ZERO, clampf(delta * 16.0, 0.0, 1.0))
		if _drag_grab_offset_xz.length_squared() < 0.000025:
			_drag_grab_offset_xz = Vector2.ZERO

	var vp: Viewport = get_viewport()
	if vp == null:
		return
	var drag_sample: Dictionary = _compute_drag_floor_point(vp.get_mouse_position(), _dragging_agent)
	if bool(drag_sample.get("hit", false)):
		var floor_pos: Vector3 = drag_sample["pos"] as Vector3
		_dragging_agent.update_gentle_drag(floor_pos, delta)
		_update_drop_furniture_preview(floor_pos)


func _process(delta: float) -> void:
	if camera_rig == null or camera_rig.camera == null or room_builder == null:
		return

	var vp: Viewport = get_viewport()
	if vp == null:
		return

	var now_sec: float = float(Time.get_ticks_msec()) * 0.001
	var mouse_pos: Vector2 = vp.get_mouse_position()

	# Decay head-pat brush travel smoothly when cursor stops moving
	if _pat_brush_px > 0.0:
		_pat_brush_px = maxf(0.0, _pat_brush_px - 95.0 * delta)

	# Handle active gentle pickup / drag
	if _dragging_agent != null:
		if not is_instance_valid(_dragging_agent):
			_cancel_drag_state()
		return

	# Promote LMB hold on an agent into gentle pickup once long-press threshold elapses
	if _lmb_active and _pressed_agent != null and is_instance_valid(_pressed_agent):
		if now_sec - _press_time_sec >= LONG_PRESS_SEC:
			_begin_drag_for_agent(_pressed_agent)
			return

	# Yield cleanly when HUD modal, popup, or panel blocks the pointer
	if _is_ui_blocking_world():
		_clear_hover_and_gaze()
		return

	# 1. Feed soft cursor gaze to idle / lounge agents
	var gaze_hit: Dictionary = _ray_plane_y(mouse_pos, 0.78)
	var has_gaze: bool = bool(gaze_hit.get("hit", false))
	var gaze_world: Vector3 = gaze_hit.get("pos", Vector3.ZERO) as Vector3
	var gaze_in_room: bool = (
		has_gaze
		and absf(gaze_world.x) <= 4.3
		and absf(gaze_world.z) <= 3.6
	)
	for node: Node in get_tree().get_nodes_in_group("chibi_agents"):
		if node is ChibiAgent and is_instance_valid(node):
			var ag: ChibiAgent = node as ChibiAgent
			if gaze_in_room and not ag.is_being_held:
				ag.update_friend_gaze(gaze_world, 0.80)
			else:
				ag.clear_friend_gaze()

	# 2. Periodic lightweight furniture hover micro-glow check (every ~33ms)
	_hover_ray_accum += delta
	if _hover_ray_accum >= 0.033:
		_hover_ray_accum = 0.0
		if Input.get_mouse_button_mask() == 0:
			var over_agent: ChibiAgent = _pick_agent_at_screen_pos(mouse_pos, false)
			if over_agent != null:
				_set_hovered_furniture(null)
			else:
				var furn: InteractableFurniture = _raycast_furniture(mouse_pos)
				_set_hovered_furniture(furn)
		else:
			_set_hovered_furniture(null)


func _unhandled_input(event: InputEvent) -> void:
	if camera_rig == null or camera_rig.camera == null or room_builder == null:
		return

	# Strictly ignore RMB, MMB, Wheel and keyboard events so CameraRig stays untouched
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if not mb.pressed:
			return
		if _is_ui_blocking_world():
			return

		_lmb_active = true
		_press_screen_pos = mb.position
		_press_time_sec = float(Time.get_ticks_msec()) * 0.001
		_pressed_agent = _pick_agent_at_screen_pos(mb.position, false)
		_pressed_furniture = null

		if _pressed_agent != null:
			var vp_a: Viewport = get_viewport()
			if vp_a != null:
				vp_a.set_input_as_handled()
			return

		_pressed_furniture = _raycast_furniture(mb.position)
		if _pressed_furniture != null:
			var vp_f: Viewport = get_viewport()
			if vp_f != null:
				vp_f.set_input_as_handled()


func _input(event: InputEvent) -> void:
	if camera_rig == null or camera_rig.camera == null or room_builder == null:
		return

	# Always catch LMB release globally when we own an active press/drag so pickup never sticks
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed and _lmb_active:
			_handle_lmb_released(mb.position)
			return

	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if _dragging_agent != null:
			# Drag position updates smoothly in _process
			return

		if _lmb_active and _pressed_agent != null and is_instance_valid(_pressed_agent):
			if mm.position.distance_to(_press_screen_pos) >= DRAG_START_PX:
				_begin_drag_for_agent(_pressed_agent)
			return

		# Buttonless head-pat brushing across any agent's head sphere
		if mm.button_mask == 0 and not _is_ui_blocking_world():
			_process_head_pat_brush(mm.position, mm.relative.length())


func _process_head_pat_brush(screen_pos: Vector2, move_px: float) -> void:
	if move_px <= 0.25:
		return

	var hit_head_agent: ChibiAgent = _pick_agent_at_screen_pos(screen_pos, true)
	if hit_head_agent == null or hit_head_agent.is_being_held:
		_pat_agent = null
		_pat_brush_px = 0.0
		return

	if _pat_agent != hit_head_agent:
		_pat_agent = hit_head_agent
		_pat_brush_px = 0.0

	_pat_brush_px += minf(move_px, 42.0)
	if _pat_brush_px < PAT_BRUSH_THRESHOLD_PX:
		return

	var now_sec: float = float(Time.get_ticks_msec()) * 0.001
	var aid: String = hit_head_agent.agent_id
	var next_allowed: float = float(_pat_cooldown_map.get(aid, 0.0))
	if now_sec < next_allowed:
		return

	_pat_brush_px = 0.0
	_pat_cooldown_map[aid] = now_sec + PAT_COOLDOWN_SEC

	var last_pat: float = float(_pat_combo_last_map.get(aid, -99.0))
	var combo: int = int(_pat_combo_count_map.get(aid, 0))
	if now_sec - last_pat <= PAT_COMBO_RESET_SEC:
		combo += 1
	else:
		combo = 1
	_pat_combo_count_map[aid] = combo
	_pat_combo_last_map[aid] = now_sec

	hit_head_agent.on_head_patted(combo)
	agent_head_patted.emit(hit_head_agent, combo)


func _begin_drag_for_agent(agent: ChibiAgent, grab_screen_pos: Vector2 = Vector2.INF) -> void:
	if agent == null or not is_instance_valid(agent):
		return
	_dragging_agent = agent
	_pressed_furniture = null
	_drop_target_furniture = null
	_set_hovered_furniture(null)
	if room_builder != null:
		room_builder.clear_all_hover_highlights()
		room_builder.clear_all_highlights()

	var mouse_pos: Vector2 = grab_screen_pos
	if not mouse_pos.is_finite():
		var vp: Viewport = get_viewport()
		if vp != null:
			mouse_pos = vp.get_mouse_position()
		else:
			mouse_pos = _press_screen_pos

	_drag_plane_y = _resolve_grab_plane_y(agent, mouse_pos)
	_drag_grab_offset_xz = Vector2.ZERO
	_drag_elapsed_sec = 0.0
	if is_instance_valid(camera_rig) and is_instance_valid(camera_rig.camera):
		var grab_hit: Dictionary = _ray_plane_y(mouse_pos, _drag_plane_y)
		if bool(grab_hit.get("hit", false)):
			var hit_pos: Vector3 = grab_hit["pos"] as Vector3
			var raw_offset: Vector2 = Vector2(agent.global_position.x - hit_pos.x, agent.global_position.z - hit_pos.z)
			if raw_offset.length() > 0.45:
				raw_offset = raw_offset.normalized() * 0.45
			_drag_grab_offset_xz = raw_offset

	agent.begin_gentle_pickup()
	agent_pickup_started.emit(agent)


func _resolve_grab_plane_y(agent: ChibiAgent, screen_pos: Vector2) -> float:
	var default_y: float = clampf(agent.global_position.y + agent.get_body_height() * 0.62, 0.55, 1.18)
	if not is_instance_valid(camera_rig) or not is_instance_valid(camera_rig.camera):
		return default_y
	var cam: Camera3D = camera_rig.camera
	var origin: Vector3 = cam.project_ray_origin(screen_pos)
	var dir: Vector3 = cam.project_ray_normal(screen_pos)
	var dir_xz: Vector2 = Vector2(dir.x, dir.z)
	var denom: float = dir_xz.length_squared()
	if denom < 0.0001:
		return default_y
	var to_agent_xz: Vector2 = Vector2(agent.global_position.x - origin.x, agent.global_position.z - origin.z)
	var t_axis: float = to_agent_xz.dot(dir_xz) / denom
	if t_axis <= 0.0 or t_axis > 80.0:
		return default_y
	var closest_pt: Vector3 = origin + dir * t_axis
	var lateral_dist: float = Vector2(closest_pt.x - agent.global_position.x, closest_pt.z - agent.global_position.z).length()
	if lateral_dist <= 0.45 and closest_pt.y >= agent.global_position.y - 0.05 and closest_pt.y <= agent.global_position.y + agent.get_body_height() + 0.25:
		return clampf(closest_pt.y, 0.55, 1.18)
	return default_y


func _compute_drag_floor_point(screen_pos: Vector2, agent: ChibiAgent) -> Dictionary:
	if not is_instance_valid(agent) or not is_instance_valid(room_builder) or not is_instance_valid(camera_rig) or not is_instance_valid(camera_rig.camera):
		return {"hit": false, "pos": Vector3.INF}
	var hit: Dictionary = _ray_plane_y(screen_pos, _drag_plane_y)
	if not bool(hit.get("hit", false)):
		return {"hit": false, "pos": Vector3.INF}
	var hit_pos: Vector3 = hit["pos"] as Vector3
	var desired_xz: Vector3 = Vector3(hit_pos.x + _drag_grab_offset_xz.x, 0.0, hit_pos.z + _drag_grab_offset_xz.y)
	var floor_pos: Vector3 = room_builder.clamp_drag_floor_point(desired_xz, agent.get_body_collision_radius())
	return {"hit": true, "pos": floor_pos}


func _update_drop_furniture_preview(floor_pos: Vector3) -> void:
	if room_builder == null:
		return
	var nearest: InteractableFurniture = room_builder.find_furniture_near_world_pos(floor_pos, DROP_SNAP_RADIUS_M, true)

	if nearest != _drop_target_furniture:
		if _drop_target_furniture != null and is_instance_valid(_drop_target_furniture):
			_drop_target_furniture.set_targeted(false)
		_drop_target_furniture = nearest
		if _drop_target_furniture != null:
			_drop_target_furniture.set_targeted(true)


func _handle_lmb_released(release_pos: Vector2) -> void:
	var was_dragging: ChibiAgent = _dragging_agent
	var drop_furn: InteractableFurniture = _drop_target_furniture
	var clicked_agent: ChibiAgent = _pressed_agent
	var clicked_furn: InteractableFurniture = _pressed_furniture
	var drag_dist: float = release_pos.distance_to(_press_screen_pos)

	_lmb_active = false
	_pressed_agent = null
	_pressed_furniture = null
	_dragging_agent = null
	_drop_target_furniture = null

	# Case 1: Dropping a gently held chibi onto a highlighted furniture slot or the floor
	if was_dragging != null and is_instance_valid(was_dragging):
		if room_builder != null:
			room_builder.clear_all_highlights()
		var release_floor: Vector3 = Vector3.INF
		var drag_sample: Dictionary = _compute_drag_floor_point(release_pos, was_dragging)
		if bool(drag_sample.get("hit", false)):
			release_floor = drag_sample["pos"] as Vector3
			drop_furn = room_builder.find_furniture_near_world_pos(release_floor, DROP_SNAP_RADIUS_M, true)
			if drop_furn == null:
				var ray_furn: InteractableFurniture = _raycast_furniture(release_pos)
				if is_instance_valid(ray_furn) and ray_furn.has_free_slot() and not ray_furn.supported_actions.is_empty():
					var agent_xz: Vector2 = Vector2(was_dragging.global_position.x, was_dragging.global_position.z)
					var release_xz: Vector2 = Vector2(release_floor.x, release_floor.z)
					if agent_xz.distance_to(release_xz) > 0.50:
						drop_furn = ray_furn
		else:
			var fallback_hit: Dictionary = _ray_plane_y(release_pos, 0.0)
			if bool(fallback_hit.get("hit", false)):
				var fb_pos: Vector3 = fallback_hit["pos"] as Vector3
				release_floor = room_builder.clamp_drag_floor_point(fb_pos, was_dragging.get_body_collision_radius())
				drop_furn = room_builder.find_furniture_near_world_pos(release_floor, DROP_SNAP_RADIUS_M, true)
		_drag_grab_offset_xz = Vector2.ZERO
		_drag_elapsed_sec = 0.0
		was_dragging.end_gentle_drop(drop_furn if is_instance_valid(drop_furn) else null, "", release_floor,
			_emit_drop_result.bind(was_dragging))
		return

	# Case 2: Click / Double-click on a ChibiAgent (never evicts seated/sleeping agent!)
	if clicked_agent != null and is_instance_valid(clicked_agent) and drag_dist <= CLICK_MAX_MOVE_PX:
		var now_sec: float = float(Time.get_ticks_msec()) * 0.001
		var is_double: bool = (
			_last_clicked_agent == clicked_agent
			and (now_sec - _last_click_time_sec) <= DOUBLE_CLICK_WINDOW_SEC
		)
		_last_empty_click_time_sec = -10.0
		if is_double:
			_last_clicked_agent = null
			_last_click_time_sec = -10.0
			agent_double_clicked.emit(clicked_agent)
		else:
			_last_clicked_agent = clicked_agent
			_last_click_time_sec = now_sec
			clicked_agent.on_body_poked()
			agent_clicked.emit(clicked_agent)
			agent_body_poked.emit(clicked_agent)
		return

	# Case 3: Single-click on a 3D InteractableFurniture -> open HUD capsule popup
	if clicked_furn != null and is_instance_valid(clicked_furn) and drag_dist <= CLICK_MAX_MOVE_PX:
		_last_clicked_agent = null
		_last_click_time_sec = -10.0
		_last_empty_click_time_sec = -10.0
		if hud != null and not _is_ui_blocking_world():
			hud.show_furniture_popup(
				release_pos,
				clicked_furn.furniture_id,
				clicked_furn.display_name,
				clicked_furn.supported_actions
			)
		furniture_clicked.emit(clicked_furn, release_pos)
		return

	# Case 4: Empty-space LMB click / double-click (collapse drawers on single-click, reset overview on double-click)
	if clicked_agent == null and clicked_furn == null and drag_dist <= CLICK_MAX_MOVE_PX:
		if _is_ui_blocking_world():
			return
		_last_clicked_agent = null
		_last_click_time_sec = -10.0

		var vp: Viewport = get_viewport()
		if vp != null:
			var focus_ctrl: Control = vp.gui_get_focus_owner()
			if focus_ctrl is LineEdit or focus_ctrl is TextEdit:
				focus_ctrl.release_focus()

		if hud != null and hud.is_any_drawer_open():
			hud.close_all_drawers()
			_last_empty_click_time_sec = -10.0
			return

		var now_empty: float = float(Time.get_ticks_msec()) * 0.001
		var is_empty_double: bool = (
			(now_empty - _last_empty_click_time_sec) <= DOUBLE_CLICK_WINDOW_SEC
			and release_pos.distance_to(_last_empty_click_pos) <= 28.0
		)
		if is_empty_double:
			_last_empty_click_time_sec = -10.0
			empty_space_double_clicked.emit()
		else:
			_last_empty_click_time_sec = now_empty
			_last_empty_click_pos = release_pos


func _cancel_drag_state() -> void:
	var carried: ChibiAgent = _dragging_agent
	_lmb_active = false
	_pressed_agent = null
	_pressed_furniture = null
	_dragging_agent = null
	_drag_grab_offset_xz = Vector2.ZERO
	_drag_elapsed_sec = 0.0
	if _drop_target_furniture != null and is_instance_valid(_drop_target_furniture):
		_drop_target_furniture.set_targeted(false)
	_drop_target_furniture = null
	if is_instance_valid(carried):
		carried.end_gentle_drop(null, "", Vector3.INF, _emit_drop_result.bind(carried))


func _emit_drop_result(result: Dictionary, agent: ChibiAgent) -> void:
	var furniture: InteractableFurniture = result.get("furniture") as InteractableFurniture
	if is_instance_valid(furniture):
		agent_dropped_on_furniture.emit(agent, furniture, result["action"])
	else:
		agent_dropped_on_floor.emit(agent, result.get("pos", agent.global_position))


func _is_ui_blocking_world() -> bool:
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
		return true
	if hud != null:
		if hud.modal_backdrop != null and hud.modal_backdrop.visible:
			return true
		if hud.is_furniture_popup_open():
			return true

	var vp: Viewport = get_viewport()
	if vp == null:
		return false
	var hovered: Control = vp.gui_get_hovered_control()
	if hovered != null and hovered.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		return true
	return false


func _clear_hover_and_gaze() -> void:
	_set_hovered_furniture(null)
	_pat_agent = null
	_pat_brush_px = 0.0
	for node: Node in get_tree().get_nodes_in_group("chibi_agents"):
		if node is ChibiAgent and is_instance_valid(node):
			(node as ChibiAgent).clear_friend_gaze()


func _set_hovered_furniture(furn: InteractableFurniture) -> void:
	if furn == _hovered_furniture:
		return
	if _hovered_furniture != null and is_instance_valid(_hovered_furniture):
		_hovered_furniture.set_hovered(false)
	_hovered_furniture = furn
	if _hovered_furniture != null and is_instance_valid(_hovered_furniture):
		_hovered_furniture.set_hovered(true)


# =============================================================================
# 3D Raycast & Analytic Hit-Volume Intersection Math
# =============================================================================
func _pick_agent_at_screen_pos(screen_pos: Vector2, head_only: bool) -> ChibiAgent:
	var cam: Camera3D = camera_rig.camera
	var ray_origin: Vector3 = cam.project_ray_origin(screen_pos)
	var ray_dir: Vector3 = cam.project_ray_normal(screen_pos)

	var best_agent: ChibiAgent = null
	var best_dist: float = INF

	for node: Node in get_tree().get_nodes_in_group("chibi_agents"):
		if not (node is ChibiAgent) or not is_instance_valid(node):
			continue
		var ag: ChibiAgent = node as ChibiAgent
		if not ag.is_inside_tree() or not ag.is_visible_in_tree() or ag.is_being_held:
			continue

		var head_sphere: Dictionary = ag.get_head_hit_sphere()
		var h_center: Vector3 = head_sphere["center"] as Vector3
		var h_radius: float = float(head_sphere["radius"])
		var t_head: float = _ray_intersects_sphere(ray_origin, ray_dir, h_center, h_radius)

		var hit_t: float = t_head
		if not head_only:
			var body_info: Dictionary = ag.get_body_hit_aabb_or_capsule()
			var p0: Vector3 = body_info["p0"] as Vector3
			var p1: Vector3 = body_info["p1"] as Vector3
			var cap_r: float = float(body_info["radius"])
			var t_body: float = _ray_intersects_capsule(ray_origin, ray_dir, p0, p1, cap_r)
			if t_body >= 0.0 and (hit_t < 0.0 or t_body < hit_t):
				hit_t = t_body

		if hit_t >= 0.0 and hit_t < best_dist:
			best_dist = hit_t
			best_agent = ag

	return best_agent


func _raycast_furniture(screen_pos: Vector2) -> InteractableFurniture:
	if camera_rig == null or camera_rig.camera == null or room_builder == null:
		return null
	var world_3d: World3D = room_builder.get_world_3d()
	if world_3d == null:
		return null
	var space_state: PhysicsDirectSpaceState3D = world_3d.direct_space_state
	if space_state == null:
		return null

	var cam: Camera3D = camera_rig.camera
	var origin: Vector3 = cam.project_ray_origin(screen_pos)
	var dir: Vector3 = cam.project_ray_normal(screen_pos)

	var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, origin + dir * 60.0)
	query.collide_with_bodies = true
	query.collide_with_areas = false
	query.collision_mask = ChibiAgent.WORLD_COLLISION_MASK | InteractableFurniture.MOVING_COLLISION_LAYER

	var hit: Dictionary = space_state.intersect_ray(query)
	if hit.is_empty():
		return null

	var collider: Object = hit.get("collider", null)
	if collider is Node:
		var cur: Node = collider as Node
		while cur != null:
			if cur is InteractableFurniture:
				return cur as InteractableFurniture
			cur = cur.get_parent()
	return null


func _ray_plane_y(screen_pos: Vector2, plane_y: float) -> Dictionary:
	var cam: Camera3D = camera_rig.camera
	var origin: Vector3 = cam.project_ray_origin(screen_pos)
	var dir: Vector3 = cam.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.0001:
		return {"hit": false, "pos": Vector3.ZERO}
	var t: float = (plane_y - origin.y) / dir.y
	if t <= 0.0 or t > 80.0:
		return {"hit": false, "pos": Vector3.ZERO}
	return {"hit": true, "pos": origin + dir * t}


func _ray_intersects_sphere(ray_origin: Vector3, ray_dir: Vector3, center: Vector3, radius: float) -> float:
	var oc: Vector3 = ray_origin - center
	var b: float = oc.dot(ray_dir)
	var c: float = oc.dot(oc) - radius * radius
	var disc: float = b * b - c
	if disc < 0.0:
		return -1.0
	var sqrt_d: float = sqrt(disc)
	var t0: float = -b - sqrt_d
	if t0 >= 0.0:
		return t0
	var t1: float = -b + sqrt_d
	if t1 >= 0.0:
		return t1
	return -1.0


func _ray_intersects_capsule(
	ray_origin: Vector3,
	ray_dir: Vector3,
	p0: Vector3,
	p1: Vector3,
	radius: float
) -> float:
	var segment: Vector3 = p1 - p0
	var length: float = segment.length()
	if length < 0.00001:
		return _ray_intersects_sphere(ray_origin, ray_dir, p0, radius)
	var axis: Vector3 = segment / length
	var relative: Vector3 = ray_origin - p0
	var height: float = relative.dot(axis)
	var nearest_axis_point: Vector3 = p0 + axis * clampf(height, 0.0, length)
	if nearest_axis_point.distance_squared_to(ray_origin) <= radius * radius:
		return 0.0
	var dir_height: float = ray_dir.dot(axis)
	var radial: Vector3 = relative - axis * height
	var radial_dir: Vector3 = ray_dir - axis * dir_height
	var a: float = radial_dir.length_squared()
	var b: float = radial.dot(radial_dir)
	var discriminant: float = b * b - a * (radial.length_squared() - radius * radius)
	var nearest: float = INF
	if a > 0.000001 and discriminant >= 0.0:
		for distance: float in [(-b - sqrt(discriminant)) / a, (-b + sqrt(discriminant)) / a]:
			var hit_height: float = height + distance * dir_height
			if distance >= 0.0 and hit_height >= 0.0 and hit_height <= length:
				nearest = minf(nearest, distance)
	for center: Vector3 in [p0, p1]:
		var distance: float = _ray_intersects_sphere(ray_origin, ray_dir, center, radius)
		if distance >= 0.0:
			nearest = minf(nearest, distance)
	return nearest if is_finite(nearest) else -1.0
