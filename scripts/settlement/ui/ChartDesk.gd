extends RefCounted
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Council=preload("res://scripts/settlement/Council.gd")
const Sea=preload("res://scripts/settlement/Isles.gd")
const T=preload("res://scripts/settlement/Town.gd")
const Room=preload("res://scripts/settlement/view/ChartRoom.gd")
var h
var t:T
var sea:Sea
var room:Room
var opening:Dictionary
var controls:Control
var hint:Label
var hover:=""
var idle:=""

func enter(desk) -> void:
	h=desk
	t=h.t
	sea=t.sea
	opening=h.here.duplicate(true)
	h.close()
	h.normal.hide()
	h.overlay.hide()
	h.notices.hide()
	h.mode="chart_room"
	room=Room.new()
	room.open(h.land,t)
	controls=U.full(h.context)
	_draw()

func _draw() -> void:
	U.remove_all(controls)
	hover=""
	hint=null
	var header:=U.box(controls,U.DARK,13,9,17,Color(1,1.,.96,.2),6)
	U.place(header,.5,0.,-429,18,858,63)
	var row:=U.row(header,10)
	U.button(row,"‹  返回",cancel,U.TIDE,82,40)
	U.label(row,"会堂   /   海图室",19,U.CLOUD,true,true)
	for i in 3:
		var button:=U.button(row,Sea.GROUPS[i],_chart.bind(i),U.SUN if room.depth==i else U.TIDE,89,40)
		if i>sea.outfitting:
			button.disabled=true
			button.tooltip_text="先完成"+("中海改装" if i==1 else "远航改装")
	U.button(row,"联岛议事",_jump.bind("council"),U.MINT,103,40)
	U.button(row,"轮航表",_jump.bind("council",{"tab":2}),U.MINT,81,40)
	if room.focal!="":
		_detail(room.focal)
		return
	var band:=U.box(controls,U.DARK,16,10,18,Color(1.,1.,.99,.25),6)
	U.place(band,.5,1.,-426,-90,852,66)
	var bar:=U.row(band,10)
	U.tag(bar,"%d 处岛屿   /   %d 条轮航"%[room.centers.size(),room.ships_on_watch.size()],U.TIDE,U.CLOUD,14)
	idle="点选一座岛，查看收成、修复与补给。"
	if room.centers.size()<6:idle="先修复本海域的一处设施，再测绘其余三座岛。"
	hint=U.label(bar,idle,15,U.CLOUD,false,true)
	hint.clip_text=true
	hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	U.button(bar,"逐岛查看  ›",_select.bind(room.centers.keys()[0]),U.SUN,126,42)

func _detail(id:String) -> void:
	var dest:Dictionary=sea.islands[id]
	var panel:=U.box(controls,U.PAPER,19,17,20,U.LINE,8)
	U.place(panel,1.,.5,-363,-199,335,398)
	var body:=U.col(panel,10)
	var heading:=U.row(body,7)
	U.label(heading,dest.name,25,U.IRIS,true,true)
	U.tag(heading,Sea.TYPES[dest.shape][0],U.MINT,U.IRIS)
	U.wrap(body,Sea.TYPES[dest.shape][2],15,U.MUTED)
	U.line(body)
	var state:=U.row(body,7)
	U.label(state,Sea.REPAIRS[dest.repair][0],17,U.IRIS,true,true)
	U.tag(state,"已修复" if dest.repaired else "待修复",U.MINT if dest.repaired else U.SOFT,U.IRIS if dest.repaired else U.CINNAMON)
	U.wrap(body,Sea.REPAIRS[dest.repair][2],15,U.INK)
	var detail:=U.col(U.box(body,U.MINT if dest.deed else U.SOFT,12,10,11),5)
	U.grow(detail.get_parent(),true)
	var issue:=Council.issue(t,id)
	if dest.deed:
		if id in sea.camps:
			var r:Dictionary=sea.camps[id].status()
			U.label(detail,"成熟 %d 畦　缺水 %d 畦　粮仓 %d/%d"%[r.ready,r.dry,r.stock,r.storage],15,U.IRIS,true)
		U.wrap(detail,Sea.Colony.TRAITS[dest.shape],14,U.INK)
		var route:Dictionary=sea.service.lines.get(id,{})
		var label:="分岛仓已建成" if dest.outpost else "待建分岛仓"
		if route:label=C.name_of(route.who)+"  ·  每 %d 天  ·  满 %d 件起运"%[route.get("period",2),route.get("minimum",1)]
		U.wrap(detail,label,14,U.IRIS)
	else:
		U.label(detail,("已到访 %d 次"%dest.visits if dest.seen else "尚未到访")+"　·　"+C.name_of(dest.stock),15,U.IRIS,true)
		U.wrap(detail,issue if issue!="" else "地契所需　"+C.pretty(Council.supplies(dest.distance)),14,U.INK)
	var actions:=U.row(body,7)
	U.grow(U.button(actions,"预约上岛",_jump.bind("booking",{"id":id}),U.IRIS,99,42)).disabled=not sea.trip.is_empty() or not t.active("pier")
	if dest.deed:
		U.grow(U.button(actions,"补给设置" if dest.outpost else "去建仓",_jump.bind("shipping",{"id":id}),U.SUN,108,42))
	elif Council.CODE+id in t.tasks.accepted:
		U.grow(U.button(actions,"地契委托",_jump.bind("request",{"code":Council.CODE+id}),U.SUN,108,42))
	elif issue=="":
		U.grow(U.button(actions,"申请地契",_accept.bind(id),U.SUN,108,42))
	else:
		U.grow(U.button(actions,"公共委托",_jump.bind("tasks",{"tab":2}),U.MINT,108,42))
	var nav:=U.row(body,7)
	U.grow(U.button(nav,"‹  前一岛",_step.bind(-1),U.SOFT,75,39))
	U.grow(U.button(nav,"看全景",_select.bind(""),U.MINT,78,39))
	U.grow(U.button(nav,"后一岛  ›",_step.bind(1),U.SOFT,75,39))

func _accept(id:String) -> void:
	if h.handle(Council.propose(t,id)):
		h._save_now()
		_jump("request",{"code":Council.CODE+id})

func _chart(depth:int) -> void:
	if room.depth==depth and room.focal=="":return
	room.display(depth)
	_draw()
	h._tone()

func _select(id:String) -> void:
	if not id in room.centers and id!="":return
	room.locate(id)
	_draw()
	h._tone()

func _step(direction:int) -> void:
	var keys:=room.centers.keys()
	var index:=keys.find(room.focal)
	if index<0 and direction<0:index=0
	_select(keys[posmod(index+direction,keys.size())])

func tick(dt:float) -> void:
	room.tick(dt)
	if not is_instance_valid(hint):return
	var id:=room.pick(h.root.get_local_mouse_position())
	if id==hover:return
	if hover in room.labels:room.labels[hover].pixel_size=.209/54.
	hover=id
	if id=="":
		hint.text=idle
		return
	room.labels[id].pixel_size=.237/54.
	var dest:Dictionary=sea.islands[id]
	hint.text=dest.name+"   ·   "+Sea.TYPES[dest.shape][0]+"   ·   "+Sea.REPAIRS[dest.repair][0]+("已修复" if dest.repaired else "待修复")

func event(e:InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE:
				if room.focal!="":_select("")
				else:cancel()
			KEY_LEFT:_step(-1)
			KEY_RIGHT:_step(1)
			KEY_1,KEY_2,KEY_3:
				if e.keycode-KEY_1<=sea.outfitting:_chart(e.keycode-KEY_1)
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index==MOUSE_BUTTON_RIGHT:
			if room.focal!="":_select("")
			else:cancel()
		elif e.button_index==MOUSE_BUTTON_LEFT and room.focal=="":
			var id:=room.pick(e.position)
			if id!="":_select(id)

func _jump(page:String,args:Dictionary={}) -> void:
	_end()
	h.visit_ui(page,args)
	if not opening.is_empty() and opening.page!=page:h.history.append(opening)

func _end() -> void:
	room.close()
	h.context.remove_child(controls)
	controls.queue_free()
	h._controller=null
	h.close()
	h._area_buttons()

func cancel() -> void:
	_end()
	if not opening.is_empty():h.visit_ui(opening.page,opening.args)
