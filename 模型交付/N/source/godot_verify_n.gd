extends SceneTree

const BASE := "/Users/mac/Documents/all project/模拟/模型交付/N/"

const SPECS := {
	"field_dry": Vector3(3.0, 0.25, 2.5),
	"field_wet": Vector3(3.0, 0.25, 2.5),
	"ui_loam": Vector3(1.0, 1.0, 1.0),
	"ui_cropland": Vector3(1.0, 1.0, 1.0),
}


func _init() -> void:
	var doc := GLTFDocument.new()
	var passed := 0
	var failed := 0

	for id: String in SPECS.keys():
		var fpath: String = BASE + id + ".glb"
		var limit: Vector3 = SPECS[id]
		if not FileAccess.file_exists(fpath):
			print("[FAIL] Missing: ", fpath)
			failed += 1
			continue

		var raw := FileAccess.get_file_as_bytes(fpath)
		var state := GLTFState.new()
		var err := doc.append_from_buffer(raw, "", state)
		if err != OK:
			print("[FAIL] GLTF load error ", err, " on ", id)
			failed += 1
			continue

		var root := doc.generate_scene(state)
		if root == null:
			print("[FAIL] Null scene on ", id)
			failed += 1
			continue

		var ok := true
		if root is Node3D and not root.transform.is_equal_approx(Transform3D.IDENTITY):
			print("[FAIL] Non-identity root transform on ", id)
			ok = false

		var low := Vector3.INF
		var high := -Vector3.INF
		var mats: Array[String] = []
		var tris := 0
		var missing_pigment := false

		var nodes: Array[Node] = root.find_children("*", "", true, false)
		nodes.append(root)
		for n in nodes:
			if n is MeshInstance3D and n.mesh != null:
				var xf: Transform3D = n.transform if n != root else Transform3D.IDENTITY
				for s in n.mesh.get_surface_count():
					var mat: Material = n.get_active_material(s)
					var mname: String = mat.resource_name if mat != null else ""
					if mname not in mats:
						mats.append(mname)
					var arrays: Array = n.mesh.surface_get_arrays(s)
					if arrays[Mesh.ARRAY_NORMAL] == null:
						ok = false
					if mname == "Pigment" and arrays[Mesh.ARRAY_COLOR] == null:
						missing_pigment = true
					var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
					var indices = arrays[Mesh.ARRAY_INDEX]
					tris += floori((indices.size() if indices != null else verts.size()) / 3.0)
					for v in verts:
						var p: Vector3 = xf * v
						low = low.min(p)
						high = high.max(p)
			elif n is ImporterMeshInstance3D and n.mesh != null:
				var imesh: ImporterMesh = n.mesh
				var xf: Transform3D = n.transform if n != root else Transform3D.IDENTITY
				for s in imesh.get_surface_count():
					var mat: Material = imesh.get_surface_material(s)
					var mname: String = mat.resource_name if mat != null else ""
					if mname not in mats:
						mats.append(mname)
					var arrays: Array = imesh.get_surface_arrays(s)
					if arrays[Mesh.ARRAY_NORMAL] == null:
						ok = false
					if mname == "Pigment" and arrays[Mesh.ARRAY_COLOR] == null:
						missing_pigment = true
					var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
					var indices = arrays[Mesh.ARRAY_INDEX]
					tris += floori((indices.size() if indices != null else verts.size()) / 3.0)
					for v in verts:
						var p: Vector3 = xf * v
						low = low.min(p)
						high = high.max(p)

		root.free()
		var size := high - low
		var fit := limit + Vector3(0.003, 0.003, 0.003)
		if missing_pigment or "Pigment" not in mats:
			print("[FAIL] ", id, ": Pigment/COLOR_0 missing")
			ok = false
		if absf(low.y) > 0.014 or low.y < -0.010:
			print("[FAIL] ", id, ": low.y invalid ", low.y)
			ok = false
		if size.x > fit.x or size.y > fit.y or size.z > fit.z:
			print("[FAIL] ", id, ": exceeds limit ", size, " vs ", limit)
			ok = false
		if maxf(absf(low.x), absf(high.x)) > fit.x * 0.5 + 0.01 or maxf(absf(low.z), absf(high.z)) > fit.z * 0.5 + 0.01:
			print("[FAIL] ", id, ": out of center footprint ", low, " .. ", high)
			ok = false

		if ok:
			passed += 1
			print("[PASS] N/", id, ".glb min=", low.snapped(Vector3.ONE * 0.001), " max=", high.snapped(Vector3.ONE * 0.001), " tris=", tris, " mats=", mats)
		else:
			failed += 1

	print("GODOT_N_SUMMARY passed=", passed, " failed=", failed, " total=", SPECS.size())
	quit(0 if failed == 0 else 1)
