extends RefCounted
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const T=preload("res://scripts/settlement/Town.gd")
const Room=preload("res://scripts/settlement/view/Wintergarden.gd")
const VERBS:={"sow":"播种","water":"浇水","harvest":"收获","fertilize":"堆肥"}
var t:T
var room:Room
var h
var world
var controls:Control
var current:=""
var seed:=""
var mode:="smart"
var crop_buttons:Dictionary={}
var tools:Dictionary={}
var bulk_buttons:Dictionary={}
var summary:Label
var time:Label
var header:Label
var detail:Label
var plant_info:Label
var todo:Button
var name_tag:Label

func enter(desk) -> void:
	h=desk
	t=h.t
	world=h.land
	if not t.active("glasshouse") or t.eligible_teacher()!="":
		h._controller=null
		h.toast("请先把温室放回地面" if not t.active("glasshouse") else t.eligible_teacher())
		return
	h.target_group="glass"
	h.close()
	h.mode="hothouse"
	h.normal.hide()
	h.overlay.hide()
	h.notices.hide()
	room=Room.new()
	room.open(world)
	seed=t.farm.selected
	if t.farm.seed_issue(t,seed,"glass")!="":seed="wheat"
	current=h.current_plot if h.current_plot in t.farm.members("glass") else "glass0"
	_build()
	_redraw()

func _build() -> void:
	controls=U.full(h.context)
	var top:=U.box(controls,U.DARK,14,10,17,Color(1,1,.95,.32),5)
	U.place(top,.5,.0,-346.,18.,692.,60.)
	var row:=U.row(top,9)
	U.label(row,"暖光温室",19,U.CLOUD,true)
	time=U.label(row,"",15,U.MINT,false,true)
	U.button(row,"水利",_visit.bind("irrigation"),U.TIDE,74)
	U.button(row,"班表",_visit.bind("staff"),U.TIDE,74)
	U.button(row,"出门",cancel,U.MINT,81)
	var seeds:=U.box(controls,U.PAPER,11,14,16,U.LINE,6)
	U.place(seeds,.0,.5,19,-255,198,510)
	var options:=U.col(seeds,5)
	U.label(options,"　四季种子",17,U.IRIS,true)
	for id:String in C.CROPS:
		var line:=U.row(options,5)
		line.add_child(h._preview("sample_"+id,41))
		var cost:=int(C.CROPS[id].seed)
		var button:=U.button(line,C.name_of(id)+("　%d 点"%cost if cost>0 else "　留种"),_select_seed.bind(id),U.SOFT,112,42,15)
		U.grow(button)
		crop_buttons[id]=button
		button.focus_mode=Control.FOCUS_NONE
	U.line(options)
	plant_info=U.wrap(options,"",14)
	var shelf:=U.box(controls,U.PAPER,14,14,15,U.LINE,6)
	U.place(shelf,1.,.5,-254,-203,235,406)
	var facts:=U.col(shelf,8)
	header=U.label(facts,"",17,U.INK,true)
	detail=U.wrap(facts,"",14,U.IRIS)
	todo=U.button(facts,"",_one,U.IRIS,0,42)
	U.line(facts)
	U.label(facts,"整棚照料",16,U.INK,true)
	for op:String in VERBS:
		bulk_buttons[op]=U.button(facts,"",_all.bind(op),U.MINT,0,38,14)
	summary=U.wrap(facts,"",14,U.MUTED)
	var bar:=U.box(controls,U.PAPER,12,9,17,U.LINE,6)
	U.place(bar,.5,1.,-260,-91,520,66)
	var actions:=U.row(bar,7)
	for op:String in ["smart","sow","water","harvest","fertilize"]:
		var btn:=U.button(actions,VERBS.get(op,"随手"),_tool.bind(op),U.SOFT,92,47,16)
		btn.focus_mode=Control.FOCUS_NONE
		tools[op]=btn
	var chip:=U.box(controls,Color(U.DARK,.948),14,9,14)
	U.place(chip,.5,1.,-238,-142,476,39)
	chip.mouse_filter=Control.MOUSE_FILTER_IGNORE
	name_tag=U.label(chip,"",14,U.PAPER)
	name_tag.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER

func _select_seed(key:String) -> void:
	seed=key
	t.farm.selected=seed
	t.pulse("select")
	_tool("sow")

func _tool(action:String) -> void:
	mode=action
	_redraw()

func _op(id:String) -> String:
	return t.smart_for(id) if mode=="smart" else mode

func _redraw() -> void:
	room.update()
	room.mark(current)
	time.text="　%s　%s　·　%d 点"%[C.date(t.day),C.clock(t.minute),t.points]
	for key:String in tools:U.paint(tools[key],U.IRIS if key==mode else U.SOFT,16)
	for key:String in crop_buttons:
		var b:Button=crop_buttons[key]
		var err:=t.farm.seed_issue(t,key,"glass")
		b.disabled=err!=""
		b.tooltip_text=err
		U.paint(b,U.SUN if key==seed else U.SOFT)
	var c:Dictionary=C.CROPS[seed]
	plant_info.text="种下%s，%d 天后收 %d 份。"%[c.name,c.days,c["yield"]]
	if seed=="tomato":plant_info.text+="可二次采收。"
	var p:Dictionary=t.farm.plots[current]
	header.text="%02d　%s"%[p.index+1,"空畦" if p.crop=="" else C.name_of(p.crop)]
	detail.text="肥力 %d / 3　·　%s"%[p.fertility,"已预浇" if p.prewater else ("已浇水" if p.wet else "土壤干燥")]
	if p.crop!="":detail.text+="\n"+("可以收获" if p.ready else "生长 %d / %d 天"%[p.age,p.days])
	else:detail.text+="\n可以播种或堆肥"
	var act:=_op(current)
	var error:=t.direct_issue(current,act,seed) if act in VERBS or act=="calendar" else "作物正在生长"
	if act=="inspect" and p.crop=="" and "glass" in t.rotation.plans:error=t.rotation.explain(t,current)
	todo.disabled=error!=""
	todo.text=VERBS.get(act,"")+"这一畦" if error=="" else (error if error.length()<=12 else "暂不可用")
	if act=="calendar" and error=="":todo.text="按历播"+C.name_of(t.rotation.next_seed(t,current))
	todo.tooltip_text=error
	for op:String in VERBS:
		var calendar:=op=="sow" and mode=="smart" and "glass" in t.rotation.plans
		var q:=t.manual_quote(t.farm.members("glass"),"calendar" if calendar else op,seed)
		var count:int=q.ids.size() if q.ok else 0
		var button:Button=bulk_buttons[op]
		button.disabled=not q.ok
		button.text="%s %d 畦"%["按历播种" if calendar else VERBS[op],count]+("　%d 分钟"%q.minutes if q.ok else "")
		if q.ok and q.cost:button.text+="  -%d 点"%q.cost
		button.tooltip_text=q.message
	summary.text="棚内不接雨。明晨喷灌 %d 畦。"%t.farm.water_report(t,t.day+1).groups.get("glass",[]).size()
	name_tag.text="左键照料　·　右键查看田况　·　Q / E 转动视角"

func _work(ids:Array,op:String) -> void:
	if op not in VERBS and op!="calendar":return
	var result:=t.manual(ids,op,seed)
	if h.handle(result,false,false):
		if not t.manual_quote(t.farm.members("glass"),mode,seed).ok:mode="smart"
		for id:String in result.ids:
			var at:=room.position_for(id)
			if op=="water":world._water(at)
			if op=="harvest":world._fly(result.crop,at+Vector3.UP*.33,at+Vector3(.15,1.02,1.79))
	_redraw()
	name_tag.text=result.message

func _one() -> void:
	_work([current],_op(current))

func _all(op:String) -> void:
	_work(t.farm.members("glass"),"calendar" if op=="sow" and mode=="smart" and "glass" in t.rotation.plans else op)

func event(e:InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE:cancel()
			KEY_C:_visit("rotation")
			KEY_1,KEY_2,KEY_3,KEY_4,KEY_5:_tool(tools.keys()[e.keycode-KEY_1])
			KEY_Q,KEY_E:world._aim_yaw=clampf(world._aim_yaw+(.151 if e.keycode==KEY_E else -.151),-.58,.58)
			_:return
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index in [1,2]:
			var id:=room.pick(e.position)
			if id!="" and id in t.farm.plots:
				current=id
				h.current_plot=id
				_redraw()
				if e.button_index==1:_one()
		elif e.button_index in [4,5]:
			world._zoom=clampf(world._zoom+(-.55 if e.button_index==4 else .55),8.,13.)
	elif e is InputEventMouseMotion:
		var id:=room.pick(e.position)
		if id!="" and id in t.farm.plots:
			var p:Dictionary=t.farm.plots[id]
			var act:=_op(id)
			var err:=t.direct_issue(id,act,seed) if act in VERBS else ""
			name_tag.text="第 %d 畦　·　%s　·　%s"%[p.index+1,C.name_of(p.crop) if p.crop!="" else "空畦",VERBS.get(act,"查看") if err=="" else err]
			if act=="sow":name_tag.text+=C.name_of(seed)
			if act=="calendar":name_tag.text+="种植历 · "+C.name_of(t.rotation.next_seed(t,id))
		else:name_tag.text="左键照料　·　右键查看田况　·　Q / E 转动视角"
	else:return
	h.get_viewport().set_input_as_handled()

func _visit(page:String) -> void:
	cancel()
	h.visit_ui(page,{"group":"glass"})

func cancel() -> void:
	room.close()
	h.context.remove_child(controls)
	controls.queue_free()
	h._controller=null
	h.close()
	h._area_buttons()
