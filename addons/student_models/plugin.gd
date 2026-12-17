@tool
extends EditorPlugin

# This library is intentionally ignored by the editor's glTF importer.
# Include only the named, self-contained models, preserving resource paths.
class RosterExport extends EditorExportPlugin:
	const CATALOG := "res://assets/data/gacha_students.json"
	const FOLDER := "res://assets/library/characters_all/"

	func _get_name() -> String:
		return "StarhavenStudentModels"

	func _export_begin(_features: PackedStringArray, _debug: bool, _path: String, _flags: int) -> void:
		var doc = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
		if not (doc is Dictionary and doc.get("students") is Array):
			push_error("Invalid student catalog")
			return
		var included := {}
		for entry: Dictionary in doc.students:
			var file := str(entry.get("glb_path", ""))
			if not file.begins_with(FOLDER) or file in included:
				continue
			if file.get_base_dir() + "/" != FOLDER or not file.ends_with(".glb") or file != file.simplify_path():
				push_error("Unexpected student model path: " + file)
				continue
			var bytes := FileAccess.get_file_as_bytes(file)
			if bytes.size() < 20 or bytes.decode_u32(0) != 0x46546c67 or bytes.decode_u32(8) != bytes.size():
				push_error("Missing or invalid student model: " + file)
				continue
			add_file(file, bytes, false)
			included[file] = true
		print("Starhaven export: ",included.size()," on-demand student models")

var models: RosterExport

func _enter_tree() -> void:
	models = RosterExport.new()
	add_export_plugin(models)

func _exit_tree() -> void:
	remove_export_plugin(models)
	models = null
