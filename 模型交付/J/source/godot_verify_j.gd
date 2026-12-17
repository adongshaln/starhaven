extends SceneTree

const BASE := "/Users/mac/Documents/all project/模拟/模型交付/J/"

const FILES := [
	"ui_sunny.glb", "ui_cloudy.glb", "ui_rainy.glb", "ui_sakura.glb", "ui_wind.glb", "ui_snow.glb",
	"ui_can.glb", "ui_sickle.glb", "ui_soil.glb", "ui_plot.glb", "ui_basket.glb", "ui_altar.glb",
	"ui_students.glb", "ui_lessons.glb", "ui_journal.glb", "ui_music.glb", "ui_album.glb", "ui_boat.glb",
	"ui_emblem.glb", "ui_pin.glb",
]


func _init() -> void:
	var doc := GLTFDocument.new()
	var passed := 0
	var failed := 0

	for fname in FILES:
		var fpath: String = BASE + fname
		if not FileAccess.file_exists(fpath):
			print("[FAIL] Missing: ", fpath)
			failed += 1
			continue

		var state := GLTFState.new()
		var err := doc.append_from_file(fpath, state)
		if err != OK:
			print("[FAIL] GLTF load error ", err, " on ", fname)
			failed += 1
			continue

		var root := doc.generate_scene(state)
		if root == null:
			print("[FAIL] Null scene on ", fname)
			failed += 1
			continue

		var ok := true
		if root is Node3D and not root.transform.is_equal_approx(Transform3D.IDENTITY):
			print("[FAIL] Non-identity root transform on ", fname)
			ok = false

		var nodes: Array[Node] = root.find_children("*", "", true, false)
		nodes.append(root)
		var mesh_count := 0
		var mat_names: Array[String] = []

		for n in nodes:
			if n is MeshInstance3D and n.mesh != null:
				mesh_count += 1
				for s in n.mesh.get_surface_count():
					var mat: Material = n.get_active_material(s)
					if mat == null:
						ok = false
						continue
					var mname: String = mat.resource_name
					if mname not in mat_names:
						mat_names.append(mname)
					var arrays: Array = n.mesh.surface_get_arrays(s)
					if arrays[Mesh.ARRAY_NORMAL] == null:
						ok = false
					if mname == "Pigment" and arrays[Mesh.ARRAY_COLOR] == null:
						ok = false
			elif n is ImporterMeshInstance3D and n.mesh != null:
				mesh_count += 1
				var imesh: ImporterMesh = n.mesh
				for s in imesh.get_surface_count():
					var mat: Material = imesh.get_surface_material(s)
					if mat == null:
						ok = false
						continue
					var mname: String = mat.resource_name
					if mname not in mat_names:
						mat_names.append(mname)
					var arrays: Array = imesh.get_surface_arrays(s)
					if arrays[Mesh.ARRAY_NORMAL] == null:
						ok = false
					if mname == "Pigment" and arrays[Mesh.ARRAY_COLOR] == null:
						ok = false

		if mesh_count == 0 or "Pigment" not in mat_names:
			ok = false

		root.free()
		if ok:
			passed += 1
			print("[PASS] J/", fname, " mats=", mat_names)
		else:
			failed += 1
			print("[FAIL] J/", fname)

	print("GODOT_J_SUMMARY passed=", passed, " failed=", failed, " total=", FILES.size())
	quit(0 if failed == 0 else 1)
