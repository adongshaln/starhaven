extends RefCounted
## Work on the planted model in its actual field. Only the time charged by the
## selected action advances. The normal field view is restored on leaving.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const F=preload("res://scripts/settlement/Fields.gd")
const G=preload("res://scripts/settlement/Orchard.gd")
const T=preload("res://scripts/settlement/Town.gd")
var h
var w
var t:T
var g:G
var roots:Control
var target:=""
var group:=""
var origin:Dictionary
var saved:=[]
var angle:=-.246
var ids:=[]
var occluders:Dictionary={}
var action:=""
var zoom:=4.91
var message:=""

func enter(desk,id:String) -> void:
	h=desk
	w=h.land
	t=h.t
	g=t.orchard
	origin=h.here.duplicate(true)
	saved=[w.zone,w._target,w._zoom,w._aim_pitch,w._aim_yaw]
	group=G.region(t.layout.pieces[id])
	ids=g.active(t,group)
	h.close()
	var area:String=w.content_zone(id)
	if area!=w.zone:w.switch_zone(area,id)
	h.mode="orchard"
	h.normal.hide()
	h.overlay.hide()
	h.notices.hide()
	w._marker.hide()
	w._spot.hide()
	roots=U.full(h.context)
	_select(id,true)

func _select(id:String,snap:=false) -> void:
	target=id
	message=""
	_frame(snap)
	_draw()

func _frame(snap:=false) -> void:
	var v:Vector3=w.pos(target)
	var stage:=G.phase(g.trees[target],t.day)
	var y:=.827 if stage=="scion" else 1.047 if stage=="young" else 1.32
	var right:=Vector3(cos(angle),0.,-sin(angle))
	w._set_shot(v+Vector3.UP*y+right*zoom*.174,zoom,.495,angle,snap)
	_uncover()
	# Give the selected tree space even if a tall building faces its row.
	var facing:=Vector3(sin(angle)*cos(.495),sin(.495),cos(angle)*cos(.495))
	for id in w._site_bounds:
		if id==target or id not in w.sites:continue
		var bounds:AABB=w._site_bounds[id]
		if bounds.get_center().distance_to(v)>13.:continue
		if bounds.grow(.475).intersects_segment(v+Vector3.UP*.558,v+Vector3.UP*.558+facing*14.)==null:continue
		for mesh:MeshInstance3D in w.sites[id].find_children("*","MeshInstance3D",true,false):
			occluders[mesh]=mesh.transparency
			mesh.transparency=.882

func _uncover() -> void:
	for part in occluders:
		if is_instance_valid(part):part.transparency=occluders[part]
	occluders.clear()

func _turn(by:float) -> void:
	angle=wrapf(angle+by,-PI,PI)
	_frame()

func _next(direction:int) -> void:
	if ids.size()>1:_select(ids[posmod(ids.find(target)+direction,ids.size())])

func _draw() -> void:
	U.remove_all(roots)
	var p:Dictionary=g.trees[target]
	var stage:=G.phase(p,t.day)
	var spec:Dictionary=C.FRUIT[p.crop]
	var panel:=U.box(roots,U.PAPER,18,16,19,U.LINE,7)
	U.place(panel,1.,.5,-378,-247,350,494)
	var right:=U.col(panel,9)
	var heading:=U.row(right,6)
	U.label(heading,C.name_of(spec.tree),22,U.IRIS,true,true)
	U.tag(heading,C.SEASONS[spec.season]+"季结果",U.MINT,U.IRIS,14)
	U.wrap(right,G.status(p,t.day),17,U.INK)
	var facts:=U.col(U.box(right,U.MINT,13,11,13),6)
	var detail:="%d 份 / 批　·　已收 %d 份"%[spec["yield"]+int(p.trained>0),p.picked]
	if p.ripe:
		detail="本批按现价献祭约 %d 点"%t.farm.estimate(p.crop,p.ripe,p.grade)
	U.label(facts,detail,15,U.IRIS,true)
	var forecast:="已成熟，可以留到下季再摘。" if p.ripe else "按时浇水，最快 "+C.date(G.next_pick(p,t.day,t.minute+G.minutes(t,"water")>1080. and not p.wet))+" 采摘。"
	U.wrap(facts,forecast,14,U.IRIS)
	if stage in ["flower","green"]:
		var note:="已授粉" if p.pollinated else "未授粉"
		if stage=="flower" and not p.pollinated:
			var close:=g.neighbors(t,target,true)
			var watered:=close.filter(func(key):return g.trees[key].wet)
			note="傍晚自然授粉" if watered and p.wet else "6 米内开花 %d 株"%close.size()
		U.wrap(facts,note+"　·　"+("已追肥" if p.fertile else "可追肥"),14,U.IRIS)
	else:
		U.wrap(facts,"根滴管 "+("明早启用" if p.drip>t.day else ("已装" if p.drip>0 else "未装"))+"　·　"+("已整枝" if p.trained>0 else "未整枝"),14,U.IRIS)
	U.line(right)
	var explanation:=""
	match stage:
		"ripe":explanation="点击果树或按空格采摘。采下后入仓，可预留、加工或献祭。"
		"flower":explanation="相距 6 米内的同种花树都浇透，傍晚会自然授粉。也可单株授粉。"
		"green":explanation="青果还需要水。授粉和追肥各提升一级品质，一批可施一次肥。"
		"leaf","winter":explanation="养树或冬眠时无需浇水。树长成后整枝，以后每批多收一份。"
		_:explanation="每天 18 时前浇透，午夜养根一天。落叶树冬季休眠，蜜橘继续生长。"
	var todo:=U.wrap(right,message if message!="" else explanation,15,U.CINNAMON if message!="" else U.INK)
	todo.custom_minimum_size.y=56.
	U.spacer(right)
	action=""
	var ops:=[]
	if stage=="ripe":ops.append("harvest")
	elif G.needs(p,t.day):
		ops.append("water")
		if stage=="flower":ops.append("dust")
		if stage in ["flower","green"]:ops.append("manure")
	elif not p.trained:ops.append("prune")
	if not p.drip:ops.append("drip")
	var primary:=U.row(right,6)
	var secondary:=U.row(right,6)
	for i in ops.size():
		var op:String=ops[i]
		var reason:=g.issue(t,target,op)
		if reason=="" and action=="" and op in ["water","harvest"]:action=op
		var text:String=G.ACTIONS[op]+" %d 分"%G.minutes(t,op)
		if op=="water" and p.wet:text="已浇水"
		elif op=="dust" and p.pollinated:text="已授粉"
		elif op=="manure" and p.fertile:text="已施肥"
		var button:=U.button(primary if i<2 else secondary,text,_perform.bind(op),U.IRIS if op==action else U.SOFT,0,42,15)
		U.grow(button)
		button.disabled=reason!=""
		button.tooltip_text=reason if reason!="" else ("消耗 "+C.pretty(G.DRIP) if op=="drip" else "消耗一份堆肥" if op=="manure" else G.ACTIONS[op])
	primary.visible=ops.size()>0
	secondary.visible=ops.size()>2
	if "drip" in ops or "manure" in ops:
		var materials:="滴管　20 点 / 铜锭 1 / 木料 1" if "drip" in ops else ""
		if "drip" in ops and g.issue(t,target,"drip")!="":
			if t.staff.best("水利")<2:materials="滴管需水利 2 级"
			elif not t.farm.beds(t,group):materials="滴管需接通供水"
			elif t.missing(G.DRIP)!="":materials="滴管　"+t.missing(G.DRIP)
		if "manure" in ops:materials+=("　·　" if materials!="" else "")+"追肥　堆肥 1"
		U.wrap(right,materials,13,U.MUTED)
	var utility:=U.row(right,6)
	U.grow(U.button(utility,"搬迁与收纳",_jump.bind("property",{"id":target}),U.SOFT,117,39))
	U.grow(U.button(utility,"安排同学",_jump.bind("staff",{"job":"orchard","group":group}),U.MINT,118,39))
	var nav:=U.row(right,6)
	U.grow(U.button(nav,"‹  上一株",_next.bind(-1),U.SOFT,83)).disabled=ids.size()<2
	U.label(nav,"%d / %d"%[ids.find(target)+1,ids.size()],15,U.IRIS,true)
	U.grow(U.button(nav,"下一株  ›",_next.bind(1),U.SOFT,83)).disabled=ids.size()<2
	var top:=U.box(roots,U.DARK,14,9,16,Color(1,1,.9,.2),6)
	U.place(top,.0,.0,28,23,693,62)
	var line:=U.row(top,10)
	U.button(line,"‹  返回",cancel,U.TIDE,85,41)
	U.label(line,F.region_name(group)+"　/　"+C.clock(t.minute),18,U.CLOUD,true,true)
	U.label(line,"粮仓 %d / %d"%[t.farm.count(),t.capacity()],15,U.CLOUD)
	U.button(line,"巡园簿",_jump.bind("grove",{"group":group}),U.MINT,84,41)
	U.button(line,"果苗铺",_jump.bind("grove",{"group":group,"tab":1}),U.SUN,84,41)
	var foot:=U.row(roots,7)
	U.place(foot,.0,1.,28,-67,226,43)
	U.button(foot,"Q   左转",_turn.bind(-.572),U.DARK,101,41)
	U.button(foot,"E   右转",_turn.bind(.572),U.DARK,101,41)

func _perform(op:String) -> void:
	var result:=g.manual(t,target,op)
	message=result.message
	if result.ok:
		h.handle(result,false,false)
		h._save_now()
		w.update_layout()
		_frame()
	_draw()

func event(e:InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE:cancel()
			KEY_Q:_turn(-.572)
			KEY_E:_turn(.572)
			KEY_LEFT:_next(-1)
			KEY_RIGHT:_next(1)
			KEY_SPACE:
				if action!="":_perform(action)
	elif e is InputEventMouseButton and e.pressed:
		match e.button_index:
			MOUSE_BUTTON_RIGHT:cancel()
			MOUSE_BUTTON_LEFT:
				var chosen:String=w.pick(e.position)
				if chosen==target and action!="":_perform(action)
				elif chosen in ids and chosen!=target:_select(chosen)
			MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP:
				zoom=clampf(zoom+(.351 if e.button_index==MOUSE_BUTTON_WHEEL_DOWN else -.351),3.551,7.481)
				_frame()

func _jump(page:String,options:Dictionary) -> void:
	_end()
	h.visit_ui(page,options)
	if origin and origin.page!=page:h.history.append(origin)

func _end() -> void:
	_uncover()
	h.context.remove_child(roots)
	roots.queue_free()
	h._controller=null
	if w.zone!=saved[0]:w.switch_zone(saved[0])
	w._set_shot(saved[1],saved[2],saved[3],saved[4],true)
	h.close()
	h._area_buttons()

func cancel() -> void:
	_end()
	if origin:h.visit_ui(origin.page,origin.args)
