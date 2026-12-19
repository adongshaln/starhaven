extends RefCounted
const HealthPanel=preload("res://scripts/settlement/ui/HealthPanel.gd")
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const F=preload("res://scripts/settlement/Fields.gd")
const S=preload("res://scripts/settlement/School.gd")
const T=preload("res://scripts/settlement/Town.gd")
const Care=preload("res://scripts/settlement/Welfare.gd")
const KEYS:=["updates","meeting","wellbeing","cover","evening"]
var h
var t:T
var s:S

func render(desk,page:String,args:Dictionary) -> void:
	h=desk
	t=h.t
	s=t.staff
	match page:
		"updates":updates()
		"meeting":meeting()
		"wellbeing":health(args.id)
		"cover":swap(args)
		"evening":evening(args)

func _state(id:String,holder:Node) -> void:
	h.school_pages._head(id,holder,59)

func _accept(id:String) -> void:
	if h.handle(s.accept_rest(t,id)):h.redraw()

func _observation(id:String,parent:Node) -> void:
	var info:Dictionary=s.pupils[id]
	if info.stop:
		var targets:=Care.needs(t,id)
		U.wrap(parent,"　·　".join(targets) if not targets.is_empty() else "已达到个人恢复条件，等待大家一起复工。",14,U.CINNAMON)
	elif info.observe>0:
		U.wrap(parent,"复工观察还剩 %d 班，只排轻活、普通班或休息。"%info.observe,14,U.CINNAMON)

func _next_job(id:String) -> Dictionary:
	var next:=S.next_slot(t)
	for i in 8:
		var d:=next.x+floori((next.y+i)*.5)
		if d>t.day+3:break
		var e:=s.entry(id,d,(next.y+i)%2)
		if e.is_empty() or e.started or e.job in ["rest","sail","hydro"] or e.job in S.TRAINING:continue
		return e
	return {}

func _light(id:String) -> void:
	var next:=S.next_slot(t)
	for job in ["hydro","lesson","pilot","rest"]:
		if s.qualification(t,id,{"job":job})!="":continue
		h.visit_ui("shift",{"id":id,"day":next.x,"half":next.y,"job":job})
		return

func updates() -> void:
	if not s.strike.is_empty():meeting();return
	if not t.papers.is_empty():h.school_pages.render(h,"exam",{});return
	if not t.book.unread.is_empty():h.read_event();return
	h.panel_page("换班请求","先听她说说",773,632)
	h.paragraph("压力达到 60 或心情降至 40 会提出请求。承诺休班会保留下一班空档，真正休完才增加信任。")
	for id:String in s.requests:
		if not id in s.roster:continue
		var block=h.block(h.body,U.SOFT)
		var row:=U.row(block,9)
		_state(id,row)
		U.button(row,"听她说",h.visit_ui.bind("wellbeing",{"id":id}),U.PAPER)
		U.button(row,"同意休班",_accept.bind(id),U.IRIS)
		var cause:Dictionary=Care.concerns(t,id).front()
		U.wrap(block,cause.reason+" "+cause.action,15,U.INK)
		_observation(id,block)
		if s.pupils[id].stop:continue
		var actions:=U.row(block,8)
		var next:=_next_job(id)
		if not next.is_empty():
			var msg:="请人接替"+S.job_name(next.job)
			U.grow(U.button(actions,msg,h.visit_ui.bind("cover",{"id":id,"day":next.day,"half":next.half}),U.MINT))
		U.grow(U.button(actions,"商量轻活",_light.bind(id),U.PAPER))
	if s.requests.is_empty():h.section("目前没有待处理的请求")
	h.footer("工作记录",h.visit_ui.bind("log"),U.SOFT)
	h.footer("查看班表",h.visit_ui.bind("staff"))

func health(id:String) -> void:
	if not id in s.roster:h.close();return
	h.panel_page(C.name_of(id)+"的作息","生活与班表共用",801,687)
	var info:Dictionary=s.pupils[id]
	var header=h.block(h.body,U.MINT)
	var hero:=U.row(header,9)
	_state(id,hero)
	if id in s.requests:U.button(hero,"同意休班",_accept.bind(id),U.IRIS)
	_observation(id,header)
	HealthPanel.summary(h,id)
	if info.warn or info.stop:
		for cause in Care.concerns(t,id):
			U.wrap(header,cause.reason+cause.action,15,U.INK)
	h.section("接下来六班")
	var next:=S.next_slot(t)
	var assumptions:=PackedStringArray()
	for i in 6:
		var n:=next.y+i
		var d:=next.x+floori(n*.5)
		var half:=n%2
		var appointment:=s.entry(id,d,half)
		var planned:=s.projection(t,id,d,half)
		var state:Vector3i=planned.after
		for phrase:String in planned.assume:
			if phrase not in assumptions:assumptions.append(phrase)
		var hot:=not str(planned.note).is_empty() or state.y<=40 or state.z>=60 or state.x<25
		var row:=U.row(U.box(h.body,U.BLUSH if hot else U.SOFT,9,7,10),7)
		var title:="%s %d 日　%s"%[C.SEASONS[C.season(d)],(d-1)%14+1,"上" if half==0 else "下"]
		U.size_of(U.label(row,title,14,U.MUTED),103)
		var job:String=S.job_name(appointment.get("job","rest"))
		if appointment.get("granted",false):job="约好休息"
		U.size_of(U.label(row,job,15,U.INK,true),107)
		var reason:String=planned.note
		if reason=="":reason="预计　精力 %d　 心情 %d　 压力 %d"%[state.x,state.y,state.z]
		U.label(row,reason,14,U.DANGER if hot else U.INK,false,true)
		if not appointment.is_empty() and not appointment.job in S.TRAINING+["sail","hydro","rest"]:
			U.button(row,"换人",h.visit_ui.bind("cover",{"id":id,"day":d,"half":half}),U.PAPER,72,33,14)
		var choice:Dictionary=appointment.duplicate()
		choice.merge({"id":id,"day":d,"half":half},true)
		U.button(row,"调整",h.visit_ui.bind("shift",choice),U.MINT,73,33,14).disabled=appointment.get("granted",false) or appointment.get("job","")=="sail"
	h.paragraph("预测按现有班表和库存估算。"+("。".join(assumptions)+"。" if assumptions.size() else "空班按休息结算。"))
	h.section("过去 48 小时")
	var lines:=Care.evidence(t,id)
	if lines.is_empty():h.paragraph("还没有结算过的班次或餐食。")
	lines.reverse()
	for e in lines:
		var row:=U.row(U.box(h.body,U.SOFT,10,8,10),8)
		U.size_of(U.label(row,"%s%d日  %s"%[C.SEASONS[C.season(e.day)],(int(e.day)-1)%14+1,C.clock(e.minute)],14,U.MUTED),128)
		var mark:String=e.caption
		if e.key=="shift":mark+="　"+Care.CLASSES[e.load]
		if e.get("second",false):mark+=" · 连续重活"
		U.label(row,mark,15,U.INK,true,true)
		U.label(row,"精力 %+d　 心情 %+d　 压力 %+d"%[e.de,e.dm,e.ds],14,U.DANGER if e.ds>9 or e.dm< -6 else U.IRIS)
	h.footer("个人档案",h.visit_ui.bind("student",{"id":id}),U.SOFT)
	if not s.strike.is_empty():h.footer("听取诉求",h.visit_ui.bind("meeting"))
	else:h.footer("回班表",h.visit_ui.bind("staff"))

func swap(args:Dictionary) -> void:
	var id:String=args.id
	var d:=int(args.day)
	var half:=int(args.half)
	var original:=s.entry(id,d,half)
	h.panel_page("请同伴接班",S.slot_name(d,half),780,603)
	if original.get("job","rest")=="rest":
		h.paragraph("这一班已是休息时间。")
	else:
		h.section(C.name_of(id)+"　/　"+S.job_name(original.job))
		h.paragraph("这次只转交当前一班，原同学留下休息。接替者必须空闲并有本人资格，换班不会复制重复排程。")
		for who:String in s.roster:
			if who==id:continue
			var plan:=s.relay(t,id,who,d,half)
			var part=h.block(h.body,U.MINT if plan.ok else U.SOFT,12,8)
			var row:=U.row(part,9)
			_state(who,row)
			var title:="请她接班" if plan.ok else "暂不合适"
			U.button(row,title,_cover.bind(id,who,d,half),U.IRIS,118).disabled=not plan.ok
			if plan.ok:
				var f:Vector3i=plan.projection
				U.wrap(part,"接班后预计　精力 %d　心情 %d　压力 %d"%[f.x,f.y,f.z],14,U.IRIS)
			else:U.wrap(part,plan.message,14,U.CINNAMON)
	h.footer("暂不换人",h.back,U.SOFT)

func _cover(id:String,next:String,d:int,half:int) -> void:
	if h.handle(s.relay(t,id,next,d,half,true)):h.visit_ui("staff",{"day":d},false)

func meeting() -> void:
	h.panel_page("长桌会议","暂停接班" if not s.strike.is_empty() else "恢复工作",795,657)
	if s.strike.is_empty():
		h.paragraph("休整结束。复工后的两个班次不安排重活。")
		h.footer("回到班表",h.visit_ui.bind("staff"))
		return
	var meeting_data:=s.strike
	var absent:=int(meeting_data.people.size())
	var working:=int(meeting_data.get("active",absent))
	var msg:="近 48 小时本岛 %d 人出勤，%d 人停工。"%[working,absent]
	if meeting_data.get("cancelled",0)>0:msg+="已解除 %d 个预约。"%meeting_data.cancelled
	h.inline_item(h.body,C.date(meeting_data.day)+"　·　幸福 −5",msg,"farm_table",U.BLUSH,72)
	h.paragraph("老师可以下田。无人喷头继续运行，委托期限顺延，已完成的工程进度保留。")
	var concerns:Array=meeting_data.get("concerns",Care.collective(t,meeting_data.people))
	for line in concerns:
		var part=h.block(h.body,U.MINT,12,9)
		U.wrap(part,C.name_of(line.who)+"　"+str(line.reason),16,U.IRIS)
		U.wrap(part,"可以这样安排　"+str(line.action),14,U.INK)
	h.section("实际休息与恢复进度")
	for id:String in meeting_data.people:
		var block=h.block(h.body,U.SOFT,11,8)
		var row:=U.row(block,9)
		_state(id,row)
		U.tag(row,"已休 %d / 2 班"%mini(2,s.pupils[id].pause),U.MINT)
		U.button(row,"查看作息",h.visit_ui.bind("wellbeing",{"id":id}),U.PAPER,93,35,14)
		_observation(id,block)
	h.paragraph("休满 2 班，精力达到 50、心情达到 45、压力回落到 55 或以下。复工后先安排两班普通或轻松的工作。")
	if meeting_data.agreed:
		h.paragraph("今晚给恢复中的同学留免费临时餐。" if not meeting_data.fed else "恢复餐已经送到，再等大家休息好。",U.IRIS)
		h.footer("工作记录",h.visit_ui.bind("log"),U.SOFT)
		h.footer("回到小镇",h.close)
	else:
		h.footer("工作记录",h.visit_ui.bind("log"),U.SOFT)
		h.footer("同意休整，预留临时餐",_negotiate).disabled=t.eligible_teacher()!=""

func _negotiate() -> void:
	if h.handle(s.negotiate(t)):h.redraw()

func evening(args:Dictionary) -> void:
	var g:String=args.get("group",h.target_group)
	var op:String=args.get("job","water")
	if g not in t.farm.groups() and not t.farm.groups().is_empty():g=t.farm.groups().front()
	h.panel_page("晚间互助","自愿报名  ·  本周限一次",787,644)
	for job:String in T.AID:h.tab(T.AID[job],h.visit_ui.bind("evening",{"job":job,"group":g},false),job==op)
	h.paragraph("18:00 至 21:00 可请同学帮忙一小时。每人每周最多一次，每晚最多两人，不会自动安排。也可以由老师预浇，或留到明天。")
	h.inline_item(h.body,"每次幸福 −2　·　精力 −15　心情 −5　压力 +10","预警、休养或刚返航的同学不会留下。轮值不计常规班次经验。","lunch",U.BLUSH,57)
	if op=="water":
		var row:=U.row(h.body,7)
		U.label(row,F.region_name(g)+" · 已通水可预浇 4 畦",15,U.INK,true,true)
		for d in [-1,1]:
			var groups:=t.farm.groups()
			if groups.size()<2:break
			var next:String=groups[posmod(groups.find(g)+d,groups.size())]
			U.button(row,"上一片" if d==-1 else "下一片",h.visit_ui.bind("evening",{"group":next},false),U.MINT)
	for id:String in s.roster:
		var proposal:=t.evening_work(id,op,g)
		var block=h.block(h.body,U.MINT if proposal.ok else U.SOFT,12,8)
		var main:=U.row(block,8)
		_state(id,main)
		U.button(main,"请她帮忙" if proposal.ok else "不参加",_extra.bind(id,op,g),U.IRIS,114).disabled=not proposal.ok
		U.wrap(block,proposal.message,14,U.IRIS if proposal.ok else U.MUTED)
	h.footer("今晚不加班",h.close,U.SOFT)

func _extra(id:String,op:String,g:String) -> void:
	if h.handle(t.evening_work(id,op,g,true),true):h._save_now()
