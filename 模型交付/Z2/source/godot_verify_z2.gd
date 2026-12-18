extends SceneTree

## Independent Godot 4.7.2 verification script for Group Z2 (M2).
## Mirrors tools/settlement/check_delivery.gd checks without modifying repo scripts,
## and additionally checks the optional SteamSocket Empty node on bathhouse.glb.
## Usage:
##   godot --headless --path . --script "模型交付/Z2/source/godot_verify_z2.gd"

const Z2_DIR := "res://模型交付/Z2/"
const ENVELOPES := {
	"infirmary": Vector3(3.84, 4.00, 3.84),
	"bathhouse": Vector3(4.84, 4.55, 3.84),
}
const LOT_METERS := {
	"infirmary": Vector2(4.00, 4.00),
	"bathhouse": Vector2(5.00, 4.00),
}
const EXPECTED_SOCKETS := {
	"bathhouse": {"name": "SteamSocket", "pos": Vector3(2.060, 4.440, -0.820)},
}

var failed := 0
var passed := 0

func _initialize() -> void:
	run.call_deferred()

func problem(id: String, why: String) -> void:
	failed += 1
	printerr("FAIL ", id, " · ", why)

static func manifest(raw: PackedByteArray) -> Dictionary:
	if raw.size() < 24 or raw.decode_u32(0) != 0x46546c67 or raw.decode_u32(4) != 2:
		return {}
	if raw.decode_u32(8) != raw.size() or raw.decode_u32(16) != 0x4e4f534a:
		return {}
	var n: int = raw.decode_u32(12)
	if n < 2 or n + 20 > raw.size():
		return {}
	var doc = JSON.parse_string(raw.slice(20, 20 + n).get_string_from_utf8())
	if not doc is Dictionary or not doc.get("meshes") is Array:
		return {}
	for section in ["buffers", "images"]:
		if not doc.get(section, []) is Array:
			return {}
		for resource in doc.get(section, []):
			if not resource is Dictionary:
				return {}
			if resource.has("uri") and not str(resource.uri).begins_with("data:"):
				return {}
	return doc

func check_one(id: String, limit: Vector3) -> void:
	var path := Z2_DIR + id + ".glb"
	if not FileAccess.file_exists(path):
		problem(id, "文件不存在: " + path)
		return
	var buffer := FileAccess.get_file_as_bytes(path)
	var doc := manifest(buffer)
	if doc.is_empty():
		problem(id, "需要完整的自包含 GLB 2.0")
		return
	if doc.get("animations", []) or doc.get("cameras", []) or "KHR_lights_punctual" in doc.get("extensionsUsed", []):
		problem(id, "包含内嵌相机、动画或场景灯")
		return

	var source := GLTFDocument.new()
	var state := GLTFState.new()
	if source.append_from_buffer(buffer, "", state) != OK:
		problem(id, "Godot 无法读取 GLB 数据")
		return
	var scene := source.generate_scene(state) as Node3D
	if not scene:
		problem(id, "未生成三维场景")
		return
	root.add_child(scene)

	if not scene.transform.is_equal_approx(Transform3D.IDENTITY):
		problem(id, "根节点变换非单位矩阵: " + str(scene.transform))

	# Verify optional empty socket node (SteamSocket on bathhouse)
	if id in EXPECTED_SOCKETS:
		var spec: Dictionary = EXPECTED_SOCKETS[id]
		var sname: String = spec["name"]
		var expected_pos: Vector3 = spec["pos"]
		var sock := scene.find_child(sname, true, false) as Node3D
		if sock == null:
			problem(id, "缺少空节点 " + sname)
		else:
			if sock is MeshInstance3D or sock is Light3D or sock is Camera3D or sock.get_child_count() > 0:
				problem(id, sname + " 必须为纯空 Node3D 节点")
			var gpos: Vector3 = sock.global_position
			var dist := gpos.distance_to(expected_pos)
			print("SOCKET %s.%s  pos=%s  expected=%s  err=%.5f" % [
				id, sname, gpos.snapped(Vector3.ONE * 0.001), expected_pos, dist
			])
			if dist > 0.002:
				problem(id, sname + " 坐标偏差过大: " + str(gpos))

	var meshes := scene.find_children("*", "MeshInstance3D", true, false)
	if scene is MeshInstance3D:
		meshes.append(scene)
	var low := Vector3.INF
	var high := -Vector3.INF
	var mats := {}
	var triangles := 0
	var missing_pigment := false
	var missing_normals := false
	for part: MeshInstance3D in meshes:
		var mesh := part.mesh
		if mesh == null:
			continue
		var xform := part.global_transform
		for i in mesh.get_surface_count():
			var mat := part.get_active_material(i)
			var label := mat.resource_name if mat != null else ""
			mats[label] = true
			var data := mesh.surface_get_arrays(i)
			if label == "Pigment" and data[Mesh.ARRAY_COLOR] == null:
				missing_pigment = true
			if data[Mesh.ARRAY_NORMAL] == null:
				missing_normals = true
			var verts: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
			var indices = data[Mesh.ARRAY_INDEX]
			triangles += floori((indices.size() if indices != null else verts.size()) / 3.0)
			for v in verts:
				var p: Vector3 = xform * v
				low = low.min(p)
				high = high.max(p)
	scene.free()

	if missing_pigment:
		problem(id, "Pigment 表面缺少 COLOR_0")
		return
	if missing_normals:
		problem(id, "表面缺少法线")
		return
	if triangles < 1 or not low.is_finite() or not high.is_finite():
		problem(id, "空网格或坐标无效")
		return

	var size := high - low
	var delta := Vector3(0.003, 0.003, 0.003)
	var fit: Vector3 = limit + delta
	print("CHECK %s  min %s  max %s  size %s  tris %d  mats [%s]" % [
		id,
		low.snapped(Vector3.ONE * 0.001),
		high.snapped(Vector3.ONE * 0.001),
		size.snapped(Vector3.ONE * 0.001),
		triangles,
		", ".join(mats.keys()),
	])

	var lot: Vector2 = LOT_METERS[id]
	var rot_ok := true
	for turn in range(4):
		var hx: float = (lot.y if turn % 2 == 1 else lot.x) * 0.5
		var hz: float = (lot.x if turn % 2 == 1 else lot.y) * 0.5
		var rx: float = maxf(absf(low.z), absf(high.z)) if turn % 2 == 1 else maxf(absf(low.x), absf(high.x))
		var rz: float = maxf(absf(low.x), absf(high.x)) if turn % 2 == 1 else maxf(absf(low.z), absf(high.z))
		if rx > hx or rz > hz:
			rot_ok = false
			problem(id, "四向旋转 turn=%d 超出地界" % turn)

	if absf(low.y) > 0.014:
		problem(id, "底面高度不合格 minY=" + str(low.y))
	elif size.x > fit.x or size.y > fit.y or size.z > fit.z:
		problem(id, "超过约定尺寸 " + str(limit))
	elif maxf(absf(low.x), absf(high.x)) > fit.x * 0.5 + 0.01 or maxf(absf(low.z), absf(high.z)) > fit.z * 0.5 + 0.01:
		problem(id, "超出中心坐标允许占地")
	elif rot_ok:
		if triangles > 8000 or triangles < 1000:
			print("NOTE ", id, " · 三角面数超出建议区间 [1000, 8000]: ", triangles)
		passed += 1

func run() -> void:
	for id: String in ENVELOPES:
		check_one(id, ENVELOPES[id])
	print("Z2_GODOT_VERIFY passed=%d failed=%d total=%d" % [passed, failed, ENVELOPES.size()])
	quit(1 if failed else 0)
