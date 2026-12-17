class_name RelationshipGraph
extends RefCounted

const PLAYER_ID: String = "player"

var _edges: Dictionary = {}
var _cooldowns: Dictionary = {}
var _daily_quotas: Dictionary = {}


static func get_tier_id(affinity: float) -> String:
	if affinity >= 60.0:
		return "close"
	if affinity >= 20.0:
		return "friendly"
	if affinity >= -20.0:
		return "distant"
	if affinity >= -60.0:
		return "guarded"
	return "hostile"


static func get_tier_cn(affinity: float) -> String:
	match get_tier_id(affinity):
		"close": return "信赖挚友"
		"friendly": return "友好伙伴"
		"distant": return "疏离平淡"
		"guarded": return "戒备反感"
		_: return "极度抵触"


func has_relation(id_a: String, id_b: String) -> bool:
	return _valid_pair(id_a, id_b) and _edges.has(_pair_key(id_a, id_b))


func get_affinity(id_a: String, id_b: String) -> float:
	if not has_relation(id_a, id_b):
		return 0.0
	var edge: Dictionary = _edges[_pair_key(id_a, id_b)]
	return float(edge["affinity"])


func set_affinity(id_a: String, id_b: String, value: float, reason: String = "", day_num: int = 1) -> float:
	if not _valid_pair(id_a, id_b):
		return 0.0
	var key: String = _pair_key(id_a, id_b)
	var edge: Dictionary = _edges.get(key, {"id_a": id_a, "id_b": id_b, "reasons": []})
	var previous: float = float(edge.get("affinity", 0.0))
	var affinity: float = clampf(value, -100.0, 100.0) if is_finite(value) else previous
	edge["affinity"] = affinity
	edge["day"] = day_num
	if not reason.strip_edges().is_empty():
		var reasons: Array = edge["reasons"]
		reasons.append(reason)
		if reasons.size() > 6:
			reasons.pop_front()
	_edges[key] = edge
	return affinity


func adjust_affinity(id_a: String, id_b: String, delta: float, reason: String = "", day_num: int = 1) -> Dictionary:
	var old: float = get_affinity(id_a, id_b)
	var updated: float = set_affinity(id_a, id_b, old + delta, reason, day_num)
	return {
		"old": old, "new": updated, "delta": updated - old,
		"old_tier": get_tier_id(old), "new_tier": get_tier_id(updated),
	}


func get_recent_reasons(id_a: String, id_b: String) -> Array[String]:
	var reasons: Array[String] = []
	if has_relation(id_a, id_b):
		var edge: Dictionary = _edges[_pair_key(id_a, id_b)]
		reasons.assign(edge["reasons"])
	return reasons


func apply_overnight_decay(new_day: int) -> Array[Dictionary]:
	var changes: Array[Dictionary] = []
	for edge: Dictionary in _edges.values():
		var old: float = float(edge["affinity"])
		if old < -20.0:
			var id_a: String = edge["id_a"]
			var id_b: String = edge["id_b"]
			var reason: String = "隔夜回暖"
			var change: Dictionary = adjust_affinity(id_a, id_b, minf(3.0, -20.0 - old), reason, new_day)
			change.merge({"id_a": id_a, "id_b": id_b, "reason": reason})
			changes.append(change)
	for key: String in _daily_quotas.keys():
		var quota: Dictionary = _daily_quotas[key]
		if int(quota["day"]) < new_day:
			_daily_quotas.erase(key)
	return changes


func can_trigger_cooldown(key: String, cooldown_game_min: float, total_game_min: float) -> bool:
	return not _cooldowns.has(key) or total_game_min - float(_cooldowns[key]) >= cooldown_game_min


func mark_cooldown(key: String, total_game_min: float) -> void:
	if is_finite(total_game_min) and total_game_min >= float(_cooldowns.get(key, 0.0)):
		_cooldowns[key] = total_game_min


func consume_daily_positive_quota(id_a: String, id_b: String, category: String, requested_gain: float, daily_cap: float, day_num: int) -> float:
	if not _valid_pair(id_a, id_b) or not is_finite(requested_gain) or not is_finite(daily_cap):
		return 0.0
	var key: String = JSON.stringify([_pair_key(id_a, id_b), category, day_num])
	var quota: Dictionary = _daily_quotas.get(key, {"day": day_num, "used": 0.0})
	var used: float = float(quota["used"])
	var gain: float = clampf(requested_gain, 0.0, maxf(0.0, daily_cap - used))
	if gain > 0.0:
		quota["used"] = used + gain
		_daily_quotas[key] = quota
	return gain


func to_dict() -> Dictionary:
	return {"edges": _edges.duplicate(true), "cooldowns": _cooldowns.duplicate(true), "daily_quotas": _daily_quotas.duplicate(true)}


func from_dict(data: Dictionary) -> void:
	for name: String in ["edges", "cooldowns", "daily_quotas"]:
		var table: Variant = data.get(name, {})
		var copied: Dictionary = table.duplicate(true) if table is Dictionary else {}
		match name:
			"edges": _edges = copied
			"cooldowns": _cooldowns = copied
			"daily_quotas": _daily_quotas = copied
	# JSON represents all numbers as floats. Restore types and reject unusable rows.
	for key: String in _edges.keys():
		var raw: Variant = _edges[key]
		if not raw is Dictionary:
			_edges.erase(key)
			continue
		var edge: Dictionary = raw
		var id_a: String = str(edge.get("id_a", ""))
		var id_b: String = str(edge.get("id_b", ""))
		if not _valid_pair(id_a, id_b) or key != _pair_key(id_a, id_b):
			_edges.erase(key)
			continue
		edge["day"] = int(edge.get("day", 1))
		edge["affinity"] = clampf(float(edge.get("affinity", 0.0)), -100.0, 100.0)
		var reasons: Variant = edge.get("reasons", [])
		edge["reasons"] = reasons.slice(maxi(0, reasons.size() - 6)) if reasons is Array else []
	for key: String in _daily_quotas.keys():
		var quota: Variant = _daily_quotas[key]
		if quota is Dictionary and quota.has("used"):
			quota["day"] = int(quota.get("day", 1))
		else:
			_daily_quotas.erase(key)


static func _valid_pair(id_a: String, id_b: String) -> bool:
	return id_a != id_b and not id_a.is_empty() and not id_b.is_empty()


static func _pair_key(id_a: String, id_b: String) -> String:
	return JSON.stringify([id_a, id_b] if id_a < id_b else [id_b, id_a])
