class_name CameraRig
extends Node3D

## V4.0 Fixed-Angle Full-Frame Miniature Camera Rig
## - Locked symmetric front framing (yaw = 0°, h_offset = 0.0) filling ~92% viewport with clean warm margins
## - Responsive aspect-ratio framing compensation for narrow windows (base 16:10 = 1.60)
## - Smooth mouse-wheel push-in / pull-out (clamped at overview distance, never exposing empty margins)
## - Double-click ChibiAgent smooth close-up focus tracking (clamped inside room safe box) & one-click overview reset
## - Exact bit-for-bit snap when stationary -> ZERO shadow/boundary shimmer

signal zoom_state_changed(is_zoomed: bool)

const BASE_ASPECT := 1.60
const SAFE_ANCHOR_MIN := Vector3(-2.7, 0.55, -2.0)
const SAFE_ANCHOR_MAX := Vector3(2.7, 1.85, 1.8)
const AGENT_ANCHOR_Y_OFFSET := 0.62
const DISTRICT_PAN_MIN := Vector3(-9.5, 0.45, -5.0)
const DISTRICT_PAN_MAX := Vector3(9.5, 0.45, 5.5)
const DISTRICT_ZOOM_STEP := 1.8
const DISTRICT_KEY_PAN_SPEED := 15.0
const DISTRICT_OVERVIEW_DISTANCE := 35.0
const DISTRICT_WIDE_DISTANCE := 43.0
const LOBBY_ZOOM_STEP: float = 1.15

@export var default_anchor: Vector3 = Vector3(0.0, 1.24, 0.12)
@export var default_fov: float = 33.5
@export var default_yaw_deg: float = 0.0
@export var default_pitch_deg: float = -19.5
@export var default_distance: float = 10.65
@export var min_distance: float = 4.4
@export var max_distance: float = 10.65
@export var zoom_step: float = 0.85
@export var focus_pitch_deg: float = -14.5
@export var focus_release_distance: float = 6.8

var yaw_pivot: Node3D
var pitch_pivot: Node3D
var camera: Camera3D

var _overview_distance: float = 10.65
var _target_anchor: Vector3 = Vector3(0.0, 1.24, 0.12)
var _cur_anchor: Vector3 = Vector3(0.0, 1.24, 0.12)
var _target_yaw: float = 0.0
var _cur_yaw: float = 0.0
var _target_pitch: float = -19.5
var _cur_pitch: float = -19.5
var _target_distance: float = 10.65
var _cur_distance: float = 10.65

var _focus_agent: ChibiAgent = null
var _input_locked: bool = false
var _transform_dirty: bool = true
var _last_emitted_zoomed: bool = false
var _district_mode: bool = false
var _lobby_mode: bool = false
var _district_pan_min: Vector3 = DISTRICT_PAN_MIN
var _district_pan_max: Vector3 = DISTRICT_PAN_MAX
var _glide_tween: Tween = null
var _is_panning: bool = false
var _pan_last_mouse: Vector2 = Vector2.ZERO


func _ready() -> void:
	name = "CameraRig"

	yaw_pivot = Node3D.new()
	yaw_pivot.name = "YawPivot"
	add_child(yaw_pivot)

	pitch_pivot = Node3D.new()
	pitch_pivot.name = "PitchPivot"
	yaw_pivot.add_child(pitch_pivot)

	camera = Camera3D.new()
	camera.name = "DollhouseCamera3D"
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = default_fov
	camera.near = 0.2
	camera.far = 180.0
	camera.h_offset = 0.0
	camera.v_offset = 0.0
	camera.current = true
	pitch_pivot.add_child(camera)

	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.connect(_on_viewport_size_changed)

	_recompute_overview_distance(true)
	_target_anchor = default_anchor
	_cur_anchor = default_anchor
	_target_yaw = default_yaw_deg
	_cur_yaw = default_yaw_deg
	_target_pitch = default_pitch_deg
	_cur_pitch = default_pitch_deg
	_target_distance = _overview_distance
	_cur_distance = _overview_distance
	_transform_dirty = false
	_apply_camera_transform()


func _exit_tree() -> void:
	cancel_camera_glide()


func set_input_locked(locked: bool) -> void:
	_input_locked = locked
	if locked:
		_is_panning = false


func set_district_mode(enabled: bool) -> void:
	_district_mode = enabled
	if enabled:
		_lobby_mode = false
	_is_panning = false
	_focus_agent = null


func is_district_mode() -> bool:
	return _district_mode


func set_lobby_mode(enabled: bool) -> void:
	_lobby_mode = enabled
	if enabled:
		_district_mode = false
	_is_panning = false
	_focus_agent = null


func is_lobby_mode() -> bool:
	return _lobby_mode


func set_fov(fov_deg: float) -> void:
	var clamped: float = clampf(fov_deg, 18.0, 75.0)
	if camera != null:
		camera.fov = clamped


func get_fov() -> float:
	return camera.fov if camera != null else default_fov


func set_district_pan_bounds(min_bounds: Vector3, max_bounds: Vector3) -> void:
	_district_pan_min = min_bounds
	_district_pan_max = max_bounds


func get_current_anchor() -> Vector3:
	return _cur_anchor


func get_current_distance() -> float:
	return _cur_distance


func is_camera_gliding() -> bool:
	return _glide_tween != null


func cancel_camera_glide() -> void:
	if _glide_tween != null:
		_glide_tween.kill()
		_glide_tween = null


func glide_to_district_anchor(anchor: Vector3, target_dist: float = -1.0, duration: float = 0.85, instant: bool = false) -> void:
	default_anchor = anchor.clamp(_district_pan_min, _district_pan_max)
	var distance: float = _cur_distance if target_dist < 0.0 else clampf(target_dist, min_distance, _get_zoom_limit())
	animate_transition_pose(default_anchor, _cur_pitch, distance, 0.0 if instant else duration)


func animate_transition_pose(
	to_anchor: Vector3,
	to_pitch_deg: float,
	to_distance: float,
	duration: float,
	ease_type: Tween.EaseType = Tween.EASE_IN_OUT,
	to_fov: float = -1.0
) -> Tween:
	cancel_camera_glide()
	_focus_agent = null
	_is_panning = false
	if duration <= 0.0 or not is_inside_tree():
		snap_current_pose(to_anchor, to_pitch_deg, to_distance, to_fov)
		return null
	var from_anchor: Vector3 = _cur_anchor
	var from_pitch: float = _cur_pitch
	var from_distance: float = _cur_distance
	var from_fov: float = get_fov()
	var animate_fov: bool = to_fov > 0.0 and camera != null
	var target_fov: float = clampf(to_fov, 18.0, 75.0) if animate_fov else from_fov
	_transform_dirty = false
	_glide_tween = create_tween().set_trans(Tween.TRANS_QUART).set_ease(ease_type)
	_glide_tween.tween_method(func(weight: float) -> void:
		_set_current_pose(from_anchor.lerp(to_anchor, weight), lerpf(from_pitch, to_pitch_deg, weight),
			lerpf(from_distance, to_distance, weight))
		if animate_fov and camera != null:
			camera.fov = lerpf(from_fov, target_fov, weight)
	, 0.0, 1.0, duration)
	_glide_tween.finished.connect(func() -> void:
		_glide_tween = null
		_sync_zoom_state_signal()
	)
	return _glide_tween


func snap_current_pose(anchor: Vector3, pitch_deg: float, distance: float, fov_deg: float = -1.0) -> void:
	cancel_camera_glide()
	_focus_agent = null
	_set_current_pose(anchor, pitch_deg, distance)
	if fov_deg > 0.0:
		set_fov(fov_deg)
	_sync_zoom_state_signal()


func _set_current_pose(anchor: Vector3, pitch_deg: float, distance: float) -> void:
	_cur_anchor = anchor
	_target_anchor = anchor
	_cur_pitch = pitch_deg
	_target_pitch = pitch_deg
	_target_yaw = _cur_yaw
	_cur_distance = distance
	_target_distance = distance
	_transform_dirty = false
	_apply_camera_transform()


func apply_room_framing(preset: Dictionary, instant: bool = false) -> void:
	cancel_camera_glide()
	_lobby_mode = false
	if preset.has("anchor") and preset["anchor"] is Vector3:
		default_anchor = preset["anchor"] as Vector3
	if preset.has("fov"):
		default_fov = float(preset["fov"])
	if preset.has("yaw_deg"):
		default_yaw_deg = float(preset["yaw_deg"])
	if preset.has("pitch_deg"):
		default_pitch_deg = float(preset["pitch_deg"])
	if preset.has("distance"):
		default_distance = float(preset["distance"])
	if preset.has("min_distance"):
		min_distance = float(preset["min_distance"])
	if preset.has("max_distance"):
		max_distance = float(preset["max_distance"])
	else:
		max_distance = default_distance
	if _district_mode:
		default_distance = maxf(default_distance, DISTRICT_OVERVIEW_DISTANCE)
		max_distance = maxf(max_distance, DISTRICT_WIDE_DISTANCE)

	_focus_agent = null
	_recompute_overview_distance(false)

	if camera != null:
		camera.fov = default_fov

	_target_anchor = default_anchor
	_target_yaw = default_yaw_deg
	_target_pitch = default_pitch_deg
	_target_distance = _overview_distance

	if instant:
		_cur_anchor = _target_anchor
		_cur_yaw = _target_yaw
		_cur_pitch = _target_pitch
		_cur_distance = _target_distance
		_transform_dirty = false
		_apply_camera_transform()
	else:
		_transform_dirty = true

	_sync_zoom_state_signal()


func apply_lobby_framing(preset: Dictionary, instant: bool = false) -> void:
	cancel_camera_glide()
	set_lobby_mode(true)
	var raw_anchor: Variant = preset.get("anchor", null)
	if raw_anchor is Vector3:
		default_anchor = raw_anchor as Vector3
	else:
		var raw_target: Variant = preset.get("target", null)
		if raw_target is Vector3:
			default_anchor = raw_target as Vector3
	if preset.has("fov"):
		default_fov = float(preset["fov"])
	if preset.has("yaw_deg"):
		default_yaw_deg = float(preset["yaw_deg"])
	if preset.has("pitch_deg"):
		default_pitch_deg = float(preset["pitch_deg"])
	if preset.has("distance"):
		default_distance = float(preset["distance"])
	if preset.has("min_distance"):
		min_distance = float(preset["min_distance"])
	if preset.has("max_distance"):
		max_distance = float(preset["max_distance"])
	else:
		max_distance = default_distance

	_focus_agent = null
	_recompute_overview_distance(false)

	if camera != null:
		camera.fov = default_fov

	_target_anchor = default_anchor
	_target_yaw = default_yaw_deg
	_target_pitch = default_pitch_deg
	_target_distance = _overview_distance

	if instant:
		_cur_anchor = _target_anchor
		_cur_yaw = _target_yaw
		_cur_pitch = _target_pitch
		_cur_distance = _target_distance
		_transform_dirty = false
		_apply_camera_transform()
	else:
		_transform_dirty = true

	_sync_zoom_state_signal()


func focus_on_agent(agent: ChibiAgent, focus_dist: float = 4.7) -> void:
	if _district_mode or _lobby_mode or agent == null or not is_instance_valid(agent):
		return
	cancel_camera_glide()
	_focus_agent = agent
	_target_anchor = _compute_clamped_agent_anchor(agent)
	_target_yaw = default_yaw_deg
	_target_pitch = focus_pitch_deg
	_target_distance = clampf(focus_dist, min_distance, _overview_distance)
	_transform_dirty = true
	_sync_zoom_state_signal()


func reset_to_overview() -> void:
	cancel_camera_glide()
	_focus_agent = null
	_is_panning = false
	if camera != null:
		camera.fov = default_fov
	_target_anchor = default_anchor
	_target_yaw = default_yaw_deg
	_target_pitch = default_pitch_deg
	_target_distance = _overview_distance
	_transform_dirty = true
	_sync_zoom_state_signal()


func is_zoomed_or_focused() -> bool:
	if _focus_agent != null and is_instance_valid(_focus_agent):
		return true
	if _target_distance < _overview_distance - 0.08 or (_district_mode and _target_distance > _overview_distance + 0.08):
		return true
	if _target_anchor.distance_to(default_anchor) > 0.05:
		return true
	return false


func get_focused_agent() -> ChibiAgent:
	if _focus_agent != null and is_instance_valid(_focus_agent):
		return _focus_agent
	return null


func get_overview_distance() -> float:
	return _overview_distance


func _unhandled_input(event: InputEvent) -> void:
	if _input_locked or _is_text_input_focused() or _is_pointer_over_blocking_ui():
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if _district_mode and (mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE):
			if mb.pressed:
				cancel_camera_glide()
			_is_panning = mb.pressed
			_pan_last_mouse = mb.position
			return
		if not mb.pressed:
			return
		var step_size: float = DISTRICT_ZOOM_STEP if _district_mode else (LOBBY_ZOOM_STEP if _lobby_mode else zoom_step)
		var zoom_limit: float = _get_zoom_limit()
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			cancel_camera_glide()
			_target_distance = clampf(_target_distance - step_size, min_distance, zoom_limit)
			_transform_dirty = true
			_sync_zoom_state_signal()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cancel_camera_glide()
			_target_distance = clampf(_target_distance + step_size, min_distance, zoom_limit)
			if _focus_agent != null and _target_distance > focus_release_distance:
				_focus_agent = null
				_target_anchor = default_anchor
				_target_yaw = default_yaw_deg
				_target_pitch = default_pitch_deg
			_transform_dirty = true
			_sync_zoom_state_signal()
	elif _district_mode and _is_panning and event is InputEventMouseMotion:
		var mouse: InputEventMouseMotion = event as InputEventMouseMotion
		var plane: Plane = Plane(Vector3.UP, _target_anchor.y)
		var previous: Variant = plane.intersects_ray(camera.project_ray_origin(_pan_last_mouse), camera.project_ray_normal(_pan_last_mouse))
		var current: Variant = plane.intersects_ray(camera.project_ray_origin(mouse.position), camera.project_ray_normal(mouse.position))
		_pan_last_mouse = mouse.position
		if previous is Vector3 and current is Vector3:
			_pan_district((previous as Vector3) - (current as Vector3))


func _process(delta: float) -> void:
	if _district_mode:
		_process_district_pan(delta)
	if _focus_agent != null:
		if not is_instance_valid(_focus_agent) or not _focus_agent.is_inside_tree():
			reset_to_overview()
		else:
			var desired_anchor: Vector3 = _compute_clamped_agent_anchor(_focus_agent)
			if desired_anchor.distance_squared_to(_target_anchor) > 0.000004:
				_target_anchor = desired_anchor
				_transform_dirty = true

	if _glide_tween != null or not _transform_dirty:
		return

	var smooth: float = clampf(delta * 10.0, 0.0, 1.0)
	_cur_anchor = _cur_anchor.lerp(_target_anchor, smooth)
	_cur_yaw = lerpf(_cur_yaw, _target_yaw, smooth)
	_cur_pitch = lerpf(_cur_pitch, _target_pitch, smooth)
	_cur_distance = lerpf(_cur_distance, _target_distance, smooth)

	# Snap cleanly when converged so camera stays bit-for-bit static (zero shadow/boundary shimmer)
	if (
		_cur_anchor.distance_to(_target_anchor) < 0.002
		and absf(_cur_yaw - _target_yaw) < 0.005
		and absf(_cur_pitch - _target_pitch) < 0.005
		and absf(_cur_distance - _target_distance) < 0.005
	):
		_cur_anchor = _target_anchor
		_cur_yaw = _target_yaw
		_cur_pitch = _target_pitch
		_cur_distance = _target_distance
		_transform_dirty = false

	_apply_camera_transform()


func _process_district_pan(delta: float) -> void:
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
		_is_panning = false
	if _is_panning and _is_pointer_over_blocking_ui():
		_pan_last_mouse = get_viewport().get_mouse_position()
	if _input_locked or _is_text_input_focused():
		return
	var right: bool = Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
	var left: bool = Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
	var back: bool = Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
	var forward: bool = Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
	var direction: Vector3 = Vector3(float(right) - float(left), 0.0, float(back) - float(forward))
	if not direction.is_zero_approx():
		_pan_district(direction.normalized() * DISTRICT_KEY_PAN_SPEED * delta)


func _pan_district(offset: Vector3) -> void:
	cancel_camera_glide()
	_target_anchor = (_target_anchor + offset).clamp(_district_pan_min, _district_pan_max)
	_transform_dirty = true
	_sync_zoom_state_signal()


func _get_zoom_limit() -> float:
	return maxf(_overview_distance, max_distance) if _district_mode else _overview_distance


func _apply_camera_transform() -> void:
	position = _cur_anchor
	if yaw_pivot != null:
		yaw_pivot.rotation_degrees = Vector3(0.0, _cur_yaw, 0.0)
	if pitch_pivot != null:
		pitch_pivot.rotation_degrees = Vector3(_cur_pitch, 0.0, 0.0)
	if camera != null:
		camera.position = Vector3(0.0, 0.0, _cur_distance)
		camera.h_offset = 0.0
		camera.v_offset = 0.0


func _on_viewport_size_changed() -> void:
	_recompute_overview_distance(true)


func _recompute_overview_distance(adjust_active_target: bool) -> void:
	var was_at_overview: bool = not is_zoomed_or_focused()
	var aspect: float = BASE_ASPECT
	var vp: Viewport = get_viewport()
	if vp != null:
		var rect_size: Vector2 = vp.get_visible_rect().size
		if rect_size.x > 1.0 and rect_size.y > 1.0:
			aspect = rect_size.x / rect_size.y

	var compensation: float = clampf(BASE_ASPECT / aspect, 1.0, 1.28)
	_overview_distance = default_distance * compensation

	if adjust_active_target:
		if was_at_overview:
			_target_distance = _overview_distance
		else:
			_target_distance = clampf(_target_distance, min_distance, _get_zoom_limit())
		_transform_dirty = true
		_sync_zoom_state_signal()


func _compute_clamped_agent_anchor(agent: ChibiAgent) -> Vector3:
	var raw: Vector3 = agent.global_position + Vector3(0.0, AGENT_ANCHOR_Y_OFFSET, 0.0)
	return Vector3(
		clampf(raw.x, SAFE_ANCHOR_MIN.x, SAFE_ANCHOR_MAX.x),
		clampf(raw.y, SAFE_ANCHOR_MIN.y, SAFE_ANCHOR_MAX.y),
		clampf(raw.z, SAFE_ANCHOR_MIN.z, SAFE_ANCHOR_MAX.z)
	)


func _sync_zoom_state_signal() -> void:
	var now_zoomed: bool = is_zoomed_or_focused()
	if now_zoomed != _last_emitted_zoomed:
		_last_emitted_zoomed = now_zoomed
		zoom_state_changed.emit(now_zoomed)


func _is_text_input_focused() -> bool:
	var vp: Viewport = get_viewport()
	if vp == null:
		return false
	var focus: Control = vp.gui_get_focus_owner()
	return focus is LineEdit or focus is TextEdit


func _is_pointer_over_blocking_ui() -> bool:
	var vp: Viewport = get_viewport()
	if vp == null:
		return false
	var hovered: Control = vp.gui_get_hovered_control()
	return hovered != null and hovered.mouse_filter != Control.MOUSE_FILTER_IGNORE
