extends RefCounted

## Use the player's real town, paths and moved facilities as the map.
## Temporary framing is restored before a menu change, transfer or close.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const LINKS:=[
	["home","河湾小镇","ui_cottage","回到河湾，看看祭坛和菜园。"],
	["north","北原","tractor","查看二十四片地块，管理开垦、农机和渠系。"],
	["mines","山脚矿道","ui_copper","下矿采集、运回矿石和安排冶炼。"],
	["sea","码头与航图","ui_boat","选择下一座岛，安排同行和留守。"],
	["lessons","学园公开课","ui_lessons","试答课题、准备教案和安排教学委托。"],
	["club","放学活动室","evening_chime","看看布置好的角落，晚上一起围桌。"],
	["street","旧街区","ui_atlas","去住宅、商业街和学园，寄明信片或送包裹。"]
]
var h
var t:Town
var w
var last:=[]
var pins:=[]
var view:Control
var markers:Control
var previous_size:=Vector2.ZERO
var zone:=""
var instruction:Label
var toggle:Button

func open(host) -> void:
	h=host
	t=h.t
	w=h.land
	zone=w.zone
	pins.clear()
	last=[w._target,w._zoom,w._aim_pitch,w._aim_yaw]
	h.page_keys=key
	h.shade.color=Color(U.DARK,.129)
	h.modal_panel=U.box(h.shade,U.VOID,0,0,0)
	h.modal_panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	h.modal_panel.set_meta("dock","panorama")
	h.modal_panel.set_meta("dims",Vector2.ZERO)
	h._measure_panel()
	view=U.full(h.modal_panel)
	var wash:=U.soft_edge(view,Color(U.DARK,.641))
	wash.anchor_bottom=0.
	wash.offset_bottom=145
	var fade:=U.soft_edge(view,Color(U.DARK,.956))
	fade.flip_v=true
	fade.anchor_top=1.
	fade.offset_top=-248
	var head:=U.row(view,13)
	head.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	head.offset_left=32
	head.offset_right=-32
	head.offset_top=17
	head.offset_bottom=81
	if not h.history.is_empty():U.button(head,"返回",h.back,U.PAPER,69,41)
	head.add_child(h.miniatures.card("ui_atlas",65,true))
	var title:=U.col(head,2,true)
	title.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	U.shade_text(U.label(title,"北原地块" if zone=="north" else "河湾导览",24,U.CLOUD,true),5,.74,2)
	instruction=U.label(title,"已开垦 %d / 24　·　点地块查看详情"%t.layout.clearings.size() if zone=="north" else "点地标前往，也可以从下方选目的地。",15,U.CLOUD,true)
	U.shade_text(instruction,4,.67,2)
	toggle=U.button(head,"隐藏标记",_toggle,U.PAPER,108,43,15)
	for item in [["field","农田作业"],["grove","四季果园"],["market","河湾集市"],["outline","地块整理"]]:
		U.button(head,item[1],h.visit_ui.bind(item[0]),U.GLASS,105,43,15)
	U.label_button(head,"×","关闭",h.close,U.PAPER,44,44,24)
	var destinations:=U.row(view,13)
	U.place(destinations,.5,1.,-547,-147,1094,118)
	for i in LINKS.size():
		var route:Array=LINKS[i]
		var btn:=U.hit(destinations,route[1],_travel.bind(route[0]),128,115,25,.061)
		U.grow(btn)
		var active:bool=zone==route[0]
		var ticket:=U.shape(btn,U.CUSTARD if active else Color(U.PAPER,.955),26,U.PAPER,5)
		var art:TextureRect=h.miniatures.card(route[2],73,true)
		ticket.add_child(art)
		U.middle(art,73,73,0,-15)
		var number:=U.keycap(btn,str(i+1))
		U.place(number,.0,.0,7,7,26,27)
		var caption:=U.centered(btn,route[1],16,U.INK)
		U.place(caption,.5,1.,-63,-38,126,29)
		btn.tooltip_text=route[3]
	markers=U.full(view)
	if zone=="north":
		_info()
		for i in 24:_plot(i)
	elif zone=="home":_town()
	else:toggle.hide()
	_frame()
	project()

func _info() -> void:
	var note:=U.col(view,10)
	U.place(note,.0,.5,31,-151,168,236)
	var guide:=U.col(U.box(note,U.GLASS,15,12,22),9)
	U.label(guide,"地块图例",17,U.CLOUD,true)
	for item in [["已开垦",U.PAPER],["可申请",U.CUSTARD],["未通路",U.DARK],["施工中",U.MINT]]:
		var tag:=U.tag(guide,item[0],item[1],U.ink_on(item[1]),14)
		tag.get_parent().mouse_filter=Control.MOUSE_FILTER_IGNORE
	U.button(note,"北原六站",h.visit_ui.bind("districts"),U.SUN,0,42)
	U.button(note,"支渠与喷灌",h.visit_ui.bind("irrigation"),U.PAPER,0,42)
	var summary:=U.col(U.box(view,U.GLASS,15,12,22),6)
	U.place(summary.get_parent(),1.,.5,-211,-109,185,170)
	U.label(summary,"下一块地",17,U.CLOUD,true)
	U.wrap(summary,C.pretty(t.lot_cost()),15,U.SUN)
	U.wrap(summary,"已接支渠 %d / %d 片"%[t.farm.irrigated.size(),t.farm.connected_limit(t)],14,U.PAPER)
	U.button(summary,"农务共管",h.visit_ui.bind("office"),U.MINT,0,39)
	U.button(summary,"北原图册",h.visit_ui.bind("north"),U.PAPER,0,39)

func _toggle() -> void:
	markers.visible=not markers.visible
	toggle.text="隐藏标记" if markers.visible else "显示标记"

func _travel(id:String) -> void:
	if id in ["north","sea","mines","club","lessons"]:h.visit_ui(id)
	else:h.place_area(id)

func _frame() -> void:
	if zone=="north":
		w._set_shot(Vector3(0,.0,6.65),107.,.704,.0,true)
	elif zone=="home":
		w._set_shot(Vector3(4.31,.22,1.39),26.64,1.152,-.051,true)
	previous_size=h.root.size

func _plot(i:int) -> void:
	var open:bool=i in t.layout.clearings
	var issue:=t.lot_issue(i)
	var building:="field:"+str(i) in t.projects
	var name:=B.lot_name(i)
	var label:=name.get_slice(" ",1)
	var at:=B.world(B.lot_origin(i)+Vector2i(17,24))
	var button:=U.hit(markers,label,h.visit_ui.bind("lot",{"lot":i}),90,54,24,.074)
	var tag:=U.shape(button,U.MINT if building else U.PAPER if open else (U.CUSTARD if issue=="" else U.GLASS),22,Color(U.PAPER,.6),4)
	var letters:=U.centered(tag,label,16,U.INK if open or building or issue=="" else U.CLOUD)
	letters.offset_bottom=-21
	var text:=U.centered(tag,name.get_slice(" ",0),13,U.TIDE if open or building else (U.CINNAMON if issue=="" else U.PAPER))
	text.offset_top=19
	button.tooltip_text=name+"　·　"+("已开垦" if open else (issue if issue!="" else "可开垦"))
	pins.append([button,at,Vector2(45,27)])

func _town() -> void:
	for id:String in ["altar","hall","kitchen","well","pier","dorm","barn","mill","glasshouse","observatory","market_hall","smeltery","mine_station","hub","shed","compost","fruit_house","oven"]:
		if not id in t.layout.pieces:continue
		var piece:Dictionary=t.layout.pieces[id]
		if piece.zone!=zone:continue
		_pin(id,C.name_of(piece.kind),w.pos(id),"ui_altar" if id=="altar" else "ui_pin")
	for group:String in t.farm.groups():
		var members:=t.farm.members(group,true)
		for id:String in members:
			if id not in t.layout.pieces or t.layout.pieces[id].zone!=zone:continue
			_pin(id,t.farm.region_name(group),w.pos(id),"ui_seeds")
			break

func _pin(id:String,name:String,at:Vector3,icon:String) -> void:
	var width:=maxf(84.,name.length()*15.+37.)
	var button:=U.hit(markers,name,h.place_area.bind(zone,id),width,58,22,.098)
	var stripe:=U.shape(button,U.SUN if id=="altar" else U.PAPER,17,Color(U.CLOUD,.92),4)
	U.place(stripe,.5,.0,-width*.5,0,width,31)
	var title:=U.centered(stripe,name,14,U.INK)
	title.offset_left=12
	var sticker:TextureRect=h.miniatures.card(icon,38,true)
	button.add_child(sticker)
	U.place(sticker,.0,.0,-9,-6,38,38)
	var point:=U.shape(button,U.SUN if id=="altar" else U.IRIS,9,U.PAPER,3)
	U.place(point,.5,1.,-6,-12,12,12)
	var wire:=U.shape(button,U.PAPER,2)
	U.place(wire,.5,0.,-1,31,2,17)
	button.tooltip_text="前往"+name
	pins.append([button,at+Vector3.UP*.21,Vector2(width*.5,52)])

func project() -> void:
	if last.is_empty() or not is_instance_valid(markers):return
	if previous_size!=h.root.size:_frame()
	if zone=="north":
		for badge:Label3D in w.north.labels:badge.visible=false
	var placed:Array[Rect2]=[]
	for pair:Array in pins:
		var button:Button=pair[0]
		var p:Vector2=w.camera.unproject_position(pair[1])
		var loc:Vector2=(p-pair[2]).round()
		button.position=loc
		var bounds:=Rect2(loc,button.size-Vector2(0,18 if zone=="home" else 0))
		button.visible=loc.y>78. and bounds.end.y<h.root.size.y-154. and loc.x>7. and bounds.end.x<h.root.size.x-7.
		if not button.visible:continue
		for earlier:Rect2 in placed:
			if earlier.intersects(bounds):
				button.hide()
				break
		if button.visible:placed.append(bounds.grow(3.))

func leave() -> void:
	if last.is_empty():return
	if is_instance_valid(w) and w.zone==zone:w._set_shot(last[0],last[1],last[2],last[3],true)
	last.clear()
	pins.clear()

func key(code:int) -> bool:
	if code==KEY_M:h.back()
	elif code>=KEY_1 and code<=KEY_7:_travel(LINKS[code-KEY_1][0])
	elif code==KEY_H:_toggle()
	else:return false
	return true
