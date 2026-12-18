extends SceneTree

## Independent Godot 4.7.2 verification script for Group Z3 (M3).
## Mirrors tools/settlement/check_delivery.gd checks plus Z3-specific rules
## (clock pivots, boulevard tile 0.500m +/-0.002m tolerance, strict tri budgets,
## and anchors.json schema/bounds validation) without modifying repo scripts.
##
## Usage:
##   godot --headless --path . --script "模型交付/Z3/source/godot_verify_z3.gd"

const Z3_DIR := "res://模型交付/Z3/"
const ENVELOPES := {
	"plaza_fountain": Vector3(4.34, 5.60, 4.34),
	"boulevard_tile": Vector3(0.502, 0.075, 0.502),
	"boulevard_verge": Vector3(0.46, 1.50, 0.46),
	"upgrade_window": Vector3(0.90, 0.46, 0.28),
	"upgrade_lamp": Vector3(0.36, 0.58, 0.32),
}
const MAX_TRIS := {
	"plaza_fountain": 8000,
	"boulevard_tile": 120,
	"boulevard_verge": 700,
	"upgrade_window": 700,
	"upgrade_lamp": 700,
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
	var path := Z3_DIR + id + ".glb"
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

	# Verify named clock pivot nodes on plaza_fountain
	if id == "plaza_fountain":
		for pname in ["ClockPivot_Front", "ClockPivot_Right", "ClockPivot_Back", "ClockPivot_Left"]:
			var piv := scene.find_child(pname, true, false) as Node3D
			if piv == null:
				problem(id, "缺少命名钟针轴节点: " + pname)
			else:
				var fwd: Vector3 = piv.global_transform.basis.z.normalized()
				print("  PIVOT %s  pos=%s  +Z_outward=%s" % [
					pname,
					piv.position.snapped(Vector3.ONE * 0.001),
					fwd.snapped(Vector3.ONE * 0.001),
				])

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

	var ok := true
	if absf(low.y) > 0.014:
		problem(id, "底面高度不合格 minY=" + str(low.y))
		ok = false
	if size.x > fit.x or size.y > fit.y or size.z > fit.z:
		problem(id, "超过约定尺寸 " + str(limit))
		ok = false
	if maxf(absf(low.x), absf(high.x)) > fit.x * 0.5 + 0.01 or maxf(absf(low.z), absf(high.z)) > fit.z * 0.5 + 0.01:
		problem(id, "超出中心坐标允许占地 (check_delivery line 117)")
		ok = false
	if id == "boulevard_tile":
		if absf(size.x - 0.500) > 0.002 or absf(size.z - 0.500) > 0.002 or high.y > 0.075:
			problem(id, "路面块不符合 0.500 +/-0.002 m / Y<=0.075 m 基准")
			ok = false
	if id == "upgrade_lamp" and not mats.has("Lantern"):
		problem(id, "缺少 Lantern 发光材质")
		ok = false
	if id == "plaza_fountain":
		for req_mat in ["Pigment", "StarBrass", "Lantern", "WellWater", "TownGlass"]:
			if not mats.has(req_mat):
				problem(id, "缺少必备材质 " + req_mat)
				ok = false
	if triangles > MAX_TRIS[id]:
		problem(id, "三角面数 %d 超出预算 %d" % [triangles, MAX_TRIS[id]])
		ok = false
	if ok:
		passed += 1

func check_anchors() -> void:
	var path := Z3_DIR + "anchors.json"
	if not FileAccess.file_exists(path):
		problem("anchors.json", "文件不存在")
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		problem("anchors.json", "JSON 根对象解析失败")
		return
	var meta = parsed.get("_meta", {})
	if not meta is Dictionary or str(meta.get("coordinate_space", "")) == "":
		problem("anchors.json", "缺少 _meta.coordinate_space 坐标空间声明")
		return
	var required_keys := ["cottage", "apartments", "commons_park", "bookshop", "cafe", "bakery"]
	var total_entries := 0
	for k in required_keys:
		var arr = parsed.get(k)
		if not arr is Array or arr.is_empty():
			problem("anchors.json", "缺少建筑键或锚点为空: " + k)
			continue
		var has_l2 := false
		var has_l3 := false
		for item in arr:
			if not item is Dictionary:
				problem("anchors.json", "%s 锚点项非对象" % k)
				continue
			var lvl := int(item.get("level", 0))
			var part := str(item.get("part", ""))
			var pos = item.get("position", [])
			if lvl == 2 and part == "upgrade_window":
				has_l2 = true
			if lvl == 3 and part == "upgrade_lamp":
				has_l3 = true
			if not pos is Array or pos.size() != 3:
				problem("anchors.json", "%s position 字段格式错误" % k)
			if not item.has("rotation_y_deg") or not item.has("scale"):
				problem("anchors.json", "%s 缺少 rotation_y_deg 或 scale" % k)
			total_entries += 1
		if not has_l2 or not has_l3:
			problem("anchors.json", "%s 缺少二级花箱或三级檐灯锚点" % k)
	print("CHECK anchors.json  buildings=%d  anchors=%d  space=%s" % [
		required_keys.size(), total_entries, str(meta.get("coordinate_space", ""))
	])
	if failed == 0:
		passed += 1

func run() -> void:
	for id: String in ENVELOPES:
		check_one(id, ENVELOPES[id])
	check_anchors()
	print("Z3_GODOT_VERIFY passed=%d failed=%d total=%d" % [passed, failed, ENVELOPES.size() + 1])
	quit(1 if failed else 0)
