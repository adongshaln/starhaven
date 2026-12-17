extends RefCounted

const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const Meals=preload("res://scripts/settlement/Meals.gd")
const Room=preload("res://scripts/settlement/view/Scullery.gd")
const CALLS:=["下料","搅拌","起锅"]
const LENGTH:=443.
var h
var t:Town
var kitchen:Meals
var room:Room
var root:Control
var choose:Control
var overlay:Control
var right:Control
var clock:Label
var stove_header:Label
var stove_hint:Label
var needle:Control
var band:Control
var simmer:Button
var lid:Button
var recipes:ScrollContainer
var recipe_buttons:Dictionary={}
var picked:="porridge"
var dest:="table"
var mode:="menu"
var beats:=[]
var turns:=0
var seconds:=.0
var temperature:=0.
var window:=.0
var target:=.0
var assist:=false
var entrance:=0.
var label:Label
var timer:=0.
var source:Dictionary={}
var last_accuracy:=-1
var collection:Label

func enter(desk,recipe:="") -> void:
	h=desk
	t=h.t
	kitchen=t.dining
	if t.eligible_teacher()!="" or not t.active("kitchen"):
		h._controller=null
		h.toast(t.eligible_teacher() if t.eligible_teacher()!="" else "请先放回食堂。")
		return
	h.close()
	h.mode="cooktop"
	h.normal.hide()
	h.overlay.hide()
	h.notices.hide()
	room=Room.new()
	room.open(h.land)
	root=U.full(h.context)
	if t.pots>=t.required_meals():dest="store"
	if recipe in Meals.MENU:picked=recipe
	else:
		for id in Meals.MENU:
			if kitchen.prepare(t,id,dest).ok:picked=id;break
	_build()
	_pick(picked)

func _build() -> void:
	var top:=U.box(root,U.DARK,14,9,17,Color(1.,1.,.95,.28),6)
	U.place(top,.5,.0,-379,18,758,61)
	var head:=U.row(top,11)
	U.label(head,"河湾小灶",19,U.PAPER,true)
	clock=U.label(head,"",15,U.SUN,false,true)
	U.button(head,"食物柜",_pantry,U.TIDE,91,42)
	U.button(head,"返回食堂",cancel,U.PAPER,105,42)
	choose=U.full(root)
	var tray:=U.box(choose,U.PAPER,12,13,17,U.LINE,6)
	U.place(tray,.0,.5,18.,-265,212,550)
	var side:=U.col(tray,6)
	collection=U.label(side,"　食谱　%d / %d"%[kitchen.learned.size(),Meals.MENU.size()],17,U.IRIS,true)
	recipes=U.scroll(side,337)
	var pages:=U.col(recipes,6,true)
	for id:String in Meals.MENU:
		var data:Dictionary=Meals.MENU[id]
		var line:=U.row(pages,4)
		line.add_child(h._preview(data.art,47))
		var btn:=U.button(line,data.name,_pick.bind(id),U.SOFT,112,44,14)
		btn.focus_mode=Control.FOCUS_NONE
		U.grow(btn)
		recipe_buttons[id]=btn
		var err:=kitchen.availability(t,id)
		btn.tooltip_text=err if err!="" else data.hint
	U.line(side)
	U.wrap(side,"选食谱看实物与所需食材。值厨用班表，老师可随时开灶。",13)
	var panel:=U.box(choose,U.PAPER,15,15,16,U.LINE,7)
	U.place(panel,1.,.5,-267,-256,249,531)
	right=U.col(panel,8)
	var foot:=U.box(choose,Color(U.DARK,.932),14,8,14)
	U.place(foot,.5,1.,-294,-72,588,43)
	label=U.label(foot,"",15,U.PAPER)
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	overlay=U.full(root)

func _time_label() -> void:
	clock.text="　%s　·　今天已备 %d / %d 锅　·　食物柜 %d / %d"%[C.clock(t.minute),t.pots,t.required_meals(),kitchen.pantry.size(),kitchen.limit(t)]

func _pick(id:String) -> void:
	if is_instance_valid(recipes) and id in recipe_buttons:recipes.call_deferred("ensure_control_visible",recipe_buttons[id])
	if mode!="menu":return
	picked=id
	if dest=="boat":dest="store" if t.pots>=t.required_meals() else "table"
	if id=="bento":dest="boat"
	room.recipe(id)
	for key:String in recipe_buttons:
		U.paint(recipe_buttons[key],U.SUN if key==id else (U.SOFT if kitchen.availability(t,key)=="" else U.PAPER),14)
		recipe_buttons[key].modulate=Color.WHITE if kitchen.availability(t,key)=="" or key==id else Color(.66,.72,.71,.79)
	_refresh()

func _refresh() -> void:
	U.remove_all(right)
	collection.text="　食谱　%d / %d"%[kitchen.learned.size(),Meals.MENU.size()]
	_time_label()
	var data:Dictionary=Meals.MENU[picked]
	var made:Dictionary=kitchen.learned.get(picked,{})
	U.label(right,data.name,20,U.IRIS,true)
	U.wrap(right,data.hint,14)
	var info:=U.row(right,5)
	U.tag(info,"做过 %d 次"%made.get("count",0),U.MINT,U.IRIS,13)
	U.tag(info,"好火候 %d 次"%made.get("gold",0),U.SOFT,U.CINNAMON,13)
	U.line(right)
	for key:String in data.items:
		var available:=t.available(key,dest=="table")
		var n:int=data.items[key]
		var row:=U.row(right,4)
		U.label(row,C.name_of(key),15,U.INK,true,true)
		U.label(row,"%d / %d"%[available,n],15,U.IRIS if available>=n else U.DANGER,true)
	if dest!="boat":
		var where:=U.row(right,6)
		U.grow(U.button(where,"今晚上桌",_place.bind("table"),U.MINT if dest=="table" else U.SOFT,0,38,14))
		U.grow(U.button(where,"存食物柜",_place.bind("store"),U.MINT if dest=="store" else U.SOFT,0,38,14))
		U.wrap(right,"每锅四份　·　"+Meals.effect(data.bonus),14,U.INK)
	else:U.wrap(right,"现有便当 %d 份。直接装盒，不占用食物柜。"%t.items.bento,14,U.IRIS)
	var result:=kitchen.prepare(t,picked,dest)
	if not result.ok:U.wrap(right,result.message,14,U.DANGER)
	elif dest=="store":U.wrap(right,"不动用预留的食材。可保存到 "+C.date(t.day+2)+" 晚餐。",14)
	elif dest=="table":U.wrap(right,"优先使用给厨房预留的食材。晚餐时按在镇出勤人数分配。",14)
	U.spacer(right)
	if dest!="boat":U.button(right,"亲手掌火",_start,U.IRIS,0,43,16).disabled=not result.ok
	U.button(right,"装好便当" if dest=="boat" else "直接出锅",_finish.bind(false),U.SUN if dest=="boat" else U.MINT,0,39,15).disabled=not result.ok
	var activity:=t.staff.active_job(room.chef) if room.chef!="" else {}
	var name:="今天自己下厨" if room.chef=="" else ("值厨　" if activity.get("job","")=="chef" else "试吃　")+C.name_of(room.chef)
	label.text=name+"　·　"+("在码头预约时可以选择带便当。" if dest=="boat" else "掌火成功额外恢复心情 2、减轻压力 1。")

func _place(where:String) -> void:
	dest=where
	_refresh()

func _start() -> void:
	if mode!="menu":return
	var plan:=kitchen.prepare(t,picked,dest)
	if not plan.ok:h.toast(plan.message);return
	choose.hide()
	mode="simmer"
	h.get_viewport().gui_release_focus()
	room.begin()
	turns=0
	last_accuracy=-1
	seconds=0.
	beats=[]
	var base:=int(Meals.MENU[picked].heat)
	var setting:=[.0,.24,.52,.78][base] as float
	source={"targets":[minf(.81,setting+.19),maxf(.206,setting-.127),setting],"dest":dest,"id":picked}
	var panel:=U.box(overlay,U.PAPER,20,14,20,U.LINE,9)
	U.place(panel,.5,1.,-314,-226,628,201)
	var items:=U.col(panel,9)
	var line:=U.row(items,9)
	stove_header=U.label(line,"",18,U.IRIS,true,true)
	simmer=U.button(line,"",_slow,U.SOFT,93,34,14)
	simmer.focus_mode=Control.FOCUS_NONE
	var meter:=U.row(items,12)
	U.label(meter,"小火",15,U.CINNAMON,true)
	var frame:=U.box(meter,U.SOFT,0,0,9)
	U.size_of(frame,LENGTH,27)
	var pitch:=Control.new()
	frame.add_child(pitch)
	band=U.box(pitch,U.FOAM,0,0,7)
	needle=U.box(pitch,U.DANGER,0,0,4)
	U.label(meter,"大火",15,U.CINNAMON,true)
	stove_hint=U.label(items,"",14,U.MUTED)
	var actions:=U.row(items,9)
	U.grow(U.button(actions,"直接出锅",_finish.bind(false),U.SOFT,0,44))
	lid=U.button(actions,"",_press,U.IRIS,256,44,16)
	lid.focus_mode=Control.FOCUS_NONE
	_round()

func _round() -> void:
	seconds=.0
	entrance=.343 if turns==0 else .207
	timer=0.
	target=source.targets[turns]
	window=.167 if assist else .106
	U.place(band,.0,.0,LENGTH*(target-window),0.,LENGTH*2.*window,27.)
	var op:String=(["下锅","翻面","起锅"] if picked=="roll" else (["入炉","加热","出炉"] if picked=="lantern" else CALLS))[turns]
	stove_header.text=Meals.MENU[picked].name+"　·　"+op+"　%d / 3"%(turns+1)
	simmer.text="慢速　"+("开" if assist else "关")
	lid.text=op+"   /   空格"
	stove_hint.text="指针进入绿色区时按空格或点击按钮。每次取最合适的火候。"

func _slow() -> void:
	assist=not assist
	window=.167 if assist else .106
	U.place(band,.0,.0,LENGTH*(target-window),0.,LENGTH*2.*window,27.)
	simmer.text="慢速　"+("开" if assist else "关")

func _press() -> void:
	if mode!="simmer" or entrance>0:return
	var good:=absf(temperature-target)<=window
	beats.append(good)
	room.beat(turns)
	h._tone("handful" if good else "soft_click")
	if turns>=2:
		_finish(beats.count(true)>=2)
		return
	turns+=1
	_round()
	timer=.57
	stove_hint.text="这一轮火候正好。再来一次。" if good else "这一轮火候偏了。等指针转回来再按就好。"

func tick(dt:float) -> void:
	if mode!="simmer":return
	entrance=maxf(0.,entrance-dt)
	timer=maxf(0.,timer-dt)
	if entrance<=.0:seconds+=minf(dt,.088)*(.573 if assist else 1.)
	temperature=.5-.5*cos(seconds*(1.711+.18*turns))
	U.place(needle,.0,.0,temperature*LENGTH-4.,-3.,8.,33.)
	var within:=absf(temperature-target)<=window
	room.heat=temperature
	lid.disabled=entrance>0.
	if last_accuracy!=int(within):
		last_accuracy=int(within)
		U.paint(lid,U.SUN if within else U.IRIS,16)
	if timer<=0.:
		var degrees:="正合适　·　现在按下" if within else ("偏小　·　再等一等" if temperature<target else "偏大　·　等回落")
		stove_hint.text="火候"+degrees+"　　已经掌握 %d 次，命中两次有额外恢复。"%beats.count(true)

func _finish(gold:bool) -> void:
	if mode not in ["menu","simmer"]:return
	var result:=kitchen.cook(t,picked,dest,gold)
	if not result.ok:
		h.toast(result.message)
		_back()
		return
	mode="done"
	h._save_now()
	choose.hide()
	U.remove_all(overlay)
	room.finish(gold)
	_time_label()
	var toast:=U.box(overlay,U.PAPER,18,15,17,U.LINE,8)
	U.place(toast,.5,1.,-294,-157,588,134)
	var note:=U.col(toast,8)
	U.label(note,result.message,17,U.IRIS,true)
	var why:="下次在河湾码头选择便当，就能替代普通口粮。" if dest=="boat" else ("火候正好，每位食用者心情再 +2、压力再 −1。" if gold else "做好的饭已经留好，开饭时每锅可以照顾四人。")
	U.wrap(note,why,14)
	var nav:=U.row(note,7)
	U.grow(U.button(nav,"回到镇上",_exit,U.SOFT))
	U.grow(U.button(nav,"看看食物柜",_pantry,U.MINT))
	U.grow(U.button(nav,"再做一道",_back,U.IRIS))

func _back() -> void:
	mode="menu"
	choose.show()
	U.remove_all(overlay)
	room.reset()
	if t.pots>=t.required_meals():dest="store"
	_pick(picked)

func _pantry() -> void:
	_exit()
	h.visit_ui("pantry")

func _exit() -> void:
	mode="closed"
	room.close()
	h.context.remove_child(root)
	root.queue_free()
	h._controller=null
	h.close()
	h._area_buttons()

func cancel() -> void:
	_exit()
	h.visit_ui("kitchen")

func event(e:InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE:
				if mode=="simmer":_back()
				else:cancel()
			KEY_SPACE,KEY_ENTER,KEY_KP_ENTER:
				if mode=="simmer":_press()
				elif mode=="done":_back()
			KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6,KEY_7,KEY_8:
				if mode=="menu":_pick(Meals.MENU.keys()[e.keycode-KEY_1])
			_:return
	elif e is InputEventMouseButton and e.pressed and e.button_index==1:
		if mode=="simmer":
			var p:Vector2=h.land.camera.unproject_position(Room.POT+Vector3.UP*.368)
			if p.distance_to(e.position)<124.:_press()
	else:return
	h.get_viewport().set_input_as_handled()
