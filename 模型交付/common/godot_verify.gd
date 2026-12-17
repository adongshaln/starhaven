extends SceneTree

const DELIV := "/Users/mac/Documents/all project/模拟/模型交付/"

const FILES := [
	["A", "soil.glb"], ["A", "watered.glb"], ["A", "meadow.glb"], ["A", "sprout.glb"],
	["A", "wheat.glb"], ["A", "sample_wheat.glb"], ["A", "carrot.glb"], ["A", "sample_carrot.glb"],
	["A", "tomato.glb"], ["A", "sample_tomato.glb"], ["A", "pumpkin.glb"], ["A", "sample_pumpkin.glb"],
	["A", "sample_sprout.glb"], ["A", "watering_can.glb"],
	["A/optional", "wheat_young.glb"], ["A/optional", "carrot_young.glb"],
	["A/optional", "tomato_young.glb"], ["A/optional", "pumpkin_young.glb"],
	["B", "altar.glb"], ["B", "heartstone.glb"], ["B", "corona.glb"],
	["C", "spring.glb"], ["C", "well.glb"], ["C", "nursery.glb"], ["C", "glasshouse.glb"],
	["C", "hay.glb"], ["C", "mill.glb"], ["C", "blades.glb"], ["C", "lumber.glb"], ["C", "barn.glb"],
	["D", "fire.glb"], ["D", "kitchen.glb"], ["D", "camp.glb"], ["D", "hall.glb"],
	["E", "valley.glb"],
]


func _init() -> void:
	var doc := GLTFDocument.new()
	var failed := 0
	var passed := 0

	for entry in FILES:
		var folder: String = entry[0]
		var fname: String = entry[1]
		var fpath: String = DELIV + folder + "/" + fname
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

		var meshes: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
		if root is MeshInstance3D:
			meshes.append(root)
		if meshes.is_empty():
			print("[FAIL] No MeshInstance3D in ", fname)
			ok = false

		var mat_names: Array[String] = []
		for part: MeshInstance3D in meshes:
			for surface in part.mesh.get_surface_count():
				var mat := part.get_active_material(surface)
				if mat == null:
					print("[FAIL] Null material on ", fname, " surface ", surface)
					ok = false
					continue
				var mname: String = mat.resource_name
				if mname not in mat_names:
					mat_names.append(mname)
				var arrays := part.mesh.surface_get_arrays(surface)
				if arrays[Mesh.ARRAY_NORMAL] == null:
					print("[FAIL] Missing normals on ", fname, " surface ", surface)
					ok = false
				if mname == "Pigment" and arrays[Mesh.ARRAY_COLOR] == null:
					print("[FAIL] Missing COLOR_0 on Pigment surface in ", fname)
					ok = false

		if fname == "heartstone.glb" and (mat_names.size() != 1 or mat_names[0] != "Pigment"):
			print("[FAIL] heartstone.glb must have ONLY Pigment material, got ", mat_names)
			ok = false

		root.free()
		if ok:
			passed += 1
			print("[PASS] ", folder, "/", fname, " mats=", mat_names)
		else:
			failed += 1

	print("GODOT_VERIFY_SUMMARY passed=", passed, " failed=", failed, " total=", FILES.size())
	quit(0 if failed == 0 else 1)
