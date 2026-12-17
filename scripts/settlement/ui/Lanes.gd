extends RefCounted
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const Route=preload("res://scripts/settlement/view/RouteRibbon.gd")
const LABELS:={"route":"车道","plant":"机播","reap":"机收"}
var h
var w
var t:Town
var group:=""
var kind:="route"
var groups:=[]
var prior:=[]
var zone:=""
var controls:Control
var model:Route
var job:Dictionary={}
var report:Dictionary={}
var cabin:Label
var tabs:Dictionary={}
var limits:Label
var header:Label
var notice:Label
var action:Button
var status:Label
var play:Button
var action_bar:Control
var clip:HSlider
var selected:=""
var return_page:Dictionary={}
var check:Button
var clock_hint:Label

func enter(host,field:="",order:Dictionary={}) -> void:
	h=host
	w=h.land
	t=h.t
	for tag:String in t.farm.groups():
		if tag.begins_with("n"):groups.append(tag)
	if groups.is_empty() or t.eligible_teacher()!="":
		h._controller=null
		h.toast(t.eligible_teacher() if t.eligible_teacher()!="" else "先开垦一片北原农田。")
		return
	var active:=t.vehicle_order()
	selected=order.get("who",active.get("who",""))
	var v:String=field if field!="" else active.get("group",h.target_group)
	group=v if v in groups else groups.front()
	job=order.duplicate()
	if not job.is_empty():kind=job.job
	return_page=h.here.duplicate(true)
	zone=w.zone
	prior=[w._target,w._zoom,w._aim_pitch,w._aim_yaw]
	h.close()
	h.mode="lanes"
	h.normal.hide()
	h.overlay.hide()
	h.notices.hide()
	if w.zone!="north":w.switch_zone("north")
	_build()
	_update(true)

func _build() -> void:
	controls=U.full(h.context)
	var strip:=U.box(controls,U.DARK,14,10,16,Color(1.,1.,.93,.32),5)
	U.place(strip,.5,0.,-361,18,722,64)
	var row:=U.row(strip,10)
	U.label(row,"北原车道",18,U.CLOUD,true)
	U.button(row,"‹",_cycle.bind(-1),U.TIDE,44,40,20).disabled=groups.size()==1
	cabin=U.label(row,"",16,U.PAPER,true,true)
	cabin.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	U.button(row,"›",_cycle.bind(1),U.TIDE,45,40,20).disabled=groups.size()==1
	for k:String in LABELS:tabs[k]=U.button(row,LABELS[k],_tab.bind(k),U.MINT,67,41)
	U.button(row,"返回",cancel,U.PAPER,76,41)
	var box:=U.box(controls,U.PAPER,15,15,16,U.LINE,7)
	U.place(box,0.,.5,19,-239,261,478)
	var column:=U.col(box,8)
	header=U.label(column,"",18,U.IRIS,true)
	limits=U.wrap(column,"",15,U.INK)
	U.line(column)
	notice=U.wrap(column,"",14,U.MUTED)
	U.line(column)
	status=U.wrap(column,"",14,U.IRIS)
	U.spacer(column)
	var line:=U.row(column,6)
	U.grow(U.button(line,"往返全程",_focus.bind("road"),U.SOFT,0,37,14))
	U.grow(U.button(line,"田间路线",_focus.bind("field"),U.SOFT,0,37,14))
	var eyes:=U.row(column,6)
	U.grow(U.button(eyes,"看棚门",_focus.bind("yard"),U.SOFT,0,37,14))
	check=U.button(eyes,"查看阻挡",_focus.bind("failed"),U.BLUSH,0,37,14)
	U.grow(check)
	play=U.button(column,"实地试走",_test,U.MINT,0,42)
	action=U.button(column,"安排机耕",_propose,U.IRIS,0,43)
	var plate:=U.box(controls,U.DARK,14,10,14,Color(1.,1.,.88,.18),5)
	U.place(plate,.5,1.,-286,-86,572,58)
	action_bar=U.row(plate,10)
	clock_hint=U.label(action_bar,"",15,U.PAPER,false,true)
	clock_hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	clip=HSlider.new()
	action_bar.add_child(clip)
	U.size_of(clip,233,28)
	clip.max_value=1000.
	clip.step=1.
	clip.value_changed.connect(_slider)

func _cycle(delta:int) -> void:
	group=groups[posmod(groups.find(group)+delta,groups.size())]
	_update()

func _tab(key:String) -> void:
	kind=key
	_update()

func _update(snap:=false) -> void:
	if is_instance_valid(model):w._replace(model)
	group=group if group in groups else groups.front()
	var active:=t.vehicle_order()
	var actual:bool=active.get("group","")==group and active.has("drive") and active.job==kind
	var id:String=selected if selected!="" else (t.staff.drivers[0] if not t.staff.drivers.is_empty() else t.staff.roster[0])
	var crop:String=job.get("crop",t.farm.selected)
	var plan:={"group":group,"job":kind,"who":id,"crop":crop}
	if actual:
		report=active.duplicate()
		report.ok=true
		report.n=report.plots.size()
	elif kind=="route":report=t.road_plan(group)
	else:report=t.field_plan(plan,false)
	for key in tabs:U.paint(tabs[key],U.SUN if key==kind else U.TIDE)
	cabin.text=t.farm.region_name(group)
	var count:=t.farm.members(group).size()
	var n:int=report.get("plots",[]).size()
	header.text="车道可用" if report.ok else "暂不能机耕"
	if actual:header.text=C.name_of(active.who)+"正在"+LABELS[kind]
	var label:String=LABELS[kind]+(" · "+C.name_of(crop) if kind=="plant" else "")
	limits.text="%s　%d / %d 畦\n"%[label,n,count]
	if report.ok:
		limits.text+="全程 %.1f 米，田间 %.1f 米"%[report.drive.get("total",0.),report.drive.get("inside",0.)]
		header.add_theme_color_override("font_color",U.IRIS)
		notice.text="青色为去程，金色为田间作业，蓝色为返程。"
		if kind=="route":notice.text+="这里只检查道路和田框，收成或空畦需单独核对。"
		else:
			notice.text+="按当前田况，作业费 %d 点。"%report.fee
			if kind=="plant":notice.text+="种子 %d 点。"%report.seed_sum
			elif kind=="reap":notice.text+="预计入仓 %d 份。"%report.incoming
	else:
		limits.text+=report.message
		header.add_theme_color_override("font_color",U.DANGER)
		notice.text="车道至少四格宽，棚门外留出调头空间。机耕不通的田仍可手工照料。"
	var drivers:=PackedStringArray()
	for who:String in t.staff.drivers:drivers.append(C.name_of(who))
	status.text=("持证　"+"、".join(drivers)) if drivers else "还没有同学取得驾驶证。"
	if not t.tractor:status.text+="\n尚未购入拖拉机。"
	elif not actual:status.text+="\n开工前会再次核对田况。"
	if not t.active("shed"):action.text="查看农机棚图纸"
	elif not t.tractor or t.staff.drivers.is_empty():action.text="学园研修与购车"
	elif job.is_empty():action.text="安排班表"
	else:action.text="回到排班"
	play.disabled=not report.ok
	check.disabled=report.ok or not (report.has("partial") or report.has("blocked") or report.message.contains("棚"))
	if not report.ok:w._roadside()
	model=Route.new()
	model.display(w,report,group,kind)
	_focus("road" if report.ok else ("failed" if not check.disabled else "field"),snap)

func _focus(key:String,snap:=false) -> void:
	model.aim(key,snap)
	clip.hide()
	play.text="实地试走"
	clock_hint.text="点击田块切换　·　右键拖动　·　滚轮缩放　·　Q / E 旋转"

func _test() -> void:
	if not report.ok:return
	if model.follow:model.running=not model.running
	else:model.demo()
	play.text="暂停试走" if model.running else "继续试走"
	clip.show()

func _slider(value:float) -> void:
	if model.follow:
		model.scroll=value*.001
		model.running=false
		model.tick(.0,true)
		play.text="继续试走"

func tick(dt:float) -> void:
	if not is_instance_valid(model) or not model.follow:return
	model.tick(dt)
	clip.set_value_no_signal(model.scroll*1000.)
	clock_hint.text="%s　%d%%　·　试走不耗时、不扣费"%[model.station,roundi(model.scroll*100)]

func event(e:InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE:cancel()
			KEY_LEFT,KEY_RIGHT:_cycle(1 if e.keycode==KEY_RIGHT else -1)
			KEY_R:_focus("road")
			KEY_Q,KEY_E:w._aim_yaw+=.178 if e.keycode==KEY_E else -.178
			KEY_SPACE:_test()
			_:return
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index==1:
			var lot:=B.at_lot(B.cell(w.ground(e.position,.243)))
			if "n"+str(lot) in groups:
				group="n"+str(lot)
				_update()
				_focus("field")
		if e.button_index in [4,5]:w._zoom=clampf(w._zoom*(.87 if e.button_index==4 else 1.15),5.,169.)
	elif e is InputEventMouseMotion and e.button_mask&MOUSE_BUTTON_MASK_RIGHT:
		if model.follow:model.follow=false;_focus("field")
		w.pan(-e.relative*w.camera.size/h.root.size.y)
	else:return
	h.get_viewport().set_input_as_handled()

func _end() -> void:
	w._replace(model)
	if w.zone==zone:w._roadside()
	if w.zone!=zone:w.switch_zone(zone)
	w._set_shot(prior[0],prior[1],prior[2],prior[3],true)
	h._controller=null
	h.context.remove_child(controls)
	controls.queue_free()
	h.close()
	h._area_buttons()

func _propose() -> void:
	_end()
	if not t.active("shed"):h.visit_ui("blueprint",{"id":"shed"})
	elif not t.tractor or t.staff.drivers.is_empty():h.visit_ui("academy")
	elif job.is_empty():h.visit_ui("staff",{"group":group,"job":kind if kind!="route" else ""})
	else:
		var data:Dictionary=job.duplicate()
		data.group=group
		data.id=data.who
		if kind!="route":data.job=kind
		h.visit_ui("shift",data)

func cancel() -> void:
	_end()
	if not return_page.is_empty():h.visit_ui(return_page.page,return_page.args)
