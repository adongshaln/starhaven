extends RefCounted
## Designer for the actual next irrigation run. Tapping a takeoff tests its
## catchment and the whole shared supply without consuming ore or time.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const F=preload("res://scripts/settlement/Fields.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const S=preload("res://scripts/settlement/School.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const W=preload("res://scripts/settlement/WaterGrid.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const Room=preload("res://scripts/settlement/view/Wintergarden.gd")
const Terr=preload("res://scripts/settlement/view/Terrace.gd")
const BLUE:=Color("#2bccea")
const ORANGE:=Color("#ffb955")
const TIDE:=Color("#80f7be")
const RED:=Color("#e96655")
var h
var t:Town
var land
var room:Room
var controls:Control
var header:Label
var summary:Label
var resources:Label
var outline:Label
var affected:Label
var class_state:Label
var explain:Label
var wire:Node3D
var rotator:Button
var doubles:Button
var apply:Button
var chosen:HBoxContainer
var change_prev:Button
var change_next:Button
var prior:=[]
var start_zone:=""
var index:=0
var vertical:=false
var region:=""
var type:=""
var device:=-1
var date:=1
var quantity:=1
var quote:Dictionary={}
var targets:=[]
var district:=[]
var hidden:=[]
var block:=""
var active_plan:={}

func enter(desk,g:String,job:String,adjust:=-1) -> void:
	h=desk
	land=h.land
	t=h.t
	device=adjust
	type=job
	start_zone=land.zone
	prior=[land._target,land._zoom,land._aim_pitch,land._aim_yaw]
	for group in t.farm.groups():
		if group=="loan" or W.slots(group,type,false).is_empty():continue
		if group=="glass" and not t.active("glasshouse"):continue
		district.append(group)
	if district.is_empty() or t.eligible_teacher()!="":
		h._controller=null
		h.toast(t.eligible_teacher() if t.eligible_teacher()!="" else "请先开垦适合这套设备的田区。")
		return
	region=g if g in district else district[0]
	if device>=0:
		var u:Dictionary=t.farm.sprinklers[device]
		vertical=u.get("vertical",false)
		if region==u.group:
			var all:=W.slots(region,type,vertical)
			index=maxi(0,all.find(Vector2i(u.x,u.y)))
			if not u.get("stored",false) and all.size()>1:index=(index+1)%all.size()
	date=t.day+1 if device>=0 else S.next_slot(t).x+1
	h.close()
	h.mode="planning"
	h.normal.hide()
	h.overlay.hide()
	h.notices.hide()
	_setup()
	_visit()

func _setup() -> void:
	controls=U.full(h.context)
	var strip:=U.box(controls,U.DARK,14,10,16,Color(1.,1.,.89,.24),5)
	U.place(strip,.5,0.,-307,18,614,60)
	var row:=U.row(strip,8)
	U.label(row,"水利规划",19,U.PAPER,true)
	change_prev=U.button(row,"‹",_district.bind(-1),U.TIDE,45,39,20)
	header=U.label(row,"",16,U.CLOUD,true,true)
	header.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	change_next=U.button(row,"›",_district.bind(1),U.TIDE,45,39,20)
	change_next.disabled=district.size()==1
	change_prev.disabled=district.size()==1
	U.button(row,"返回",cancel,U.TIDE,82)
	var pane:=U.box(controls,U.PAPER,15,14,18,U.LINE,6)
	U.place(pane,.0,.5,18,-243,286,486)
	var stack:=U.col(pane,8)
	var tool:=U.row(stack,8)
	tool.add_child(h._preview(type,67))
	var left:=U.col(tool,2,true)
	U.label(left,C.name_of(type),19,U.IRIS,true)
	U.label(left,"水利 %d 级　·　%s"%[W.RANK[type],"移装" if device>=0 else "安装"],14,U.MUTED)
	resources=U.wrap(stack,"",15,U.INK)
	var buttons:=U.row(stack,7)
	rotator=U.button(buttons,"转向  R",_rotate,U.SOFT,88,36)
	rotator.visible=type=="spray8"
	doubles=U.button(buttons,"同时安装两套",_double,U.MINT,169,36)
	doubles.visible=type=="spray4" and device<0
	U.line(stack)
	summary=U.wrap(stack,"",16,U.IRIS)
	summary.add_theme_font_override("font",U.bold())
	affected=U.wrap(stack,"",14,U.INK)
	outline=U.wrap(stack,"",14,U.MUTED)
	U.spacer(stack)
	U.line(stack)
	class_state=U.wrap(stack,"",14,U.MUTED)
	explain=U.wrap(stack,"",14,U.MUTED)
	var bar:=U.box(controls,U.PAPER,11,10,16,U.LINE,6)
	U.place(bar,.5,1.,-278,-90,647,67)
	var a:=U.row(bar)
	U.label(a,"接口",15,U.IRIS,true)
	chosen=U.row(a,7,true)
	apply=U.button(a,"选择安装班",commit,U.IRIS,149,46,16)
	var hint:=U.box(controls,Color(U.DARK,.96),12,9,13)
	U.place(hint,.5,1.,-208,-141,518,40)
	var labels:=U.row(hint,12)
	for item:Array in [[TIDE,"新增供水"],[BLUE,"原有覆盖"],[ORANGE,"重复覆盖"],[RED,"失去供水"]]:
		U.grow(U.label(labels,"■  "+item[1],14,item[0],true))
	hint.mouse_filter=Control.MOUSE_FILTER_IGNORE

func _district(d:int) -> void:
	var pos:=posmod(district.find(region)+d,district.size())
	region=district[pos]
	index=0
	quantity=1
	_visit()

func _visit() -> void:
	_hide_art()
	if is_instance_valid(room):
		room.close()
		room=null
	var zone:="north" if region.begins_with("n") else "home"
	if region=="glass":zone=land.content_zone("glasshouse")
	if land.zone!=zone:land.switch_zone(zone)
	if region=="glass":
		room=Room.new()
		room.open(land,true)
		land._set_shot(Vector3(-1.91,.928,-.016),13.312,1.001,-.049,true)
	else:
		var origin:=W.center(W.unit(region,"spray4",Vector2i.ZERO,false,t.day))
		if region=="garden":
			origin+=Vector3(1.524,0.,1.48)
			land._set_shot(origin+Vector3(-2.38,.21,.4),13.56,1.18,-.061,true)
		else:
			origin+=Vector3(3.,.0,3.) if region in B.BANKS else Vector3(3.5,.0,3.5)
			land._set_shot(origin+Vector3(-3.792,.278,.61),20.14,1.191,-.038,true)
	_check()

func _rotate() -> void:
	if type!="spray8":return
	vertical=not vertical
	_check()

func _double() -> void:
	if type!="spray4" or device>=0:return
	quantity=3-quantity
	_check()

func _slot(i:int) -> void:
	index=i
	_check()

func _check() -> void:
	_hide_art()
	var where:=W.slots(region,type,vertical)
	index=clampi(index,0,where.size()-1)
	doubles.visible=type=="spray4" and device<0 and where.size()>1
	doubles.text="同时安装两套" if quantity==1 else "同一班装两套  ✓"
	U.paint(doubles,U.MINT if quantity==1 else U.IRIS)
	rotator.text="转为横向  R" if vertical else "转为纵向  R"
	header.text=F.region_name(region)
	U.remove_all(chosen)
	for i in where.size():
		var label:String=["西北","东北","西南","东南"][i]
		if where.size()==2:label=(["西侧","东侧"] if vertical else ["北侧","南侧"])[i]
		elif where.size()==1:label="中央接口"
		var btn:=U.button(chosen,str(i+1)+" "+label,_slot.bind(i),U.IRIS if i==index else U.SOFT,85,45,15)
		btn.focus_mode=Control.FOCUS_NONE
	block=""
	active_plan={"group":region,"job":type,"index":index,"vertical":vertical,"count":quantity,"day":date-1}
	quote=t.rewire(device,region,index,vertical) if device>=0 else t.spray_plan(active_plan,true)
	var error:=""
	if not quote.ok:error=quote.message
	elif device<0:
		if not t.active("smeltery"):error="请先建好冶炼房"
		elif t.staff.best("水利")<W.RANK[type]:error="还需水利 %d 级。上课或亲手为干田浇水可以积累经验。"%W.RANK[type]
		elif type!="spray4" and t.staff.best("机械")<W.RANK[type]-1:error="还需机械 %d 级"%(W.RANK[type]-1)
		elif type=="spray16" and t.sea.trips==0:error="还需完成首次出航"
		else:error=quote.budget
	if not t.farm.beds(t,region) and region.begins_with("n"):
		block="canal" if region not in t.farm.irrigated else "intake"
	var target:=W.unit(region,type,where[index],vertical,date)
	var projected:=t.farm.sprinklers.duplicate()
	if device>=0:projected[device]=target
	else:projected.append(target)
	var forecast:Dictionary=quote.report if quote.ok else W.difference(t,t.farm.sprinklers,projected,region,date)
	var design:Dictionary=forecast.dry
	var shown:Array=design.groups.get(region,[])
	var relevant:=t.farm.members(region)
	var overlap:=0
	for id in design.overlap:
		if id in relevant:overlap+=1
	var allocation:int=forecast.actual.groups.get(region,[]).size()
	var grid:=region if region.begins_with("n") else "garden"
	var supply:=t.farm.network_capacity(t,region)
	var used:int=design.usage.get(grid,0)
	var cost:=C.pretty(quote.get("cost",C.cost(C.TRANSFORM[type])))
	resources.text="移装免费，次晨生效。" if device>=0 else ("工料　"+cost)
	if quote.ok and quote.stow.size()>0:resources.text+="\n另收回 %d 套旧设备"%quote.stow.size()
	summary.text="晴天覆盖    %d / %d 畦"%[shown.size(),relevant.size()]
	affected.text="新增 %d　失去 %d　重叠 %d"%[forecast.affected.size(),forecast.lost.size(),overlap]
	if not quote.ok:
		summary.text="此处暂时无法接入"
		affected.text="查看下方原因，或切换接口"
	outline.text=("井水共用" if grid=="garden" else "支渠流量")+"　%d / %d"%[used,supply]
	if quote.ok:
		outline.text+="\n%s　%s　06:00\n喷头浇 %d 畦，作物缺水 %d 畦"%[C.date(date),C.WEATHER[t.forecast(date)],allocation,forecast.by_hand.size()]
		if forecast.shifts>0:outline.text+="\n按现有作物预计省 %d 班"%forecast.shifts
		if forecast.rain:outline.text+="\n露天有雨，预留给棚内。"
	class_state.text="移装后原址将空出。" if device>=0 else "水利最高 %d 级　·　机械最高 %d 级"%[t.staff.best("水利"),t.staff.best("机械")]
	explain.text=error if error!="" else ("点选接口，安装班收工后装好。" if device<0 else "今天浇过的水会保留。")
	explain.add_theme_color_override("font_color",U.DANGER if error!="" else U.IRIS)
	apply.disabled=not quote.ok or (device<0 and error!="" and quote.get("budget","")=="")
	apply.text="确认移装" if device>=0 else ("先排安装班" if error!="" and quote.ok else "选择安装班")
	if block!="" and t.active("well"):
		apply.text="建设"+C.name_of(block)
		apply.disabled=false
	_paint(where,forecast,target)

func _hide_art() -> void:
	for node in hidden:
		if is_instance_valid(node):node.show()
	hidden.clear()
	if is_instance_valid(wire):land._replace(wire)
	wire=null

func _port(u:Dictionary) -> Vector3:
	return W.center(u) if u.group!="glass" else Vector3.ZERO

func _draw_trace(a:Vector3,b:Vector3) -> void:
	var hops:=maxi(1,ceili(a.distance_to(b)/.279))
	var points:=[]
	for i in hops:points.append(a.lerp(b,i/float(hops))+Vector3.UP*.338)
	land._tile_layer(wire,points,Color(BLUE,.806),Vector3(.116,.061,.115),true)

func _paint(where:Array,report:Dictionary,proposed:Dictionary) -> void:
	wire=land._group(land.stage,"Pipes")
	targets.clear()
	var colors:={}
	var existing:Array=report.dry.groups.get(region,[])
	var label_size:=.314 if region in ["glass","garden"] else .454
	for id in t.farm.members(region):
		var at:Vector3=room.position_for(id) if region=="glass" else land.pos(id)
		var hue:=BLUE
		if id in report.lost:hue=RED
		elif id in report.dry.overlap:hue=ORANGE
		elif id in report.affected:hue=TIDE
		elif id not in existing:continue
		var size:=B.footprint(t.layout.pieces[id]) if region!="glass" else Vector2i(6,5)
		if not size in colors:colors[size]={}
		if not hue in colors[size]:colors[size][hue]=[]
		colors[size][hue].append(at+Vector3.UP*.306)
	for size:Vector2i in colors:
		for hue:Color in colors[size]:
			land._tile_layer(wire,colors[size][hue],Color(hue,.39),Vector3(size.x*.5-.148,.035,size.y*.5-.086),true)
	var going:Array=quote.get("remove",[])+quote.get("stow",[])
	if device>=0:going.append(t.farm.sprinklers[device])
	for pair:Array in land._sprinklers:
		if pair[1] in going and is_instance_valid(pair[0]):
			hidden.append(pair[0])
			pair[0].hide()
	if region=="glass" and is_instance_valid(room.machine) and device>=0:
		hidden.append(room.machine)
		room.machine.hide()
	for i in where.size():
		var at:=_port(W.unit(region,type,where[i],vertical,date))
		var tone:=Color("#FDE19A") if i==index else Color("#FFF8DF")
		var badge:=Terr.plaque(wire,str(i+1),at+Vector3.UP*(1.338 if i==index else .861),label_size*1.48,tone)
		badge.outline_size=21
		badge.no_depth_test=true
		badge.render_priority=71
		badge.outline_render_priority=70
		targets.append(at)
		if i!=index and not (quantity==2 and quote.ok and quote.units.size()==2 and at==_port(quote.units[1])):
			var body:=MeshInstance3D.new()
			var rim:=TorusMesh.new()
			rim.inner_radius=.181
			rim.outer_radius=.264
			rim.ring_segments=9
			rim.rings=20
			var mat:=StandardMaterial3D.new()
			mat.albedo_color=Color("#FFDE82")
			mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.no_depth_test=true
			rim.material=mat
			body.mesh=rim
			body.position=at+Vector3.UP*.27
			wire.add_child(body)
	var list:Array=quote.get("units",[proposed])
	for u:Dictionary in list:
		var at:=_port(u)
		var height:=0.
		if region!="glass":
			var below:=t.layout.item_at(land.zone,B.cell(at))
			if below in t.layout.pieces and t.layout.pieces[below].get("earth",false):height=.23
		var model:Node3D=land.art.spawn(wire,type,at+Vector3.UP*height)
		if vertical and type=="spray8":model.rotation.y=PI*.5
		for part:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
			part.transparency=.24
		var source:Vector3
		if B.local_group(region):
			source=land.pos("well") if t.active("well") else Vector3(-6.,0,-4.4)
			var row:=Vector3(at.x,0,-1.78)
			_draw_trace(source,row)
			_draw_trace(row,at)
		elif region=="glass":_draw_trace(Vector3(-4.25,0.,-1.931),at)
		else:
			source=B.world(B.lot_origin(int(region.substr(1))))+Vector3(1.67,0.,1.29)
			var row:=Vector3(at.x,0.,source.z)
			_draw_trace(source,row)
			_draw_trace(row,at)

func event(e:InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_R:_rotate()
			KEY_ESCAPE:cancel()
			KEY_LEFT,KEY_RIGHT:_slot(posmod(index+(1 if e.keycode==KEY_RIGHT else -1),targets.size()))
			KEY_ENTER,KEY_KP_ENTER:commit()
			KEY_1,KEY_2,KEY_3,KEY_4:
				if e.keycode-KEY_1<targets.size():_slot(e.keycode-KEY_1)
			_:return
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index==MOUSE_BUTTON_LEFT:
			var at:Vector3=land.ground(e.position,.467)
			var low:=9.99
			var found:=-1
			for i in targets.size():
				var distance:=at.distance_squared_to(targets[i])
				if distance<low:found=i;low=distance
			if found>=0:_slot(found)
		if e.button_index in [4,5]:land._zoom=clampf(land._zoom+(-.78 if e.button_index==4 else .78),8.,27.)
	else:return
	h.get_viewport().set_input_as_handled()

func _end() -> void:
	_hide_art()
	if is_instance_valid(room):room.close()
	if land.zone!=start_zone:land.switch_zone(start_zone)
	land._set_shot(prior[0],prior[1],prior[2],prior[3],true)
	h.context.remove_child(controls)
	controls.queue_free()
	h._controller=null
	h.close()

func commit() -> void:
	if apply.disabled:return
	if block!="":
		_end()
		h.visit_ui("module",{"id":block,"target":region if block=="canal" else ""})
		return
	if device>=0:
		var result:=t.rewire(device,region,index,vertical,true)
		if not result.ok:
			_check()
			return
		_end()
		h.handle(result)
		h.visit_ui("irrigation",{"group":region,"tab":1})
	else:
		_end()
		h.visit_ui("staff",active_plan)

func cancel() -> void:
	_end()
	h.visit_ui("irrigation",{"group":region,"tab":1 if device>=0 else 2})
