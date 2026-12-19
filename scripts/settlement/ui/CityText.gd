extends RefCounted

## Lazy, offline copy for the city desk. Unreleased catalogs stay out of exports.
const PATH:="res://assets/data/city/ui_21.json"
static var _loaded:=false
static var _entries:Dictionary={}

static func _load_catalog() -> void:
	if _loaded:return
	_loaded=true
	for path in [PATH,"res://assets/data/city/ui_22.json"]:_merge(path)

static func _merge(path:String) -> void:
	if not FileAccess.file_exists(path):return
	var catalog:Variant=JSON.parse_string(FileAccess.get_file_as_string(path))
	if not catalog is Dictionary:return
	for key in catalog:
		var row:Variant=catalog[key]
		if not row is Dictionary or not row.get("text") is String or not row.get("params") is Array:continue
		if not row.text.is_empty():_entries[key]=row

static func get_text(key:String,args:Dictionary={},fallback:String="") -> String:
	_load_catalog()
	var row:Dictionary=_entries.get(key,{})
	if row.is_empty() or not args.has_all(row.params):return fallback
	return str(row.text).format(args)

static func available(key:String) -> bool:
	_load_catalog()
	return key in _entries
