extends Node

const Book=preload("res://scripts/settlement/ui/PreviewBook.gd")

## 用同一台独立摄影机给交付的微缩件和场景里的物件拍照。
## UI 尺寸与模型米制尺寸无关。首帧后只保留纹理，不给每个菜单常驻一组场景。
const Art=preload("res://scripts/settlement/view/SeasonModels.gd")
static var cache:Dictionary={}
static var sticker:ShaderMaterial
var studio:Art
var queue:Dictionary={}
var waiting:=false

func _ready() -> void:
	studio=Art.new()
	if sticker==null:
		sticker=ShaderMaterial.new()
		sticker.shader=Shader.new()
		sticker.shader.code="""
shader_type canvas_item;
render_mode unshaded;
varying vec4 tint;
void vertex(){ tint=COLOR; }
void fragment(){
	vec4 pic = texture(TEXTURE,UV);
	float base = pic.a;
	float outside = smoothstep(.014,.463,textureLod(TEXTURE,UV,2.42).a);
	for (int i = 0; i < 12; i++){
		float angle = float(i)*6.2831853/12.;
		vec2 d = vec2(cos(angle),sin(angle));
		outside=max(outside,texture(TEXTURE,UV+d*.029).a);
	}
	vec3 edge = vec3(1., .999, .978);
	vec3 shade = vec3(.115,.181,.361);
	float shadow=texture(TEXTURE,UV-vec2(.002,.054)).a*.42;
	float rim=max(outside,base);
	vec3 color=mix(shade,edge,rim);
	vec3 face=mix(vec3(dot(pic.rgb,vec3(.23,.68,.09))),pic.rgb,1.12);
	COLOR=vec4(mix(color,face,base),max(rim,shadow))*tint;
}
"""

func card(asset:String,px:int,trim:=false) -> TextureRect:
	var icon:=TextureRect.new()
	icon.mouse_filter=Control.MOUSE_FILTER_IGNORE
	icon.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	icon.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	icon.custom_minimum_size=Vector2(px,px)
	icon.size=Vector2(px,px)
	icon.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	set_icon(icon,asset,trim)
	return icon

func set_icon(icon:TextureRect,asset:String,trim:=false) -> void:
	icon.set_meta("miniature",asset)
	icon.material=sticker if trim else null
	if asset in cache:
		icon.texture=cache[asset]
		return
	if DisplayServer.get_name()=="headless":return
	var baked:=Book.picture(asset)
	if baked!=null:
		icon.texture=baked
		return
	if not queue.has(asset):queue[asset]={"stage":_lightbox(asset),"uses":[]}
	var stage:SubViewport=queue[asset].stage
	icon.texture=stage.get_texture()
	queue[asset].uses.append(weakref(icon))
	if not waiting:
		waiting=true
		RenderingServer.frame_post_draw.connect(_develop,CONNECT_ONE_SHOT)

func _develop() -> void:
	waiting=false
	for id:String in queue:
		var shot:SubViewport=queue[id].stage
		var pixels:=shot.get_texture().get_image()
		if pixels==null or pixels.is_empty():continue
		pixels.fix_alpha_edges()
		pixels.generate_mipmaps()
		var print_texture:=ImageTexture.create_from_image(pixels)
		cache[id]=print_texture
		for link:WeakRef in queue[id].uses:
			var tile:=link.get_ref() as TextureRect
			if is_instance_valid(tile) and tile.get_meta("miniature","")==id:tile.texture=print_texture
		shot.queue_free()
	queue.clear()

func _light(parent:Node,angle:Vector3,color:Color,energy:float) -> void:
	var lamp:=DirectionalLight3D.new()
	lamp.rotation_degrees=angle
	lamp.light_color=color
	lamp.light_energy=energy
	parent.add_child(lamp)

func _lightbox(id:String) -> SubViewport:
	var stage:=SubViewport.new()
	stage.own_world_3d=true
	stage.size=Vector2i(192,192)
	stage.disable_3d=false
	stage.transparent_bg=true
	stage.msaa_3d=Viewport.MSAA_4X
	stage.render_target_update_mode=SubViewport.UPDATE_ONCE
	add_child(stage)
	var pin:=id.begins_with("ui_")
	var model:=studio.spawn(stage,id)
	if id=="mill":studio.add_blades(model)
	var cam:=Camera3D.new()
	cam.projection=Camera3D.PROJECTION_ORTHOGONAL
	cam.environment=Environment.new()
	cam.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	cam.environment.ambient_light_energy=.396 if pin else .526
	cam.environment.ambient_light_color=Color("#E1E9FF")
	stage.add_child(cam)
	var direction:=Vector3(-.063,.273,1.) if pin else Vector3(-.39,.52,1.)
	cam.position=direction.normalized()*48.
	cam.look_at(Vector3.ZERO)
	# Fit in camera space, so a tall plant and a wide barn use the same slot.
	var screen:=AABB()
	for part:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		if part.name=="LightSpill":continue
		var orient:=cam.global_transform.affine_inverse()*part.global_transform
		var box:AABB=orient*part.get_aabb()
		screen=box if not screen.has_surface() else screen.merge(box)
	cam.size=maxf(.01,maxf(screen.size.x,screen.size.y)*(1.125 if pin else 1.032))
	var focus:=screen.get_center()
	cam.position+=cam.basis*Vector3(focus.x,focus.y,0.)
	_light(stage,Vector3(-37,-36,0),Color("#FFF1D9"),.886)
	_light(stage,Vector3(-11,41,0),Color("#E6F3FF"),.234)
	_light(stage,Vector3(-24,137,0),Color("#FFF4EE"),.71)
	return stage
