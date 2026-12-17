extends Control

## Zero-Compression 60fps Native HD Recruitment Studio ("星穗招募 · 60fps 演播室")
## Combines custom 2K Starhaven x Blue Archive key visuals, a real-time 60fps GPU
## prismatic light-beam & shockwave shader, vector-sharp S.C.H.A.L.E. x Starhaven
## recruitment application stationery, interactive stylus signature pad, 16% blue->pink
## miracle fake-out reversal, live rotatable 3D 3★ Spotlight, and 10-card Dossier flip.

signal finished(action: String)
signal video_active_changed(active: bool)

const U = preload("res://scripts/settlement/ui/Breeze.gd")
const C = preload("res://scripts/settlement/Charter.gd")
const Stage3D = preload("res://scripts/settlement/ui/Exhibit.gd")

const ART_BG_BLUE: String = "res://assets/art/gacha/bg_blue.jpg"
const ART_BG_PINK: String = "res://assets/art/gacha/bg_pink.jpg"
const ART_GUIDE_BLUE: String = "res://assets/art/gacha/guide_blue.jpg"
const ART_GUIDE_PINK: String = "res://assets/art/gacha/guide_pink.jpg"
const SHADER_PRISM: String = "res://assets/shaders/gacha_prism_fx.gdshader"

enum Phase { INTRO, SIGN, FLASH, SPOTLIGHT, SUMMARY }

const COL_BLUE_GLOW: Color = Color("#2FA2FF")
const COL_BLUE_DEEP: Color = Color("#1B6AC9")
const COL_GOLD_GLOW: Color = Color("#F5B832")
const COL_PINK_GLOW: Color = Color("#FF6CC4")
const COL_PINK_DEEP: Color = Color("#C43D99")

var _host
var _result: Dictionary = {}
var _phase: int = Phase.INTRO
var _time: float = 0.0
var _intro_timer: float = 0.0
var _intro_stage: int = 0   # 0 = emblem & notification pop, 1 = courier CG push-in
var _flash_timer: float = 0.0
var _fakeout_flipped: bool = false
var _env_is_pink: bool = false
var _pink_mix: float = 0.0
var _burst_amount: float = 0.0
var _speedlines: float = 0.35

var _spotlight_queue: Array[Dictionary] = []
var _spotlight_idx: int = 0
var _summary_cards: Array[Control] = []
var _summary_reveal_t: float = 0.0

var _tex_cache: Dictionary = {}
var _bg_rect: TextureRect = null
var _shader_rect: ColorRect = null
var _shader_mat: ShaderMaterial = null
var _fx_overlay: Control = null
var _layer_root: Control = null
var _flash_overlay: ColorRect = null
var _sign_pad: Control = null
var _sheet_widget: Control = null
var _arona_label: Label = null
var _stage_3d: Stage3D = null
var _sparkles: Array[Dictionary] = []


# ---------------------------------------------------------------------------
# Vector-sharp S.C.H.A.L.E. x Starhaven Recruitment Application Sheet
# ---------------------------------------------------------------------------
class _SchaleSheet extends Control:
	var is_pink: bool = false
	var anim_t: float = 0.0
	var approved: bool = false

	func _process(delta: float) -> void:
		anim_t += delta
		queue_redraw()

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w < 10.0 or h < 10.0:
			return
		var accent: Color = Color("#E84EA8") if is_pink else Color("#1EB4EE")
		var accent_soft: Color = Color("#FFD7EE") if is_pink else Color("#D5F1FF")
		var emblem_col: Color = Color("#342C4A") if is_pink else Color("#4BB8E8")

		# Crisp elevated stationery shadow & white paper body
		draw_rect(Rect2(Vector2(6.0, 10.0), Vector2(w, h)), Color(0.08, 0.14, 0.28, 0.22))
		draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), Color("#FEFFFF"))
		draw_rect(Rect2(Vector2(1.5, 1.5), Vector2(w - 3.0, h - 3.0)), Color(accent.r, accent.g, accent.b, 0.45), false, 3.0)

		# Subtle top pastel accent trim
		draw_rect(Rect2(Vector2(0.0, 0.0), Vector2(w, 8.0)), accent)

		# Top-right S.C.H.A.L.E. x STARHAVEN cyan/pink ribbon header
		var badge_rect: Rect2 = Rect2(w - 178.0, 26.0, 154.0, 30.0)
		draw_rect(badge_rect, accent)
		var font: Font = U.bold()
		draw_string(font, Vector2(badge_rect.position.x + 12.0, badge_rect.position.y + 21.0), "S.C.H.A.L.E · 星穗", HORIZONTAL_ALIGNMENT_LEFT, 140.0, 14, Color.WHITE)

		# Upper-center iconic Halo + Compass Crosshair Emblem (vector-sharp at any DPI!)
		var cx: float = w * 0.5
		var cy: float = h * 0.30
		var breath: float = 1.0 + 0.025 * sin(anim_t * 2.4)
		var r_outer: float = 64.0 * breath
		var r_inner: float = 48.0 * breath

		# Crosshair axis lines
		draw_line(Vector2(cx - 102.0, cy), Vector2(cx + 102.0, cy), Color(emblem_col.r, emblem_col.g, emblem_col.b, 0.40), 2.2, true)
		draw_line(Vector2(cx, cy - 92.0), Vector2(cx, cy + 92.0), Color(emblem_col.r, emblem_col.g, emblem_col.b, 0.40), 2.2, true)
		# Concentric rings
		draw_arc(Vector2(cx, cy), r_outer, 0.0, TAU, 72, Color(emblem_col.r, emblem_col.g, emblem_col.b, 0.78), 3.0, true)
		draw_arc(Vector2(cx, cy), r_inner, 0.0, TAU, 64, Color(accent.r, accent.g, accent.b, 0.52), 2.2, true)
		# Tilted Halo oval hovering above the compass
		var halo_pts: PackedVector2Array = PackedVector2Array()
		for k: int in range(49):
			var a: float = float(k) / 48.0 * TAU
			var hx: float = cx + cos(a) * 58.0
			var hy: float = cy - 68.0 + sin(a) * 12.5
			halo_pts.append(Vector2(hx, hy))
		draw_polyline(halo_pts, Color(accent.r, accent.g, accent.b, 0.85), 4.2, true)
		# Center 4-point star diamond
		var star_pts: PackedVector2Array = PackedVector2Array([
			Vector2(cx, cy - 18.0), Vector2(cx + 5.5, cy - 5.5),
			Vector2(cx + 18.0, cy), Vector2(cx + 5.5, cy + 5.5),
			Vector2(cx, cy + 18.0), Vector2(cx - 5.5, cy + 5.5),
			Vector2(cx - 18.0, cy), Vector2(cx - 5.5, cy - 5.5),
		])
		draw_colored_polygon(star_pts, accent)

		# Lower diagonal-striped signature box (exact authentic layout!)
		var box_rect: Rect2 = Rect2(32.0, h * 0.56, w - 64.0, h * 0.37)
		draw_rect(box_rect, Color("#F9FCFF") if not is_pink else Color("#FFF8FC"))
		# Clipped diagonal pastel stripes inside box
		var stripe_step: float = 22.0
		var bx0: float = box_rect.position.x
		var by0: float = box_rect.position.y
		var bx1: float = box_rect.end.x
		var by1: float = box_rect.end.y
		var bh: float = box_rect.size.y
		var offset: float = -bh
		while offset < box_rect.size.x + bh:
			var p1: Vector2 = Vector2(bx0 + offset, by1)
			var p2: Vector2 = Vector2(bx0 + offset + bh * 0.72, by0)
			# Clamp line segment cleanly to box_rect via simple parameter clip
			var dir: Vector2 = p2 - p1
			var t_min: float = 0.0
			var t_max: float = 1.0
			if absf(dir.x) > 0.001:
				var tx0: float = (bx0 - p1.x) / dir.x
				var tx1: float = (bx1 - p1.x) / dir.x
				t_min = maxf(t_min, minf(tx0, tx1))
				t_max = minf(t_max, maxf(tx0, tx1))
			if t_min < t_max:
				draw_line(p1 + dir * t_min, p1 + dir * t_max, Color(accent_soft.r, accent_soft.g, accent_soft.b, 0.72), 6.5, true)
			offset += stripe_step
		draw_rect(box_rect, Color(accent.r, accent.g, accent.b, 0.60), false, 2.2)

		# Faint guide baseline & "SIGN HERE" watermark
		var base_y: float = box_rect.position.y + box_rect.size.y * 0.78
		draw_line(Vector2(bx0 + 22.0, base_y), Vector2(bx1 - 22.0, base_y), Color(accent.r, accent.g, accent.b, 0.35), 1.8, true)
		draw_string(font, Vector2(bx0 + 14.0, by0 + 22.0), "SENSEI SIGNATURE", HORIZONTAL_ALIGNMENT_LEFT, 220.0, 12, Color(accent.r, accent.g, accent.b, 0.55))

		if approved:
			var stamp_c: Vector2 = Vector2(w - 92.0, h * 0.44)
			draw_arc(stamp_c, 34.0, 0.0, TAU, 48, Color("#FF4C8B", 0.9), 3.5, true)
			draw_string(font, stamp_c + Vector2(-26.0, 5.0), "已签收", HORIZONTAL_ALIGNMENT_LEFT, 60.0, 16, Color("#FF4C8B", 0.95))


# ---------------------------------------------------------------------------
# Interactive Luminous Stylus Signature Canvas
# ---------------------------------------------------------------------------
class _SigCanvas extends Control:
	signal signed_ready()
	signal stroke_updated(pt: Vector2)
	var strokes: Array = []
	var active_stroke: PackedVector2Array = PackedVector2Array()
	var drawing: bool = false
	var total_len: float = 0.0
	var ink_color: Color = Color("#2894FF")
	var pulse_t: float = 0.0

	func _process(delta: float) -> void:
		pulse_t += delta
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.pressed:
				drawing = true
				active_stroke = PackedVector2Array([mb.position])
				stroke_updated.emit(mb.position)
				queue_redraw()
			elif drawing:
				drawing = false
				if active_stroke.size() >= 2:
					strokes.append(active_stroke)
				active_stroke = PackedVector2Array()
				queue_redraw()
				if total_len >= 26.0:
					signed_ready.emit()
			accept_event()
		elif event is InputEventMouseMotion and drawing:
			var mm: InputEventMouseMotion = event as InputEventMouseMotion
			var clamped: Vector2 = Vector2(
				clampf(mm.position.x, 6.0, maxf(8.0, size.x - 6.0)),
				clampf(mm.position.y, 6.0, maxf(8.0, size.y - 6.0))
			)
			if active_stroke.is_empty() or active_stroke[active_stroke.size() - 1].distance_to(clamped) >= 3.0:
				if not active_stroke.is_empty():
					total_len += active_stroke[active_stroke.size() - 1].distance_to(clamped)
				active_stroke.append(clamped)
				stroke_updated.emit(clamped)
				queue_redraw()
			accept_event()

	func _draw() -> void:
		var glow_a: float = 0.28 + 0.28 * absf(sin(pulse_t * 3.0))
		draw_rect(Rect2(Vector2(1.0, 1.0), size - Vector2(2.0, 2.0)), Color(ink_color.r, ink_color.g, ink_color.b, glow_a), false, 2.5)
		var all_strokes: Array = strokes.duplicate()
		if active_stroke.size() >= 2:
			all_strokes.append(active_stroke)
		for st_var: Variant in all_strokes:
			if not (st_var is PackedVector2Array):
				continue
			var pts: PackedVector2Array = st_var as PackedVector2Array
			if pts.size() < 2:
				continue
			draw_polyline(pts, Color(ink_color.r, ink_color.g, ink_color.b, 0.30), 13.0, true)
			draw_polyline(pts, ink_color, 5.2, true)
			draw_polyline(pts, Color(1.0, 1.0, 1.0, 0.92), 2.0, true)


# ---------------------------------------------------------------------------
# 60fps Vector Particle & Beat-1 Emblem Overlay
# ---------------------------------------------------------------------------
class _FxCanvas extends Control:
	var owner_stage = null

	func _draw() -> void:
		if owner_stage == null:
			return
		var w: float = size.x
		var h: float = size.y
		if w <= 1.0 or h <= 1.0:
			return
		var t: float = owner_stage._time
		var is_pink: bool = owner_stage._env_is_pink
		var phase: int = owner_stage._phase

		# Drifting crisp diamond sparkles & golden Starhaven wheat / cherry motes
		for idx: int in range(26):
			var fi: float = float(idx)
			var px: float = fposmod(fi * 97.7 + t * (18.0 + fmod(fi * 8.3, 24.0)), w)
			var py: float = fposmod(fi * 71.3 - t * (22.0 + fmod(fi * 6.7, 20.0)), h)
			var pulse: float = 0.35 + 0.60 * absf(sin(t * 2.4 + fi * 1.1))
			var rad: float = 3.0 + fmod(fi * 1.9, 4.5)
			var col: Color
			if is_pink:
				col = Color(1.0, 0.72, 0.92, pulse * 0.85) if (idx % 2 == 0) else Color(0.75, 0.95, 1.0, pulse * 0.75)
			else:
				col = Color(0.62, 0.92, 1.0, pulse * 0.82) if (idx % 3 != 0) else Color(1.0, 0.91, 0.56, pulse * 0.78)
			var d_pts: PackedVector2Array = PackedVector2Array([
				Vector2(px, py - rad), Vector2(px + rad * 0.7, py),
				Vector2(px, py + rad), Vector2(px - rad * 0.7, py),
			])
			draw_colored_polygon(d_pts, col)

		# Beat 1 (0.0s..0.95s): Iconic Blue Archive S.C.H.A.L.E. Halo + Envelope Notification Pop!
		if phase == Phase.INTRO and owner_stage._intro_stage == 0:
			var it: float = owner_stage._intro_timer
			var center: Vector2 = Vector2(w * 0.5, h * 0.48)
			var accent: Color = COL_PINK_GLOW if is_pink else COL_BLUE_GLOW
			# Expanding rotating halo rings
			var ease_in: float = clampf(it / 0.32, 0.0, 1.0)
			var spring_s: float = 1.0 + 0.14 * sin(ease_in * PI)
			var r1: float = 155.0 * ease_in * spring_s
			var r2: float = 205.0 * ease_in
			draw_arc(center, r1, t * 1.6, t * 1.6 + TAU * 0.75, 64, Color(accent.r, accent.g, accent.b, 0.85), 5.0, true)
			draw_arc(center, r2, -t * 1.2, -t * 1.2 + TAU * 0.65, 64, Color(1.0, 1.0, 1.0, 0.70), 2.5, true)

			# Iconic rounded-square Envelope Notification icon with crimson (1) / (10) badge!
			var env_scale: float = clampf((it - 0.14) / 0.24, 0.0, 1.0)
			if env_scale > 0.01:
				var overshoot: float = 1.0 + 0.18 * sin(env_scale * PI)
				var ew: float = 156.0 * env_scale * overshoot
				var eh: float = 148.0 * env_scale * overshoot
				var er: Rect2 = Rect2(center - Vector2(ew * 0.5, eh * 0.5), Vector2(ew, eh))
				var bg_c: Color = Color("#2C2638") if is_pink else Color("#28B5F4")
				draw_rect(er, bg_c)
				draw_rect(er, Color.WHITE, false, 4.0)
				# White envelope graphic inside icon
				var ir: Rect2 = er.grow(-ew * 0.17)
				draw_rect(ir, Color.WHITE)
				draw_line(ir.position, Vector2(ir.get_center().x, ir.get_center().y + 4.0), bg_c, 4.5, true)
				draw_line(Vector2(ir.end.x, ir.position.y), Vector2(ir.get_center().x, ir.get_center().y + 4.0), bg_c, 4.5, true)
				# Crimson count notification bubble (1 or 10)
				var badge_c: Vector2 = Vector2(er.end.x - 4.0, er.position.y + 4.0)
				draw_circle(badge_c, 26.0 * env_scale, Color("#F23C66"))
				draw_arc(badge_c, 26.0 * env_scale, 0.0, TAU, 36, Color.WHITE, 3.0, true)
				var cnt_txt: String = str(int(owner_stage._result.get("count", 10)))
				var f: Font = U.bold()
				draw_string(f, badge_c + Vector2(-12.0 if cnt_txt.length() > 1 else -7.0, 8.0), cnt_txt, HORIZONTAL_ALIGNMENT_LEFT, 40.0, 22, Color.WHITE)

		# Stylus sparkle particles
		for sp: Dictionary in owner_stage._sparkles:
			var life: float = float(sp.get("life", 0.0))
			if life <= 0.0:
				continue
			var pos: Vector2 = sp.get("pos", Vector2.ZERO) as Vector2
			var col: Color = sp.get("col", COL_BLUE_GLOW) as Color
			col.a = clampf(life * 1.6, 0.0, 1.0)
			var sr: float = 3.0 + (1.0 - life) * 6.5
			var pts: PackedVector2Array = PackedVector2Array([
				Vector2(pos.x, pos.y - sr), Vector2(pos.x + sr * 0.65, pos.y),
				Vector2(pos.x, pos.y + sr), Vector2(pos.x - sr * 0.65, pos.y),
			])
			draw_colored_polygon(pts, col)


# ---------------------------------------------------------------------------
# Lifecycle & Setup
# ---------------------------------------------------------------------------

func _stop_video() -> void:
	# Kept as a safe no-op hook for RecruitPages cleanup compatibility
	video_active_changed.emit(false)


func _load_art(res_path: String) -> Texture2D:
	if _tex_cache.has(res_path):
		return _tex_cache[res_path] as Texture2D
	var tex := load(res_path) as Texture2D
	if tex == null:
		return null
	_tex_cache[res_path] = tex
	return tex


func open_ceremony(host, result: Dictionary) -> void:
	_host = host
	_result = result.duplicate(true)
	_time = 0.0
	_intro_timer = 0.0
	_intro_stage = 0
	_flash_timer = 0.0
	_fakeout_flipped = false
	var style: String = str(_result.get("envelope_style", "blue"))
	_env_is_pink = (style == "pink")
	_pink_mix = 1.0 if _env_is_pink else 0.0
	_burst_amount = 0.0
	_speedlines = 0.75

	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	z_index = 40

	# Layer 0: Crisp 2K Key Visual Backdrop with smooth Ken-Burns zoom
	_bg_rect = TextureRect.new()
	_bg_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg_rect)

	# Layer 1: 60fps Real-Time GPU Prismatic Light-Beam & Shockwave Shader
	_shader_rect = ColorRect.new()
	_shader_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shader_rect.color = Color.WHITE
	_shader_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(SHADER_PRISM):
		var sh: Shader = load(SHADER_PRISM) as Shader
		if sh != null:
			_shader_mat = ShaderMaterial.new()
			_shader_mat.shader = sh
			_shader_rect.material = _shader_mat
	add_child(_shader_rect)

	# Layer 2: 60fps Anti-Aliased Vector Particle & Emblem Overlay
	var fx: _FxCanvas = _FxCanvas.new()
	fx.owner_stage = self
	fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fx)
	_fx_overlay = fx

	# Layer 3: Interactive UI & 3D Showcase Layer
	_layer_root = Control.new()
	_layer_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer_root.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(_layer_root)

	# Layer 4: Full-screen luminous flash veil
	_flash_overlay = ColorRect.new()
	_flash_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash_overlay.color = Color(1.0, 1.0, 1.0, 0.0)
	_flash_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash_overlay.z_index = 50
	add_child(_flash_overlay)

	_build_spotlight_queue()
	_enter_intro_phase()
	set_process(true)


func _set_backdrop(art_path: String, initial_scale: float = 1.0) -> void:
	if _bg_rect == null:
		return
	var tex: Texture2D = _load_art(art_path)
	if tex != null:
		_bg_rect.texture = tex
	_bg_rect.pivot_offset = size * 0.5
	_bg_rect.scale = Vector2.ONE * initial_scale


func _build_spotlight_queue() -> void:
	_spotlight_queue.clear()
	var raw_cards: Variant = _result.get("cards", [])
	if not (raw_cards is Array):
		return
	var cards_arr: Array = raw_cards as Array
	for item: Variant in cards_arr:
		if not (item is Dictionary):
			continue
		var c: Dictionary = item as Dictionary
		if int(c.get("star", 1)) >= 3:
			_spotlight_queue.append(c)
	if _spotlight_queue.is_empty() and cards_arr.size() == 1 and cards_arr[0] is Dictionary:
		_spotlight_queue.append(cards_arr[0] as Dictionary)


func _clear_stage() -> void:
	_summary_cards.clear()
	_sign_pad = null
	_sheet_widget = null
	_arona_label = null
	if _stage_3d != null and is_instance_valid(_stage_3d):
		_stage_3d = null
	if _layer_root != null:
		for child: Node in _layer_root.get_children():
			_layer_root.remove_child(child)
			child.queue_free()


# ---------------------------------------------------------------------------
# Phase 1: 60fps Native Anime Intro (Emblem Pop -> 2K Courier CG Push-In)
# ---------------------------------------------------------------------------

func _enter_intro_phase() -> void:
	_clear_stage()
	_phase = Phase.INTRO
	_intro_timer = 0.0
	_intro_stage = 0
	var style: String = str(_result.get("envelope_style", "blue"))
	_env_is_pink = (style == "pink")
	_pink_mix = 1.0 if _env_is_pink else 0.0
	_speedlines = 0.85
	_burst_amount = 0.0
	_set_backdrop(ART_BG_PINK if _env_is_pink else ART_BG_BLUE, 1.08)

	if DisplayServer.get_name() == "headless" or U.reduced:
		_enter_sign_phase()
		return

	if _host != null:
		_host._tone("crystal")

	# Click anywhere during intro to jump cleanly to signature
	var tap_zone: Control = Control.new()
	tap_zone.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tap_zone.mouse_filter = Control.MOUSE_FILTER_STOP
	tap_zone.gui_input.connect(_on_intro_tap)
	_layer_root.add_child(tap_zone)

	# Top-right skip buttons
	var ctrl_row: HBoxContainer = U.row(_layer_root, 10)
	U.place(ctrl_row, 1.0, 0.0, -304.0, 22.0, 280.0, 40.0)
	U.button(ctrl_row, "直接签字", _enter_sign_phase, U.GLASS, 130, 38, 14)
	U.button(ctrl_row, "跳过演出", _skip_to_summary, U.GLASS, 130, 38, 14)

	# Bottom anime subtitle ribbon (revealed when courier enters!)
	var sub_box: PanelContainer = U.box(_layer_root, Color(0.07, 0.14, 0.28, 0.78), 22, 10, 20, COL_PINK_GLOW if _env_is_pink else COL_BLUE_GLOW, 2)
	sub_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	U.place(sub_box, 0.5, 1.0, -370.0, -78.0, 740.0, 52.0)
	var line: String = (
		"星穗虹光信使：感知到极其耀眼的星辉共鸣……老师，请收下这份特别招募信！"
		if _env_is_pink
		else "星穗领航员：老师！新的招募申请书乘着海风送达啦，请查收~"
	)
	_arona_label = U.centered(sub_box, line, 16, U.CLOUD)


func _on_intro_tap(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_enter_sign_phase()


# ---------------------------------------------------------------------------
# Phase 2: Vector-Sharp S.C.H.A.L.E. x Starhaven Sheet + Luminous Signature Pad
# ---------------------------------------------------------------------------

func _enter_sign_phase() -> void:
	_clear_stage()
	_phase = Phase.SIGN
	var style: String = str(_result.get("envelope_style", "blue"))
	_env_is_pink = (style == "pink")
	_pink_mix = 1.0 if _env_is_pink else 0.0
	_speedlines = 0.28
	_burst_amount = 0.0
	_set_backdrop(ART_BG_PINK if _env_is_pink else ART_BG_BLUE, 1.02)

	# Top-left speech pill
	var arona_box: PanelContainer = U.box(_layer_root, Color(0.07, 0.15, 0.30, 0.80), 18, 10, 20, COL_PINK_GLOW if _env_is_pink else COL_BLUE_GLOW, 2)
	U.place(arona_box, 0.0, 0.0, 24.0, 20.0, 620.0, 52.0)
	var arow: HBoxContainer = U.row(arona_box, 10)
	U.tag(arow, str(_result.get("banner_title", "星穗招募")), COL_PINK_DEEP if _env_is_pink else U.IRIS, U.CLOUD, 13)
	var arona_msg: String = (
		"星穗虹光信使：3★ 虹光信封已展开——请在下方斜线签字栏签上老师的大名！"
		if _env_is_pink
		else "星穗领航员：招募申请书已备好，请在下方斜线框内手绘签名~"
	)
	_arona_label = U.label(arow, arona_msg, 15, U.CLOUD, true, true)

	# Top-right buttons
	var ctrl_row: HBoxContainer = U.row(_layer_root, 10)
	U.place(ctrl_row, 1.0, 0.0, -310.0, 20.0, 286.0, 42.0)
	U.button(ctrl_row, "✦ 直接盖章", _on_signature_complete, COL_PINK_DEEP if _env_is_pink else U.IRIS, 134, 40, 15)
	U.button(ctrl_row, "跳过演出", _skip_to_summary, U.GLASS, 132, 40, 14)

	# Center vector-crisp S.C.H.A.L.E. x Starhaven Recruitment Sheet
	var sheet: _SchaleSheet = _SchaleSheet.new()
	sheet.is_pink = _env_is_pink
	U.place(sheet, 0.5, 0.5, -240.0, -276.0, 480.0, 560.0)
	sheet.mouse_filter = Control.MOUSE_FILTER_PASS
	_layer_root.add_child(sheet)
	_sheet_widget = sheet

	# Interactive stylus signature canvas aligned EXACTLY inside the sheet's diagonal-striped box
	var pad: _SigCanvas = _SigCanvas.new()
	pad.position = Vector2(32.0, 560.0 * 0.56)
	pad.size = Vector2(480.0 - 64.0, 560.0 * 0.37)
	pad.ink_color = COL_PINK_GLOW if _env_is_pink else Color("#1E96FF")
	pad.mouse_default_cursor_shape = Control.CURSOR_CROSS
	pad.tooltip_text = "按住鼠标左键在此手绘签名，松手即刻寄出招募申请书"
	sheet.add_child(pad)
	_sign_pad = pad
	pad.signed_ready.connect(_on_signature_complete)
	pad.stroke_updated.connect(_on_signature_spark)

	var tip: PanelContainer = U.box(_layer_root, Color(0.08, 0.16, 0.32, 0.74), 16, 5, 16)
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	U.place(tip, 0.5, 1.0, -220.0, -40.0, 440.0, 30.0)
	U.centered(tip, "按住鼠标在申请书斜线框内签名，松手即刻揭晓结果", 13, U.CLOUD)


func _on_signature_spark(local_pt: Vector2) -> void:
	if _sign_pad == null:
		return
	var gpos: Vector2 = _sign_pad.global_position + local_pt - global_position
	var col: Color = COL_PINK_GLOW if _env_is_pink else COL_BLUE_GLOW
	for _i: int in range(3):
		_sparkles.append({
			"pos": gpos + Vector2(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0)),
			"vel": Vector2(randf_range(-52.0, 52.0), randf_range(-78.0, -18.0)),
			"life": randf_range(0.35, 0.68),
			"col": col,
		})


func _on_signature_complete() -> void:
	if _phase != Phase.SIGN:
		return
	_phase = Phase.FLASH
	_flash_timer = 0.0
	_fakeout_flipped = false
	_speedlines = 0.95
	if _sheet_widget is _SchaleSheet:
		(_sheet_widget as _SchaleSheet).approved = true
	if _host != null:
		_host._tone("door_enter")


func _skip_to_summary() -> void:
	_env_is_pink = bool(_result.get("has_ssr", false))
	_pink_mix = 1.0 if _env_is_pink else 0.0
	_burst_amount = 0.0
	_enter_summary_phase()


# ---------------------------------------------------------------------------
# Phase 4: Live 3D Spotlight Showcase for 3★ / Featured Students
# ---------------------------------------------------------------------------

func _enter_spotlight_phase(index: int) -> void:
	_clear_stage()
	_phase = Phase.SPOTLIGHT
	_spotlight_idx = index
	if _spotlight_idx < 0 or _spotlight_idx >= _spotlight_queue.size():
		_enter_summary_phase()
		return
	var card: Dictionary = _spotlight_queue[_spotlight_idx]
	var star: int = int(card.get("star", 3))
	_env_is_pink = (star >= 3)
	_pink_mix = 1.0 if _env_is_pink else 0.0
	_speedlines = 0.35 if _env_is_pink else 0.18
	_burst_amount = 0.0
	_set_backdrop(ART_BG_PINK if _env_is_pink else ART_BG_BLUE, 1.04)

	if _host != null:
		_host._tone("event_chime" if star >= 3 else "soft_click")

	var skip_btn: Button = U.button(_layer_root, "查看全部结果", _enter_summary_phase, U.GLASS, 150, 38, 15)
	U.place(skip_btn, 1.0, 0.0, -180.0, 22.0, 150.0, 38.0)

	var top_bar: HBoxContainer = U.row(_layer_root, 12)
	U.place(top_bar, 0.0, 0.0, 42.0, 28.0, 760.0, 56.0)
	var stars_str: String = "★★★" if star >= 3 else ("★★" if star == 2 else "★")
	var star_col: Color = COL_PINK_GLOW if star >= 3 else (COL_GOLD_GLOW if star == 2 else COL_BLUE_GLOW)
	var star_lbl: Label = U.label(top_bar, stars_str, 34, star_col, true)
	U.shade_text(star_lbl, 6, 0.72, 2)
	if bool(card.get("is_new", false)):
		U.tag(top_bar, "NEW · 新报到！", Color("#FFD765"), Color("#6B3B00"), 17)
	if bool(card.get("is_pickup", false)):
		U.tag(top_bar, "当期 UP", Color("#FF6CC4"), U.CLOUD, 16)
	var school_str: String = str(card.get("school", ""))
	var club_str: String = str(card.get("club", ""))
	if not school_str.is_empty():
		var club_label: String = "%s · %s" % [school_str, club_str] if not club_str.is_empty() else school_str
		U.tag(top_bar, club_label, Color(0.08, 0.14, 0.28, 0.65), U.CLOUD, 15)

	var stage_shell: PanelContainer = U.box(_layer_root, Color(1.0, 1.0, 1.0, 0.18), 10, 10, 28, star_col, 3)
	U.place(stage_shell, 0.5, 0.5, -210.0, -270.0, 420.0, 390.0)
	var stage: Stage3D = Stage3D.new()
	stage.mount(stage_shell, 396, 366)
	_stage_3d = stage
	if _host != null and _host.land != null and DisplayServer.get_name() != "headless":
		var sid: String = str(card.get("id", ""))
		stage.portrait(_host.land, sid, "happy")
		if stage.display is ChibiAgent:
			var actor: ChibiAgent = stage.display as ChibiAgent
			actor.play_oneshot_anim("react", "happy", true)

	var plaque: PanelContainer = U.box(_layer_root, Color("#FFFDF9"), 28, 18, 24, star_col, 3)
	U.place(plaque, 0.5, 1.0, -440.0, -215.0, 880.0, 185.0)
	var pcol: VBoxContainer = U.col(plaque, 8)
	var head_row: HBoxContainer = U.row(pcol, 12)
	var name_txt: String = str(card.get("name", ""))
	var full_txt: String = str(card.get("full_name", ""))
	var display_title: String = name_txt if full_txt.is_empty() or full_txt == name_txt else "%s（%s）" % [name_txt, full_txt]
	var name_lbl: Label = U.label(head_row, display_title, 26, U.INK, true, true)
	name_lbl.add_theme_font_override("font", U.title_font())
	U.tag(head_row, "擅长 · " + str(card.get("skill", "农艺")), U.MINT, U.TIDE, 15)
	if int(card.get("eligma_gain", 0)) > 0:
		U.tag(head_row, "重复转化 · 神名文字 +%d" % int(card.get("eligma_gain", 0)), U.CUSTARD, U.CINNAMON, 15)
	elif bool(card.get("is_new", false)):
		U.tag(head_row, "已收录，可从图鉴邀请", U.LILAC, U.IRIS, 15)

	var quote_str: String = "「%s」" % str(card.get("quote", "老师，请多指教！"))
	U.wrap(pcol, quote_str, 18, U.INK)

	var btn_row: HBoxContainer = U.row(pcol, 10)
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	var remain: int = _spotlight_queue.size() - 1 - _spotlight_idx
	var next_txt: String = ("下一位 3★ 登场（余 %d）→" % remain) if remain > 0 else "查看完整招募档案 →"
	U.button(btn_row, next_txt, _advance_spotlight, COL_PINK_DEEP if star >= 3 else U.IRIS, 230, 40, 16)


func _advance_spotlight() -> void:
	if _spotlight_idx + 1 < _spotlight_queue.size():
		_enter_spotlight_phase(_spotlight_idx + 1)
	else:
		_enter_summary_phase()


# ---------------------------------------------------------------------------
# Phase 5: 10-Card Recruitment Dossier Flip Summary
# ---------------------------------------------------------------------------

func _enter_summary_phase() -> void:
	_clear_stage()
	_phase = Phase.SUMMARY
	_summary_reveal_t = 0.0
	var has_ssr: bool = bool(_result.get("has_ssr", false))
	_env_is_pink = has_ssr
	_pink_mix = 1.0 if has_ssr else 0.0
	_speedlines = 0.14
	_burst_amount = 0.0
	_set_backdrop(ART_BG_PINK if has_ssr else ART_BG_BLUE, 1.02)

	if _host != null:
		_host._tone("event_chime" if has_ssr else "soft_click")

	var raw_cards: Variant = _result.get("cards", [])
	var cards: Array = raw_cards as Array if raw_cards is Array else []
	var new_n: int = int(_result.get("new_count", 0))
	var eligma_g: int = int(_result.get("eligma_gained", 0))
	var banner_title: String = str(_result.get("banner_title", "星穗招募"))

	var panel: PanelContainer = U.box(_layer_root, Color(0.985, 0.992, 1.0, 0.94), 28, 20, 26, COL_PINK_GLOW if has_ssr else COL_BLUE_GLOW, 3)
	U.place(panel, 0.5, 0.5, -510.0, -330.0, 1020.0, 660.0)
	var col: VBoxContainer = U.col(panel, 12)

	var head: HBoxContainer = U.row(col, 10)
	var title: Label = U.label(head, "招募结果 · " + banner_title, 24, U.INK, true, true)
	title.add_theme_font_override("font", U.title_font())
	if new_n > 0:
		U.tag(head, "新回信 +%d" % new_n, U.MINT, U.TIDE, 15)
	if eligma_g > 0:
		U.tag(head, "神名文字 +%d" % eligma_g, U.CUSTARD, U.CINNAMON, 15)
	U.tag(head, "青辉石余 %d" % int(_result.get("pyroxene_left", 0)), U.SOFT, U.IRIS, 15)

	var grid_wrap: CenterContainer = CenterContainer.new()
	grid_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(grid_wrap)

	var grid: GridContainer = GridContainer.new()
	grid.columns = 1 if cards.size() == 1 else 5
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	grid_wrap.add_child(grid)

	for i: int in range(cards.size()):
		if not (cards[i] is Dictionary):
			continue
		var c: Dictionary = cards[i] as Dictionary
		var card_btn: Button = _make_dossier_card(grid, c)
		card_btn.modulate.a = 0.0 if not U.reduced else 1.0
		_summary_cards.append(card_btn)

	var foot: HBoxContainer = U.row(col, 12)
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	var cnt: int = int(_result.get("count", 10))
	var cost: int = 1200 if cnt == 10 else 120
	var again_txt: String = ("再来十连 (%d)" % cost) if cnt == 10 else ("再来一抽 (%d)" % cost)
	var can_again: bool = _host != null and _host.t.gacha.pyroxene >= cost
	var again_btn: Button = U.button(foot, again_txt, _finish.bind("again"), COL_PINK_DEEP if has_ssr else U.IRIS, 210, 44, 16)
	again_btn.disabled = not can_again
	U.button(foot, "查看待邀请", _finish.bind("pupils"), U.MINT, 175, 44, 16)
	U.button(foot, "返回招募室", _finish.bind("hall"), U.SOFT, 165, 44, 16)


func _make_dossier_card(parent: Node, c: Dictionary) -> Button:
	var star: int = int(c.get("star", 1))
	var bg_col: Color = Color("#FFEAF6") if star >= 3 else (Color("#FFF7DF") if star == 2 else Color("#EBF4FF"))
	var bd_col: Color = COL_PINK_GLOW if star >= 3 else (COL_GOLD_GLOW if star == 2 else COL_BLUE_GLOW)
	var sid: String = str(c.get("id", ""))
	var btn: Button = U.hit(parent, str(c.get("name", sid)), _preview_single_card.bind(c), 178, 224, 18, 0.06)
	var shell: Panel = U.shape(btn, bg_col, 18, bd_col, 3 if star >= 3 else 2)
	shell.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var stars_lbl: Label = U.centered(btn, "★★★" if star >= 3 else ("★★" if star == 2 else "★"), 16, COL_PINK_DEEP if star >= 3 else (Color("#C27E00") if star == 2 else U.IRIS))
	U.place(stars_lbl, 0.0, 0.0, 0.0, 6.0, 178.0, 24.0)

	if _host != null and _host.portraits != null:
		var pic: TextureRect = _host.portraits.portrait(btn, sid, 114)
		U.place(pic, 0.5, 0.0, -57.0, 30.0, 114.0, 114.0)

	if bool(c.get("is_new", false)):
		var tag_w: Label = U.tag(btn, "NEW", U.SUN, U.CINNAMON, 12)
		tag_w.get_parent().mouse_filter = Control.MOUSE_FILTER_IGNORE
		U.place(tag_w.get_parent(), 1.0, 0.0, -54.0, 8.0, 46.0, 22.0)
	elif int(c.get("eligma_gain", 0)) > 0:
		var eli_w: Label = U.tag(btn, "+%d✦" % int(c.get("eligma_gain", 0)), Color("#FFF0CC"), U.CINNAMON, 12)
		eli_w.get_parent().mouse_filter = Control.MOUSE_FILTER_IGNORE
		U.place(eli_w.get_parent(), 1.0, 0.0, -58.0, 8.0, 50.0, 22.0)

	var nm: Label = U.centered(btn, str(c.get("name", sid)), 16, U.INK)
	nm.clip_text = true
	U.place(nm, 0.0, 1.0, 6.0, -72.0, 166.0, 26.0)
	var sub: Label = U.centered(btn, "%s · %s" % [str(c.get("school", "")), str(c.get("skill", ""))], 12, U.MUTED)
	sub.clip_text = true
	U.place(sub, 0.0, 1.0, 6.0, -44.0, 166.0, 22.0)
	var status_txt: String = "待邀请" if bool(c.get("is_new", false)) else ("已有×%d" % int(c.get("copies", 1)))
	var st_lbl: Label = U.centered(btn, status_txt, 12, U.TIDE if bool(c.get("is_new", false)) else U.MUTED)
	U.place(st_lbl, 0.0, 1.0, 6.0, -24.0, 166.0, 20.0)
	btn.tooltip_text = "点击欣赏 %s 的 3D 登场特写" % str(c.get("name", sid))
	return btn


func _preview_single_card(card: Dictionary) -> void:
	_spotlight_queue = [card]
	_enter_spotlight_phase(0)


func _finish(action: String) -> void:
	finished.emit(action)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var kc: int = (event as InputEventKey).keycode
		if kc == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			if _phase == Phase.SUMMARY:
				_finish("hall")
			else:
				_skip_to_summary()
		elif kc == KEY_SPACE or kc == KEY_ENTER:
			get_viewport().set_input_as_handled()
			if _phase == Phase.INTRO:
				_enter_sign_phase()
			elif _phase == Phase.SIGN:
				_on_signature_complete()
			elif _phase == Phase.SPOTLIGHT:
				_advance_spotlight()


func _process(delta: float) -> void:
	var dt: float = clampf(delta, 0.0, 0.08)
	_time += dt

	# Update sparkles
	var kept: Array[Dictionary] = []
	for sp: Dictionary in _sparkles:
		var life: float = float(sp.get("life", 0.0)) - dt
		if life > 0.0:
			var p: Vector2 = (sp.get("pos", Vector2.ZERO) as Vector2) + (sp.get("vel", Vector2.ZERO) as Vector2) * dt
			sp["pos"] = p
			sp["life"] = life
			kept.append(sp)
	_sparkles = kept

	# Phase-specific 60fps animation choreography
	if _phase == Phase.INTRO:
		_intro_timer += dt
		if _intro_stage == 0:
			var s0: float = lerpf(1.08, 1.01, clampf(_intro_timer / 0.90, 0.0, 1.0))
			if _bg_rect != null:
				_bg_rect.pivot_offset = size * 0.5
				_bg_rect.scale = Vector2.ONE * s0
			if _intro_timer >= 0.85:
				var f0: float = clampf((_intro_timer - 0.85) / 0.14, 0.0, 1.0)
				_flash_overlay.color = Color(1.0, 0.98, 1.0, f0 * 0.92)
			if _intro_timer >= 0.98:
				_intro_stage = 1
				_set_backdrop(ART_GUIDE_PINK if _env_is_pink else ART_GUIDE_BLUE, 1.15)
				_speedlines = 0.55 if _env_is_pink else 0.42
				if _host != null:
					_host._tone("event_chime" if _env_is_pink else "door_enter")
		else:
			var t_cg: float = _intro_timer - 0.98
			if t_cg < 0.25:
				_flash_overlay.color = Color(1.0, 0.98, 1.0, (1.0 - t_cg / 0.25) * 0.92)
			elif t_cg > 1.72:
				var out_a: float = clampf((t_cg - 1.72) / 0.24, 0.0, 1.0)
				_flash_overlay.color = Color(1.0, 0.96, 1.0, out_a * 0.95)
			else:
				_flash_overlay.color.a = 0.0
			# Smooth anime camera ease-in toward the courier & envelope
			if _bg_rect != null:
				var u_cam: float = clampf(t_cg / 1.90, 0.0, 1.0)
				var cam_s: float = lerpf(1.14, 1.00, 1.0 - pow(1.0 - u_cam, 3.0)) + 0.025 * u_cam
				_bg_rect.pivot_offset = size * 0.5
				_bg_rect.scale = Vector2.ONE * cam_s
			if t_cg >= 1.96:
				_flash_overlay.color.a = 0.0
				_enter_sign_phase()
	elif _phase == Phase.SIGN:
		# Gentle breathing backdrop motion while Sensei signs
		if _bg_rect != null:
			_bg_rect.pivot_offset = size * 0.5
			_bg_rect.scale = Vector2.ONE * (1.02 + 0.012 * sin(_time * 0.75))
	elif _phase == Phase.FLASH:
		_flash_timer += dt
		var style: String = str(_result.get("envelope_style", "blue"))
		if style == "blue_to_pink":
			if not _fakeout_flipped:
				_burst_amount = clampf(_flash_timer / 0.42, 0.0, 0.55)
				_flash_overlay.color = Color(0.84, 0.96, 1.0, _flash_timer * 0.72)
				if _flash_timer >= 0.40:
					_fakeout_flipped = true
					_env_is_pink = true
					_pink_mix = 1.0
					_set_backdrop(ART_GUIDE_PINK, 1.18)
					if _sheet_widget != null and is_instance_valid(_sheet_widget):
						_sheet_widget.visible = false
					if _arona_label != null and is_instance_valid(_arona_label):
						_arona_label.text = "✦ 奇迹反转！！蓝信封绽放出星穗彩虹光——3★ 特别学生降临！！"
					if _host != null:
						_host._tone("event_chime")
			else:
				var ft: float = _flash_timer - 0.40
				_burst_amount = clampf(ft / 0.85, 0.0, 1.0)
				if _bg_rect != null:
					_bg_rect.pivot_offset = size * 0.5
					_bg_rect.scale = Vector2.ONE * lerpf(1.18, 1.02, clampf(ft / 0.95, 0.0, 1.0))
				if ft < 0.28:
					_flash_overlay.color = Color(1.0, 0.82, 0.96, (1.0 - ft / 0.28) * 0.92)
				elif ft > 0.85:
					_flash_overlay.color = Color(1.0, 0.88, 0.96, clampf((ft - 0.85) / 0.35, 0.0, 1.0))
				else:
					_flash_overlay.color.a = 0.0
				if ft >= 1.22:
					_flash_overlay.color.a = 0.0
					_burst_amount = 0.0
					_begin_post_flash()
		else:
			var u2: float = clampf(_flash_timer / 0.65, 0.0, 1.0)
			_burst_amount = u2
			var fc: Color = Color(1.0, 0.86, 0.96, 1.0) if _env_is_pink else Color(0.90, 0.97, 1.0, 1.0)
			fc.a = sin(u2 * PI)
			_flash_overlay.color = fc
			if _flash_timer >= 0.66:
				_flash_overlay.color.a = 0.0
				_burst_amount = 0.0
				_begin_post_flash()
	elif _phase == Phase.SPOTLIGHT:
		if _bg_rect != null:
			_bg_rect.pivot_offset = size * 0.5
			_bg_rect.scale = Vector2.ONE * (1.03 + 0.015 * sin(_time * 0.65))
	elif _phase == Phase.SUMMARY:
		if _bg_rect != null:
			_bg_rect.pivot_offset = size * 0.5
			_bg_rect.scale = Vector2.ONE * (1.02 + 0.010 * sin(_time * 0.5))
		if not U.reduced:
			_summary_reveal_t += dt
			for i: int in range(_summary_cards.size()):
				var cb: Control = _summary_cards[i]
				if is_instance_valid(cb):
					var alpha: float = clampf((_summary_reveal_t - float(i) * 0.055) / 0.18, 0.0, 1.0)
					cb.modulate.a = alpha

	# Push live 60fps uniforms into the GPU Prismatic Shader
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("time_sec", _time)
		_shader_mat.set_shader_parameter("pink_mix", _pink_mix)
		_shader_mat.set_shader_parameter("burst_amount", _burst_amount)
		_shader_mat.set_shader_parameter("speedlines", _speedlines)

	if _fx_overlay != null and is_instance_valid(_fx_overlay):
		_fx_overlay.queue_redraw()


func _begin_post_flash() -> void:
	if not _spotlight_queue.is_empty():
		_enter_spotlight_phase(0)
	else:
		_enter_summary_phase()
