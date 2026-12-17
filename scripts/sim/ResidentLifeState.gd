class_name ResidentLifeState
extends RefCounted

const Profile = preload("res://scripts/ChibiProfile.gd")

var agent_id := ""
var display_name := ""
var energy: float = 78.0:
	set(value): energy = clampf(value, 0.0, 100.0)
var hunger: float = 72.0:
	set(value): hunger = clampf(value, 0.0, 100.0)
var mood: float = 76.0:
	set(value): mood = clampf(value, 0.0, 100.0)
var stress: float = 24.0:
	set(value): stress = clampf(value, 0.0, 100.0)
var social: float = 70.0:
	set(value): social = clampf(value, 0.0, 100.0)
var today_events: Array[String] = []
var last_day_events_backup: Array[String] = []
var long_term_memories: Array[String] = []
var diary_entries: Array[Dictionary] = []

const NEEDS := ["energy","hunger","mood","stress","social"]

func init_from_profile(profile: Profile) -> void:
	agent_id = profile.character_id
	display_name = profile.display_name


func on_day_advanced() -> void:
	last_day_events_backup = today_events.duplicate()
	today_events.clear()


func record_event(clock_str: String, text: String) -> void:
	if text.strip_edges().is_empty():
		return
	today_events.append("%s %s" % [clock_str, text] if not clock_str.is_empty() else text)
	if today_events.size() > 16:
		today_events.pop_front()

func add_long_term_memory(text: String) -> void:
	var clean: String = text.strip_edges()
	if clean.is_empty() or long_term_memories.has(clean):
		return
	long_term_memories.append(clean)
	if long_term_memories.size() > 12:
		long_term_memories.pop_front()

func add_diary_entry(day_num: int, summary: String, mood_note: String) -> void:
	var entry: Dictionary = {"day": day_num, "summary": summary, "mood_note": mood_note}
	for index: int in diary_entries.size():
		if int(diary_entries[index]["day"]) == day_num:
			diary_entries[index] = entry
			return
	diary_entries.append(entry)
	diary_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["day"]) < int(b["day"]))
	if diary_entries.size() > 14:
		diary_entries.pop_front()

func to_dict() -> Dictionary:
	var data := {"agent_id":agent_id, "display_name":display_name,
		"today_events":today_events.duplicate(), "last_day_events_backup":last_day_events_backup.duplicate(),
		"long_term_memories":long_term_memories.duplicate(), "diary_entries":diary_entries.duplicate(true)}
	for field: String in NEEDS:
		data[field] = get(field)
	return data


func from_dict(data: Dictionary) -> void:
	agent_id = str(data.get("agent_id",agent_id))
	display_name = str(data.get("display_name",display_name))
	for field: String in NEEDS:
		var v: Variant = data.get(field)
		if (v is int or v is float) and is_finite(v):set(field,float(v))
	today_events = _string_array(data.get("today_events"), 16)
	last_day_events_backup = _string_array(data.get("last_day_events_backup"), 16)
	long_term_memories = _string_array(data.get("long_term_memories"), 12)
	diary_entries.clear()
	for entry: Dictionary in data.get("diary_entries",[]):
		add_diary_entry(int(entry.get("day", 1)), str(entry.get("summary", "")), str(entry.get("mood_note", "")))


static func _string_array(value: Variant, limit: int) -> Array[String]:
	var result: Array[String] = []
	if value is Array or value is PackedStringArray:
		for index: int in range(maxi(0, value.size() - limit), value.size()):
			if value[index] is String:
				result.append(value[index])
	return result
