class_name TownMessages
extends RefCounted

## Town message board and recent feedback log for completed student activities.
## Stores compact facts, message keys and ID-derived parameters (no duplicated prose),
## enforces per-event_id deduplication, uses an independent reproducible 25% positive
## comment filter (never touching global/gacha/weather RNG), keeps a 28-entry ring
## buffer, and falls back cleanly to functional labels when W ui_23.json is absent.

const VERSION: int = 1
const KEEP: int = 28
const MAX_SEEN: int = 256
const DEFAULT_POSITIVE_RATE: float = 0.25
const VALID_REACTIONS: Array[String] = ["like", "neutral", "dislike"]
const UI_TEXT_PATH: String = "res://assets/data/city/ui_23.json"

const C = preload("res://scripts/settlement/Charter.gd")
const Persona = preload("res://scripts/settlement/StudentPersona.gd")

static var _ui_catalog_loaded: bool = false
static var _ui_catalog: Dictionary = {}

var salt: int = 0
var positive_rate: float = DEFAULT_POSITIVE_RATE
var _entries: Array = []
var _seen_order: Array[String] = []
var _seen_days: Dictionary = {}


func _init(seed_salt: int = 0, rate: float = DEFAULT_POSITIVE_RATE) -> void:
	salt = seed_salt
	positive_rate = clampf(rate, 0.0, 1.0)


func clear() -> void:
	_entries.clear()
	_seen_order.clear()
	_seen_days.clear()


func count() -> int:
	return _entries.size()


func has_event(event_id: String) -> bool:
	return _seen_days.has(event_id.strip_edges())


## Build a unique, stable event identifier distinguishing day, activity kind
## (leisure / work / outing / supper), student id, shift/slot and detail.
static func make_event_id(day: int, kind: String, who: String, slot: String = "", detail: String = "") -> String:
	var parts: PackedStringArray = PackedStringArray([
		"d%d" % maxi(0, day),
		kind.strip_edges().to_lower(),
		who.strip_edges(),
	])
	var clean_slot: String = slot.strip_edges()
	if not clean_slot.is_empty():
		parts.append(clean_slot)
	var clean_detail: String = detail.strip_edges()
	if not clean_detail.is_empty():
		parts.append(clean_detail)
	return ":".join(parts)


## Pure 32-bit FNV-1a + Murmur3 avalanche hash over UTF-8 bytes.
## Independent of Godot global RNG, Gacha RNG and weather RNG.
static func hash_u32(text: String, seed_salt: int = 0) -> int:
	var h: int = (2166136261 ^ (seed_salt & 0xFFFFFFFF)) & 0xFFFFFFFF
	var bytes: PackedByteArray = text.to_utf8_buffer()
	for b: int in bytes:
		h = ((h ^ b) * 16777619) & 0xFFFFFFFF
	h = (h ^ (h >> 16)) & 0xFFFFFFFF
	h = (h * 0x85ebca6b) & 0xFFFFFFFF
	h = (h ^ (h >> 13)) & 0xFFFFFFFF
	h = (h * 0xc2b2ae35) & 0xFFFFFFFF
	h = (h ^ (h >> 16)) & 0xFFFFFFFF
	return h


static func should_post_positive(event_id: String, rate: float = DEFAULT_POSITIVE_RATE, seed_salt: int = 0) -> bool:
	var clamped: float = clampf(rate, 0.0, 1.0)
	if clamped <= 0.0:
		return false
	if clamped >= 1.0:
		return true
	var bucket: int = hash_u32(event_id, seed_salt) % 10000
	var threshold: int = roundi(clamped * 10000.0)
	return bucket < threshold


static func _active_entry_ids(entries: Array) -> Dictionary:
	var active: Dictionary = {}
	for row_var: Variant in entries:
		if row_var is Dictionary:
			active[str((row_var as Dictionary).get("event_id", ""))] = true
	return active


func _mark_seen(event_id: String, day: int) -> void:
	if _seen_days.has(event_id):
		return
	_seen_days[event_id] = day
	_seen_order.append(event_id)
	if _seen_order.size() > MAX_SEEN:
		var protected: Dictionary = _active_entry_ids(_entries)
		var idx: int = 0
		while _seen_order.size() > MAX_SEEN and idx < _seen_order.size():
			var candidate: String = _seen_order[idx]
			if protected.has(candidate):
				idx += 1
				continue
			_seen_order.remove_at(idx)
			_seen_days.erase(candidate)


static func _sanitize_extra_params(raw_params: Variant) -> Dictionary:
	var out: Dictionary = {}
	if not (raw_params is Dictionary):
		return out
	for k_var: Variant in (raw_params as Dictionary):
		var k: String = str(k_var).strip_edges()
		if k.is_empty() or k in ["student", "building"]:
			continue
		var v: Variant = (raw_params as Dictionary)[k_var]
		if v is String or v is int or v is bool:
			out[k] = v
		elif v is float and is_finite(v):
			out[k] = int(v) if int(v) == v else v
	return out


static func _derived_params(stored: Dictionary) -> Dictionary:
	var params: Dictionary = {}
	var extra: Variant = stored.get("extra_params", {})
	if extra is Dictionary:
		for k_var: Variant in (extra as Dictionary):
			params[str(k_var)] = (extra as Dictionary)[k_var]

	var msg_key: String = str(stored.get("message_key", ""))
	if msg_key.begins_with("student.") or msg_key.begins_with("persona.reaction."):
		return params

	var who: String = str(stored.get("who", ""))
	var bldg: String = str(stored.get("building", ""))
	var student_name: String = C.name_of(who) if not who.is_empty() else ""
	var building_name: String = C.name_of(bldg) if not bldg.is_empty() else "设施"

	if msg_key.ends_with(".like.leisure"):
		params["building"] = building_name
	elif msg_key.ends_with(".neutral.leisure"):
		params["student"] = student_name
		params["building"] = building_name
	elif (
		msg_key.ends_with(".dislike.leisure")
		or msg_key.ends_with(".neutral.work")
		or msg_key.ends_with(".dislike.work")
		or msg_key.ends_with(".neutral.outing")
		or msg_key.ends_with(".dislike.outing")
		or msg_key.ends_with(".neutral.supper")
		or msg_key.ends_with(".dislike.supper")
	):
		params["student"] = student_name
	return params


static func _present(stored: Dictionary) -> Dictionary:
	return {
		"event_id": str(stored.get("event_id", "")),
		"day": int(stored.get("day", 0)),
		"who": str(stored.get("who", "")),
		"kind": str(stored.get("kind", "")),
		"reaction": str(stored.get("reaction", "neutral")),
		"message_key": str(stored.get("message_key", "")),
		"params": _derived_params(stored),
		"reason_key": str(stored.get("reason_key", "")),
		"action": str(stored.get("action", "")),
		"tag": str(stored.get("tag", "")),
	}


## Record a completed student feedback event.
## Returns {"recorded": bool, ...}. Duplicate event_ids and non-participated
## events are never written twice.
func record(event_id: String, who: String, day: int, feedback: Dictionary) -> Dictionary:
	var eid: String = event_id.strip_edges()
	var sid: String = who.strip_edges()
	if eid.is_empty() or sid.is_empty() or day < 1 or not (feedback is Dictionary):
		return {"recorded": false, "reason": "invalid_input"}

	if feedback.has("participated") and not bool(feedback.get("participated")):
		return {"recorded": false, "reason": "not_participated"}

	if _seen_days.has(eid):
		return {"recorded": false, "duplicate": true, "reason": "duplicate_event_id"}

	var reaction: String = str(feedback.get("reaction", "neutral")).strip_edges().to_lower()
	if reaction not in VALID_REACTIONS:
		return {"recorded": false, "reason": "invalid_reaction"}

	_mark_seen(eid, day)

	if reaction == "neutral" and not bool(feedback.get("record_neutral", false)):
		return {"recorded": false, "reason": "neutral_skipped"}

	if reaction == "like" and not bool(feedback.get("always_record", false)):
		if not should_post_positive(eid, positive_rate, salt):
			return {"recorded": false, "reason": "sampled_out"}

	var msg_key: String = str(feedback.get("message_key", "")).strip_edges()
	if msg_key.is_empty():
		msg_key = "persona.reaction.%s" % reaction
	var reason_key: String = str(feedback.get("reason_key", "")).strip_edges()
	if reason_key.is_empty():
		reason_key = "%s.default" % reaction
	var action: String = str(feedback.get("action", "")).strip_edges()
	var kind: String = str(feedback.get("kind", "")).strip_edges().to_lower()
	var tag: String = str(feedback.get("matched_tag", feedback.get("tag", ""))).strip_edges()
	var building: String = str(feedback.get("building", "")).strip_edges()
	if building.is_empty() and feedback.get("params", {}) is Dictionary:
		var raw_b: String = str((feedback.get("params", {}) as Dictionary).get("building", "")).strip_edges()
		if not raw_b.is_empty():
			building = raw_b

	var stored: Dictionary = {
		"event_id": eid,
		"day": day,
		"who": sid,
		"kind": kind,
		"reaction": reaction,
		"message_key": msg_key,
		"reason_key": reason_key,
		"action": action,
		"tag": tag,
		"building": building,
		"extra_params": _sanitize_extra_params(feedback.get("params", {})),
	}
	_entries.push_front(stored)
	while _entries.size() > KEEP:
		_entries.pop_back()

	return {
		"recorded": true,
		"entry": _present(stored),
	}


## Return recent message entries (newest first) for UI consumption.
## Each entry includes at least: day, who, reaction, message_key, params, reason_key, action.
func recent(limit: int = KEEP, who: String = "", reaction: String = "") -> Array:
	var cap: int = clampi(limit, 0, KEEP)
	if cap <= 0:
		return []
	var want_who: String = who.strip_edges()
	var want_reaction: String = reaction.strip_edges().to_lower()
	var out: Array = []
	for row_var: Variant in _entries:
		var row: Dictionary = row_var as Dictionary
		if not want_who.is_empty() and str(row.get("who", "")) != want_who:
			continue
		if not want_reaction.is_empty() and str(row.get("reaction", "")) != want_reaction:
			continue
		out.append(_present(row))
		if out.size() >= cap:
			break
	return out


func recent_for(who: String, limit: int = KEEP) -> Array:
	return recent(limit, who, "")


func save() -> Dictionary:
	var saved_entries: Array = []
	for row_var: Variant in _entries.slice(0, KEEP):
		var row: Dictionary = row_var as Dictionary
		var item: Dictionary = {
			"event_id": str(row.get("event_id", "")),
			"day": int(row.get("day", 1)),
			"who": str(row.get("who", "")),
			"kind": str(row.get("kind", "")),
			"reaction": str(row.get("reaction", "neutral")),
			"message_key": str(row.get("message_key", "")),
			"reason_key": str(row.get("reason_key", "")),
			"action": str(row.get("action", "")),
			"tag": str(row.get("tag", "")),
			"building": str(row.get("building", "")),
		}
		var extras: Dictionary = _sanitize_extra_params(row.get("extra_params", {}))
		if not extras.is_empty():
			item["extra_params"] = extras
		saved_entries.append(item)

	var saved_seen: Array = []
	for eid: String in _seen_order.slice(0, MAX_SEEN):
		saved_seen.append([eid, int(_seen_days.get(eid, 1))])

	return {
		"version": VERSION,
		"salt": salt,
		"entries": saved_entries,
		"seen": saved_seen,
	}


func restore(data: Dictionary) -> void:
	clear()
	if data.is_empty():
		return
	var raw_salt: Variant = data.get("salt", 0)
	if (raw_salt is int or raw_salt is float) and is_finite(float(raw_salt)):
		salt = int(raw_salt)
	else:
		salt = 0

	var raw_entries: Variant = data.get("entries", [])
	var seen_in_entries: Dictionary = {}
	if raw_entries is Array:
		for item_var: Variant in (raw_entries as Array).slice(0, KEEP):
			if not (item_var is Dictionary):
				continue
			var row: Dictionary = item_var as Dictionary
			var eid: String = str(row.get("event_id", "")).strip_edges()
			var who: String = str(row.get("who", "")).strip_edges()
			var reaction: String = str(row.get("reaction", "")).strip_edges().to_lower()
			var day_val: int = C.clean_int(row.get("day", 0))
			if eid.is_empty() or who.is_empty() or day_val < 1 or reaction not in VALID_REACTIONS:
				continue
			if seen_in_entries.has(eid):
				continue
			seen_in_entries[eid] = true
			var msg_key: String = str(row.get("message_key", "")).strip_edges()
			if msg_key.is_empty():
				msg_key = "persona.reaction.%s" % reaction
			var stored: Dictionary = {
				"event_id": eid,
				"day": day_val,
				"who": who,
				"kind": str(row.get("kind", "")).strip_edges().to_lower(),
				"reaction": reaction,
				"message_key": msg_key,
				"reason_key": str(row.get("reason_key", "")).strip_edges(),
				"action": str(row.get("action", "")).strip_edges(),
				"tag": str(row.get("tag", "")).strip_edges(),
				"building": str(row.get("building", "")).strip_edges(),
				"extra_params": _sanitize_extra_params(row.get("extra_params", {})),
			}
			_entries.append(stored)

	var raw_seen: Variant = data.get("seen", [])
	if raw_seen is Array:
		for pair_var: Variant in (raw_seen as Array).slice(0, MAX_SEEN):
			if not (pair_var is Array):
				continue
			var pair: Array = pair_var as Array
			if pair.size() < 2 or not (pair[0] is String):
				continue
			var eid: String = (pair[0] as String).strip_edges()
			var day_val: int = C.clean_int(pair[1])
			if eid.is_empty() or day_val < 1:
				continue
			_mark_seen(eid, day_val)

	# Ensure every restored entry is always present in the dedup table.
	for row_var: Variant in _entries:
		var row: Dictionary = row_var as Dictionary
		_mark_seen(str(row.get("event_id", "")), int(row.get("day", 1)))


## Strict SaveGuard-compatible structural validator.
## Empty {} is accepted for legacy V3/V4 migration.
static func valid(data: Variant) -> bool:
	if not (data is Dictionary):
		return false
	var d: Dictionary = data as Dictionary
	if d.is_empty():
		return true
	var ver: Variant = d.get("version", VERSION)
	if not _is_int_in(ver, 1, VERSION):
		return false
	if d.has("salt") and not _is_int_in(d.get("salt"), -2147483648, 2147483647):
		return false
	var raw_entries: Variant = d.get("entries", null)
	if not (raw_entries is Array):
		return false
	var entries_arr: Array = raw_entries as Array
	if entries_arr.size() > KEEP:
		return false
	var seen_ids: Dictionary = {}
	for item_var: Variant in entries_arr:
		if not (item_var is Dictionary):
			return false
		var row: Dictionary = item_var as Dictionary
		for req_str: String in ["event_id", "who", "reaction", "message_key", "reason_key", "action"]:
			if not row.has(req_str) or not (row[req_str] is String):
				return false
		var eid: String = (row["event_id"] as String).strip_edges()
		var who: String = (row["who"] as String).strip_edges()
		if eid.is_empty() or who.is_empty() or seen_ids.has(eid):
			return false
		seen_ids[eid] = true
		if not _is_int_in(row.get("day", 0), 1, 2147483647):
			return false
		if str(row["reaction"]) not in VALID_REACTIONS:
			return false
		if row.has("extra_params") and not (row["extra_params"] is Dictionary):
			return false
	var raw_seen: Variant = d.get("seen", [])
	if not (raw_seen is Array):
		return false
	var seen_arr: Array = raw_seen as Array
	if seen_arr.size() > MAX_SEEN:
		return false
	var dup_seen: Dictionary = {}
	for pair_var: Variant in seen_arr:
		if not (pair_var is Array) or (pair_var as Array).size() != 2:
			return false
		var pair: Array = pair_var as Array
		if not (pair[0] is String) or (pair[0] as String).strip_edges().is_empty():
			return false
		if dup_seen.has(pair[0]) or not _is_int_in(pair[1], 1, 2147483647):
			return false
		dup_seen[pair[0]] = true
	return true


static func _is_int_in(v: Variant, low: int, high: int) -> bool:
	if v is int:
		return v >= low and v <= high
	if v is float:
		return is_finite(v) and v >= float(low) and v <= float(high) and int(v) == v
	return false


static func _load_ui_catalog(path: String = UI_TEXT_PATH) -> Dictionary:
	if path == UI_TEXT_PATH and _ui_catalog_loaded:
		return _ui_catalog
	var out: Dictionary = {}
	if FileAccess.file_exists(path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			out = parsed as Dictionary
	if path == UI_TEXT_PATH:
		_ui_catalog_loaded = true
		_ui_catalog = out
	return out


static func reset_ui_catalog_cache() -> void:
	_ui_catalog_loaded = false
	_ui_catalog.clear()


## Resolve a W message_key against a provided catalog (or assets/data/city/ui_23.json
## if installed). Falls back to functional Chinese labels from persona.json when copy
## is missing so UI never renders raw keys or broken placeholders.
static func resolve_text(
	message_key: String,
	params: Dictionary = {},
	catalog: Dictionary = {},
	fallback_meta: Dictionary = {}
) -> String:
	var source: Dictionary = catalog if not catalog.is_empty() else _load_ui_catalog()
	var template: String = ""
	if source.has(message_key):
		var raw: Variant = source[message_key]
		if raw is String:
			template = raw as String
		elif raw is Dictionary:
			template = str((raw as Dictionary).get("text", ""))
	if not template.is_empty():
		var rendered: String = template
		for k_var: Variant in params:
			rendered = rendered.replace("{%s}" % str(k_var), str(params[k_var]))
		return rendered

	# Missing-copy fallback: compose concise functional Chinese label from persona.json.
	var cfg: Dictionary = Persona.config()
	var fb: Dictionary = cfg.get("fallback_labels", {}) as Dictionary if cfg.get("fallback_labels", {}) is Dictionary else {}
	var tags_cfg: Dictionary = cfg.get("tags", {}) as Dictionary if cfg.get("tags", {}) is Dictionary else {}
	var reactions_fb: Dictionary = fb.get("reactions", {}) as Dictionary if fb.get("reactions", {}) is Dictionary else {}
	var reasons_fb: Dictionary = fb.get("reasons", {}) as Dictionary if fb.get("reasons", {}) is Dictionary else {}
	var actions_fb: Dictionary = fb.get("actions", {}) as Dictionary if fb.get("actions", {}) is Dictionary else {}

	var reaction: String = str(fallback_meta.get("reaction", ""))
	var tag: String = str(fallback_meta.get("tag", ""))
	var reason_key: String = str(fallback_meta.get("reason_key", ""))
	var action: String = str(fallback_meta.get("action", ""))

	var parts: PackedStringArray = PackedStringArray()
	if not tag.is_empty() and tags_cfg.has(tag):
		var tag_label: String = str((tags_cfg[tag] as Dictionary).get("label", ""))
		if not tag_label.is_empty():
			parts.append(tag_label)
	var react_label: String = str(reactions_fb.get(reaction, ""))
	if not react_label.is_empty():
		parts.append(react_label)
	var reason_label: String = str(reasons_fb.get(reason_key, ""))
	if not reason_label.is_empty() and reason_label != react_label:
		parts.append(reason_label)
	var action_label: String = str(actions_fb.get(action, ""))
	if not action_label.is_empty():
		parts.append(action_label)
	if not parts.is_empty():
		return " · ".join(parts)
	return str(reactions_fb.get("neutral", "常规匹配"))


static func format_entry(entry: Dictionary, catalog: Dictionary = {}) -> String:
	var msg_key: String = str(entry.get("message_key", ""))
	var params: Dictionary = entry.get("params", {}) as Dictionary if entry.get("params", {}) is Dictionary else {}
	return resolve_text(msg_key, params, catalog, entry)
