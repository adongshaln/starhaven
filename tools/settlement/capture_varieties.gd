extends SceneTree
const C=preload("res://scripts/settlement/Charter.gd")
const Art=preload("res://scripts/settlement/view/SeasonModels.gd")
const T=preload("res://scripts/settlement/Trellis.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const KEYS:=["potato","bok_choy","snap_pea","strawberry","blueberry","cucumber","sunflower","table_grape","buckwheat","beet","winter_leek","snow_melon"]
const SHORT := ["向阳台地品质更高","一天快收","搭架二采，收完养地","不搭架也能二采","夏秋二采","早熟架作，可二采","与谷物换茬，可机收","高单价架作，可二采","二天熟，可机播机收","秋冬接茬，向阳台地更优","秋冬低成本机作","冬季慢熟，高单价"]
var sheet:Control
var font:=SystemFont.new()
var art:=Art.new()
func _initialize()->void:
	call_deferred("run")

func rect(at:Vector2,dims:Vector2,color:Color)->void:
	var node:=ColorRect.new()
	node.color=color
	node.position=at
	node.size=dims
	sheet.add_child(node)

func label(msg:String,at:Vector2,px:int,color:Color)->void:
	var node:=Label.new()
	node.text=msg
	node.position=at
	node.add_theme_font_override("font",font)
	node.add_theme_font_size_override("font_size",px)
	node.add_theme_color_override("font_color",color)
	sheet.add_child(node)

func stage(at:Vector2,dims:Vector2,aim:Vector3,eye:Vector3,cam_size:float)->Node3D:
	var wrap:=SubViewportContainer.new()
	wrap.position=at
	wrap.size=dims
	sheet.add_child(wrap)
	var v:=SubViewport.new()
	v.size=Vector2i(dims)
	v.own_world_3d=true
	v.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	wrap.add_child(v)
	var scene:=Node3D.new()
	v.add_child(scene)
	var camera:=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=cam_size
	scene.add_child(camera)
	camera.position=eye
	camera.look_at(aim)
	camera.current=true
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("#d6ddcb")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("#f5ead9")
	env.ambient_light_energy=.68
	camera.environment=env
	var sun:=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-49,-29,0)
	sun.light_energy=.92
	scene.add_child(sun)
	return scene

func box(scene:Node3D,at:Vector3,dims:Vector3,col:Color)->void:
	var n:=MeshInstance3D.new()
	var m:=BoxMesh.new()
	var p:=StandardMaterial3D.new()
	p.albedo_color=col
	m.material=p
	m.size=dims
	n.mesh=m
	scene.add_child(n)
	n.position=at

func init_sheet(title:String,caption:String)->void:
	if is_instance_valid(sheet):sheet.free()
	sheet=Control.new()
	root.add_child(sheet)
	rect(Vector2.ZERO,Vector2(1280,800),Color("#ebead9"))
	label("星穗镇   /   四季作物验证",Vector2(42,24),18,Color("#466651"))
	label(title,Vector2(42,50),34,Color("#1d392a"))
	label(caption,Vector2(42,98),17,Color("#4a6154"))

func capture(path:String)->void:
	for i in 5:await process_frame
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	var code:=im.save_png(path)
	print("CAPTURE ",path," ",im.get_size()," ",code)
	assert(code==OK)

func run()->void:
	font.font_names=PackedStringArray(["Noto Sans CJK SC","Noto Sans CJK","DejaVu Sans"])
	init_sheet("十二种新作物","Godot 测试场景：下列 3D 模型与作物数值直接读取开发分支资源。")
	for i in KEYS.size():
		var id:String=KEYS[i]
		var x:=42+(i%4)*300
		var y:=141+floori(i/4.0)*205
		var s:Dictionary=C.CROPS[id]
		rect(Vector2(x,y),Vector2(282,191),Color("#f8f6e9"))
		var scene:=stage(Vector2(x+10,y+9),Vector2(262,100),Vector3(0,.22,0),Vector3(.9,.85,1.35),1.04)
		art.spawn(scene,"sample_"+id)
		label(s.name,Vector2(x+13,y+110),23,Color("#243d2d"))
		label("  ".join(s["in"].map(func(j):return C.SEASONS[j]))+"  ·  %d 天  ·  %d 点/份"%[s.days,s.price],Vector2(x+13,y+140),15,Color("#5c664e"))
		label(SHORT[i],Vector2(x+13,y+160),14,Color("#4f6155"))
	await capture("user://starhaven-crop-models.png")
	init_sheet("架作物不会穿过去","Godot 测试场景：红色三格为搭架占用；绿色是同一块田仍可走的另一侧。")
	var board:=B.new()
	var site:=B.make("soil",B.HOME,Vector2i(-12,-2),0)
	board.set_piece("display",site)
	var blocked:=T.cells(board,{"display":{"crop":"table_grape"}},B.HOME)
	var map:=T.walk(board,B.HOME,blocked)
	var center:=B.position(site)
	var picture:=stage(Vector2(42,154),Vector2(790,561),center,center+Vector3(5.7,5,6.2),5.7)
	for x in range(-14,-4):
		for y in range(-4,5):
			var cell:=Vector2i(x,y)
			var in_bed:=B.bounds(site).has_point(cell)
			var color:=Color("#9a7a5d") if in_bed else Color("#d8d4b4")
			if in_bed and map.reachable(cell):color=Color("#83a477")
			if cell in blocked:color=Color("#d38972")
			box(picture,B.world(cell)+Vector3.DOWN*.05,Vector3(.479,.10,.479),color)
	art.spawn(picture,"table_grape",center+Vector3.UP*.04)
	var stand:=T.build(picture,blocked)
	assert(stand.get_child_count()==blocked.size() and blocked.size()==3)
	for cell in blocked:assert(not map.reachable(cell))
	label("架葡萄",Vector2(866,187),28,Color("#2b4a35"))
	label("夏秋 · 5 天首熟",Vector2(866,249),20,Color("#4a6154"))
	label("56 点 / 份",Vector2(866,293),25,Color("#75533e"))
	label("留株后 3 天可二采",Vector2(866,340),20,Color("#4a6154"))
	label("三格碰撞与寻路同时生效",Vector2(866,435),20,Color("#7f4d38"))
	label("另一侧仍可作为走道",Vector2(866,481),20,Color("#416848"))
	label("最终采完，支架随作物移除",Vector2(866,527),19,Color("#4a6154"))
	await capture("user://starhaven-trellis-path.png")
	quit()
