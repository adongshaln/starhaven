extends SceneTree

## Read-only by default. Example from the repository root:
## godot --headless --path . --script res://tools/settlement/check_delivery.gd -- F
## Append --install to copy the validated group into the runtime library.
const FROM:="res://模型交付/"
const TO:="res://assets/library/settlement/"
const ENVELOPES:={
	"F":{"club_junction":Vector3(.66,.52,.66),"evening_easel":Vector3(.84,1.24,.52),
		"evening_chime":Vector3(.24,.39,.24),"class_keepsake":Vector3(.72,.49,.34)},
	"G":{"lesson_farm":Vector3(.72,.62,.52),"lesson_water":Vector3(.72,.62,.52),
		"lesson_motor":Vector3(.72,.62,.52),"lesson_ore":Vector3(.72,.62,.52),
		"lesson_build":Vector3(.72,.62,.52),"lesson_food":Vector3(.72,.62,.52),
		"lesson_sail":Vector3(.72,.62,.52),"lesson_trade":Vector3(.72,.62,.52)},
	"H":{"ui_satchel":Vector3.ONE,"ui_atlas":Vector3.ONE,"ui_register":Vector3.ONE,"ui_letter":Vector3.ONE,
		"ui_hammer":Vector3.ONE,"ui_supper":Vector3.ONE,"ui_moon":Vector3.ONE,"ui_camera":Vector3.ONE,
		"ui_gear":Vector3.ONE,"ui_coin":Vector3.ONE,"ui_rosette":Vector3.ONE,"ui_cottage":Vector3.ONE,
		"ui_glove":Vector3.ONE,"ui_seeds":Vector3.ONE,"ui_lens":Vector3.ONE,"ui_almanac":Vector3.ONE},
	"J":{"ui_sunny":Vector3.ONE,"ui_cloudy":Vector3.ONE,"ui_rainy":Vector3.ONE,"ui_sakura":Vector3.ONE,
		"ui_wind":Vector3.ONE,"ui_snow":Vector3.ONE,"ui_can":Vector3.ONE,"ui_sickle":Vector3.ONE,
		"ui_soil":Vector3.ONE,"ui_plot":Vector3.ONE,"ui_basket":Vector3.ONE,"ui_altar":Vector3.ONE,
		"ui_students":Vector3.ONE,"ui_lessons":Vector3.ONE,"ui_journal":Vector3.ONE,"ui_music":Vector3.ONE,
		"ui_album":Vector3.ONE,"ui_boat":Vector3.ONE,"ui_emblem":Vector3.ONE,"ui_pin":Vector3.ONE},
	"L":{"ui_wood":Vector3.ONE,"ui_stone":Vector3.ONE,"ui_stalk":Vector3.ONE,
		"ui_humus":Vector3.ONE,"ui_copper":Vector3.ONE,"ui_iron":Vector3.ONE,
		"ui_coal":Vector3.ONE,"ui_quartz":Vector3.ONE,"ui_bronze":Vector3.ONE,
		"ui_steel":Vector3.ONE,"ui_seaglass":Vector3.ONE,"ui_flour":Vector3.ONE,
		"ui_bread":Vector3.ONE,"ui_bento":Vector3.ONE,"ui_water":Vector3.ONE},
	"N":{"field_dry":Vector3(3.,.26,2.5),"field_wet":Vector3(3.,.26,2.5),
		"ui_loam":Vector3.ONE,"ui_cropland":Vector3.ONE},
	"O":{"field_gate":Vector3(.98,.72,.14),"field_hurdle":Vector3(.98,.72,.14)},
	"Z1":{"bakery":Vector3(3.84,4.10,3.34),"flower_shop":Vector3(3.34,3.60,3.34)},
	"Z2":{"infirmary":Vector3(3.84,4.00,3.84),"bathhouse":Vector3(4.84,4.55,3.84)}
}
var failed:=0
var checked:Dictionary={}

func _initialize() -> void:
	main.call_deferred()

func problem(id:String,why:String) -> void:
	failed+=1
	printerr("FAIL ",id," · ",why)

static func manifest(raw:PackedByteArray) -> Dictionary:
	# A delivery cannot depend on image files or buffers next to the GLB.
	if raw.size()<24 or raw.decode_u32(0)!=0x46546c67 or raw.decode_u32(4)!=2:return {}
	if raw.decode_u32(8)!=raw.size() or raw.decode_u32(16)!=0x4e4f534a:return {}
	var n:int=raw.decode_u32(12)
	if n<2 or n+20>raw.size():return {}
	var doc=JSON.parse_string(raw.slice(20,20+n).get_string_from_utf8())
	if not doc is Dictionary or not doc.get("meshes") is Array:return {}
	for section in ["buffers","images"]:
		if not doc.get(section,[]) is Array:return {}
		for resource in doc.get(section,[]):
			if not resource is Dictionary:return {}
			if resource.has("uri") and not str(resource.uri).begins_with("data:"):return {}
	return doc

func check_asset(id:String,path:String,limit:Vector3) -> void:
	if not FileAccess.file_exists(path):
		problem(id,"未交付")
		return
	var buffer:=FileAccess.get_file_as_bytes(path)
	var doc:=manifest(buffer)
	if doc.is_empty():problem(id,"需要完整的自包含 GLB 2.0");return
	if doc.get("animations",[]) or doc.get("cameras",[]) or "KHR_lights_punctual" in doc.get("extensionsUsed",[]):
		problem(id,"请移除内嵌相机、动画和场景灯")
		return
	var source:=GLTFDocument.new()
	var state:=GLTFState.new()
	if source.append_from_buffer(buffer,"",state)!=OK:
		problem(id,"Godot 无法读取数据")
		return
	var scene:=source.generate_scene(state) as Node3D
	if not scene:problem(id,"未找到三维场景");return
	root.add_child(scene)
	var meshes:=scene.find_children("*","MeshInstance3D",true,false)
	if scene is MeshInstance3D:meshes.append(scene)
	var low:=Vector3.INF
	var high:=-Vector3.INF
	var mats:={}
	var triangles:=0
	var missing_pigment:=false
	for part:MeshInstance3D in meshes:
		var mesh:=part.mesh
		if mesh==null:continue
		var transform:=part.global_transform
		for i in mesh.get_surface_count():
			var material:=part.get_active_material(i)
			var label:=material.resource_name if material!=null else ""
			mats[label]=true
			var data:=mesh.surface_get_arrays(i)
			if label=="Pigment" and data[Mesh.ARRAY_COLOR]==null:missing_pigment=true
			var vertices:PackedVector3Array=data[Mesh.ARRAY_VERTEX]
			var indices=data[Mesh.ARRAY_INDEX]
			triangles+=floori((indices.size() if indices!=null else vertices.size())/3.)
			for vertex in vertices:
				var point:Vector3=transform*vertex
				low=low.min(point)
				high=high.max(point)
	scene.free()
	if missing_pigment:problem(id,"Pigment 表面缺少 COLOR_0");return
	if triangles<1 or not low.is_finite() or not high.is_finite():problem(id,"空网格或坐标无效");return
	var size:=high-low
	var hanging:=id=="evening_chime"
	var base:float=high.y if hanging else low.y
	var delta:=Vector3(.003,.003,.003)
	var fit:Vector3=limit+delta
	var detail:="%s  min %s  max %s  tris %d  %s"%[id,low.snapped(Vector3.ONE*.001),high.snapped(Vector3.ONE*.001),triangles,", ".join(mats.keys())]
	print("CHECK ",detail)
	if id in ["field_gate","field_hurdle"] and (triangles>900 or size.x<.97):
		problem(id,"门扇需要贴合一米开口，网格最多 900 个三角面。")
	elif id in ["field_dry","field_wet"] and (absf(size.x-3.)>.002 or absf(size.z-2.5)>.002 or high.y>.251 or high.y<.20):
		problem(id,"耕层需贴合 3 × 2.5 米的单元，最高点 0.20 至 0.25 米。")
	elif absf(base)>.014:problem(id,"挂点或底面高度不合格")
	elif size.x>fit.x or size.y>fit.y or size.z>fit.z:problem(id,"超过约定尺寸 "+str(limit))
	elif maxf(absf(low.x),absf(high.x))>fit.x*.5+.01 or maxf(absf(low.z),absf(high.z))>fit.z*.5+.01:
		problem(id,"模型超出中心坐标允许的占地")
	else:
		if triangles>8500:print("NOTE ",id," · 三角面数超过建议值")
		checked[id]=buffer

func install(replace:bool) -> void:
	var copy:=[]
	for id:String in checked:
		var to:=TO+id+".glb"
		if FileAccess.file_exists(to):
			if FileAccess.get_file_as_bytes(to)==checked[id]:continue
			if not replace:problem(id,"运行库已有不同版本。确认后使用 --replace。")
		copy.append(id)
	if failed:return
	# No source files are executed or altered. Stage bytes only after every
	# requested piece has passed, and never replace an existing file by default.
	for id:String in copy:
		var to:=TO+id+".glb"
		var dest:=FileAccess.open(to+".part",FileAccess.WRITE)
		if not dest:problem(id,"写入失败");return
		dest.store_buffer(checked[id])
		dest.close()
		if FileAccess.get_file_as_bytes(to+".part")!=checked[id]:problem(id,"复制校验失败");return
		if DirAccess.rename_absolute(to+".part",to)!=OK:problem(id,"无法写入运行库");return
		print("COPIED ",id," ",FileAccess.get_sha256(to))

func main() -> void:
	var args:=OS.get_cmdline_user_args()
	var selected:=[]
	var names:=PackedStringArray()
	for key:String in ENVELOPES.keys():names.append(key)
	var hint:="、".join(names.slice(0,names.size()-1))+" 或 "+names[names.size()-1]
	for arg in args:
		if arg in ["--install","--replace"]:continue
		if arg not in ENVELOPES:problem(arg,"请指定 %s，可同时选择多个组别"%hint);quit(2);return
		if arg not in selected:selected.append(arg)
	if not selected:selected=ENVELOPES.keys()
	for group:String in selected:
		for id:String in ENVELOPES[group]:
			check_asset(id,FROM+group+"/"+id+".glb",ENVELOPES[group][id])
	if failed==0 and "--install" in args:install("--replace" in args)
	print("FAIL" if failed else "PASS"," 模型交付检查　合格 ",checked.size(),"　问题 ",failed)
	quit(1 if failed else 0)
