class_name StudentRegistry
extends RefCounted

## Offline registry of all 281 Cafe-ready Blue Archive students (14 core + 267 gacha)
## backed by assets/data/gacha_students.json (SchaleDB CN + kotonbu/BlueArchiveModels).
## Stores only plain Dictionary/Array data so headless tests remain 100% leak-free.

const DATA_PATH: String = "res://assets/data/gacha_students.json"
const Profile = preload("res://scripts/ChibiProfile.gd")
const Catalog = preload("res://scripts/CharacterCatalog.gd")

static var _loaded: bool = false
static var _by_id: Dictionary = {}
static var _ordered_ids: PackedStringArray = PackedStringArray()
static var _banners: Array = []


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_by_id.clear()
	_ordered_ids = PackedStringArray()
	_banners.clear()
	if not FileAccess.file_exists(DATA_PATH):
		return
	var raw_text: String = FileAccess.get_file_as_string(DATA_PATH)
	var parsed: Variant = JSON.parse_string(raw_text)
	if not (parsed is Dictionary):
		return
	var root_dict: Dictionary = parsed as Dictionary
	var banners_var: Variant = root_dict.get("banners", [])
	if banners_var is Array:
		_banners = (banners_var as Array).duplicate(true)
	var list_var: Variant = root_dict.get("students", [])
	if list_var is Array:
		for item: Variant in list_var:
			if not (item is Dictionary):
				continue
			var entry: Dictionary = item as Dictionary
			var sid: String = str(entry.get("id", "")).strip_edges()
			if sid.is_empty():
				continue
			_by_id[sid] = entry
			_ordered_ids.append(sid)


static func count() -> int:
	_ensure_loaded()
	return _ordered_ids.size()


static func has_student(id: String) -> bool:
	_ensure_loaded()
	return _by_id.has(id)


static func get_entry(id: String) -> Dictionary:
	_ensure_loaded()
	var entry_var: Variant = _by_id.get(id, {})
	if entry_var is Dictionary:
		return (entry_var as Dictionary).duplicate(true)
	return {}


static func get_all_ids() -> PackedStringArray:
	_ensure_loaded()
	return _ordered_ids.duplicate()


static func get_banners() -> Array:
	_ensure_loaded()
	return _banners.duplicate(true)


static func get_banner(banner_id: String) -> Dictionary:
	_ensure_loaded()
	for item: Variant in _banners:
		if item is Dictionary and str((item as Dictionary).get("id", "")) == banner_id:
			return (item as Dictionary).duplicate(true)
	if not _banners.is_empty() and _banners[0] is Dictionary:
		return (_banners[0] as Dictionary).duplicate(true)
	return {}


static func display_name(id: String) -> String:
	_ensure_loaded()
	var entry_var: Variant = _by_id.get(id, null)
	if entry_var is Dictionary:
		return str((entry_var as Dictionary).get("name", id))
	return id


static func get_row(id: String) -> Array:
	_ensure_loaded()
	var entry_var: Variant = _by_id.get(id, null)
	if entry_var is Dictionary:
		var e: Dictionary = entry_var as Dictionary
		return [
			str(e.get("name", id)),
			str(e.get("skill", "农艺")),
			str(e.get("dream", "在星穗镇度过充实的每一天")),
		]
	return [id, "农艺", "在星穗镇度过充实的每一天"]


static func build_profile(id: String) -> Profile:
	_ensure_loaded()
	if Catalog.CHARACTER_IDS.has(id):
		return Catalog.create_profile(id)
	var entry: Dictionary = get_entry(id)
	if entry.is_empty():
		return Catalog.create_profile("arisu_maid")
	var name_cn: String = str(entry.get("name", id))
	var full_cn: String = str(entry.get("full_name", name_cn))
	var school_cn: String = str(entry.get("school", "基沃托斯"))
	var club_cn: String = str(entry.get("club", ""))
	var school_tag: String = "%s·%s" % [school_cn, club_cn] if not club_cn.is_empty() else school_cn
	var quote: String = str(entry.get("quote", "老师，请多指教！"))
	var intro: String = str(entry.get("intro", ""))
	var cfg: Dictionary = {
		"character_id": id,
		"display_name": name_cn,
		"glb_path": str(entry.get("glb_path", "res://assets/library/characters/arisu_maid.glb")),
		"target_body_height": clampf(float(entry.get("height_m", 1.24)) * 0.80, 0.92, 1.12),
		"move_speed": 2.0,
		"has_halo": true,
		"accent_color": str(entry.get("accent", "#6B86C4")),
		"greeting_bubble": quote,
		"school_or_club": school_tag,
		"initial_player_affinity": 35.0,
		"core_persona_trait": "%s（%s）。%s" % [full_cn, school_tag, intro],
		"daily_intention_pool": [
			str(entry.get("dream", "在星穗镇帮忙")),
			"去河湾田边看看作物长势",
			"在街角散步认识新伙伴",
		],
	}
	var p: Profile = Profile.create_custom(cfg)
	p.home_space_id = "room_ako"
	p.school_or_club = school_tag
	p.accent_color = Color(str(entry.get("accent", "#6B86C4")))
	p.greeting_bubble = quote
	return p
