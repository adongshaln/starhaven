extends RefCounted

const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Desk=preload("res://scripts/settlement/ui/Desk.gd")
const Town=preload("res://scripts/settlement/Town.gd")
var h:Desk
var t:Town
var gate:=0.
var stamps:Dictionary={}
var anchor:Control
var cargo:Label
var header:Label
var label:Label
var tip:Label
var back:Button
var current:=""
var tab:=0
var vein:="copper"
var path:="main"
var lots:=0
var estimate:Dictionary
var trip:Button
var hold:HBoxContainer
var cargo_stamp:=""
var footer:PanelContainer
const Shelf=preload("res://scripts/settlement/ui/Storeroom.gd")
const COLOR:=Color("#A34454")
const STOCK:=["copper","iron","coal","quartz","bronze","steel","loam"]

func menu(desk,args:Dictionary) -> void:
	h=desk
	t=h.t
	tab=clampi(int(args.get("tab",0)),0,1)
	vein=args.get("vein","copper")
	if vein not in C.MINES:vein="copper"
	path=args.get("route","main")
	if path not in Town.EXCURSIONS:path="main"
	lots=clampi(int(args.get("count",0)),0,2)
	h.page_keys=key
	estimate=t.mine_quote(vein,path)
	h.panel_page("山脚矿务",C.clock(t.minute)+"　·　今日余 %d 趟"%maxi(0,2-t.mine_uses),956,652)
	h.tab("矿车与采集",_choose_route.bind({"tab":0}),tab==0)
	h.tab("冶炼房",_choose_route.bind({"tab":1}),tab==1)
	_stores()
	if tab==0:_pit()
	else:_works()

func _choose_route(change:Dictionary) -> void:
	h.here.args.merge(change,true)
	h.redraw(false)

func key(code:int) -> bool:
	match code:
		KEY_LEFT,KEY_RIGHT:_choose_route({"tab":1-tab})
		KEY_Q,KEY_E:
			var by:=1 if code==KEY_E else -1
			if tab==0:_choose_route({"vein":C.MINES.keys()[posmod(C.MINES.keys().find(vein)+by,C.MINES.size())]})
			else:_choose_route({"count":posmod(lots+by,3)})
		_:return false
	return true

func _stores() -> void:
	var line:=U.row(h.body,6)
	for item:String in STOCK:
		var words:="%s  %d"%[C.ITEMS[item],t.items[item]]
		var btn:=U.hit(line,words,h.visit_ui.bind("pantry",{"items":true,"type":0 if item=="loam" else 1,"selected":item}),0,57,17,.04)
		U.grow(btn)
		U.shape(btn,U.CUSTARD if item=="loam" else U.SOFT,17)
		var art:TextureRect=h.miniatures.card(Shelf.art(item),43,true)
		btn.add_child(art)
		U.place(art,0.,.5,4,-22,43,43)
		U.place(U.label(btn,C.ITEMS[item],13,U.MUTED),0.,.5,52,-22,65,21)
		U.place(U.label(btn,str(t.items[item]),15,U.INK,true),0.,.5,52,-1,65,23)
		btn.tooltip_text="打开材料包　·　"+words

func _pit() -> void:
	var line:=U.row(h.body,12)
	for code:String in C.MINES:
		var here:=code==vein
		var info:Dictionary=C.MINES[code]
		var status:=t.mine_issue(code)
		var bg:=U.CUSTARD if here else (U.SOFT if status!="" else U.MINT)
		var tile:=U.hit(line,info.name,_choose_route.bind({"vein":code}),0,180,22,.031)
		U.grow(tile)
		U.shape(tile,bg,22,U.SUN if here else U.VOID,2 if here else 0)
		var art:TextureRect=h.miniatures.card("vein_"+code,99,true)
		tile.add_child(art)
		U.middle(art,99,99,0.,-5.)
		U.place(U.label(tile,info.name,17,U.INK,true),0.,0.,13,8,145,27)
		var badge:=U.label(tile,"选中" if here else ("未开放" if status!="" else "可前往"),14,U.CINNAMON if here else (U.MUTED if status!="" else U.TIDE),true)
		badge.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		U.place(badge,1.,0.,-89,10,76,24)
		var output:=U.label(tile,C.pretty(info.output,"　"),14,U.INK)
		output.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		U.place(output,.5,1.,-135,-39,270,29)
		tile.tooltip_text="三站带回 "+C.pretty(info.output) if status=="" else status
	var strip:=U.row(h.body,8)
	U.label(strip,"老师亲自去　·　选路线",15,COLOR,true,true)
	for route:String in Town.EXCURSIONS:
		var label_:String=Town.EXCURSIONS[route][0]+"  %d 分"%t.mine_quote(vein,route).minutes
		U.button(strip,label_,_choose_route.bind({"route":route}),COLOR if path==route else U.SOFT,175,39,15)
	var row:=U.row(U.box(h.body,U.MINT if estimate.ok else U.SOFT,12,8,20),12)
	row.add_child(h.miniatures.card("ui_loam" if estimate.detour else "rail_cart",77,true))
	var text:=U.col(row,4,true)
	text.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var arrival:=C.clock(estimate.finish)+" 返镇" if estimate.ok else "预计带回"
	U.label(text,arrival+"　·　"+C.pretty(estimate.items),16,U.TIDE,true)
	var note:="两站后可以走岔路，每趟一次。" if not estimate.detour else "第二站后按 3 取土，刚好能填一畦预制田框。"
	if estimate.ok:
		U.wrap(text,note+"途中可改变路线或提前返回。",14)
	else:
		U.wrap(text,estimate.message+"。",14,U.DANGER)
		if not t.flags.has("offered"):U.button(row,"前往祭坛",h.visit_ui.bind("altar"),U.PAPER,108)
		elif vein=="iron" and not t.active("smeltery"):U.button(row,"冶炼房图纸",h.visit_ui.bind("blueprint",{"id":"smeltery"}),U.PAPER,119)
		elif vein=="quartz" and not t.active("mine_station"):U.button(row,"矿车站图纸",h.visit_ui.bind("blueprint",{"id":"mine_station"}),U.PAPER,119)
		elif t.mine_uses>=2:U.button(row,"回去休息",h.visit_ui.bind("rest"),U.PAPER,106)
	U.wrap(h.body,"全镇每天共用两趟。同学采矿要上一班重活，只走主矿脉。岔路取土需要老师亲自去。",14)
	h.footer("建造农田",h.visit_ui.bind("farmland"),U.MINT)
	h.footer("冶炼与工具",_choose_route.bind({"tab":1}),U.SOFT)
	h.footer("派同学采矿",h.visit_ui.bind("staff",{"job":vein}),U.SOFT).disabled=t.mine_issue(vein)!=""
	trip=h.footer("亲自去　·　"+str(C.MINES[vein].name),_go)
	trip.disabled=not estimate.ok
	trip.tooltip_text=estimate.message

func _works() -> void:
	var active:=t.active("smeltery")
	var line:=U.row(h.body,7)
	U.tag(line,"冶炼房运转中" if active else "冶炼房未运行",U.MINT if active else U.CUSTARD,U.TIDE if active else U.CINNAMON)
	if not active:
		if t.achieved("smeltery"):U.button(line,"放回设施",h.visit_ui.bind("stored"),U.SOFT,110,38)
		else:U.button(line,"查看图纸",h.visit_ui.bind("blueprint",{"id":"smeltery"}),U.SOFT,110,38)
	U.spacer(line)
	U.label(line,"每班炼锭",15,U.INK,true)
	for n in 3:U.button(line,["尽量多","1 批","2 批"][n],_choose_route.bind({"count":n}),COLOR if n==lots else U.SOFT,87,37)
	var shelf:=U.row(h.body,11)
	for job:String in ["smelt_c","smelt_i","can"]:_recipe(shelf,job,active)
	U.wrap(h.body,"每班只开一炉，最多炼两批。开工时按现有材料取料，收工后入仓。可提前排班，记得在开炉前把矿石带回镇。",14)
	var machine_note:="已入库。持证同学可排机播或机收，一台农机每班只做一项作业。" if t.tractor else "冶炼房制造，农机棚存放；机播、机收都需要持证同学。"
	var machine:HBoxContainer=h.inline_item(h.body,"农机 · 拖拉机",machine_note,"tractor",U.MINT,65)
	var make:=U.button(machine,"已制造" if t.tractor else "制造 · %d 点"%C.TRANSFORM.tractor.cost,_make_tractor,U.SUN,145,40,15)
	var reason:=t.tractor_manufacture_issue()
	make.disabled=reason!=""
	make.tooltip_text=reason
	h.footer("查看班表",h.visit_ui.bind("staff"),U.SOFT)
	h.footer("去采矿",_choose_route.bind({"tab":0}),U.MINT)
	h.footer("喷头配方与安装",h.visit_ui.bind("irrigation"))

func _make_tractor() -> void:
	if h.handle(t.make_tractor(),true):h.redraw()

func _recipe(row:Node,job:String,running:bool) -> void:
	var can:=job=="can"
	var recipe:Array=Town.RECIPES[job]
	var complete:=can and t.copper_can
	var count:=1 if can else lots
	var available:=t.process_plan(job,t.staff.roster.front(),count)
	var title:String="铜长嘴壶" if can else C.ITEMS[recipe[1].keys().front()]
	var model:String={"can":"watering_can","smelt_i":"ui_steel","smelt_c":"ui_bronze"}[job]
	var frame:=U.box(row,U.MINT if available.ok or complete else U.SOFT,14,10,23)
	U.grow(frame)
	var col:=U.col(frame,6)
	var head:=U.row(col,7)
	U.label(head,title,17,U.INK,true,true)
	var state:="已做好" if complete else "材料不足"
	if available.ok and not complete:state="能做 1 把" if can else "可炼 %d 批"%available.batches
	U.tag(head,state,U.PAPER,U.TIDE if available.ok or complete else U.CINNAMON)
	var art:TextureRect=h.miniatures.card(model,98,true)
	art.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	col.add_child(art)
	U.label(col,("每把　" if can else "每批　")+C.pretty(recipe[0]),14,U.INK,true)
	var note:String=available.message
	if can and (available.ok or complete):note="老师每次只浇一畦，铜壶将用时从 5 分钟缩短至 4 分钟。"
	if not running and not complete:note+="　先建好冶炼房。"
	var info:=U.wrap(col,note,14,U.DANGER if not available.ok and not complete else U.MUTED)
	info.custom_minimum_size.y=65.
	U.spacer(col)
	var btn:=U.button(col,"已经装备" if complete else "安排班次",h.visit_ui.bind("staff",{"job":job,"count":count}),COLOR,0,41)
	btn.disabled=not running or complete

func _go() -> void:
	if h.handle(t.enter_mine(vein,path),true,false):
		h.speed=0.
		h._save_now()

func show_area(desk) -> void:
	h=desk
	t=h.t
	if t.mine.is_empty():return
	current=""
	cargo_stamp=""
	gate=.0
	h.normal.hide()
	h.speed=0.
	anchor=U.full(h.overlay)
	var bar:=U.row(anchor,9)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left=22
	bar.offset_top=17
	bar.offset_bottom=72
	bar.offset_right=-22
	var intro:=U.row(U.box(bar,U.DARK,16,9,16,Color(1,1,.8,.25),7),15)
	U.label(intro,C.MINES[t.mine.code].name,18,U.PAPER,true)
	header=U.label(intro,"",16,U.SUN,true)
	U.spacer(bar)
	U.button(bar,"保存",h._save_now,U.PAPER,81,49,16)
	back=U.button(bar,"返回镇上",_hit.bind("return"),U.SUN,139,49,16)
	footer=U.box(anchor,U.PAPER,20,12,26,U.LINE,7)
	U.place(footer,.5,1.,-439,-155,878,130)
	var info:=U.col(footer,7)
	var text:=U.row(info,9)
	label=U.label(text,"",17,COLOR,true,true)
	hold=U.row(text,7)
	cargo=U.label(text,"",15,U.CINNAMON,true)
	U.line(info)
	tip=U.wrap(info,"",15,U.MUTED)
	stamps={}
	for key in ["left","right","detour"]:
		var item:=U.button(anchor,"",_hit.bind(key),COLOR if key!="detour" else U.SUN,203 if key=="detour" else 174,43,15)
		stamps[key]=item
	refresh(0.)

func refresh(delta:float) -> void:
	gate=maxf(0.,gate-delta)
	if not is_instance_valid(anchor) or t.mine.is_empty():return
	var data:Dictionary=t.mine
	var step:=int(data.step)
	for key in stamps:
		var node:Button=stamps[key]
		node.visible=step<3 if key!="detour" else (step==2 and not data.detour)
		if not node.visible:continue
		var connection:Node3D=h.land.seams[key]
		var point:Vector2=h.land.camera.unproject_position(connection.position+Vector3.UP*(1.45 if key!="detour" else .651))
		var offset:=node.size*.5
		var at:=point-offset
		at.x=clampf(at.x,20.,h.root.size.x-node.size.x-20.)
		at.y=clampf(at.y,92.,footer.position.y-node.size.y-12.)
		node.position=at
		var side:="岔路　%d 石 %d 土　+%d 分"%[Town.BRANCH_LOAD.stone,Town.BRANCH_LOAD.loam,Town.MINE_SIDE_MINUTES]
		node.text={"left":"左侧矿簇　1　+30 分","right":"右侧矿簇　2　+30 分","detour":side}[key]
		node.disabled=gate>0.
	var stamp:="%s/%s/%s"%[step,data.detour,gate>0]
	if stamp==current:return
	current=stamp
	var plan:=t.wagon_plan()
	header.text="%s　·　已走 %d / 3 站"%[C.clock(t.minute),step]
	_cargo(data.ore)
	label.text="车斗里的收获"
	cargo.text="预计 "+C.clock(plan.finish)+" 返镇" if not plan.complete else "可返镇"
	var action:="按 1 或 2 选一侧采集，随时可带着已有的货物提前返镇。"
	if plan.detour and not data.detour:action="第二站后按 3 走岔路取土。按 1 或 2 选矿簇。"
	if step==2:
		if not data.detour:action="现在按 3 取 "+C.pretty(Town.BRANCH_LOAD,"、")+"，另需 %d 分钟。继续采矿会错过岔路。"%Town.MINE_SIDE_MINUTES
		elif plan.complete:action="泥土够铺一畦了。现在就能返镇，也可以再走一站采齐矿石。"
		else:action="已带上泥土。再选一侧就能装满车。"
	if step==3:action="已到尽头，回镇后才会把车上的货物放进仓库。"
	tip.text=action
	if not plan.complete:tip.text+="  预计带回 "+C.pretty(plan.items,"、")+"。"
	back.text="带回小镇  ›" if plan.complete else "提前返回"
	back.disabled=gate>0.

func _cargo(items:Dictionary) -> void:
	var stamp:=str(items)
	if stamp==cargo_stamp:return
	cargo_stamp=stamp
	U.remove_all(hold)
	if items.is_empty():
		hold.add_child(h.miniatures.card("rail_cart",43,true))
		U.label(hold,"空车",14,U.MUTED)
	for key:String in items:
		var row:=U.row(U.box(hold,U.CUSTARD if key=="loam" else U.SOFT,6,3,15),3)
		row.add_child(h.miniatures.card(Shelf.art(key),38,true))
		U.label(row,C.ITEMS[key]+" "+str(items[key]),14,U.INK,true)

func _hit(key:String) -> void:
	if gate>0. or t.mine.is_empty():return
	if key!="return":
		h.land.strike_vein(key)
		gate=.669
	var res:=t.mine_action(key)
	if h.handle(res,false,key=="return"):
		h._save_now()
		if key=="return" or t.mine.get("step",0)==3:h._tone("event_chime")
	refresh(0.)

func input(e:InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
		var target:String=h.land.pick(e.position)
		if target!="":_hit(target)
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_1:if t.mine.step<3:_hit("left")
			KEY_2:if t.mine.step<3:_hit("right")
			KEY_3:if t.mine.step==2 and not t.mine.detour:_hit("detour")
			KEY_ESCAPE:_hit("return")
			_:return
	else:return
	h.get_viewport().set_input_as_handled()
