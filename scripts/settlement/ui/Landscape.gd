extends RefCounted
## Room to try changes before committing. The journal stores only the new strokes
## and selected identities. No live building, balance or soil data is edited here.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const TOOLS:=["tile","fence","shrub","lantern","tree","pack"]
const TITLES:=["石板路","木围栏","绿篱","路灯","庭院树","收纳"]
const NONE:=Vector2i(-999,-999)
var h
var t:Town
var world
var controls:Control
var camera_before:=[]
var drawer:=0
var inking:=false
var anchor:=NONE
var landing:=NONE
var pan:=false
var history:=[]
var cursor:=-1
var choosing:=[]
var quote:Dictionary={}
var details:Label
var finances:Label
var hint:Label
var instruction:Label
var apply:Button
var undo:Button
var redo:Button
var dark:Button
var note:Label
var guide:Node3D
var stamp:Node3D
var selection:Node3D
var applied:Node3D
var ghost_hidden:=[]
var suppressed:=[]
var ghost_digest:=""
var hover_point:=NONE
var selected_ids:=[]
var queued:Dictionary={}
var ignored:=0
var roads:=preload("res://scripts/settlement/RoadAudit.gd").new()
var warning:Label

func enter(desk,kind:="tile") -> void:
	h=desk
	t=h.t
	world=h.land
	h.close()
	h.mode="planning"
	h.normal.hide()
	h.notices.hide()
	h.overlay.hide()
	h._clear_hover()
	camera_before=[world._target,world._zoom,world._aim_pitch,world._aim_yaw]
	world._aim_pitch=1.192
	world._aim_yaw=-.034
	world.focus(world._target,clampf(world._zoom,11.5,20.0))
	guide=world._group(world.level,"Landscape")
	selection=world._group(guide,"Outline")
	stamp=world._group(guide,"Proposal")
	applied=world._group(guide,"VisiblePaths")
	_make()
	_select(maxi(0,TOOLS.find(kind)))
	_refresh()

func _make() -> void:
	controls=U.full(h.context)
	var banner:=U.box(controls,U.DARK,14,9,12)
	U.place(banner,.5,.0,-246,93,492,43)
	banner.mouse_filter=Control.MOUSE_FILTER_IGNORE
	warning=U.wrap(banner,"",14,U.SUN)
	warning.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	banner.hide()
	var headline:=U.box(controls,U.DARK,16,10,16,Color(1,1,.9,.21),5)
	U.place(headline,.5,0.,-298,19,596,62)
	var row:=U.row(headline,8)
	U.label(row,"庭园规划　/　"+("河湾" if world.zone=="home" else "北原"),18,U.PAPER,true,true)
	dark=U.button(row,"夜景",_night,U.TIDE,72)
	undo=U.button(row,"撤回",_step.bind(-1),U.TIDE,72)
	redo=U.button(row,"重做",_step.bind(1),U.TIDE,72)
	U.button(row,"退出",cancel,U.TIDE,73)
	var palette:=U.box(controls,U.PAPER,11,13,16,U.LINE,4)
	U.place(palette,0.,.5,21,-227,204,451)
	var stack:=U.col(palette,7)
	U.label(stack,"　布置工具",18,U.INK,true)
	for i in TOOLS.size():
		var cells:=U.row(stack,4)
		var cost:=" %d 点"%C.DECOR[TOOLS[i]] if i<5 else "物件"
		if i<5:cells.add_child(h._preview("tile1" if i==0 else TOOLS[i],47))
		var btn:=U.button(cells,TITLES[i]+cost,_select.bind(i),U.SOFT,112,46,15)
		btn.focus_mode=Control.FOCUS_NONE
		U.grow(btn)
		choosing.append(btn)
	U.line(stack)
	hint=U.wrap(stack,"",14,U.MUTED)
	var footer:=U.box(controls,U.PAPER,16,12,16,U.LINE,6)
	U.place(footer,.5,1.,-347,-117,694,96)
	var area:=U.row(footer,13)
	var item:=U.col(area,5,true)
	details=U.label(item,"",17,U.INK,true)
	finances=U.wrap(item,"",14,U.MUTED)
	apply=U.button(area,"确认布置",commit,U.IRIS,135,52,16)
	var ribbon:=U.box(controls,Color(U.DARK,.94),12,8,13)
	U.place(ribbon,.5,1.,-283,-168,566,39)
	ribbon.mouse_filter=Control.MOUSE_FILTER_IGNORE
	instruction=U.label(ribbon,"",14,U.CLOUD)
	instruction.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var data:=U.box(controls,U.DARK,14,10,13)
	U.place(data,1.,0.,-241,25,219,45)
	data.mouse_filter=Control.MOUSE_FILTER_IGNORE
	note=U.label(data,"",15,U.CLOUD,true)
	note.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER

func _select(i:int) -> void:
	_rollback_stroke()
	drawer=i
	for n in choosing.size():U.paint(choosing[n],U.IRIS if n==i else U.SOFT)
	hint.text=[
		"拖出一段路，或框出一片广场。已有石板会跳过。",
		"沿较长的一边拉直线。围栏会顺着拖动方向转向。",
		"每两格连栽一丛，横拖或竖拖都可以。",
		"点击安放一盏路灯。切换夜景查看照明。",
		"点击种树，留好步道和风叶的空间。",
		"框选装饰、石板和空畦。保留建筑、祭坛和有作物的田。",
	][i]
	instruction.text="左键选取　·　右键拖动画面　·　滚轮缩放　·　Z 撤回　Y 重做"
	if is_instance_valid(selection):world._clear(selection)

func _night() -> void:
	world._daytime=1220. if world._daytime<0. else -1.
	dark.text="现在" if world._daytime>=0 else "夜景"
	_rebuild_preview(queued.values())

func _step(n:int) -> void:
	_rollback_stroke()
	cursor=clampi(cursor+n,-1,history.size()-1)
	_refresh()

func _rollback_stroke() -> void:
	if not inking:return
	inking=false
	anchor=NONE
	landing=NONE
	_refresh()

func _cell(point:Vector2) -> Vector2i:
	return B.cell(world.ground(point,0.))

func _rectangle(a:Vector2i,b:Vector2i) -> Rect2i:
	return Rect2i(Vector2i(mini(a.x,b.x),mini(a.y,b.y)),Vector2i(absi(a.x-b.x)+1,absi(a.y-b.y)+1))

func _live_state():
	if cursor<0:return {"pack":[],"draw":{},"ignored":0}
	return history[cursor]

func _edit(last:Vector2i) -> void:
	if anchor==NONE or last==landing:return
	landing=last
	var state=_live_state()
	selected_ids=state.pack.duplicate()
	queued=state.draw.duplicate()
	var reject:={}
	var spot:=landing
	var tool:String=TOOLS[drawer]
	var vertical:=absi(spot.y-anchor.y)>absi(spot.x-anchor.x)
	if tool in ["tree","lantern"]:spot=anchor
	elif tool in ["shrub","fence"]:
		if vertical:spot.x=anchor.x
		else:spot.y=anchor.y
	var box:=_rectangle(anchor,spot)
	var size:=2 if tool=="shrub" else 1
	if box.get_area()>1600:
		_invalid("这次框得太大了，可以分几笔调整。")
		return
	for x in range(box.position.x,box.end.x,size if not vertical else 1):
		for z in range(box.position.y,box.end.y,size if vertical else 1):
			var p:=Vector2i(x,z)
			if tool=="pack":
				queued.erase(p)
				var id:=t.layout.item_at(world.zone,p)
				if id=="" or id in selected_ids:continue
				var kind:String=t.layout.pieces[id].kind
				if kind in C.DECOR or (kind in ["soil","meadow"] and t.removal_issue(id)==""):
					selected_ids.append(id)
				else:reject[id]=true
				continue
			if tool=="tile":
				var road:String=t.layout._floors[world.zone].get(p,"")
				if road!="" and road not in selected_ids:continue
			queued[p]=B.make(tool,world.zone,p,int(vertical and tool in ["fence","shrub"]))
	ignored=reject.size()
	_render()

func _invalid(text:String) -> void:
	quote=C.fail(text)
	finances.text=text
	finances.add_theme_color_override("font_color",U.DANGER)
	apply.disabled=true

func _refresh() -> void:
	var state=_live_state()
	selected_ids=state.pack.duplicate()
	queued=state.draw.duplicate()
	ignored=state.ignored
	_render()

func _render() -> void:
	var entries:=queued.values()
	var empty:=entries.is_empty() and selected_ids.is_empty()
	undo.disabled=cursor<0
	redo.disabled=cursor>=history.size()-1
	quote=t.plan_edit({},selected_ids,entries) if not empty else {}
	var good:bool=quote.get("ok",false)
	roads.reset()
	if good and world.zone==B.NORTH:roads.review(t.layout,quote.board,quote.remove,quote.destinations)
	_show_road()
	apply.disabled=not good
	var axes:="　·　%d × %d 格"%[_rectangle(anchor,landing).size.x,_rectangle(anchor,landing).size.y] if inking and drawer==0 else ""
	var billed:=int(quote.get("charge",0))
	details.text="准备放置 %d 件　·　收纳 %d 件"%[entries.size(),selected_ids.size()]+axes
	if empty:details.text="选好工具，试着布置一小片地方"
	if ignored>0:details.text+="　·　保留 %d 件"%ignored
	note.text="可用 %s 点"%t.points
	apply.text="确认布置" if billed==0 else "确认　%d 点"%billed
	finances.text="退出不扣点数。石板和装饰优先从收纳取用。"
	if good:
		var area:float=quote.area
		finances.text="取用库存 %d 件　·　花费 %d 点　·　剩余 %d 点"%[quote.reused,billed,t.points-billed]
		if quote.get("loam",0)>0:finances.text+="　·　泥土 ×%d"%quote.loam
		if area>0.:finances.text+="　·　腾出 %.2f ㎡"%area
	elif not empty:
		finances.text=quote.message
		if inking:finances.text+="　松手取消这一笔。"
	finances.add_theme_color_override("font_color",U.MUTED if empty or good else U.DANGER)
	_rebuild_preview(entries)
	if quote.has("at"):
		world._tile_layer(stamp,[B.world(quote.at)+Vector3.UP*.366],Color("#FF5538",.904),Vector3(.55,.069,.55),true)

func _show_road() -> void:
	warning.text=roads.message()
	warning.get_parent().visible=warning.text!=""

func road_update() -> void:
	roads.step()
	if roads.updated:_show_road()

func _reset_visible() -> void:
	for node in ghost_hidden:
		if is_instance_valid(node):node.show()
	ghost_hidden.clear()
	for node in suppressed:
		if is_instance_valid(node):node.show()
	suppressed.clear()

func _rebuild_preview(entries:Array) -> void:
	var digest:=str(selected_ids)
	if ghost_digest!=digest:
		ghost_digest=digest
		_reset_visible()
		world._clear(applied)
		var paths:=false
		for id in selected_ids:
			var kind:String=t.layout.pieces[id].kind
			if kind in ["tile","fence"]:paths=true
			var node=world.sites.get(id,world._bed_nodes.get(id))
			if is_instance_valid(node):node.hide();ghost_hidden.append(node)
		if paths:
			for child in world.decor.get_children():
				var asset:String=child.get_meta("source_asset","")
				if asset=="fence" or asset.begins_with("tile"):
					child.hide()
					suppressed.append(child)
			var groups:={}
			for id in t.layout.pieces:
				var v:Dictionary=t.layout.pieces[id]
				if v.zone!=world.zone or v.kind not in ["tile","fence"] or id in selected_ids:continue
				world._make_piece(id,v,groups)
			for key in groups:world._instances(applied,key,groups[key])
	world._clear(stamp)
	var objects:={}
	var pads:=[]
	for data:Dictionary in entries:
		var model:String=data.kind
		var pose:Transform3D=world._placement(data)
		if data.kind=="tile":model+="%d"%posmod(hash(Vector2i(data.x,data.y)),4)
		if not model in objects:objects[model]=[]
		objects[model].append(pose)
		pads.append(pose.origin+Vector3.UP*.091)
		if data.kind=="lantern":
			var lamp:=OmniLight3D.new()
			lamp.omni_range=5.17
			lamp.light_color=Color("#ffda9d")
			lamp.light_energy=.99 if world._daytime>=0 or t.minute>=1080 else .0
			lamp.position=pose.origin+Vector3.UP*1.92
			stamp.add_child(lamp)
	for model in objects:
		if model=="lantern":
			for at:Transform3D in objects[model]:
				var lamp:Node3D=world.art.spawn(stamp,model)
				lamp.transform=at
		else:world._instances(stamp,model,objects[model])
	var tone:=Color(.25,1.,.586,.215) if quote.get("ok",false) else Color(.96,.29,.164,.397)
	world._tile_layer(stamp,pads,tone,Vector3(.47,.012,.47),true)
	var stored:=[]
	for id in selected_ids:
		var box:=B.bounds(t.layout.pieces[id])
		for x in range(box.position.x,box.end.x):
			for z in range(box.position.y,box.end.y):
				var p:=Vector2i(x,z)
				if not p in queued:stored.append(B.world(p)+Vector3.UP*.031)
	world._tile_layer(stamp,stored,Color(1.,.738,.219,.238),Vector3(.417,.011,.417))

func _hover(cell:Vector2i) -> void:
	if cell==hover_point:return
	hover_point=cell
	world._clear(selection)
	if not t.layout.in_bounds(world.zone,cell):return
	var at:=B.world(cell)+Vector3.UP*.22
	world._tile_layer(selection,[at],Color(1.,.9,.551,.74),Vector3(.493,.016,.493),true)

func event(e:InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE:
				if inking:_rollback_stroke()
				else:cancel()
			KEY_Z:_step(1 if e.shift_pressed else -1)
			KEY_Y:_step(1)
			KEY_ENTER,KEY_KP_ENTER:commit()
			KEY_N:_night()
			KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6:_select(e.keycode-KEY_1)
			_:return
	elif e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_LEFT:
			if e.pressed:
				anchor=_cell(e.position)
				inking=true
				landing=NONE
				_edit(anchor)
			elif inking:
				_edit(_cell(e.position))
				var valid:bool=quote.get("ok",false)
				var error:=str(quote.get("message",""))
				var state=_live_state()
				if valid and (state.pack!=selected_ids or state.draw!=queued):
					history.resize(cursor+1)
					history.append({"pack":selected_ids.duplicate(),"draw":queued.duplicate(),"ignored":ignored})
					cursor=history.size()-1
				_rollback_stroke()
				if not valid and error!="":
					finances.text=error+"　已撤回这笔操作。"
					finances.add_theme_color_override("font_color",U.DANGER)
		elif e.button_index in [MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE]:
			pan=e.pressed
			if pan:_rollback_stroke()
		elif e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]:world.zoom(-1.4 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1.4)
	elif e is InputEventMouseMotion:
		if pan and e.button_mask&(MOUSE_BUTTON_MASK_RIGHT|MOUSE_BUTTON_MASK_MIDDLE):world.pan(-e.relative*world.camera.size/h.root.size.y)
		elif inking and e.button_mask&MOUSE_BUTTON_MASK_LEFT:_edit(_cell(e.position))
		elif inking:_rollback_stroke()
		else:_hover(_cell(e.position))
	else:return
	h.get_viewport().set_input_as_handled()

func _end() -> void:
	_reset_visible()
	world._replace(guide)
	world._daytime=-1.
	world._last_time_sample=-500.
	world._aim_pitch=camera_before[2]
	world._aim_yaw=camera_before[3]
	h.context.remove_child(controls)
	controls.queue_free()
	h._controller=null
	h.mode=""
	h.normal.show()
	h.overlay.show()
	h._area_buttons()
	h.refresh()

func commit() -> void:
	if apply.disabled or inking:return
	var result:=t.renovate({},selected_ids,queued.values())
	if not result.ok:_invalid(result.message);return
	_end()
	h.handle(result)
	world.update_layout()
	h._save_now()

func cancel() -> void:
	_end()
	world.focus(camera_before[0],camera_before[1])
