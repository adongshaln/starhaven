extends SceneTree

const BASE := "/Users/mac/Documents/all project/模拟/模型交付/O/"
const GATE_LIMIT := Vector3(0.98, 0.72, 0.14)
const MODELS := ["field_gate", "field_hurdle"]


func _approx(a: float, b: float, eps: float = 0.0001) -> bool:
	return absf(a - b) <= eps


func _init() -> void:
	var doc := GLTFDocument.new()
	var failed := 0
	var passed := 0

	# 1. Verify both GLBs via GLTFDocument
	for id: String in MODELS:
		var fpath: String = BASE + id + ".glb"
		if not FileAccess.file_exists(fpath):
			print("[FAIL] Missing ", fpath)
			failed += 1
			continue

		var raw := FileAccess.get_file_as_bytes(fpath)
		var state := GLTFState.new()
		if doc.append_from_buffer(raw, "", state) != OK:
			print("[FAIL] GLTF load failed on ", id)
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
		var fit := GATE_LIMIT + Vector3(0.003, 0.003, 0.003)
		if missing_pigment or "Pigment" not in mats:
			print("[FAIL] ", id, ": Pigment/COLOR_0 missing")
			ok = false
		if tris <= 0 or tris > 900:
			print("[FAIL] ", id, ": tris=", tris, " exceeds 900")
			ok = false
		if absf(low.y) > 0.014 or low.y < -0.010:
			print("[FAIL] ", id, ": low.y invalid ", low.y)
			ok = false
		if size.x > fit.x or size.y > fit.y or size.z > fit.z:
			print("[FAIL] ", id, ": exceeds limit ", size)
			ok = false
		if low.x < -0.493 or high.x > 0.493 or low.z < -0.073 or high.z > 0.073:
			print("[FAIL] ", id, ": out of X/Z bounds ", low, " .. ", high)
			ok = false

		if ok:
			passed += 1
			print("[PASS] O/", id, ".glb min=", low.snapped(Vector3.ONE * 0.001), " max=", high.snapped(Vector3.ONE * 0.001), " tris=", tris, "/900 mats=", mats)
		else:
			failed += 1

	# 2. Verify GateMotion.gd behavior via isolated GDScript load
	var GM = ResourceLoader.load(BASE + "GateMotion.gd")
	if GM == null:
		print("[FAIL] Failed to load GateMotion.gd")
		failed += 1
	else:
		var gm_ok := true
		var v: float = GM.approach(0.0, true, 0.15)
		if not _approx(v, 0.5):
			print("[FAIL] open half step expected 0.5 got ", v)
			gm_ok = false
		v = GM.approach(v, true, 0.15)
		if not _approx(v, 1.0):
			print("[FAIL] open full 0.3s expected 1.0 got ", v)
			gm_ok = false
		# Closing 0.5s
		v = GM.approach(1.0, false, 0.25)
		if not _approx(v, 0.5):
			print("[FAIL] close half step expected 0.5 got ", v)
			gm_ok = false
		v = GM.approach(v, false, 0.25)
		if not _approx(v, 0.0):
			print("[FAIL] close full 0.5s expected 0.0 got ", v)
			gm_ok = false
		# Mid-motion reversal
		v = GM.approach(0.6, false, 0.10)  # 0.6 - 0.1/0.5 = 0.4
		if not _approx(v, 0.4):
			print("[FAIL] reverse close expected 0.4 got ", v)
			gm_ok = false
		v = GM.approach(v, true, 0.06)     # 0.4 + 0.06/0.3 = 0.6
		if not _approx(v, 0.6):
			print("[FAIL] reverse open expected 0.6 got ", v)
			gm_ok = false
		# Negative & zero delta do not change
		var v_neg: float = GM.approach(0.42, true, -0.25)
		var v_zero: float = GM.approach(0.42, false, 0.0)
		if not _approx(v_neg, 0.42) or not _approx(v_zero, 0.42):
			print("[FAIL] negative/zero delta moved value: ", v_neg, " ", v_zero)
			gm_ok = false
		# Immediate mode overrides delta & jumps to target
		var imm_open: float = GM.approach(0.2, true, -1.0, true)
		var imm_close: float = GM.approach(0.8, false, 0.0, true)
		if not _approx(imm_open, 1.0) or not _approx(imm_close, 0.0):
			print("[FAIL] immediate mode failed: ", imm_open, " ", imm_close)
			gm_ok = false
		# Out of range clamps
		var clamp_lo: float = GM.approach(-0.5, false, 0.1)
		var clamp_hi: float = GM.approach(1.5, true, 0.1)
		if not _approx(clamp_lo, 0.0) or not _approx(clamp_hi, 1.0):
			print("[FAIL] clamp failed: ", clamp_lo, " ", clamp_hi)
			gm_ok = false

		if gm_ok:
			passed += 1
			print("[PASS] O/GateMotion.gd open=0.30s close=0.50s reverse/neg-delta/immediate/clamp all verified")
		else:
			failed += 1

	print("GODOT_O_SUMMARY passed=", passed, " failed=", failed, " total=3")
	quit(0 if failed == 0 else 1)
