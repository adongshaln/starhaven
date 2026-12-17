extends Control

const FONT_SIZE := 14
const EMBOLDEN := 0.35
const SKIRT_THICKNESS := 3.0
const CORNER_RADIUS := 5
const MIN_KEY_SIZE := 27.0
const H_PADDING := 16.0
const V_PADDING := 7.0

const LIGHT_FACE := Color("#FFFCF4")
const LIGHT_BORDER := Color("#D4CCBE")
const LIGHT_SKIRT := Color("#CBC2B2")
const LIGHT_HIGHLIGHT := Color(1.0, 1.0, 1.0, 0.85)
const LIGHT_TEXT := Color("#354364")

const DARK_FACE := Color("#354364")
const DARK_BORDER := Color("#222B42")
const DARK_SKIRT := Color("#1A2236")
const DARK_HIGHLIGHT := Color("#8A9EC9", 0.45)
const DARK_TEXT := Color("#FFFCF4")

var _caption: String = ""
var _dark: bool = false
var _font: FontVariation = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_font()


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		_refresh_font_base()
		custom_minimum_size = _get_minimum_size()
		update_minimum_size()
		queue_redraw()


func setup(caption: String, dark: bool = false) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caption = caption
	_dark = dark
	_refresh_font_base()
	custom_minimum_size = _get_minimum_size()
	update_minimum_size()
	queue_redraw()


func _get_minimum_size() -> Vector2:
	_ensure_font()
	var text_size := _font.get_string_size(_caption, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE)
	var min_w := maxf(MIN_KEY_SIZE, ceilf(text_size.x) + H_PADDING)
	var min_h := maxf(MIN_KEY_SIZE, ceilf(text_size.y) + V_PADDING)
	return Vector2(min_w, min_h)


func _draw() -> void:
	if size.x < 4.0 or size.y < SKIRT_THICKNESS + 4.0:
		return
	_ensure_font()

	var face_color := DARK_FACE if _dark else LIGHT_FACE
	var border_color := DARK_BORDER if _dark else LIGHT_BORDER
	var skirt_color := DARK_SKIRT if _dark else LIGHT_SKIRT
	var highlight_color := DARK_HIGHLIGHT if _dark else LIGHT_HIGHLIGHT
	var text_color := DARK_TEXT if _dark else LIGHT_TEXT

	# 1. Rounded 3D bottom skirt.
	var skirt_box := StyleBoxFlat.new()
	skirt_box.bg_color = skirt_color
	skirt_box.border_color = border_color
	skirt_box.set_border_width_all(1)
	skirt_box.set_corner_radius_all(CORNER_RADIUS)
	skirt_box.anti_aliasing = true
	draw_style_box(skirt_box, Rect2(Vector2.ZERO, size))

	# 2. Raised rounded keycap face with crisp 1px border.
	var face_rect := Rect2(Vector2.ZERO, Vector2(size.x, size.y - SKIRT_THICKNESS))
	var face_box := StyleBoxFlat.new()
	face_box.bg_color = face_color
	face_box.border_color = border_color
	face_box.set_border_width_all(1)
	face_box.set_corner_radius_all(CORNER_RADIUS)
	face_box.anti_aliasing = true
	draw_style_box(face_box, face_rect)

	# 3. Subtle bright 1px inset top rim highlight.
	var inset_rect := Rect2(Vector2(1.0, 1.0), Vector2(face_rect.size.x - 2.0, face_rect.size.y - 2.0))
	if inset_rect.size.x > 4.0 and inset_rect.size.y > 2.0:
		var rim_box := StyleBoxFlat.new()
		rim_box.draw_center = false
		rim_box.border_color = highlight_color
		rim_box.border_width_top = 1
		rim_box.corner_radius_top_left = maxi(1, CORNER_RADIUS - 1)
		rim_box.corner_radius_top_right = maxi(1, CORNER_RADIUS - 1)
		rim_box.anti_aliasing = true
		draw_style_box(rim_box, inset_rect)

	# 4. Centered 14px bold caption.
	if not _caption.is_empty():
		var ascent := _font.get_ascent(FONT_SIZE)
		var descent := _font.get_descent(FONT_SIZE)
		var baseline_y := face_rect.position.y + (face_rect.size.y + ascent - descent) * 0.5
		draw_string(
			_font,
			Vector2(0.0, baseline_y),
			_caption,
			HORIZONTAL_ALIGNMENT_CENTER,
			face_rect.size.x,
			FONT_SIZE,
			text_color
		)


func _ensure_font() -> void:
	if _font == null:
		_font = FontVariation.new()
		_font.variation_embolden = EMBOLDEN
	_refresh_font_base()


func _refresh_font_base() -> void:
	if _font == null:
		return
	var base: Font = get_theme_default_font()
	if base == null:
		base = ThemeDB.fallback_font
	if _font.base_font != base:
		_font.base_font = base
