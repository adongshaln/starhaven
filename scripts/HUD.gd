class_name HUD
extends CanvasLayer

## Street, lobby and home controls share the town's stationery and miniature
## library. Residents, tasks and room presets stay in their original simulation.

signal user_prompt_submitted(text: String)
signal speed_toggled(new_speed: float)
signal api_config_saved(base_url: String, api_key: String, model: String)
signal api_config_cleared()
signal modal_visibility_changed(is_open: bool)
signal furniture_action_requested(furniture_id: String, action_name: String)
signal guest_toggle_requested()
signal camera_reset_requested()
signal time_preset_cycle_requested()
signal negotiation_choice_selected(agent_id: String, choice_id: String)
signal primary_resident_switch_requested(character_id: String)
signal guest_resident_toggle_requested(character_id: String)
signal theme_preset_requested(preset_id: String)
signal zone_furniture_selected(zone_id: String, item_id: String)
signal district_switch_requested(district_id: String)
signal back_to_district_requested()
signal direct_to_street_requested()
signal lobby_door_pin_clicked(door_id: String)
signal building_pin_clicked(building_id: String)
signal enter_space_requested(space_id: String)
signal resident_locate_requested(character_id: String)
signal resident_invite_to_space_requested(character_id: String)
signal weather_cycle_requested()
signal music_toggle_requested()
signal town_event_banner_clicked(space_id: String, building_id: String)

const U=preload("res://scripts/settlement/ui/Breeze.gd")
const STREET_ACTION := U.IRIS
const STREET_LINE := U.LINE
const STREET_INK := U.INK
const STREET_NOTE := U.MUTED
var streets:=preload("res://scripts/ui/StreetKit.gd").new()
const PRIMARY_AGENT_ID := "primary"

const VIEWPORT_MARGIN_X := 18.0
const VIEWPORT_MARGIN_TOP := 66.0
const VIEWPORT_MARGIN_BOTTOM := 76.0
const DISTRICT_NAV_LABELS: Dictionary = {
	"district_residential": "暖阳住宅区",
	"district_commercial": "商业区",
	"district_academy": "学园区",
}
const TRANSITION_IRIS_SHADER_CODE: String = """
shader_type canvas_item;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform vec2 center_uv = vec2(0.5, 0.5);
uniform float aspect = 1.6;
uniform vec4 veil_color : source_color = vec4(0.945, 0.922, 0.882, 1.0);
uniform vec4 rim_color : source_color = vec4(0.867, 0.827, 0.773, 1.0);

void fragment() {
	if (progress <= 0.005) {
		COLOR = vec4(veil_color.rgb, 0.0);
	} else if (progress >= 0.995) {
		COLOR = vec4(veil_color.rgb, 1.0);
	} else {
		vec2 diff = UV - center_uv;
		diff.x *= max(aspect, 0.25);
		float d = length(diff);
		float max_r = max(aspect, 1.0) * 1.15 + 0.35;
		float feather = 0.16;
		float radius = mix(max_r, -feather * 1.15, progress);
		float mask = smoothstep(radius - feather, radius + feather, d);
		float rim_band = smoothstep(radius - feather * 1.15, radius, d) * (1.0 - smoothstep(radius, radius + feather * 1.25, d));
		vec3 col = mix(veil_color.rgb, rim_color.rgb, rim_band * 0.65);
		COLOR = vec4(col, clamp(mask, 0.0, 1.0));
	}
}
"""

var root_ctrl: Control
var world_district_bar: PanelContainer
var event_banner_btn: Button
var town_toast_card: PanelContainer
var town_toast_label: Label
var _town_toast_tween: Tween
var _event_venue_space_id: String = ""
var _event_venue_building_id: String = ""
var _world_view: bool = false
var _top_left_island: PanelContainer
var _top_right_stack: VBoxContainer
var back_to_district_btn: Button
var direct_to_street_btn: Button
var building_pin_layer: Control
var lobby_door_pin_layer: Control
var unit_picker_overlay: ColorRect
var unit_picker_card: PanelContainer
var transition_veil: ColorRect
var transition_caption_label: Label
var _transition_caption_capsule: PanelContainer = null
var _transition_shader_mat: ShaderMaterial = null
var _transition_progress: float = 0.0
var _transition_center_uv: Vector2 = Vector2(0.5, 0.5)
var _veil_tween: Tween = null
var _district_buttons: Dictionary[String, Button] = {}
var _active_district_button_id: String = ""
var _district_hint: PanelContainer
var _lobby_hint: PanelContainer
var _building_pins: Dictionary[String, Button] = {}
var _lobby_door_pins: Dictionary[String, Button] = {}
var _lobby_hovered_door_id: String = ""
var _unit_picker_title: Label
var _unit_picker_list: VBoxContainer
var _unit_picker_scroll: ScrollContainer
var _unit_picker_origin: Vector2 = Vector2.ZERO
var _room_status_controls: Array[Control] = []
var _room_action_strip: PanelContainer
var _room_prompt_island: PanelContainer
var _room_stats: HBoxContainer
var _roster_title: Label
var _district_view: bool = false
var _lobby_view: bool = false
var _room_has_parent_lobby: bool = false
var _room_parent_building_name: String = ""
var _empty_room: bool = false

# Multi-agent 2D floating rounded speech bubble pool (indexed by agent_id)
var bubble_layer: Control
var _bubble_pool: Dictionary = {}  # agent_id (String) -> BubbleEntry

# Legacy single-agent references kept synced to the "primary" bubble entry
var bubble_holder: Control
var bubble_card: PanelContainer
var bubble_emotion_lbl: Label
var bubble_text_lbl: Label
var bubble_tail: Control
var _bubble_tween: Tween
var _bubble_screen_pos := Vector2(480.0, 320.0)
var _bubble_pos_initialized: bool = false
var _last_bubble_msg: String = ""

# Furniture frosted-glass quick-action capsule popup widgets
var furniture_popup_overlay: Control
var furniture_popup_card: PanelContainer
var furniture_popup_title: Label
var furniture_popup_actions_host: VBoxContainer
var _popup_furniture_id: String = ""
var _popup_open: bool = false
var _popup_tween: Tween

# Top-Left Island widgets
var _current_day: int = 1
var day_label: Label
var clock_btn: Button
var clock_label: Label
var weather_btn: Button
var speed_btn: Button
var music_btn: Button
var room_name_label: Label

# Top-Right Island widgets
var focus_agent_dot: CircleDot
var focus_agent_label: Label
var current_emotion_label: Label
var affinity_badge: PanelContainer
var affinity_label: Label
var _affinity_tween: Tween
var mode_dot: CircleDot
var mode_label: Label  # Kept hidden in tree for backward compatibility + tooltip source
var api_btn: Button

var energy_bar: ProgressBar
var energy_val: Label
var hunger_bar: ProgressBar
var hunger_val: Label
var mood_bar: ProgressBar
var mood_val: Label
var stress_bar: ProgressBar
var stress_val: Label
var social_bar: ProgressBar
var social_val: Label
var _stress_normal_fill: StyleBoxFlat
var _stress_high_fill: StyleBoxFlat

# Ultra-thin current action mini-bar under Top-Right Island
var current_action_label: Label
var action_progress_bar: ProgressBar

# Right-Edge Collapsible Drawer Rail & Floating Drawers
var roster_drawer_btn: Button
var decor_drawer_btn: Button
var schedule_drawer_btn: Button
var log_drawer_btn: Button
var log_unread_dot: CircleDot
var diary_drawer_btn: Button
var diary_unread_dot: CircleDot
var overview_reset_btn: Button
var roster_drawer_card: PanelContainer
var decor_drawer_card: PanelContainer
var schedule_drawer_card: PanelContainer
var log_drawer_card: PanelContainer
var diary_drawer_card: PanelContainer
var roster_summary_label: Label
var roster_list_box: VBoxContainer
var decor_list_box: VBoxContainer
var schedule_list_box: VBoxContainer
var log_rtl: RichTextLabel
var diary_header_label: Label
var diary_list_box: VBoxContainer

var _active_drawer: String = ""  # "" | "roster" | "decor" | "schedule" | "log" | "diary"
var _drawer_tween: Tween
var _overview_btn_tween: Tween
var _is_camera_zoomed: bool = false
var _has_unread_log: bool = false
var _has_unread_diary: bool = false
var _schedule_count: int = 0

# Bottom Centered Floating Island + Collapsible Quick-Command Popover + Non-Modal Negotiation Bar
var guest_toggle_btn: Button
var prompt_input: LineEdit
var send_btn: Button
var quick_toggle_btn: Button
var quick_popover_card: PanelContainer
var quick_buttons: Array[Button] = []
var _quick_popover_open: bool = false
var _quick_popover_tween: Tween
var _guest_present: bool = false

var negotiation_card: PanelContainer
var negotiation_prompt_lbl: Label
var negotiation_btn_box: HBoxContainer
var _negotiation_agent_id: String = ""
var _negotiation_tween: Tween

# API modal widgets
var modal_backdrop: ColorRect
var url_input: LineEdit
var key_input: LineEdit
var model_input: LineEdit

var _current_speed: float = 1.0
var _log_lines: Array[String] = []
var _is_thinking: bool = false
var _pulse_time: float = 0.0


class SlantedAccent extends Control:
	var accent_color: Color = Color("#128AFA")
	var slant_px: float = 5.0

	func _init(col: Color = Color("#128AFA"), sz: Vector2 = Vector2(10, 16), slant: float = 4.0) -> void:
		accent_color = col
		slant_px = slant
		custom_minimum_size = sz
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var pts := PackedVector2Array([
			Vector2(slant_px, 0.0),
			Vector2(w, 0.0),
			Vector2(w - slant_px, h),
			Vector2(0.0, h),
		])
		draw_colored_polygon(pts, accent_color)


class CircleDot extends Control:
	var color: Color = Color("#128AFA"):
		set(value):
			color = value
			queue_redraw()
	var ring_color: Color = Color(1.0, 1.0, 1.0, 0.0)

	func _init(col: Color = Color("#128AFA"), diameter: float = 8.0, stop_mouse: bool = false) -> void:
		color = col
		custom_minimum_size = Vector2(diameter, diameter)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_STOP if stop_mouse else Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var center := size * 0.5
		var radius := minf(size.x, size.y) * 0.5
		if ring_color.a > 0.01:
			draw_circle(center, radius, ring_color)
			draw_circle(center, maxf(1.0, radius - 1.2), color)
		else:
			draw_circle(center, radius, color)


class BubbleTail extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(18, 9)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var cx := size.x * 0.5
		var border_pts := PackedVector2Array([
			Vector2(cx - 8.5, 0.0),
			Vector2(cx + 8.5, 0.0),
			Vector2(cx, 8.5),
		])
		var fill_pts := PackedVector2Array([
			Vector2(cx - 6.5, -1.0),
			Vector2(cx + 6.5, -1.0),
			Vector2(cx, 6.2),
		])
		draw_colored_polygon(border_pts, Color("#B6DCF8"))
		draw_colored_polygon(fill_pts, Color(1.0, 1.0, 1.0, 0.96))


class BubbleEntry extends RefCounted:
	var agent_id: String = ""
	var holder: Control = null
	var vstack: VBoxContainer = null
	var card: PanelContainer = null
	var emotion_lbl: Label = null
	var text_lbl: Label = null
	var tail: Control = null
	var pop_tween: Tween = null
	var screen_pos: Vector2 = Vector2(480.0, 320.0)
	var target_pos: Vector2 = Vector2(480.0, 320.0)
	var pos_initialized: bool = false
	var last_msg: String = ""
	var last_size: Vector2 = Vector2.ZERO
	var is_visible_on_screen: bool = false


func _ready() -> void:
	name = "HUD"
	layer = 10

	root_ctrl = Control.new()
	root_ctrl.name = "HUDRoot"
	root_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.theme = U.theme()
	add_child(root_ctrl)
	streets.setup(self)

	# Layer order: 2D speech bubbles -> navigation -> drawers & popovers -> furniture popup -> API modal
	_build_floating_bubble()
	building_pin_layer = Control.new()
	building_pin_layer.name = "BuildingPinLayer"
	building_pin_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	building_pin_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	building_pin_layer.hide()
	root_ctrl.add_child(building_pin_layer)

	lobby_door_pin_layer = Control.new()
	lobby_door_pin_layer.name = "LobbyDoorPinLayer"
	lobby_door_pin_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lobby_door_pin_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lobby_door_pin_layer.hide()
	root_ctrl.add_child(lobby_door_pin_layer)

	_build_top_left_island()
	_build_top_right_island()
	_build_world_navigation()
	_build_town_notifications()
	_build_right_edge_drawers()
	_build_bottom_island()
	_build_furniture_popup()
	_build_unit_picker()
	_build_api_modal()
	_build_transition_veil()


func _exit_tree() -> void:
	for tw: Tween in [_veil_tween, _town_toast_tween, _drawer_tween, _overview_btn_tween,
			_quick_popover_tween, _negotiation_tween, _popup_tween, _affinity_tween]:
		if tw != null and tw.is_valid():
			tw.kill()
	_veil_tween = null
	_town_toast_tween = null
	_drawer_tween = null
	_overview_btn_tween = null
	_quick_popover_tween = null
	_negotiation_tween = null
	_popup_tween = null
	_affinity_tween = null
	for entry_var: Variant in _bubble_pool.values():
		if entry_var is BubbleEntry:
			var entry: BubbleEntry = entry_var as BubbleEntry
			if entry.pop_tween != null and entry.pop_tween.is_valid():
				entry.pop_tween.kill()
			entry.pop_tween = null


func _build_transition_veil() -> void:
	transition_veil = ColorRect.new()
	transition_veil.name = "TransitionVeil"
	transition_veil.color = Color("#F1EBE1")
	transition_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var iris_shader: Shader = Shader.new()
	iris_shader.code = TRANSITION_IRIS_SHADER_CODE
	_transition_shader_mat = ShaderMaterial.new()
	_transition_shader_mat.shader = iris_shader
	_transition_shader_mat.set_shader_parameter("progress", 0.0)
	_transition_shader_mat.set_shader_parameter("center_uv", _transition_center_uv)
	_transition_shader_mat.set_shader_parameter("aspect", 1.6)
	_transition_shader_mat.set_shader_parameter("veil_color", Color("#F1EBE1"))
	_transition_shader_mat.set_shader_parameter("rim_color", Color("#DDD3C5"))
	transition_veil.material = _transition_shader_mat
	root_ctrl.add_child(transition_veil)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	transition_veil.add_child(center)

	var capsule: PanelContainer = PanelContainer.new()
	_transition_caption_capsule = capsule
	capsule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	capsule.add_theme_stylebox_override("panel", _make_capsule_style(Color("#FFFCF6"), Color("#DED0BE"), 20, 19, 9))
	center.add_child(capsule)
	transition_caption_label = Label.new()
	transition_caption_label.add_theme_color_override("font_color", STREET_INK)
	capsule.add_child(transition_caption_label)
	root_ctrl.resized.connect(_sync_transition_shader_aspect)
	_sync_transition_shader_aspect()
	set_transition_veil_alpha(0.0)


func _sync_transition_shader_aspect() -> void:
	if _transition_shader_mat == null:
		return
	var aspect: float = 1.6
	var sz: Vector2 = root_ctrl.size if root_ctrl != null else Vector2.ZERO
	if sz.x <= 1.0 or sz.y <= 1.0:
		var vp: Viewport = get_viewport()
		if vp != null:
			sz = vp.get_visible_rect().size
	if sz.x > 1.0 and sz.y > 1.0:
		aspect = sz.x / sz.y
	_transition_shader_mat.set_shader_parameter("aspect", aspect)


func set_transition_center_uv(uv: Vector2) -> void:
	_transition_center_uv = Vector2(clampf(uv.x, 0.06, 0.94), clampf(uv.y, 0.06, 0.94))
	if _transition_shader_mat != null:
		_transition_shader_mat.set_shader_parameter("center_uv", _transition_center_uv)
		_sync_transition_shader_aspect()


func get_transition_center_uv() -> Vector2:
	return _transition_center_uv


func get_transition_progress() -> float:
	return _transition_progress


func has_radial_transition_shader() -> bool:
	return transition_veil != null and transition_veil.material is ShaderMaterial


func set_transition_veil_alpha(alpha: float, caption: String = "") -> void:
	if _veil_tween != null:
		_veil_tween.kill()
		_veil_tween = null
	transition_caption_label.text = caption
	_apply_transition_veil_alpha(alpha)


func fade_transition_veil(
	target_alpha: float,
	duration: float,
	caption: String = "",
	center_uv: Vector2 = Vector2(-1.0, -1.0)
) -> Tween:
	if center_uv.x >= 0.0 and center_uv.y >= 0.0:
		set_transition_center_uv(center_uv)
	var end_alpha: float = clampf(target_alpha, 0.0, 1.0)
	var text: String = transition_caption_label.text if caption.is_empty() and end_alpha <= 0.01 else caption
	var start_alpha: float = _transition_progress
	set_transition_veil_alpha(start_alpha, text)
	if duration <= 0.0 or not is_inside_tree():
		_apply_transition_veil_alpha(end_alpha)
		return null
	_veil_tween = create_tween().set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_IN_OUT)
	_veil_tween.tween_method(_apply_transition_veil_alpha, start_alpha, end_alpha, duration)
	_veil_tween.finished.connect(func() -> void: _veil_tween = null)
	return _veil_tween


func is_transition_veil_active() -> bool:
	return transition_veil.visible


func _apply_transition_veil_alpha(alpha: float) -> void:
	var clamped: float = clampf(alpha, 0.0, 1.0)
	_transition_progress = clamped
	if _transition_shader_mat != null:
		_sync_transition_shader_aspect()
		_transition_shader_mat.set_shader_parameter("progress", clamped)
		transition_veil.modulate.a = 1.0
	else:
		transition_veil.modulate.a = clamped
	var active: bool = clamped > 0.01
	transition_veil.visible = active
	transition_veil.mouse_filter = Control.MOUSE_FILTER_STOP if active else Control.MOUSE_FILTER_IGNORE
	var show_caption: bool = active and not transition_caption_label.text.is_empty()
	transition_caption_label.visible = show_caption
	if _transition_caption_capsule != null:
		_transition_caption_capsule.visible = show_caption
		_transition_caption_capsule.modulate.a = clampf((clamped - 0.22) / 0.48, 0.0, 1.0) if show_caption else 0.0
	else:
		transition_caption_label.get_parent().visible = show_caption


func _process(delta: float) -> void:
	_pulse_time += delta
	if mode_dot != null:
		mode_dot.modulate.a = 0.72 + 0.28 * (0.5 + 0.5 * sin(_pulse_time * 2.8))


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_ev: InputEventKey = event as InputEventKey
	if not key_ev.pressed or key_ev.echo or key_ev.keycode != KEY_ESCAPE:
		return

	var vp: Viewport = get_viewport()
	if modal_backdrop != null and modal_backdrop.visible:
		close_api_modal()
		if vp != null:
			vp.set_input_as_handled()
		return
	if is_unit_picker_open():
		hide_unit_picker()
		if vp != null:
			vp.set_input_as_handled()
		return
	if is_furniture_popup_open():
		hide_furniture_popup()
		if vp != null:
			vp.set_input_as_handled()
		return
	if is_any_drawer_open():
		close_all_drawers()
		if vp != null:
			vp.set_input_as_handled()
		return


# =============================================================================
# Street stationery helpers
# =============================================================================
func _paper_style(radius: int = 20, pad_h: int = 12, pad_v: int = 6, alpha: float = 0.82) -> StyleBoxFlat:
	return U.frame(Color(U.PAPER,minf(alpha+.114,.983)),pad_h,pad_v,maxi(22,radius),Color(U.PAPER,.89),6)

func _make_capsule_style(
	bg_color: Color,
	border_color: Color,
	radius: int = 16,
	pad_h: int = 12,
	pad_v: int = 5
) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.border_color = border_color
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


func _navigation_button(btn: Button, active: bool = false, radius: int = 16, pad_h: int = 10, pad_v: int = 5) -> void:
	if btn!=null:streets.apply_button(btn,active,radius,pad_h,pad_v)

func _add_thin_vdivider(parent: HBoxContainer, h: float = 18.0) -> void:
	var div := ColorRect.new()
	div.custom_minimum_size = Vector2(1.0, h)
	div.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	div.color = Color(0.72, 0.78, 0.86, 0.55)
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(div)


# =============================================================================
# Multi-Agent 2D Floating Speech Bubble Pool (Full-Viewport Clamped)
# =============================================================================
func _build_floating_bubble() -> void:
	bubble_layer = Control.new()
	bubble_layer.name = "FloatingBubblePoolLayer"
	bubble_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bubble_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(bubble_layer)

	# Pre-warm the "primary" agent bubble for full backward compatibility
	_get_or_create_bubble(PRIMARY_AGENT_ID)


func _create_bubble_entry(agent_id: String) -> BubbleEntry:
	var entry: BubbleEntry = BubbleEntry.new()
	entry.agent_id = agent_id

	var holder: Control = Control.new()
	holder.name = "FloatingSpeechBubble_%s" % agent_id
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.visible = false
	holder.position = entry.screen_pos
	bubble_layer.add_child(holder)

	var vstack: VBoxContainer = VBoxContainer.new()
	vstack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vstack.add_theme_constant_override("separation", 0)
	vstack.alignment = BoxContainer.ALIGNMENT_CENTER
	holder.add_child(vstack)

	var card: PanelContainer = PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var card_style: StyleBoxFlat = StyleBoxFlat.new()
	card_style.bg_color = Color(1.0, 1.0, 1.0, 0.95)
	card_style.border_color = STREET_LINE
	card_style.set_border_width_all(2)
	card_style.set_corner_radius_all(16)
	card_style.content_margin_left = 13
	card_style.content_margin_right = 13
	card_style.content_margin_top = 8
	card_style.content_margin_bottom = 8
	card_style.shadow_color = Color(0.06, 0.11, 0.22, 0.18)
	card_style.shadow_size = 12
	card_style.shadow_offset = Vector2(0, 4)
	card.add_theme_stylebox_override("panel", card_style)
	vstack.add_child(card)

	var content_row: HBoxContainer = HBoxContainer.new()
	content_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content_row.add_theme_constant_override("separation", 8)
	content_row.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(content_row)

	# Emotion pill badge
	var badge: PanelContainer = PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var badge_style: StyleBoxFlat = StyleBoxFlat.new()
	badge_style.bg_color = Color("#E8F4FF")
	badge_style.border_color = Color("#C2E1FB")
	badge_style.set_border_width_all(1)
	badge_style.set_corner_radius_all(9)
	badge_style.content_margin_left = 7
	badge_style.content_margin_right = 7
	badge_style.content_margin_top = 2
	badge_style.content_margin_bottom = 2
	badge.add_theme_stylebox_override("panel", badge_style)
	content_row.add_child(badge)

	var emo_lbl: Label = Label.new()
	emo_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	emo_lbl.text = "(≧▽≦)"
	emo_lbl.add_theme_font_size_override("font_size", 12)
	emo_lbl.add_theme_color_override("font_color", STREET_ACTION)
	badge.add_child(emo_lbl)

	# Clear deep-navy speech body text
	var txt_lbl: Label = Label.new()
	txt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	txt_lbl.text = "早安~ 今天要安排什么计划呢？"
	txt_lbl.add_theme_font_size_override("font_size", 13)
	txt_lbl.add_theme_color_override("font_color", STREET_INK)
	txt_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	txt_lbl.custom_minimum_size = Vector2(0, 0)
	content_row.add_child(txt_lbl)

	# Centered speech pointer tail below card
	var tail_center: CenterContainer = CenterContainer.new()
	tail_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vstack.add_child(tail_center)
	var tail_ctrl: Control = BubbleTail.new()
	tail_center.add_child(tail_ctrl)

	entry.holder = holder
	entry.vstack = vstack
	entry.card = card
	entry.emotion_lbl = emo_lbl
	entry.text_lbl = txt_lbl
	entry.tail = tail_ctrl
	return entry


func _normalize_agent_id(agent_id: String) -> String:
	var key: String = agent_id.strip_edges()
	return PRIMARY_AGENT_ID if key.is_empty() else key


func _get_or_create_bubble(agent_id: String) -> BubbleEntry:
	if bubble_layer == null:
		return null
	var key: String = _normalize_agent_id(agent_id)
	if _bubble_pool.has(key):
		var raw: Variant = _bubble_pool[key]
		if raw is BubbleEntry:
			var existing: BubbleEntry = raw as BubbleEntry
			if existing.holder != null and is_instance_valid(existing.holder):
				return existing
	var created: BubbleEntry = _create_bubble_entry(key)
	_bubble_pool[key] = created
	if key == PRIMARY_AGENT_ID:
		_sync_primary_bubble_refs(created)
	return created


func _sync_primary_bubble_refs(entry: BubbleEntry) -> void:
	if entry == null:
		bubble_holder = null
		bubble_card = null
		bubble_emotion_lbl = null
		bubble_text_lbl = null
		bubble_tail = null
		_bubble_tween = null
		_bubble_pos_initialized = false
		_last_bubble_msg = ""
		return
	bubble_holder = entry.holder
	bubble_card = entry.card
	bubble_emotion_lbl = entry.emotion_lbl
	bubble_text_lbl = entry.text_lbl
	bubble_tail = entry.tail
	_bubble_tween = entry.pop_tween
	_bubble_screen_pos = entry.screen_pos
	_bubble_pos_initialized = entry.pos_initialized
	_last_bubble_msg = entry.last_msg


func set_agent_bubble(agent_id: String, text: String, emotion: String) -> void:
	var entry: BubbleEntry = _get_or_create_bubble(agent_id)
	if entry == null or entry.emotion_lbl == null or entry.text_lbl == null:
		return

	entry.emotion_lbl.text = ChibiAgent.emotion_to_kaomoji(emotion)
	var clean: String = text.strip_edges()
	entry.text_lbl.text = clean
	entry.text_lbl.visible = not clean.is_empty()
	if clean.length() > 18:
		entry.text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		entry.text_lbl.custom_minimum_size = Vector2(240.0, 0.0)
	else:
		entry.text_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
		entry.text_lbl.custom_minimum_size = Vector2(0.0, 0.0)

	if clean != entry.last_msg:
		entry.last_msg = clean
		_play_entry_bubble_pop(entry)

	if entry.agent_id == PRIMARY_AGENT_ID:
		_sync_primary_bubble_refs(entry)


func _play_entry_bubble_pop(entry: BubbleEntry) -> void:
	if entry == null or entry.holder == null or not is_instance_valid(entry.holder):
		return
	if entry.pop_tween != null and entry.pop_tween.is_valid():
		entry.pop_tween.kill()
	entry.holder.scale = Vector2(0.84, 0.84)
	if not is_inside_tree():
		entry.holder.scale = Vector2.ONE
		return
	var tw: Tween = create_tween()
	tw.set_trans(Tween.TRANS_BACK)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(entry.holder, "scale", Vector2.ONE, 0.24)
	entry.pop_tween = tw


func update_agent_bubble_position(agent_id: String, cam: Camera3D, anchor_world_pos: Vector3, delta: float, require_in_frustum: bool = false) -> void:
	if cam == null:
		return
	var entry: BubbleEntry = _get_or_create_bubble(agent_id)
	if entry == null or entry.holder == null or entry.vstack == null:
		return

	if cam.is_position_behind(anchor_world_pos) or (require_in_frustum and not cam.is_position_in_frustum(anchor_world_pos)):
		entry.holder.visible = false
		entry.is_visible_on_screen = false
		return

	entry.holder.visible = true
	entry.is_visible_on_screen = true
	var proj: Vector2 = cam.unproject_position(anchor_world_pos)
	var bsize: Vector2 = entry.vstack.get_combined_minimum_size()
	entry.holder.size = bsize
	entry.holder.pivot_offset = Vector2(bsize.x * 0.5, bsize.y)
	entry.last_size = bsize

	var vp: Viewport = get_viewport()
	var vp_size: Vector2 = vp.get_visible_rect().size if vp != null else Vector2(1280.0, 800.0)
	var target_x: float = proj.x - bsize.x * 0.5
	var target_y: float = proj.y - bsize.y - 12.0

	# Full-viewport bounds with clean margins avoiding floating top & bottom islands
	var min_x: float = VIEWPORT_MARGIN_X
	var max_x: float = maxf(min_x, vp_size.x - VIEWPORT_MARGIN_X - bsize.x)
	var min_y: float = VIEWPORT_MARGIN_TOP
	var max_y: float = maxf(min_y, vp_size.y - VIEWPORT_MARGIN_BOTTOM - bsize.y)
	target_x = clampf(target_x, min_x, max_x)
	target_y = clampf(target_y, min_y, max_y)

	# Deterministic multi-pass anti-overlap nudge so multi-agent bubbles stay readable
	var higher_priority: Array[BubbleEntry] = []
	for other_key: Variant in _bubble_pool:
		var other_id: String = String(other_key)
		if other_id == entry.agent_id or entry.agent_id <= other_id:
			continue
		var raw_other: Variant = _bubble_pool[other_key]
		if not (raw_other is BubbleEntry):
			continue
		var other: BubbleEntry = raw_other as BubbleEntry
		if not other.pos_initialized or not other.is_visible_on_screen:
			continue
		if other.holder == null or not is_instance_valid(other.holder) or not other.holder.visible:
			continue
		higher_priority.append(other)

	if not higher_priority.is_empty():
		var candidate_rect: Rect2 = Rect2(Vector2(target_x, target_y), bsize).grow(6.0)
		for _pass_idx: int in range(4):
			var moved: bool = false
			for other: BubbleEntry in higher_priority:
				var ref_pos: Vector2 = other.target_pos
				var other_size: Vector2 = other.last_size
				if other_size.x <= 1.0 or other_size.y <= 1.0:
					other_size = other.holder.size
				var other_rect: Rect2 = Rect2(ref_pos, other_size).grow(6.0)
				if candidate_rect.intersects(other_rect):
					var lifted_y: float = ref_pos.y - bsize.y - 10.0
					if lifted_y >= min_y:
						target_y = lifted_y
					else:
						var below_y: float = ref_pos.y + other_size.y + 10.0
						if below_y <= max_y:
							target_y = below_y
						else:
							var shift_right: float = ref_pos.x + other_size.x + 12.0
							var shift_left: float = ref_pos.x - bsize.x - 12.0
							if shift_right <= max_x:
								target_x = shift_right
							elif shift_left >= min_x:
								target_x = shift_left
							target_y = clampf(lifted_y, min_y, max_y)
					candidate_rect = Rect2(Vector2(target_x, target_y), bsize).grow(6.0)
					moved = true
			if not moved:
				break

	var target: Vector2 = Vector2(target_x, target_y)
	entry.target_pos = target
	if not entry.pos_initialized or entry.screen_pos.distance_to(target) > 260.0:
		entry.screen_pos = target
		entry.pos_initialized = true
	else:
		entry.screen_pos = entry.screen_pos.lerp(target, clampf(delta * 16.0, 0.0, 1.0))

	entry.holder.position = entry.screen_pos
	if entry.agent_id == PRIMARY_AGENT_ID:
		_sync_primary_bubble_refs(entry)


func remove_agent_bubble(agent_id: String) -> void:
	var key: String = agent_id.strip_edges()
	if key.is_empty() or not _bubble_pool.has(key):
		return
	var raw: Variant = _bubble_pool[key]
	_bubble_pool.erase(key)
	if raw is BubbleEntry:
		var entry: BubbleEntry = raw as BubbleEntry
		if entry.pop_tween != null and entry.pop_tween.is_valid():
			entry.pop_tween.kill()
		if entry.holder != null and is_instance_valid(entry.holder):
			entry.holder.queue_free()
	if key == PRIMARY_AGENT_ID:
		_sync_primary_bubble_refs(null)


func set_agent_bubble_opacity(agent_id: String, opacity: float) -> void:
	var entry: BubbleEntry = _bubble_pool.get(agent_id)
	if entry != null:
		entry.holder.modulate.a = opacity


func set_floating_bubble(text: String, emotion: String) -> void:
	set_agent_bubble(PRIMARY_AGENT_ID, text, emotion)


func update_floating_bubble_position(cam: Camera3D, anchor_world_pos: Vector3, delta: float) -> void:
	update_agent_bubble_position(PRIMARY_AGENT_ID, cam, anchor_world_pos, delta)


# =============================================================================
# Island 1: Top-Left Floating Capsule (Clock + Speed + Room Nameplate)
# =============================================================================
func _build_top_left_island() -> void:
	streets.clock()

func update_weather_badge(weather_id: String, _icon: String, display_name: String, hint: String = "") -> void:
	var short_names: Dictionary = {"sunny": "晴朗", "cloudy": "多云", "rainy": "细雨", "sakura": "落樱"}
	weather_btn.text=short_names.get(weather_id,display_name)
	weather_btn.tooltip_text=(hint if not hint.is_empty() else display_name)+"　·　切换天气"
	streets.climate_icon(weather_id,weather_btn.text)

func update_music_badge(muted: bool, track_display_name: String) -> void:
	# Retain the existing state contract. The rendered face uses the turntable.
	music_btn.text = "🔇" if muted else "🎵"
	music_btn.tooltip_text="背景音乐已静音，点此开启" if muted else ("正在播放 "+track_display_name+"　·　点此静音" if track_display_name!="" else "背景音乐　·　点此静音")
	streets.mute(muted)

func _style_weather_or_event_button(button: Button, tint: Color, radius: int, padding: int) -> void:
	var normal: StyleBoxFlat = _make_capsule_style(Color.WHITE.lerp(tint, 0.18), tint, radius, padding, 3)
	normal.bg_color.a = 0.92
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", _make_capsule_style(Color.WHITE.lerp(tint, 0.32), tint, radius, padding, 3))
	button.add_theme_stylebox_override("pressed", _make_capsule_style(Color.WHITE.lerp(tint, 0.50), tint, radius, padding, 3))
	button.add_theme_color_override("font_pressed_color", STREET_INK)


func _apply_speed_btn_style() -> void:
	if speed_btn != null:U.paint(speed_btn,U.IRIS if _current_speed>=2. else U.SUN,15)

func _build_top_right_island() -> void:
	var stack := VBoxContainer.new()
	_top_right_stack = stack
	stack.name = "TopRightStack"
	stack.anchor_left = 1.0
	stack.anchor_right = 1.0
	stack.anchor_top = 0.0
	stack.anchor_bottom = 0.0
	stack.offset_left = -16
	stack.offset_right = -16
	stack.offset_top = 14
	stack.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 6)
	root_ctrl.add_child(stack)

	# Main Top-Right Capsule (40px height)
	var island := PanelContainer.new()
	island.name = "TopRightIsland"
	island.size_flags_horizontal = Control.SIZE_SHRINK_END
	island.custom_minimum_size = Vector2(0, 40)
	island.mouse_filter = Control.MOUSE_FILTER_STOP
	island.add_theme_stylebox_override("panel", _paper_style(20, 12, 4, 0.82))
	stack.add_child(island)

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 7)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	island.add_child(hbox)

	# Focus Character Identity + Emotion Kaomoji + Signed Affinity Badge
	var char_row := HBoxContainer.new()
	char_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	char_row.add_theme_constant_override("separation", 5)
	char_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_child(char_row)

	focus_agent_dot = CircleDot.new(Color("#5B8FF9"), 9.0, false)
	char_row.add_child(focus_agent_dot)

	focus_agent_label = Label.new()
	focus_agent_label.name = "FocusAgentLabel"
	focus_agent_label.text = "亚子"
	focus_agent_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_agent_label.add_theme_font_size_override("font_size", 15)
	focus_agent_label.add_theme_font_override("font",U.bold())
	focus_agent_label.add_theme_color_override("font_color", STREET_INK)
	char_row.add_child(focus_agent_label)

	var emo_badge := PanelContainer.new()
	emo_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	emo_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	emo_badge.add_theme_stylebox_override("panel", _make_capsule_style(Color("#EAF4FF"), Color("#C5E2FA"), 9, 6, 1))
	char_row.add_child(emo_badge)

	current_emotion_label = Label.new()
	current_emotion_label.text = "(≧▽≦)"
	current_emotion_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	current_emotion_label.add_theme_font_size_override("font_size", 11)
	current_emotion_label.add_theme_color_override("font_color", STREET_ACTION)
	emo_badge.add_child(current_emotion_label)

	affinity_badge = PanelContainer.new()
	affinity_badge.name = "AffinityBadge"
	affinity_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	affinity_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	char_row.add_child(affinity_badge)

	affinity_label = Label.new()
	affinity_label.name = "AffinityLabel"
	affinity_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	affinity_label.add_theme_font_size_override("font_size", 11)
	affinity_badge.add_child(affinity_label)
	update_affinity_display(35.0, "friendly", "友好伙伴", 0.0)

	_add_thin_vdivider(hbox, 18.0)

	# Compact 5-Stat Mini Bars (~43px each, single-row uncluttered layout)
	var stats_row := HBoxContainer.new()
	_room_stats = stats_row
	stats_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats_row.add_theme_constant_override("separation", 6)
	stats_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_child(stats_row)

	var e_pair: Array = _create_mini_stat(stats_row, "精力", Color("#2698F5"))
	energy_bar = e_pair[0] as ProgressBar
	energy_val = e_pair[1] as Label

	var h_pair: Array = _create_mini_stat(stats_row, "饱腹", Color("#F59E36"))
	hunger_bar = h_pair[0] as ProgressBar
	hunger_val = h_pair[1] as Label

	var m_pair: Array = _create_mini_stat(stats_row, "心情", Color("#F06D9E"))
	mood_bar = m_pair[0] as ProgressBar
	mood_val = m_pair[1] as Label

	_stress_normal_fill = ThemeHelper.make_bar_style(Color("#8E72E8"), 3)
	_stress_high_fill = ThemeHelper.make_bar_style(Color("#EB4C55"), 3)
	var s_pair: Array = _create_mini_stat(stats_row, "压力", Color("#8E72E8"))
	stress_bar = s_pair[0] as ProgressBar
	stress_val = s_pair[1] as Label

	var soc_pair: Array = _create_mini_stat(stats_row, "社交", Color("#14B8A6"))
	social_bar = soc_pair[0] as ProgressBar
	social_val = soc_pair[1] as Label
	social_bar.value = 70.0
	social_val.text = "70"

	_add_thin_vdivider(hbox, 18.0)
	for control: Control in hbox.get_children():
		_room_status_controls.append(control)

	# 8px LLM Online/Offline Breathing Indicator Dot + Hidden Legacy Label
	mode_dot = CircleDot.new(Color("#F59E0B"), 8.0, true)
	mode_dot.name = "LlmStatusDot"
	mode_dot.tooltip_text = "离线模拟模式"
	hbox.add_child(mode_dot)

	mode_label = Label.new()
	mode_label.name = "LegacyModeLabel"
	mode_label.visible = false
	mode_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mode_label.text = "离线模拟模式"
	hbox.add_child(mode_label)

	# Compact API Settings Button
	api_btn = Button.new()
	api_btn.name = "ApiSettingsButton"
	api_btn.text = "API"
	api_btn.focus_mode = Control.FOCUS_NONE
	api_btn.custom_minimum_size = Vector2(56, 26)
	api_btn.tooltip_text = "LLM API 设置"
	api_btn.add_theme_font_size_override("font_size", 11)
	api_btn.add_theme_stylebox_override("normal", _make_capsule_style(Color("#F3F7FC"), Color("#C6D9ED"), 13, 8, 2))
	api_btn.add_theme_stylebox_override("hover", _make_capsule_style(Color("#E3F0FF"), STREET_ACTION, 13, 8, 2))
	api_btn.add_theme_stylebox_override("pressed", _make_capsule_style(STREET_ACTION, Color("#0E74D8"), 13, 8, 2))
	api_btn.add_theme_color_override("font_color", STREET_INK)
	api_btn.add_theme_color_override("font_hover_color", Color("#1060B5"))
	api_btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	api_btn.pressed.connect(open_api_modal)
	hbox.add_child(api_btn)
	U.paint(api_btn,U.SOFT,14,19)
	api_btn.custom_minimum_size=Vector2(58,33)

	# Subtle Ultra-Thin Action Strip directly under Top-Right Island (~210x24)
	var action_strip := PanelContainer.new()
	_room_action_strip = action_strip
	action_strip.name = "ActionMiniStrip"
	action_strip.size_flags_horizontal = Control.SIZE_SHRINK_END
	action_strip.custom_minimum_size = Vector2(210, 24)
	action_strip.mouse_filter = Control.MOUSE_FILTER_STOP
	action_strip.add_theme_stylebox_override("panel", _paper_style(12, 10, 2, 0.68))
	stack.add_child(action_strip)

	var act_vbox := VBoxContainer.new()
	act_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	act_vbox.add_theme_constant_override("separation", 1)
	action_strip.add_child(act_vbox)

	current_action_label = Label.new()
	current_action_label.name = "CurrentActionLabel"
	current_action_label.text = "自由放松中"
	current_action_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	current_action_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	current_action_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	current_action_label.add_theme_font_size_override("font_size", 11)
	current_action_label.add_theme_color_override("font_color", STREET_INK)
	act_vbox.add_child(current_action_label)

	action_progress_bar = ProgressBar.new()
	action_progress_bar.name = "ActionProgressBar"
	action_progress_bar.min_value = 0.0
	action_progress_bar.max_value = 100.0
	action_progress_bar.value = 0.0
	action_progress_bar.show_percentage = false
	action_progress_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	action_progress_bar.custom_minimum_size = Vector2(190, 3)
	action_progress_bar.add_theme_stylebox_override("background", ThemeHelper.make_bar_style(Color(0.84, 0.89, 0.95, 0.72), 2))
	action_progress_bar.add_theme_stylebox_override("fill", ThemeHelper.make_bar_style(STREET_ACTION, 2))
	act_vbox.add_child(action_progress_bar)


func _create_mini_stat(parent: HBoxContainer, title: String, bar_color: Color) -> Array:
	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vbox.custom_minimum_size = Vector2(43, 0)
	vbox.add_theme_constant_override("separation", 1)
	parent.add_child(vbox)

	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 2)
	vbox.add_child(top)

	var lbl := Label.new()
	lbl.text = title
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.add_theme_color_override("font_color", STREET_NOTE)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(lbl)

	var val := Label.new()
	val.text = "75"
	val.mouse_filter = Control.MOUSE_FILTER_IGNORE
	val.add_theme_font_size_override("font_size", 10)
	val.add_theme_color_override("font_color", STREET_INK)
	top.add_child(val)

	var bar := ProgressBar.new()
	bar.min_value = 0.0
	bar.max_value = 100.0
	bar.value = 75.0
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.custom_minimum_size = Vector2(43, 5)
	bar.add_theme_stylebox_override("background", ThemeHelper.make_bar_style(Color(0.86, 0.90, 0.95, 0.85), 3))
	bar.add_theme_stylebox_override("fill", ThemeHelper.make_bar_style(bar_color, 3))
	vbox.add_child(bar)

	return [bar, val]


# =============================================================================
# Island 3: Right-Edge Collapsible Drawer Trigger Rail & Floating Glass Drawers
# =============================================================================
func _build_right_edge_drawers() -> void:
	# Right-edge pill rail (16px from right, 96px from top)
	var rail := VBoxContainer.new()
	rail.name = "RightEdgeRail"
	rail.anchor_left = 1.0
	rail.anchor_right = 1.0
	rail.anchor_top = 0.0
	rail.anchor_bottom = 0.0
	rail.offset_left = -16
	rail.offset_right = -16
	rail.offset_top = 96
	rail.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rail.add_theme_constant_override("separation", 8)
	root_ctrl.add_child(rail)

	# 1. Roster Drawer Toggle Pill (16-student resident/guest switcher)
	roster_drawer_btn = Button.new()
	roster_drawer_btn.name = "RosterDrawerBtn"
	roster_drawer_btn.text = "成员"
	roster_drawer_btn.focus_mode = Control.FOCUS_NONE
	roster_drawer_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	roster_drawer_btn.custom_minimum_size = Vector2(76, 32)
	roster_drawer_btn.tooltip_text = "切换主住户或邀请最多 2 位访客同屋"
	roster_drawer_btn.add_theme_font_size_override("font_size", 11)
	_navigation_button(roster_drawer_btn, false, 16, 8, 4)
	roster_drawer_btn.pressed.connect(func() -> void: _toggle_drawer("roster"))
	rail.add_child(roster_drawer_btn)

	# 2. Room Decor Drawer Toggle Pill (Theme presets & 6-zone mix-and-match)
	decor_drawer_btn = Button.new()
	decor_drawer_btn.name = "DecorDrawerBtn"
	decor_drawer_btn.text = "装潢"
	decor_drawer_btn.focus_mode = Control.FOCUS_NONE
	decor_drawer_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	decor_drawer_btn.custom_minimum_size = Vector2(76, 32)
	decor_drawer_btn.tooltip_text = "一键切换主题套间或分区自由混搭家具"
	decor_drawer_btn.add_theme_font_size_override("font_size", 11)
	_navigation_button(decor_drawer_btn, false, 16, 8, 4)
	decor_drawer_btn.pressed.connect(func() -> void: _toggle_drawer("decor"))
	rail.add_child(decor_drawer_btn)

	# 3. Schedule Drawer Toggle Pill
	schedule_drawer_btn = Button.new()
	schedule_drawer_btn.name = "ScheduleDrawerBtn"
	schedule_drawer_btn.text = "日程"
	schedule_drawer_btn.focus_mode = Control.FOCUS_NONE
	schedule_drawer_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	schedule_drawer_btn.custom_minimum_size = Vector2(76, 32)
	schedule_drawer_btn.add_theme_font_size_override("font_size", 11)
	_navigation_button(schedule_drawer_btn, false, 16, 8, 4)
	schedule_drawer_btn.pressed.connect(func() -> void: _toggle_drawer("schedule"))
	rail.add_child(schedule_drawer_btn)

	# 2. Log Drawer Toggle Pill (with top-right unread blue dot badge)
	log_drawer_btn = Button.new()
	log_drawer_btn.name = "LogDrawerBtn"
	log_drawer_btn.text = "日志"
	log_drawer_btn.focus_mode = Control.FOCUS_NONE
	log_drawer_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	log_drawer_btn.custom_minimum_size = Vector2(76, 32)
	log_drawer_btn.add_theme_font_size_override("font_size", 11)
	_navigation_button(log_drawer_btn, false, 16, 8, 4)
	log_drawer_btn.pressed.connect(func() -> void: _toggle_drawer("log"))
	rail.add_child(log_drawer_btn)

	log_unread_dot = CircleDot.new(STREET_ACTION, 7.0, false)
	log_unread_dot.name = "LogUnreadDot"
	log_unread_dot.ring_color = Color(1.0, 1.0, 1.0, 0.95)
	log_unread_dot.anchor_left = 1.0
	log_unread_dot.anchor_right = 1.0
	log_unread_dot.anchor_top = 0.0
	log_unread_dot.anchor_bottom = 0.0
	log_unread_dot.offset_left = -9
	log_unread_dot.offset_right = -2
	log_unread_dot.offset_top = 2
	log_unread_dot.offset_bottom = 9
	log_unread_dot.visible = false
	log_drawer_btn.add_child(log_unread_dot)

	# 3. Nightly Diary Drawer Toggle Pill (with top-right unread dot badge)
	diary_drawer_btn = Button.new()
	diary_drawer_btn.name = "DiaryDrawerBtn"
	diary_drawer_btn.text = "手账"
	diary_drawer_btn.focus_mode = Control.FOCUS_NONE
	diary_drawer_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	diary_drawer_btn.custom_minimum_size = Vector2(76, 32)
	diary_drawer_btn.add_theme_font_size_override("font_size", 11)
	_navigation_button(diary_drawer_btn, false, 16, 8, 4)
	diary_drawer_btn.pressed.connect(func() -> void: _toggle_drawer("diary"))
	rail.add_child(diary_drawer_btn)

	diary_unread_dot = CircleDot.new(Color("#EC4899"), 7.0, false)
	diary_unread_dot.name = "DiaryUnreadDot"
	diary_unread_dot.ring_color = Color(1.0, 1.0, 1.0, 0.95)
	diary_unread_dot.anchor_left = 1.0
	diary_unread_dot.anchor_right = 1.0
	diary_unread_dot.anchor_top = 0.0
	diary_unread_dot.anchor_bottom = 0.0
	diary_unread_dot.offset_left = -9
	diary_unread_dot.offset_right = -2
	diary_unread_dot.offset_top = 2
	diary_unread_dot.offset_bottom = 9
	diary_unread_dot.visible = false
	diary_drawer_btn.add_child(diary_unread_dot)

	# 4. Conditional Camera Overview Reset Pill (hidden until zoomed or focused!)
	overview_reset_btn = Button.new()
	overview_reset_btn.name = "OverviewResetBtn"
	overview_reset_btn.text = "全景"
	overview_reset_btn.focus_mode = Control.FOCUS_NONE
	overview_reset_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	overview_reset_btn.custom_minimum_size = Vector2(76, 32)
	overview_reset_btn.tooltip_text = "返回房间全景视角 (Esc / 双击空白)"
	overview_reset_btn.add_theme_font_size_override("font_size", 11)
	_navigation_button(overview_reset_btn, true, 16, 8, 4)
	overview_reset_btn.visible = false
	overview_reset_btn.modulate.a = 0.0
	overview_reset_btn.pressed.connect(func() -> void: camera_reset_requested.emit())
	rail.add_child(overview_reset_btn)

	# Floating Roster Drawer Card (308px wide, 104px from right, 96px from top, collapsed by default)
	roster_drawer_card = PanelContainer.new()
	roster_drawer_card.name = "RosterDrawerCard"
	roster_drawer_card.anchor_left = 1.0
	roster_drawer_card.anchor_right = 1.0
	roster_drawer_card.anchor_top = 0.0
	roster_drawer_card.anchor_bottom = 0.0
	roster_drawer_card.offset_left = -496
	roster_drawer_card.offset_right = -130
	roster_drawer_card.offset_top = 96
	roster_drawer_card.offset_bottom = 643
	roster_drawer_card.mouse_filter = Control.MOUSE_FILTER_STOP
	roster_drawer_card.visible = false
	streets.drawer(roster_drawer_card)
	root_ctrl.add_child(roster_drawer_card)

	var roster_vbox: VBoxContainer = VBoxContainer.new()
	roster_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	roster_vbox.add_theme_constant_override("separation", 7)
	roster_drawer_card.add_child(roster_vbox)

	var roster_header: HBoxContainer = _make_drawer_header("角色图鉴 · 同屋成员")
	_roster_title = roster_header.get_child(1) as Label
	roster_vbox.add_child(roster_header)

	var roster_summary_bar: PanelContainer = PanelContainer.new()
	roster_summary_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	roster_summary_bar.add_theme_stylebox_override("panel", _make_capsule_style(Color("#EEF6FF"), Color("#C5E2FA"), 10, 8, 4))
	roster_vbox.add_child(roster_summary_bar)

	roster_summary_label = Label.new()
	roster_summary_label.name = "RosterSummaryLabel"
	roster_summary_label.text = "当前屋内：1 / 3 人（主住户 + 最多 2 位访客）"
	roster_summary_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	roster_summary_label.add_theme_font_size_override("font_size", 14)
	roster_summary_label.add_theme_color_override("font_color", Color("#0E6AC7"))
	roster_summary_bar.add_child(roster_summary_label)

	var roster_scroll: ScrollContainer = ScrollContainer.new()
	roster_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	roster_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	roster_vbox.add_child(roster_scroll)

	roster_list_box = VBoxContainer.new()
	roster_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	roster_list_box.add_theme_constant_override("separation", 6)
	roster_scroll.add_child(roster_list_box)

	# Floating Room Decor Drawer Card (308px wide, 104px from right, 96px from top, collapsed by default)
	decor_drawer_card = PanelContainer.new()
	decor_drawer_card.name = "DecorDrawerCard"
	decor_drawer_card.anchor_left = 1.0
	decor_drawer_card.anchor_right = 1.0
	decor_drawer_card.anchor_top = 0.0
	decor_drawer_card.anchor_bottom = 0.0
	decor_drawer_card.offset_left = -496
	decor_drawer_card.offset_right = -130
	decor_drawer_card.offset_top = 96
	decor_drawer_card.offset_bottom = 643
	decor_drawer_card.mouse_filter = Control.MOUSE_FILTER_STOP
	decor_drawer_card.visible = false
	streets.drawer(decor_drawer_card)
	root_ctrl.add_child(decor_drawer_card)

	var decor_vbox: VBoxContainer = VBoxContainer.new()
	decor_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	decor_vbox.add_theme_constant_override("separation", 8)
	decor_drawer_card.add_child(decor_vbox)

	decor_vbox.add_child(_make_drawer_header("房间装潢 · 主题与混搭"))

	var decor_scroll: ScrollContainer = ScrollContainer.new()
	decor_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	decor_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	decor_vbox.add_child(decor_scroll)

	decor_list_box = VBoxContainer.new()
	decor_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	decor_list_box.add_theme_constant_override("separation", 8)
	decor_scroll.add_child(decor_list_box)

	# Floating Schedule & Day-Plan Drawer Card (268px wide, 104px from right, 96px from top, collapsed by default)
	schedule_drawer_card = PanelContainer.new()
	schedule_drawer_card.name = "ScheduleDrawerCard"
	schedule_drawer_card.anchor_left = 1.0
	schedule_drawer_card.anchor_right = 1.0
	schedule_drawer_card.anchor_top = 0.0
	schedule_drawer_card.anchor_bottom = 0.0
	schedule_drawer_card.offset_left = -496
	schedule_drawer_card.offset_right = -130
	schedule_drawer_card.offset_top = 96
	schedule_drawer_card.offset_bottom = 643
	schedule_drawer_card.mouse_filter = Control.MOUSE_FILTER_STOP
	schedule_drawer_card.visible = false
	streets.drawer(schedule_drawer_card)
	root_ctrl.add_child(schedule_drawer_card)

	var sched_vbox := VBoxContainer.new()
	sched_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sched_vbox.add_theme_constant_override("separation", 8)
	schedule_drawer_card.add_child(sched_vbox)

	sched_vbox.add_child(_make_drawer_header("日程安排"))

	var sched_scroll := ScrollContainer.new()
	sched_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sched_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sched_vbox.add_child(sched_scroll)

	schedule_list_box = VBoxContainer.new()
	schedule_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	schedule_list_box.add_theme_constant_override("separation", 5)
	sched_scroll.add_child(schedule_list_box)

	# Floating Log Drawer Card (268px wide, 104px from right, 96px from top, collapsed by default)
	log_drawer_card = PanelContainer.new()
	log_drawer_card.name = "LogDrawerCard"
	log_drawer_card.anchor_left = 1.0
	log_drawer_card.anchor_right = 1.0
	log_drawer_card.anchor_top = 0.0
	log_drawer_card.anchor_bottom = 0.0
	log_drawer_card.offset_left = -496
	log_drawer_card.offset_right = -130
	log_drawer_card.offset_top = 96
	log_drawer_card.offset_bottom = 643
	log_drawer_card.mouse_filter = Control.MOUSE_FILTER_STOP
	log_drawer_card.visible = false
	streets.drawer(log_drawer_card)
	root_ctrl.add_child(log_drawer_card)

	var log_vbox := VBoxContainer.new()
	log_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	log_vbox.add_theme_constant_override("separation", 8)
	log_drawer_card.add_child(log_vbox)

	log_vbox.add_child(_make_drawer_header("最近生活日志"))

	log_rtl = RichTextLabel.new()
	log_rtl.bbcode_enabled = true
	log_rtl.scroll_following = true
	log_rtl.fit_content = false
	log_rtl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_rtl.add_theme_font_size_override("normal_font_size", 11)
	log_vbox.add_child(log_rtl)

	var tip_lbl := Label.new()
	tip_lbl.text = "摸头 | 长按拎起 | 点家具 | 滚轮 | 双击特写"
	tip_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_lbl.add_theme_font_size_override("font_size", 10)
	tip_lbl.add_theme_color_override("font_color", Color("#64748B"))
	log_vbox.add_child(tip_lbl)

	# Floating Nightly Diary Drawer Card (same dimensions as LogDrawerCard, collapsed by default)
	diary_drawer_card = PanelContainer.new()
	diary_drawer_card.name = "DiaryDrawerCard"
	diary_drawer_card.anchor_left = 1.0
	diary_drawer_card.anchor_right = 1.0
	diary_drawer_card.anchor_top = 0.0
	diary_drawer_card.anchor_bottom = 0.0
	diary_drawer_card.offset_left = -496
	diary_drawer_card.offset_right = -130
	diary_drawer_card.offset_top = 96
	diary_drawer_card.offset_bottom = 643
	diary_drawer_card.mouse_filter = Control.MOUSE_FILTER_STOP
	diary_drawer_card.visible = false
	streets.drawer(diary_drawer_card)
	root_ctrl.add_child(diary_drawer_card)

	var diary_vbox: VBoxContainer = VBoxContainer.new()
	diary_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	diary_vbox.add_theme_constant_override("separation", 8)
	diary_drawer_card.add_child(diary_vbox)

	var diary_header: HBoxContainer = _make_drawer_header("每晚手账本")
	diary_header_label = diary_header.get_node("HeaderTitle") as Label
	diary_vbox.add_child(diary_header)

	var diary_scroll: ScrollContainer = ScrollContainer.new()
	diary_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	diary_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	diary_vbox.add_child(diary_scroll)

	diary_list_box = VBoxContainer.new()
	diary_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	diary_list_box.add_theme_constant_override("separation", 7)
	diary_scroll.add_child(diary_list_box)

	var empty_entries: Array[Dictionary] = []
	var empty_memories: Array[String] = []
	update_diary_view("亚子", empty_entries, empty_memories, false)


func _make_drawer_header(title_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_CENTER

	var accent:=streets.art.card(streets.header_icon(title_text),45,true)
	accent.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(accent)

	var lbl := Label.new()
	lbl.name="HeaderTitle"
	lbl.text=title_text
	lbl.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	lbl.mouse_filter=Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size",18)
	lbl.add_theme_font_override("font",U.bold())
	lbl.add_theme_color_override("font_color",U.INK)
	row.add_child(lbl)
	var close_btn:=U.button(row,"×",close_all_drawers,U.SOFT,36,36,21)
	close_btn.focus_mode=Control.FOCUS_NONE
	return row


func _toggle_drawer(drawer_name: String) -> void:
	if _active_drawer == drawer_name:
		close_all_drawers()
		return

	hide_furniture_popup()
	_set_quick_popover_open(false)
	_active_drawer = drawer_name

	if drawer_name == "log":
		_has_unread_log = false
		if log_unread_dot != null:
			log_unread_dot.visible = false
	elif drawer_name == "diary":
		_has_unread_diary = false
		if diary_unread_dot != null:
			diary_unread_dot.visible = false

	_apply_drawer_visibility()


func _apply_drawer_visibility() -> void:
	var show_roster: bool = (_active_drawer == "roster")
	var show_decor: bool = (_active_drawer == "decor")
	var show_sched: bool = (_active_drawer == "schedule")
	var show_log: bool = (_active_drawer == "log")
	var show_diary: bool = (_active_drawer == "diary")

	_navigation_button(roster_drawer_btn, show_roster, 16, 8, 4)
	_navigation_button(decor_drawer_btn, show_decor, 16, 8, 4)
	_navigation_button(schedule_drawer_btn, show_sched, 16, 8, 4)
	_navigation_button(log_drawer_btn, show_log, 16, 8, 4)
	_navigation_button(diary_drawer_btn, show_diary, 16, 8, 4)

	if _drawer_tween != null and _drawer_tween.is_valid():
		_drawer_tween.kill()
		_drawer_tween = null

	if roster_drawer_card != null:
		roster_drawer_card.visible = show_roster
		roster_drawer_card.modulate.a = 1.0
	if decor_drawer_card != null:
		decor_drawer_card.visible = show_decor
		decor_drawer_card.modulate.a = 1.0
	if schedule_drawer_card != null:
		schedule_drawer_card.visible = show_sched
		schedule_drawer_card.modulate.a = 1.0
	if log_drawer_card != null:
		log_drawer_card.visible = show_log
		log_drawer_card.modulate.a = 1.0
	if diary_drawer_card != null:
		diary_drawer_card.visible = show_diary
		diary_drawer_card.modulate.a = 1.0

	var active_card: PanelContainer = null
	if show_roster:
		active_card = roster_drawer_card
	elif show_decor:
		active_card = decor_drawer_card
	elif show_sched:
		active_card = schedule_drawer_card
	elif show_log:
		active_card = log_drawer_card
	elif show_diary:
		active_card = diary_drawer_card

	if active_card != null and is_inside_tree():
		active_card.modulate.a = 0.0
		_drawer_tween = create_tween()
		_drawer_tween.tween_property(active_card, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


# =============================================================================
# Island 4: Bottom Centered Minimal Single-Row Pill + Collapsible Quick Popover
# =============================================================================
func _build_bottom_island() -> void:
	# Non-Modal 3-Choice Negotiation Bar (floats directly above BottomIsland, hidden by default)
	negotiation_card = PanelContainer.new()
	negotiation_card.name = "NegotiationBar"
	negotiation_card.anchor_left = 0.5
	negotiation_card.anchor_right = 0.5
	negotiation_card.anchor_top = 1.0
	negotiation_card.anchor_bottom = 1.0
	negotiation_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	negotiation_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	negotiation_card.offset_left = 0
	negotiation_card.offset_right = 0
	negotiation_card.offset_top = -128
	negotiation_card.offset_bottom = -70
	negotiation_card.mouse_filter = Control.MOUSE_FILTER_STOP
	negotiation_card.visible = false
	var neg_style: StyleBoxFlat = _paper_style(16, 14, 6, 0.92)
	neg_style.border_color = Color("#A8D5FA")
	negotiation_card.add_theme_stylebox_override("panel", neg_style)
	root_ctrl.add_child(negotiation_card)

	var neg_vbox: VBoxContainer = VBoxContainer.new()
	neg_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	neg_vbox.add_theme_constant_override("separation", 5)
	neg_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	negotiation_card.add_child(neg_vbox)

	negotiation_prompt_lbl = Label.new()
	negotiation_prompt_lbl.name = "NegotiationPromptLabel"
	negotiation_prompt_lbl.text = ""
	negotiation_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	negotiation_prompt_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	negotiation_prompt_lbl.add_theme_font_size_override("font_size", 12)
	negotiation_prompt_lbl.add_theme_color_override("font_color", STREET_INK)
	neg_vbox.add_child(negotiation_prompt_lbl)

	negotiation_btn_box = HBoxContainer.new()
	negotiation_btn_box.name = "NegotiationButtonBox"
	negotiation_btn_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	negotiation_btn_box.add_theme_constant_override("separation", 8)
	negotiation_btn_box.alignment = BoxContainer.ALIGNMENT_CENTER
	neg_vbox.add_child(negotiation_btn_box)

	# Collapsible Quick-Command Popover (floats 8px directly above BottomIsland, hidden by default)
	quick_popover_card = PanelContainer.new()
	quick_popover_card.name = "QuickCommandPopover"
	quick_popover_card.anchor_left = 0.5
	quick_popover_card.anchor_right = 0.5
	quick_popover_card.anchor_top = 1.0
	quick_popover_card.anchor_bottom = 1.0
	quick_popover_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	quick_popover_card.offset_left = 0
	quick_popover_card.offset_right = 0
	quick_popover_card.offset_top = -110
	quick_popover_card.offset_bottom = -70
	quick_popover_card.mouse_filter = Control.MOUSE_FILTER_STOP
	quick_popover_card.visible = false
	quick_popover_card.add_theme_stylebox_override("panel", _paper_style(18, 10, 5, 0.88))
	root_ctrl.add_child(quick_popover_card)

	var quick_row := HBoxContainer.new()
	quick_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quick_row.add_theme_constant_override("separation", 7)
	quick_row.alignment = BoxContainer.ALIGNMENT_CENTER
	quick_popover_card.add_child(quick_row)

	var presets := [
		["督促连学两小时", "快去书桌连学两小时，不许偷懒！"],
		["奖励吃零食休息", "辛苦啦，奖励你去冰箱吃点零食再去沙发休息一下~"],
		["安排大扫除工作", "今天来把房间大扫除顺便把工作整理完吧！"],
	]
	for p in presets:
		var b := Button.new()
		b.text = p[0]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 28)
		b.add_theme_font_size_override("font_size", 11)
		b.add_theme_stylebox_override("normal", _make_capsule_style(Color("#EEF7FF"), Color("#B0D8FA"), 14, 11, 3))
		b.add_theme_stylebox_override("hover", _make_capsule_style(STREET_ACTION, Color("#0E74D8"), 14, 11, 3))
		b.add_theme_stylebox_override("pressed", _make_capsule_style(Color("#0D71D4"), Color("#0B5FB3"), 14, 11, 3))
		b.add_theme_color_override("font_color", Color("#17569B"))
		b.add_theme_color_override("font_hover_color", Color.WHITE)
		b.add_theme_color_override("font_pressed_color", Color.WHITE)
		var prompt_text: String = p[1]
		b.pressed.connect(func() -> void:
			_set_quick_popover_open(false)
			_submit_text(prompt_text)
		)
		quick_row.add_child(b)
		quick_buttons.append(b)

	# Bottom Centered Single-Row Interaction Island (width 650px, height 48px, 14px from bottom)
	var island := PanelContainer.new()
	island.name = "BottomIsland"
	_room_prompt_island = island
	island.anchor_left = 0.5
	island.anchor_right = 0.5
	island.anchor_top = 1.0
	island.anchor_bottom = 1.0
	island.offset_left = -325
	island.offset_right = 325
	island.offset_top = -62
	island.offset_bottom = -14
	island.mouse_filter = Control.MOUSE_FILTER_STOP
	island.add_theme_stylebox_override("panel", _paper_style(24, 8, 6, 0.85))
	root_ctrl.add_child(island)

	var hbox := HBoxContainer.new()
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_theme_constant_override("separation", 7)
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	island.add_child(hbox)

	# 1. Lavender Guest Toggle Capsule
	guest_toggle_btn = Button.new()
	guest_toggle_btn.name = "GuestToggleButton"
	guest_toggle_btn.focus_mode = Control.FOCUS_NONE
	guest_toggle_btn.custom_minimum_size = Vector2(106, 34)
	guest_toggle_btn.add_theme_font_size_override("font_size", 12)
	guest_toggle_btn.pressed.connect(func() -> void: guest_toggle_requested.emit())
	hbox.add_child(guest_toggle_btn)
	set_guest_present(false)

	# 2. Rounded Prompt Input (~330px+ elastic middle width)
	prompt_input = LineEdit.new()
	prompt_input.name = "PromptInput"
	prompt_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prompt_input.custom_minimum_size = Vector2(300, 34)
	prompt_input.placeholder_text = "跟她们聊聊天，或安排日程..."
	prompt_input.add_theme_font_size_override("font_size", 15)
	prompt_input.add_theme_stylebox_override("normal", _make_capsule_style(Color(1.0, 1.0, 1.0, 0.90), Color(0.82, 0.88, 0.95, 0.92), 17, 14, 5))
	prompt_input.add_theme_stylebox_override("read_only", _make_capsule_style(Color("#F0F5FA"), Color("#D6E4F2"), 17, 14, 5))
	var input_focus := _make_capsule_style(Color(1.0, 1.0, 1.0, 0.98), STREET_ACTION, 17, 14, 5)
	input_focus.set_border_width_all(2)
	prompt_input.add_theme_stylebox_override("focus", input_focus)
	prompt_input.text_submitted.connect(func(txt: String) -> void: _submit_text(txt))
	hbox.add_child(prompt_input)

	# 3. Sky-Blue Send Capsule
	send_btn = Button.new()
	send_btn.name = "SendButton"
	send_btn.text = "发送"
	send_btn.focus_mode = Control.FOCUS_NONE
	send_btn.custom_minimum_size = Vector2(78, 39)
	send_btn.add_theme_font_size_override("font_size", 12)
	send_btn.add_theme_stylebox_override("normal", _make_capsule_style(STREET_ACTION, Color("#0E74D8"), 17, 14, 5))
	send_btn.add_theme_stylebox_override("hover", _make_capsule_style(Color("#2D9BFF"), STREET_ACTION, 17, 14, 5))
	send_btn.add_theme_stylebox_override("pressed", _make_capsule_style(Color("#0D71D4"), Color("#0B5FB3"), 17, 14, 5))
	send_btn.add_theme_stylebox_override("disabled", _make_capsule_style(Color("#9ECAF4"), Color("#8CBBE8"), 17, 14, 5))
	send_btn.add_theme_color_override("font_color", Color.WHITE)
	send_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	send_btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	send_btn.add_theme_color_override("font_disabled_color", Color(1.0, 1.0, 1.0, 0.85))
	send_btn.pressed.connect(func() -> void: _submit_text(prompt_input.text))
	hbox.add_child(send_btn)
	U.paint(send_btn,U.IRIS,15)

	# 4. Lightweight Quick-Command Popover Toggle Capsule (collapsed by default)
	quick_toggle_btn = Button.new()
	quick_toggle_btn.name = "QuickToggleButton"
	quick_toggle_btn.text = "快捷"
	quick_toggle_btn.focus_mode = Control.FOCUS_NONE
	quick_toggle_btn.custom_minimum_size = Vector2(74, 34)
	quick_toggle_btn.tooltip_text = "展开或收起快捷指令"
	quick_toggle_btn.add_theme_font_size_override("font_size", 12)
	_apply_quick_toggle_btn_style()
	quick_toggle_btn.pressed.connect(func() -> void: _set_quick_popover_open(not _quick_popover_open))
	hbox.add_child(quick_toggle_btn)


func _apply_quick_toggle_btn_style() -> void:
	if quick_toggle_btn!=null:U.paint(quick_toggle_btn,U.SUN if _quick_popover_open else U.SOFT,15)

func _set_quick_popover_open(open: bool) -> void:
	if open:
		hide_furniture_popup()
		if not _active_drawer.is_empty():
			_active_drawer = ""
			_apply_drawer_visibility()

	_quick_popover_open = open
	_apply_quick_toggle_btn_style()

	if _quick_popover_tween != null and _quick_popover_tween.is_valid():
		_quick_popover_tween.kill()
		_quick_popover_tween = null

	if quick_popover_card == null:
		return

	if open:
		quick_popover_card.visible = true
		if is_inside_tree():
			quick_popover_card.modulate.a = 0.0
			_quick_popover_tween = create_tween()
			_quick_popover_tween.tween_property(quick_popover_card, "modulate:a", 1.0, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		else:
			quick_popover_card.modulate.a = 1.0
	else:
		quick_popover_card.visible = false
		quick_popover_card.modulate.a = 1.0

	_update_negotiation_bar_position()


func _update_negotiation_bar_position() -> void:
	if negotiation_card == null:
		return
	if _quick_popover_open and negotiation_card.visible:
		negotiation_card.offset_top = -176
		negotiation_card.offset_bottom = -118
	else:
		negotiation_card.offset_top = -128
		negotiation_card.offset_bottom = -70


# =============================================================================
# Furniture Paper Quick-Action Capsule Popup (Full-Viewport Clamped)
# =============================================================================
func _build_furniture_popup() -> void:
	furniture_popup_overlay = Control.new()
	furniture_popup_overlay.name = "FurniturePopupOverlay"
	furniture_popup_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	furniture_popup_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	furniture_popup_overlay.visible = false
	furniture_popup_overlay.gui_input.connect(_on_furniture_overlay_input)
	root_ctrl.add_child(furniture_popup_overlay)

	furniture_popup_card = PanelContainer.new()
	furniture_popup_card.name = "FurnitureCapsuleCard"
	furniture_popup_card.mouse_filter = Control.MOUSE_FILTER_STOP
	var glass_sb: StyleBoxFlat = StyleBoxFlat.new()
	glass_sb.bg_color = Color(0.985, 0.992, 1.0, 0.94)
	glass_sb.border_color = Color(0.62, 0.84, 0.99, 0.92)
	glass_sb.set_border_width_all(2)
	glass_sb.set_corner_radius_all(18)
	glass_sb.content_margin_left = 14
	glass_sb.content_margin_right = 14
	glass_sb.content_margin_top = 10
	glass_sb.content_margin_bottom = 11
	glass_sb.shadow_color = Color(0.05, 0.11, 0.24, 0.22)
	glass_sb.shadow_size = 16
	glass_sb.shadow_offset = Vector2(0, 6)
	furniture_popup_card.add_theme_stylebox_override("panel", glass_sb)
	furniture_popup_overlay.add_child(furniture_popup_card)

	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	furniture_popup_card.add_child(vbox)

	var header_row: HBoxContainer = HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 7)
	header_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(header_row)

	var accent: SlantedAccent = SlantedAccent.new(STREET_ACTION, Vector2(8, 16), 3.5)
	accent.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header_row.add_child(accent)

	furniture_popup_title = Label.new()
	furniture_popup_title.text = "家具互动"
	furniture_popup_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	furniture_popup_title.add_theme_font_size_override("font_size", 13)
	furniture_popup_title.add_theme_color_override("font_color", STREET_INK)
	header_row.add_child(furniture_popup_title)

	var close_btn: Button = Button.new()
	close_btn.text = "×"
	close_btn.custom_minimum_size = Vector2(22, 22)
	close_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_size_override("font_size", 13)
	close_btn.add_theme_stylebox_override("normal", _make_capsule_style(Color(0.92, 0.96, 1.0, 0.85), Color(0.78, 0.89, 0.98, 0.90), 11, 4, 0))
	close_btn.add_theme_stylebox_override("hover", _make_capsule_style(Color(0.84, 0.92, 1.0, 1.0), STREET_ACTION, 11, 4, 0))
	close_btn.add_theme_stylebox_override("pressed", _make_capsule_style(STREET_ACTION, Color("#0E74D8"), 11, 4, 0))
	close_btn.add_theme_color_override("font_color", Color("#51657D"))
	close_btn.add_theme_color_override("font_hover_color", STREET_ACTION)
	close_btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	close_btn.pressed.connect(hide_furniture_popup)
	header_row.add_child(close_btn)

	var divider: ColorRect = ColorRect.new()
	divider.custom_minimum_size = Vector2(0, 1)
	divider.color = Color("#D4E9FC")
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(divider)

	furniture_popup_actions_host = VBoxContainer.new()
	furniture_popup_actions_host.add_theme_constant_override("separation", 6)
	vbox.add_child(furniture_popup_actions_host)


func _on_furniture_overlay_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed:
			hide_furniture_popup()
			furniture_popup_overlay.accept_event()


func show_furniture_popup(
	screen_pos: Vector2,
	furniture_id: String,
	display_name: String,
	actions: PackedStringArray
) -> void:
	if furniture_popup_overlay == null or furniture_popup_card == null or furniture_popup_actions_host == null:
		return
	if actions.is_empty():
		hide_furniture_popup()
		return

	close_all_drawers()
	_popup_furniture_id = furniture_id
	var clean_name: String = display_name.strip_edges()
	furniture_popup_title.text = clean_name if not clean_name.is_empty() else target_to_cn(furniture_id)

	for old_child: Node in furniture_popup_actions_host.get_children():
		furniture_popup_actions_host.remove_child(old_child)
		old_child.queue_free()

	var capsule_normal: StyleBoxFlat = _make_capsule_style(Color("#ECF6FF"), Color("#94CCF9"), 16, 14, 6)
	var capsule_hover: StyleBoxFlat = _make_capsule_style(STREET_ACTION, Color("#0E74D8"), 16, 14, 6)
	var capsule_pressed: StyleBoxFlat = _make_capsule_style(Color("#0D71D4"), Color("#0B5FB3"), 16, 14, 6)

	var container: Container
	if actions.size() <= 3:
		var hrow: HBoxContainer = HBoxContainer.new()
		hrow.add_theme_constant_override("separation", 7)
		hrow.alignment = BoxContainer.ALIGNMENT_CENTER
		container = hrow
	else:
		var grid: GridContainer = GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 7)
		grid.add_theme_constant_override("v_separation", 7)
		container = grid
	furniture_popup_actions_host.add_child(container)

	for act_idx: int in range(actions.size()):
		var action_name: String = actions[act_idx]
		var pill_btn: Button = Button.new()
		pill_btn.text = action_to_cn(action_name)
		pill_btn.focus_mode = Control.FOCUS_NONE
		pill_btn.custom_minimum_size = Vector2(78, 30)
		pill_btn.add_theme_font_size_override("font_size", 12)
		pill_btn.add_theme_stylebox_override("normal", capsule_normal)
		pill_btn.add_theme_stylebox_override("hover", capsule_hover)
		pill_btn.add_theme_stylebox_override("pressed", capsule_pressed)
		pill_btn.add_theme_color_override("font_color", Color("#17569B"))
		pill_btn.add_theme_color_override("font_hover_color", Color.WHITE)
		pill_btn.add_theme_color_override("font_pressed_color", Color.WHITE)
		var captured_fid: String = furniture_id
		var captured_act: String = action_name
		pill_btn.pressed.connect(func() -> void:
			hide_furniture_popup()
			furniture_action_requested.emit(captured_fid, captured_act)
		)
		container.add_child(pill_btn)

	furniture_popup_card.size = Vector2.ZERO
	var card_size: Vector2 = furniture_popup_card.get_combined_minimum_size()
	card_size.x = maxf(card_size.x, 156.0)
	furniture_popup_card.size = card_size

	var vp: Viewport = get_viewport()
	var vp_size: Vector2 = vp.get_visible_rect().size if vp != null else Vector2(1280.0, 800.0)
	var min_x: float = VIEWPORT_MARGIN_X
	var max_x: float = maxf(min_x, vp_size.x - VIEWPORT_MARGIN_X - card_size.x)
	var min_y: float = VIEWPORT_MARGIN_TOP
	var max_y: float = maxf(min_y, vp_size.y - VIEWPORT_MARGIN_BOTTOM - card_size.y)

	var target_x: float = clampf(screen_pos.x - card_size.x * 0.5, min_x, max_x)
	var target_y: float = screen_pos.y - card_size.y - 16.0
	var open_below: bool = false
	if target_y < min_y:
		target_y = screen_pos.y + 18.0
		open_below = true
	target_y = clampf(target_y, min_y, max_y)

	furniture_popup_card.position = Vector2(target_x, target_y)
	furniture_popup_card.pivot_offset = Vector2(card_size.x * 0.5, 0.0 if open_below else card_size.y)

	_popup_open = true
	furniture_popup_overlay.visible = true

	if _popup_tween != null and _popup_tween.is_valid():
		_popup_tween.kill()
		_popup_tween = null

	if is_inside_tree():
		furniture_popup_card.scale = Vector2(0.84, 0.84)
		furniture_popup_card.modulate = Color(1.0, 1.0, 1.0, 0.0)
		_popup_tween = create_tween()
		_popup_tween.set_parallel(true)
		_popup_tween.tween_property(furniture_popup_card, "scale", Vector2.ONE, 0.21) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_popup_tween.tween_property(furniture_popup_card, "modulate:a", 1.0, 0.13) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		furniture_popup_card.scale = Vector2.ONE
		furniture_popup_card.modulate = Color.WHITE


func hide_furniture_popup() -> void:
	_popup_open = false
	_popup_furniture_id = ""
	if _popup_tween != null and _popup_tween.is_valid():
		_popup_tween.kill()
		_popup_tween = null
	if furniture_popup_overlay != null:
		furniture_popup_overlay.visible = false
	if furniture_popup_card != null:
		furniture_popup_card.scale = Vector2.ONE
		furniture_popup_card.modulate = Color.WHITE


func is_furniture_popup_open() -> bool:
	return _popup_open and furniture_popup_overlay != null and furniture_popup_overlay.visible


# =============================================================================
# API Configuration Modal
# =============================================================================
func _build_world_navigation() -> void:
	world_district_bar = PanelContainer.new()
	world_district_bar.name = "WorldDistrictBar"
	world_district_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	world_district_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	world_district_bar.offset_top = 9
	world_district_bar.custom_minimum_size.y = 40
	world_district_bar.add_theme_stylebox_override("panel", U.frame(U.VOID,3,3,25))
	world_district_bar.hide()
	root_ctrl.add_child(world_district_bar)

	var choices: HBoxContainer = HBoxContainer.new()
	choices.mouse_filter = Control.MOUSE_FILTER_IGNORE
	choices.add_theme_constant_override("separation", 5)
	world_district_bar.add_child(choices)
	for district_id: String in DISTRICT_NAV_LABELS:
		var button: Button = _make_world_button(DISTRICT_NAV_LABELS[district_id])
		button.set_meta("badge",streets.ZONES[district_id])
		streets.apply_button(button,false,22,10,6)
		button.pressed.connect(func() -> void: district_switch_requested.emit(district_id))
		_district_buttons[district_id] = button
		choices.add_child(button)

	back_to_district_btn = _make_world_button("← 返回街区")
	back_to_district_btn.name = "BackToDistrict"
	back_to_district_btn.position = Vector2(16, 60)
	back_to_district_btn.custom_minimum_size.y = 32
	back_to_district_btn.pressed.connect(func() -> void: back_to_district_requested.emit())
	back_to_district_btn.hide()
	root_ctrl.add_child(back_to_district_btn)

	direct_to_street_btn = _make_world_button("🗺 直达大街")
	direct_to_street_btn.name = "DirectToStreetBtn"
	direct_to_street_btn.position = Vector2(132, 60)
	direct_to_street_btn.custom_minimum_size.y = 32
	direct_to_street_btn.tooltip_text = "跳过楼道走廊，直接返回街区大街"
	direct_to_street_btn.pressed.connect(func() -> void: direct_to_street_requested.emit())
	direct_to_street_btn.hide()
	root_ctrl.add_child(direct_to_street_btn)

	_district_hint = PanelContainer.new()
	_district_hint.name = "DistrictHint"
	_district_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_district_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_district_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_district_hint.offset_top = -14
	_district_hint.offset_bottom = -14
	_district_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_district_hint.add_theme_stylebox_override("panel", _paper_style(16, 12, 6))
	_district_hint.add_child(_make_drawer_section_label("点击行人打招呼   ·   找猫集邮票   ·   右键或 WASD 漫游   ·   滚轮缩放", STREET_INK))
	_district_hint.hide()
	root_ctrl.add_child(_district_hint)

	_lobby_hint = PanelContainer.new()
	_lobby_hint.name = "LobbyHint"
	_lobby_hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_lobby_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_lobby_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_lobby_hint.offset_top = -14
	_lobby_hint.offset_bottom = -14
	_lobby_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lobby_hint.add_theme_stylebox_override("panel", _paper_style(16, 12, 6))
	_lobby_hint.add_child(_make_drawer_section_label("点击任意房门推门进屋 · 点击 1F 大门返回大街", STREET_INK))
	_lobby_hint.hide()
	root_ctrl.add_child(_lobby_hint)


func _make_world_button(text: String, active: bool = false) -> Button:
	var button: Button = Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 12)
	_navigation_button(button, active, 14, 9, 4)
	return button


func _build_town_notifications() -> void:
	event_banner_btn = _make_world_button("")
	event_banner_btn.name = "TownEventBanner"
	event_banner_btn.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	event_banner_btn.grow_horizontal = Control.GROW_DIRECTION_BOTH
	event_banner_btn.pressed.connect(func() -> void:
		town_event_banner_clicked.emit(_event_venue_space_id, _event_venue_building_id)
	)
	event_banner_btn.hide()
	root_ctrl.add_child(event_banner_btn)

	town_toast_card = PanelContainer.new()
	town_toast_card.name = "TownToast"
	town_toast_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	town_toast_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	town_toast_card.offset_top = 100.0
	town_toast_card.offset_bottom = 100.0
	town_toast_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	town_toast_card.hide()
	root_ctrl.add_child(town_toast_card)
	town_toast_label = _make_drawer_section_label("", STREET_INK)
	town_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	town_toast_card.add_child(town_toast_label)
	root_ctrl.resized.connect(_fit_town_banner_between_islands)
	world_district_bar.resized.connect(_fit_town_banner_between_islands)
	_top_left_island.resized.connect(_fit_town_banner_between_islands)
	_top_right_stack.resized.connect(_fit_town_banner_between_islands)


func update_active_town_event(event_data: Dictionary, venue_name: String = "") -> void:
	_event_venue_space_id = str(event_data.get("venue_space_id", ""))
	_event_venue_building_id = str(event_data.get("venue_building_id", ""))
	if not _event_venue_space_id.is_empty():
		var title: String = "%s %s" % [event_data.get("icon", ""), event_data.get("title", "")]
		if not venue_name.is_empty():
			title += " · " + venue_name
		event_banner_btn.text = title.strip_edges() + "  前往 →"
		event_banner_btn.tooltip_text = str(event_data.get("description", ""))
		var tint: Color = event_data.get("accent_color", Color("#FF9E5E"))
		_style_weather_or_event_button(event_banner_btn, tint, 16, 14)
	_layout_town_event_banner()


func is_event_banner_visible() -> bool:
	return event_banner_btn != null and event_banner_btn.is_visible_in_tree()


func _layout_town_event_banner() -> void:
	event_banner_btn.visible = _world_view and not _lobby_view and not _event_venue_space_id.is_empty()
	var height: float = 36.0 if _district_view else 37.0
	event_banner_btn.custom_minimum_size.y = height
	event_banner_btn.offset_top = 60.0 if _district_view else 14.0
	event_banner_btn.offset_bottom = event_banner_btn.offset_top + height
	var half_width: float = event_banner_btn.get_combined_minimum_size().x * 0.5
	event_banner_btn.offset_left = -half_width
	event_banner_btn.offset_right = half_width
	_fit_town_banner_between_islands()


func _fit_town_banner_between_islands() -> void:
	const ISLAND_TOP: float = 14.0
	const PANEL_GAP: float = 6.0
	var left_top: float = ISLAND_TOP
	var right_top: float = ISLAND_TOP
	if event_banner_btn.visible and not _district_view:
		var banner: Rect2 = event_banner_btn.get_rect()
		if _top_left_island.get_rect().end.x + PANEL_GAP > banner.position.x:
			left_top = banner.end.y + PANEL_GAP
		if _top_right_stack.position.x - PANEL_GAP < banner.end.x:
			right_top = banner.end.y + PANEL_GAP
	if _district_view:
		var min_center := _top_left_island.get_rect().end.x + PANEL_GAP + world_district_bar.size.x * 0.5
		world_district_bar.position.x = maxf(root_ctrl.size.x * 0.5, min_center) - world_district_bar.size.x * 0.5
	_top_left_island.position.y = left_top
	_top_right_stack.position.y = right_top
	var back_y: float = left_top + _top_left_island.size.y + PANEL_GAP
	back_to_district_btn.position = Vector2(16.0, back_y)
	if direct_to_street_btn != null:
		var back_w: float = maxf(back_to_district_btn.size.x, back_to_district_btn.get_combined_minimum_size().x)
		direct_to_street_btn.position = Vector2(16.0 + back_w + 8.0, back_y)


func show_town_toast(message: String, accent_color: Color = STREET_ACTION, duration_sec: float = 3.6) -> void:
	if _town_toast_tween != null and _town_toast_tween.is_valid():
		_town_toast_tween.kill()
	if not town_toast_card.visible:
		town_toast_card.modulate.a = 0.0
	town_toast_label.text = message
	var style: StyleBoxFlat = _paper_style(16, 14, 6, 0.95)
	style.border_color = accent_color
	town_toast_card.add_theme_stylebox_override("panel", style)
	var half_width: float = town_toast_card.get_combined_minimum_size().x * 0.5
	town_toast_card.offset_left = -half_width
	town_toast_card.offset_right = half_width
	town_toast_card.show()
	_town_toast_tween = create_tween().set_trans(Tween.TRANS_SINE)
	_town_toast_tween.tween_property(town_toast_card, "modulate:a", 1.0, 0.18)
	_town_toast_tween.tween_interval(maxf(0.0, duration_sec - 0.48))
	_town_toast_tween.tween_property(town_toast_card, "modulate:a", 0.0, 0.30)
	_town_toast_tween.tween_callback(town_toast_card.hide)


func hide_town_toast() -> void:
	if _town_toast_tween != null and _town_toast_tween.is_valid():
		_town_toast_tween.kill()
	_town_toast_tween = null
	town_toast_card.hide()


func set_world_view_mode(is_world_mode: bool, is_district_view: bool, district_name: String = "") -> void:
	_world_view = is_world_mode
	_district_view = is_world_mode and is_district_view
	_lobby_view = false
	_room_has_parent_lobby = false
	_room_parent_building_name = ""
	_layout_town_event_banner()
	world_district_bar.visible = _district_view
	building_pin_layer.visible = _district_view
	_district_hint.visible = _district_view
	if _lobby_hint != null:
		_lobby_hint.visible = false
	if lobby_door_pin_layer != null:
		lobby_door_pin_layer.visible = false
	clear_lobby_door_pins()
	back_to_district_btn.visible = is_world_mode and not _district_view
	back_to_district_btn.text = "← 返回街区"
	back_to_district_btn.tooltip_text = "返回%s" % (district_name if not district_name.is_empty() else "街区")
	back_to_district_btn.reset_size()
	if direct_to_street_btn != null:
		direct_to_street_btn.visible = false
	_fit_town_banner_between_islands()
	_room_prompt_island.visible = not _district_view
	_room_action_strip.visible = not _district_view
	for control: Control in _room_status_controls:
		control.visible = not _district_view
	decor_drawer_btn.visible = not _district_view
	schedule_drawer_btn.visible = not _district_view
	guest_toggle_btn.visible = not is_world_mode
	_roster_title.text = "全城成员" if is_world_mode else "角色图鉴 · 同屋成员"
	roster_drawer_btn.tooltip_text = "查看成员位置、前往或邀请" if is_world_mode else "切换主住户或邀请最多 2 位访客同屋"
	overview_reset_btn.tooltip_text = "返回街区全景 (Esc)" if _district_view else "返回房间全景视角 (Esc / 双击空白)"
	hide_unit_picker()
	if _district_view:
		prompt_input.release_focus()
		_set_quick_popover_open(false)
		hide_negotiation_bar()
		hide_furniture_popup()
		if _active_drawer == "decor" or _active_drawer == "schedule":
			close_all_drawers()
	else:
		clear_building_pins()


func set_room_parent_lobby(has_parent_lobby: bool, building_name: String = "") -> void:
	_room_has_parent_lobby = has_parent_lobby
	_room_parent_building_name = building_name.strip_edges()
	if not _world_view or _district_view or _lobby_view:
		if direct_to_street_btn != null:
			direct_to_street_btn.visible = false
		return
	if _room_has_parent_lobby:
		back_to_district_btn.text = "← 返回走廊"
		back_to_district_btn.tooltip_text = "返回 %s 走廊大厅" % (
			_room_parent_building_name if not _room_parent_building_name.is_empty() else "楼道"
		)
		if direct_to_street_btn != null:
			direct_to_street_btn.text = "🗺 直达大街"
			direct_to_street_btn.visible = true
			direct_to_street_btn.reset_size()
	else:
		back_to_district_btn.text = "← 返回街区"
		back_to_district_btn.tooltip_text = "返回街区大街"
		if direct_to_street_btn != null:
			direct_to_street_btn.visible = false
	back_to_district_btn.reset_size()
	_fit_town_banner_between_islands()


func set_lobby_view_mode(active: bool, building_name: String = "", district_name: String = "") -> void:
	if not active:
		_lobby_view = false
		if _lobby_hint != null:
			_lobby_hint.visible = false
		if lobby_door_pin_layer != null:
			lobby_door_pin_layer.visible = false
		clear_lobby_door_pins()
		_layout_town_event_banner()
		return

	_world_view = true
	_district_view = false
	_lobby_view = true
	_room_has_parent_lobby = false
	_room_parent_building_name = ""
	_layout_town_event_banner()
	world_district_bar.visible = false
	building_pin_layer.visible = false
	_district_hint.visible = false
	if _lobby_hint != null:
		_lobby_hint.visible = true
	if lobby_door_pin_layer != null:
		lobby_door_pin_layer.visible = true
	back_to_district_btn.visible = true
	back_to_district_btn.text = "← 返回大街"
	back_to_district_btn.tooltip_text = "返回%s大街" % (district_name if not district_name.is_empty() else "街区")
	back_to_district_btn.reset_size()
	if direct_to_street_btn != null:
		direct_to_street_btn.visible = false
	_fit_town_banner_between_islands()
	_room_prompt_island.visible = false
	_room_action_strip.visible = false
	for control: Control in _room_status_controls:
		control.visible = false
	decor_drawer_btn.visible = false
	schedule_drawer_btn.visible = false
	guest_toggle_btn.visible = false
	_roster_title.text = "全城成员"
	roster_drawer_btn.tooltip_text = "查看成员位置、前往或邀请"
	overview_reset_btn.tooltip_text = "返回楼道全景 (Esc)"
	var clean_bldg: String = building_name.strip_edges()
	set_room_title("🏢 %s · 走廊" % (clean_bldg if not clean_bldg.is_empty() else "公寓大厅"))
	hide_unit_picker()
	prompt_input.release_focus()
	_set_quick_popover_open(false)
	hide_negotiation_bar()
	hide_furniture_popup()
	if _active_drawer == "decor" or _active_drawer == "schedule":
		close_all_drawers()
	clear_building_pins()


func update_district_nav_bar(active_district_id: String, counts_by_district: Dictionary, commuting_total: int) -> void:
	set_active_district_nav_button(active_district_id)
	var counts_changed: bool = false
	var tooltip: String = "全城通勤中 %d 人" % commuting_total
	for district_id: String in _district_buttons:
		var button: Button = _district_buttons[district_id]
		var label: String = "%s (%d)" % [DISTRICT_NAV_LABELS[district_id], int(counts_by_district.get(district_id, 0))]
		if button.text != label:
			button.text = label
			counts_changed = true
		if button.tooltip_text != tooltip:
			button.tooltip_text = tooltip
	if counts_changed:
		var half_width: float = world_district_bar.get_combined_minimum_size().x * 0.5
		world_district_bar.offset_left = -half_width
		world_district_bar.offset_right = half_width


func set_active_district_nav_button(active_district_id: String) -> void:
	if _active_district_button_id == active_district_id:
		return
	_navigation_button(_district_buttons.get(_active_district_button_id), false, 14, 9, 4)
	_active_district_button_id = active_district_id
	_navigation_button(_district_buttons.get(_active_district_button_id), true, 14, 9, 4)


func sync_district_building_pins(pin_items: Array[Dictionary]) -> void:
	var retained: Dictionary = {}
	for item: Dictionary in pin_items:
		var building_id: String = str(item["building_id"])
		retained[building_id] = true
		var pin: Button = _building_pins.get(building_id)
		if pin != null:
			if pin.get_meta("pin_item") == item:
				continue
			building_pin_layer.remove_child(pin)
			pin.queue_free()
		pin = _make_world_button("")
		pin.name = building_id
		pin.set_meta("pin_item", item.duplicate(true))
		var contents: HBoxContainer = HBoxContainer.new()
		contents.mouse_filter = Control.MOUSE_FILTER_IGNORE
		contents.add_theme_constant_override("separation", 4)
		contents.position = Vector2(9, 5)
		pin.add_child(contents)

		var accent: Color = item["accent_color"]
		contents.add_child(CircleDot.new(accent, 7.0))
		var title: String = str(item["display_name"])
		var count: int = int(item["resident_count"])
		var show_shop_status: bool = count == 0 and str(item["building_type"]) == "shop"
		if not show_shop_status:
			title += " · %d人" % count
		var building_label:=_make_drawer_section_label(title,STREET_INK)
		building_label.add_theme_font_size_override("font_size",13)
		building_label.add_theme_font_override("font",U.bold())
		contents.add_child(building_label)
		var colors: Array[Color] = item["resident_colors"]
		for i: int in mini(4, colors.size()):
			contents.add_child(CircleDot.new(colors[i], 6.0))
		if show_shop_status:
			var is_open: bool = bool(item["is_open"])
			contents.add_child(_make_drawer_section_label("营业" if is_open else "打烊", Color("#0F766E") if is_open else STREET_NOTE))
		var event_icon: String = str(item.get("event_icon", ""))
		if not event_icon.is_empty():
			var event_mark: Label = _make_drawer_section_label("%s 活动中" % event_icon, Color("#984325"))
			event_mark.add_theme_font_size_override("font_size", 11)
			contents.add_child(event_mark)
			pin.tooltip_text = str(item.get("event_title", ""))
			_style_weather_or_event_button(pin, Color("#F1B481"), 14, 9)

		pin.pressed.connect(func() -> void: building_pin_clicked.emit(building_id))
		building_pin_layer.add_child(pin)
		pin.custom_minimum_size = contents.get_combined_minimum_size() + Vector2(18, 10)
		pin.reset_size()
		_building_pins[building_id] = pin
	for building_id: String in _building_pins.keys():
		if not retained.has(building_id):
			var pin: Button = _building_pins[building_id]
			building_pin_layer.remove_child(pin)
			pin.queue_free()
			_building_pins.erase(building_id)


func update_building_pin_screen_positions(cam: Camera3D, anchors_by_id: Dictionary) -> void:
	if not _district_view or cam == null:
		return
	var bounds: Vector2 = root_ctrl.size
	var placed: Array[Rect2] = []
	if is_event_banner_visible():
		placed.append(event_banner_btn.get_rect())
	if town_toast_card.visible:
		placed.append(town_toast_card.get_rect())
	for building_id: String in _building_pins:
		var pin: Button = _building_pins[building_id]
		var anchor: Vector3 = anchors_by_id.get(building_id, Vector3.INF)
		pin.visible = anchor.is_finite() and cam.is_position_in_frustum(anchor)
		if not pin.visible:
			continue
		var projected: Vector2 = cam.unproject_position(anchor) - Vector2(pin.size.x * 0.5, pin.size.y)
		var safe_min: Vector2 = Vector2(VIEWPORT_MARGIN_X, VIEWPORT_MARGIN_TOP)
		var safe_max: Vector2 = (bounds - pin.size - Vector2(104, VIEWPORT_MARGIN_BOTTOM)).max(safe_min)
		pin.position = projected.clamp(safe_min, safe_max)
		# Stagger labels when their roof projections overlap at wider zoom levels.
		for row: int in range(placed.size() + 1):
			var step_height: float = pin.size.y + 5.0
			var offset: float = float(ceili(float(row) / 2.0)) * step_height * (-1.0 if row % 2 == 1 else 1.0)
			pin.position.y = clampf(projected.y + offset, safe_min.y, safe_max.y)
			var rect: Rect2 = pin.get_rect().grow(2.0)
			var overlaps: bool = false
			for other: Rect2 in placed:
				if other.intersects(rect):
					overlaps = true
					break
			if not overlaps:
				break
		placed.append(pin.get_rect())


func clear_building_pins() -> void:
	for pin: Button in _building_pins.values():
		building_pin_layer.remove_child(pin)
		pin.queue_free()
	_building_pins.clear()


func sync_lobby_door_pins(items: Array[Dictionary]) -> void:
	if lobby_door_pin_layer == null:
		return
	var retained: Dictionary = {}
	for item: Dictionary in items:
		var door_id: String = String(item.get("door_id", "")).strip_edges()
		if door_id.is_empty():
			continue
		retained[door_id] = true
		var existing_pin: Button = _lobby_door_pins.get(door_id, null) as Button
		if existing_pin != null and is_instance_valid(existing_pin):
			if existing_pin.get_meta("pin_item", {}) == item:
				continue
			lobby_door_pin_layer.remove_child(existing_pin)
			existing_pin.queue_free()

		var is_hovered: bool = (door_id == _lobby_hovered_door_id)
		var pin: Button = _make_world_button("", is_hovered)
		pin.name = "LobbyDoorPin_%s" % door_id
		pin.set_meta("pin_item", item.duplicate(true))
		_navigation_button(pin, is_hovered, 12, 8, 3)

		var contents: HBoxContainer = HBoxContainer.new()
		contents.mouse_filter = Control.MOUSE_FILTER_IGNORE
		contents.add_theme_constant_override("separation", 4)
		contents.position = Vector2(8, 4)
		pin.add_child(contents)

		var raw_accent: Variant = item.get("accent_color", STREET_ACTION)
		var accent: Color = raw_accent as Color if raw_accent is Color else STREET_ACTION
		var occupied: bool = bool(item.get("occupied", false))
		var is_exit: bool = bool(item.get("is_exit", false))
		var dot_col: Color = Color("#F59E0B") if occupied else accent
		contents.add_child(CircleDot.new(dot_col, 6.5))

		var title_text: String = String(item.get("title", door_id))
		var title_lbl: Label = _make_drawer_section_label(title_text, STREET_INK)
		title_lbl.add_theme_font_size_override("font_size", 11)
		contents.add_child(title_lbl)

		var raw_colors: Variant = item.get("resident_colors", [])
		if raw_colors is Array:
			var color_arr: Array = raw_colors as Array
			var max_dots: int = mini(3, color_arr.size())
			for idx: int in range(max_dots):
				var col_v: Variant = color_arr[idx]
				if col_v is Color:
					contents.add_child(CircleDot.new(col_v as Color, 5.5))

		if not is_exit:
			var raw_names: Variant = item.get("resident_names", PackedStringArray())
			var names_str: String = ""
			if raw_names is PackedStringArray:
				var pnames: PackedStringArray = raw_names as PackedStringArray
				if not pnames.is_empty():
					names_str = "·".join(pnames)
			elif raw_names is Array:
				var name_parts: PackedStringArray = PackedStringArray()
				for n_v: Variant in (raw_names as Array):
					name_parts.append(String(n_v))
				if not name_parts.is_empty():
					names_str = "·".join(name_parts)
			var status_txt: String = names_str if not names_str.is_empty() else "外出中"
			var status_lbl: Label = _make_drawer_section_label(status_txt, Color("#0E6AC7") if occupied else STREET_NOTE)
			status_lbl.add_theme_font_size_override("font_size", 10)
			contents.add_child(status_lbl)

		var captured_door_id: String = door_id
		pin.pressed.connect(func() -> void: lobby_door_pin_clicked.emit(captured_door_id))
		lobby_door_pin_layer.add_child(pin)
		pin.custom_minimum_size = contents.get_combined_minimum_size() + Vector2(16, 8)
		pin.reset_size()
		_lobby_door_pins[door_id] = pin

	for old_id: String in _lobby_door_pins.keys():
		if not retained.has(old_id):
			var old_pin: Button = _lobby_door_pins[old_id]
			if is_instance_valid(old_pin):
				lobby_door_pin_layer.remove_child(old_pin)
				old_pin.queue_free()
			_lobby_door_pins.erase(old_id)


func set_lobby_door_pin_hovered(door_id: String) -> void:
	var target: String = door_id.strip_edges()
	if target == _lobby_hovered_door_id:
		return
	var prev_pin: Button = _lobby_door_pins.get(_lobby_hovered_door_id, null) as Button
	if prev_pin != null and is_instance_valid(prev_pin):
		_navigation_button(prev_pin, false, 12, 8, 3)
	_lobby_hovered_door_id = target
	var next_pin: Button = _lobby_door_pins.get(_lobby_hovered_door_id, null) as Button
	if next_pin != null and is_instance_valid(next_pin):
		_navigation_button(next_pin, true, 12, 8, 3)


func update_lobby_door_pin_positions(cam: Camera3D, anchors: Dictionary) -> void:
	if not _lobby_view or cam == null or lobby_door_pin_layer == null:
		return
	var bounds: Vector2 = root_ctrl.size
	if bounds.x <= 1.0 or bounds.y <= 1.0:
		var vp: Viewport = get_viewport()
		bounds = vp.get_visible_rect().size if vp != null else Vector2(1280.0, 800.0)
	var placed: Array[Rect2] = []
	for door_id: String in _lobby_door_pins.keys():
		var pin: Button = _lobby_door_pins[door_id]
		if not is_instance_valid(pin):
			continue
		var anchor_var: Variant = anchors.get(door_id, Vector3.INF)
		var anchor: Vector3 = anchor_var as Vector3 if anchor_var is Vector3 else Vector3.INF
		var is_vis: bool = anchor.is_finite() and not cam.is_position_behind(anchor) and cam.is_position_in_frustum(anchor)
		pin.visible = is_vis
		if not is_vis:
			continue
		var projected: Vector2 = cam.unproject_position(anchor) - Vector2(pin.size.x * 0.5, pin.size.y)
		var safe_min: Vector2 = Vector2(VIEWPORT_MARGIN_X, VIEWPORT_MARGIN_TOP)
		var safe_max: Vector2 = (bounds - pin.size - Vector2(104.0, VIEWPORT_MARGIN_BOTTOM)).max(safe_min)
		pin.position = projected.clamp(safe_min, safe_max)
		for row: int in range(placed.size() + 1):
			var step_height: float = pin.size.y + 4.0
			var offset: float = float(ceili(float(row) / 2.0)) * step_height * (-1.0 if row % 2 == 1 else 1.0)
			pin.position.y = clampf(projected.y + offset, safe_min.y, safe_max.y)
			var rect: Rect2 = pin.get_rect().grow(2.0)
			var overlaps: bool = false
			for other: Rect2 in placed:
				if other.intersects(rect):
					overlaps = true
					break
			if not overlaps:
				break
		placed.append(pin.get_rect())


func clear_lobby_door_pins() -> void:
	for pin: Button in _lobby_door_pins.values():
		if is_instance_valid(pin):
			if lobby_door_pin_layer != null and pin.get_parent() == lobby_door_pin_layer:
				lobby_door_pin_layer.remove_child(pin)
			pin.queue_free()
	_lobby_door_pins.clear()
	_lobby_hovered_door_id = ""


func _build_unit_picker() -> void:
	unit_picker_overlay = ColorRect.new()
	unit_picker_overlay.name = "UnitPickerOverlay"
	unit_picker_overlay.color = Color(0.13, 0.22, 0.35, 0.24)
	unit_picker_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	unit_picker_overlay.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			hide_unit_picker()
			unit_picker_overlay.accept_event()
	)
	unit_picker_overlay.hide()
	root_ctrl.add_child(unit_picker_overlay)

	unit_picker_card = PanelContainer.new()
	unit_picker_card.name = "UnitPickerCard"
	unit_picker_card.add_theme_stylebox_override("panel", _paper_style(20, 14, 11, 0.97))
	unit_picker_overlay.add_child(unit_picker_card)
	var body: VBoxContainer = VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	unit_picker_card.add_child(body)

	var header: HBoxContainer = HBoxContainer.new()
	body.add_child(header)
	_unit_picker_title = _make_drawer_section_label("", STREET_INK)
	_unit_picker_title.add_theme_font_size_override("font_size", 15)
	_unit_picker_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_unit_picker_title)
	var close: Button = _make_world_button("✕")
	close.pressed.connect(hide_unit_picker)
	header.add_child(close)

	_unit_picker_scroll = ScrollContainer.new()
	_unit_picker_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_unit_picker_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_unit_picker_scroll)
	_unit_picker_list = VBoxContainer.new()
	_unit_picker_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_unit_picker_list.add_theme_constant_override("separation", 6)
	_unit_picker_scroll.add_child(_unit_picker_list)
	root_ctrl.resized.connect(_position_unit_picker)


func show_unit_picker(building_title: String, units: Array[Dictionary], screen_pos: Vector2 = Vector2.ZERO) -> void:
	_unit_picker_title.text = building_title
	_unit_picker_origin = screen_pos
	var was_open: bool = is_unit_picker_open()
	for child: Node in _unit_picker_list.get_children():
		_unit_picker_list.remove_child(child)
		child.queue_free()
	for unit: Dictionary in units:
		_add_unit_picker_row(unit)
	unit_picker_overlay.show()
	_position_unit_picker()
	if not was_open:
		_unit_picker_scroll.scroll_vertical = 0
		modal_visibility_changed.emit(true)


func _add_unit_picker_row(unit: Dictionary) -> void:
	var card: PanelContainer = PanelContainer.new()
	card.add_theme_stylebox_override("panel", _make_capsule_style(Color("#F5FAFF"), Color("#D6E6F5"), 12, 8, 5))
	_unit_picker_list.add_child(card)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)
	var badge: PanelContainer = PanelContainer.new()
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.add_theme_stylebox_override("panel", _make_capsule_style(Color("#EAF5FF"), Color("#B9DCF9"), 10, 7, 3))
	badge.add_child(_make_drawer_section_label(str(unit["unit_label"]), STREET_ACTION))
	row.add_child(badge)

	var details: VBoxContainer = VBoxContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(details)
	var title: Label = _make_drawer_section_label(str(unit["display_name"]), STREET_INK)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	details.add_child(title)
	var occupants: HBoxContainer = HBoxContainer.new()
	details.add_child(occupants)
	var residents: Array[Dictionary] = unit["residents"]
	var names: PackedStringArray = []
	for resident: Dictionary in residents:
		if names.size() < 4:
			occupants.add_child(CircleDot.new(resident["accent_color"], 6.0))
		names.append(str(resident["label"]))
	var status: String = "当前外出中" if names.is_empty() else " / ".join(names)
	var resident_label: Label = _make_drawer_section_label(status, STREET_NOTE)
	resident_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	resident_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.tooltip_text = status
	occupants.add_child(resident_label)

	if not bool(unit["is_open"]):
		var closed: Label = _make_drawer_section_label("已打烊", STREET_NOTE)
		closed.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(closed)
	var enter: Button = _make_world_button("进入", true)
	enter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var space_id: String = str(unit["space_id"])
	enter.pressed.connect(func() -> void:
		hide_unit_picker()
		enter_space_requested.emit(space_id)
	)
	row.add_child(enter)


func _position_unit_picker() -> void:
	if not is_unit_picker_open():
		return
	var bounds: Vector2 = root_ctrl.size
	var desired_height: float = 58.0 + 54.0 * _unit_picker_list.get_child_count()
	unit_picker_card.size = Vector2(minf(460.0, bounds.x - 28.0), minf(desired_height, bounds.y - 80.0))
	var center: Vector2 = _unit_picker_origin
	if center.is_zero_approx():
		center = bounds * Vector2(0.5, 0.56)
	var margin: Vector2 = Vector2(14, 14)
	var max_position: Vector2 = (bounds - unit_picker_card.size - margin).max(margin)
	unit_picker_card.position = (center - unit_picker_card.size * 0.5).clamp(margin, max_position)


func hide_unit_picker() -> void:
	if is_unit_picker_open():
		unit_picker_overlay.hide()
		modal_visibility_changed.emit(modal_backdrop != null and modal_backdrop.visible)


func is_unit_picker_open() -> bool:
	return unit_picker_overlay != null and unit_picker_overlay.visible


func set_empty_room_state(is_empty: bool, space_display_name: String = "") -> void:
	_empty_room = is_empty
	_room_stats.modulate = Color("#A2ADBA") if is_empty else Color.WHITE
	affinity_badge.visible = not is_empty
	prompt_input.editable = not is_empty
	quick_toggle_btn.disabled = is_empty
	set_thinking_state(_is_thinking and not is_empty)
	if is_empty:
		_set_quick_popover_open(false)
		set_focus_agent_display("当前无人", Color("#A2ADBA"))
		update_stats(0.0, 0.0, 0.0, 0.0, 0.0)
		update_current_action("暂无在场成员", "normal", 0.0)
		prompt_input.placeholder_text = "房间暂时无人，可点击右侧「成员」邀请前来或自由装潢…"
		focus_agent_label.tooltip_text = space_display_name
	else:
		focus_agent_label.tooltip_text = ""


func _build_api_modal() -> void:
	modal_backdrop = ColorRect.new()
	modal_backdrop.name = "ApiModalBackdrop"
	modal_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_backdrop.color = Color(0.06, 0.09, 0.16, 0.54)
	modal_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_backdrop.visible = false
	root_ctrl.add_child(modal_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	modal_backdrop.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(460, 0)
	card.add_theme_stylebox_override(
		"panel",
		ThemeHelper.make_panel_style(Color(0.99, 0.995, 1.0, 0.98), STREET_LINE, 16, 2, 22, 18)
	)
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	card.add_child(vbox)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	vbox.add_child(title_row)
	title_row.add_child(SlantedAccent.new(STREET_ACTION, Vector2(9, 20), 4.0))

	var title := Label.new()
	title.text = "LLM API 设置（兼容 OpenAI / DeepSeek / Qwen）"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", STREET_INK)
	title_row.add_child(title)

	var desc := Label.new()
	desc.text = "配置保存到 user://llm_config.cfg（优先级高于环境变量）。清空 Key 即可恢复零配置离线模拟大脑。"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.add_theme_font_size_override("font_size", 12)
	desc.add_theme_color_override("font_color", Color("#516278"))
	vbox.add_child(desc)

	url_input = _add_modal_field(vbox, "API Base URL", "例如：https://api.deepseek.com/v1")
	key_input = _add_modal_field(vbox, "API Key", "留空则使用离线模拟大脑")
	key_input.secret = true
	model_input = _add_modal_field(vbox, "Model Name", "例如：deepseek-chat / qwen-plus / gpt-4o-mini")

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(btn_row)

	var clear_btn := Button.new()
	clear_btn.text = "清空回退离线"
	clear_btn.pressed.connect(func() -> void:
		key_input.text = ""
		api_config_cleared.emit()
		close_api_modal()
	)
	btn_row.add_child(clear_btn)

	var cancel_btn := Button.new()
	cancel_btn.text = "取消"
	cancel_btn.pressed.connect(close_api_modal)
	btn_row.add_child(cancel_btn)

	var save_btn := Button.new()
	save_btn.text = "保存配置"
	save_btn.add_theme_stylebox_override("normal", ThemeHelper.make_button_style(STREET_ACTION, Color("#0E74D8"), 9))
	save_btn.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	save_btn.pressed.connect(func() -> void:
		api_config_saved.emit(url_input.text, key_input.text, model_input.text)
		close_api_modal()
	)
	btn_row.add_child(save_btn)


func _add_modal_field(parent: VBoxContainer, label_text: String, placeholder: String) -> LineEdit:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	parent.add_child(box)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", 13)
	box.add_child(lbl)

	var le := LineEdit.new()
	le.placeholder_text = placeholder
	box.add_child(le)
	return le


# =============================================================================
# Public API (All Legacy Methods Preserved + V4.0 Drawer & Focus Extensions)
# =============================================================================
func populate_api_fields(url: String, key: String, model: String) -> void:
	if url_input != null:
		url_input.text = url
	if key_input != null:
		key_input.text = key
	if model_input != null:
		model_input.text = model


func open_api_modal() -> void:
	hide_furniture_popup()
	close_all_drawers()
	if modal_backdrop != null:
		modal_backdrop.visible = true
	modal_visibility_changed.emit(true)


func close_api_modal() -> void:
	if modal_backdrop != null:
		modal_backdrop.visible = false
	modal_visibility_changed.emit(is_unit_picker_open())


func set_mode_indicator(is_online: bool, status_text: String) -> void:
	if mode_label != null:
		mode_label.text = status_text
	if mode_dot != null:
		mode_dot.color = Color("#22C55E") if is_online else Color("#F59E0B")
		mode_dot.tooltip_text = status_text


func set_day_number(day_num: int) -> void:
	_current_day = maxi(1, day_num)
	if day_label != null:
		day_label.text = "第 %d 天" % _current_day


func set_room_title(room_title: String) -> void:
	if room_name_label != null:
		var clean: String = room_title.strip_edges()
		if not clean.is_empty():
			room_name_label.text=clean.trim_prefix("🏠").trim_prefix("🗺").trim_prefix("🏢").trim_prefix("️").strip_edges()

func set_focus_agent_display(display_name: String, accent_color: Color) -> void:
	var clean: String = display_name.strip_edges()
	if clean.is_empty():
		clean = "亚子"
	if focus_agent_label != null:
		focus_agent_label.text = clean
	if focus_agent_dot != null:
		focus_agent_dot.color = accent_color
	if prompt_input != null:
		prompt_input.placeholder_text = "跟%s聊聊天，或安排日程..." % clean


func update_affinity_display(affinity: float, tier_id: String, tier_cn: String, delta_flash: float = 0.0) -> void:
	if affinity_badge == null or affinity_label == null:
		return
	var norm_tier: String = tier_id.strip_edges().to_lower()
	var bg_col: Color = Color("#F1F5F9")
	var border_col: Color = Color("#CBD5E1")
	var txt_col: Color = Color("#475569")
	var prefix: String = "·"
	var fallback_cn: String = "疏离平淡"

	match norm_tier:
		"close":
			bg_col = Color("#FDF2F8")
			border_col = Color("#F9A8D4")
			txt_col = Color("#BE185D")
			prefix = "♥"
			fallback_cn = "信赖挚友"
		"friendly":
			bg_col = Color("#EFF8FF")
			border_col = Color("#93C5FD")
			txt_col = Color("#0E6AC7")
			prefix = "♪"
			fallback_cn = "友好伙伴"
		"distant":
			bg_col = Color("#F1F5F9")
			border_col = Color("#CBD5E1")
			txt_col = Color("#475569")
			prefix = "·"
			fallback_cn = "疏离平淡"
		"guarded":
			bg_col = Color("#FEF3C7")
			border_col = Color("#FCD34D")
			txt_col = Color("#B45309")
			prefix = "!"
			fallback_cn = "戒备反感"
		"hostile":
			bg_col = Color("#FEE2E2")
			border_col = Color("#FCA5A5")
			txt_col = Color("#B91C1C")
			prefix = "✕"
			fallback_cn = "极度抵触"

	var clean_tier_cn: String = tier_cn.strip_edges()
	if clean_tier_cn.is_empty():
		clean_tier_cn = fallback_cn
	var score_int: int = roundi(affinity)
	var score_str: String = "0"
	if score_int > 0:
		score_str = "+%d" % score_int
	elif score_int < 0:
		score_str = "%d" % score_int

	affinity_badge.add_theme_stylebox_override("panel", _make_capsule_style(bg_col, border_col, 9, 7, 1))
	affinity_label.add_theme_color_override("font_color", txt_col)
	affinity_label.text = "%s %s %s" % [prefix, clean_tier_cn, score_str]

	if absf(delta_flash) >= 0.5 and is_inside_tree():
		if _affinity_tween != null and _affinity_tween.is_valid():
			_affinity_tween.kill()
			_affinity_tween = null
		var badge_size: Vector2 = affinity_badge.size
		if badge_size.x <= 1.0 or badge_size.y <= 1.0:
			badge_size = affinity_badge.get_combined_minimum_size()
		affinity_badge.pivot_offset = badge_size * 0.5
		affinity_badge.scale = Vector2(1.12, 1.12)
		_affinity_tween = create_tween()
		_affinity_tween.tween_property(affinity_badge, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	elif not is_inside_tree():
		affinity_badge.scale = Vector2.ONE


func set_camera_zoomed(is_zoomed: bool) -> void:
	_is_camera_zoomed = is_zoomed
	if overview_reset_btn == null:
		return
	if _overview_btn_tween != null and _overview_btn_tween.is_valid():
		_overview_btn_tween.kill()
		_overview_btn_tween = null

	if is_zoomed:
		overview_reset_btn.visible = true
		if is_inside_tree():
			_overview_btn_tween = create_tween()
			_overview_btn_tween.tween_property(overview_reset_btn, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		else:
			overview_reset_btn.modulate.a = 1.0
	else:
		if is_inside_tree() and overview_reset_btn.visible:
			_overview_btn_tween = create_tween()
			_overview_btn_tween.tween_property(overview_reset_btn, "modulate:a", 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			_overview_btn_tween.tween_callback(func() -> void:
				if not _is_camera_zoomed and overview_reset_btn != null:
					overview_reset_btn.visible = false
			)
		else:
			overview_reset_btn.modulate.a = 0.0
			overview_reset_btn.visible = false


func is_any_drawer_open() -> bool:
	return (not _active_drawer.is_empty()) or _quick_popover_open


func close_all_drawers() -> void:
	var changed: bool = false
	if not _active_drawer.is_empty():
		_active_drawer = ""
		_apply_drawer_visibility()
		changed = true
	if _quick_popover_open:
		_set_quick_popover_open(false)
		changed = true
	if not changed:
		# Ensure DOM states stay synchronized even if called defensively
		if roster_drawer_card != null:
			roster_drawer_card.visible = false
		if decor_drawer_card != null:
			decor_drawer_card.visible = false
		if schedule_drawer_card != null:
			schedule_drawer_card.visible = false
		if log_drawer_card != null:
			log_drawer_card.visible = false
		if diary_drawer_card != null:
			diary_drawer_card.visible = false
		if quick_popover_card != null:
			quick_popover_card.visible = false
		_update_negotiation_bar_position()


func update_clock(time_str: String) -> void:
	if clock_label != null and clock_label.text != time_str:
		clock_label.text = time_str
	if clock_btn != null and clock_btn.text != time_str:
		clock_btn.text = time_str


func update_clock_with_phase(time_str: String, hour_float: float) -> void:
	var display: String = time_str
	clock_btn.tooltip_text="切换时段　·　"+("夜晚" if hour_float>=19. or hour_float<6. else "白天")
	if clock_label != null and clock_label.text != display:
		clock_label.text = display
	if clock_btn != null and clock_btn.text != display:
		clock_btn.text = display


static func _phase_icon_for_hour(hour_float: float) -> String:
	var h: float = fposmod(hour_float, 24.0)
	if h >= 5.0 and h < 7.5:
		return "🌅"
	if h >= 7.5 and h < 16.5:
		return "☀️"
	if h >= 16.5 and h < 18.75:
		return "🌇"
	if h >= 18.75 and h < 20.75:
		return "🌆"
	return "🌙"


func update_stats(energy: float, hunger: float, mood: float, stress: float, social: float = -1.0) -> void:
	if energy_bar == null:
		return
	energy_bar.value = energy
	energy_val.text = "%d" % roundi(energy)
	hunger_bar.value = hunger
	hunger_val.text = "%d" % roundi(hunger)
	mood_bar.value = mood
	mood_val.text = "%d" % roundi(mood)
	stress_bar.value = stress
	stress_val.text = "%d" % roundi(stress)
	stress_bar.add_theme_stylebox_override("fill", _stress_high_fill if stress > 70.0 else _stress_normal_fill)
	if social >= 0.0 and social_bar != null and social_val != null:
		social_bar.value = social
		social_val.text = "%d" % roundi(social)


func show_negotiation_bar(agent_id: String, speaker_name: String, prompt_text: String, options: Array[Dictionary]) -> void:
	if negotiation_card == null or negotiation_prompt_lbl == null or negotiation_btn_box == null:
		return
	if options.is_empty():
		hide_negotiation_bar()
		return

	_negotiation_agent_id = agent_id
	_set_quick_popover_open(false)

	var clean_speaker: String = speaker_name.strip_edges()
	var clean_prompt: String = prompt_text.strip_edges()
	if clean_prompt.is_empty():
		clean_prompt = "这件事能商量一下吗？"
	if not clean_speaker.is_empty():
		negotiation_prompt_lbl.text = "💬 %s：%s" % [clean_speaker, clean_prompt]
	else:
		negotiation_prompt_lbl.text = "💬 %s" % clean_prompt

	for old_child: Node in negotiation_btn_box.get_children():
		negotiation_btn_box.remove_child(old_child)
		old_child.queue_free()

	for opt_idx: int in range(options.size()):
		var opt: Dictionary = options[opt_idx]
		var opt_id: String = String(opt.get("id", "")).strip_edges()
		var opt_label: String = String(opt.get("label", "")).strip_edges()
		if opt_id.is_empty() or opt_label.is_empty():
			continue
		var btn: Button = Button.new()
		btn.name = "NegOpt_%s" % opt_id
		btn.text = opt_label
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.custom_minimum_size = Vector2(0, 26)
		btn.add_theme_font_size_override("font_size", 11)
		_apply_negotiation_btn_style(btn, opt_id)
		var captured_opt_id: String = opt_id
		btn.pressed.connect(func() -> void:
			negotiation_choice_selected.emit(_negotiation_agent_id, captured_opt_id)
		)
		negotiation_btn_box.add_child(btn)

	if negotiation_btn_box.get_child_count() == 0:
		hide_negotiation_bar()
		return

	negotiation_card.visible = true
	_update_negotiation_bar_position()

	if _negotiation_tween != null and _negotiation_tween.is_valid():
		_negotiation_tween.kill()
		_negotiation_tween = null

	if is_inside_tree():
		negotiation_card.modulate.a = 0.0
		_negotiation_tween = create_tween()
		_negotiation_tween.tween_property(negotiation_card, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		negotiation_card.modulate.a = 1.0


func hide_negotiation_bar() -> void:
	_negotiation_agent_id = ""
	if _negotiation_tween != null and _negotiation_tween.is_valid():
		_negotiation_tween.kill()
		_negotiation_tween = null
	if negotiation_card != null:
		negotiation_card.visible = false
		negotiation_card.modulate.a = 1.0
		_update_negotiation_bar_position()


func is_negotiation_bar_open() -> bool:
	return negotiation_card != null and negotiation_card.visible


func _apply_negotiation_btn_style(btn: Button, opt_id: String) -> void:
	match opt_id:
		"accept_rest":
			btn.add_theme_stylebox_override("normal", _make_capsule_style(Color("#ECFDF5"), Color("#6EE7B7"), 13, 12, 3))
			btn.add_theme_stylebox_override("hover", _make_capsule_style(Color("#D1FAE5"), Color("#34D399"), 13, 12, 3))
			btn.add_theme_stylebox_override("pressed", _make_capsule_style(Color("#0F766E"), Color("#0D5F59"), 13, 12, 3))
			btn.add_theme_color_override("font_color", Color("#0F766E"))
			btn.add_theme_color_override("font_hover_color", Color("#0B5D56"))
			btn.add_theme_color_override("font_pressed_color", Color.WHITE)
		"compromise_short":
			btn.add_theme_stylebox_override("normal", _make_capsule_style(Color("#EFF8FF"), Color("#93C5FD"), 13, 12, 3))
			btn.add_theme_stylebox_override("hover", _make_capsule_style(Color("#DBEAFE"), Color("#60A5FA"), 13, 12, 3))
			btn.add_theme_stylebox_override("pressed", _make_capsule_style(STREET_ACTION, Color("#0E74D8"), 13, 12, 3))
			btn.add_theme_color_override("font_color", Color("#0E6AC7"))
			btn.add_theme_color_override("font_hover_color", Color("#0B5BB0"))
			btn.add_theme_color_override("font_pressed_color", Color.WHITE)
		"force_obey":
			btn.add_theme_stylebox_override("normal", _make_capsule_style(Color("#FFF5F5"), Color("#FCA5A5"), 13, 12, 3))
			btn.add_theme_stylebox_override("hover", _make_capsule_style(Color("#FEE2E2"), Color("#F87171"), 13, 12, 3))
			btn.add_theme_stylebox_override("pressed", _make_capsule_style(Color("#DC2626"), Color("#B91C1C"), 13, 12, 3))
			btn.add_theme_color_override("font_color", Color("#B91C1C"))
			btn.add_theme_color_override("font_hover_color", Color("#991B1B"))
			btn.add_theme_color_override("font_pressed_color", Color.WHITE)
		_:
			btn.add_theme_stylebox_override("normal", _make_capsule_style(Color("#F3F7FC"), Color("#C6D9ED"), 13, 12, 3))
			btn.add_theme_stylebox_override("hover", _make_capsule_style(Color("#E3F0FF"), STREET_ACTION, 13, 12, 3))
			btn.add_theme_stylebox_override("pressed", _make_capsule_style(STREET_ACTION, Color("#0E74D8"), 13, 12, 3))
			btn.add_theme_color_override("font_color", STREET_INK)
			btn.add_theme_color_override("font_hover_color", Color("#0E6AC7"))
			btn.add_theme_color_override("font_pressed_color", Color.WHITE)


func update_current_action(title: String, emotion: String, progress_0_1: float) -> void:
	if current_action_label != null:
		current_action_label.text = title
	if current_emotion_label != null:
		current_emotion_label.text = ChibiAgent.emotion_to_kaomoji(emotion)
	if action_progress_bar != null:
		action_progress_bar.value = clampf(progress_0_1 * 100.0, 0.0, 100.0)


func update_schedule_list(queue: Array[Dictionary]) -> void:
	_schedule_count = queue.size()
	if schedule_drawer_btn != null:
		schedule_drawer_btn.text = "📋 日程 (%d)" % _schedule_count if _schedule_count > 0 else "日程"

	if schedule_list_box == null:
		return
	for child: Node in schedule_list_box.get_children():
		schedule_list_box.remove_child(child)
		child.queue_free()

	if queue.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "暂无待办，小人正自主生活中~"
		empty_lbl.add_theme_font_size_override("font_size", 11)
		empty_lbl.add_theme_color_override("font_color", Color("#64748B"))
		schedule_list_box.add_child(empty_lbl)
		return

	for i: int in range(queue.size()):
		var step: Dictionary = queue[i]
		var lbl := Label.new()
		var act_cn: String = action_to_cn(String(step.get("action", "")))
		var tgt_cn: String = target_to_cn(String(step.get("target", "")))
		var dur: int = roundi(float(step.get("duration", 10.0)))
		lbl.text = "%d. %s · %s (%ds)" % [i + 1, act_cn, tgt_cn, dur]
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", STREET_INK)
		schedule_list_box.add_child(lbl)


func update_day_plan_view(day_num: int, day_plan: Array[Dictionary], queue: Array[Dictionary]) -> void:
	_schedule_count = queue.size()
	if schedule_drawer_btn != null:
		schedule_drawer_btn.text = "📋 日程 (%d)" % _schedule_count if _schedule_count > 0 else "日程"

	if schedule_list_box == null:
		return
	for child: Node in schedule_list_box.get_children():
		schedule_list_box.remove_child(child)
		child.queue_free()

	# Section 1: Instant Queue
	schedule_list_box.add_child(_make_drawer_section_label("即时队列", Color("#0E6AC7")))
	if queue.is_empty():
		var q_empty: Label = Label.new()
		q_empty.text = "当前无插队指令"
		q_empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
		q_empty.add_theme_font_size_override("font_size", 11)
		q_empty.add_theme_color_override("font_color", Color("#64748B"))
		schedule_list_box.add_child(q_empty)
	else:
		for i: int in range(queue.size()):
			var step: Dictionary = queue[i]
			var act_cn: String = action_to_cn(String(step.get("action", "")))
			var tgt_cn: String = target_to_cn(String(step.get("target", "")))
			var dur: int = roundi(float(step.get("duration", 10.0)))
			var q_lbl: Label = Label.new()
			q_lbl.text = "%d. %s · %s (%ds)" % [i + 1, act_cn, tgt_cn, dur]
			q_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			q_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			q_lbl.add_theme_font_size_override("font_size", 11)
			q_lbl.add_theme_color_override("font_color", STREET_INK)
			schedule_list_box.add_child(q_lbl)

	schedule_list_box.add_child(_make_drawer_hdivider())

	# Section 2: Day X Daily Plan
	var safe_day: int = maxi(1, day_num)
	schedule_list_box.add_child(_make_drawer_section_label("Day %d 每日计划" % safe_day, Color("#0E6AC7")))
	if day_plan.is_empty():
		var p_empty: Label = Label.new()
		p_empty.text = "今日尚无固定作息，自由安排中~"
		p_empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p_empty.add_theme_font_size_override("font_size", 11)
		p_empty.add_theme_color_override("font_color", Color("#64748B"))
		schedule_list_box.add_child(p_empty)
		return

	for item_idx: int in range(day_plan.size()):
		var item: Dictionary = day_plan[item_idx]
		var hour_val: float = float(item.get("hour", 8.0))
		var hm_str: String = _format_hour_hm(hour_val)
		var act_cn: String = action_to_cn(String(item.get("action", "")))
		var tgt_str: String = String(item.get("target", "")).strip_edges()
		var note: String = String(item.get("note", "")).strip_edges()
		var done: bool = bool(item.get("done", false))
		var prefix: String = "✓" if done else "○"

		var line_text: String = "%s %s %s" % [prefix, hm_str, act_cn]
		if not note.is_empty():
			line_text = "%s · %s" % [line_text, note]
		elif not tgt_str.is_empty():
			line_text = "%s · %s" % [line_text, target_to_cn(tgt_str)]

		var p_lbl: Label = Label.new()
		p_lbl.text = line_text
		p_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		p_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p_lbl.add_theme_font_size_override("font_size", 11)
		p_lbl.add_theme_color_override("font_color", Color("#5E8A78") if done else STREET_INK)
		schedule_list_box.add_child(p_lbl)


func update_diary_view(
	char_name: String,
	diary_entries: Array[Dictionary],
	long_term_memories: Array[String],
	mark_unread: bool = false
) -> void:
	if diary_header_label != null:
		var clean_name: String = char_name.strip_edges()
		diary_header_label.text = "%s的手账本" % clean_name if not clean_name.is_empty() else "每晚手账本"

	if diary_list_box != null:
		for child: Node in diary_list_box.get_children():
			diary_list_box.remove_child(child)
			child.queue_free()

		# Section 1: Core Cross-Day Memories
		diary_list_box.add_child(_make_drawer_section_label("✦ 核心跨天记忆", Color("#0E6AC7")))
		if long_term_memories.is_empty():
			var mem_empty: Label = Label.new()
			mem_empty.text = "暂未沉淀跨天核心记忆"
			mem_empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
			mem_empty.add_theme_font_size_override("font_size", 11)
			mem_empty.add_theme_color_override("font_color", Color("#64748B"))
			diary_list_box.add_child(mem_empty)
		else:
			var mem_card: PanelContainer = PanelContainer.new()
			mem_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
			mem_card.add_theme_stylebox_override("panel", _make_capsule_style(Color("#F3F8FF"), Color("#D4E7FA"), 10, 9, 6))
			diary_list_box.add_child(mem_card)

			var mem_vbox: VBoxContainer = VBoxContainer.new()
			mem_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
			mem_vbox.add_theme_constant_override("separation", 3)
			mem_card.add_child(mem_vbox)

			for mem_idx: int in range(long_term_memories.size()):
				var mem_text: String = long_term_memories[mem_idx].strip_edges()
				if mem_text.is_empty():
					continue
				var mem_lbl: Label = Label.new()
				mem_lbl.text = "• %s" % mem_text
				mem_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				mem_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				mem_lbl.add_theme_font_size_override("font_size", 11)
				mem_lbl.add_theme_color_override("font_color", STREET_INK)
				mem_vbox.add_child(mem_lbl)

		diary_list_box.add_child(_make_drawer_hdivider())

		# Section 2: Nightly Sleep Diary (Reverse Chronological Order)
		diary_list_box.add_child(_make_drawer_section_label("🌙 每晚睡眠手账", Color("#0E6AC7")))
		if diary_entries.is_empty():
			var hint_lbl: Label = Label.new()
			hint_lbl.text = "夜晚 20:30 后在床上安稳入睡，会自动写下今日手账与明日计划~"
			hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hint_lbl.add_theme_font_size_override("font_size", 11)
			hint_lbl.add_theme_color_override("font_color", Color("#64748B"))
			diary_list_box.add_child(hint_lbl)
		else:
			var sorted_entries: Array[Dictionary] = []
			for raw_entry: Dictionary in diary_entries:
				sorted_entries.append(raw_entry)
			sorted_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return int(a.get("day", 0)) > int(b.get("day", 0))
			)
			for entry_idx: int in range(sorted_entries.size()):
				var entry: Dictionary = sorted_entries[entry_idx]
				var entry_day: int = maxi(1, int(entry.get("day", 1)))
				var summary: String = String(entry.get("summary", "")).strip_edges()
				var mood_note: String = String(entry.get("mood_note", "")).strip_edges()

				var entry_card: PanelContainer = PanelContainer.new()
				entry_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
				entry_card.add_theme_stylebox_override("panel", _make_capsule_style(Color(1.0, 0.996, 0.992, 0.94), Color("#DCEBFA"), 10, 9, 6))
				diary_list_box.add_child(entry_card)

				var entry_vbox: VBoxContainer = VBoxContainer.new()
				entry_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
				entry_vbox.add_theme_constant_override("separation", 3)
				entry_card.add_child(entry_vbox)

				var day_lbl: Label = Label.new()
				day_lbl.text = "Day %d" % entry_day
				day_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				day_lbl.add_theme_font_size_override("font_size", 11)
				day_lbl.add_theme_color_override("font_color", Color("#0E6AC7"))
				entry_vbox.add_child(day_lbl)

				if not summary.is_empty():
					var sum_lbl: Label = Label.new()
					sum_lbl.text = summary
					sum_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					sum_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
					sum_lbl.add_theme_font_size_override("font_size", 11)
					sum_lbl.add_theme_color_override("font_color", STREET_INK)
					entry_vbox.add_child(sum_lbl)

				if not mood_note.is_empty():
					var mood_lbl: Label = Label.new()
					mood_lbl.text = "💭 %s" % mood_note
					mood_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					mood_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
					mood_lbl.add_theme_font_size_override("font_size", 10)
					mood_lbl.add_theme_color_override("font_color", STREET_NOTE)
					entry_vbox.add_child(mood_lbl)

	if mark_unread and _active_drawer != "diary":
		_has_unread_diary = true
		if diary_unread_dot != null:
			diary_unread_dot.visible = true


func _affinity_tier_visuals(affinity: float, tier_id: String = "") -> Dictionary:
	var norm_tier: String = tier_id.strip_edges().to_lower()
	if norm_tier.is_empty():
		if affinity >= 60.0:
			norm_tier = "close"
		elif affinity >= 20.0:
			norm_tier = "friendly"
		elif affinity >= -20.0:
			norm_tier = "distant"
		elif affinity >= -60.0:
			norm_tier = "guarded"
		else:
			norm_tier = "hostile"

	var bg_col: Color = Color("#F1F5F9")
	var border_col: Color = Color("#CBD5E1")
	var txt_col: Color = Color("#475569")
	var prefix: String = "·"
	var fallback_cn: String = "疏离平淡"

	match norm_tier:
		"close":
			bg_col = Color("#FDF2F8")
			border_col = Color("#F9A8D4")
			txt_col = Color("#BE185D")
			prefix = "♥"
			fallback_cn = "信赖挚友"
		"friendly":
			bg_col = Color("#EFF8FF")
			border_col = Color("#93C5FD")
			txt_col = Color("#0E6AC7")
			prefix = "♪"
			fallback_cn = "友好伙伴"
		"distant":
			bg_col = Color("#F1F5F9")
			border_col = Color("#CBD5E1")
			txt_col = Color("#475569")
			prefix = "·"
			fallback_cn = "疏离平淡"
		"guarded":
			bg_col = Color("#FEF3C7")
			border_col = Color("#FCD34D")
			txt_col = Color("#B45309")
			prefix = "!"
			fallback_cn = "戒备反感"
		"hostile":
			bg_col = Color("#FEE2E2")
			border_col = Color("#FCA5A5")
			txt_col = Color("#B91C1C")
			prefix = "✕"
			fallback_cn = "极度抵触"

	var score_int: int = roundi(affinity)
	var score_str: String = "0"
	if score_int > 0:
		score_str = "+%d" % score_int
	elif score_int < 0:
		score_str = "%d" % score_int

	return {
		"bg": bg_col,
		"border": border_col,
		"text": txt_col,
		"prefix": prefix,
		"fallback_cn": fallback_cn,
		"score_str": score_str,
	}


func update_roster_view(
	roster_entries: Array[Dictionary],
	primary_char_id: String,
	active_guest_char_ids: Array[String]
) -> void:
	_update_roster_cards(roster_entries, primary_char_id, active_guest_char_ids)


func update_world_roster_view(entries: Array[Dictionary], current_space_id: String, in_district_view: bool) -> void:
	var current_count: int = 0
	var commuting_count: int = 0
	for entry: Dictionary in entries:
		if bool(entry.get("is_commuting", false)):
			commuting_count += 1
		elif not current_space_id.is_empty() and entry.get("space_id") == current_space_id:
			current_count += 1
	_update_roster_cards(entries, "", [], true, "" if in_district_view else current_space_id)
	roster_summary_label.text = "全城 %d 名学生 · 当前空间 %d 人 · 通勤中 %d 人" % [entries.size(), current_count, commuting_count]


func _update_roster_cards(
	roster_entries: Array[Dictionary], primary_char_id: String, active_guest_char_ids: Array[String],
	world_roster: bool = false, current_space_id: String = ""
) -> void:
	var guest_count: int = active_guest_char_ids.size()
	var total_in_room: int = (1 if not primary_char_id.strip_edges().is_empty() else 0) + guest_count
	var guests_full: bool = guest_count >= 2

	if roster_summary_label != null and not world_roster:
		roster_summary_label.text = "当前屋内：%d / 3 人（主住户 + 最多 2 位访客）" % total_in_room

	if roster_list_box == null:
		return

	for child: Node in roster_list_box.get_children():
		roster_list_box.remove_child(child)
		child.queue_free()

	for entry: Dictionary in roster_entries:
		var cid: String = String(entry.get("character_id", "")).strip_edges()
		if cid.is_empty():
			continue
		var dname: String = String(entry.get("display_name", cid)).strip_edges()
		var club: String = String(entry.get("school_or_club", "")).strip_edges()
		var raw_col: Variant = entry.get("accent_color", STREET_ACTION)
		var accent_col: Color = raw_col as Color if raw_col is Color else STREET_ACTION
		var aff_val: float = float(entry.get("affinity", entry.get("initial_player_affinity", 35.0)))
		var tier_id: String = String(entry.get("tier_id", ""))
		var aff_vis: Dictionary = _affinity_tier_visuals(aff_val, tier_id)

		var is_primary: bool = (cid == primary_char_id)
		var is_guest: bool = (not is_primary) and active_guest_char_ids.has(cid)

		var card: PanelContainer = PanelContainer.new()
		card.name = "RosterItem_%s" % cid
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if is_primary:
			card.add_theme_stylebox_override("panel", _make_capsule_style(U.MINT, U.FOAM, 18, 12, 9))
		elif is_guest:
			card.add_theme_stylebox_override("panel", _make_capsule_style(U.LILAC, U.SKY, 18, 12, 9))
		else:
			card.add_theme_stylebox_override("panel", _make_capsule_style(U.SOFT, U.LINE, 18, 12, 9))
		roster_list_box.add_child(card)

		var row_vbox: VBoxContainer = VBoxContainer.new()
		row_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_vbox.add_theme_constant_override("separation", 4)
		card.add_child(row_vbox)

		# Top line: accent dot + name + live affinity pill
		var top_line: HBoxContainer = HBoxContainer.new()
		top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_line.add_theme_constant_override("separation", 6)
		top_line.alignment = BoxContainer.ALIGNMENT_CENTER
		row_vbox.add_child(top_line)

		var dot: CircleDot = CircleDot.new(accent_col, 9.0, false)
		top_line.add_child(dot)

		var name_lbl: Label = Label.new()
		name_lbl.text = dname
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.add_theme_font_size_override("font_size", 15)
		name_lbl.add_theme_font_override("font", U.bold())
		name_lbl.add_theme_color_override("font_color", STREET_INK)
		top_line.add_child(name_lbl)

		var aff_pill: PanelContainer = PanelContainer.new()
		aff_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		aff_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		aff_pill.add_theme_stylebox_override(
			"panel",
			_make_capsule_style(aff_vis["bg"] as Color, aff_vis["border"] as Color, 8, 6, 1)
		)
		top_line.add_child(aff_pill)

		var aff_lbl: Label = Label.new()
		aff_lbl.text = "%s %s" % [String(aff_vis["prefix"]), String(aff_vis["score_str"])]
		aff_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		aff_lbl.add_theme_font_size_override("font_size", 13)
		aff_lbl.add_theme_color_override("font_color", aff_vis["text"] as Color)
		aff_pill.add_child(aff_lbl)
		if world_roster:
			aff_lbl.text = "%s %s" % [str(entry.get("tier_cn", "")), str(aff_vis["score_str"])]

		# Bottom line: academy/club subtitle + compact role/action capsules
		var bot_line: HBoxContainer = HBoxContainer.new()
		bot_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bot_line.add_theme_constant_override("separation", 5)
		bot_line.alignment = BoxContainer.ALIGNMENT_CENTER
		row_vbox.add_child(bot_line)

		var club_lbl: Label = Label.new()
		club_lbl.text = club
		club_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		club_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		club_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		club_lbl.add_theme_font_size_override("font_size", 13)
		club_lbl.add_theme_color_override("font_color", STREET_NOTE)
		bot_line.add_child(club_lbl)

		var captured_cid: String = cid
		if world_roster:
			var locate: Button = _make_world_button("前往", true)
			locate.pressed.connect(func() -> void: resident_locate_requested.emit(captured_cid))
			bot_line.add_child(locate)
			var invite: Button = _make_world_button("邀请")
			invite.disabled = current_space_id.is_empty() or (
				entry.get("space_id") == current_space_id and not bool(entry.get("is_commuting", false))
			)
			invite.pressed.connect(func() -> void: resident_invite_to_space_requested.emit(captured_cid))
			bot_line.add_child(invite)
			var location: Label = _make_drawer_section_label(str(entry.get("location_label", "")), STREET_NOTE)
			location.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			location.add_theme_font_size_override("font_size",13)
			location.text=location.text.trim_prefix("📍").trim_prefix("🚶").strip_edges()
			row_vbox.add_child(location)
		elif is_primary:
			var primary_tag: PanelContainer = PanelContainer.new()
			primary_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
			primary_tag.add_theme_stylebox_override("panel", _make_capsule_style(STREET_ACTION, Color("#0E74D8"), 10, 8, 2))
			bot_line.add_child(primary_tag)

			var primary_lbl: Label = Label.new()
			primary_lbl.text = "★ 主住户"
			primary_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			primary_lbl.add_theme_font_size_override("font_size", 10)
			primary_lbl.add_theme_color_override("font_color", Color.WHITE)
			primary_tag.add_child(primary_lbl)
		elif is_guest:
			var dismiss_btn: Button = _make_compact_drawer_btn("送别", Color("#9B7FD9"), Color("#7D60BE"), Color.WHITE)
			dismiss_btn.pressed.connect(func() -> void:
				guest_resident_toggle_requested.emit(captured_cid)
			)
			bot_line.add_child(dismiss_btn)

			var promote_btn: Button = _make_compact_drawer_btn("设为主住户", Color("#EFF8FF"), Color("#93C5FD"), Color("#0E6AC7"))
			promote_btn.pressed.connect(func() -> void:
				primary_resident_switch_requested.emit(captured_cid)
			)
			bot_line.add_child(promote_btn)
		else:
			var main_btn: Button = _make_compact_drawer_btn("设为主角", Color("#EFF8FF"), Color("#93C5FD"), Color("#0E6AC7"))
			main_btn.pressed.connect(func() -> void:
				primary_resident_switch_requested.emit(captured_cid)
			)
			bot_line.add_child(main_btn)

			var invite_btn: Button = _make_compact_drawer_btn(
				"邀来做客",
				Color("#F3EEFF") if not guests_full else Color("#EDF2F7"),
				Color("#C3AEEB") if not guests_full else Color("#CBD5E1"),
				Color("#6446A8") if not guests_full else Color("#94A3B8")
			)
			invite_btn.disabled = guests_full
			if guests_full:
				invite_btn.tooltip_text = "访客已满（最多 2 位访客，请先送别一位）"
				invite_btn.add_theme_stylebox_override("disabled", _make_capsule_style(Color("#EDF2F7"), Color("#CBD5E1"), 10, 8, 2))
				invite_btn.add_theme_color_override("font_disabled_color", Color("#94A3B8"))
			invite_btn.pressed.connect(func() -> void:
				guest_resident_toggle_requested.emit(captured_cid)
			)
			bot_line.add_child(invite_btn)


func update_decor_view(
	presets: Array[Dictionary],
	active_preset_id: String,
	zone_groups: Array[Dictionary],
	current_layout: Dictionary
) -> void:
	if decor_list_box == null:
		return

	for child: Node in decor_list_box.get_children():
		decor_list_box.remove_child(child)
		child.queue_free()

	# Section 1: One-click BA Theme Presets
	decor_list_box.add_child(_make_drawer_section_label("✦ 一键主题套间", Color("#0E6AC7")))

	var preset_vbox: VBoxContainer = VBoxContainer.new()
	preset_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preset_vbox.add_theme_constant_override("separation", 5)
	decor_list_box.add_child(preset_vbox)

	for preset: Dictionary in presets:
		var pid: String = String(preset.get("preset_id", "")).strip_edges()
		if pid.is_empty():
			continue
		var pname: String = String(preset.get("display_name", pid)).strip_edges()
		var psub: String = String(preset.get("subtitle", "")).strip_edges()
		var is_active: bool = (pid == active_preset_id)

		var pbtn: Button = Button.new()
		pbtn.name = "ThemePresetBtn_%s" % pid
		pbtn.text = ("✓ %s" % pname) if is_active else pname
		pbtn.tooltip_text = psub
		pbtn.focus_mode = Control.FOCUS_NONE
		pbtn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		pbtn.custom_minimum_size = Vector2(0, 30)
		pbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		pbtn.add_theme_font_size_override("font_size", 11)
		if is_active:
			var act_sb: StyleBoxFlat = _make_capsule_style(Color("#E3F2FF"), STREET_ACTION, 11, 10, 4)
			act_sb.set_border_width_all(2)
			pbtn.add_theme_stylebox_override("normal", act_sb)
			pbtn.add_theme_stylebox_override("hover", _make_capsule_style(Color("#D6EBFF"), STREET_ACTION, 11, 10, 4))
			pbtn.add_theme_stylebox_override("pressed", _make_capsule_style(STREET_ACTION, Color("#0E74D8"), 11, 10, 4))
			pbtn.add_theme_color_override("font_color", Color("#0B5BB0"))
			pbtn.add_theme_color_override("font_hover_color", Color("#0B5BB0"))
			pbtn.add_theme_color_override("font_pressed_color", Color.WHITE)
		else:
			pbtn.add_theme_stylebox_override("normal", _make_capsule_style(Color(1.0, 0.996, 0.992, 0.94), Color("#D4E4F4"), 11, 10, 4))
			pbtn.add_theme_stylebox_override("hover", _make_capsule_style(Color("#EEF7FF"), Color("#8AC5F8"), 11, 10, 4))
			pbtn.add_theme_stylebox_override("pressed", _make_capsule_style(STREET_ACTION, Color("#0E74D8"), 11, 10, 4))
			pbtn.add_theme_color_override("font_color", STREET_INK)
			pbtn.add_theme_color_override("font_hover_color", Color("#0E6AC7"))
			pbtn.add_theme_color_override("font_pressed_color", Color.WHITE)

		var captured_pid: String = pid
		pbtn.pressed.connect(func() -> void:
			theme_preset_requested.emit(captured_pid)
		)
		preset_vbox.add_child(pbtn)

	decor_list_box.add_child(_make_drawer_hdivider())

	# Section 2: 6-Zone Mix-and-Match Furniture Picker
	decor_list_box.add_child(_make_drawer_section_label("✦ 分区自由混搭", Color("#0E6AC7")))

	for grp: Dictionary in zone_groups:
		var zid: String = String(grp.get("zone_id", "")).strip_edges()
		if zid.is_empty():
			continue
		var zlabel: String = String(grp.get("zone_label", zid)).strip_edges()
		var raw_items: Variant = grp.get("items", [])
		if not (raw_items is Array):
			continue

		var zone_card: PanelContainer = PanelContainer.new()
		zone_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		zone_card.add_theme_stylebox_override("panel", _make_capsule_style(Color(0.99, 0.994, 1.0, 0.88), Color("#DCE9F7"), 11, 8, 6))
		decor_list_box.add_child(zone_card)

		var zone_vbox: VBoxContainer = VBoxContainer.new()
		zone_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		zone_vbox.add_theme_constant_override("separation", 5)
		zone_card.add_child(zone_vbox)

		var zlbl: Label = Label.new()
		zlbl.text = zlabel
		zlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		zlbl.add_theme_font_size_override("font_size", 11)
		zlbl.add_theme_color_override("font_color", STREET_INK)
		zone_vbox.add_child(zlbl)

		var flow: HFlowContainer = HFlowContainer.new()
		flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flow.add_theme_constant_override("h_separation", 5)
		flow.add_theme_constant_override("v_separation", 5)
		zone_vbox.add_child(flow)

		var active_item_id: String = String(current_layout.get(zid, ""))
		for raw_item: Variant in (raw_items as Array):
			if not (raw_item is Dictionary):
				continue
			var item: Dictionary = raw_item as Dictionary
			var iid: String = String(item.get("item_id", "")).strip_edges()
			if iid.is_empty():
				continue
			var iname: String = String(item.get("display_name", iid)).strip_edges()
			var selected: bool = (iid == active_item_id)

			var ibtn: Button = Button.new()
			ibtn.name = "ZoneItemBtn_%s_%s" % [zid, iid]
			ibtn.text = ("✓ %s" % iname) if selected else iname
			ibtn.focus_mode = Control.FOCUS_NONE
			ibtn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			ibtn.custom_minimum_size = Vector2(0, 25)
			ibtn.add_theme_font_size_override("font_size", 10)
			if selected:
				ibtn.add_theme_stylebox_override("normal", _make_capsule_style(Color("#DFF1FF"), STREET_ACTION, 10, 8, 2))
				ibtn.add_theme_stylebox_override("hover", _make_capsule_style(Color("#CFE8FF"), STREET_ACTION, 10, 8, 2))
				ibtn.add_theme_stylebox_override("pressed", _make_capsule_style(STREET_ACTION, Color("#0E74D8"), 10, 8, 2))
				ibtn.add_theme_color_override("font_color", Color("#0B5BB0"))
				ibtn.add_theme_color_override("font_hover_color", Color("#0B5BB0"))
				ibtn.add_theme_color_override("font_pressed_color", Color.WHITE)
			else:
				ibtn.add_theme_stylebox_override("normal", _make_capsule_style(Color("#F6F9FC"), Color("#D0E0F0"), 10, 8, 2))
				ibtn.add_theme_stylebox_override("hover", _make_capsule_style(Color("#EAF5FF"), Color("#8AC5F8"), 10, 8, 2))
				ibtn.add_theme_stylebox_override("pressed", _make_capsule_style(STREET_ACTION, Color("#0E74D8"), 10, 8, 2))
				ibtn.add_theme_color_override("font_color", STREET_NOTE)
				ibtn.add_theme_color_override("font_hover_color", Color("#0E6AC7"))
				ibtn.add_theme_color_override("font_pressed_color", Color.WHITE)

			var captured_zid: String = zid
			var captured_iid: String = iid
			ibtn.pressed.connect(func() -> void:
				zone_furniture_selected.emit(captured_zid, captured_iid)
			)
			flow.add_child(ibtn)


func _make_compact_drawer_btn(
	text_label: String,
	bg_col: Color,
	border_col: Color,
	font_col: Color
) -> Button:
	var btn: Button = Button.new()
	btn.text = text_label
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.custom_minimum_size = Vector2(0, 22)
	btn.add_theme_font_size_override("font_size", 10)
	btn.add_theme_stylebox_override("normal", _make_capsule_style(bg_col, border_col, 10, 8, 2))
	btn.add_theme_stylebox_override("hover", _make_capsule_style(STREET_ACTION, Color("#0E74D8"), 10, 8, 2))
	btn.add_theme_stylebox_override("pressed", _make_capsule_style(Color("#0D71D4"), Color("#0B5FB3"), 10, 8, 2))
	btn.add_theme_color_override("font_color", font_col)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	return btn


func _make_drawer_section_label(title: String, col: Color) -> Label:
	var lbl: Label = Label.new()
	lbl.text = title
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", col)
	return lbl


func _make_drawer_hdivider() -> ColorRect:
	var div: ColorRect = ColorRect.new()
	div.custom_minimum_size = Vector2(0.0, 1.0)
	div.color = Color("#D4E9FC")
	div.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return div


static func _format_hour_hm(hour_val: float) -> String:
	var total_min: int = posmod(roundi(hour_val * 60.0), 1440)
	var h: int = total_min / 60
	var m: int = total_min % 60
	return "%02d:%02d" % [h, m]


func set_thinking_state(thinking: bool) -> void:
	_is_thinking = thinking
	if send_btn != null:
		send_btn.disabled = thinking or _empty_room
		send_btn.text = "思考中" if thinking else "发送"
	for b in quick_buttons:
		b.disabled = thinking or _empty_room


func set_guest_present(present: bool) -> void:
	_guest_present = present
	if guest_toggle_btn == null:
		return
	if present:
		guest_toggle_btn.text = "送日奈回去"
		guest_toggle_btn.add_theme_stylebox_override("normal", _make_capsule_style(Color("#9B7FD9"), Color("#7D60BE"), 17, 12, 5))
		guest_toggle_btn.add_theme_stylebox_override("hover", _make_capsule_style(Color("#886BC9"), Color("#6C4EAD"), 17, 12, 5))
		guest_toggle_btn.add_theme_stylebox_override("pressed", _make_capsule_style(Color("#7759B8"), Color("#5E429E"), 17, 12, 5))
		guest_toggle_btn.add_theme_color_override("font_color", Color.WHITE)
		guest_toggle_btn.add_theme_color_override("font_hover_color", Color.WHITE)
		guest_toggle_btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	else:
		guest_toggle_btn.text = "邀请日奈来玩"
		guest_toggle_btn.add_theme_stylebox_override("normal", _make_capsule_style(Color("#F3EEFF"), Color("#C3AEEB"), 17, 12, 5))
		guest_toggle_btn.add_theme_stylebox_override("hover", _make_capsule_style(Color("#9B7FD9"), Color("#7D60BE"), 17, 12, 5))
		guest_toggle_btn.add_theme_stylebox_override("pressed", _make_capsule_style(Color("#8264C4"), Color("#6B4DAE"), 17, 12, 5))
		guest_toggle_btn.add_theme_color_override("font_color", Color("#6446A8"))
		guest_toggle_btn.add_theme_color_override("font_hover_color", Color.WHITE)
		guest_toggle_btn.add_theme_color_override("font_pressed_color", Color.WHITE)


func append_log(time_str: String, tag: String, message: String, color_hex: String = "#243242") -> void:
	var safe_msg := message.replace("[", "(").replace("]", ")")
	var line := "[color=#7b8794][%s][/color] [b][color=%s]%s[/color][/b] %s" % [time_str, color_hex, tag, safe_msg]
	_log_lines.append(line)
	if _log_lines.size() > 40:
		_log_lines.remove_at(0)
	if log_rtl != null:
		log_rtl.text = "\n".join(_log_lines)
	if _active_drawer != "log":
		_has_unread_log = true
		if log_unread_dot != null:
			log_unread_dot.visible = true


func _on_speed_pressed() -> void:
	_current_speed = 3.0 if _current_speed < 2.0 else 1.0
	speed_btn.text = "%dx" % int(_current_speed)
	_apply_speed_btn_style()
	speed_toggled.emit(_current_speed)


func _submit_text(raw: String) -> void:
	if _is_thinking or _empty_room or _district_view or _lobby_view:
		return
	var text := raw.strip_edges()
	if text.is_empty():
		return
	prompt_input.text = ""
	prompt_input.release_focus()
	user_prompt_submitted.emit(text)


static func action_to_cn(action: String) -> String:
	match action:
		"sleep":
			return "补觉睡觉"
		"study":
			return "专注学习"
		"work":
			return "整理工作"
		"eat_snack":
			return "偷吃零食"
		"rest":
			return "沙发休息"
		"play_phone":
			return "刷手机摸鱼"
		"window_gaze":
			return "窗边看风景"
		"wander":
			return "屋里散步"
		"play_arcade":
			return "畅玩电玩"
		"brew_coffee":
			return "手冲特调咖啡"
		"tea_party":
			return "英式下午茶"
		"read_book":
			return "翻阅藏书"
		"play_piano":
			return "弹奏钢琴"
		"play_guitar":
			return "弹练贝斯"
		"paint_art":
			return "画架作画"
		"tune_bike":
			return "保养爱车"
		"groom_vanity":
			return "梳妆打扮"
		"browse_shelf":
			return "逛架挑选"
		"shop_checkout":
			return "收银采购"
		"stretch_exercise":
			return "轻松伸展"
		_:
			return "发呆待机"


static func target_to_cn(target_id: String) -> String:
	match target_id:
		"Bed_01":
			return "单人床"
		"Desk_01":
			return "学习书桌"
		"Fridge_01":
			return "甜点冰箱"
		"Sofa_01":
			return "阳光沙发"
		"Window_01":
			return "采光窗边"
		"Arcade_01":
			return "游戏娱乐角"
		"CoffeeBar_01":
			return "意式咖啡吧台"
		"TeaSet_01":
			return "下午茶圆桌"
		"Bookcase_01":
			return "藏书展示柜"
		"Piano_01":
			return "立式钢琴"
		"Guitar_01":
			return "电贝斯音箱角"
		"Easel_01":
			return "原木画架"
		"BikeRack_01":
			return "公路车养护架"
		"Vanity_01":
			return "公主梳妆台"
		"Shelf_01":
			return "商品展架"
		"Checkout_01":
			return "便利店收银台"
		"Fitness_01":
			return "瑜伽健身角"
		_:
			return "房间"
