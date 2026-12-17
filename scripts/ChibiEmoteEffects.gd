class_name ChibiEmoteEffects
extends Node3D

## Reusable per-character Blue Archive style 3D comic emote & micro-particle FX node.
## Mount one instance on each ChibiAgent; all procedural anti-aliased ImageTextures are
## generated once in pure GDScript and shared statically across every character instance.

const DEFAULT_ANCHOR_LOCAL: Vector3 = Vector3(0.24, 1.18, 0.05)

const EMOTE_TEX_SIZE: int = 96
const PARTICLE_TEX_SIZE: int = 64
const EMOTE_WORLD_SIZE: float = 0.31

const ZZZ_SPAWN_INTERVAL: float = 0.78
const ZZZ_MAX_COUNT: int = 6
const BURST_MAX_COUNT: int = 48

const SUPPORTED_EMOTES: PackedStringArray = [
	"heart",
	"shy",
	"twinkle",
	"note",
	"exclaim",
	"question",
	"zzz",
	"sweat",
]

# Static texture caches shared across all ChibiEmoteEffects instances
static var _emote_tex_cache: Dictionary = {}  # kind (String) -> ImageTexture
static var _particle_tex_cache: Dictionary = {}  # key (String) -> ImageTexture


class ZzzParticle extends RefCounted:
	var sprite: Sprite3D = null
	var age: float = 0.0
	var lifetime: float = 2.35
	var base_pos: Vector3 = Vector3.ZERO
	var rise_speed: float = 0.24
	var sway_amp: float = 0.065
	var sway_freq: float = 2.4
	var sway_phase: float = 0.0
	var drift_dir: Vector3 = Vector3(0.06, 0.0, 0.02)
	var start_scale: float = 0.38
	var end_scale: float = 1.16
	var tint: Color = Color.WHITE
	var fast_fade: bool = false


class BurstParticle extends RefCounted:
	var sprite: Sprite3D = null
	var age: float = 0.0
	var lifetime: float = 0.8
	var pos: Vector3 = Vector3.ZERO
	var vel: Vector3 = Vector3.ZERO
	var gravity: float = 0.0
	var drag: float = 2.0
	var sway_amp: float = 0.0
	var sway_freq: float = 0.0
	var sway_phase: float = 0.0
	var start_scale: float = 0.25
	var peak_scale: float = 1.0
	var end_scale: float = 0.6
	var twinkle_freq: float = 0.0
	var tint: Color = Color.WHITE


# =============================================================================
# Instance State
# =============================================================================
var _anchor_local: Vector3 = DEFAULT_ANCHOR_LOCAL
var _nodes_ready: bool = false

var _anchor_pivot: Node3D = null
var _emote_pop_root: Node3D = null
var _emote_sprite: Sprite3D = null
var _zzz_container: Node3D = null
var _burst_container: Node3D = null

var _emote_tween: Tween = null
var _emote_active: bool = false
var _emote_kind: String = ""
var _emote_elapsed: float = 0.0
var _pending_emote_kind: String = ""
var _pending_emote_duration: float = 0.0

var _zzz_active: bool = false
var _zzz_spawn_timer: float = 0.0
var _zzz_particles: Array[ZzzParticle] = []

var _burst_particles: Array[BurstParticle] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	name = "ChibiEmoteEffects"
	_rng.randomize()


func _ready() -> void:
	_ensure_nodes()
	if not _pending_emote_kind.is_empty():
		var kind_to_play: String = _pending_emote_kind
		var dur_to_play: float = _pending_emote_duration
		_pending_emote_kind = ""
		_pending_emote_duration = 0.0
		show_emote(kind_to_play, dur_to_play)
	_update_process_state()


func _exit_tree() -> void:
	if _emote_tween != null and _emote_tween.is_valid():
		_emote_tween.kill()
		_emote_tween = null
	_zzz_particles.clear()
	_burst_particles.clear()


# =============================================================================
# Public API (Strict Interface Contract)
# =============================================================================
func set_anchor_local(local_pos: Vector3) -> void:
	_anchor_local = local_pos
	_ensure_nodes()
	if _anchor_pivot != null:
		_anchor_pivot.position = _anchor_local


func show_emote(kind: String, duration: float = 1.8) -> void:
	_ensure_nodes()
	var resolved: String = _normalize_emote_kind(kind)
	if resolved.is_empty():
		clear_emote()
		return

	var tex: ImageTexture = _get_emote_texture(resolved)
	if tex == null or _emote_sprite == null or _emote_pop_root == null:
		return

	if _emote_tween != null and _emote_tween.is_valid():
		_emote_tween.kill()
		_emote_tween = null

	_emote_kind = resolved
	_emote_elapsed = 0.0
	_emote_active = true
	_emote_sprite.texture = tex
	_emote_sprite.position = Vector3.ZERO
	_emote_sprite.scale = Vector3.ONE
	_emote_sprite.visible = true

	if not is_inside_tree():
		# Defer tween launch until added to SceneTree so pre-ready calls work cleanly
		_pending_emote_kind = resolved
		_pending_emote_duration = duration
		_emote_pop_root.position = Vector3.ZERO
		_emote_pop_root.scale = Vector3.ONE
		_emote_sprite.modulate = Color(1.0, 1.0, 1.0, 1.0)
		return

	_pending_emote_kind = ""
	_emote_pop_root.scale = Vector3(0.08, 0.08, 0.08)
	_emote_pop_root.position = Vector3(0.0, -0.055, 0.0)
	_emote_sprite.modulate = Color(1.0, 1.0, 1.0, 0.0)

	var pop_in_sec: float = 0.26
	var fade_out_sec: float = 0.22
	var hold_sec: float = maxf(0.16, duration - pop_in_sec - fade_out_sec)

	_emote_tween = create_tween()
	_emote_tween.set_parallel(true)
	_emote_tween.tween_property(_emote_pop_root, "scale", Vector3.ONE, pop_in_sec) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_emote_tween.tween_property(_emote_pop_root, "position:y", 0.0, pop_in_sec) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_emote_tween.tween_property(_emote_sprite, "modulate:a", 1.0, 0.13) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	if duration > 0.0:
		_emote_tween.set_parallel(false)
		_emote_tween.tween_interval(hold_sec)
		_emote_tween.set_parallel(true)
		_emote_tween.tween_property(_emote_pop_root, "position:y", 0.068, fade_out_sec) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_emote_tween.tween_property(_emote_pop_root, "scale", Vector3(0.72, 0.72, 0.72), fade_out_sec) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_emote_tween.tween_property(_emote_sprite, "modulate:a", 0.0, fade_out_sec) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_emote_tween.set_parallel(false)
		_emote_tween.tween_callback(_on_emote_finished)

	_update_process_state()


func clear_emote() -> void:
	_pending_emote_kind = ""
	_pending_emote_duration = 0.0
	if _emote_tween != null and _emote_tween.is_valid():
		_emote_tween.kill()
		_emote_tween = null
	_emote_active = false
	_emote_kind = ""
	_emote_elapsed = 0.0
	if _emote_pop_root != null:
		_emote_pop_root.position = Vector3.ZERO
		_emote_pop_root.scale = Vector3.ONE
	if _emote_sprite != null:
		_emote_sprite.visible = false
		_emote_sprite.modulate = Color(1.0, 1.0, 1.0, 0.0)
		_emote_sprite.position = Vector3.ZERO
		_emote_sprite.scale = Vector3.ONE
	_update_process_state()


func set_continuous_zzz(active: bool) -> void:
	_ensure_nodes()
	if active == _zzz_active:
		return
	_zzz_active = active
	if _zzz_active:
		# Spawn the first dreamy Z bubble quickly after entering sleep
		_zzz_spawn_timer = 0.14
	else:
		# Gracefully accelerate fade-out of any bubbles currently mid-air
		for zp: ZzzParticle in _zzz_particles:
			zp.fast_fade = true
	_update_process_state()


func play_burst(recipe: String, world_pos: Vector3 = Vector3.INF) -> void:
	_ensure_nodes()
	var recipe_clean: String = recipe.strip_edges().to_lower()
	if recipe_clean.is_empty():
		return

	var origin_world: Vector3 = world_pos
	if not origin_world.is_finite():
		if recipe_clean == "land_puff":
			origin_world = global_position + Vector3(0.0, 0.055, 0.0) if is_inside_tree() else Vector3(0.0, 0.055, 0.0)
		else:
			origin_world = _get_head_burst_world_pos()

	match recipe_clean:
		"pat_hearts":
			_spawn_pat_hearts_burst(origin_world)
		"tap_stars":
			_spawn_tap_stars_burst(origin_world)
		"land_puff":
			_spawn_land_puff_burst(origin_world)
		_:
			return

	_update_process_state()


# =============================================================================
# Internal Node Setup & Lifecycle
# =============================================================================
func _ensure_nodes() -> void:
	if _nodes_ready:
		return
	_nodes_ready = true

	_anchor_pivot = Node3D.new()
	_anchor_pivot.name = "EmoteAnchorPivot"
	_anchor_pivot.position = _anchor_local
	add_child(_anchor_pivot)

	_emote_pop_root = Node3D.new()
	_emote_pop_root.name = "EmotePopRoot"
	_anchor_pivot.add_child(_emote_pop_root)

	_emote_sprite = Sprite3D.new()
	_emote_sprite.name = "EmoteSprite"
	_emote_sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_emote_sprite.shaded = false
	_emote_sprite.transparent = true
	_emote_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	_emote_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_emote_sprite.pixel_size = EMOTE_WORLD_SIZE / float(EMOTE_TEX_SIZE)
	_emote_sprite.render_priority = 8
	_emote_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_emote_sprite.visible = false
	_emote_sprite.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_emote_pop_root.add_child(_emote_sprite)

	_zzz_container = Node3D.new()
	_zzz_container.name = "ContinuousZzzContainer"
	add_child(_zzz_container)

	_burst_container = Node3D.new()
	_burst_container.name = "BurstParticlesContainer"
	add_child(_burst_container)


func _on_emote_finished() -> void:
	_emote_active = false
	_emote_kind = ""
	if _emote_sprite != null:
		_emote_sprite.visible = false
		_emote_sprite.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_update_process_state()


func _update_process_state() -> void:
	var need_tick: bool = _emote_active or _zzz_active or not _zzz_particles.is_empty() or not _burst_particles.is_empty()
	set_process(need_tick)


func _get_anchor_world_pos() -> Vector3:
	if _anchor_pivot != null and _anchor_pivot.is_inside_tree():
		return _anchor_pivot.global_position
	if is_inside_tree():
		return to_global(_anchor_local)
	return _anchor_local


func _get_head_burst_world_pos() -> Vector3:
	var local_head: Vector3 = Vector3(0.0, maxf(_anchor_local.y - 0.14, 0.55), 0.02)
	if is_inside_tree():
		return to_global(local_head)
	return local_head


# =============================================================================
# Per-Frame Animation Update (Zero Idle Cost When Inactive)
# =============================================================================
func _process(delta: float) -> void:
	var dt: float = clampf(delta, 0.0, 0.06)

	if _emote_active and _emote_sprite != null:
		_update_active_emote_motion(dt)

	if _zzz_active or not _zzz_particles.is_empty():
		_update_continuous_zzz(dt)

	if not _burst_particles.is_empty():
		_update_burst_particles(dt)

	_update_process_state()


func _update_active_emote_motion(dt: float) -> void:
	_emote_elapsed += dt
	var t: float = _emote_elapsed
	var bob_pos: Vector3 = Vector3.ZERO
	var bob_scale: float = 1.0

	match _emote_kind:
		"heart", "shy":
			bob_pos.y = sin(t * 4.4) * 0.017
			bob_scale = 1.0 + sin(t * 5.6) * 0.048
		"exclaim":
			var shake_decay: float = exp(-t * 9.0)
			bob_pos.x = sin(t * 42.0) * 0.022 * shake_decay
			bob_pos.y = sin(t * 4.6) * 0.014
			bob_scale = 1.0 + 0.06 * shake_decay
		"question":
			bob_pos.x = sin(t * 3.6) * 0.016
			bob_pos.y = sin(t * 4.2) * 0.015
		"note":
			bob_pos.x = sin(t * 4.4) * 0.022
			bob_pos.y = absf(sin(t * 4.4)) * 0.024
		"twinkle":
			bob_pos.y = sin(t * 4.8) * 0.015
			bob_scale = 1.0 + sin(t * 7.2) * 0.052
		"sweat":
			bob_pos.y = -minf(t * 0.028, 0.036) + sin(t * 4.0) * 0.008
		"zzz":
			bob_pos.x = sin(t * 2.4) * 0.022
			bob_pos.y = minf(t * 0.030, 0.052) + sin(t * 2.8) * 0.010
		_:
			bob_pos.y = sin(t * 4.0) * 0.015

	_emote_sprite.position = bob_pos
	_emote_sprite.scale = Vector3(bob_scale, bob_scale, bob_scale)


func _update_continuous_zzz(dt: float) -> void:
	if _zzz_active:
		_zzz_spawn_timer -= dt
		if _zzz_spawn_timer <= 0.0:
			_zzz_spawn_timer = ZZZ_SPAWN_INTERVAL + _rng.randf_range(-0.10, 0.14)
			if _zzz_particles.size() < ZZZ_MAX_COUNT:
				_spawn_zzz_bubble()

	var i: int = _zzz_particles.size() - 1
	while i >= 0:
		var zp: ZzzParticle = _zzz_particles[i]
		zp.age += dt * (2.6 if zp.fast_fade else 1.0)
		var u: float = clampf(zp.age / maxf(zp.lifetime, 0.01), 0.0, 1.0)
		if u >= 1.0 or zp.sprite == null or not is_instance_valid(zp.sprite):
			if zp.sprite != null and is_instance_valid(zp.sprite):
				zp.sprite.queue_free()
			_zzz_particles.remove_at(i)
			i -= 1
			continue

		# Smooth rise + gentle sideways dreamy sway
		var sway_x: float = sin(zp.age * zp.sway_freq + zp.sway_phase) * zp.sway_amp * (0.35 + u * 0.65)
		var pos: Vector3 = zp.base_pos + Vector3(sway_x, zp.rise_speed * zp.age, 0.0) + zp.drift_dir * zp.age
		if zp.sprite.top_level and zp.sprite.is_inside_tree():
			zp.sprite.global_position = pos
		else:
			zp.sprite.position = pos

		# Gradually expand as the Z bubble floats upward
		var scale_curve: float = 1.0 - pow(1.0 - u, 1.8)
		var s: float = lerpf(zp.start_scale, zp.end_scale, scale_curve)
		zp.sprite.scale = Vector3(s, s, s)

		# Quick soft fade-in, airy mid-flight hold, silky fade-out
		var alpha: float = 1.0
		if u < 0.18:
			alpha = smoothstep(0.0, 0.18, u)
		elif u > 0.56:
			alpha = 1.0 - smoothstep(0.56, 1.0, u)
		if zp.fast_fade:
			alpha *= clampf(1.0 - u * 0.5, 0.0, 1.0)
		zp.sprite.modulate = Color(zp.tint.r, zp.tint.g, zp.tint.b, alpha * 0.90)
		i -= 1


func _spawn_zzz_bubble() -> void:
	if _zzz_container == null:
		return
	var tex: ImageTexture = _get_particle_texture("zzz_bubble")
	if tex == null:
		return

	var sp: Sprite3D = _make_fx_sprite(tex, 0.19 / float(PARTICLE_TEX_SIZE), 7)
	var in_tree: bool = is_inside_tree()
	if in_tree:
		sp.top_level = true
	_zzz_container.add_child(sp)

	var jitter: Vector3 = Vector3(
		_rng.randf_range(-0.055, 0.065),
		_rng.randf_range(-0.03, 0.04),
		_rng.randf_range(-0.04, 0.04)
	)
	var start_pos: Vector3 = (_get_anchor_world_pos() if in_tree else _anchor_local) + jitter
	if in_tree:
		sp.global_position = start_pos
	else:
		sp.position = start_pos

	var zp: ZzzParticle = ZzzParticle.new()
	zp.sprite = sp
	zp.age = 0.0
	zp.lifetime = _rng.randf_range(2.15, 2.65)
	zp.base_pos = start_pos
	zp.rise_speed = _rng.randf_range(0.20, 0.27)
	zp.sway_amp = _rng.randf_range(0.055, 0.095)
	zp.sway_freq = _rng.randf_range(2.0, 2.8)
	zp.sway_phase = _rng.randf_range(0.0, TAU)
	zp.drift_dir = Vector3(_rng.randf_range(0.03, 0.09), 0.0, _rng.randf_range(-0.025, 0.025))
	zp.start_scale = _rng.randf_range(0.36, 0.48)
	zp.end_scale = _rng.randf_range(1.08, 1.32)
	var palette: Array[Color] = [
		Color(0.92, 0.96, 1.0, 1.0),
		Color(0.86, 0.94, 1.0, 1.0),
		Color(0.95, 0.92, 1.0, 1.0),
	]
	zp.tint = palette[_rng.randi_range(0, palette.size() - 1)]
	sp.scale = Vector3(zp.start_scale, zp.start_scale, zp.start_scale)
	sp.modulate = Color(zp.tint.r, zp.tint.g, zp.tint.b, 0.0)
	_zzz_particles.append(zp)


# =============================================================================
# 3D Micro-Particle Burst Recipes
# =============================================================================
func _spawn_pat_hearts_burst(origin: Vector3) -> void:
	var heart_tex: ImageTexture = _get_particle_texture("p_heart")
	var star_tex: ImageTexture = _get_particle_texture("p_star")
	if heart_tex == null:
		return

	var heart_tints: Array[Color] = [
		Color(1.0, 0.96, 0.98, 1.0),
		Color(1.0, 0.84, 0.90, 1.0),
		Color(1.0, 0.90, 0.84, 1.0),
	]

	var heart_count: int = 7
	for idx: int in range(heart_count):
		var angle: float = (float(idx) / float(heart_count)) * TAU + _rng.randf_range(-0.32, 0.32)
		var radial: float = _rng.randf_range(0.24, 0.56)
		var offset: Vector3 = Vector3(cos(angle) * 0.08, _rng.randf_range(0.0, 0.08), sin(angle) * 0.08)
		var vel: Vector3 = Vector3(cos(angle) * radial, _rng.randf_range(0.55, 0.98), sin(angle) * radial)
		var tint: Color = heart_tints[idx % heart_tints.size()]
		_add_burst_particle(
			heart_tex,
			origin + offset,
			vel,
			0.14 / float(PARTICLE_TEX_SIZE),
			9,
			_rng.randf_range(0.82, 1.16),
			-0.28,
			2.4,
			_rng.randf_range(0.025, 0.055),
			_rng.randf_range(4.5, 6.8),
			0.20,
			_rng.randf_range(0.95, 1.30),
			0.62,
			0.0,
			tint
		)

	# Companion pastel twinkle stars for extra Blue Archive charm
	if star_tex != null:
		for _s: int in range(3):
			var ang: float = _rng.randf_range(0.0, TAU)
			var rad: float = _rng.randf_range(0.32, 0.65)
			var vel_s: Vector3 = Vector3(cos(ang) * rad, _rng.randf_range(0.45, 0.88), sin(ang) * rad)
			_add_burst_particle(
				star_tex,
				origin + Vector3(0.0, 0.04, 0.0),
				vel_s,
				0.10 / float(PARTICLE_TEX_SIZE),
				9,
				_rng.randf_range(0.58, 0.82),
				-0.18,
				3.4,
				0.0,
				0.0,
				0.15,
				_rng.randf_range(0.85, 1.15),
				0.18,
				14.0,
				Color(1.0, 0.95, 0.72, 1.0)
			)


func _spawn_tap_stars_burst(origin: Vector3) -> void:
	var star_tex: ImageTexture = _get_particle_texture("p_star")
	if star_tex == null:
		return

	var star_tints: Array[Color] = [
		Color(1.0, 0.92, 0.42, 1.0),  # Sunny gold
		Color(1.0, 0.99, 0.82, 1.0),  # Cream sparkle
		Color(0.42, 0.78, 1.0, 1.0),  # BA sky blue
		Color(1.0, 0.74, 0.86, 1.0),  # Pastel sakura accent
	]

	var count: int = 10
	for idx: int in range(count):
		var theta: float = (float(idx) / float(count)) * TAU + _rng.randf_range(-0.22, 0.22)
		var elev: float = _rng.randf_range(-0.25, 0.85)
		var dir: Vector3 = Vector3(cos(theta) * cos(elev), sin(elev), sin(theta) * cos(elev)).normalized()
		var speed: float = _rng.randf_range(0.75, 1.42)
		var tint: Color = star_tints[idx % star_tints.size()]
		_add_burst_particle(
			star_tex,
			origin + dir * 0.05,
			dir * speed,
			0.125 / float(PARTICLE_TEX_SIZE),
			9,
			_rng.randf_range(0.46, 0.72),
			-0.35,
			4.6,
			0.0,
			0.0,
			0.22,
			_rng.randf_range(0.90, 1.32),
			0.14,
			16.0,
			tint
		)


func _spawn_land_puff_burst(origin: Vector3) -> void:
	var puff_tex: ImageTexture = _get_particle_texture("p_puff")
	if puff_tex == null:
		return

	var puff_tints: Array[Color] = [
		Color(1.0, 0.99, 0.97, 0.94),
		Color(0.95, 0.97, 1.0, 0.92),
		Color(0.99, 0.96, 0.92, 0.90),
	]

	var count: int = 9
	for idx: int in range(count):
		var angle: float = (float(idx) / float(count)) * TAU + _rng.randf_range(-0.20, 0.20)
		var radial: float = _rng.randf_range(0.62, 1.08)
		var start_offset: Vector3 = Vector3(cos(angle) * 0.08, _rng.randf_range(0.0, 0.03), sin(angle) * 0.08)
		var vel: Vector3 = Vector3(cos(angle) * radial, _rng.randf_range(0.18, 0.42), sin(angle) * radial)
		var tint: Color = puff_tints[idx % puff_tints.size()]
		_add_burst_particle(
			puff_tex,
			origin + start_offset,
			vel,
			0.17 / float(PARTICLE_TEX_SIZE),
			5,
			_rng.randf_range(0.44, 0.66),
			-0.12,
			4.4,
			0.0,
			0.0,
			0.35,
			_rng.randf_range(0.98, 1.28),
			1.45,
			0.0,
			tint
		)


func _add_burst_particle(
	tex: ImageTexture,
	start_pos: Vector3,
	start_vel: Vector3,
	pixel_size: float,
	render_prio: int,
	lifetime: float,
	gravity: float,
	drag: float,
	sway_amp: float,
	sway_freq: float,
	start_scale: float,
	peak_scale: float,
	end_scale: float,
	twinkle_freq: float,
	tint: Color
) -> void:
	if _burst_container == null:
		return

	# Keep total active particle count strictly bounded
	while _burst_particles.size() >= BURST_MAX_COUNT:
		var oldest: BurstParticle = _burst_particles[0]
		if oldest.sprite != null and is_instance_valid(oldest.sprite):
			oldest.sprite.queue_free()
		_burst_particles.remove_at(0)

	var sp: Sprite3D = _make_fx_sprite(tex, pixel_size, render_prio)
	var in_tree: bool = is_inside_tree()
	if in_tree:
		sp.top_level = true
	_burst_container.add_child(sp)

	if in_tree:
		sp.global_position = start_pos
	else:
		sp.position = start_pos
	sp.scale = Vector3(start_scale, start_scale, start_scale)
	sp.modulate = tint

	var bp: BurstParticle = BurstParticle.new()
	bp.sprite = sp
	bp.age = 0.0
	bp.lifetime = lifetime
	bp.pos = start_pos
	bp.vel = start_vel
	bp.gravity = gravity
	bp.drag = drag
	bp.sway_amp = sway_amp
	bp.sway_freq = sway_freq
	bp.sway_phase = _rng.randf_range(0.0, TAU)
	bp.start_scale = start_scale
	bp.peak_scale = peak_scale
	bp.end_scale = end_scale
	bp.twinkle_freq = twinkle_freq
	bp.tint = tint
	_burst_particles.append(bp)


func _update_burst_particles(dt: float) -> void:
	var i: int = _burst_particles.size() - 1
	while i >= 0:
		var bp: BurstParticle = _burst_particles[i]
		bp.age += dt
		var u: float = clampf(bp.age / maxf(bp.lifetime, 0.01), 0.0, 1.0)
		if u >= 1.0 or bp.sprite == null or not is_instance_valid(bp.sprite):
			if bp.sprite != null and is_instance_valid(bp.sprite):
				bp.sprite.queue_free()
			_burst_particles.remove_at(i)
			i -= 1
			continue

		bp.vel.y += bp.gravity * dt
		bp.vel *= exp(-bp.drag * dt)
		bp.pos += bp.vel * dt

		var draw_pos: Vector3 = bp.pos
		if bp.sway_amp > 0.0:
			draw_pos.x += sin(bp.age * bp.sway_freq + bp.sway_phase) * bp.sway_amp

		if bp.sprite.top_level and bp.sprite.is_inside_tree():
			bp.sprite.global_position = draw_pos
		else:
			bp.sprite.position = draw_pos

		# Elastic pop-in up to u=0.22, then smooth transition to end_scale
		var s: float = bp.peak_scale
		if u < 0.22:
			var t_in: float = u / 0.22
			var overshoot: float = 1.0 + sin(t_in * PI) * 0.14
			s = lerpf(bp.start_scale, bp.peak_scale, smoothstep(0.0, 1.0, t_in)) * overshoot
		else:
			var t_out: float = (u - 0.22) / 0.78
			s = lerpf(bp.peak_scale, bp.end_scale, t_out)

		var alpha: float = bp.tint.a
		if u < 0.10:
			alpha *= smoothstep(0.0, 0.10, u)
		elif u > 0.55:
			alpha *= (1.0 - smoothstep(0.55, 1.0, u))

		if bp.twinkle_freq > 0.0:
			var tw: float = 0.76 + 0.24 * sin(bp.age * bp.twinkle_freq + bp.sway_phase)
			s *= (0.90 + 0.14 * tw)
			alpha *= tw

		bp.sprite.scale = Vector3(s, s, s)
		bp.sprite.modulate = Color(bp.tint.r, bp.tint.g, bp.tint.b, clampf(alpha, 0.0, 1.0))
		i -= 1


func _make_fx_sprite(tex: ImageTexture, pixel_size: float, render_prio: int) -> Sprite3D:
	var sp: Sprite3D = Sprite3D.new()
	sp.texture = tex
	sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sp.shaded = false
	sp.transparent = true
	sp.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sp.pixel_size = pixel_size
	sp.render_priority = render_prio
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return sp


# =============================================================================
# Emote Kind Normalization & Static Texture Cache
# =============================================================================
static func _normalize_emote_kind(raw_kind: String) -> String:
	var key: String = raw_kind.strip_edges().to_lower()
	if key.is_empty():
		return ""
	if SUPPORTED_EMOTES.has(key):
		return key
	match key:
		"love", "hearts":
			return "heart"
		"blush", "embarrassed":
			return "shy"
		"sparkle", "star", "stars":
			return "twinkle"
		"music", "sing":
			return "note"
		"surprise", "shock", "!":
			return "exclaim"
		"confused", "think", "?":
			return "question"
		"sleep", "sleepy", "z":
			return "zzz"
		"nervous", "drop", "awkward":
			return "sweat"
		_:
			return ""


static func _get_emote_texture(kind: String) -> ImageTexture:
	if _emote_tex_cache.has(kind):
		var cached: Variant = _emote_tex_cache[kind]
		if cached is ImageTexture:
			return cached as ImageTexture
	var generated: ImageTexture = _build_emote_texture(kind)
	if generated != null:
		_emote_tex_cache[kind] = generated
	return generated


static func _get_particle_texture(key: String) -> ImageTexture:
	if _particle_tex_cache.has(key):
		var cached: Variant = _particle_tex_cache[key]
		if cached is ImageTexture:
			return cached as ImageTexture
	var generated: ImageTexture = _build_particle_texture(key)
	if generated != null:
		_particle_tex_cache[key] = generated
	return generated


# =============================================================================
# Pure-Code Procedural Anti-Aliased SDF Texture Generators
# =============================================================================
static func _build_emote_texture(kind: String) -> ImageTexture:
	var sz: int = EMOTE_TEX_SIZE
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(sz * sz * 4)

	var aa: float = 2.1 / float(sz)
	var rim_col: Color = _emote_rim_color(kind)
	var badge_tint_bot: Color = rim_col.lerp(Color.WHITE, 0.82)
	var shadow_col: Color = Color(0.10, 0.18, 0.32, 1.0)

	var idx: int = 0
	for y: int in range(sz):
		var py: float = ((float(y) + 0.5) / float(sz)) * 2.0 - 1.0
		for x: int in range(sz):
			var px: float = ((float(x) + 0.5) / float(sz)) * 2.0 - 1.0
			var p: Vector2 = Vector2(px, py)

			# Initialize RGB to rim tint with alpha=0 to prevent dark bilinear/mipmap fringes
			var r: float = rim_col.r
			var g: float = rim_col.g
			var b: float = rim_col.b
			var a: float = 0.0

			# 1. Soft comic drop shadow
			var d_shadow: float = _sd_emote_badge(p - Vector2(0.035, 0.055))
			var shadow_a: float = (1.0 - smoothstep(-0.02, 0.13, d_shadow)) * 0.22
			if shadow_a > 0.001:
				r = shadow_col.r
				g = shadow_col.g
				b = shadow_col.b
				a = shadow_a

			# 2. Blue Archive glossy rounded comic badge (colored rim + bright cream-white card)
			var d_badge: float = _sd_emote_badge(p)
			var outer_cov: float = 1.0 - smoothstep(-aa, aa, d_badge)
			if outer_cov > 0.001:
				var inner_cov: float = 1.0 - smoothstep(-0.078 - aa, -0.078 + aa, d_badge)
				var grad_t: float = clampf((py + 0.65) / 1.35, 0.0, 1.0)
				var card_r: float = lerpf(1.0, badge_tint_bot.r, grad_t * 0.55)
				var card_g: float = lerpf(1.0, badge_tint_bot.g, grad_t * 0.55)
				var card_b: float = lerpf(1.0, badge_tint_bot.b, grad_t * 0.55)
				var br: float = lerpf(rim_col.r, card_r, inner_cov)
				var bg: float = lerpf(rim_col.g, card_g, inner_cov)
				var bb: float = lerpf(rim_col.b, card_b, inner_cov)
				var out_a: float = outer_cov + a * (1.0 - outer_cov)
				if out_a > 0.0001:
					r = (br * outer_cov + r * a * (1.0 - outer_cov)) / out_a
					g = (bg * outer_cov + g * a * (1.0 - outer_cov)) / out_a
					b = (bb * outer_cov + b * a * (1.0 - outer_cov)) / out_a
					a = out_a

			# 3. Foreground emote artwork inside the badge
			var fg: Color = _sample_emote_symbol(kind, p, aa)
			if fg.a > 0.001:
				var out_a2: float = fg.a + a * (1.0 - fg.a)
				if out_a2 > 0.0001:
					r = (fg.r * fg.a + r * a * (1.0 - fg.a)) / out_a2
					g = (fg.g * fg.a + g * a * (1.0 - fg.a)) / out_a2
					b = (fg.b * fg.a + b * a * (1.0 - fg.a)) / out_a2
					a = out_a2

			bytes[idx] = clampi(int(round(r * 255.0)), 0, 255)
			bytes[idx + 1] = clampi(int(round(g * 255.0)), 0, 255)
			bytes[idx + 2] = clampi(int(round(b * 255.0)), 0, 255)
			bytes[idx + 3] = clampi(int(round(a * 255.0)), 0, 255)
			idx += 4

	var img: Image = Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, bytes)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _build_particle_texture(key: String) -> ImageTexture:
	var sz: int = PARTICLE_TEX_SIZE
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(sz * sz * 4)

	var aa: float = 2.2 / float(sz)
	var base_rgb: Color = Color(1.0, 0.96, 0.98, 1.0)
	if key == "zzz_bubble":
		base_rgb = Color(0.84, 0.93, 1.0, 1.0)
	elif key == "p_star":
		base_rgb = Color(1.0, 0.95, 0.72, 1.0)
	elif key == "p_puff":
		base_rgb = Color(0.98, 0.98, 1.0, 1.0)

	var idx: int = 0
	for y: int in range(sz):
		var py: float = ((float(y) + 0.5) / float(sz)) * 2.0 - 1.0
		for x: int in range(sz):
			var px: float = ((float(x) + 0.5) / float(sz)) * 2.0 - 1.0
			var p: Vector2 = Vector2(px, py)
			var col: Color = _sample_particle_pixel(key, p, aa)

			var r: float = col.r if col.a > 0.002 else base_rgb.r
			var g: float = col.g if col.a > 0.002 else base_rgb.g
			var b: float = col.b if col.a > 0.002 else base_rgb.b
			var a: float = col.a

			bytes[idx] = clampi(int(round(r * 255.0)), 0, 255)
			bytes[idx + 1] = clampi(int(round(g * 255.0)), 0, 255)
			bytes[idx + 2] = clampi(int(round(b * 255.0)), 0, 255)
			bytes[idx + 3] = clampi(int(round(a * 255.0)), 0, 255)
			idx += 4

	var img: Image = Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, bytes)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _emote_rim_color(kind: String) -> Color:
	match kind:
		"heart":
			return Color("#FFA6C4")
		"shy":
			return Color("#FFB2C8")
		"twinkle":
			return Color("#FFD76E")
		"note":
			return Color("#8AC9FF")
		"exclaim":
			return Color("#FFB275")
		"question":
			return Color("#8AC9FF")
		"zzz":
			return Color("#A9C6FF")
		"sweat":
			return Color("#8ADFFF")
		_:
			return Color("#9AD0FF")


static func _sd_emote_badge(p: Vector2) -> float:
	# Rounded pill-bubble centered slightly above-right + cute bottom-left comic nub pointing toward head
	var d_box: float = _sd_rounded_box(p - Vector2(0.03, -0.07), Vector2(0.75, 0.65), 0.34)
	var d_tail: float = _sd_tapered_segment(p, Vector2(-0.34, 0.44), Vector2(-0.68, 0.78), 0.16, 0.035)
	return _smin(d_box, d_tail, 0.11)


static func _sample_emote_symbol(kind: String, p: Vector2, aa: float) -> Color:
	match kind:
		"heart":
			return _draw_symbol_heart(p, aa)
		"shy":
			return _draw_symbol_shy(p, aa)
		"twinkle":
			return _draw_symbol_twinkle(p, aa)
		"note":
			return _draw_symbol_note(p, aa)
		"exclaim":
			return _draw_symbol_exclaim(p, aa)
		"question":
			return _draw_symbol_question(p, aa)
		"zzz":
			return _draw_symbol_zzz(p, aa)
		"sweat":
			return _draw_symbol_sweat(p, aa)
		_:
			return Color(0.0, 0.0, 0.0, 0.0)


static func _draw_symbol_heart(p: Vector2, aa: float) -> Color:
	var q: Vector2 = (p - Vector2(0.03, -0.07)) / 0.72
	var d: float = _sd_heart(Vector2(q.x, 0.50 - q.y)) * 0.72
	var cov: float = 1.0 - smoothstep(-aa, aa, d)
	if cov <= 0.001:
		return Color(0.0, 0.0, 0.0, 0.0)

	var grad_t: float = clampf((p.y + 0.42) / 0.76, 0.0, 1.0)
	var col: Color = Color("#FF7FA7").lerp(Color("#F74479"), grad_t)
	# Glossy top-left lobe shine
	var d_hi: float = _sd_ellipse_rot(p - Vector2(-0.15, -0.22), Vector2(0.11, 0.055), -0.58)
	var hi_cov: float = (1.0 - smoothstep(-aa * 1.4, aa * 1.4, d_hi)) * 0.78
	col = col.lerp(Color.WHITE, hi_cov)
	return Color(col.r, col.g, col.b, cov)


static func _draw_symbol_shy(p: Vector2, aa: float) -> Color:
	var out: Color = Color(0.0, 0.0, 0.0, 0.0)
	# Soft rosy blush cloud oval
	var blush_rel: Vector2 = Vector2((p.x + 0.01) / 0.50, (p.y + 0.02) / 0.30)
	var blush_r: float = blush_rel.length()
	var blush_a: float = (1.0 - smoothstep(0.35, 1.05, blush_r)) * 0.48
	if blush_a > 0.001:
		out = Color(1.0, 0.52, 0.67, blush_a)

	# Three crisp diagonal anime blush strokes (`///`)
	var d1: float = _sd_segment(p, Vector2(-0.30, 0.14), Vector2(-0.16, -0.18)) - 0.046
	var d2: float = _sd_segment(p, Vector2(-0.09, 0.16), Vector2(0.05, -0.16)) - 0.046
	var d3: float = _sd_segment(p, Vector2(0.12, 0.14), Vector2(0.26, -0.18)) - 0.046
	var d_slashes: float = minf(d1, minf(d2, d3))
	var slash_cov: float = 1.0 - smoothstep(-aa, aa, d_slashes)
	if slash_cov > 0.001:
		var slash_col: Color = Color("#FF5985").lerp(Color("#FF85A5"), clampf((-p.y + 0.15) * 1.4, 0.0, 1.0))
		out = _blend_over(out, Color(slash_col.r, slash_col.g, slash_col.b, slash_cov))

	# Cute tiny shy heart spark floating cleanly in upper-right corner
	var qh: Vector2 = (p - Vector2(0.41, -0.36)) / 0.19
	var d_mini: float = _sd_heart(Vector2(qh.x, 0.50 - qh.y)) * 0.19
	var mini_cov: float = 1.0 - smoothstep(-aa, aa, d_mini)
	if mini_cov > 0.001:
		out = _blend_over(out, Color(1.0, 0.42, 0.62, mini_cov))

	return out


static func _draw_symbol_twinkle(p: Vector2, aa: float) -> Color:
	var out: Color = Color(0.0, 0.0, 0.0, 0.0)

	# Main golden 4-point sparkle star
	var d_big: float = _sd_star4(p - Vector2(-0.13, -0.04), 0.39, 0.108) - 0.016
	var big_cov: float = 1.0 - smoothstep(-aa, aa, d_big)
	if big_cov > 0.001:
		var r_center: float = clampf((p - Vector2(-0.13, -0.04)).length() / 0.32, 0.0, 1.0)
		var gold: Color = Color("#FFF7BD").lerp(Color("#FFB922"), smoothstep(0.05, 0.92, r_center))
		out = _blend_over(out, Color(gold.r, gold.g, gold.b, big_cov))

	# Companion BA sky-blue sparkle cleanly separated at upper right
	var d_sky: float = _sd_star4(p - Vector2(0.36, -0.31), 0.195, 0.056) - 0.009
	var sky_cov: float = 1.0 - smoothstep(-aa, aa, d_sky)
	if sky_cov > 0.001:
		var sky_r: float = clampf((p - Vector2(0.36, -0.31)).length() / 0.17, 0.0, 1.0)
		var sky_c: Color = Color("#DFF4FF").lerp(Color("#1A9BFF"), sky_r)
		out = _blend_over(out, Color(sky_c.r, sky_c.g, sky_c.b, sky_cov))

	# Small warm gold twinkle at lower right
	var d_sm: float = _sd_star4(p - Vector2(0.32, 0.20), 0.145, 0.044) - 0.008
	var sm_cov: float = 1.0 - smoothstep(-aa, aa, d_sm)
	if sm_cov > 0.001:
		out = _blend_over(out, Color(1.0, 0.80, 0.28, sm_cov))

	return out


static func _draw_symbol_note(p: Vector2, aa: float) -> Color:
	# Beamed cheerful eighth notes (♫)
	var d_head_l: float = _sd_ellipse_rot(p - Vector2(-0.20, 0.18), Vector2(0.15, 0.105), -0.34)
	var d_head_r: float = _sd_ellipse_rot(p - Vector2(0.24, 0.10), Vector2(0.15, 0.105), -0.34)
	var d_stem_l: float = _sd_segment(p, Vector2(-0.085, 0.15), Vector2(-0.085, -0.32)) - 0.044
	var d_stem_r: float = _sd_segment(p, Vector2(0.355, 0.07), Vector2(0.355, -0.40)) - 0.044
	var d_beam: float = _sd_segment(p, Vector2(-0.085, -0.32), Vector2(0.355, -0.40)) - 0.068
	var d_note: float = minf(minf(d_head_l, d_head_r), minf(minf(d_stem_l, d_stem_r), d_beam))

	var cov: float = 1.0 - smoothstep(-aa, aa, d_note)
	if cov <= 0.001:
		return Color(0.0, 0.0, 0.0, 0.0)

	var grad_t: float = clampf((p.y + 0.44) / 0.72, 0.0, 1.0)
	var col: Color = Color("#46B6FF").lerp(Color("#128AFA"), grad_t)
	# Gloss dots on both noteheads
	var d_hi_l: float = (p - Vector2(-0.24, 0.14)).length() - 0.036
	var d_hi_r: float = (p - Vector2(0.20, 0.06)).length() - 0.036
	var hi: float = (1.0 - smoothstep(-aa, aa, minf(d_hi_l, d_hi_r))) * 0.75
	col = col.lerp(Color.WHITE, hi)
	return Color(col.r, col.g, col.b, cov)


static func _draw_symbol_exclaim(p: Vector2, aa: float) -> Color:
	var out: Color = Color(0.0, 0.0, 0.0, 0.0)

	# Two tiny golden comic shock ticks at top corners
	var d_tick_l: float = _sd_segment(p, Vector2(-0.30, -0.26), Vector2(-0.42, -0.36)) - 0.032
	var d_tick_r: float = _sd_segment(p, Vector2(0.36, -0.26), Vector2(0.48, -0.36)) - 0.032
	var tick_cov: float = 1.0 - smoothstep(-aa, aa, minf(d_tick_l, d_tick_r))
	if tick_cov > 0.001:
		out = _blend_over(out, Color(1.0, 0.76, 0.24, tick_cov))

	# Plump tapered exclamation bar + round bottom dot
	var d_bar: float = _sd_tapered_segment(p, Vector2(0.03, -0.43), Vector2(0.03, 0.02), 0.115, 0.068)
	var d_dot: float = (p - Vector2(0.03, 0.26)).length() - 0.095
	var d_ex: float = minf(d_bar, d_dot)
	var cov: float = 1.0 - smoothstep(-aa, aa, d_ex)
	if cov > 0.001:
		var grad_t: float = clampf((p.y + 0.45) / 0.80, 0.0, 1.0)
		var col: Color = Color("#FF9C3B").lerp(Color("#FF5833"), grad_t)
		var d_hi: float = _sd_segment(p, Vector2(-0.015, -0.38), Vector2(-0.01, -0.14)) - 0.022
		col = col.lerp(Color.WHITE, (1.0 - smoothstep(-aa, aa, d_hi)) * 0.62)
		out = _blend_over(out, Color(col.r, col.g, col.b, cov))

	return out


static func _draw_symbol_question(p: Vector2, aa: float) -> Color:
	# Smooth curved question-mark hook + stem + dot
	var arc_center: Vector2 = Vector2(0.03, -0.23)
	var arc_r: float = 0.185
	var d_arc: float = _sd_arc(p, arc_center, arc_r, deg_to_rad(-168.0), deg_to_rad(52.0)) - 0.074
	var arc_end: Vector2 = arc_center + Vector2(cos(deg_to_rad(52.0)), sin(deg_to_rad(52.0))) * arc_r
	var d_neck: float = _sd_segment(p, arc_end, Vector2(0.03, -0.01)) - 0.072
	var d_stem: float = _sd_segment(p, Vector2(0.03, -0.01), Vector2(0.03, 0.06)) - 0.070
	var d_dot: float = (p - Vector2(0.03, 0.27)).length() - 0.088
	var d_q: float = minf(minf(d_arc, d_neck), minf(d_stem, d_dot))

	var cov: float = 1.0 - smoothstep(-aa, aa, d_q)
	if cov <= 0.001:
		return Color(0.0, 0.0, 0.0, 0.0)

	var grad_t: float = clampf((p.y + 0.45) / 0.80, 0.0, 1.0)
	var col: Color = Color("#46B6FF").lerp(Color("#128AFA"), grad_t)
	var d_hi: float = _sd_arc(p, arc_center + Vector2(-0.01, -0.015), arc_r + 0.015, deg_to_rad(-145.0), deg_to_rad(-58.0)) - 0.018
	col = col.lerp(Color.WHITE, (1.0 - smoothstep(-aa, aa, d_hi)) * 0.58)
	return Color(col.r, col.g, col.b, cov)


static func _draw_symbol_zzz(p: Vector2, aa: float) -> Color:
	var out: Color = Color(0.0, 0.0, 0.0, 0.0)

	# Big lower-left Z
	var d_z1: float = _sd_letter_z(p, Vector2(-0.14, 0.06), 0.165, 0.19, 0.056)
	var cov1: float = 1.0 - smoothstep(-aa, aa, d_z1)
	if cov1 > 0.001:
		var t1: float = clampf((p.y + 0.16) / 0.44, 0.0, 1.0)
		var c1: Color = Color("#88BFFF").lerp(Color("#5285F5"), t1)
		out = _blend_over(out, Color(c1.r, c1.g, c1.b, cov1))

	# Medium upper-right z
	var d_z2: float = _sd_letter_z(p, Vector2(0.26, -0.20), 0.115, 0.135, 0.044)
	var cov2: float = 1.0 - smoothstep(-aa, aa, d_z2)
	if cov2 > 0.001:
		var t2: float = clampf((p.y + 0.36) / 0.32, 0.0, 1.0)
		var c2: Color = Color("#A7D2FF").lerp(Color("#6A9BFF"), t2)
		out = _blend_over(out, Color(c2.r, c2.g, c2.b, cov2))

	# Tiny dreamy sparkle dot
	var d_dot: float = (p - Vector2(-0.36, -0.31)).length() - 0.040
	var dot_cov: float = 1.0 - smoothstep(-aa, aa, d_dot)
	if dot_cov > 0.001:
		out = _blend_over(out, Color(0.72, 0.85, 1.0, dot_cov))

	return out


static func _draw_symbol_sweat(p: Vector2, aa: float) -> Color:
	# Exact smooth anime teardrop
	var d_drop: float = _sd_vertical_teardrop(p, 0.03, 0.10, 0.255, -0.40, 0.028)
	var cov: float = 1.0 - smoothstep(-aa, aa, d_drop)
	if cov <= 0.001:
		return Color(0.0, 0.0, 0.0, 0.0)

	var grad_t: float = clampf((p.y + 0.42) / 0.78, 0.0, 1.0)
	var col: Color = Color("#9BE5FF").lerp(Color("#2DA8FF"), grad_t)
	# Crisp rim highlight + curved white belly shine
	var rim_hi: float = smoothstep(-0.08, -0.01, d_drop) * 0.22
	col = col.lerp(Color("#128AFA"), rim_hi)
	var d_shine: float = _sd_ellipse_rot(p - Vector2(-0.085, 0.08), Vector2(0.042, 0.115), -0.22)
	var d_dot: float = (p - Vector2(-0.06, -0.08)).length() - 0.028
	var hi_cov: float = (1.0 - smoothstep(-aa * 1.2, aa * 1.2, minf(d_shine, d_dot))) * 0.85
	col = col.lerp(Color.WHITE, hi_cov)
	return Color(col.r, col.g, col.b, cov)


static func _sample_particle_pixel(key: String, p: Vector2, aa: float) -> Color:
	match key:
		"zzz_bubble":
			return _draw_particle_zzz_bubble(p, aa)
		"p_heart":
			return _draw_particle_heart(p, aa)
		"p_star":
			return _draw_particle_star(p, aa)
		"p_puff":
			return _draw_particle_puff(p, aa)
		_:
			return Color(0.0, 0.0, 0.0, 0.0)


static func _draw_particle_zzz_bubble(p: Vector2, aa: float) -> Color:
	var out: Color = Color(0.0, 0.0, 0.0, 0.0)

	# Translucent dreamy soap-bubble halo
	var d_circ: float = p.length() - 0.86
	var fill_cov: float = 1.0 - smoothstep(-aa * 2.0, aa * 2.0, d_circ)
	if fill_cov > 0.001:
		var edge_glow: float = smoothstep(-0.24, -0.02, d_circ)
		var bub_col: Color = Color("#E8F5FF").lerp(Color("#99CAFF"), edge_glow * 0.72)
		var bub_a: float = (0.30 + edge_glow * 0.42) * fill_cov
		out = Color(bub_col.r, bub_col.g, bub_col.b, bub_a)

		# Subtle glossy curved highlight on upper-left bubble rim
		var d_glint: float = _sd_ellipse_rot(p - Vector2(-0.34, -0.44), Vector2(0.18, 0.075), -0.68)
		var glint_cov: float = (1.0 - smoothstep(-aa * 1.6, aa * 1.6, d_glint)) * 0.65
		if glint_cov > 0.001:
			out = _blend_over(out, Color(1.0, 1.0, 1.0, glint_cov))

	# Crisp white-outlined sky-blue Z centered in the bubble
	var d_z: float = _sd_letter_z(p, Vector2(0.0, 0.03), 0.30, 0.34, 0.105)
	var border_cov: float = 1.0 - smoothstep(-aa, aa, d_z - 0.085)
	if border_cov > 0.001:
		out = _blend_over(out, Color(1.0, 1.0, 1.0, border_cov * 0.96))

	var z_cov: float = 1.0 - smoothstep(-aa, aa, d_z)
	if z_cov > 0.001:
		var z_t: float = clampf((p.y + 0.42) / 0.84, 0.0, 1.0)
		var z_col: Color = Color("#7CB8FF").lerp(Color("#4E88F6"), z_t)
		out = _blend_over(out, Color(z_col.r, z_col.g, z_col.b, z_cov))

	return out


static func _draw_particle_heart(p: Vector2, aa: float) -> Color:
	var q: Vector2 = p / 1.18
	var d: float = _sd_heart(Vector2(q.x, 0.50 - q.y)) * 1.18
	var out: Color = Color(0.0, 0.0, 0.0, 0.0)

	# Crisp white sticker rim
	var rim_cov: float = 1.0 - smoothstep(-aa, aa, d - 0.095)
	if rim_cov > 0.001:
		out = Color(1.0, 1.0, 1.0, rim_cov * 0.95)

	# Glossy pink-coral interior
	var fill_cov: float = 1.0 - smoothstep(-aa, aa, d)
	if fill_cov > 0.001:
		var gt: float = clampf((p.y + 0.62) / 1.24, 0.0, 1.0)
		var col: Color = Color("#FF8EB3").lerp(Color("#FF4A82"), gt)
		var d_hi: float = _sd_ellipse_rot(p - Vector2(-0.26, -0.28), Vector2(0.17, 0.085), -0.58)
		col = col.lerp(Color.WHITE, (1.0 - smoothstep(-aa * 1.5, aa * 1.5, d_hi)) * 0.80)
		out = _blend_over(out, Color(col.r, col.g, col.b, fill_cov))

	return out


static func _draw_particle_star(p: Vector2, aa: float) -> Color:
	var out: Color = Color(0.0, 0.0, 0.0, 0.0)

	# Soft warm outer sparkle aura
	var r_dist: float = p.length()
	var aura_a: float = (1.0 - smoothstep(0.12, 0.88, r_dist)) * 0.34
	if aura_a > 0.001:
		out = Color(1.0, 0.96, 0.78, aura_a)

	# Crisp 4-point star
	var d_star: float = _sd_star4(p, 0.82, 0.21) - 0.025
	var star_cov: float = 1.0 - smoothstep(-aa, aa, d_star)
	if star_cov > 0.001:
		var core_t: float = clampf(r_dist / 0.62, 0.0, 1.0)
		var col: Color = Color.WHITE.lerp(Color("#FFE066"), smoothstep(0.08, 0.82, core_t))
		out = _blend_over(out, Color(col.r, col.g, col.b, star_cov))

	return out


static func _draw_particle_puff(p: Vector2, aa: float) -> Color:
	# Fluffy cartoon cloud puff formed from smooth union of 4 soft circles
	var d1: float = (p - Vector2(0.0, 0.08)).length() - 0.44
	var d2: float = (p - Vector2(-0.36, 0.14)).length() - 0.31
	var d3: float = (p - Vector2(0.36, 0.14)).length() - 0.30
	var d4: float = (p - Vector2(-0.04, -0.22)).length() - 0.32
	var d_cloud: float = _smin(_smin(d1, d2, 0.14), _smin(d3, d4, 0.14), 0.14)

	# Softly feathered cartoon puff silhouette
	var cov: float = 1.0 - smoothstep(-0.10 - aa, 0.08 + aa, d_cloud)
	if cov <= 0.001:
		return Color(0.0, 0.0, 0.0, 0.0)

	var shade_t: float = clampf((p.y + 0.45) / 0.95, 0.0, 1.0)
	var col: Color = Color("#FFFFFF").lerp(Color("#E3EFFB"), shade_t * 0.62)
	return Color(col.r, col.g, col.b, cov * 0.92)


# =============================================================================
# Analytical 2D SDF Math Primitives
# =============================================================================
static func _blend_over(dst: Color, src: Color) -> Color:
	var out_a: float = src.a + dst.a * (1.0 - src.a)
	if out_a <= 0.0001:
		return Color(0.0, 0.0, 0.0, 0.0)
	var r: float = (src.r * src.a + dst.r * dst.a * (1.0 - src.a)) / out_a
	var g: float = (src.g * src.a + dst.g * dst.a * (1.0 - src.a)) / out_a
	var b: float = (src.b * src.a + dst.b * dst.a * (1.0 - src.a)) / out_a
	return Color(r, g, b, out_a)


static func _smin(a: float, b: float, k: float) -> float:
	var h: float = clampf(0.5 + 0.5 * (b - a) / maxf(k, 0.0001), 0.0, 1.0)
	return lerpf(b, a, h) - k * h * (1.0 - h)


static func _sd_rounded_box(p: Vector2, half_size: Vector2, radius: float) -> float:
	var q: Vector2 = Vector2(absf(p.x), absf(p.y)) - half_size + Vector2(radius, radius)
	var outside: float = Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length()
	var inside: float = minf(maxf(q.x, q.y), 0.0)
	return outside + inside - radius


static func _sd_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var pa: Vector2 = p - a
	var ba: Vector2 = b - a
	var h: float = clampf(pa.dot(ba) / maxf(ba.length_squared(), 0.00001), 0.0, 1.0)
	return (pa - ba * h).length()


static func _sd_tapered_segment(p: Vector2, a: Vector2, b: Vector2, r_a: float, r_b: float) -> float:
	var pa: Vector2 = p - a
	var ba: Vector2 = b - a
	var h: float = clampf(pa.dot(ba) / maxf(ba.length_squared(), 0.00001), 0.0, 1.0)
	return (pa - ba * h).length() - lerpf(r_a, r_b, h)


static func _sd_ellipse_rot(p: Vector2, radii: Vector2, angle_rad: float) -> float:
	var c: float = cos(angle_rad)
	var s: float = sin(angle_rad)
	var q: Vector2 = Vector2(p.x * c + p.y * s, -p.x * s + p.y * c)
	var rx: float = maxf(radii.x, 0.001)
	var ry: float = maxf(radii.y, 0.001)
	var k0: float = Vector2(q.x / rx, q.y / ry).length()
	if k0 < 0.0001:
		return -minf(rx, ry)
	var k1: float = Vector2(q.x / (rx * rx), q.y / (ry * ry)).length()
	return k0 * (k0 - 1.0) / maxf(k1, 0.0001)


static func _sd_heart(p_in: Vector2) -> float:
	var p: Vector2 = Vector2(absf(p_in.x), p_in.y)
	if p.y + p.x > 1.0:
		return p.distance_to(Vector2(0.25, 0.75)) - 0.35355339
	var d1: float = p.distance_squared_to(Vector2(0.0, 1.0))
	var m: float = 0.5 * maxf(p.x + p.y, 0.0)
	var d2: float = p.distance_squared_to(Vector2(m, m))
	var sgn: float = 1.0 if p.x >= p.y else -1.0
	return sqrt(minf(d1, d2)) * sgn


static func _sd_star4(p_in: Vector2, r_outer: float, r_inner: float) -> float:
	var p: Vector2 = Vector2(absf(p_in.x), absf(p_in.y))
	if p.y > p.x:
		var tmp: float = p.x
		p.x = p.y
		p.y = tmp
	var a: Vector2 = Vector2(r_outer, 0.0)
	var b: Vector2 = Vector2(r_inner, r_inner)
	var ab: Vector2 = b - a
	var ap: Vector2 = p - a
	var t: float = clampf(ap.dot(ab) / maxf(ab.length_squared(), 0.00001), 0.0, 1.0)
	var dist: float = p.distance_to(a + ab * t)
	var cross: float = ab.x * ap.y - ab.y * ap.x
	return -dist if cross >= 0.0 else dist


static func _sd_arc(p: Vector2, center: Vector2, radius: float, start_angle: float, end_angle: float) -> float:
	var rel: Vector2 = p - center
	var ang: float = atan2(rel.y, rel.x)
	if ang >= start_angle and ang <= end_angle:
		return absf(rel.length() - radius)
	var p0: Vector2 = center + Vector2(cos(start_angle), sin(start_angle)) * radius
	var p1: Vector2 = center + Vector2(cos(end_angle), sin(end_angle)) * radius
	return minf(p.distance_to(p0), p.distance_to(p1))


static func _sd_letter_z(p: Vector2, center: Vector2, half_w: float, half_h: float, stroke_r: float) -> float:
	var tl: Vector2 = center + Vector2(-half_w, -half_h)
	var tr: Vector2 = center + Vector2(half_w, -half_h)
	var bl: Vector2 = center + Vector2(-half_w, half_h)
	var br: Vector2 = center + Vector2(half_w, half_h)
	var d_top: float = _sd_segment(p, tl, tr)
	var d_diag: float = _sd_segment(p, tr, bl)
	var d_bot: float = _sd_segment(p, bl, br)
	return minf(d_top, minf(d_diag, d_bot)) - stroke_r


static func _sd_vertical_teardrop(p: Vector2, cx: float, cy_bot: float, r1: float, cy_top: float, r2: float) -> float:
	var px: float = absf(p.x - cx)
	var py: float = cy_bot - p.y
	var h: float = maxf(cy_bot - cy_top, 0.001)
	var b: float = (r1 - r2) / h
	var a: float = sqrt(maxf(1.0 - b * b, 0.0001))
	var k: float = px * (-b) + py * a
	if k < 0.0:
		return Vector2(px, py).length() - r1
	if k > a * h:
		return Vector2(px, py - h).length() - r2
	return px * a + py * b - r1
