extends TextureRect
## A second orthographic view of the loaded town. The game stays paused.
## The camera belongs to a separate viewport and never moves the play camera.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
var view:SubViewport
var camera:Camera3D
var parcels:Dictionary={}
var area:Rect2i
var active:String
var callback:Callable
var mark:Panel
var pointer:Panel
var batch:Callable
var ghost:SubViewport
var match_camera:Camera3D
var picking:=false
var from:=Vector2.ZERO
var box_select:Panel
var amount:Label
var allowed:Array=[]
var previews:Array[Panel]=[]
var skipped:=0
var names:Dictionary={}
var cells:Dictionary={}

func mount(parent:Control,world,shelf:Dictionary,ids:Array,id:String,choose:Callable,height:int,back:bool,approved:Array,bulk:Callable) -> void:
	batch=bulk
	allowed=approved
	active=id
	callback=choose
	expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	stretch_mode=TextureRect.STRETCH_SCALE
	custom_minimum_size=Vector2(180,height)
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	mouse_filter=Control.MOUSE_FILTER_PASS
	clip_contents=true
	parent.add_child(self)
	area=B.bounds(shelf[id])
	for index in ids.size():
		var key:String=ids[index]
		var piece:Dictionary=shelf[key]
		var box:=B.bounds(piece)
		parcels[key]=box
		area=area.merge(box)
		names[key]="%d / %d　·　(%d, %d)"%[index+1,ids.size(),piece.x,piece.y]
		for x in range(box.position.x,box.end.x):
			for y in range(box.position.y,box.end.y):cells[Vector2i(x,y)]=key
	view=SubViewport.new()
	view.size=Vector2i(900,height*2)
	view.transparent_bg=false
	view.world_3d=world.get_world_3d()
	view.msaa_3d=Viewport.MSAA_2X
	view.render_target_update_mode=SubViewport.UPDATE_ONCE
	add_child(view)
	camera=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.far=220.
	camera.cull_mask=world.camera.cull_mask
	if world.camera.environment:
		var env:Environment=world.camera.environment.duplicate()
		env.fog_enabled=false
		env.volumetric_fog_enabled=false
		env.ambient_light_energy=maxf(.51,env.ambient_light_energy)
		camera.environment=env
	view.add_child(camera)
	camera.current=true
	texture=view.get_texture()
	if back:_ghosts(world,shelf,ids)
	mark=_border(U.SUN,3)
	pointer=_border(U.CLOUD,2)
	pointer.hide()
	box_select=_border(U.FOAM,2)
	box_select.hide()
	if allowed.size()<ids.size() and ids.size()<=32:
		for i in allowed.size():
			var area_mark:=_border(Color("#65FFE3"),2)
			area_mark.hide()
			previews.append(area_mark)
	amount=U.label(self,"",15,U.PAPER,true)
	U.shade_text(amount,5,.84,1)
	amount.hide()
	mouse_exited.connect(_exit_map)
	resized.connect(_frame)
	_frame()

## Stored objects are projected in their own scene, with the same
## camera as the live town. They must not shadow or modify the main view.
func _ghosts(world,shelf:Dictionary,ids:Array) -> void:
	const Reg=preload("res://scripts/settlement/SiteInventory.gd")
	ghost=SubViewport.new()
	ghost.own_world_3d=true
	ghost.transparent_bg=true
	ghost.size=view.size
	ghost.render_target_update_mode=SubViewport.UPDATE_ONCE
	add_child(ghost)
	match_camera=Camera3D.new()
	match_camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	match_camera.far=camera.far
	match_camera.environment=Environment.new()
	match_camera.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	match_camera.environment.ambient_light_color=Color("#C7FBFF")
	match_camera.environment.ambient_light_energy=.83
	ghost.add_child(match_camera)
	var light:=DirectionalLight3D.new()
	light.rotation_degrees=Vector3(-63.,-28.,0.)
	light.light_energy=.65
	ghost.add_child(light)
	var source:=Node3D.new()
	ghost.add_child(source)
	var models:={}
	for id in ids:
		var data:Dictionary=shelf[id]
		var layer:=Reg.picture(data)
		if not layer in models:models[layer]=[]
		models[layer].append(world._placement(data))
	for layer in models:world._instances(source,layer,models[layer])
	var sheet:=TextureRect.new()
	sheet.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	sheet.stretch_mode=TextureRect.STRETCH_SCALE
	sheet.mouse_filter=Control.MOUSE_FILTER_IGNORE
	sheet.modulate=Color(.73,1.,1.,.82)
	sheet.texture=ghost.get_texture()
	add_child(sheet)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _border(color:Color,thickness:int) -> Panel:
	var panel:=Panel.new()
	panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var frame:=U.frame(Color(color,.12),0,0,3,color,2)
	frame.set_border_width_all(thickness)
	panel.add_theme_stylebox_override("panel",frame)
	add_child(panel)
	return panel

func _frame() -> void:
	if not is_instance_valid(camera) or size.x<9 or size.y<9:return
	view.size=Vector2i((size*1.75).round())
	var center:=Vector3((area.position.x+area.end.x)*.25,.0,(area.position.y+area.end.y)*.25)
	var depth:=maxf(5.,area.size.y*.5+2.)
	camera.size=maxf(depth,(area.size.x*.5+2.)*size.y/size.x)
	camera.look_at_from_position(center+Vector3.UP*72.,center,Vector3.FORWARD)
	view.render_target_update_mode=SubViewport.UPDATE_ONCE
	if is_instance_valid(ghost):
		ghost.size=view.size
		match_camera.size=camera.size
		match_camera.transform=camera.transform
		ghost.render_target_update_mode=SubViewport.UPDATE_ONCE
	_position(mark,active)

func screen(cell:Vector2i) -> Vector2:
	return camera.unproject_position(B.world(cell))*size/Vector2(view.size)

func _position(box:Panel,id:String) -> void:
	var rect:Rect2i=parcels[id]
	var start:=screen(rect.position)
	var half:=(screen(rect.position+Vector2i.ONE)-start)*.5
	box.position=(start-half-Vector2.ONE*1.4).round()
	box.size=(Vector2(rect.size)*half*2.+Vector2.ONE*2.8).round()
	box.show()

func cell(point:Vector2) -> Vector2i:
	var ray:=camera.project_ray_origin(point*Vector2(view.size)/size)
	return B.cell(ray)

func at(point:Vector2) -> String:
	return cells.get(cell(point),"")

func _area(end:Vector2) -> Rect2i:
	var a:=cell(from)
	var b:=cell(end)
	return Rect2i(Vector2i(mini(a.x,b.x),mini(a.y,b.y)),(a-b).abs()+Vector2i.ONE)

func _within(end:Vector2) -> Array:
	var box:=_area(end)
	var items:=[]
	for id in allowed:
		if parcels[id].intersects(box):items.append(id)
	return items

func _drag(pos:Vector2) -> void:
	var bounds:=Rect2(from,pos-from).abs()
	box_select.position=bounds.position
	box_select.size=bounds.size.max(Vector2(3,3))
	box_select.visible=from.distance_to(pos)>=5.
	pointer.hide()
	var hits:=_within(pos)
	var rect:=_area(pos)
	skipped=0
	if allowed.size()!=parcels.size():
		for id in parcels:
			if id not in allowed and parcels[id].intersects(rect):skipped+=1
	for i in previews.size():
		if i<hits.size() and box_select.visible:_position(previews[i],hits[i])
		else:previews[i].hide()
	amount.text="选中 %d 件"%hits.size()
	if skipped:amount.text+="　跳过 %d"%skipped
	amount.reset_size()
	amount.position=Vector2(clampf(pos.x+12.,6.,size.x-amount.size.x-6.),clampf(pos.y-30.,4.,size.y-26.))
	amount.visible=box_select.visible

func abort() -> void:
	picking=false
	for shade:Panel in previews:shade.hide()
	box_select.hide()
	amount.hide()

func _exit_map() -> void:
	pointer.hide()
	mouse_default_cursor_shape=Control.CURSOR_ARROW
	tooltip_text=""

func _gui_input(event:InputEvent) -> void:
	if event is InputEventMouseMotion:
		if picking:
			_drag(event.position.clamp(Vector2.ZERO,size))
			accept_event()
			return
		var hit:=at(event.position)
		if hit=="":_exit_map();return
		if hit==active:pointer.hide()
		else:_position(pointer,hit)
		mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
		tooltip_text=names[hit]
	elif event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		accept_event()
		if event.pressed:
			from=event.position
			picking=true
			return
		if not picking:return
		abort()
		if event.canceled:return
		var pos:Vector2=event.position.clamp(Vector2.ZERO,size)
		if from.distance_to(pos)<5.:
			var hit:=at(pos)
			if hit!="" and hit!=active:callback.call(hit)
		elif batch.is_valid():
			batch.call(_within(pos))
