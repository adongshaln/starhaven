extends RefCounted

const C=preload("res://scripts/settlement/Charter.gd")
const Fields=preload("res://scripts/settlement/Fields.gd")
const P=preload("res://scripts/settlement/Practicum.gd")
const S=preload("res://scripts/settlement/School.gd")
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const T=preload("res://scripts/settlement/Town.gd")
const Outlook=preload("res://scripts/settlement/Outlook.gd")
var h
var t:T
var paths:P
var args:Dictionary
var members:Array
var a:String
var b:String

func render(host,page:String,opts:Dictionary) -> void:
	h=host
	t=h.t
	paths=t.tasks.paths
	members=t.staff.roster
	args=opts
	a=args.get("a",members.front())
	if not a in members:a=members.front()
	b=args.get("b","")
	if b==a or b not in members:b=members[1] if a==members[0] else members.front()
	var tab:=int(opts.get("tab",0))
	if page=="cooperate":
		plan()
		return
	h.panel_page("学园实习簿","长期记录　·　不占委托栏",852,681)
	h.tab("实习驾驶员",h.visit_ui.bind("practicum",{"tab":0,"a":a},false),tab==0)
	h.tab("搭档日记",h.visit_ui.bind("practicum",{"tab":1,"a":a,"b":b},false),tab==1)
	h.tab("实作留影",h.visit_ui.bind("practicum",{"tab":2},false),tab==2)
	match tab:
		0:drivers()
		1:partners()
		2:moments()
	h.footer("同学录",h.visit_ui.bind("pupils"),U.SOFT)
	h.footer("学园研修",h.visit_ui.bind("academy"),U.MINT)
	h.footer("班表",h.visit_ui.bind("staff"))

func _link(changes:Dictionary,keep:=true) -> void:
	args.merge(changes,true)
	h.redraw(keep)

func drivers() -> void:
	var active:=paths.instructor
	var memo:String="独立完成一班机收或机播，可以担任指导员。和另一人共同上一班机械课，学员多获得 1 点经验。一天最多带一班。"
	var header:HBoxContainer=h.inline_item(h.body,"指导员   ·   "+("等候提名" if active=="" else C.name_of(active)),memo,"tractor",U.MINT,81)
	if active!="":
		var eligible:=""
		for student:String in members:
			if student!=active and not t.staff.pupils[student].cert:eligible=student;break
		var button:=U.button(header,"安排带教",h.visit_ui.bind("cooperate",{"a":active,"b":eligible,"kind":"training"}),U.IRIS)
		button.disabled=eligible==""
		if eligible=="":button.tooltip_text="全员已经持证。"
	var list:=members.duplicate()
	list.sort_custom(func(x,y):return _rank(x)>_rank(y))
	for id:String in list:
		var rec:Dictionary=paths.drivers.get(id,{})
		var licensed:bool=t.staff.pupils[id].cert
		var certified:=paths.qualified(t,id)
		var frame:VBoxContainer=h.block(h.body,U.MINT if id==active else U.SOFT,13,10)
		var card:=U.row(frame,11)
		h.portraits.add_card(card,id,72)
		var section:=U.col(card,4,true)
		var title:=U.row(section)
		U.label(title,C.name_of(id)+"    机械 %d 级"%t.staff.level(id,"机械"),17,U.IRIS,true)
		U.tag(title,"指导员" if id==active else ("持证" if licensed else "实习中" if rec else "未报名"),U.SUN if licensed else U.PAPER,U.CINNAMON,13)
		var line:="先学两班机械基础，完成模拟练习后可以实考。"
		if certified:
			line=_first(rec.first)
			U.wrap(section,"累计 %d 班　%d 畦　·　带教 %d 次"%[rec.turns,rec.rows,rec.guided],14,U.IRIS)
		elif licensed:line="已通过考核。独立收完或播完一班北原田，就可以留下纪念。"
		elif id in t.papers:line="有一份考卷等老师批阅。"
		elif not rec.is_empty():line="已报名    ·    累计参加 %d 次实考，可免费补考。"%rec.attempts
		U.wrap(section,line,14,U.INK)
		if certified:
			U.button(card,"留影",_shoot.bind("S01",id),U.PAPER,66)
			U.button(card,"卸任" if id==active else "提名指导员",_appoint.bind("" if id==active else id),U.IRIS,113)
		elif licensed:U.button(card,"查看车道",h.show_road,U.PAPER,106)
		else:U.button(card,"批阅" if id in t.papers else "去上课",h.visit_ui.bind("exam" if id in t.papers else "academy",{"id":id}),U.PAPER,106)

func _rank(id:String) -> int:
	return 12*int(id==paths.instructor)+6*int(paths.qualified(t,id))+3*int(t.staff.pupils[id].cert)+int(id in paths.drivers)

func _appoint(id:String) -> void:
	if h.handle(paths.appoint(t,id)):h.redraw(false)

func _first(row:Dictionary) -> String:
	return "首班   "+S.slot_name(row.day,row.half)+"   "+Fields.region_name(row.group)+"   "+S.job_name(row.job)+" %d 畦"%row.rows

func _choices(who:String,list:Array,selected:String,labels:Callable,cols:=8) -> void:
	var grid:=GridContainer.new()
	grid.columns=cols
	grid.add_theme_constant_override("h_separation",6)
	grid.add_theme_constant_override("v_separation",5)
	h.body.add_child(grid)
	for id in list:
		var change:={who:id}
		if who=="a" and id==b:change.b=a
		if who=="b" and id==a:change.a=b
		var button:=U.button(grid,labels.call(id),_link.bind(change),U.IRIS if id==selected else U.SOFT,0,35,14)
		U.grow(button)

func partners() -> void:
	var tag:=P.key(a,b)
	var row:Dictionary=paths.duets.get(tag,{})
	var unlocked:=paths.unlocked(a,b)
	var earned:int=row.get("pairs",{}).size()
	var top:=U.row(U.box(h.body,U.MINT,15,11,14),13)
	h.portraits.add_card(top,a,82)
	h.portraits.add_card(top,b,82)
	var text:=U.col(top,6,true)
	U.label(text,C.name_of(a)+"    ×    "+C.name_of(b),19,U.IRIS,true)
	U.label(text,"搭档关系 %d　·　合作 %d 班　·　实作 %d / 2"%[P.points(t,a,b),row.get("times",0),mini(2,earned)],15,U.INK)
	if unlocked:U.wrap(text,C.date(row.unlocked)+" 起，两人可以快捷排班。",14,U.CINNAMON)
	else:U.wrap(text,"关系达到 60 后，完成两种不同的配合工作，即可同时排班。",14,U.MUTED)
	var right:=U.col(top,5)
	var issue:=paths.break_issue(t,a,b)
	var tea:=U.button(right,"同桌茶歇",_tea,U.IRIS,114)
	tea.tooltip_text=issue
	tea.disabled=issue!=""
	if unlocked:U.button(right,"搭档合班",h.visit_ui.bind("cooperate",{"a":a,"b":b}),U.SUN)
	h.paragraph(issue if issue!="" else "茶歇 20 分钟，两人关系 +%d，心情各 +2、压力各 −2。每人每天一次。"%(5 if t.amenity("tea_corner") else 3),U.CINNAMON if issue!="" else U.MUTED)
	var left:=U.row(h.body)
	U.label(left,"第一位 · "+C.name_of(a),15,U.IRIS,true,true)
	if unlocked:U.button(left,"搭档合影",_shoot.bind("S02",tag),U.MINT,103,34,14)
	_choices("a",members,a,C.name_of)
	U.label(h.body,"第二位 · "+C.name_of(b),15,U.IRIS,true)
	_choices("b",members,b,C.name_of)
	h.section("配合工作")
	h.paragraph("在班表中让她们同一时段各做其中一项。两人都做成才记一班，交换岗位仍属同一种。当天第一次配合额外增加 2 点关系。")
	for code:String in P.PAIRS:
		var plan_row:Array=P.PAIRS[code]
		var line:=U.row(h.body)
		var passed:bool=code in row.get("pairs",{})
		var seen:bool=code in row.get("kinds",{})
		U.tag(line,"已盖章" if passed else "做过" if seen else "未尝试",U.MINT if passed else U.SOFT,U.IRIS if passed else U.MUTED)
		U.size_of(U.label(line,plan_row[0],15,U.IRIS,true),135)
		U.label(line,S.job_name(plan_row[1])+"   ＋   "+S.job_name(plan_row[2]),15,U.INK,false,true)
		if passed:U.label(line,C.date(row.pairs[code].day),13,U.CINNAMON)
		elif code=="training":U.button(line,"实习簿",_link.bind({"tab":0},false),U.MINT,83,34,14)
		else:U.button(line,"安排",_manual.bind(code),U.SOFT,83,34,14)

func _tea() -> void:
	if h.handle(paths.take_break(t,a,b)):
		h._save_now()
		h.redraw(false)

func _manual(code:String) -> void:
	h.visit_ui("cooperate",{"a":a,"b":b,"kind":code})

func _shoot(which:String,id:String) -> void:
	h.take_portrait(which,id)

func moments() -> void:
	U.button(h.body,"打开河湾相册",h.visit_ui.bind("album"),U.SUN)
	var count:=0
	for id:String in paths.drivers:
		if not paths.qualified(t,id):continue
		var row:Dictionary=paths.drivers[id].first
		var bar:HBoxContainer=h.inline_item(h.body,C.name_of(id)+"的第一班机耕",_first(row),"tractor",U.SOFT,71)
		U.button(bar,"拍摄纪念照",_shoot.bind("S01",id),U.IRIS)
		count+=1
	for tag:String in paths.duets:
		var row:Dictionary=paths.duets[tag]
		if not paths.unlocked(row.a,row.b):continue
		var names:=""
		for code in row.pairs:names+=P.PAIRS[code][0]+"　"
		var bar:HBoxContainer=h.inline_item(h.body,C.name_of(row.a)+"和"+C.name_of(row.b)+"的搭档日",C.date(row.unlocked)+"　"+names,"duty_book",U.MINT,71)
		U.button(bar,"拍摄纪念照",_shoot.bind("S02",tag),U.IRIS)
		count+=1
	if not count:
		h.inline_item(h.body,"把第一天留在相纸上","一名持证同学完成首次机耕，或两位同学成为正式搭档时，就可以在这里拍摄纪念照。","duty_book",U.MINT,96)

func plan() -> void:
	var code:String=args.get("kind","timber")
	var entry:Array=P.PAIRS[code]
	var guide:=code=="training"
	var quick:=guide or paths.unlocked(a,b)
	var when:=S.next_slot(t)
	var d:=int(args.get("day",when.x))
	var half:=int(args.get("half",when.y))
	var group:String=args.get("group",h.target_group)
	var groups:=t.farm.groups()
	if group not in groups:group=groups.front() if not groups.is_empty() else "garden"
	var names:=C.name_of(a)+"  ×  "+C.name_of(b)
	h.panel_page("带教排课" if guide else "搭档合班" if quick else "搭档实作建议",names,827,674)
	var top:=U.row(U.box(h.body,U.MINT,15,10,13),12)
	for i in 2:
		var id:String=[a,b][i]
		var task:String=entry[1+i]
		h.portraits.add_card(top,id,60)
		var text:=U.col(top,4,true)
		U.label(text,C.name_of(id)+"  ·  "+S.job_name(task),17,U.IRIS,true)
		U.label(text,"精力 %d　压力 %d"%[t.resident(id).energy,t.resident(id).stress],14,U.MUTED)
	if guide:
		h.section("选择学员")
		var learners:=members.filter(func(who):return who!=a and not t.staff.pupils[who].cert)
		_choices("b",learners,b,C.name_of,7)
	else:
		var choices:=P.PAIRS.keys()
		choices.erase("training")
		_choices("kind",choices,code,func(k):return P.PAIRS[k][0],4)
	h.paragraph(entry[3],U.INK)
	if code in ["nursery","garden"]:_choices("group",groups,group,Fields.region_name,5)
	var dates:=U.row(h.body,6)
	for day in range(t.day,t.day+4):
		var btn:=U.button(dates,C.date(day),_link.bind({"day":day,"half":when.y if day==when.x else 0}),U.IRIS if day==d else U.SOFT,0,34,14)
		btn.disabled=day<when.x
		U.grow(btn)
	var bands:=U.row(h.body,7)
	for slot in 2:
		var bnd:=U.button(bands,"上午班   8 – 12 时" if slot==0 else "下午班   14 – 18 时",_link.bind({"half":slot}),U.IRIS if slot==half else U.SOFT,0,35,15)
		bnd.disabled=S.time_slot(d,slot)<S.time_slot(when.x,when.y)
		U.grow(bnd)
	if not guide:h.footer("互换岗位",_link.bind({"a":b,"b":a}),U.SOFT)
	if not quick:
		h.paragraph("合班快捷方式还未解锁。先为两人各安排一项，双方都完成才有记录。",U.CINNAMON)
		for i in 2:
			var id:String=[a,b][i]
			var task:String=entry[1+i]
			var shift:={"id":id,"day":d,"half":half,"job":task,"group":group,"count":1}
			var on_duty:=t.staff.entry(id,d,half)
			var done:bool=on_duty.get("job","")==task
			var caption:String=("已安排" if done else "安排")+C.name_of(id)+("  ·  "+S.job_name(task))
			h.footer(caption,h.visit_ui.bind("shift",shift),U.MINT if done else U.IRIS).disabled=done
		return
	var trial:=Outlook.tandem(t,a,b,code,d,half,group)
	if not trial.ok:h.paragraph(trial.message,U.DANGER)
	else:
		h.section("照现有材料和班表推演")
		for result:Dictionary in trial.results:
			var line:=U.row(h.body,6)
			U.label(line,C.name_of(result.id),15,U.IRIS,true)
			U.label(line,result.msg,14,U.INK,false,true).clip_text=true
			U.label(line,"精力 %d　心情 %d　压力 %d"%[result.energy,result.mood,result.stress],14,U.MUTED)
	h.footer("查看班表",h.visit_ui.bind("staff",{"day":d}),U.SOFT)
	h.footer("同时排入两班",_fill.bind(code,d,half,group),U.IRIS).disabled=not trial.ok

func _fill(code:String,d:int,half:int,group:String) -> void:
	var trial:=Outlook.tandem(t,a,b,code,d,half,group)
	if not trial.ok:h.toast(trial.message);return
	if h.handle(paths.plan(t,a,b,code,d,half,group,true)):
		h._save_now()
		h.visit_ui("staff",{"day":d})
