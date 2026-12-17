extends Control

signal chosen(index: int)

const STEP := 23.0
const ACTIVE_W := 16.0
const DOT_D := 7.0
const MIN_H := 30.0

var _total := 0
var _current := -1
var _dark := false
var _hover := -1
var _cap_box := StyleBoxFlat.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_cap_box.set_corner_radius_all(4)
	_cap_box.anti_aliasing = true
	_cap_box.anti_aliasing_size = 1.0
	custom_minimum_size = Vector2(30.0, MIN_H)


func setup(total: int, current: int, dark: bool = false) -> void:
	_total = maxi(0, total)
	_dark = dark
	_current = clampi(current, 0, _total - 1) if _total > 0 else -1
	_hover = -1
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	custom_minimum_size = _compute_min_size()
	update_minimum_size()
	queue_redraw()


func select(current: int) -> void:
	_current = clampi(current, 0, _total - 1) if _total > 0 else -1
	queue_redraw()


func _get_minimum_size() -> Vector2:
	return _compute_min_size()


func _compute_min_size() -> Vector2:
	if _total <= 0:
		return Vector2(30.0, MIN_H)
	var span := (_total - 1) * STEP + ACTIVE_W + 16.0
	return Vector2(maxf(30.0, span), MIN_H)


func _dot_center_x(idx: int) -> float:
	return size.x * 0.5 + (float(idx) - float(_total - 1) * 0.5) * STEP


func _hit_index(pos: Vector2) -> int:
	if _total <= 0 or absf(pos.y - size.y * 0.5) > 13.0:
		return -1
	for i in _total:
		if absf(pos.x - _dot_center_x(i)) <= 11.0:
			return i
	return -1


func _draw() -> void:
	if _total <= 0:
		return
	var cy := size.y * 0.5
	var active_col := Color("FFFCF4") if _dark else Color("6578DC")
	var idle_col := Color("6E7D9E") if _dark else Color("B4BED2")
	var hover_col := Color("A9B8D6") if _dark else Color("8A99BA")
	var gleam_col := Color(1.0, 1.0, 1.0, 0.35) if _dark else Color(1.0, 1.0, 1.0, 0.28)

	for i in _total:
		var cx := _dot_center_x(i)
		if i == _current:
			_cap_box.bg_color = active_col
			var rect := Rect2(cx - ACTIVE_W * 0.5, cy - DOT_D * 0.5, ACTIVE_W, DOT_D)
			draw_style_box(_cap_box, rect)
			draw_line(
				Vector2(rect.position.x + 3.5, rect.position.y + 1.0),
				Vector2(rect.end.x - 3.5, rect.position.y + 1.0),
				gleam_col,
				1.0,
				true
			)
		else:
			var col := hover_col if i == _hover else idle_col
			draw_circle(Vector2(cx, cy), DOT_D * 0.5, col, true, -1.0, true)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var idx := _hit_index(event.position)
		if idx != _hover:
			_hover = idx
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if idx >= 0 else Control.CURSOR_ARROW
			queue_redraw()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var idx := _hit_index(event.position)
		if idx >= 0:
			select(idx)
			chosen.emit(idx)
			accept_event()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _hover != -1:
		_hover = -1
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		queue_redraw()
