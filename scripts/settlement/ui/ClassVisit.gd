extends RefCounted
## Reviewing the notes uses a memory of the original pair. Sitting in on a
## live class uses the two active orders. Trial problems have no saved effects.
const C=preload("res://scripts/settlement/Charter.gd")
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const L=preload("res://scripts/settlement/OpenLessons.gd")
const Cases=L.Cases
const T=preload("res://scripts/settlement/Town.gd")
var h
var t:T
var subject:=""
var review:=false
var index:=0
var serial:=0
var total:=0
var back_to:Dictionary
var trail:Array
var root:Control
var content:Control
var status:Label
var magnify:Button
var enlarged:=false
var turn:=-.516
var pitch:=.529
var dragging:=false
var mode:=""
var current:Dictionary={}
var feedback:Dictionary={}
var crew:Dictionary={}

func enter(desk,skill:String,as_review:bool) -> void:
	h=desk
	t=h.t
	subject=skill
	review=as_review
	var err:=""
	if skill not in C.SKILLS:err="请选择一门课程。"
	elif review and t.lessons.question(skill).is_empty():err="两道课堂题已经处理完。"
	elif review:err=t.eligible_teacher()
	if err!="":
		h._controller=null
		h.toast(err)
		return
	back_to=h.here.args.duplicate(true)
	trail=h.history.duplicate(true)
	var heading:="试答课题"
	if review:
		crew=t.lessons.projects[skill].duplicate()
		index=crew.solved
		total=L.QUESTIONS
		serial=crew.seed
		heading="课堂回顾"
	else:
		var booked:=t.lessons.members(t,skill)
		if booked.get("started",false):
			crew=booked
			heading="随堂旁听"
		elif skill in t.lessons.diplomas:
			crew=t.lessons.diplomas[skill].values()[0].duplicate()
			heading="教案回顾"
		serial=posmod(t.sea.world_seed+17*t.day+C.SKILLS.find(skill),2147483647)
		total=Cases.BANK[subject].size()
	h.close()
	h.mode="lesson_table"
	h.normal.hide()
	h.overlay.hide()
	h.notices.hide()
	h._clear_hover()
	root=U.full(h.context)
	var props:=crew.duplicate()
	props.subject=subject
	h.land.start_scene({"id":"open_class","props":props})
	var top:=U.box(root,U.DARK,14,8,13,Color(1.,1.,1.,.2),4)
	U.place(top,.5,.0,-405,18,810,59)
	var row:=U.row(top,9)
	U.label(row,subject+"　/　"+heading,18,U.PAPER,true)
	status=U.label(row,"",15,U.SUN,false,true)
	magnify=U.button(row,"近看教具",_switch,U.MINT,111,40,15)
	U.button(row,"返回课程",cancel,U.PAPER,111,40,15)
	content=U.full(root)
	_shot(true)
	_ask()

func _shot(immediate:=false) -> void:
	if enlarged:h.land._set_shot(Vector3(-.078,.957,.932),1.581,pitch,turn,immediate)
	else:h.land._set_shot(Vector3(.0,.964,.235),4.29,.258,-.085,immediate)

func _switch() -> void:
	enlarged=not enlarged
	dragging=false
	if not enlarged:
		turn=-.516
		pitch=.529
	magnify.text="整间教室" if enlarged else "近看教具"
	magnify.tooltip_text="右键拖动换角度，H 隐藏界面，滚轮拉远。" if enlarged else "按 R 或滚轮拉近教具。"
	h.get_viewport().gui_release_focus()
	_shot(h.land.display.less_motion())

func _base() -> VBoxContainer:
	U.remove_all(content)
	var panel:=U.box(content,U.PAPER,18,12,17,U.LINE,5)
	U.place(panel,.5,1.,-425,-223,850,204)
	return U.col(panel,7)

func _ask() -> void:
	if index>=total:_done();return
	mode="quiz"
	current=t.lessons.question(subject) if review else Cases.study(subject,serial,index)
	if current.is_empty():cancel();return
	var line:="复盘" if review else "练习不计成绩"
	if crew.has("teacher"):line=C.name_of(crew.teacher)+" 与 "+C.name_of(crew.pupil)+"    "+line
	status.text=line+"　%d / %d"%[index+1,total]
	var box:=_base()
	U.wrap(box,current.topic,17,U.IRIS)
	for i in 3:
		var button:=U.button(box,"   %d      "%[i+1]+current.choices[i],_submit.bind(i),U.SOFT,0,41,16)
		button.alignment=HORIZONTAL_ALIGNMENT_LEFT

func _submit(choice:int) -> void:
	if mode!="quiz" or choice<0 or choice>=3:return
	if review:
		feedback=t.lessons.answer(t,subject,index,choice)
		if not h.handle(feedback,false,false):cancel();return
		h._save_now()
	else:feedback={"right":choice==current.right,"message":current.why}
	mode="feedback"
	var correct:bool=feedback.right
	if correct:index+=1
	var box:=_base()
	var title:=U.row(box,12)
	U.tag(title,"答对了" if correct else "再想一想",U.MINT if correct else U.BLUSH,U.IRIS if correct else U.DANGER)
	U.label(title,current.choices[choice],17,U.IRIS,true,true)
	var explanation:=U.wrap(box,feedback.message,17,U.INK)
	explanation.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var nav:=U.row(box)
	U.label(nav,"作答已记录，可以稍后继续。" if review else "旁听和试答不推进时间，也不改变学生经验。",14,U.MUTED,false,true)
	var label:="完成复盘" if review else "查看小结"
	if not correct:label="再试一次"
	elif index<total:label="下一题"
	U.button(nav,label,_ask,U.IRIS,154,42)
	h._tone("journal" if correct else "soft_click")
	var person=h.land.cast.get(crew.get("pupil",""))
	if is_instance_valid(person):person.set_emotion("happy" if correct else "sweat")

func _done() -> void:
	mode="complete"
	status.text="复盘完成" if review else "练习结束"
	var box:=_base()
	U.label(box,Cases.TITLES[subject]+"   ·   %d / %d"%[total,total],19,U.IRIS,true)
	if review:
		var entry:Dictionary=t.lessons.projects[subject]
		var info:=C.name_of(entry.pupil)+"已完成实作，回教学委托签发结业。"
		if not entry.worked:info="下一步从"+C.date(entry.day+1)+"开始，请"+C.name_of(entry.pupil)+"独立完成一班。"
		U.wrap(box,info,16,U.INK)
	else:U.wrap(box,"试答完成。五级同学可以在会堂主讲这门课。听完课后独立实作，再完成课题就可以结业。",16,U.INK)
	U.wrap(box,"实作任选一项　"+L.EXERCISES[subject][0]+"。",15,U.MUTED)
	U.spacer(box)
	var nav:=U.row(box)
	U.label(nav,"R 切换远近　·　右键转动近景　·　H 隐藏界面",14,U.MUTED,false,true)
	U.grow(U.button(nav,"回到教学委托" if review else "结束练习",cancel,U.IRIS))

func cancel() -> void:
	if mode=="closed":return
	mode="closed"
	h.land.finish_scene()
	h.context.remove_child(root)
	root.queue_free()
	h._controller=null
	h.close()
	h._area_buttons()
	h.history.assign(trail)
	h.visit_ui("lessons",back_to,false)

func event(e:InputEvent) -> void:
	if mode=="closed":return
	if e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_RIGHT:dragging=enlarged and e.pressed
		elif e.pressed and ((enlarged and e.button_index==MOUSE_BUTTON_WHEEL_DOWN) or (not enlarged and e.button_index==MOUSE_BUTTON_WHEEL_UP)):_switch()
		else:return
		h.get_viewport().set_input_as_handled()
		return
	if e is InputEventMouseMotion and dragging:
		if not e.button_mask&MOUSE_BUTTON_MASK_RIGHT:dragging=false;return
		turn=clampf(turn-e.relative.x*.0055,-1.128,1.128)
		pitch=clampf(pitch+e.relative.y*.0044,.341,1.07)
		_shot(h.land.display.less_motion())
		h.get_viewport().set_input_as_handled()
		return
	if not e is InputEventKey or not e.pressed or e.echo:return
	match e.keycode:
		KEY_ESCAPE:cancel()
		KEY_H:root.visible=not root.visible
		KEY_R:_switch()
		KEY_1,KEY_2,KEY_3:
			if root.visible:_submit(e.keycode-KEY_1)
		KEY_ENTER,KEY_SPACE:
			if not root.visible:return
			if mode=="feedback":_ask()
			elif mode=="complete":cancel()
		_:return
	h.get_viewport().set_input_as_handled()
