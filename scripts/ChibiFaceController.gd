class_name ChibiFaceController
extends Node

## Universal Blue Archive 3D Mouth_* Dynamic Expression & Real-Time Lip-Sync Engine.
## Discovers all Mouth_* MeshInstance3D cards on any BA .glb character, maps unified
## mouth IDs with ordered fallback chains across characters, drives rhythmic activity
## cycles (chew / sip / sleep / drowse) and text-driven speaking lip-sync, cooperates
## cleanly with clip-driven reaction animations (e.g. Cafe_Reaction), and enforces strict
## single-mouth visibility + zeroed blend shapes to prevent stacked mouths.

const SPEAK_BEAT_SEC: float = 0.095
const CHEW_BEAT_SEC: float = 0.32
const SIP_BEAT_SEC: float = 0.90
const SLEEP_BEAT_SEC: float = 1.40

# Universal BA Mouth_* fallback chains (consistent across BA character GLBs)
const EMOTION_CHAINS: Dictionary = {
	"normal": ["Mouth_704", "Mouth_401", "Mouth_305"],
	"focused": ["Mouth_401", "Mouth_305", "Mouth_704"],
	"happy": ["Mouth_500", "Mouth_707", "Mouth_704"],
	"shy": ["Mouth_205", "Mouth_404", "Mouth_506", "Mouth_402"],
	"angry": ["Mouth_602", "Mouth_407", "Mouth_506", "Mouth_401", "Mouth_300"],
	"panic": ["Mouth_506", "Mouth_507", "Mouth_602", "Mouth_502", "Mouth_402", "Mouth_300"],
	"tired": ["Mouth_402", "Mouth_305", "Mouth_205", "Mouth_401"],
	"lazy": ["Mouth_402", "Mouth_305", "Mouth_205", "Mouth_401"],
	"surprised": ["Mouth_503", "Mouth_502", "Mouth_402"],
	"thinking": ["Mouth_402", "Mouth_401", "Mouth_305"],
}

const SPEAK_POOL_WARM: PackedStringArray = ["Mouth_704", "Mouth_402", "Mouth_500", "Mouth_502"]
const SPEAK_POOL_ANGRY: PackedStringArray = ["Mouth_602", "Mouth_502", "Mouth_507", "Mouth_402"]
const SPEAK_POOL_SHY: PackedStringArray = ["Mouth_205", "Mouth_402", "Mouth_506", "Mouth_305"]
const SPEAK_FALLBACK_ORDER: PackedStringArray = ["Mouth_401", "Mouth_704", "Mouth_502", "Mouth_500", "Mouth_402"]

# =============================================================================
# Public API Properties (Strict Interface Contract)
# =============================================================================
var mouth_count: int = 0
var active_mouth_name: String = ""
var is_speaking: bool = false

# =============================================================================
# Internal State
# =============================================================================
var _mouth_meshes: Array[MeshInstance3D] = []
var _mouth_by_name: Dictionary = {}  # exact node name (String) -> MeshInstance3D
var _mouth_by_lower: Dictionary = {}  # lowercase node name (String) -> exact node name (String)

var _emotion: String = "normal"
var _activity: String = "none"
var _clip_driven: bool = false

# Activity cycling state
var _activity_pool: PackedStringArray = PackedStringArray()
var _activity_cycle_interval: float = 0.0
var _activity_timer: float = 0.0
var _activity_step: int = 0

# Real-time speaking lip-sync state
var _speak_pool: PackedStringArray = PackedStringArray()
var _speak_remaining: float = 0.0
var _speak_beat_timer: float = 0.0
var _last_speak_mouth: String = ""
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()


func _ready() -> void:
	# Run after AnimationPlayer updates so exclusive mouth visibility and zeroed
	# blend shapes reliably override idle/walk clip tracks.
	process_priority = 10


# =============================================================================
# Public API Methods
# =============================================================================
func setup(model_root: Node3D) -> int:
	_clear_state()
	if model_root == null or not is_instance_valid(model_root):
		return 0

	var discovered: Array[MeshInstance3D] = []
	var stack: Array[Node] = [model_root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D:
			var mi: MeshInstance3D = node as MeshInstance3D
			if mi.mesh != null and _is_mouth_card_mesh(mi):
				discovered.append(mi)
		for child: Node in node.get_children():
			stack.append(child)

	# Sort deterministically by mesh name for reproducible fallback ordering
	discovered.sort_custom(func(a: MeshInstance3D, b: MeshInstance3D) -> bool:
		return a.name < b.name
	)

	for mi: MeshInstance3D in discovered:
		var node_name: String = String(mi.name)
		_mouth_meshes.append(mi)
		_mouth_by_name[node_name] = mi
		_mouth_by_lower[node_name.to_lower()] = node_name

	mouth_count = _mouth_meshes.size()
	if mouth_count <= 0:
		return 0

	# Immediately establish exclusive default mouth so bind-pose frames never stack mouths
	var initial_mouth: String = _resolve_emotion_mouth("normal")
	_enforce_exclusive_mouth(initial_mouth)
	return mouth_count


func set_emotion_mouth(emotion: String) -> void:
	var normalized: String = emotion.strip_edges().to_lower()
	if normalized.is_empty():
		normalized = "normal"
	_emotion = normalized

	if mouth_count <= 0:
		return
	if not is_speaking and _activity == "none" and not _clip_driven:
		var target_name: String = _resolve_emotion_mouth(_emotion)
		_enforce_exclusive_mouth(target_name)


func set_activity_mouth(activity: String) -> void:
	var normalized: String = activity.strip_edges().to_lower()
	if normalized.is_empty():
		normalized = "none"

	if normalized == _activity:
		return

	_activity = normalized
	_activity_timer = 0.0
	_activity_step = 0
	_activity_pool = PackedStringArray()
	_activity_cycle_interval = 0.0

	if mouth_count <= 0:
		return

	if _activity == "none":
		if not is_speaking:
			_refresh_non_speaking_mouth()
		return

	_build_activity_plan(_activity)
	if not is_speaking:
		if not _activity_pool.is_empty():
			_enforce_exclusive_mouth(_activity_pool[0])
		else:
			_enforce_exclusive_mouth(_resolve_emotion_mouth(_emotion))


func speak_for_text(text: String, emotion: String = "") -> void:
	var emo_clean: String = emotion.strip_edges().to_lower()
	if not emo_clean.is_empty():
		_emotion = emo_clean

	if mouth_count <= 0:
		is_speaking = false
		return

	var trimmed: String = text.strip_edges()
	if trimmed.is_empty():
		stop_speaking()
		return

	var duration: float = clampf(float(trimmed.length()) * 0.11, 0.9, 3.0)
	_speak_pool = _build_speaking_pool(_emotion)
	if _speak_pool.is_empty():
		is_speaking = false
		return

	is_speaking = true
	_speak_remaining = duration
	_speak_beat_timer = 0.0
	_advance_speaking_mouth()
	_enforce_exclusive_mouth(active_mouth_name)


func stop_speaking() -> void:
	if not is_speaking and _speak_remaining <= 0.0:
		return
	is_speaking = false
	_speak_remaining = 0.0
	_speak_beat_timer = 0.0
	_last_speak_mouth = ""
	if mouth_count > 0:
		_refresh_non_speaking_mouth()


func set_clip_driven(enabled: bool) -> void:
	_clip_driven = enabled
	if mouth_count <= 0:
		return
	if not is_speaking and _activity == "none":
		if _clip_driven:
			_apply_clip_driven_or_fallback()
		else:
			_enforce_exclusive_mouth(_resolve_emotion_mouth(_emotion))


func get_visible_mouth_count() -> int:
	var visible_count: int = 0
	for mi: MeshInstance3D in _mouth_meshes:
		if is_instance_valid(mi) and mi.visible:
			visible_count += 1
	return visible_count


# =============================================================================
# Per-Frame Update (priority 10: after AnimationPlayer)
# =============================================================================
func _process(delta: float) -> void:
	if mouth_count <= 0 or _mouth_meshes.is_empty():
		return

	var dt: float = clampf(delta, 0.0, 0.1)

	# 1. Speaking lip-sync takes highest priority
	if is_speaking:
		_speak_remaining -= dt
		if _speak_remaining <= 0.0:
			is_speaking = false
			_speak_remaining = 0.0
			_speak_beat_timer = 0.0
			_last_speak_mouth = ""
			_refresh_non_speaking_mouth()
		else:
			_speak_beat_timer += dt
			if _speak_beat_timer >= SPEAK_BEAT_SEC:
				_speak_beat_timer = fposmod(_speak_beat_timer, SPEAK_BEAT_SEC)
				_advance_speaking_mouth()
			_enforce_exclusive_mouth(active_mouth_name)
		return

	# 2. Active activity mouth (chew / sip / sleep / drowse / focused / surprised)
	if _activity != "none":
		if _activity_pool.is_empty():
			_build_activity_plan(_activity)
		if _activity_cycle_interval > 0.0 and _activity_pool.size() > 1:
			_activity_timer += dt
			if _activity_timer >= _activity_cycle_interval:
				_activity_timer = fposmod(_activity_timer, _activity_cycle_interval)
				_activity_step = (_activity_step + 1) % _activity_pool.size()
		var act_target: String = (
			_activity_pool[_activity_step % _activity_pool.size()]
			if not _activity_pool.is_empty()
			else _resolve_emotion_mouth(_emotion)
		)
		_enforce_exclusive_mouth(act_target)
		return

	# 3. Native clip-driven mouth animation (e.g. Cafe_Reaction)
	if _clip_driven:
		_apply_clip_driven_or_fallback()
		return

	# 4. Static emotion mouth under strict single-mouth control
	_enforce_exclusive_mouth(_resolve_emotion_mouth(_emotion))


# =============================================================================
# Mouth Discovery & Resolution Helpers
# =============================================================================
func _is_mouth_card_mesh(mi: MeshInstance3D) -> bool:
	var lower: String = mi.name.to_lower()
	if lower.begins_with("mouth_"):
		return true
	if lower.contains("_mouth_"):
		return not lower.contains("body") and not lower.contains("weapon") and not lower.contains("halo")
	return false


func _find_available_mouth(candidate: String) -> String:
	if _mouth_by_name.has(candidate):
		return candidate
	var low: String = candidate.to_lower()
	if _mouth_by_lower.has(low):
		return String(_mouth_by_lower[low])
	# Fallback suffix match for prefixed names such as "CH0231_Mouth_704"
	var suffix: String = "_" + low
	for mi: MeshInstance3D in _mouth_meshes:
		if not is_instance_valid(mi):
			continue
		var n_low: String = mi.name.to_lower()
		if n_low.ends_with(suffix):
			return String(mi.name)
	return ""


func _resolve_first_available(candidates: Array) -> String:
	for raw_cand: Variant in candidates:
		var found: String = _find_available_mouth(String(raw_cand))
		if not found.is_empty():
			return found
	return ""


func _resolve_emotion_mouth(emotion: String) -> String:
	if _mouth_meshes.is_empty():
		return ""

	var raw_chain: Variant = EMOTION_CHAINS.get(emotion, null)
	if raw_chain is Array:
		var hit: String = _resolve_first_available(raw_chain as Array)
		if not hit.is_empty():
			return hit

	# Fallback to "normal" chain
	var normal_chain: Variant = EMOTION_CHAINS.get("normal", null)
	if normal_chain is Array:
		var normal_hit: String = _resolve_first_available(normal_chain as Array)
		if not normal_hit.is_empty():
			return normal_hit

	# Last resort: first valid discovered mouth
	for mi: MeshInstance3D in _mouth_meshes:
		if is_instance_valid(mi):
			return String(mi.name)
	return ""


func _build_activity_plan(activity: String) -> void:
	_activity_pool = PackedStringArray()
	_activity_cycle_interval = 0.0

	match activity:
		"chew":
			_activity_cycle_interval = CHEW_BEAT_SEC
			_activity_pool = _collect_available_unique(["Mouth_404", "Mouth_500", "Mouth_704", "Mouth_402"])
		"sip":
			_activity_cycle_interval = SIP_BEAT_SEC
			_activity_pool = _collect_available_unique(["Mouth_402", "Mouth_704"])
		"sleep", "drowse":
			_activity_cycle_interval = SLEEP_BEAT_SEC
			var rest_mouth: String = _find_available_mouth("Mouth_305")
			if rest_mouth.is_empty():
				rest_mouth = _find_available_mouth("Mouth_401")
			if not rest_mouth.is_empty():
				_activity_pool.append(rest_mouth)
			var breath_mouth: String = _find_available_mouth("Mouth_402")
			if not breath_mouth.is_empty() and not _activity_pool.has(breath_mouth):
				_activity_pool.append(breath_mouth)
		"focused":
			var focus_m: String = _resolve_emotion_mouth("focused")
			if not focus_m.is_empty():
				_activity_pool.append(focus_m)
		"surprised":
			var surp_m: String = _resolve_emotion_mouth("surprised")
			if not surp_m.is_empty():
				_activity_pool.append(surp_m)
		_:
			var emo_m: String = _resolve_emotion_mouth(activity)
			if not emo_m.is_empty():
				_activity_pool.append(emo_m)

	if _activity_pool.is_empty():
		var fallback_m: String = _resolve_emotion_mouth(_emotion)
		if not fallback_m.is_empty():
			_activity_pool.append(fallback_m)


func _build_speaking_pool(emotion: String) -> PackedStringArray:
	var pool: PackedStringArray = PackedStringArray()
	match emotion:
		"angry", "panic", "tsundere", "annoyed":
			pool = _collect_available_unique_packed(SPEAK_POOL_ANGRY)
		"shy", "tired", "lazy", "sleepy", "sad":
			pool = _collect_available_unique_packed(SPEAK_POOL_SHY)
		_:
			pool = _collect_available_unique_packed(SPEAK_POOL_WARM)

	# Ensure at least 2 distinct mouths when available so speaking always animates visibly
	if pool.size() < 2 and mouth_count >= 2:
		for fb: String in SPEAK_FALLBACK_ORDER:
			var found: String = _find_available_mouth(fb)
			if not found.is_empty() and not pool.has(found):
				pool.append(found)
				if pool.size() >= 2:
					break
	if pool.size() < 2 and mouth_count >= 2:
		for mi: MeshInstance3D in _mouth_meshes:
			if is_instance_valid(mi):
				var n: String = String(mi.name)
				if not pool.has(n):
					pool.append(n)
					if pool.size() >= 2:
						break
	if pool.is_empty():
		var single: String = _resolve_emotion_mouth(emotion)
		if not single.is_empty():
			pool.append(single)
	return pool


func _collect_available_unique(candidates: Array) -> PackedStringArray:
	var dst: PackedStringArray = PackedStringArray()
	for raw_c: Variant in candidates:
		var found: String = _find_available_mouth(String(raw_c))
		if not found.is_empty() and not dst.has(found):
			dst.append(found)
	return dst


func _collect_available_unique_packed(candidates: PackedStringArray) -> PackedStringArray:
	var dst: PackedStringArray = PackedStringArray()
	for cand: String in candidates:
		var found: String = _find_available_mouth(cand)
		if not found.is_empty() and not dst.has(found):
			dst.append(found)
	return dst


func _advance_speaking_mouth() -> void:
	var n: int = _speak_pool.size()
	if n <= 0:
		return
	if n == 1:
		active_mouth_name = _speak_pool[0]
		_last_speak_mouth = active_mouth_name
		return

	# Pick a mouth strictly different from the previous beat
	var prev_idx: int = -1
	for i: int in range(n):
		if _speak_pool[i] == _last_speak_mouth:
			prev_idx = i
			break

	var pick_idx: int = 0
	if prev_idx >= 0:
		pick_idx = _rng.randi_range(0, n - 2)
		if pick_idx >= prev_idx:
			pick_idx += 1
	else:
		pick_idx = _rng.randi_range(0, n - 1)

	active_mouth_name = _speak_pool[pick_idx]
	_last_speak_mouth = active_mouth_name


func _refresh_non_speaking_mouth() -> void:
	if _activity != "none":
		if _activity_pool.is_empty():
			_build_activity_plan(_activity)
		var target_act: String = (
			_activity_pool[_activity_step % _activity_pool.size()]
			if not _activity_pool.is_empty()
			else _resolve_emotion_mouth(_emotion)
		)
		_enforce_exclusive_mouth(target_act)
	elif _clip_driven:
		_apply_clip_driven_or_fallback()
	else:
		_enforce_exclusive_mouth(_resolve_emotion_mouth(_emotion))


# =============================================================================
# Strict Exclusive Display & Clip-Driven Cooperation
# =============================================================================
func _apply_clip_driven_or_fallback() -> void:
	var clip_active: Array[MeshInstance3D] = []
	var best_mesh: MeshInstance3D = null
	var best_val: float = 1.0

	for mi: MeshInstance3D in _mouth_meshes:
		if not is_instance_valid(mi):
			continue
		if mi.get_blend_shape_count() > 0:
			var bs_val: float = mi.get_blend_shape_value(0)
			if bs_val < 0.5:
				clip_active.append(mi)
				if bs_val < best_val:
					best_val = bs_val
					best_mesh = mi

	# Exactly 1..2 active blend shapes means the native clip (e.g. Cafe_Reaction) is driving mouths
	if clip_active.size() >= 1 and clip_active.size() <= 2:
		for mi: MeshInstance3D in _mouth_meshes:
			if not is_instance_valid(mi):
				continue
			mi.visible = clip_active.has(mi)
		if best_mesh != null:
			active_mouth_name = String(best_mesh.name)
		else:
			active_mouth_name = String(clip_active[0].name)
		return

	# Otherwise (0 active or >2 active such as bind pose), immediately take over exclusively
	_enforce_exclusive_mouth(_resolve_emotion_mouth(_emotion))


func _enforce_exclusive_mouth(target_name: String) -> void:
	if _mouth_meshes.is_empty():
		active_mouth_name = ""
		return

	var resolved: String = target_name
	if resolved.is_empty() or not _mouth_by_name.has(resolved):
		resolved = _resolve_emotion_mouth(_emotion)

	var target_mesh: MeshInstance3D = null
	var raw_mesh: Variant = _mouth_by_name.get(resolved, null)
	if raw_mesh is MeshInstance3D and is_instance_valid(raw_mesh):
		target_mesh = raw_mesh as MeshInstance3D

	if target_mesh == null:
		for mi: MeshInstance3D in _mouth_meshes:
			if is_instance_valid(mi):
				target_mesh = mi
				resolved = String(mi.name)
				break

	if target_mesh == null:
		active_mouth_name = ""
		return

	for mi: MeshInstance3D in _mouth_meshes:
		if not is_instance_valid(mi):
			continue
		if mi == target_mesh:
			mi.visible = true
			var bs_count: int = mi.get_blend_shape_count()
			for bi: int in range(bs_count):
				mi.set_blend_shape_value(bi, 0.0)
		else:
			mi.visible = false

	active_mouth_name = resolved


func _clear_state() -> void:
	mouth_count = 0
	active_mouth_name = ""
	is_speaking = false
	_mouth_meshes.clear()
	_mouth_by_name.clear()
	_mouth_by_lower.clear()
	_emotion = "normal"
	_activity = "none"
	_clip_driven = false
	_activity_pool = PackedStringArray()
	_activity_cycle_interval = 0.0
	_activity_timer = 0.0
	_activity_step = 0
	_speak_pool = PackedStringArray()
	_speak_remaining = 0.0
	_speak_beat_timer = 0.0
	_last_speak_mouth = ""
