extends TextureRect

## A real, rotatable model, independent of the town camera and the construction
## simulation. Looking at a blueprint never places a piece in the world.
const Art=preload("res://scripts/settlement/view/SeasonModels.gd")
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const Book=preload("res://scripts/settlement/ui/PreviewBook.gd")
const Registry=preload("res://scripts/settlement/StudentRegistry.gd")
var request:=0
var room:SubViewport
var camera:Camera3D
var display:Node3D
var kit:=Art.new()
var current:=""
var yaw:=-.454
var pitch:=.338
var turning:=false
var focus:=Vector3.ZERO
var bounds:AABB
var time:=0.
var moved:=false
var actor_mode:=false

func mount(parent:Node,px:=306,py:=186) -> void:
	parent.add_child(self)
	custom_minimum_size=Vector2(px,py)
	mouse_default_cursor_shape=Control.CURSOR_DRAG
	tooltip_text="按住左右拖动查看模型，双击还原"
	expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	room=SubViewport.new()
	room.size=Vector2i(px*2,py*2)
	room.transparent_bg=true
	room.own_world_3d=true
	room.msaa_3d=Viewport.MSAA_4X
	room.render_target_update_mode=SubViewport.UPDATE_ONCE
	add_child(room)
	camera=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.environment=Environment.new()
	camera.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	camera.environment.ambient_light_color=Color("#E8EDFF")
	camera.environment.ambient_light_energy=.483
	room.add_child(camera)
	_lamp(Vector3(-43,-40,0),Color("#FFF1D8"),.98)
	_lamp(Vector3(-15,53,0),Color("#E2F1FF"),.297)
	_lamp(Vector3(-42,165,0),Color("#FFF7E7"),.72)
	texture=room.get_texture()
	set_process(false)

func _lamp(angles:Vector3,color:Color,energy:float) -> void:
	var source:=DirectionalLight3D.new()
	source.rotation_degrees=angles
	source.light_energy=energy
	source.light_color=color
	room.add_child(source)

func present(id:String) -> void:
	if current==id or DisplayServer.get_name()=="headless":return
	request+=1
	texture=room.get_texture()
	if is_instance_valid(display):display.free()
	actor_mode=false
	current=id
	display=kit.spawn(room,id)
	if id=="mill":kit.add_blades(display)
	bounds=Art.bounds(display)
	focus=bounds.get_center()
	_default_view()

func _default_view() -> void:
	turning=false
	moved=false
	yaw=.02 if actor_mode else -.413
	pitch=.091 if actor_mode else .352
	time=0.
	set_process(not U.reduced and not actor_mode)
	_shot()

func _shot() -> void:
	if actor_mode:focus=Vector3(0,.84,0)
	var ray:=Vector3(0.,sin(pitch),cos(pitch)).rotated(Vector3.UP,yaw)
	camera.position=focus+ray*30.
	camera.look_at(focus)
	if actor_mode:
		camera.size=1.946
		if U.reduced:room.render_target_update_mode=SubViewport.UPDATE_ONCE
		return
	var view:AABB=camera.global_transform.affine_inverse()*bounds
	var width:float=room.size.x
	camera.size=maxf(.05,maxf(view.size.x*room.size.y/width,view.size.y)*1.035)
	room.render_target_update_mode=SubViewport.UPDATE_ONCE

func _gui_input(event:InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed and event.double_click:_default_view()
		else:turning=event.pressed
		accept_event()
	elif event is InputEventMouseMotion and turning:
		if not event.button_mask&MOUSE_BUTTON_MASK_LEFT:
			turning=false
			return
		moved=true
		set_process(false)
		yaw-=event.relative.x*.015
		if not actor_mode:pitch=clampf(pitch+event.relative.y*.009,.09,.98)
		_shot()
		accept_event()

func _process(dt:float) -> void:
	if not is_visible_in_tree() or not is_instance_valid(display) or turning or moved:return
	if U.reduced:set_process(false);return
	time+=dt
	yaw=-.413+.248*sin(time*.491)
	_shot()

## Reuse the town's rigged student with a private camera. This view has no
## simulation, schedule, navigation target or interactions with the real cast.
func portrait(land,id:String,emotion:="normal") -> void:
	if DisplayServer.get_name()=="headless":return
	if current==id and is_instance_valid(display):return
	request+=1
	var token:=request
	current=id
	var shelf:=get_node_or_null("/root/ResidentShelf")
	var path:String=Registry.get_entry(id).get("glb_path","")
	if shelf and not shelf.preview_ready(path):
		var shot:=Book.picture("student/"+id)
		if shot!=null:texture=shot
		room.render_target_update_mode=SubViewport.UPDATE_DISABLED
		while not shelf.preview_ready(path):
			await get_tree().process_frame
			if token!=request or not is_inside_tree() or is_queued_for_deletion():return
	if is_instance_valid(display):display.free()
	texture=room.get_texture()
	var actor:ChibiAgent=land._actor(room,id,Vector3.ZERO,1.46)
	display=actor
	actor.collision_layer=0
	actor.collision_mask=0
	actor.set_emotion(emotion)
	actor.rotation.y=.136
	actor.time_scale=0. if U.reduced else 1.
	actor_mode=true
	_default_view()
	room.render_target_update_mode=SubViewport.UPDATE_ONCE if U.reduced else SubViewport.UPDATE_WHEN_VISIBLE
