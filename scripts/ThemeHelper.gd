class_name ThemeHelper
extends RefCounted

static var _cached_font: SystemFont = null
static var _cached_theme: Theme = null


static func get_chinese_font() -> SystemFont:
	if _cached_font != null:
		return _cached_font
	var font := SystemFont.new()
	font.font_names = PackedStringArray([
		"PingFang SC",
		"Hiragino Sans GB",
		"Microsoft YaHei",
		"Noto Sans CJK SC",
		"WenQuanYi Micro Hei",
		"Sans-Serif",
	])
	# The macOS collection may resolve PingFang SC to a face missing
	# simplified glyphs. Family preferences alone do not fill those holes.
	if OS.get_name() == "macOS":
		var available := OS.get_system_fonts()
		for name_ in ["Hiragino Sans GB", "Arial Unicode MS"]:
			if name_ not in available:
				continue
			var alt := SystemFont.new()
			alt.font_names = PackedStringArray([name_])
			font.fallbacks = font.fallbacks + [alt]
	font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	font.multichannel_signed_distance_field = false
	_cached_font = font
	return _cached_font


static func make_panel_style(
	bg_color: Color,
	border_color: Color = Color(0.86, 0.89, 0.94, 0.9),
	radius: int = 12,
	border_width: int = 1,
	margin_h: int = 12,
	margin_v: int = 10
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.border_color = border_color
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin_h
	sb.content_margin_right = margin_h
	sb.content_margin_top = margin_v
	sb.content_margin_bottom = margin_v
	sb.shadow_color = Color(0.15, 0.20, 0.30, 0.08)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 2)
	return sb


static func make_button_style(bg_color: Color, border_color: Color, radius: int = 9) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.border_color = border_color
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


static func make_bar_style(color: Color, radius: int = 5) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(radius)
	return sb


static func get_global_theme() -> Theme:
	if _cached_theme != null:
		return _cached_theme

	var theme := Theme.new()
	var font := get_chinese_font()
	theme.default_font = font
	theme.default_font_size = 14

	# Labels
	theme.set_color("font_color", "Label", Color(0.18, 0.21, 0.28, 1.0))

	# RichTextLabel
	theme.set_color("default_color", "RichTextLabel", Color(0.20, 0.23, 0.30, 1.0))

	# PanelContainer
	theme.set_stylebox(
		"panel",
		"PanelContainer",
		make_panel_style(Color(0.99, 0.99, 1.0, 0.90), Color(0.82, 0.87, 0.94, 0.95), 14, 1, 12, 10)
	)

	# Buttons (Blue Archive clean sky-blue accent style)
	theme.set_stylebox("normal", "Button", make_button_style(Color(0.95, 0.97, 1.0, 0.98), Color(0.75, 0.83, 0.94, 1.0)))
	theme.set_stylebox("hover", "Button", make_button_style(Color(0.88, 0.94, 1.0, 1.0), Color(0.45, 0.70, 0.96, 1.0)))
	theme.set_stylebox("pressed", "Button", make_button_style(Color(0.78, 0.89, 1.0, 1.0), Color(0.32, 0.60, 0.92, 1.0)))
	theme.set_stylebox("disabled", "Button", make_button_style(Color(0.92, 0.93, 0.95, 0.85), Color(0.84, 0.86, 0.89, 0.9)))
	theme.set_color("font_color", "Button", Color(0.16, 0.22, 0.32, 1.0))
	theme.set_color("font_hover_color", "Button", Color(0.10, 0.28, 0.52, 1.0))
	theme.set_color("font_pressed_color", "Button", Color(0.08, 0.22, 0.45, 1.0))
	theme.set_color("font_disabled_color", "Button", Color(0.55, 0.58, 0.64, 1.0))

	# LineEdit
	var le_normal := make_button_style(Color(1.0, 1.0, 1.0, 0.98), Color(0.76, 0.82, 0.90, 1.0), 10)
	le_normal.content_margin_top = 8
	le_normal.content_margin_bottom = 8
	var le_focus := make_button_style(Color(1.0, 1.0, 1.0, 1.0), Color(0.32, 0.66, 0.98, 1.0), 10)
	le_focus.set_border_width_all(2)
	le_focus.content_margin_top = 8
	le_focus.content_margin_bottom = 8
	theme.set_stylebox("normal", "LineEdit", le_normal)
	theme.set_stylebox("focus", "LineEdit", le_focus)
	theme.set_color("font_color", "LineEdit", Color(0.15, 0.18, 0.25, 1.0))
	theme.set_color("font_placeholder_color", "LineEdit", Color(0.54, 0.59, 0.67, 1.0))
	theme.set_color("caret_color", "LineEdit", Color(0.20, 0.55, 0.95, 1.0))

	# ProgressBar
	theme.set_stylebox("background", "ProgressBar", make_bar_style(Color(0.88, 0.91, 0.95, 0.95), 5))
	theme.set_stylebox("fill", "ProgressBar", make_bar_style(Color(0.35, 0.72, 0.96, 1.0), 5))

	_cached_theme = theme
	return _cached_theme
