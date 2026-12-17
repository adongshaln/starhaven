extends Control

signal changed(amount: int)

const MIN_WIDTH := 160.0
const MIN_HEIGHT := 36.0
const PAD := 12.0
const TRACK_HEIGHT := 6.0
const THUMB_RADIUS := 7.5

const COL_TRACK := Color("#D6E0F1")
const COL_FILL := Color("#157474")
const COL_ACCENT := Color("#FFD765")
const COL_THUMB_CENTER := Color("#FFFFFF")

var _lo: int = 0
var _hi: int = 1
var _amount: int = 0
var _dragging: bool = false
var _hovered: bool = false

var _track_box := StyleBoxFlat.new()
var _fill_box := StyleBoxFlat.new()


func _init() -> void:
	custom_minimum_size = Vector2(MIN_WIDTH, MIN_HEIGHT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	_track_box.bg_color = COL_TRACK
	_track_box.set_corner_radius_all(4)
	_track_box.anti_aliasing = true

	_fill_box.bg_color = COL_FILL
	_fill_box.set_corner_radius_all(4)
	_fill_box.anti_aliasing = true


func setup(lo: int, hi: int, start: int) -> void:
	_lo = mini(lo, hi)
	_hi = maxi(lo, hi)
	_amount = clampi(start, _lo, _hi)
	_dragging = false
	queue_redraw()


func set_amount(n: int) -> void:
	_amount = clampi(n, _lo, _hi)
	queue_redraw()


func _get_minimum_size() -> Vector2:
	return Vector2(MIN_WIDTH, MIN_HEIGHT)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_MOUSE_ENTER:
			_hovered = true
			queue_redraw()
		NOTIFICATION_MOUSE_EXIT:
			_hovered = false
			queue_redraw()
		NOTIFICATION_FOCUS_ENTER, NOTIFICATION_FOCUS_EXIT:
			queue_redraw()


func _draw() -> void:
	if size.x <= 4.0 or size.y <= 4.0:
		return

	var pad: float = minf(PAD, size.x * 0.25)
	var track_left: float = pad
	var track_w: float = maxf(2.0, size.x - pad * 2.0)
	var cy: float = size.y * 0.5
	var track_top: float = cy - TRACK_HEIGHT * 0.5

	# 1. Unfilled rail track.
	draw_style_box(_track_box, Rect2(track_left, track_top, track_w, TRACK_HEIGHT))

	# 2. Filled selected segment.
	var ratio: float = 1.0 if _hi <= _lo else clampf(float(_amount - _lo) / float(_hi - _lo), 0.0, 1.0)
	var fill_w: float = track_w * ratio
	if fill_w > 0.5:
		draw_style_box(_fill_box, Rect2(track_left, track_top, fill_w, TRACK_HEIGHT))

	# 3. Circular thumb slider (no text drawn).
	var thumb_pos := Vector2(track_left + fill_w, cy)
	if has_focus() or _dragging:
		draw_circle(thumb_pos, THUMB_RADIUS + 4.5, Color(COL_ACCENT, 0.45), true, -1.0, true)
	draw_circle(thumb_pos, THUMB_RADIUS + 1.2, COL_ACCENT if (_hovered or has_focus() or _dragging) else COL_TRACK, true, -1.0, true)
	draw_circle(thumb_pos, THUMB_RADIUS, COL_FILL, true, -1.0, true)
	draw_circle(thumb_pos, THUMB_RADIUS - 3.0, COL_THUMB_CENTER, true, -1.0, true)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = true
				if is_inside_tree():
					grab_focus()
				_apply_x(mb.position.x)
				queue_redraw()
				accept_event()
			elif _dragging:
				_dragging = false
				_apply_x(mb.position.x)
				queue_redraw()
				accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
			_dragging = false
			queue_redraw()
		if _dragging:
			_apply_x(mm.position.x)
			accept_event()
	elif event is InputEventKey:
		var ke := event as InputEventKey
		if not ke.pressed:
			return
		var handled := true
		var next_val := _amount
		match ke.keycode:
			KEY_LEFT, KEY_DOWN:
				next_val = clampi(_amount - 1, _lo, _hi)
			KEY_RIGHT, KEY_UP:
				next_val = clampi(_amount + 1, _lo, _hi)
			KEY_HOME:
				next_val = _lo
			KEY_END:
				next_val = _hi
			_:
				handled = false
		if handled:
			accept_event()
			if next_val != _amount:
				_amount = next_val
				queue_redraw()
				changed.emit(_amount)


func _apply_x(pos_x: float) -> void:
	var next_val: int = _lo
	if _hi > _lo:
		var pad: float = minf(PAD, size.x * 0.25)
		var span: float = maxf(1.0, size.x - pad * 2.0)
		var t: float = clampf((pos_x - pad) / span, 0.0, 1.0)
		next_val = clampi(_lo + roundi(t * float(_hi - _lo)), _lo, _hi)
	if next_val != _amount:
		_amount = next_val
		queue_redraw()
		changed.emit(_amount)
