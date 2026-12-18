extends RefCounted

const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const Town=preload("res://scripts/settlement/Town.gd")
var h
var t:Town
var land
var draft:Dictionary={}
var first:Dictionary={}
var identity:=""
var command:=""
var validation:Dictionary={}
var check:Label
var costs:Label
var soil:Label
var metrics:Label
var instructions:Label
var confirm:Button
var terrain:Button
var dusk:Button
var survey:Button
var reinforce:Button
var right:=false
var moving:=false
var switch_places:Button
var paired:Dictionary={}
var swapping:=""
var candidate:=""
var soil_mode:=false
var pivot:=Vector3.ZERO
var inspect_panel:PanelContainer
var inspect_name:Label
var inspect_reason:Label
var pinned:=true
var previous_zone:=""
var saved_camera:=[]
var extra:Label
var release:Button
var controls:Control
var finder:=preload("res://scripts/settlement/FarmSurvey.gd").new()
var planting:PanelContainer
var change:Button
var use_stock:Button
var order_fill:Button
var methods:HBoxContainer
var adaptive:Button
var full_frames:Button
var batch_frames:Button
const Farm=preload("res://scripts/settlement/Cropland.gd")
var enclose:Button
var tap_hint:Button
var look_ahead:=false
var estimate:Label
var armed:=false
var anchor:=Vector2i.ZERO
var initial:Dictionary={}
var pointer:=Vector2i.ZERO
var resize_area:VBoxContainer
var sizing:Array[Label]=[]
var size_choice:=Vector2i(2,2)
var roads:=preload("res://scripts/settlement/RoadAudit.gd").new()
var warning:Label
var ruler:=preload("res://scripts/settlement/ui/PlotRuler.gd").new()
var condition:PanelContainer
var measurements:PanelContainer
var head:Label
var hint:PanelContainer
const ZonePanel=preload("res://scripts/settlement/ui/ZonePanel.gd")
const ZRules=preload("res://scripts/settlement/ZoneRules.gd")
var zone_box:PanelContainer
var zone_estimate:Label
var zone_note:Label
var zone_result:Dictionary={}
var zone_key:Array=[]
var zone_worse:=false
var zone_flash:=0.

func enter(desk,op:String,id:String,data:Dictionary) -> void:
	h=desk
	t=h.t
	land=h.land
	command=op
	identity=id
	previous_zone=land.zone
	saved_camera=[land._target,land._zoom,land._aim_pitch,land._aim_yaw]
	first=data.duplicate()
	draft=data.duplicate()
	pivot=B.position(draft)
	right=false
	pinned=true
	moving=false
	soil_mode=draft.kind in ["spring","well","pier"]
	if draft.kind=="cropland":size_choice=Vector2i(draft.cols,draft.rows)
	h.close()
	h.mode="planning"
	h.normal.hide()
	h.overlay.hide()
	h.notices.hide()
	h._clear_hover()
	land.begin_plan(identity,draft)
	make_controls()
	refresh()

func make_controls() -> void:
	controls=U.full(h.context)
	var shade:=U.soft_edge(controls,Color(U.DARK,.51))
	shade.anchor_bottom=0.
	shade.offset_bottom=125
	var base:=U.soft_edge(controls,Color(U.DARK,.521))
	base.flip_v=true
	base.anchor_top=1.
	base.offset_top=-127
	ruler.setup(controls)
	var header:=U.row(controls,11)
	U.place(header,.0,.0,27,19,296,59)
	header.add_child(h.miniatures.card("ui_plot",64,true))
	var title:=U.col(header,1)
	title.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	head=U.label(title,C.name_of(draft.kind),24,U.CLOUD,true)
	U.shade_text(head,6,.74,2)
	U.shade_text(U.label(title,"营造选址" if command=="build" else ("搬迁设施" if command=="move" else "规划地块"),14,U.PAPER,true),4,.72,1)
	var top:=U.row(controls,10)
	U.place(top,.5,.0,-210,25,420,44)
	top.alignment=BoxContainer.ALIGNMENT_CENTER
	terrain=U.button(top,"地质   G",_soil_mode,U.SUN if soil_mode else U.PAPER,97,44,16)
	dusk=U.button(top,"夜景   N",_night,U.PAPER,97,44,16)
	U.button(top,"还原",_reset,U.PAPER,84,44,16)
	U.button(top,"取消",cancel,U.GLASS,84,44,16)
	var road_panel:=U.box(controls,U.GLASS,17,9,21)
	U.place(road_panel,.5,.0,-234,83,468,41)
	road_panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	warning=U.wrap(road_panel,"",14,U.SUN)
	warning.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	road_panel.hide()
	measurements=U.box(controls,Color(U.PAPER,.968),18,15,25,U.PAPER,8)
	U.place(measurements,.0,1.,24,-325,286,302)
	measurements.grow_vertical=Control.GROW_DIRECTION_BEGIN
	measurements.resized.connect(_align_card)
	measurements.custom_minimum_size=Vector2(286,302)
	# The first minimum of an unlaid-out wrapped label is one glyph wide.
	# Refit when the container knows the text's actual width.
	measurements.minimum_size_changed.connect(measurements.reset_size,CONNECT_DEFERRED)
	var side:=U.col(measurements,9)
	var heading:=U.row(side,7)
	heading.add_child(h.miniatures.card("ui_lens",39,true))
	U.label(heading,"现场勘测",19,U.INK,true,true)
	survey=U.button(heading,"换区",_switch,U.SOFT,68,35,15)
	survey.visible=t.achieved("well") and draft.kind not in C.STATIONS and draft.kind not in ["pier","bridge","well","spring","mine_station"]
	costs=U.wrap(side,"",16,U.TIDE)
	costs.add_theme_font_override("font",U.bold())
	metrics=U.wrap(side,"",15,U.INK)
	soil=U.wrap(side,"",14,U.MUTED)
	if command=="add" and draft.kind in ["cropland","soil"]:
		use_stock=U.button(side,"取用旧框",_supply.bind("reuse"),U.SOFT,0,38,15)
		order_fill=U.button(side,"随建订土",_supply.bind("order_fill"),U.SOFT,0,38,15)
	condition=U.box(side,U.MINT,12,9,15)
	check=U.wrap(condition,"",15,U.TIDE)
	check.add_theme_font_override("font",U.bold())
	reinforce=U.button(side,"安排地基加固",_reinforce,U.SUN,0,38,15)
	reinforce.hide()
	zone_box=U.box(side,U.SOFT,12,9,15)
	var zone_stack:=U.col(zone_box,4)
	zone_estimate=U.wrap(zone_stack,"",14,U.INK)
	zone_note=U.wrap(zone_stack,"",13,U.CINNAMON)
	zone_box.hide()
	switch_places=U.button(side,"预览互换",_swap,U.MINT,0,37,15)
	switch_places.hide()
	extra=U.wrap(side,"浅绿可用，金色留给入口。\n红色禁建，条纹地格可加固。",13,U.MUTED)
	inspect_panel=U.box(controls,U.GLASS,16,10,20,Color(U.PAPER,.35),5)
	U.place(inspect_panel,1.,0.,-281,21,255,84)
	inspect_panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var data_area:=U.col(inspect_panel,4)
	inspect_name=U.label(data_area,"",15,U.MINT,true)
	inspect_reason=U.wrap(data_area,"",14,U.CLOUD)
	inspect_panel.hide()
	var bottom:=U.row(controls,10)
	U.place(bottom,.5,1.,-268,-83,603,56)
	release=U.button(bottom,"跟随鼠标",_follow,U.PAPER,116,52,16)
	U.button(bottom,"旋转   R",rotate,U.PAPER,106,52,16)
	for k in 4:
		U.button(bottom,["←","↑","↓","→"][k],nudge.bind([Vector2i.LEFT,Vector2i.UP,Vector2i.DOWN,Vector2i.RIGHT][k]),U.GLASS,47,48,20)
	confirm=U.button(bottom,"确认",submit,U.SUN,159,54,18)
	hint=U.box(controls,U.GLASS,16,7,20)
	U.place(hint,.5,1.,-193,-132,453,38)
	hint.mouse_filter=Control.MOUSE_FILTER_IGNORE
	instructions=U.label(hint,"",15,U.PAPER,true)
	instructions.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	for copy:Label in [costs,metrics,soil,extra,check,zone_estimate,zone_note]:
		var width:=222. if copy==check else 246.
		copy.custom_minimum_size.x=width
		copy.size.x=width
	ruler.avoid=[top,header,measurements,inspect_panel,bottom,hint,road_panel]
	if command=="add" and draft.kind in ["cropland","soil"]:_field_controls()

func _field_controls() -> void:
	planting=U.box(controls,Color(U.PAPER,.97),12,9,22,U.PAPER,7)
	U.place(planting,1.,.5,-246,-101,222,135)
	var stack:=U.col(planting,7)
	change=U.button(stack,"切换为预制田框",_change_type,U.MINT,0,41)
	batch_frames=U.button(stack,"成排铺田框",_set_method.bind(Farm.FRAMES),U.CUSTARD,0,38,15)
	batch_frames.tooltip_text="保留预制田框外观，逐畦填土。可以拖出多行多列。"
	methods=U.row(stack,6)
	adaptive=U.button(methods,"按地面配框 M",_set_method.bind(Farm.MIXED),U.SOFT,110,38,14)
	full_frames=U.button(methods,"全田框",_set_method.bind(Farm.FRAMES),U.SOFT,73,38,14)
	adaptive.tooltip_text="每畦单独勘测。整畦为天然土时免填土，其他合格地面用预制田框。"
	full_frames.tooltip_text="即使是天然土也放置预制田框，每畦单独计费。"
	U.grow(adaptive)
	U.grow(full_frames)
	resize_area=U.col(stack,6)
	enclose=U.button(resize_area,"拖拽圈地　V",_arm,U.SUN,0,38,15)
	enclose.tooltip_text="从一个角拖到另一个角。也可按住 Shift 直接拉框。松开只预览。"
	for which in 2:
		var line:=U.row(resize_area,6)
		U.button(line,"−",_resize_field.bind(which,-1),U.SOFT,48,35,19)
		var text:=U.label(line,"",15,U.INK,true,true)
		text.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		U.button(line,"+",_resize_field.bind(which,1),U.SOFT,48,35,19)
		sizing.append(text)
	tap_hint=U.button(stack,"喷头范围　H",_look_ahead,U.SOFT,0,37,14)
	tap_hint.tooltip_text="假定可以在田角装好基础喷头，查看能完整覆盖哪些新田畦"
	estimate=U.wrap(stack,"",14,U.INK)
	estimate.hide()
	U.button(stack,"找另一处空地",_find_site,U.SOFT,0,37,14)
	ruler.avoid.append(planting)

func _look_ahead() -> void:
	if not is_instance_valid(tap_hint):return
	look_ahead=not look_ahead
	U.paint(tap_hint,U.TIDE if look_ahead else U.SOFT,14)
	refresh()

func _hint_taps(open:bool) -> void:
	tap_hint.text="收起喷头范围　H" if look_ahead else "喷头范围　H"
	estimate.visible=look_ahead
	var height:=(325 if open else 194)+(94 if look_ahead else 0)
	planting.offset_top=-height*.46
	planting.offset_bottom=planting.offset_top+height
	if not look_ahead:return
	var spread:=Town.Water.trial_sprayers(t.layout,validation)
	validation.taps=spread
	var text:="先找一块地基合格、通行无碍的空地。"
	if spread.usable:
		text="可达 %d / %d 畦"%[spread.covered.size(),spread.sites.size()]
		if spread.blocked>0:text+="，%d 处接口受阻。"%spread.blocked
		elif spread.covered.size()==spread.sites.size():text+="，整片可浇。"
		else:text+="，橙色在范围外。"
		text+="需接水和装喷头，实际出水受配额限制。"
	estimate.text=text

func _arm() -> void:
	if draft.kind!="cropland" or initial:return
	armed=not armed
	pinned=true
	if armed:land.focus(pivot-Vector3.RIGHT*1.12,maxf(land.camera.size,18.9))
	refresh()

func _start_box(at:Vector2) -> void:
	initial=draft.duplicate()
	anchor=B.cell(land.ground(at,0.))
	pointer=anchor
	moving=false
	pinned=true
	armed=false
	_draw_box(anchor)

func _draw_box(cell:Vector2i) -> void:
	pointer=cell
	var update:=Town.Cropland.enclose(initial.zone,anchor,cell,initial.turn)
	for prop in ["method","reuse","order_fill"]:
		if initial.has(prop):update[prop]=initial[prop]
	if draft==update and enclose.disabled:return
	draft=update
	size_choice=Vector2i(draft.cols,draft.rows)
	pivot=B.position(draft)
	refresh()

func _stop_box(undo:bool) -> void:
	if undo and initial:
		draft=initial.duplicate()
		size_choice=Vector2i(draft.cols,draft.rows)
		pivot=B.position(draft)
	initial.clear()
	armed=false
	refresh()

## _input still receives the release if a long drag crosses a UI control.
## Ending the drag over Confirm must never submit a construction job.
func capture_ruler(e:InputEvent) -> bool:
	if initial.is_empty():
		# Focus on the last button must not consume the four nudge keys.
		if e is InputEventKey and e.pressed and e.keycode in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]:
			event(e)
			return true
		return false
	if e is InputEventMouseMotion:
		if not e.button_mask&MOUSE_BUTTON_MASK_LEFT:_stop_box(true)
		else:
			_inspect(e.position)
			var cell:=B.cell(land.ground(e.position,0.))
			if cell!=pointer:_draw_box(cell)
	elif e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_LEFT and not e.pressed:
			var end:=B.cell(land.ground(e.position,0.))
			if end!=pointer:_draw_box(end)
			_stop_box(e.canceled)
		elif e.button_index==MOUSE_BUTTON_RIGHT and e.pressed:_stop_box(true)
	elif e is InputEventKey:
		if e.keycode==KEY_ESCAPE and e.pressed:_stop_box(true)
	else:return false
	return true

func _find_site() -> void:
	armed=false
	var option:=finder.find(t,draft)
	if option.is_empty():
		h.toast("这片区域没有其他合适的空地。试试旋转、缩小大田或换区。")
		return
	draft=option
	pivot=B.position(draft)
	pinned=true
	land.focus(pivot,maxf(11.43,B.footprint(draft).y*.7+4.))
	refresh()

func _resize_field(axis:int,by:int) -> void:
	if draft.kind!="cropland":return
	var value:=clampi(size_choice[axis]+by,1,4)
	if value==size_choice[axis]:return
	size_choice[axis]=value
	_set_field(true)

func _change_type() -> void:
	_set_field(draft.kind=="soil")

func _supply(flag:String) -> void:
	if command!="add" or draft.kind not in ["soil","cropland"]:return
	if draft.kind=="soil":
		size_choice=Vector2i.ONE
		draft=Farm.draft(draft.zone,Vector2i(draft.x,draft.y),1,1,draft.turn)
		draft.method=Farm.FRAMES
	draft[flag]=not draft.get(flag,false)
	pinned=true
	armed=false
	refresh()

func _materials(open:bool) -> void:
	var usage:Dictionary=validation.supply if open else Farm.supplies(t,draft,1)
	var reuse:bool=draft.get("reuse",false)
	var buy:bool=draft.get("order_fill",false)
	use_stock.visible=usage.available>0 or reuse
	order_fill.visible=usage.short>0 or buy
	if use_stock.visible:
		use_stock.text="已选旧框 %d 个　·　取消"%usage.used.size() if reuse else "取用旧框　·　收纳中 %d 个"%usage.available
		use_stock.tooltip_text="每个收纳的预制田框可少用 %d 份泥土，放回时只保留同田区的种植步骤。"%C.FRAME_LOAM
		U.paint(use_stock,U.TIDE if reuse else U.SOFT,14)
	if order_fill.visible:
		var amount:int=usage.short*C.SOIL_PRICE
		if buy:order_fill.text="补购 %d 袋　·　%d 点　取消"%[usage.short,amount]
		else:order_fill.text="补购泥土 %d 袋　·　%d 点"%[usage.short,amount]
		order_fill.tooltip_text="按 %d 点一袋补齐，每袋 %d 份。确认建造时才支付，撤销预览不扣点数。"%[C.SOIL_PRICE,C.FRAME_LOAM]
		U.paint(order_fill,U.TIDE if buy else U.CUSTARD,14)

func _set_method(style:String) -> void:
	if command!="add" or draft.kind not in ["soil","cropland"]:return
	var previous:String=draft.get("method",Farm.EARTH)
	if draft.kind=="soil":
		size_choice=Vector2i.ONE
		draft=Farm.draft(draft.zone,Vector2i(draft.x,draft.y),1,1,draft.turn)
	if previous==style:
		draft.erase("reuse")
		draft.erase("order_fill")
		draft.erase("method")
	else:draft.method=style
	armed=false
	pinned=true
	refresh()

func _set_field(ground:bool) -> void:
	if command!="add" or draft.kind not in ["soil","cropland"]:return
	armed=false
	var area:=draft.zone as String
	var face:=int(draft.turn)
	var old:=draft
	var method:String=draft.get("method",Farm.EARTH)
	draft=Town.Cropland.draft(area,Vector2i.ZERO,size_choice.x,size_choice.y,face) if ground else B.make("soil",area,Vector2i.ZERO,face)
	if ground and method!=Farm.EARTH:
		draft.method=method
		for prop in ["reuse","order_fill"]:
			if old.has(prop):draft[prop]=old[prop]
	var dims:=B.footprint(draft)
	draft.x=roundi(pivot.x*2.-dims.x*.5)
	draft.y=roundi(pivot.z*2.-dims.y*.5)
	pinned=true
	land.focus(pivot-Vector3.RIGHT*1.07,maxf(11.43,dims.y*.73+4.))
	refresh()

func _field_summary(box:Rect2i,fee:Dictionary) -> void:
	var open:bool=draft.kind=="cropland"
	var ground:bool=open or validation.get("site",{}).get("earth",false)
	var style:String=draft.get("method",Farm.EARTH)
	head.text="泥地大田" if ground else "预制田框"
	if style==Farm.MIXED:head.text="按地面配框"
	if style==Farm.FRAMES:head.text="成排铺田框"
	if is_instance_valid(planting):
		_materials(open)
		change.text="切换为预制田框" if open else "切换为泥地大田"
		if style!=Farm.EARTH:change.text="只铺单畦田框"
		change.tooltip_text="保留当前选址的中心和朝向"
		resize_area.visible=open
		batch_frames.visible=not open
		methods.visible=open
		adaptive.text="恢复泥地 M" if style==Farm.MIXED else "按地面配框 M"
		full_frames.text="改泥地" if style==Farm.FRAMES else "全田框"
		var last:String=methods.get_meta("scheme","")
		if last!=style:
			methods.set_meta("scheme",style)
			U.paint(adaptive,U.TIDE if style==Farm.MIXED else U.SOFT,14)
			U.paint(full_frames,U.TIDE if style==Farm.FRAMES else U.SOFT,14)
		planting.custom_minimum_size.y=0
		_hint_taps(open)
		var changed:=enclose.disabled!=(not initial.is_empty()) or (armed!=(enclose.text=="取消拉框　V"))
		enclose.disabled=(not initial.is_empty())
		enclose.text="正在圈地" if initial else ("取消拉框　V" if armed else "拖拽圈地　V")
		if changed:U.paint(enclose,U.TIDE if armed else U.SUN,15)
		for i in 2:
			sizing[i].text="%d "%size_choice[i]+("列" if i==0 else "行")
			sizing[i].get_parent().get_child(0).disabled=size_choice[i]<=1
			sizing[i].get_parent().get_child(2).disabled=size_choice[i]>=4
	if open:
		var bill:=PackedStringArray()
		if fee.get("wood",0)>0:bill.append("木料 ×%d　·　现有 %d"%[fee.wood,t.items.wood])
		if fee.get("loam",0)>0:bill.append("泥土 ×%d　·　现有 %d"%[fee.loam,t.items.loam])
		if fee.get("cost",0)>0:bill.append("补土 %d 点　·　现有 %d 点"%[fee.cost,t.points])
		if bill.is_empty():bill.append("旧框放回　·　免填土")
		costs.text="\n".join(bill)
		metrics.text="%d 畦　·　%d × %d 格　·　%.1f ㎡"%[validation.total,box.size.x,box.size.y,box.get_area()*.25]
		if validation.get("bed",{}).get("ok",false):
			var info:Dictionary=validation.bed
			metrics.text+="\n%s　·　合格 %d / %d 格"%[t.farm.region_name(info.group),validation.count-validation.bad.size(),validation.count]
		soil.text="天然泥地免填土。自动沿外缘布置木栅栏和可开合的田门。"
		if style==Farm.MIXED:
			soil.text="泥地 %d 畦　·　预制 %d 畦\n每畦单独检查，碰到铺装就配框。"%[validation.native,validation.frames]
		elif style==Farm.FRAMES:
			soil.text="整片铺预制田框。每畦填 %d 份泥土，原有铺装保留。"%C.FRAME_LOAM
		elif validation.get("frame_issue",0)>0:
			soil.text="有 %d 畦需填土。按 M 只给这些畦配框，其他畦保持泥地。"%validation.frame_issue
	elif fee.get("loam",0)>0:
		costs.text="泥土 ×%d　·　现有 %d"%[fee.loam,t.items.loam]
		soil.text="石板、岩基和加固地面都可填土。保留原来的铺装。"
	elif ground:
		costs.text="露地搬迁　·　免填土"
		soil.text="移到铺装上需要额外填 %d 份泥土。"%C.FRAME_LOAM
	else:
		costs.text="原框搬迁　·　不用重复填土"
	extra.text="G 查看地质　·　绿地可圈田，橙色需田框，红色禁建。"
	if validation.get("survey_ok",validation.ok):
		var future:=finder.overlap(t,draft)
		if future!="":extra.text="会占用"+future+"的推荐位置。将来可另选址或先移开田畦。"
		extra.add_theme_color_override("font_color",U.CINNAMON if future!="" else U.MUTED)
	else:extra.add_theme_color_override("font_color",U.MUTED)

func _switch() -> void:
	armed=false
	_unpair()
	land.cancel_plan()
	var next:="home" if land.zone=="north" else "north"
	var start:=Vector2i(32,4) if next=="home" else Vector2i(8,108)
	if draft.kind=="cropland":
		if next=="north" and t.layout.clearings:start=B.lot_origin(int(t.layout.clearings.back()))+Vector2i(4,5)
		if next=="home":start=Vector2i(-21,-3)
		draft.zone=next
		draft.x=start.x
		draft.y=start.y
	else:draft=B.make(draft.kind,next,start,draft.turn)
	if command=="build" and draft.kind in C.BLOCKS:
		var site:=t.city.candidate(t,draft.kind,next)
		if site.zone==next:
			site.turn=draft.turn
			draft=site
	if command=="add" and draft.kind in ["soil","cropland"]:
		var option:=finder.find(t,draft)
		if option:draft=option
	pivot=B.position(draft)
	land.begin_plan(identity,draft)
	pinned=true
	refresh()

func _follow() -> void:
	armed=false
	pinned=not pinned
	refresh()

func _soil_mode() -> void:
	soil_mode=not soil_mode
	U.paint(terrain,U.SUN if soil_mode else U.PAPER,16)
	refresh()

func _night() -> void:
	land._daytime=1210. if land._daytime<0. else -1.
	dusk.text="现在   N" if land._daytime>=0. else "夜景   N"
	U.paint(dusk,U.SUN if land._daytime>=0. else U.PAPER,16)

func _reset() -> void:
	armed=false
	_unpair()
	draft=first.duplicate()
	if draft.kind=="cropland":size_choice=Vector2i(draft.cols,draft.rows)
	pivot=B.position(draft)
	pinned=true
	land.begin_plan(identity,draft)
	refresh()

func _reinforce() -> void:
	var result:=t.reinforce(draft)
	if h.handle(result):
		_end()
		h.visit_ui("projects")

func summary_cost() -> Dictionary:
	if command=="build":return C.cost(C.BLOCKS[draft.kind] if draft.kind in C.BLOCKS else C.PROJECTS[draft.kind])
	if draft.kind=="cropland":return validation.price
	if draft.kind=="soil":return {"loam":int(validation.get("loam",0))}
	if command=="move":return {"cost":t.fee(identity,draft)}
	if draft.kind in C.TREES:return {"cost":C.FRUIT[C.TREES[draft.kind]].cost}
	return {"cost":int(C.DECOR.get(draft.kind,0))}

func _unpair() -> void:
	if swapping=="":return
	land.clear_swap()
	paired={}
	swapping=""

func _swap() -> void:
	if swapping!="":
		_unpair()
		refresh()
		return
	if candidate=="":return
	paired=t.Edit.swap(t.layout,identity,candidate,draft.turn)
	if paired.is_empty():return
	swapping=candidate
	draft=paired[identity].duplicate()
	pivot=B.position(draft)
	pinned=true
	land.show_swap(swapping,paired[swapping])
	refresh()

func refresh() -> void:
	if draft.is_empty():return
	if command=="move" and draft.kind=="soil" and draft.zone==B.HOME:
		var before:Dictionary=t.layout.pieces.get(identity,t.layout.stored.get(identity,{}))
		draft.by_location=not before.is_empty() and (draft.x!=before.x or draft.y!=before.y or before.zone!=B.HOME)
	validation=t.preview(identity,draft)
	var box:=B.bounds(draft)
	var rule:=B.profile(draft.kind)
	var fee:=summary_cost()
	var price:=C.pretty(fee)
	var days:=int(C.BLOCKS[draft.kind].work if draft.kind in C.BLOCKS else C.PROJECTS[draft.kind].work) if command=="build" else 0
	costs.text=price if price!="" else "免费调整"
	if days>0:costs.text+=("\n施工 %d 人班" if draft.kind in C.BLOCKS else "　·　%d 人班")%days
	metrics.text="占地 %d × %d 格　共 %.2f ㎡\n高差 %d cm　·　邻差 %d cm"%[box.size.x,box.size.y,box.get_area()*.25,validation.rise,validation.step]
	var place:=t.layout.geology(draft.zone,box.get_center())
	soil.text="%s　·　承载 %d 级　要求 %d 级"%[place,validation.grade,rule.grade]
	var err:=t.missing(fee)
	if B.has_door(draft.kind):metrics.text+="\n门前留空 %d 格　·　%s"%[B.apron(draft).size(),["朝南","朝西","朝北","朝东"][posmod(int(draft.turn)+(2 if draft.kind=="pier" else 0),4)]]
	if validation.get("bed",{}).get("ok",false):
		var bed:Dictionary=validation.bed
		if bed.group in B.BANKS:metrics.text+="\n"+t.farm.region_name(bed.group)+"　·　已有 %d 畦"%bed.count
		else:metrics.text+="\n%s · %d / %d 畦"%[t.farm.region_name(bed.group),bed.count+int(draft.kind=="soil"),bed.limit]
	if draft.kind in C.TREES:
		var paired_count:=0
		for key:String in t.orchard.active(t):
			if key==identity:continue
			var tree:Dictionary=t.layout.pieces[key]
			if tree.kind==draft.kind and tree.zone==draft.zone and B.position(tree).distance_to(B.position(draft))<=t.orchard.RANGE:paired_count+=1
		metrics.text+="\n树冠全景　·　6 米内同种 %d 株"%paired_count
		soil.text+="\n仅可栽在未铺装的天然土层。"
	if draft.kind in ["cropland","soil"]:_field_summary(box,fee)
	if draft.kind in C.STATIONS:soil.text+="\n整座须位于同一片"+t.districts.place_of(draft.kind)
	if draft.kind in ["spring","well"]:soil.text+="\n井心须覆盖 2 × 2 格淡水含水层"
	if not validation.ok:err=validation.message
	elif command=="move":
		var locked:=t.removal_issue(identity)
		if locked!="":err=locked
	candidate=""
	switch_places.visible=false
	roads.reset()
	if command=="move" and identity in t.layout.pieces and draft.kind not in ["tile","fence"]:
		if swapping!="":
			var paired_plan:=t.plan_edit(paired)
			err=str(paired_plan.message)
			if paired_plan.ok:roads.review(t.layout,paired_plan.board,paired_plan.remove,paired_plan.destinations)
			validation.ok=paired_plan.ok
			validation.message=err
			validation.bad.clear()
			validation.repair.clear()
			costs.text="互换共 %d 点"%paired_plan.get("charge",0)
			if paired_plan.get("loam",0)>0:costs.text+="　·　泥土 ×%d"%paired_plan.loam
			switch_places.text="取消互换"
			switch_places.visible=true
		elif not validation.ok:
			var other:=t.layout.item_at(draft.zone,box.get_center())
			if other not in ["","altar",identity] and t.layout.pieces[other].kind not in ["tile","fence"]:
				candidate=other
				switch_places.text="与"+C.name_of(t.layout.pieces[other].kind)+"互换位置"
				switch_places.visible=true
	if swapping=="" and err=="":
		if draft.kind=="cropland":
			if draft.zone=="north" and "shed" in t.layout.pieces:
				var sample:=Town.Edit._new_board(t.layout)
				sample.pieces.merge(validation.sites)
				roads.review(t.layout,sample,{},validation.sites)
		else:roads.single(t.layout,identity,draft)
	_show_road()
	check.text="位置合格，可以确认。" if err=="" else err
	if validation.ok and swapping=="" and (draft.kind in C.BLOCKS or draft.kind in ["dorm","camp","hall"]):
		var projected:=t.city.forecast(t,identity,draft)
		metrics.text+="\n预计安居 %d/%d　·　娱乐 %d/%d"%[projected.housed,projected.total,projected.covered,projected.total]
	_zone_feedback()
	if initial and err=="":check.text="位置合格，松开预览。"
	if swapping!="" and err=="":check.text="两处均可安放，费用合并结算。"
	check.add_theme_color_override("font_color",U.TIDE if err=="" else U.DANGER)
	condition.add_theme_stylebox_override("panel",U.frame(U.MINT if err=="" else U.BLUSH,12,9,15))
	ruler.measure(draft)
	if initial:ruler.origin(anchor)
	confirm.disabled=err!="" or (not initial.is_empty())
	confirm.text=("确认立项" if days>0 else "确认建造") if command=="build" else ("确认搬迁" if command=="move" else "确认放置")
	if command=="add" and draft.kind in C.TREES:confirm.text="确认栽下"
	if draft.kind=="cropland":
		confirm.text="确认圈田"
		if validation.frames>0:confirm.text="确认铺田框" if validation.native==0 else "确认混合建造"
		if validation.supply.cash>0:confirm.text="建造 %d 点"%validation.supply.cash
	if draft.kind=="soil" and command=="add":confirm.text="确认铺田框"
	if swapping!="":confirm.text="确认互换"
	var changes:=t.improvement(draft) if not validation.repair.is_empty() else {}
	reinforce.visible=changes.get("ok",false)
	if reinforce.visible:
		reinforce.text="加固　"+C.pretty(changes.cost)
		reinforce.tooltip_text="加固需 %d 人班，完工后请重新选址。"%changes.work
	release.text="跟随鼠标" if pinned else "固定位置"
	survey.text="北原" if draft.zone=="home" else "河湾"
	instructions.text="点击地面选点或拖动模型　·　右键拖动镜头" if pinned else "跟随中    ·    点击地面固定位置，再确认"
	if draft.kind=="cropland":
		if initial:instructions.text="松开预览　·　最多 4 × 4 畦　·　Esc 撤销拉框"
		elif armed:instructions.text="从田角按住左键拖出大田　·　松开只预览"
		elif pinned:instructions.text="左键移田　·　Shift 拖拽圈地　·　右键移镜头"
	land.draw_plan(draft,validation,soil_mode)
	ruler.project(land.camera)
	measurements.size=Vector2(286,302)
	_align_card()
	_inspect(h.get_viewport().get_mouse_position())

## Environmental feedback for the current footprint. Only re-queries the zone
## when the draft or its validity actually changes; invalid placements clear
## the stale numbers instead of keeping the last good forecast.
func _zone_feedback() -> void:
	var swap:=swapping!="" and not paired.is_empty()
	var active:=ZRules.is_scoring_kind(draft.kind) or ZRules.is_paving(draft.kind) or swap
	var key:=[t.rev,t.layout.revision,command,identity,draft.kind,draft.zone,draft.x,draft.y,draft.turn,validation.ok,swapping,paired.hash()]
	if zone_key==key:return
	zone_key=key
	zone_box.visible=active
	zone_worse=false
	zone_result={}
	zone_note.hide()
	zone_note.text=""
	zone_estimate.text=""
	if not active:return
	if not validation.ok:
		zone_estimate.text=ZonePanel.text_static("zone.preview_invalid",{},"落点无效，暂不计分。")
		return
	var changes:Dictionary=paired if swap else {identity if command=="move" else "":draft}
	var removed:Array=paired.keys() if swap else ([identity] if command=="move" else [])
	var maps:Array=[draft.zone]
	for id:String in removed:
		if id in t.layout.pieces:
			var source:String=t.layout.pieces[id].zone
			if source not in maps:maps.append(source)
	var lines:=PackedStringArray()
	var losses:=PackedStringArray()
	var deltas:={}
	for zone:String in maps:
		var before:=t.city.zone_snapshot(t,zone)
		var after:=t.city.zone_preview(t,zone,changes,removed)
		var happy:=int(after.happiness)-int(before.happiness)
		var comfort:=int(after.comfort)-int(before.comfort)
		deltas[zone]={"happiness":happy,"comfort":comfort}
		var area:=ZonePanel.zone_name_static(zone)
		var left:=ZonePanel.text_static("zone.preview_happy",{"value":ZonePanel.signed(happy)},"幸福 "+ZonePanel.signed(happy))
		var right_label:=ZonePanel.text_static("zone.preview_comfort",{"value":ZonePanel.signed(comfort)},"舒适 "+ZonePanel.signed(comfort))
		lines.append(area+"　"+left+"　"+right_label)
		if happy<0 or comfort<0:
			var reason:="设施加成减少"
			if after.raw_noise>before.raw_noise and after.net_pollution>before.net_pollution:reason="噪音和净污染上升"
			elif after.raw_noise>before.raw_noise:reason="噪音上升"
			elif after.net_pollution>before.net_pollution:reason="净污染上升"
			losses.append(area+" · "+reason)
	zone_worse=not losses.is_empty()
	zone_result={"lines":Array(lines),"worse":zone_worse,"zone":draft.zone,"deltas":deltas}
	zone_estimate.text="\n".join(lines)
	if zone_worse:zone_note.text="\n".join(losses)
	elif command=="build":zone_note.text=ZonePanel.text_static("zone.preview_pending",{},"按竣工效果估算。")
	zone_note.visible=zone_note.text!=""

func _align_card() -> void:
	measurements.position.y=h.root.size.y-23.-measurements.size.y

func _show_road() -> void:
	warning.text=roads.message()
	warning.get_parent().visible=warning.text!=""

func road_update() -> void:
	ruler.project(land.camera)
	roads.step()
	if roads.updated:_show_road()

func _inspect(pos:Vector2) -> void:
	var p:=B.cell(land.ground(pos,0.0))
	var data:Dictionary=validation.get("bad",{})
	var valid:=t.layout.in_bounds(land.zone,p)
	inspect_panel.visible=valid and (soil_mode or p in data or validation.get("network",{}).get("point",null)==p)
	if not inspect_panel.visible:return
	var ground:=t.layout.geology(land.zone,p)
	var grade:=t.layout.grade(land.zone,p)
	inspect_name.text="%s    /    %d 级    ·    (%d, %d)"%[ground,grade,p.x,p.y]
	var why:=str(data.get(p,""))
	if why=="" and validation.get("network",{}).get("point",null)==p:why=validation.message
	if why=="":
		var id:=t.layout.item_at(land.zone,p)
		if id!="" and id!=identity:why=C.name_of(t.layout.pieces[id].kind)+" · "
		why+="地面高程 %d 厘米"%t.layout.elevation(land.zone,p)
		if draft.kind in ["soil","cropland"]:
			var info:=t.layout.tilth_issue(land.zone,p)
			why+=" · "+("天然泥地" if info=="" else info)
		if not t.layout.open_zone(land.zone,p):why+=" · 未开垦"
	inspect_reason.text=why
	inspect_reason.add_theme_color_override("font_color",U.SUN if p in data else U.CLOUD)

func _at(pos:Vector2) -> void:
	var point:=B.cell(land.ground(pos,0.0))
	var dims:=B.footprint(draft)
	var top_left:=point-Vector2i(floori(dims.x*.5),floori(dims.y*.5))
	if draft.x==top_left.x and draft.y==top_left.y:return
	_unpair()
	draft.x=top_left.x
	draft.y=top_left.y
	pivot=B.position(draft)
	refresh()

func nudge(direction:Vector2i) -> void:
	_unpair()
	pinned=true
	draft.x+=direction.x
	draft.y+=direction.y
	pivot+=Vector3(direction.x,0,direction.y)*.5
	refresh()

func rotate() -> void:
	_unpair()
	var center:=pivot
	draft.turn=posmod(int(draft.turn)+1,4)
	var dims:=B.footprint(draft)
	draft.x=roundi(center.x*2-dims.x*.5)
	draft.y=roundi(center.z*2-dims.y*.5)
	refresh()

func event(e:InputEvent) -> void:
	if e is InputEventKey and e.pressed:
		match e.keycode:
			KEY_R:rotate()
			KEY_M:
				if not e.echo:_set_method(Farm.MIXED)
			KEY_H:
				if not e.echo:_look_ahead()
			KEY_V:
				if not e.echo:_arm()
			KEY_ESCAPE:
				if armed:_arm()
				else:cancel()
			KEY_ENTER,KEY_KP_ENTER:submit()
			KEY_UP:nudge(Vector2i.UP)
			KEY_DOWN:nudge(Vector2i.DOWN)
			KEY_LEFT:nudge(Vector2i.LEFT)
			KEY_RIGHT:nudge(Vector2i.RIGHT)
			KEY_G:_soil_mode()
			KEY_N:_night()
			_:return
	elif e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_LEFT:
			if e.pressed and draft.kind=="cropland" and (armed or e.shift_pressed):
				_start_box(e.position)
				h.get_viewport().set_input_as_handled()
				return
			moving=e.pressed
			if e.pressed:
				pinned=true
				_at(e.position)
				refresh()
		elif e.button_index in [MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE]:right=e.pressed
		elif e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP]:land.zoom(-1.2 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1.2)
	elif e is InputEventMouseMotion:
		_inspect(e.position)
		if right and e.button_mask&(MOUSE_BUTTON_MASK_RIGHT|MOUSE_BUTTON_MASK_MIDDLE):
			land.pan(-e.relative*land.camera.size/h.root.size.y)
			land.draw_plan(draft,validation,soil_mode)
		elif (moving and e.button_mask&MOUSE_BUTTON_MASK_LEFT) or not pinned:_at(e.position)
	else:return
	h.get_viewport().set_input_as_handled()

func _end() -> void:
	land.cancel_plan()
	if is_instance_valid(controls):
		h.context.remove_child(controls)
		controls.queue_free()
	h.mode=""
	h.normal.show()
	h.overlay.show()
	h._area_buttons()
	h.refresh()
	h._controller=null

func cancel() -> void:
	_end()
	if previous_zone!=land.zone:land.switch_zone(previous_zone)
	land._set_shot(saved_camera[0],saved_camera[1],saved_camera[2],saved_camera[3])
	h._area_buttons()

func submit() -> void:
	var style:String=validation.get("pattern","")
	var used:Array=validation.get("supply",{}).get("used",[])
	var price:Dictionary=validation.get("price",{})
	refresh()
	if confirm.disabled:return
	if draft.kind=="cropland" and (style!=validation.pattern or price!=validation.price or used!=validation.supply.used):
		h.toast("地面或材料用量有变化，请核对后再确认。")
		return
	var result:Dictionary
	match command:
		"build":
			result=t.build(draft.kind if draft.kind in C.BLOCKS else identity,draft)
			if result.ok:identity=result.target
		"move":result=t.renovate(paired) if swapping!="" else t.move(identity,draft)
		_:result=t.decorate(draft)
	if h.handle(result):
		_end()
		land.update_layout()
		var size:=maxf(12.62,B.footprint(draft).y*.69+3.) if draft.kind=="cropland" else 12.62
		if draft.kind=="cropland":h.target_group=validation.group
		elif draft.kind=="soil" and validation.get("bed",{}).get("ok",false):h.target_group=validation.bed.group
		land.focus(B.position(draft),size)
		h._save_now()
		if command=="build" and identity in t.projects:h.visit_ui("projects",{"focus":identity})
