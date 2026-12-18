class_name StudentPersona
extends RefCounted

## Offline student preference and feedback engine covering all 281 StudentRegistry
## records via three-layer resolution (club defaults -> hobby keywords -> single-student
## overrides) plus explainable same-base variant inheritance.
## Pure read-only queries: lazy-loads persona.json on first use, never spawns residents
## or mutates roster/gacha state, and runs 100% offline.

const DATA_PATH: String = "res://assets/data/city/persona.json"
const Registry = preload("res://scripts/settlement/StudentRegistry.gd")
const C = preload("res://scripts/settlement/Charter.gd")

const DEFAULT_TAG_ORDER: Array[String] = [
	"sweet_tooth",
	"quiet_bookworm",
	"outdoor_active",
	"gamer_indoor",
	"gourmet",
	"craft_maker",
]

static var _loaded: bool = false
static var _config: Dictionary = {}
static var _core_by_base: Dictionary = {}
static var _profile_cache: Dictionary = {}


static func is_loaded() -> bool:
	return _loaded


static func reset_cache() -> void:
	_loaded = false
	_config.clear()
	_core_by_base.clear()
	_profile_cache.clear()


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_config.clear()
	_core_by_base.clear()
	_profile_cache.clear()
	if FileAccess.file_exists(DATA_PATH):
		var raw_text: String = FileAccess.get_file_as_string(DATA_PATH)
		var parsed: Variant = JSON.parse_string(raw_text)
		if parsed is Dictionary:
			_config = parsed as Dictionary
	var overrides: Dictionary = _dict(_config.get("student_overrides", {}))
	for core_id_var: Variant in overrides:
		var core_id: String = str(core_id_var)
		var spec: Dictionary = _dict(overrides[core_id_var])
		var base_name: String = str(spec.get("base", "")).strip_edges()
		if not base_name.is_empty() and not _core_by_base.has(base_name):
			_core_by_base[base_name] = core_id


static func _dict(v: Variant) -> Dictionary:
	return v as Dictionary if v is Dictionary else {}


static func _arr(v: Variant) -> Array:
	return v as Array if v is Array else []


static func _string_array(v: Variant) -> Array[String]:
	var out: Array[String] = []
	if v is Array:
		for item: Variant in (v as Array):
			var s: String = str(item).strip_edges()
			if not s.is_empty() and s not in out:
				out.append(s)
	return out


static func _tag_order() -> Array[String]:
	var configured: Array[String] = _string_array(_config.get("tag_order", []))
	return configured if not configured.is_empty() else DEFAULT_TAG_ORDER.duplicate()


static func config() -> Dictionary:
	_ensure_loaded()
	return _config.duplicate(true)


static func resolve_id(who: String) -> String:
	_ensure_loaded()
	var clean: String = who.strip_edges()
	if clean.is_empty():
		return ""
	var aliases: Dictionary = _dict(_config.get("student_aliases", {}))
	if aliases.has(clean):
		return str(aliases[clean]).strip_edges()
	if C.ALIASES.has(clean):
		return str(C.ALIASES[clean]).strip_edges()
	return clean


static func has_override(who: String) -> bool:
	_ensure_loaded()
	var resolved: String = resolve_id(who)
	return _dict(_config.get("student_overrides", {})).has(resolved)


static func all_ids() -> PackedStringArray:
	return Registry.get_all_ids()


static func noise_sensitivity(who: String) -> float:
	return float(profile(who).get("noise_sensitivity", 1.0))


static func profile(who: String) -> Dictionary:
	_ensure_loaded()
	var req_id: String = who.strip_edges()
	if _profile_cache.has(req_id):
		return (_profile_cache[req_id] as Dictionary).duplicate(true)

	var resolved_id: String = resolve_id(req_id)
	var overrides: Dictionary = _dict(_config.get("student_overrides", {}))
	var entry: Dictionary = Registry.get_entry(resolved_id) if not resolved_id.is_empty() else {}
	if entry.is_empty() and not overrides.has(resolved_id):
		var fallback: Dictionary = _unknown_profile(req_id, resolved_id)
		_profile_cache[req_id] = fallback
		return fallback.duplicate(true)

	var computed: Dictionary = _compute_profile(entry, req_id, resolved_id)
	_profile_cache[req_id] = computed
	return computed.duplicate(true)


## Pure offline profile evaluation for an arbitrary (e.g. newly added or synthetic)
## student metadata dictionary without touching StudentRegistry or caches.
static func profile_for_entry(entry: Dictionary, requested_id: String = "") -> Dictionary:
	_ensure_loaded()
	var raw_id: String = requested_id.strip_edges()
	if raw_id.is_empty():
		raw_id = str(entry.get("id", "")).strip_edges()
	var resolved_id: String = resolve_id(raw_id)
	if entry.is_empty() and not _dict(_config.get("student_overrides", {})).has(resolved_id):
		return _unknown_profile(raw_id, resolved_id)
	return _compute_profile(entry, raw_id, resolved_id)


static func _unknown_profile(req_id: String, resolved_id: String) -> Dictionary:
	var defaults: Dictionary = _dict(_config.get("defaults", {}))
	var default_sens: float = float(defaults.get("noise_sensitivity", 1.0))
	return {
		"id": req_id,
		"resolved_id": resolved_id,
		"known": false,
		"is_core": false,
		"base": "",
		"variant": "",
		"club": "",
		"club_canonical": "",
		"hobby": "",
		"likes": [] as Array[String],
		"dislikes": [] as Array[String],
		"noise_sensitivity": default_sens,
		"primary_tag": "",
		"message_id": "",
		"confidence": "fallback",
		"reasons": [{
			"layer": "fallback",
			"code": "unknown_student",
			"detail": "未知学生 ID，离线回退中性默认",
		}],
	}


static func _compute_profile(entry: Dictionary, req_id: String, resolved_id: String) -> Dictionary:
	var defaults: Dictionary = _dict(_config.get("defaults", {}))
	var tags_cfg: Dictionary = _dict(_config.get("tags", {}))
	var club_aliases: Dictionary = _dict(_config.get("club_aliases", {}))
	var club_profiles: Dictionary = _dict(_config.get("club_profiles", {}))
	var hobby_rules: Dictionary = _dict(_config.get("hobby_rules", {}))
	var base_policies: Dictionary = _dict(_config.get("base_policies", {}))
	var overrides: Dictionary = _dict(_config.get("student_overrides", {}))
	var empty_clubs: Array = _arr(_config.get("empty_clubs", ["", "无"]))
	var empty_hobbies: Array = _arr(_config.get("empty_hobbies", ["", "无"]))
	var default_sens: float = float(defaults.get("noise_sensitivity", 1.0))

	var base_name: String = str(entry.get("base", "")).strip_edges()
	var variant_name: String = str(entry.get("variant", "")).strip_edges()
	var raw_club: String = str(entry.get("club", "")).strip_edges()
	var raw_hobby: String = str(entry.get("hobby", "")).strip_edges()
	var is_core: bool = bool(entry.get("is_core", false))

	var reasons: Array = []
	if req_id != resolved_id and not resolved_id.is_empty():
		reasons.append({
			"layer": "alias",
			"code": "student_alias",
			"from": req_id,
			"to": resolved_id,
		})

	# Layer 1: Club defaults (with real-data alias normalization).
	var club_canonical: String = ""
	var club_primary_tag: String = ""
	var likes: Array[String] = []
	if raw_club in empty_clubs:
		reasons.append({
			"layer": "club",
			"code": "empty_club",
			"match": raw_club,
		})
	else:
		club_canonical = str(club_aliases.get(raw_club, raw_club)).strip_edges()
		if club_canonical != raw_club:
			reasons.append({
				"layer": "club",
				"code": "club_alias",
				"from": raw_club,
				"to": club_canonical,
			})
		if club_profiles.has(club_canonical):
			var cspec: Dictionary = _dict(club_profiles[club_canonical])
			club_primary_tag = str(cspec.get("primary_tag", "")).strip_edges()
			for t: String in _string_array(cspec.get("likes", [club_primary_tag])):
				if t not in likes:
					likes.append(t)
			reasons.append({
				"layer": "club",
				"code": "club_default",
				"tag": club_primary_tag,
				"match": club_canonical,
			})
		else:
			reasons.append({
				"layer": "club",
				"code": "unmapped_club",
				"match": club_canonical,
			})

	# Layer 2: Hobby keyword supplement.
	var hobby_matched_any: bool = false
	if raw_hobby in empty_hobbies:
		reasons.append({
			"layer": "hobby",
			"code": "empty_hobby",
			"match": raw_hobby,
		})
	else:
		for tag: String in _tag_order():
			if not hobby_rules.has(tag):
				continue
			var rule: Dictionary = _dict(hobby_rules[tag])
			var hits: Array[String] = []
			for kw_var: Variant in _arr(rule.get("contains", [])):
				var kw: String = str(kw_var)
				if not kw.is_empty() and raw_hobby.contains(kw) and kw not in hits:
					hits.append(kw)
			for ex_var: Variant in _arr(rule.get("exact", [])):
				var ex: String = str(ex_var)
				if not ex.is_empty() and raw_hobby == ex and ex not in hits:
					hits.append(ex)
			if not hits.is_empty():
				hobby_matched_any = true
				if tag not in likes:
					likes.append(tag)
				reasons.append({
					"layer": "hobby",
					"code": "hobby_keyword",
					"tag": tag,
					"matches": hits,
				})
		if not hobby_matched_any:
			reasons.append({
				"layer": "hobby",
				"code": "no_hobby_match",
				"match": raw_hobby,
			})

	# Layer 3: Single-student override, core base inheritance, or base conservative policy.
	var dislikes: Array[String] = []
	var sens: float = default_sens
	var primary_tag: String = ""
	var message_id: String = ""
	var confidence: String = "fallback"
	var overridden: bool = false

	if overrides.has(resolved_id):
		var ov: Dictionary = _dict(overrides[resolved_id])
		overridden = true
		if base_name.is_empty():
			base_name = str(ov.get("base", "")).strip_edges()
		likes = _string_array(ov.get("likes", []))
		dislikes = _string_array(ov.get("dislikes", []))
		sens = float(ov.get("noise_sensitivity", default_sens))
		primary_tag = str(ov.get("primary_tag", likes[0] if not likes.is_empty() else ""))
		message_id = str(ov.get("message_id", resolved_id))
		confidence = str(ov.get("confidence", "verified"))
		reasons.append({
			"layer": "override",
			"code": "student_override",
			"id": resolved_id,
			"detail": str(ov.get("evidence", "")),
		})
		reasons.append({
			"layer": "sensitivity",
			"code": "student_explicit",
			"value": sens,
		})
	elif not base_name.is_empty() and _core_by_base.has(base_name):
		var core_id: String = str(_core_by_base[base_name])
		var core_ov: Dictionary = _dict(overrides[core_id])
		overridden = true
		likes = _string_array(core_ov.get("likes", []))
		dislikes = _string_array(core_ov.get("dislikes", []))
		sens = float(core_ov.get("noise_sensitivity", default_sens))
		primary_tag = str(core_ov.get("primary_tag", likes[0] if not likes.is_empty() else ""))
		message_id = str(core_ov.get("message_id", core_id))
		confidence = str(core_ov.get("confidence", "verified"))
		reasons.append({
			"layer": "base_inheritance",
			"code": "core_variant_inherit",
			"base": base_name,
			"inherited_from": core_id,
			"detail": str(core_ov.get("evidence", "")),
		})
		reasons.append({
			"layer": "sensitivity",
			"code": "core_variant_explicit",
			"inherited_from": core_id,
			"value": sens,
		})
	elif not base_name.is_empty() and base_policies.has(base_name):
		var bp: Dictionary = _dict(base_policies[base_name])
		overridden = true
		likes = _string_array(bp.get("likes", []))
		dislikes = _string_array(bp.get("dislikes", []))
		sens = float(bp.get("noise_sensitivity", default_sens))
		primary_tag = str(bp.get("primary_tag", likes[0] if not likes.is_empty() else ""))
		message_id = ""
		confidence = str(bp.get("confidence", "ambiguous"))
		reasons.append({
			"layer": "base_policy",
			"code": str(bp.get("mode", "conservative_neutral")),
			"base": base_name,
			"detail": str(bp.get("evidence", "")),
		})
		reasons.append({
			"layer": "sensitivity",
			"code": "base_policy_default",
			"value": sens,
		})

	if not overridden:
		for tag: String in likes:
			var tspec: Dictionary = _dict(tags_cfg.get(tag, {}))
			for cond: String in _string_array(tspec.get("default_dislikes", [])):
				if cond not in dislikes:
					dislikes.append(cond)
		primary_tag = club_primary_tag if not club_primary_tag.is_empty() else (likes[0] if not likes.is_empty() else "")
		# Sensitivity priority: explicit override -> club primary tag -> neutral 1.0.
		if not club_primary_tag.is_empty() and tags_cfg.has(club_primary_tag):
			sens = float(_dict(tags_cfg[club_primary_tag]).get("noise_sensitivity", default_sens))
			reasons.append({
				"layer": "sensitivity",
				"code": "club_primary_tag",
				"tag": club_primary_tag,
				"value": sens,
			})
		else:
			sens = default_sens
			reasons.append({
				"layer": "sensitivity",
				"code": "neutral_default",
				"value": sens,
			})
		if likes.is_empty():
			confidence = "fallback"
			reasons.append({
				"layer": "fallback",
				"code": "neutral_default",
				"detail": "无社团默认且无明确爱好关键词命中，保守回退中性",
			})
		elif not club_primary_tag.is_empty() and likes.size() == 1:
			confidence = "high"
		else:
			confidence = "medium"

	return {
		"id": req_id if not req_id.is_empty() else resolved_id,
		"resolved_id": resolved_id,
		"known": true,
		"is_core": is_core,
		"base": base_name,
		"variant": variant_name,
		"club": raw_club,
		"club_canonical": club_canonical,
		"hobby": raw_hobby,
		"likes": likes,
		"dislikes": dislikes,
		"noise_sensitivity": sens,
		"primary_tag": primary_tag,
		"message_id": message_id,
		"confidence": confidence,
		"reasons": reasons,
	}


static func _normalize_scene(raw_kind: String) -> String:
	var k: String = raw_kind.strip_edges().to_lower()
	match k:
		"leisure", "evening", "venue":
			return "leisure"
		"work", "shift":
			return "work"
		"outing", "club", "after_class":
			return "outing"
		"supper", "dinner", "meal":
			return "supper"
		_:
			return k


static func _collect_window(history_var: Variant, window_days: int) -> Array:
	if not (history_var is Array) or window_days <= 0:
		return []
	var by_day: Dictionary = {}
	var seq: int = 0
	for item: Variant in (history_var as Array):
		if not (item is Dictionary):
			continue
		var row: Dictionary = item as Dictionary
		if row.has("complete") and not bool(row.get("complete", true)):
			continue
		var d: int = int(row.get("day", -1))
		if d > 0:
			by_day[d] = row
		else:
			seq -= 1
			by_day[seq] = row
	var keys: Array = by_day.keys()
	keys.sort()
	keys.reverse()
	var out: Array = []
	for k: Variant in keys.slice(0, window_days):
		out.append(by_day[k])
	return out


static func _count_window(window_rows: Array, predicate: Callable) -> int:
	var n: int = 0
	for row_var: Variant in window_rows:
		if predicate.call(row_var as Dictionary):
			n += 1
	return n


## Pure event evaluation.
## event keys: kind ("leisure"|"work"|"outing"|"supper"), tags (Array), job (String),
## day (int), context (Dictionary with base mood/relief/stress, building/target/activity,
## load, hungry, quality_meal, overtime, zone_raw_noise, participated, history).
static func feedback(who: String, event: Dictionary) -> Dictionary:
	_ensure_loaded()
	var prof: Dictionary = profile(who)
	var defaults: Dictionary = _dict(_config.get("defaults", {}))
	var tags_cfg: Dictionary = _dict(_config.get("tags", {}))
	var dislike_cfg: Dictionary = _dict(_config.get("dislike_rules", {}))
	var win_cfg: Dictionary = _dict(_config.get("window", {}))

	var scene: String = _normalize_scene(str(event.get("kind", "")))
	var job: String = str(event.get("job", "")).strip_edges()
	var ctx: Dictionary = _dict(event.get("context", {}))

	var base_mood: int = int(ctx.get("mood", 0))
	var has_relief: bool = ctx.has("relief")
	var has_stress: bool = ctx.has("stress")
	var base_relief: int = maxi(0, int(ctx.get("relief", 0))) if has_relief else maxi(0, -int(ctx.get("stress", 0)))
	var base_stress: int = int(ctx.get("stress", -base_relief)) if has_stress else -base_relief

	# Participation guard: preview, browse, cancelled or non-attendance never triggers feedback.
	var participated: bool = true
	if ctx.has("participated") and not bool(ctx.get("participated")):
		participated = false
	if ctx.has("attend") and not bool(ctx.get("attend")):
		participated = false
	if bool(ctx.get("preview", false)) or bool(ctx.get("cancelled", false)):
		participated = false
	if ctx.has("completed") and not bool(ctx.get("completed")):
		participated = false

	if not participated:
		return {
			"reaction": "neutral",
			"mood": base_mood,
			"relief": base_relief,
			"stress": base_stress,
			"delta_mood": 0,
			"delta_relief": 0,
			"delta_stress": 0,
			"reason_key": "not_participated",
			"message_key": "",
			"params": {},
			"action": "",
			"matched_tag": "",
			"participated": false,
			"multiplier_applied": false,
		}

	var event_tags: Array[String] = _string_array(event.get("tags", []))
	var tag_set: Dictionary = {}
	for t: String in event_tags:
		tag_set[t] = true

	var building: String = str(ctx.get("building", ctx.get("venue", ""))).strip_edges()
	var target: String = str(ctx.get("target", "")).strip_edges()
	var activity: String = str(ctx.get("activity", "")).strip_edges()
	var load_kind: String = str(ctx.get("load", "")).strip_edges()
	var is_heavy: bool = (
		load_kind == "重"
		or bool(ctx.get("heavy", false))
		or tag_set.has("heavy_work")
		or tag_set.has("heavy")
	)
	var is_hungry: bool = (
		bool(ctx.get("hungry", false))
		or bool(ctx.get("missed_meal", false))
		or tag_set.has("hungry")
		or tag_set.has("missed_meal")
	)
	var is_quality_meal: bool = (
		not is_hungry
		and (
			bool(ctx.get("quality_meal", false))
			or bool(ctx.get("excellent", false))
			or int(ctx.get("dish_bonus_value", 0)) > 0
			or tag_set.has("quality_meal")
			or tag_set.has("excellent_meal")
			or tag_set.has("special_meal")
		)
	)
	var is_overtime: bool = (
		bool(ctx.get("early_overtime", false))
		or bool(ctx.get("overtime", false))
		or tag_set.has("early_overtime")
		or tag_set.has("overtime")
	)
	var zone_raw_noise: int = int(ctx.get("zone_raw_noise", 0))
	var already_scaled: bool = (
		bool(ctx.get("already_multiplied", false))
		or bool(ctx.get("already_sweet_scaled", false))
	)

	var ctx_win: Dictionary = _dict(ctx.get("window", {}))
	var window_days: int = maxi(1, int(ctx_win.get("days", win_cfg.get("days", 3))))
	var min_days: int = maxi(1, int(ctx_win.get("min_days", win_cfg.get("min_days", 2))))
	var high_noise_threshold: int = int(ctx_win.get("high_noise_threshold", win_cfg.get("high_noise_threshold", 6)))
	var min_greenery_threshold: int = int(ctx_win.get("min_greenery_threshold", win_cfg.get("min_greenery_threshold", 3)))
	var window_rows: Array = _collect_window(ctx.get("history", []), window_days)
	var has_full_window: bool = window_rows.size() >= window_days

	# 1. Evaluate like matches against profile.likes.
	var matched_likes: Array[String] = []
	for tag: String in _string_array(prof.get("likes", [])):
		if not tags_cfg.has(tag):
			continue
		var tspec: Dictionary = _dict(tags_cfg[tag])
		var hit: bool = false
		var like_buildings: Array = _arr(tspec.get("like_buildings", []))
		if not building.is_empty() and building in like_buildings:
			hit = true
		if not target.is_empty() and target in like_buildings:
			hit = true
		if not hit:
			for lt_var: Variant in _arr(tspec.get("like_tags", [])):
				if tag_set.has(str(lt_var)):
					hit = true
					break
		if not hit and not job.is_empty():
			var like_jobs: Array = _arr(tspec.get("like_jobs", []))
			var excl_heavy: Array = _arr(tspec.get("like_jobs_exclude_heavy", []))
			if job in like_jobs and not (is_heavy and job in excl_heavy):
				hit = true
		if not hit and not activity.is_empty() and scene in ["leisure", "outing"]:
			if activity in _arr(tspec.get("like_activities", [])):
				hit = true
		if not hit and tag == "gourmet" and scene == "supper" and is_quality_meal:
			hit = true
		if hit and tag not in matched_likes:
			matched_likes.append(tag)

	var event_is_sweet: bool = (
		building in ["bakery", "cafe"]
		or tag_set.has("sweet")
		or tag_set.has("bakery")
		or tag_set.has("cafe")
	)
	var event_is_outdoor: bool = (
		building == "commons_park"
		or tag_set.has("outdoor")
		or tag_set.has("commons_park")
		or tag_set.has("park")
		or tag_set.has("sea")
		or tag_set.has("sail")
		or job in ["sail", "shipping"]
	)
	var event_is_indoor_game: bool = (
		building in ["cafe", "club_room"]
		or tag_set.has("game")
		or tag_set.has("club")
		or tag_set.has("after_class")
		or (scene == "outing" and activity in ["pages", "blooms", "signal", "music"])
	)
	var event_is_craft_work: bool = (
		scene == "work"
		and "craft_maker" in matched_likes
	)

	# 2. Evaluate observable dislike conditions against profile.dislikes.
	var matched_dislikes: Array[String] = []
	for cond: String in _string_array(prof.get("dislikes", [])):
		var triggered: bool = false
		match cond:
			"no_sweet_streak":
				if not event_is_sweet and has_full_window:
					var dry_days: int = _count_window(window_rows, func(r: Dictionary) -> bool:
						return not bool(r.get("sweet_leisure", false))
					)
					triggered = dry_days >= min_days
			"high_noise_home":
				if zone_raw_noise >= high_noise_threshold or bool(ctx.get("high_noise_home", false)) or tag_set.has("high_noise") or tag_set.has("high_noise_home"):
					triggered = true
				elif has_full_window:
					var noisy_days: int = _count_window(window_rows, func(r: Dictionary) -> bool:
						return bool(r.get("high_noise_home", false)) or int(r.get("zone_raw_noise", 0)) >= high_noise_threshold
					)
					triggered = noisy_days >= min_days
			"frequent_heavy_work":
				if scene in ["work", "outing"] and has_full_window:
					var heavy_days: int = _count_window(window_rows, func(r: Dictionary) -> bool:
						return bool(r.get("heavy_work", false))
					)
					triggered = heavy_days >= min_days
			"indoor_streak":
				if not event_is_outdoor and has_full_window:
					var cooped_days: int = _count_window(window_rows, func(r: Dictionary) -> bool:
						if bool(r.get("indoor_only", false)):
							return true
						if r.has("outdoor") and not bool(r.get("outdoor", true)):
							return true
						if r.has("park_or_greenery") and not bool(r.get("park_or_greenery", true)):
							return true
						if r.has("zone_has_park") and not bool(r.get("zone_has_park", true)) and int(r.get("zone_greenery", min_greenery_threshold)) < min_greenery_threshold:
							return true
						return false
					)
					triggered = cooped_days >= min_days
			"heavy_farm_streak":
				if not event_is_indoor_game and has_full_window:
					var heavy_farm_days: int = _count_window(window_rows, func(r: Dictionary) -> bool:
						return bool(r.get("heavy_farm", false))
					)
					triggered = heavy_farm_days >= min_days
			"early_overtime":
				if is_overtime:
					triggered = true
				elif not event_is_indoor_game and has_full_window:
					var ot_days: int = _count_window(window_rows, func(r: Dictionary) -> bool:
						return bool(r.get("overtime", false)) or bool(r.get("early_overtime", false))
					)
					triggered = ot_days >= min_days
			"missed_meal":
				triggered = is_hungry
			"idle_streak":
				if not event_is_craft_work and has_full_window:
					var idle_days: int = _count_window(window_rows, func(r: Dictionary) -> bool:
						if bool(r.get("idle", false)):
							return true
						if r.has("worked") and not bool(r.get("worked", true)):
							return true
						return false
					)
					triggered = idle_days >= min_days
		if triggered and cond not in matched_dislikes:
			matched_dislikes.append(cond)

	# 3. Conflict resolution order: personal override -> explicit dislike -> like -> neutral.
	var reaction: String = "neutral"
	var winning_tag: String = ""
	var winning_dislike: String = ""
	var override_spec: Dictionary = _dict(_dict(_config.get("student_overrides", {})).get(str(prof.get("message_id", "")), {}))
	var override_reaction: String = ""
	var event_overrides: Array = _arr(override_spec.get("event_overrides", []))
	for rule_var: Variant in event_overrides:
		if not (rule_var is Dictionary):
			continue
		var rule: Dictionary = rule_var as Dictionary
		var r_scene: String = str(rule.get("kind", ""))
		if not r_scene.is_empty() and r_scene != scene:
			continue
		var r_building: String = str(rule.get("building", ""))
		if not r_building.is_empty() and r_building != building:
			continue
		var r_job: String = str(rule.get("job", ""))
		if not r_job.is_empty() and r_job != job:
			continue
		override_reaction = str(rule.get("reaction", ""))
		if not override_reaction.is_empty():
			winning_tag = str(rule.get("tag", prof.get("primary_tag", "")))
			winning_dislike = str(rule.get("dislike", ""))
			break

	if override_reaction in ["like", "neutral", "dislike"]:
		reaction = override_reaction
	elif not matched_dislikes.is_empty():
		reaction = "dislike"
		if "missed_meal" in matched_dislikes:
			winning_dislike = "missed_meal"
		else:
			winning_dislike = matched_dislikes[0]
		winning_tag = str(_dict(dislike_cfg.get(winning_dislike, {})).get("tag", prof.get("primary_tag", "")))
	elif not matched_likes.is_empty():
		reaction = "like"
		winning_tag = matched_likes[0]
	else:
		reaction = "neutral"
		winning_tag = str(prof.get("primary_tag", ""))

	# 4. Numerical adjustments (single 1.5x on positive mood & positive relief, +2 stress once on dislike,
	#    and gourmet hungry negative mood abs * 1.5).
	var out_mood: int = base_mood
	var out_relief: int = base_relief
	var out_stress: int = base_stress
	var multiplier_applied: bool = false

	if reaction == "like":
		var mult: float = float(defaults.get("reaction_multiplier", 1.5))
		if not already_scaled:
			if base_mood > 0:
				out_mood = roundi(float(base_mood) * mult)
				multiplier_applied = true
			if base_relief > 0:
				out_relief = roundi(float(base_relief) * mult)
				out_stress = base_stress - (out_relief - base_relief)
				multiplier_applied = true
	elif reaction == "dislike":
		var stress_pen: int = int(defaults.get("dislike_stress_penalty", 2))
		out_stress = base_stress + stress_pen
		out_relief = maxi(0, base_relief - stress_pen) if base_relief > 0 else 0
		if winning_dislike == "missed_meal" and base_mood < 0 and not already_scaled:
			var hungry_mult: float = float(defaults.get("gourmet_hungry_mood_multiplier", 1.5))
			out_mood = -roundi(float(absi(base_mood)) * hungry_mult)
			multiplier_applied = true

	# 5. Reason key, W ui_23.json message key, params, and U action button key.
	var student_name: String = str(ctx.get("student_name", C.name_of(who) if not who.strip_edges().is_empty() else ""))
	var raw_building_name: String = str(ctx.get("building_name", C.name_of(building) if not building.is_empty() else ""))
	var building_name: String = raw_building_name if not raw_building_name.is_empty() else "设施"
	var msg_id: String = str(prof.get("message_id", ""))
	var reason_key: String = "neutral.default"
	var message_key: String = "persona.reaction.neutral"
	var params: Dictionary = {}
	var action: String = ""

	if reaction == "like":
		reason_key = "like." + winning_tag if not winning_tag.is_empty() else "like.override"
		if not msg_id.is_empty():
			message_key = "student.%s.like" % msg_id
			params = {}
		elif scene == "supper" and winning_tag == "gourmet":
			message_key = "persona.gourmet.like.supper"
			params = {}
		elif scene in ["leisure", "work", "outing"] and not winning_tag.is_empty():
			message_key = "persona.%s.like.%s" % [winning_tag, scene]
			if scene == "leisure":
				params = {"building": building_name}
		else:
			message_key = "persona.reaction.like"
	elif reaction == "dislike":
		reason_key = "dislike." + winning_dislike if not winning_dislike.is_empty() else "dislike.override"
		var dspec: Dictionary = _dict(dislike_cfg.get(winning_dislike, {}))
		action = str(dspec.get("work_action", dspec.get("action", "persona.btn_staff")) if scene == "work" else dspec.get("action", "persona.btn_staff"))
		if not msg_id.is_empty():
			message_key = "student.%s.dislike" % msg_id
			params = {}
		elif scene == "supper" and winning_tag == "gourmet":
			message_key = "persona.gourmet.dislike.supper"
			params = {"student": student_name}
		elif scene in ["leisure", "work", "outing"] and not winning_tag.is_empty():
			message_key = "persona.%s.dislike.%s" % [winning_tag, scene]
			params = {"student": student_name}
		else:
			message_key = "persona.reaction.dislike"
	else:
		reason_key = "neutral.default" if bool(prof.get("known", false)) else "neutral.unknown_student"
		var ptag: String = str(prof.get("primary_tag", ""))
		if ptag == "gourmet" and scene == "supper":
			message_key = "persona.gourmet.neutral.supper"
			params = {"student": student_name}
		elif not ptag.is_empty() and scene in ["leisure", "work", "outing"]:
			message_key = "persona.%s.neutral.%s" % [ptag, scene]
			if scene == "leisure":
				params = {"student": student_name, "building": building_name}
			else:
				params = {"student": student_name}
		else:
			message_key = "persona.reaction.neutral"

	return {
		"reaction": reaction,
		"mood": out_mood,
		"relief": out_relief,
		"stress": out_stress,
		"delta_mood": out_mood - base_mood,
		"delta_relief": out_relief - base_relief,
		"delta_stress": out_stress - base_stress,
		"reason_key": reason_key,
		"message_key": message_key,
		"params": params,
		"action": action,
		"matched_tag": winning_tag,
		"participated": true,
		"multiplier_applied": multiplier_applied,
		"building": building,
		"kind": scene,
	}
