extends Node

const Book=preload("res://scripts/settlement/ui/PreviewBook.gd")
## One live model at a time in a small studio. Reuse the finished portrait
## across the roster, lesson register, assignments and the visitor book.
var scene
var images:Dictionary={}
var pending:Dictionary={}
var rendering:=false
var room:SubViewport
var agent:ChibiAgent
var render_id:=""
var pending_frames:=0
var camera:Camera3D

func setup(world) -> void:
	scene=world
	var shelf:=get_node_or_null("/root/ResidentShelf")
	if shelf!=null:images=shelf.portraits
	room=SubViewport.new()
	room.own_world_3d=true
	room.size=Vector2i(176,176)
	room.msaa_3d=Viewport.MSAA_4X
	room.transparent_bg=true
	room.render_target_update_mode=SubViewport.UPDATE_DISABLED
	add_child(room)
	var fill:=DirectionalLight3D.new()
	fill.rotation_degrees=Vector3(-33,-21,0)
	fill.light_energy=.64
	fill.light_color=Color("#FFF0D9")
	room.add_child(fill)
	var rim:=DirectionalLight3D.new()
	rim.rotation_degrees=Vector3(-24,124,0)
	rim.light_energy=.281
	room.add_child(rim)
	camera=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=1.143
	camera.environment=Environment.new()
	camera.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_energy=.494
	camera.environment.ambient_light_color=Color("#E5F3FF")
	room.add_child(camera)
	var focus:=Vector3(0,.973,0)
	camera.position=focus+Vector3(.28,.561,4.39)
	camera.look_at(focus)
	set_process(false)

func add_card(parent:Node,id:String,px:=58) -> TextureRect:
	var shell:=preload("res://scripts/settlement/ui/Breeze.gd").box(parent,Color("#DCE5FC"),0,0,24)
	shell.clip_contents=true
	shell.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	return portrait(shell,id,px)

func portrait(parent:Node,id:String,px:int) -> TextureRect:
	var image:=TextureRect.new()
	image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter=Control.MOUSE_FILTER_IGNORE
	image.custom_minimum_size=Vector2(px,px)
	parent.add_child(image)
	if images.has(id):image.texture=images[id]
	elif DisplayServer.get_name()!="headless":
		var baked:=Book.picture("student/"+id)
		if baked!=null:
			image.texture=baked
			return image
		if not id in pending:pending[id]=[]
		pending[id].append(weakref(image))
		set_process(true)
	return image

func _process(_delta:float) -> void:
	if pending_frames>0:
		pending_frames-=1
		if pending_frames>0:return
		var picture:=room.get_texture().get_image()
		if picture!=null:
			images[render_id]=ImageTexture.create_from_image(picture)
			for link in pending[render_id]:
				var part=link.get_ref()
				if is_instance_valid(part):part.texture=images[render_id]
		pending.erase(render_id)
		agent.free()
		agent=null
		room.render_target_update_mode=SubViewport.UPDATE_DISABLED
	if pending.is_empty():
		set_process(false)
		return
	render_id=pending.keys()[0]
	if not pending[render_id].any(func(ref):return is_instance_valid(ref.get_ref())):
		pending.erase(render_id)
		return
	agent=scene._actor(room,render_id,Vector3.ZERO,1.36)
	agent.rotation.y=.11
	agent.set_emotion("happy")
	room.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	pending_frames=3
