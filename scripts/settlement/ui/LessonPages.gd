extends RefCounted
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const S=preload("res://scripts/settlement/School.gd")
const T=preload("res://scripts/settlement/Town.gd")
const L=preload("res://scripts/settlement/OpenLessons.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Cases=L.Cases
const COLORS:=[Color("#E6EED7"),Color("#DAEDEC"),Color("#F7E3C9"),Color("#DFE3F1")]
var h
var t:T
var book:L
var subject:=""
var tab:=0
var mentor:=""
var learner:=""
var slot:=Vector2i.ZERO
var options:Dictionary={}

func render(ui,params:Dictionary) -> void:
	h=ui
	t=h.t
	book=t.lessons
	options=params
	tab=clampi(params.get("tab",0),0,2)
	subject=params.get("skill","")
	if subject not in C.SKILLS:subject=""
	var title:String="学园公开课" if subject=="" else subject+"课   /   "+Cases.TITLES[subject]
	h.panel_page(title,"教案 %d / 8　·　结业 %d 人次"%[book.diplomas.size(),book.graduates()],907,689)
	var labels:=["八门课程","教学委托　%d"%_pending(),"教案柜　%d / 8"%book.diplomas.size()]
	for i in 3:h.tab(labels[i],_tab.bind(i),subject=="" and tab==i)
	if subject!="":
		if subject in book.projects:_project(book.projects[subject])
		else:
			var seats:=book.members(t,subject)
			if seats:_booked(seats)
			else:_planner()
	elif tab==0:_menu()
	elif tab==1:_projects()
	else:_archive()

func _pending() -> int:
	var n:=book.projects.size()
	for item in t.staff.orders.values():
		if item.job=="instruct":n+=1
	return n

func _tab(index:int) -> void:
	h.visit_ui("lessons",{"tab":index},false)

func _subject(skill:String) -> void:
	h.visit_ui("lessons",{"tab":tab,"skill":skill})

func _present(who:String) -> bool:
	return not t.staff.Care.at_sea(t,who) and book.availability(t,who)==""

func _teachers(skill:String) -> Array:
	var group:=[]
	for who:String in t.staff.roster:
		if book.mentor_issue(t,skill,who)=="":group.append(who)
	return group

func _menu() -> void:
	h.paragraph("五级同学可以在会堂开课。主讲与学员各用一个轻班，学员在次日或以后独立实作。点课程可以先看看教具，试答课题。")
	var grid:=GridContainer.new()
	grid.columns=2
	grid.add_theme_constant_override("h_separation",10)
	grid.add_theme_constant_override("v_separation",9)
	h.body.add_child(grid)
	for i in C.SKILLS.size():
		var skill:String=C.SKILLS[i]
		var status:="最高 %d 级　/　主讲需 5 级"%t.staff.best(skill)
		var teachers:=_teachers(skill)
		var label:="查看"
		if skill in book.projects:
			var p:Dictionary=book.projects[skill]
			status=C.name_of(p.pupil)+"　复盘 %d/2 · 实作 %d/1"%[p.solved,int(p.worked>0)]
			label="委托"
		elif not book.members(t,skill).is_empty():
			status="已经预约，查看两人班表"
			label="课表"
		elif teachers:
			status="可主讲　"+C.name_of(teachers[0])+("等 %d 人"%teachers.size() if teachers.size()>1 else "")
			label="备课"
		elif t.staff.best(skill)==5:status="请先取得本人证照"
		if skill in book.diplomas:status+="　已入柜"
		var card:=U.row(U.grow(U.box(grid,COLORS[i%4],11,8,14)),11)
		card.add_child(h._preview(Cases.model(skill),76))
		var info:=U.col(card,5,true)
		info.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		U.label(info,skill+"  ·  "+Cases.TITLES[skill],16,U.IRIS,true)
		U.wrap(info,status,14,U.MUTED)
		U.button(card,label,_subject.bind(skill),U.IRIS if label!="查看" else U.PAPER,69,39,15)
	h.footer("上课与考证",h.visit_ui.bind("academy"),U.SOFT)
	h.footer("去看班表",h.visit_ui.bind("staff"),U.MINT)
	if not t.active("hall"):h.footer("建星穗会堂",h.visit_ui.bind("build",{"focus":"hall"}))
	else:h.footer("教学委托",_tab.bind(1))

func _projects() -> void:
	if not _pending():
		h.inline_item(h.body,"把擅长的事教给下一位同学","主讲人需要该科五级。机械和航务另需主讲人持证。选好两人后，从未来四天里挑一个共同的空班。","lesson_build",U.MINT,108)
	else:
		h.paragraph("每科同时开一班。复盘与实作可先后完成，没有期限，轮休和出海都不会丢失进度。")
		for skill:String in C.SKILLS:
			var booking:=book.members(t,skill)
			var current:Dictionary=book.projects.get(skill,{})
			if not booking and not current:continue
			var person:Dictionary=current if current else booking
			var title:=skill+"　·　"+C.name_of(person.teacher)+" 教 "+C.name_of(person.pupil)
			var label:="课堂复盘 %d / 2　·　实作 %d / 1"%[current.solved,int(current.worked>0)] if current else S.slot_name(booking.day,booking.half)
			var row:HBoxContainer=h.inline_item(h.body,title,label,Cases.model(skill),U.MINT if current else U.SOFT,79)
			U.button(row,"查看委托" if current else "查看课表",_subject.bind(skill),U.IRIS,104)
	h.footer("选一门课",_tab.bind(0))
	h.footer("看同学录",h.visit_ui.bind("pupils"),U.MINT)

func _archive() -> void:
	h.paragraph("初次结业后，教案永久入柜。其他 0 至 1 级同学第一次做这科实作，经验额外 +1，每人每科一次。集齐八科，小镇幸福 +3。")
	for skill:String in C.SKILLS:
		if skill not in book.diplomas:continue
		var graduates:Dictionary=book.diplomas[skill]
		var card:HBoxContainer=h.inline_item(h.body,skill+"　/　"+Cases.TITLES[skill],"%d 人结业　·　%d 人借阅"%[graduates.size(),book.notes_read.get(skill,{}).size()],Cases.model(skill),U.MINT,78)
		U.button(card,"看教具",h.classroom.bind(skill,false),U.PAPER,98,39)
		for id in graduates:
			var p:Dictionary=graduates[id]
			var row:=U.row(h.body,9)
			h.portraits.add_card(row,id,42)
			U.label(row,"%s　%s结业　·　主讲 %s　·　%s"%[C.date(p.signed),C.name_of(id),C.name_of(p.teacher),S.job_name(p.job)],15,U.IRIS,false,true)
			U.button(row,"档案",h.visit_ui.bind("student",{"id":id}),U.SOFT,78,36)
	if not book.diplomas:
		h.inline_item(h.body,"第一本笔记","完成公开课的两道题和下一次实作，回到教学委托签发结业。","lesson_farm",U.MINT,108)
	h.footer("选一门课",_tab.bind(0))
	h.footer("教学委托",_tab.bind(1),U.MINT)

func _options(lead:bool) -> Array:
	var list:=[]
	for id:String in t.staff.roster:
		if not lead and id==mentor:continue
		var grade:=t.staff.level(id,subject)
		var qualified:=book.mentor_issue(t,subject,id) if lead else book.pupil_issue(t,subject,mentor,id)
		var order:=0 if _present(id) else 100
		if qualified!="":order+=1000
		order+=-grade if lead else grade
		if C.student_interest(id)==subject:order-=1
		list.append([order,id])
	list.sort_custom(func(a,b):return a[0]<b[0])
	return list.map(func(row):return row[1])

func _planner() -> void:
	var choices:=_options(true)
	mentor=options.get("teacher","")
	if mentor not in choices:mentor=choices[0]
	var pupils:=_options(false)
	learner=options.get("pupil","")
	if learner not in pupils:learner=pupils[0]
	slot=S.next_slot(t)
	var stamp:=int(options.get("slot",-1))
	if stamp>=slot.x*2+slot.y and stamp<=t.day*2+7:slot=Vector2i(int(stamp/2),stamp%2)
	elif not options.has("teacher") and t.active("hall") and book.mentor_issue(t,subject,mentor)=="":
		_recommend(choices,pupils)
	if options.has("choose"):_select(options.choose=="teacher");return
	var forecast:=book.plan(t,subject,mentor,learner,slot.x,slot.y)
	var lead:HBoxContainer=h.inline_item(h.body,"同班学习，次日开始实作","实作任选一项　"+L.EXERCISES[subject][0]+"。开课前可同时撤下两人的安排。",Cases.model(subject),U.MINT,85)
	U.button(lead,"试答课题",h.classroom.bind(subject,false),U.IRIS,108)
	var row:=U.row(h.body)
	for i in 2:_seat(row,i,forecast)
	var bar:=U.row(h.body)
	U.label(bar,"共同空班",17,U.IRIS,true,true)
	U.label(bar,"两人各上一个轻班　·　不收学费",14,U.MUTED)
	var days:=U.row(h.body,7)
	for day in range(t.day,t.day+4):
		var cell:=U.col(U.grow(U.box(days,U.SOFT,7,7,10)),5)
		var label:=U.label(cell,C.date(day),14,U.IRIS,true)
		label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		var halves:=U.row(cell,5)
		for half in 2:
			var stamp_value:=S.time_slot(day,half)
			var trial:=book.plan(t,subject,mentor,learner,day,half)
			var color:=U.IRIS if slot==Vector2i(day,half) else (U.MINT if trial.ok else U.PAPER)
			var button:=U.button(halves,["上午","下午"][half],_change.bind({"slot":stamp_value}),color,0,36,14)
			U.grow(button)
			var nx:=S.next_slot(t)
			button.disabled=stamp_value<S.time_slot(nx.x,nx.y)
			button.tooltip_text=trial.message if not trial.ok else "两人都可以上课"
	if forecast.ok:
		h.paragraph("安排在"+S.slot_name(slot.x,slot.y)+"。课后会留下两道题。每日带教额外经验只计一次。",U.IRIS)
	else:h.paragraph(forecast.message,U.DANGER)
	if subject in ["航务","机械"]:h.paragraph("主讲人要有本人的"+("领航证" if subject=="航务" else "驾驶证")+"。学员结业仍需另外考证。")
	h.footer("课程一览",_tab.bind(0),U.SOFT)
	h.footer("查看班表",h.visit_ui.bind("staff",{"day":slot.x}),U.MINT)
	if not t.active("hall"):h.footer("建星穗会堂",h.visit_ui.bind("build",{"focus":"hall"}))
	elif not _teachers(subject):h.footer("研修与考证",h.visit_ui.bind("academy",{"id":mentor}),U.SUN)
	else:h.footer("安排两人上课",_book).disabled=not forecast.ok

func _recommend(teachers:Array,preferred:Array) -> void:
	# First attainable slot, then rested residents who are new to the skill.
	var next:=S.next_slot(t)
	var order:=preferred.duplicate()
	if mentor not in order:order.append(mentor)
	for stamp in range(S.time_slot(next.x,next.y),t.day*2+8):
		for lead:String in teachers:
			if book.mentor_issue(t,subject,lead)!="":continue
			for pupil:String in order:
				var draft:=book.plan(t,subject,lead,pupil,int(stamp/2),stamp%2)
				if not draft.ok:continue
				mentor=lead
				learner=pupil
				slot=Vector2i(int(stamp/2),stamp%2)
				return

func _change(data:Dictionary) -> void:
	var params:={"tab":tab,"skill":subject,"pupil":learner,"teacher":mentor,"slot":S.time_slot(slot.x,slot.y)}
	params.merge(data,true)
	h.visit_ui("lessons",params,false)

func _seat(row:HBoxContainer,index:int,trial:Dictionary) -> void:
	var who:=mentor if index==0 else learner
	var card:=U.row(U.grow(U.box(row,U.SOFT,10,10,11)),9)
	h.portraits.add_card(card,who,68)
	var text:=U.col(card,5,true)
	text.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	U.label(text,("主讲　" if index==0 else "学员　")+C.name_of(who)+"　%d 级"%t.staff.level(who,subject),16,U.IRIS,true)
	if trial.ok:
		var end:Vector3i=trial.forecasts[index].after
		U.label(text,"预计体力 %d　压力 %d"%[end.x,end.z],14,U.MUTED)
	else:
		var note:=book.mentor_issue(t,subject,who) if index==0 else book.pupil_issue(t,subject,mentor,who)
		U.wrap(text,note if note!="" else "当前经验 %d / 30"%t.staff.xp(who,subject),14,U.MUTED)
	U.button(card,"换主讲" if index==0 else "换学员",_change.bind({"choose":"teacher" if index==0 else "pupil"}),U.PAPER,86,39,15)

func _select(lead:bool) -> void:
	h.section("选择主讲人" if lead else "选择学员")
	for id:String in _options(lead):
		var problem:=book.mentor_issue(t,subject,id) if lead else book.pupil_issue(t,subject,mentor,id)
		if problem=="":problem=book.availability(t,id)
		var is_current:=id==(mentor if lead else learner)
		var row:=U.row(U.box(h.body,U.MINT if is_current else U.SOFT,10,8,10))
		h.portraits.add_card(row,id,56)
		var info:=U.col(row,4,true)
		info.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		U.label(info,"%s　%s %d 级　·　经验 %d"%[C.name_of(id),subject,t.staff.level(id,subject),t.staff.xp(id,subject)],16,U.IRIS,true)
		var text:="当前时段有安排，选中后可换班次。" if t.staff.entry(id,slot.x,slot.y) else "当前时段有空"
		U.wrap(info,problem if problem!="" else text,14,U.CINNAMON if problem!="" else U.MUTED)
		var swap:={"teacher":id} if lead else {"pupil":id}
		if lead and id==learner:swap.pupil=""
		U.button(row,"已选择" if is_current else "选择",_change.bind(swap),U.IRIS,90).disabled=problem!=""
		U.button(row,"档案",h.visit_ui.bind("student",{"id":id}),U.PAPER,72)
	h.footer("回到备课",_change.bind({}),U.MINT)

func _book() -> void:
	if h.handle(book.plan(t,subject,mentor,learner,slot.x,slot.y,true)):
		h.visit_ui("lessons",{"skill":subject,"tab":1},false)

func _booked(booking:Dictionary) -> void:
	var lead:HBoxContainer=h.inline_item(h.body,("正在上课" if booking.started else "已预约")+"　·　"+S.slot_name(booking.day,booking.half),
		"主讲　"+C.name_of(booking.teacher)+"　　 学员　"+C.name_of(booking.pupil),Cases.model(subject),U.MINT,108)
	for id in [booking.teacher,booking.pupil]:h.portraits.add_card(lead,id,70)
	h.paragraph("两人都收工后，打开教学委托复盘课题。从听课次日起，学员可独立完成一班"+subject+"工作。")
	h.paragraph("实作任选一项　"+L.EXERCISES[subject][0]+"。")
	h.footer("查看班表",h.visit_ui.bind("staff",{"day":booking.day}),U.MINT)
	if not booking.started:h.footer("撤下这堂课",_unbook,U.BLUSH)
	h.footer("去教室旁听" if booking.started else "试答课题",h.classroom.bind(subject,false))

func _unbook() -> void:
	if h.handle(book.cancel(t,subject)):_tab(0)

func _project(p:Dictionary) -> void:
	var state:String="课堂复盘 %d / %d　·　独立实作 %d / 1"%[p.solved,L.QUESTIONS,int(p.worked>0)]
	var row:HBoxContainer=h.inline_item(h.body,state,S.slot_name(p.day,p.half)+"　"+C.name_of(p.teacher)+" 主讲　／　"+C.name_of(p.pupil)+" 学习",Cases.model(subject),U.MINT,87)
	for id in [p.teacher,p.pupil]:h.portraits.add_card(row,id,65)
	var review:HBoxContainer=h.inline_item(h.body,"01　课堂复盘","回到课堂看教具、答两道题。每道题都能重试，退出时保留进度。","",U.SOFT)
	if p.solved<L.QUESTIONS:
		var btn:=U.button(review,"继续答题" if p.solved else "回教室答题",h.classroom.bind(subject,true),U.IRIS,132)
		btn.disabled=t.eligible_teacher()!=""
		btn.tooltip_text=t.eligible_teacher()
	else:U.tag(review,"已经答完",U.MINT)
	var work:String=C.name_of(p.pupil)+"从"+C.date(p.day+1)+"起独立完成一班，任选"+L.EXERCISES[subject][0]+"。"
	if p.worked:work=C.date(p.worked)+"　"+C.name_of(p.pupil)+"完成了"+S.job_name(p.job)+"。"
	var shift:HBoxContainer=h.inline_item(h.body,"02　独立实作",work,"",U.SOFT)
	if p.worked:U.tag(shift,"已经完成",U.MINT)
	else:U.button(shift,"安排实作",_exercise.bind(p),U.SUN,132)
	var err:=book.completion_issue(t,subject)
	h.paragraph("结业后学员获得 "+subject+" 经验 +2、信任 +2，主讲人信任 +1。首次完成这门课会把教案收入柜中。信任按每日上限结算。")
	if err!="":h.paragraph(err,U.CINNAMON)
	h.footer("同学档案",h.visit_ui.bind("student",{"id":p.pupil}),U.SOFT)
	h.footer("教学委托",_tab.bind(1),U.MINT)
	h.footer("签发结业",_graduate,U.IRIS).disabled=err!=""

func _exercise(p:Dictionary) -> void:
	if subject=="商贸":
		if t.active("market_hall"):
			var d:=maxi(int(p.day)+1,S.next_slot(t).x)
			if t.market.held_on(d):d+=1
			h.visit_ui("orders",{"day":d})
		else:h.visit_ui("market")
		return
	if subject=="航务":
		h.visit_ui("sea")
		return
	if subject=="机械" and not t.staff.pupils[p.pupil].cert:
		h.visit_ui("academy",{"id":p.pupil})
		return
	var nx:=S.next_slot(t)
	var date:=maxi(nx.x,int(p.day)+1)
	for at in range(maxi(S.time_slot(nx.x,nx.y),date*2),t.day*2+8):
		var day:=int(at/2)
		var half:=at%2
		if t.staff.entry(p.pupil,day,half):continue
		var job:String=L.EXERCISES[subject][1]
		if subject=="机械":job="reap"
		if subject=="营造":job="wood"
		var group:String=h.target_group
		if subject=="机械" and not t.layout.clearings.is_empty():group="n"+str(t.layout.clearings.front())
		h.visit_ui("shift",{"id":p.pupil,"day":day,"half":half,"job":job,"group":group})
		return
	h.visit_ui("staff",{"day":date})

func _graduate() -> void:
	if h.handle(book.sign(t,subject)):
		h._save_now()
		_tab(2)
