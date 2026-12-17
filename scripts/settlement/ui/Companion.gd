extends RefCounted
## A live observer, never a second actor. Opening it cannot assign a task or
## cross the first bell. Only the normal clock or an explicit time skip can.
const C=preload("res://scripts/settlement/Charter.gd")
const S=preload("res://scripts/settlement/School.gd")
const F=preload("res://scripts/settlement/Fields.gd")
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const Camera=preload("res://scripts/settlement/view/FollowCamera.gd")
const REST_LABELS:={"read":"看书","tea":"喝茶","chat":"和同学聊天","paint":"写生","music":"练琴","serve":"分享点心","watch":"散步","stretch":"伸展","meal":"准备吃饭"}
var h
var w
var t:Town
var camera:=Camera.new()
var controls:Control
var who:=""
var photo:Control
var name_tag:Label
var activity:Label
var stamp:Label
var subtitle:Label
var status:Label
var duty:Label
var pause:Button
var later:Button
var active:=false
var dragging:=false
var next_refresh:=.0

static func unavailable(town,person:="") -> String:
	if not town.mine.is_empty() or town.sea.away():return "回到镇上就能同行。"
	if town.minute>=1320 or town.minute<360:return "同学们已经休息，清晨六点以后再来吧。"
	if person!="":
		if person not in town.staff.roster:return "先邀请这位同学。"
		if town.sea.trip.get("at_sea",false) and person in town.sea.trip.get("crew",[]):return "她正在船上，返港后再同行。"
	return ""

func enter(ui,id:String) -> void:
	h=ui
	t=h.t
	w=h.land
	who=id
	if id=="":who=_available(1,"")
	var why:=unavailable(t,who)
	if w.zone not in ["home","north"] or who=="" or not why.is_empty():
		h._controller=null
		h.toast(why if why!="" else "暂时没有可同行的同学。")
		return
	camera.begin(w)
	h.close()
	h.mode="follow"
	h.normal.hide()
	h.overlay.hide()
	h.notices.hide()
	h._clear_hover()
	active=true
	_build()
	_select(who,true)

func _build() -> void:
	controls=U.full(h.context)
	var card:=U.box(controls,U.PAPER,11,9,17,U.LINE,4)
	U.place(card,0,0,21,19,369,82)
	var line:=U.row(card,8)
	U.button(line,"‹",_step.bind(-1),U.SOFT,37,49,22)
	photo=U.row(line,0)
	var info:=U.col(line,4,true)
	info.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	name_tag=U.label(info,"",20,U.IRIS,true)
	activity=U.label(info,"",14,U.MUTED)
	activity.clip_text=true
	U.button(line,"›",_step.bind(1),U.SOFT,37,49,22)
	var top:=U.box(controls,U.PAPER,9,8,15,U.LINE,4)
	U.place(top,1,0,-405,19,383,61)
	var right:=U.row(top,8)
	stamp=U.label(right,"",15,U.IRIS,true,true)
	pause=U.button(right,"",_play,U.IRIS,76,43)
	later=U.button(right,"",_skip,U.MINT,99,43)
	var bar:=U.box(controls,U.PAPER,14,11,17,U.LINE,5)
	U.place(bar,.5,1.,-370,-110,740,86)
	var row:=U.row(bar,9)
	var detail:=U.col(row,5,true)
	detail.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	status=U.label(detail,"",16,U.INK,true)
	duty=U.label(detail,"",14,U.MUTED)
	duty.clip_text=true
	U.button(row,"谈心",_open.bind("bond"),U.MINT,79,45)
	U.button(row,"档案",_open.bind("student"),U.SOFT,79,45)
	U.button(row,"安排班次",_open.bind("shift"),U.SOFT,103,45)
	U.button(row,"结束同行",cancel,U.IRIS,109,45)
	var hint:=U.box(controls,Color(.046,.17,.149,.865),13,7,12)
	U.place(hint,.5,1.,-269,-158,538,37)
	var text:=U.label(hint,"← → 换人   ·   右键转动   ·   滚轮缩放   ·   R 自动取景   ·   H 隐藏",14,U.PAPER)
	text.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	subtitle=U.label(controls,"",16,U.IRIS,true)
	subtitle.add_theme_stylebox_override("normal",U.frame(Color("#FFFAEAF7"),15,8,14,U.LINE,4))
	subtitle.hide()
	for button:Button in controls.find_children("*","Button",true,false):
		button.pressed.connect(_release_focus)

func _release_focus() -> void:
	# After a mouse click, arrows & space control the shot again. Tab remains
	# available to a player who prefers the focus navigation of real buttons.
	if active:h.get_viewport().gui_release_focus()

func _speech() -> void:
	var actor=w.students.get(who)
	if not t.ambient_talk or not is_instance_valid(actor) or actor.voice_timer<=0. or actor.keyphrase=="":
		subtitle.hide()
		return
	if actor.keyphrase!=subtitle.text:
		subtitle.text=actor.keyphrase
		subtitle.reset_size()
	var where:Vector2=w.camera.unproject_position(actor.get_bubble_anchor_world_pos())
	where-=Vector2(subtitle.size.x*.5,subtitle.size.y+19.)
	where.x=clampf(where.x,18.,h.root.size.x-18.-subtitle.size.x)
	where.y=clampf(where.y,126.,h.root.size.y-183.-subtitle.size.y)
	subtitle.position=where.round()
	subtitle.show()

func _available(direction:int,origin:String) -> String:
	var area:Array=t.staff.roster
	var start:=area.find(origin)
	for count in area.size():
		var id:String=area[posmod(start+direction*(count+1),area.size())]
		if unavailable(t,id)=="" and w.daily_rounds.area_for(id) in ["north","home"]:return id
	return ""

func _step(direction:int) -> void:
	var id:=_available(direction,who)
	if id=="" or id==who:return
	_select(id,false)

func _select(id:String,cut:bool) -> void:
	who=id
	if not camera.track(w,who,.0,cut):
		_finish(true)
		return
	U.remove_all(photo)
	h.portraits.add_card(photo,who,60)
	name_tag.text=C.name_of(who)+"　·　同行"
	_refresh()

func _describe(order:Dictionary) -> String:
	var job:String=order.get("job","rest")
	if job=="seminar" and order.target in C.STATIONS:return t.districts.COURSES[order.target].title
	if job=="construct":return t.projects.get(order.target,{}).get("name","施工")
	if job in S.FARM_JOBS and order.has("group"):return F.region_name(order.group)+" · "+S.job_name(job)
	return S.job_name(job)

func _refresh() -> void:
	var learner=w.students.get(who)
	if not is_instance_valid(learner):return
	var work:=t.staff.active_job(who)
	var role:=_describe(work)
	if work.get("job","rest")=="rest":
		if t.staff.pupils[who].stop:role="休整中"
		elif not t.staff.strike.is_empty():role="等待长桌会议"
		elif learner._is_moving:role="散步"
		else:role=REST_LABELS.get(learner.job,"自由活动")
	elif learner._is_moving:role="前往 "+role
	activity.text=("北原" if w.zone=="north" else "河湾")+"　/　"+role
	activity.tooltip_text=activity.text
	var state:=S.state_of(t.resident(who))
	status.text="精力 %d　 心情 %d　 压力 %d　 信任 %d"%[state.x,state.y,state.z,t.affinity(who)]
	var next:=S.next_slot(t)
	var forecast:=t.staff.entry(who,next.x,next.y)
	duty.text=("今天" if t.day==next.x else "明天")+("上午" if next.y==0 else "下午")+"　"+(_describe(forecast) if forecast else "空班休息")
	if who in t.staff.requests:duty.text="她希望换一班，打开档案可以同意休息。"
	duty.tooltip_text=duty.text
	stamp.text=C.SEASONS[C.season(t.day)]+" %d 日   %s   %s"%[(t.day-1)%14+1,C.clock(t.minute),C.WEATHER[t.weather]]
	var live:bool=h.speed>0.
	if pause.text!=("暂停" if live else "继续"):
		pause.text="暂停" if live else "继续"
		U.paint(pause,U.SUN if live else U.IRIS)
	later.text="到 "+C.clock(t.next_bell())

func _play() -> void:
	h._change_speed()
	_refresh()

func _skip() -> void:
	h.speed=0.
	h.handle(t.skip_to(t.next_bell()),false,false)
	w.daily_rounds.turn_timer=.0
	next_refresh=.0

func tick(dt:float) -> void:
	if not active:return
	var why:=unavailable(t,who)
	if why!="" or not h._deferred_view.is_empty() or h._pause_for_story and not t.book.unread.is_empty() or h.next_summary and t.pause_at_dawn:
		_finish(true)
		if why!="" and h._deferred_view.is_empty():h.toast(why)
		return
	if Input.is_key_pressed(KEY_Q):camera.tilt(-dt,.0)
	if Input.is_key_pressed(KEY_E):camera.tilt(dt,.0)
	if Input.is_key_pressed(KEY_UP):camera.tilt(.0,dt*.59)
	if Input.is_key_pressed(KEY_DOWN):camera.tilt(.0,-dt*.59)
	if not camera.track(w,who,dt):
		_finish(true)
		return
	_speech()
	next_refresh-=dt
	if next_refresh<=0.:
		_refresh()
		next_refresh=.19

func event(e:InputEvent) -> void:
	if not active:return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_Y,KEY_ESCAPE:cancel()
			KEY_LEFT:_step(-1)
			KEY_RIGHT:_step(1)
			KEY_R:camera.reset()
			KEY_H:controls.visible=not controls.visible
			KEY_X:_skip()
			KEY_SPACE:_play()
			KEY_C:_open("bond")
			KEY_G:_open("student")
			KEY_T:_open("shift")
			_:return
		h.get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton:
		if e.button_index==2:dragging=e.pressed
		if e.pressed:
			if e.button_index in [4,5]:camera.magnify(-e.factor if e.button_index==4 else e.factor)
			if e.button_index==1:
				var id:String=w.pick(e.position)
				if id in t.staff.roster and id!=who and unavailable(t,id)=="":_select(id,false)
	elif e is InputEventMouseMotion and dragging and e.button_mask&MOUSE_BUTTON_MASK_RIGHT:
		camera.tilt(-e.relative.x*.0064,-e.relative.y*.0042)
	elif e is InputEventMagnifyGesture:camera.magnify(8.*(1.-e.factor))

func _finish(restore:bool) -> void:
	if not active:return
	active=false
	camera.end(w,restore)
	h.context.remove_child(controls)
	controls.queue_free()
	h._controller=null
	h._area_buttons()
	h.close()

func cancel() -> void:
	_finish(true)

func _open(page:String) -> void:
	_finish(true)
	var args:={"id":who}
	if page=="shift":
		var next:=S.next_slot(t)
		args.day=next.x
		args.half=next.y
		args.merge(t.staff.entry(who,next.x,next.y))
	h.visit_ui(page,args)
