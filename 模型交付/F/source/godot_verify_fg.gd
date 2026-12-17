extends SceneTree

const BASE := "/Users/mac/Documents/all project/模拟/模型交付/"

const FILES := [
	["F", "club_junction.glb"],
	["F", "evening_easel.glb"],
	["F", "evening_chime.glb"],
	["F", "class_keepsake.glb"],
	["G", "lesson_farm.glb"],
	["G", "lesson_water.glb"],
	["G", "lesson_motor.glb"],
	["G", "lesson_ore.glb"],
	["G", "lesson_build.glb"],
	["G", "lesson_food.glb"],
	["G", "lesson_sail.glb"],
	["G", "lesson_trade.glb"],
]


func _init() -> void:
	var doc := GLTFDocument.new()
	var passed := 0
	var failed := 0

	for entry in FILES:
		var folder: String = entry[0]
		var fname: String = entry[1]
		var fpath: String = BASE + folder + "/" + fname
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
			print("[FAIL] Non-identity root transform on ", fname, " -> ", root.transform)
			ok = false

		var nodes: Array[Node] = root.find_children("*", "", true, false)
		nodes.append(root)
		var mesh_count := 0
		var mat_names: Array[String] = []

		for n in nodes:
			if n is MeshInstance3D and n.mesh != null:
				mesh_count += 1
				for surface in n.mesh.get_surface_count():
					var mat: Material = n.get_active_material(surface)
					if mat == null:
						print("[FAIL] Null material on ", fname, " surface ", surface)
						ok = false
						continue
					var mname: String = mat.resource_name
					if mname not in mat_names:
						mat_names.append(mname)
					var arrays: Array = n.mesh.surface_get_arrays(surface)
					if arrays[Mesh.ARRAY_NORMAL] == null:
						print("[FAIL] Missing normals on ", fname, " surface ", surface)
						ok = false
					if mname == "Pigment" and arrays[Mesh.ARRAY_COLOR] == null:
						print("[FAIL] Missing COLOR_0 on Pigment surface in ", fname)
						ok = false
			elif n is ImporterMeshInstance3D and n.mesh != null:
				mesh_count += 1
				var imesh: ImporterMesh = n.mesh
				for surface in imesh.get_surface_count():
					var mat: Material = imesh.get_surface_material(surface)
					if mat == null:
						print("[FAIL] Null material on ", fname, " surface ", surface)
						ok = false
						continue
					var mname: String = mat.resource_name
					if mname not in mat_names:
						mat_names.append(mname)
					var arrays: Array = imesh.get_surface_arrays(surface)
					if arrays[Mesh.ARRAY_NORMAL] == null:
						print("[FAIL] Missing normals on ", fname, " surface ", surface)
						ok = false
					if mname == "Pigment" and arrays[Mesh.ARRAY_COLOR] == null:
						print("[FAIL] Missing COLOR_0 on Pigment surface in ", fname)
						ok = false

		if mesh_count == 0:
			print("[FAIL] No mesh node in ", fname)
			ok = false

		root.free()
		if ok:
			passed += 1
			print("[PASS] ", folder, "/", fname, " mats=", mat_names)
		else:
			failed += 1

	print("GODOT_FG_SUMMARY passed=", passed, " failed=", failed, " total=", FILES.size())
	quit(0 if failed == 0 else 1)
