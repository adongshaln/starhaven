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
]
var h
var t:Town
var w
var last:=[]
var pins:=[]
var view:Control
var markers:Control
const Handbook=preload("res://scripts/settlement/ui/Handbook.gd")
const HELP_FILE:="user://starhaven_tour.cfg"
const SERVICES:=[
	["city","镇务与住房","cottage"],["field","农田作业","ui_seeds"],["grove","四季果园","ui_basket"],
	["market","河湾集市","ui_coin"],["outline","地块整理","ui_plot"]
]
var previous_size:=Vector2.ZERO
var zone:=""
var toggle:Button
var dock:VBoxContainer
var list:VBoxContainer
var detail:VBoxContainer
var route_buttons:Dictionary={}
var landmarks:Dictionary={}
var stages:=[]
var step:=-1
var selected:=""
var pulse:Tween
var services:=false
var projected:=false
var region_name:Label
var map_tab:Button
var town_tab:Button
var action:Button
var street:Dictionary={}
var pavement:Node3D
var extent:=Rect2()

func open(host) -> void:
	h=host
	t=h.t
	w=h.land
	zone=w.zone
	pins.clear()
	landmarks.clear()
	stages.clear()
	step=-1
	projected=false
	selected=h.here.args.get("destination","north" if zone=="north" else "home")
	services=h.here.args.get("services",false)
	last=[w._target,w._zoom,w._aim_pitch,w._aim_yaw]
	h.page_keys=key
	h.shade.color=Color(U.DARK,.075)
	h.modal_panel=U.box(h.shade,U.VOID,0,0,0)
	h.modal_panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	h.modal_panel.set_meta("dock","panorama")
	h.modal_panel.set_meta("dims",Vector2.ZERO)
	h._measure_panel()
	view=U.full(h.modal_panel)
	var wash:=U.soft_edge(view,Color(U.DARK,.68))
	wash.anchor_bottom=0.
	wash.offset_bottom=123
	var fade:=U.soft_edge(view,Color(U.DARK,.59),false)
	fade.flip_h=true
	fade.anchor_left=1.
	fade.offset_left=-454
	markers=U.full(view)
	var header:=U.row(view,12)
	U.place(header,0.,0.,27,19,840,65)
	if not h.history.is_empty():U.button(header,"返回",h.back,U.PAPER,72,40)
	header.add_child(h.miniatures.card("ui_atlas",62,true))
	var title:=U.col(header,2)
	title.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	if h.here.args.has("walk") and _street(title,h.here.args.walk):return
	region_name=U.label(title,"北原地块" if zone=="north" else "河湾导览",24,U.PAPER,true)
	U.shade_text(region_name,5,.7,2)
	var help:String="已开垦 %d / 24　·　点地块查看详情"%t.layout.clearings.size() if zone=="north" else "点地标前往"
	U.shade_text(U.label(title,help,15,U.CLOUD,true),4,.67,2)
	var buttons:=U.row(view,10)
	U.place(buttons,0.,1.,26,-73,490,45)
	toggle=U.button(buttons,"隐藏标记",_toggle,U.PAPER,117,42)
	toggle.tooltip_text="H"
	U.button(buttons,"操作指南",_tour,U.PAPER,114,42)
	if zone=="north":
		for i in 24:_plot(i)
		var legend:=U.row(view,8)
		U.place(legend,0.,0.,366,37,400,33)
		for item in [["已开垦",U.PAPER],["可申请",U.CUSTARD],["未通路",U.DARK],["施工中",U.MINT]]:
			U.tag(legend,item[0],item[1],U.ink_on(item[1]),14)
	elif zone=="home":_town()
	else:toggle.hide()
	var side:=U.box(view,U.PAPER,20,19,29,U.CLOUD,9)
	U.place(side,1.,.5,-354,-325,328,650)
	dock=U.col(side,12)
	var top:=U.row(dock,8)
	U.label(top,"地图",23,U.INK,true,true)
	U.keycap(top,"M")
	U.label_button(top,"×","关闭",h.close,U.SOFT,41,40,23)
	var bar:=U.row(dock,6)
	map_tab=U.button(bar,"目的地",_choose_tab.bind(false),U.IRIS,0,40,15)
	town_tab=U.button(bar,"小镇",_choose_tab.bind(true),U.SOFT,0,40,15)
	U.grow(map_tab)
	U.grow(town_tab)
	list=U.col(dock,7)
	detail=U.col(dock,9)
	U.grow(detail,true)
	_tab(services)
	_frame()
	project()
	if t.guided and not h.here.args.has("tour") and not _seen():
		_tour()
	elif int(h.here.args.get("tour",-1))>=0:
		var saved:int=h.here.args.tour
		_tour()
		if saved!=0:_lesson(saved)

func _seen() -> bool:
	var cache:=ConfigFile.new()
	return cache.load(HELP_FILE)==OK and bool(cache.get_value("map",zone,false))

func _choose_tab(secondary:bool) -> void:
	if step>=0:_lesson(-1)
	_tab(secondary)

func _choose(id:String) -> void:
	if step>=0:_lesson(-1)
	_select(id)

func _tab(secondary:bool) -> void:
	services=secondary
	h.here.args.services=secondary
	U.paint(map_tab,U.IRIS if not secondary else U.SOFT)
	U.paint(town_tab,U.IRIS if secondary else U.SOFT)
	U.remove_all(list)
	U.remove_all(detail)
	route_buttons.clear()
	action=null
	if secondary:
		var items:=SERVICES.duplicate()
		if zone=="north":
			items.append_array([["districts","北原六站","ui_cottage"],["irrigation","支渠与喷灌","ui_water"],["office","农务共管","duty_book"]])
		else:items.append_array([LINKS[4],LINKS[5]])
		for route:Array in items:_row(route,h.visit_ui.bind(route[0]),false)
		return
	for route:Array in LINKS.slice(0,4):_row(route,_choose.bind(route[0]),true)
	_select(selected)

func _row(route:Array,cb:Callable,location:bool) -> void:
	var id:String=route[0]
	var button:=U.hit(list,route[1],cb,283,60,18,.035)
	var bg:=U.shape(button,U.SOFT,18)
	var thumb:TextureRect=h.miniatures.card(route[2],52,true)
	button.add_child(thumb)
	U.place(thumb,0.,.5,9,-26,52,52)
	var title:=U.centered(button,route[1],17,U.INK)
	title.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
	title.offset_left=73
	if id==zone:
		var chip:=U.tag(button,"当前",U.MINT,U.TIDE,13)
		chip.get_parent().mouse_filter=Control.MOUSE_FILTER_IGNORE
		U.place(chip.get_parent(),1.,.5,-68,-15,56,30)
	elif location:
		var keycap:=U.keycap(button,str(LINKS.find(route)+1))
		U.place(keycap,1.,.5,-45,-13,27,27)
	else:
		var arrow:=U.centered(button,"›",23,U.MUTED)
		arrow.offset_left=227
	route_buttons[id]=[bg,button]
	if location:button.tooltip_text=route[3]

func _select(id:String) -> void:
	if services:_tab(false)
	selected=id
	h.here.args.destination=id
	for choice:String in route_buttons:
		var active:=choice==id
		var style:=U.frame(U.CUSTARD if active else U.SOFT,0,0,18,U.SUN if active else U.VOID)
		route_buttons[choice][0].add_theme_stylebox_override("panel",style)
	U.remove_all(detail)
	var route:Array=LINKS.filter(func(row):return row[0]==id)[0]
	U.line(detail)
	var description:=U.col(detail,6)
	U.label(description,route[1],19,U.INK,true)
	var text:String=route[3]
	if id=="home" and zone=="home":
		for entry:Array in Handbook.PAGES[2]:
			if entry[4]=="map":text=entry[1];break
	if id=="north":
		if not _north_open():text="修好引水井，才有通向北原的大路"
		else:text="已开垦 %d / 24　·　点地块查看详情"%t.layout.clearings.size()
	U.wrap(description,text,15,U.MUTED)
	U.grow(U.spacer(detail,1,1),true)
	if id=="north" and zone!="north":
		U.button(detail,"北原图册",h.visit_ui.bind("north"),U.SOFT,0,40)
	var label:String={"home":"回到河湾" if zone!="home" else "全景","north":"北原图册" if zone=="north" else ("前往北原" if _north_open() else "引水井"),"mines":"山脚矿道","sea":"码头与航图"}[id]
	action=U.button(detail,label+"   ›",_go.bind(id),U.IRIS,0,47,17)
	U.appear(detail,.13)

func _north_open() -> bool:
	return t.achieved("well") or "loan" in t.farm.plots

func _go(id:String) -> void:
	if step>=0:_lesson(-1)
	if id=="north":
		if zone=="north":h.visit_ui("north")
		elif _north_open():h.travel("north")
		else:h.visit_ui("build",{"focus":"well"})
	elif id=="home":h.travel(id)
	else:h.visit_ui(id)

func _tour() -> void:
	if not markers.visible:_toggle()
	stages.clear()
	if zone=="home":
		for id:String in landmarks:
			if id in t.farm.plots:
				var topic:Dictionary=h.Steps.advice(t)
				var words:String=topic.text if topic.get("action","")=="field_action" else "点金色麦穗，或把光标移到田上看下一步。"
				stages.append([id,"农田作业",words,"ui_seeds"])
				break
		if "altar" in landmarks:stages.append(["altar",C.name_of("altar"),"选一份收成献上，点数能用来建设和买种。","ui_altar"])
	if zone=="north":
		stages.append(["north","北原图册","已开垦 %d / 24　·　点地块查看详情"%t.layout.clearings.size(),"tractor"])
		stages.append(["home",LINKS[0][1],LINKS[0][3],LINKS[0][2]])
	else:stages.append(["north","北原",LINKS[1][3] if _north_open() else "修好引水井，才有通向北原的大路","tractor"])
	_lesson(0)

func _lesson(index:int) -> void:
	if pulse and pulse.is_valid():pulse.kill()
	for pin:Button in landmarks.values():
		pin.modulate=Color.WHITE
		pin.scale=Vector2.ONE
	step=index
	h.here.args.tour=step
	if index<0 or index>=stages.size():
		step=-1
		h.here.args.tour=-1
		var cache:=ConfigFile.new()
		if FileAccess.file_exists(HELP_FILE):cache.load(HELP_FILE)
		cache.set_value("map",zone,true)
		if DisplayServer.get_name()!="headless":cache.save(HELP_FILE)
		_select(selected)
		return
	var data:Array=stages[index]
	var id:String=data[0]
	_select("home" if id in landmarks else id)
	if id in landmarks:
		for other:String in landmarks:
			var pin:Button=landmarks[other]
			pin.modulate.a=1. if other==id else .7
			if id==other:
				pin.pivot_offset=pin.size*.5
				if not U.reduced:
					pulse=pin.create_tween().set_trans(Tween.TRANS_SINE).set_loops()
					pulse.tween_property(pin,"scale",Vector2.ONE*1.095,.68)
					pulse.tween_property(pin,"scale",Vector2.ONE,.68)
	U.remove_all(detail)
	U.line(detail)
	var row:=U.row(detail,10)
	row.add_child(h.miniatures.card(data[3],46,true))
	U.label(row,data[1],17,U.INK,true,true)
	U.tag(row,"%d / %d"%[index+1,stages.size()],U.CUSTARD,U.CINNAMON,14)
	U.wrap(detail,data[2],15,U.INK)
	U.grow(U.spacer(detail,1,1),true)
	if id in landmarks:
		action=U.button(detail,"带我去",_pin_go.bind(id),U.MINT,0,40,15)
	else:
		var label:="北原图册" if zone=="north" else ("前往北原" if _north_open() else "引水井")
		if id=="home":label="回到河湾"
		action=U.button(detail,label,_go.bind(id),U.MINT,0,40,15)
	var bar:=U.row(detail,7)
	U.button(bar,"跳过",_lesson.bind(-1),U.SOFT,67,39,14)
	if index>0:U.button(bar,"上一步",_lesson.bind(index-1),U.SOFT,83,39,14)
	U.grow(U.button(bar,"下一步" if index+1<stages.size() else "完成",_lesson.bind(index+1),U.IRIS,0,39,15))

func _pin_go(id:String) -> void:
	if step>=0:_lesson(-1)
	h.travel(zone,id)

func _toggle() -> void:
	markers.visible=not markers.visible
	toggle.text="隐藏标记" if markers.visible else "显示标记"
	if not markers.visible and step>=0:_lesson(-1)

func _frame() -> void:
	var width:float=h.root.size.x
	var height:float=maxf(1.,h.root.size.y)
	var ratio:=maxf(1.,1.52*height/maxf(1.,width))
	var span:=maxf(1.,width-385.)
	var size:=maxf(107.,115.*height/span) if zone=="north" else maxf(24.5,31.*height/span)
	var center:=Vector3(0,0,6.65) if zone=="north" else Vector3(1.85,.22,-.18)
	if street:
		size=maxf(12.3,maxf((extent.size.x+4.)*height/span,(extent.size.y+4.)*1.35))
		center=Vector3(extent.get_center().x,.4,extent.get_center().y)
	center.x+=size*177./height
	w._set_shot(center,size/ratio,1.22 if street else .82 if zone=="north" else 1.14,0.,true)
	previous_size=h.root.size
	projected=false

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
	for id:String in t.layout.pieces:
		var site:Dictionary=t.layout.pieces[id]
		if site.zone==zone and site.kind in C.BLOCKS:_pin(id,C.name_of(site.kind),w.pos(id),site.kind)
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
	var button:=U.hit(markers,name,_pin_go.bind(id),width,58,22,.098)
	landmarks[id]=button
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
	if projected:return
	projected=true
	var placed:Array[Rect2]=[]
	for pair:Array in pins:
		var button:Button=pair[0]
		var p:Vector2=w.camera.unproject_position(pair[1])
		var loc:Vector2=(p-pair[2]).round()
		button.position=loc
		var bounds:=Rect2(loc,button.size-Vector2(0,18 if zone=="home" else 0))
		button.visible=loc.y>78. and bounds.end.y<h.root.size.y-76. and loc.x>7. and bounds.end.x<h.root.size.x-365.
		if not button.visible:continue
		for earlier:Rect2 in placed:
			if earlier.intersects(bounds):
				button.hide()
				break
		if button.visible:placed.append(bounds.grow(3.))

func leave() -> void:
	if last.is_empty():return
	if is_instance_valid(pavement):pavement.queue_free()
	street={}
	if pulse and pulse.is_valid():pulse.kill()
	if is_instance_valid(w) and w.zone==zone:w._set_shot(last[0],last[1],last[2],last[3],true)
	if zone=="north" and w.zone==zone:w.north.tick(w.camera)
	last.clear()
	pins.clear()
	landmarks.clear()
	route_buttons.clear()
	stages.clear()
	step=-1

func key(code:int) -> bool:
	if street:
		if code==KEY_M:h.back();return true
		return false
	match code:
		KEY_M:h.back()
		KEY_H:_toggle()
		KEY_ESCAPE:
			if step<0:return false
			_lesson(-1)
		KEY_ENTER,KEY_KP_ENTER:
			if step>=0:_lesson(step+1)
			elif not services:_go(selected)
			else:return false
		KEY_LEFT,KEY_RIGHT:
			if step<0:return false
			_lesson(clampi(step+(1 if code==KEY_RIGHT else -1),0,stages.size()))
		_:
			if code<KEY_1 or code>=KEY_1+LINKS.size():return false
			if step>=0:_lesson(-1)
			var route:String=LINKS[code-KEY_1][0]
			if code<=KEY_4:_select(route)
			else:h.visit_ui(route)
	return true

func _street(title:Node,who:String) -> bool:
	var sites:=t.city.nearby(t,who)
	if not sites:return false
	var p:=t.city.plan(t)
	var target:String=h.here.args.get("target",p.destinations.get(who,sites[0]))
	street=t.city.street(t,who,target)
	if street.is_empty() or street.zone!=zone:
		street={}
		return false
	U.shade_text(U.label(title,C.name_of(who)+"的步行路线",23,U.PAPER,true),5,.7,2)
	U.shade_text(U.label(title,"金色可铺路　·　青色保留现状",15,U.PAPER),4,.67,2)
	var home:Dictionary=t.layout.pieces[street.home]
	var place:Dictionary=t.layout.pieces[target]
	_pin(street.home,C.name_of(home.kind),B.position(home),home.kind)
	_pin(target,C.name_of(place.kind),B.position(place),place.kind)
	pavement=w._group(w.level,"Footpath")
	var keep:=[]
	var add:=[]
	var box:=B.bounds(home).merge(B.bounds(place))
	for cell:Vector2i in street.route:
		var position:=B.world(cell)+Vector3.UP*.16
		box=box.expand(cell)
		if cell in street.tiles:add.append(position)
		else:keep.append(position)
	extent=Rect2(Vector2(box.position)*.5,Vector2(box.size)*.5)
	w._tile_layer(pavement,keep,Color("#44DEC3"),Vector3(.31,.028,.31),true)
	w._tile_layer(pavement,add,Color("#FFD153"),Vector3(.32,.028,.32),true)
	var side:=U.box(view,U.PAPER,21,19,28,U.CLOUD,9)
	U.place(side,1.,.5,-352,-268,326,536)
	var column:=U.col(side,13)
	var first:=U.row(column)
	U.label(first,"放学去处",22,U.INK,true,true)
	U.label_button(first,"×","关闭",h.close,U.SOFT,39,39,24)
	var name:=U.row(column)
	name.add_child(h.miniatures.card(place.kind,83,true))
	var info:=U.col(name,5,true)
	info.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	U.label(info,C.name_of(place.kind),18,U.INK,true)
	var venue:Dictionary=p.venues[target]
	U.label(info,"座位 %d / %d"%[venue.people.size(),venue.capacity],15,U.MUTED)
	if sites.size()>1:
		var next:String=sites[(sites.find(target)+1)%sites.size()]
		U.button(column,"下一处　›",h.visit_ui.bind("map",{"walk":who,"target":next},false),U.SOFT)
	var summary:=U.col(U.box(column,U.MINT if street.minutes<=street.limit else U.CUSTARD,14,11,17),5)
	U.label(summary,"步行 %d 分钟　·　限 %d 分钟"%[street.minutes,street.limit],16,U.INK,true)
	var state:="已分到座位" if p.destinations.get(who,"")==target else "有空位" if venue.people.size()<venue.capacity else "座位已满"
	if street.minutes>street.limit:state="超出 %d 分钟"%(street.minutes-street.limit)
	U.wrap(summary,state,15,U.MUTED)
	U.line(column)
	var after:int=street.minutes-street.tiles.size()
	var hint:="可铺 %d 格，铺后约 %d 分钟。"%[street.tiles.size(),after]
	if after>street.limit:hint+="仍然太远，可调整住房或另选设施。"
	elif p.destinations.get(who,"")!=target and venue.people.size()>=venue.capacity:hint+="座位已满，铺路不会增加名额。"
	else:hint+="已有石板和不可施工的地块会保留。"
	U.wrap(column,hint if street.tiles else "沿途已没有可铺的格子。",15,U.MUTED)
	U.spacer(column,1,1).size_flags_vertical=Control.SIZE_EXPAND_FILL
	U.label(column,"持有 %d 点"%t.points,15,U.MUTED)
	U.button(column,"铺设石板路　·　%d 点"%street.price,_pave,U.IRIS,0,45,16).disabled=not street.tiles or street.price>t.points
	U.button(column,"返回分房",h.back,U.SOFT,0,42)
	_frame()
	project()
	return true

func _pave() -> void:
	if h.handle(t.city.pave(t,street)):
		w.update_layout()
		h.here.args.target=street.target
		h.redraw()
