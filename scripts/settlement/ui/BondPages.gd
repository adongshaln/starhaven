extends RefCounted
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const F=preload("res://scripts/settlement/Fields.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const S=preload("res://scripts/settlement/School.gd")
const T=preload("res://scripts/settlement/Town.gd")
const Side=preload("res://scripts/settlement/story/Intervals.gd")
const STUDY:={"农艺":"播种、收获、照料幼苗","水利":"浇水、水利课或安装喷灌","营造":"施工、采木或采石",
	"机械":"机械课或持证驾驶","矿务":"采矿或冶炼值守","料理":"磨面和烘焙","航务":"航务课程、出航或补给","商贸":"集市日的下午值摊"}
const ICON:={"农艺":"sample_wheat","水利":"watering_can","营造":"wood_bundle","机械":"tractor","矿务":"vein_copper","料理":"lunch","航务":"boat","商贸":"market_hall"}
var h
var t:T
var id:=""
var p:Dictionary={}
var trust:=0
var tab_index:=0

func render(desk,args:Dictionary) -> void:
	h=desk
	t=h.t
	id=args.id
	if not id in t.staff.roster:h.close();return
	p=t.staff.pupils[id]
	trust=t.affinity(id)
	tab_index=args.get("tab",0)
	h.panel_page("和"+C.name_of(id)+"一起","信任 %d    ·    %s"%( [trust,C.clock(t.minute)] ),770,668)
	for i in 3:h.tab(["闲暇时光","个人研修","田区委任"][i],h.visit_ui.bind("bond",{"id":id,"tab":i},false),tab_index==i)
	var card:=U.row(U.box(h.body,U.MINT,14,9,14),15)
	h.portraits.add_card(card,id,91)
	var top:=U.col(card,5,true)
	top.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var status:=S.state_of(t.resident(id))
	U.label(top,C.name_of(id)+"　·　"+C.student_interest(id)+"兴趣",18,U.IRIS,true)
	U.label(top,"精力 %d　心情 %d　压力 %d　谈心 %d 次"%[status.x,status.y,status.z,p.talks],15,U.INK)
	if p.warn or p.stop:U.wrap(top,S.Care.concerns(t,id)[0].reason,14,U.CINNAMON)
	else:U.wrap(top,"想"+C.student_dream(id)+"。",15,U.INK)
	if tab_index==0:free_time()
	elif tab_index==1:study()
	else:steward()
	h.footer("个人档案",h.visit_ui.bind("student",{"id":id}),U.SOFT)
	h.footer("作息与预报",h.visit_ui.bind("wellbeing",{"id":id}),U.MINT)
	h.footer("安排班次",h.visit_ui.bind("staff"))

func free_time() -> void:
	h.section("今天想聊什么")
	var err:=t.visit_issue(id)
	if err!="":h.paragraph(err,U.CINNAMON)
	else:
		h.paragraph("谈心 15 分钟，心情 +4，压力 −3。每天一次，信任最多增加 2。")
		var options:=U.row(h.body,7)
		for topic in t.conversation_topics(id):
			U.grow(U.button(options,T.TOPICS[topic],_chat.bind(topic),U.IRIS,0,43,16))
	if C.is_student(id):
		h.section("只属于她的半小时")
		var details:Array=Side.moment_of(id)
		var label:String=details[0]
		var time_range:="%s 至 %s　·　信任达到 5"%[C.clock(details[3]),C.clock(details[4])]
		var issue:=t.personal_issue(id)
		var msg:=time_range+("\n"+issue if issue!="" else "\n现在有空，一起去吧。")
		var line=h.inline_item(h.body,label,msg,ICON[C.student_interest(id)],U.SOFT,71)
		if p.outing>0:U.button(line,"回忆",h.read_event.bind("activity/"+id),U.MINT,94)
		else:U.button(line,"一起去",_outing,U.IRIS,94).disabled=issue!=""
	if "W03" in t.tasks.accepted and t.tasks.accepted.W03.who==id:
		U.button(h.body,"放学后　·　去教室赴约",h.visit_ui.bind("request",{"code":"W03"}),U.SUN)
	if id in t.staff.requests:U.button(h.body,"她想换一班　·　听听原因",h.visit_ui.bind("updates"),U.BLUSH)
	h.paragraph("信任 20 解锁研修，60 可负责一处田区。镇上的活动每天最多增加 6 点信任。")

func _chat(topic:String) -> void:
	var action:=t.visit(id,topic)
	if h.handle(action,false,false):h.read_event(action.scene)

func _outing() -> void:
	var action:=t.share_time(id)
	if h.handle(action,false,false):h.read_event(action.scene)

func study() -> void:
	h.section("每人一份研修计划")
	h.paragraph("信任达到 20 后可以选择一门学科。在三个不同的日子里完成相关工作或课程，结业额外获得 2 点经验。考证仍需本人到场。")
	if not p.study.is_empty():
		var skill:String=p.study.skill
		var bottom:="今天已记入" if p.study.last==t.day else "今天还没实作"
		h.inline_item(h.body,"%s　%d / 3 天"%[skill,p.study.progress],STUDY[skill]+"。"+bottom+"。",ICON[skill],U.MINT,64)
		var actions:=U.row(h.body,7)
		U.grow(U.button(actions,"安排实作",h.visit_ui.bind("staff"),U.IRIS))
		U.grow(U.button(actions,"结束计划",_stop.bind(false),U.SOFT))
	else:
		for skill in C.SKILLS:
			var done:bool=skill in p.graduated
			var row=h.inline_item(h.body,skill+"  ·  %d 级"%t.staff.level(id,skill),STUDY[skill],ICON[skill],U.SOFT if not done else U.MINT,49)
			var reason:=t.mentorship_issue(id,skill)
			var btn:=U.button(row,"已结业" if done else "选修",_begin.bind(skill),U.IRIS,92,36,14)
			btn.tooltip_text=reason
			btn.disabled=reason!=""
	h.section("同伴带教")
	h.paragraph("达到 4 级后，和同科的初学同伴一起工作，每天可多教一人。已带教 %d 次，跟随同伴学习 %d 次。"%[p.mentored,p.study_days])

func _begin(skill:String) -> void:
	if h.handle(t.start_study(id,skill)):h.redraw(false)

func _stop(confirm:bool) -> void:
	if confirm:
		if h.handle(t.stop_study(id)):h.redraw(false)
		return
	h.panel_page("结束本次研修","",556,357)
	h.paragraph("当前计划的进度会清零。已取得的技能经验与证照都会保留。")
	h.footer("继续研修",h.redraw,U.SOFT)
	h.footer("确定结束",_stop.bind(true),U.DANGER)

func steward() -> void:
	h.section("自己照看的一片田")
	h.paragraph("信任达到 60，可以负责一个田区。本人在这里手工收播、浇水和护理时，每班可以多做两畦。仍要在班表里安排实际工作。")
	if p.district!="":
		var name:=F.region_name(p.district)
		var text:="委任生效中" if trust>=60 else "信任恢复至 60 后恢复"
		var row=h.inline_item(h.body,name,text,"sign",U.MINT,62)
		U.button(row,"卸任",_name.bind(""),U.PAPER,96)
	for g:String in t.farm.groups():
		if g in ["loan",p.district]:continue
		var person:=t.steward(g)
		var role:String="还没有负责人" if person=="" else C.name_of(person)+"正在负责"
		var line=h.inline_item(h.body,F.region_name(g)+"　/　%d 畦"%t.farm.members(g).size(),role,"soil",U.SOFT,51)
		U.button(line,"委任" if p.district=="" else "改任",_name.bind(g),U.IRIS,91).disabled=trust<60 or person!="" or p.stop

func _name(g:String) -> void:
	if h.handle(t.appoint(id,g)):h.redraw()
