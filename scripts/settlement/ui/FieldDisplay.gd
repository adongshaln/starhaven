extends "res://scripts/settlement/ui/Exhibit.gd"
## Display the actual asset poses used by a cleared lot. The player can
## turn the sample without rotating the camera or editing a single field.
const Terrace=preload("res://scripts/settlement/view/Terrace.gd")
const Farm=preload("res://scripts/settlement/Cropland.gd")
const Rails=preload("res://scripts/settlement/view/FarmRails.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const W=preload("res://scripts/settlement/WaterGrid.gd")
signal bed_picked(id:String)
signal inspect_bed
signal view_reset(pos:Vector2)
var sites:Dictionary={}
var badge:Label
var pin:PanelContainer
var chosen:=""
var press:=Vector2.ZERO
var tapping:=false
var last_tap_pos:=Vector2(-9999.,-9999.)
const SURFACE:=.246
var materials:Dictionary={}
var crops:Dictionary={}
var fence_count:=0
var gate_count:=0
var paving_count:=0
var _has_view:=false
var _interactive:=false
var _preserve_on_reset:=false

func arrange(world,lot:int,style:String,turn:int) -> void:
	var t=world.town
	var group:="n"+str(lot)
	if is_instance_valid(display):
		display.free()
		display=null
	sites.clear()
	materials.clear()
	crops.clear()
	fence_count=0
	gate_count=0
	paving_count=0
	_interactive=false
	_preserve_on_reset=false
	if style=="blank":
		_marker(lot)
		return
	var installed:=style=="current"
	if installed:
		for id in t.farm.members(group):
			if id in t.layout.pieces:sites[id]=t.layout.pieces[id]
	else:
		for i in 16:sites[B.field_id(lot,i)]=Farm.north_site(lot,i,turn,style=="dense")
	if sites.is_empty():
		_marker(lot)
		return
	var sample:={}
	var native:={}
	var extent:=Rect2i()
	for id:String in sites:
		var site:Dictionary=sites[id]
		var rect:=B.bounds(site)
		extent=extent.merge(rect) if extent.has_area() else rect
		var wet:=false
		var pose:Transform3D=world._placement(site)
		if installed:
			var p:Dictionary=t.farm.plots[id]
			var step:int=t.farm.stage(id)
			wet=p.wet or p.prewater
			if step>=0:
				var actor:String="sprout" if step<2 else p.crop+("_young" if step==2 else "")
				var crop:=pose
				crop.origin.y+=.25
				if step==0:crop.basis=crop.basis.scaled(Vector3(.93,.47,.93))
				_add(sample,actor,crop)
				crops[id]=actor
		var layer:=Rails.layer(site,wet)
		materials[id]=layer
		_add(sample,layer,pose)
		if site.get("earth",false):native[id]=site
	var openings:=[]
	var fence_poses:=Rails.poses(native,t.layout if installed else null,null,openings)
	for edge in fence_poses:_add(sample,"fence",edge)
	fence_count=fence_poses.size()
	for access in openings:_add(sample,access.asset,Rails.transform(access))
	gate_count=openings.size()
	if installed:
		for head:Dictionary in t.farm.sprinklers:
			if head.get("stored",false) or head.group!=group:continue
			var at:=W.center(head)
			if not extent.has_point(B.cell(at)):continue
			var base:String=t.layout.item_at(B.NORTH,B.cell(at))
			if base in native:at.y+=.23
			var yaw_:float=PI*.5 if head.get("vertical",false) else 0.
			_add(sample,head.type,Transform3D(Basis(Vector3.UP,yaw_),at))
	if DisplayServer.get_name()!="headless":
		display=Node3D.new()
		room.add_child(display)
		for item:String in sample:world._instances(display,item,sample[item])
	if installed:
		_interactive=true
		if not is_instance_valid(pin):
			badge=U.tag(self,"01",U.SUN,U.INK,13)
			pin=badge.get_parent()
			pin.mouse_filter=Control.MOUSE_FILTER_IGNORE
			pin.hide()
			resized.connect(_track)
			tooltip_text="点选田畦，回车查田况。也可直接右击田畦。拖动旋转，双击还原。"
	bounds=AABB(Vector3(extent.position.x*.5,0,extent.position.y*.5),Vector3(extent.size.x*.5,1.21,extent.size.y*.5))
	focus=bounds.get_center()
	current="parcel"
	_default_view()

func show_group(world,group:String,override_earth:Dictionary={},preserve_view:bool=false,interactive:bool=true) -> void:
	var t=world.town
	if is_instance_valid(display):
		display.free()
		display=null
	sites.clear()
	materials.clear()
	crops.clear()
	fence_count=0
	gate_count=0
	paving_count=0
	_interactive=interactive
	_preserve_on_reset=interactive
	for id:String in t.farm.members(group):
		if id not in t.layout.pieces:continue
		var site:Dictionary=t.layout.pieces[id].duplicate(true)
		if override_earth.has(id):
			if bool(override_earth[id]):site.earth=true
			else:site.erase("earth")
		sites[id]=site
	if sites.is_empty():
		chosen=""
		if is_instance_valid(pin):pin.hide()
		current="parcel"
		bounds=AABB(Vector3(-1.,0.,-1.),Vector3(2.,1.21,2.))
		focus=bounds.get_center()
		if preserve_view and _has_view:_shot()
		else:_default_view()
		return
	var sample:={}
	var native:={}
	var extent:=Rect2i()
	var zone:String=sites.values()[0].zone
	for id:String in sites:
		var site:Dictionary=sites[id]
		var rect:=B.bounds(site)
		extent=extent.merge(rect) if extent.has_area() else rect
		var pose:Transform3D=world._placement(site)
		var p:Dictionary=t.farm.plots.get(id,{})
		var step:int=t.farm.stage(id)
		var wet:bool=bool(p.get("wet",false)) or bool(p.get("prewater",false))
		if step>=0:
			var actor:String="sprout" if step<2 else str(p.get("crop",""))+("_young" if step==2 else "")
			var crop_xf:=pose
			crop_xf.origin.y+=.25
			if step==0:crop_xf.basis=crop_xf.basis.scaled(Vector3(.93,.47,.93))
			_add(sample,actor,crop_xf)
			crops[id]=actor
		var layer:=Rails.layer(site,wet)
		materials[id]=layer
		_add(sample,layer,pose)
		if site.get("earth",false):native[id]=site
	var scan:=extent.grow(1)
	var seen_tiles:={}
	for x in range(scan.position.x,scan.end.x):
		for z in range(scan.position.y,scan.end.y):
			var tid:String=t.layout.item_at(zone,Vector2i(x,z),true)
			if tid=="" or tid in seen_tiles or not t.layout.pieces.has(tid):continue
			var tile_site:Dictionary=t.layout.pieces[tid]
			if tile_site.kind!="tile":continue
			seen_tiles[tid]=true
			var xf:Transform3D=world._placement(tile_site)
			var h:=hash(tid+"%d"%tile_site.y)
			var variant:="tile%d"%posmod(h,4)
			xf.basis=Basis(Vector3.UP,float((h>>3)%4)*PI*.5)
			_add(sample,variant,xf)
			paving_count+=1
	var openings:=[]
	var fence_poses:Array=Rails.poses(native,t.layout,null,openings)
	for edge in fence_poses:_add(sample,"fence",edge)
	fence_count=fence_poses.size()
	for access in openings:_add(sample,access.asset,Rails.transform(access))
	gate_count=openings.size()
	for head:Dictionary in t.farm.sprinklers:
		if head.get("stored",false) or head.group!=group:continue
		var at:=W.center(head)
		var base:String=t.layout.item_at(zone,B.cell(at))
		if base in native:at.y+=.23
		var yaw_:float=PI*.5 if head.get("vertical",false) else 0.
		_add(sample,head.type,Transform3D(Basis(Vector3.UP,yaw_),at))
	if DisplayServer.get_name()!="headless":
		display=Node3D.new()
		room.add_child(display)
		for item:String in sample:world._instances(display,item,sample[item])
	if interactive:
		if not is_instance_valid(pin):
			badge=U.tag(self,"01",U.SUN,U.INK,13)
			pin=badge.get_parent()
			pin.mouse_filter=Control.MOUSE_FILTER_IGNORE
			pin.hide()
			resized.connect(_track)
			tooltip_text="点击沙盘田畦可切换或查看保留原因，拖动旋转，双击还原。"
		if chosen not in sites:
			chosen=""
			pin.hide()
	elif is_instance_valid(pin):
		chosen=""
		pin.hide()
	bounds=AABB(Vector3(extent.position.x*.5,0,extent.position.y*.5),Vector3(extent.size.x*.5,1.21,extent.size.y*.5))
	if fence_count>0 or gate_count>0:
		bounds=bounds.grow(.28)
		bounds.position.y=0.
		bounds.size.y=1.21
	focus=bounds.get_center()
	current="parcel"
	if preserve_view and _has_view:_shot()
	else:_default_view()

func _marker(lot:int) -> void:
	present("surveying")
	if not is_instance_valid(display):return
	var code:=B.lot_name(lot).get_slice(" ",1)
	Terrace.plaque(display,code+"　自由规划",Vector3(0,1.033,.151),.19,Color("#FFF7CE"),false)

func _add(models:Dictionary,asset:String,at:Transform3D) -> void:
	if not asset in models:models[asset]=[]
	models[asset].append(at)

func _default_view() -> void:
	if current!="parcel":
		super()
		return
	turning=false
	moved=false
	set_process(false)
	yaw=-.42
	pitch=.73
	_has_view=true
	_shot()

# The TextureRect may letterbox the double-resolution render. Project in
# that rectangle, then intersect the tilled surface rather than the crop
# mesh so sparse seedlings and empty beds both have reliable hit targets.
func image_rect() -> Rect2:
	var pixels:=Vector2(room.size)
	var factor:=minf(size.x/pixels.x,size.y/pixels.y)
	return Rect2((size-pixels*factor)*.5,pixels*factor)

func at(pos:Vector2) -> String:
	if not is_instance_valid(pin) or not _interactive:return ""
	var area:=image_rect()
	if not area.has_point(pos):return ""
	var pixel:=(pos-area.position)*Vector2(room.size)/area.size
	var hit=Plane(Vector3.UP,SURFACE).intersects_ray(camera.project_ray_origin(pixel),camera.project_ray_normal(pixel))
	if hit==null:return ""
	var cell:=B.cell(hit)
	for id:String in sites:
		if B.bounds(sites[id]).has_point(cell):return id
	return ""

func center(id:String) -> Vector2:
	var area:=image_rect()
	var pixel:=camera.unproject_position(B.position(sites[id])+Vector3.UP*SURFACE)
	return area.position+pixel*area.size/Vector2(room.size)

func _track() -> void:
	if not is_instance_valid(pin) or chosen not in sites:return
	pin.reset_size()
	pin.position=(center(chosen)-pin.size*.5).round().clamp(Vector2.ZERO,(size-pin.size).max(Vector2.ZERO))

func mark(id:String,number:int) -> void:
	if not is_instance_valid(pin) or not _interactive:return
	chosen=id if id in sites else ""
	pin.visible=chosen!=""
	if pin.visible:
		badge.text="%02d"%number
		_track()

func _shot() -> void:
	super()
	_track()

func _gui_input(event:InputEvent) -> void:
	if not is_instance_valid(pin) or not _interactive:
		super(event)
		return
	if event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_RIGHT:
			accept_event()
			if not event.pressed and not turning:
				var id:=at(event.position)
				if id!="":
					bed_picked.emit(id)
					inspect_bed.emit()
			return
		if event.button_index==MOUSE_BUTTON_LEFT:
			if event.pressed:
				press=event.position
				if event.double_click:
					tapping=false
					super(event)
					if _preserve_on_reset:view_reset.emit(event.position)
					else:bed_picked.emit("")
					return
				tapping=true
			elif turning and tapping and press.distance_to(event.position)<4.:
				last_tap_pos=event.position
				tapping=false
				bed_picked.emit(at(event.position))
			else:
				tapping=false
	elif event is InputEventMouseMotion:
		if turning and tapping and event.button_mask&MOUSE_BUTTON_MASK_LEFT:
			if press.distance_to(event.position)<4.:
				accept_event()
				return
			tapping=false
		mouse_default_cursor_shape=Control.CURSOR_DRAG if turning or at(event.position)=="" else Control.CURSOR_POINTING_HAND
	super(event)
