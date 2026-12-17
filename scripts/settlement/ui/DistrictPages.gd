extends RefCounted
## The station register is also a direct route to site selection and to the
## ordinary, fully checked shift editor. It never grants experience itself.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const D=preload("res://scripts/settlement/Districts.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const S=preload("res://scripts/settlement/School.gd")
const Planning=preload("res://scripts/settlement/ui/Planning.gd")
const Desk=preload("res://scripts/settlement/ui/Desk.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const PALETTE:=[Color("#D4EAE8"),Color("#DFEBCF"),Color("#FFE5B2"),Color("#D5E1E4"),Color("#CDE8DB"),Color("#D7E7F3")]
var h:Desk
var t:Town
var id:=""
var record:Dictionary
var course:Dictionary
var index:=0

func render(ui,args:Dictionary) -> void:
	h=ui
	t=h.t
	id=args.get("id","")
	if id not in C.STATIONS:
		id=C.STATIONS[0]
		for station:String in C.STATIONS:
			if t.active(station) and station not in t.districts.rolls:
				id=station
				break
	course=D.COURSES[id]
	record=t.districts.rolls.get(id,{})
	index=C.STATIONS.find(id)
	h.panel_page("北原六站","首班实习  %d / 6     ·     %d 点"%[t.districts.rolls.size(),t.points],884,682)
	for station:String in C.STATIONS:
		var badge:="  ✓" if station in t.districts.rolls else ""
		h.tab(D.place_of(station)+badge,h.visit_ui.bind("districts",{"id":station},false),id==station)
	_banner()
	if t.active(id):
		_operating(args)
	else:
		_design(args)
	if t.districts.all_done():
		var line:=U.row(h.body,10)
		U.label(line,"六站都留下了同学们的名字。",15,U.IRIS,true,true)
		U.button(line,"布置纪念路标",h.visit_ui.bind("decor",{"focus":"six_paths"}),U.SUN,148,36)
	else:
		U.wrap(h.body,"每站首次实习获得 1 点幸福，实习者好感 +2。集齐六站记录后，可布置纪念路标。",14)

func _banner() -> void:
	var panel:=U.box(h.body,PALETTE[index],16,8,15)
	var band:=U.row(panel,18)
	band.add_child(h._preview(id,166))
	var right:=U.col(band,8,true)
	right.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var line:=U.row(right,9)
	U.label(line,C.name_of(id),24,U.INK,true)
	var tag:="选址中"
	if t.active(id):
		tag=B.lot_name(B.at_lot(B.bounds(t.layout.pieces[id]).get_center()))
	elif id in t.layout.stored:tag="已收纳"
	elif id in t.projects:tag="在建"
	elif t.requirement(id)!="":tag="规划图纸"
	U.tag(line,tag,U.PAPER,U.IRIS,14)
	if record:U.tag(line,"已开课",U.SUN,U.CINNAMON,14)
	U.wrap(right,"落成　"+course.basic,16,U.INK)
	U.wrap(right,("进阶　" if record else "首班后　")+course.advance,15,U.IRIS)
	if record:
		U.label(right,"%s　%s完成首班　·　共 %d 班　·　最近是%s"%[C.date(record.day),C.name_of(record.who),record.count,C.name_of(record.last)],14,U.MUTED)

func _course_info() -> void:
	var box:=h.block(h.body,U.SOFT,14,9)
	var line:=U.row(box)
	U.label(line,course.title,18,U.INK,true)
	U.tag(line,course.skill+" 2 级",U.MINT)
	U.tag(line,"协作设施  "+C.name_of(course.partner),U.PAPER,U.IRIS)
	U.tag(line,"普通班",U.PAPER,U.MUTED)
	U.wrap(box,"开班交付　"+C.pretty(course.price)+"　　　收工带回　"+C.pretty(course.goods),15,U.INK)
	U.wrap(box,course.tip,14,U.MUTED)

func _design(args:Dictionary) -> void:
	var project:Dictionary=C.PROJECTS[id]
	var info:=B.profile(id)
	var lots:=t.layout.station_lots(id)
	var needed:=t.requirement(id)
	var expense:=t.missing(C.cost(project))
	h.section("整座放在一片"+D.place_of(id)+"内　·　%d × %d 格　·　承载 %d 级　·　门前留 3 × 2 格"%( [info.w,info.h,info.grade] ))
	h.paragraph("立项需要　"+C.pretty(C.cost(project))+"　·　%d 人班"%project.work,U.INK)
	var available:=id not in t.projects and id not in t.layout.stored
	if available:
		var line:=U.row(h.body)
		var suggested:=int(args.get("lot",-1))
		if suggested not in lots:suggested=int(lots[0]) if lots else -1
		U.label(line,"选地",15,U.IRIS,true)
		for n in 24:
			if B.lot_type(n)!=index:continue
			var open:=n in lots
			var name_:=String.chr(65+n%6)+str(1+floori(n/6.))
			var action:=h.visit_ui.bind("districts",{"id":id,"lot":n},false) if open else h.visit_ui.bind("lot",{"lot":n})
			U.grow(U.button(line,name_ if open else "开垦 "+name_,action,U.IRIS if n==suggested else (U.MINT if open else U.SOFT),0,36,14))
		var message:="先在实地调整，确认地质、占地和入口。确认后才扣款。"
		if needed!="":message=needed+"。落成后可登记首班实习。"
		elif expense!="":message=expense+"。可以先查看预定用地。"
		h.paragraph(message,U.CINNAMON if needed!="" or expense!="" else U.IRIS)
		h.footer("北原图册",h.visit_ui.bind("north"),U.SOFT)
		h.footer("建设簿",h.visit_ui.bind("build"),U.MINT)
		if needed!="" and (not t.achieved("hall") or not t.achieved(course.partner)):
			var missing:String="hall" if not t.achieved("hall") else course.partner
			h.footer("查看"+C.name_of(missing),h.visit_ui.bind("blueprint",{"id":missing}))
		else:
			h.footer("预览选址" if expense!="" else "选址建造",_locate.bind(suggested)).disabled=needed!="" or suggested<0
	elif id in t.projects:
		var plan:=t.staff.construction_plan(t,id)
		h.paragraph("施工中 %d 人　·　预排 %d 班　·　"%[plan.active,plan.pending]+S.construction_status(t,plan),U.IRIS)
		h.footer("查看工程",h.visit_ui.bind("projects",{"focus":id}),U.SOFT)
		h.footer("安排施工" if plan.open>0 else "查看班表",h.visit_ui.bind("staff",{"job":"construct","target":id}))
	else:
		h.paragraph("设施已收纳，服务暂时中止。重新放置后可继续使用。")
		h.footer("查看收纳",h.visit_ui.bind("stored"),U.SOFT)
		h.footer("重新放置",_locate.bind(-1))
	_course_info()

func _locate(lot:int) -> void:
	if t.eligible_teacher()!="":h.toast(t.eligible_teacher());return
	var moving:=id in t.layout.stored
	var site:Dictionary=t.layout.stored[id] if moving else t.layout.station_candidate(id,lot)
	h._controller=Planning.new()
	h._controller.enter(h,"move" if moving else "build",id,site)

func _operating(args:Dictionary) -> void:
	_course_info()
	var next:=S.next_slot(t)
	var slot:=clampi(int(args.get("at",S.time_slot(next.x,next.y))),S.time_slot(next.x,next.y),S.time_slot(t.day+3,1))
	var day:=floori(slot/2.)
	var half:=slot%2
	var line:=U.row(h.body,7)
	U.label(line,"实习安排",16,U.IRIS,true)
	for i in range(S.time_slot(next.x,next.y),S.time_slot(t.day+3,1)+1):
		var at:=floori(i/2.)
		var label:="今" if at==t.day else ("明" if at==t.day+1 else ("%d日"%((at-1)%14+1)))
		label+="上午" if i%2==0 else "下午"
		U.grow(U.button(line,label,h.visit_ui.bind("districts",{"id":id,"at":i},false),U.IRIS if i==slot else U.SOFT,0,35,14))
	var cost:=t.missing(course.price)
	var booked:=_get_teacher(day,half)
	if booked!="":
		U.wrap(h.body,C.name_of(booked)+"已登记这班实习。可从班表调整。",15,U.IRIS)
	elif cost!="":
		U.wrap(h.body,cost+"，开工时材料不足会改为休息。",14,U.DANGER)
	_candidates(day,half,booked)
	h.footer("管理设施",h.visit_ui.bind("property",{"id":id}),U.SOFT)
	h.footer("到实地",h.place_area.bind("north",id),U.MINT)
	h.footer("完整班表",h.visit_ui.bind("staff",{"day":day,"job":"seminar","target":id}))

func _get_teacher(day:int,half:int) -> String:
	for who in t.staff.roster:
		var entry:=t.staff.entry(who,day,half)
		if entry.get("job","")=="seminar" and entry.target==id:return who
	return ""

func _candidates(day:int,half:int,booked:String) -> void:
	var people:=[]
	for who:String in t.staff.roster:
		var entry:=t.staff.entry(who,day,half)
		var action:={"id":who,"day":day,"half":half,"job":"seminar","target":id}
		var review:=t.staff.review(t,who,day,half,action)
		var rank:=t.staff.level(who,course.skill)
		var priority:=0 if who==booked else (1 if review.ok and entry.is_empty() else (2 if review.ok else 3))
		people.append([priority*10-rank,who,rank,entry,action,review])
	people.sort_custom(func(a,b):return a[0]<b[0])
	var grid:=GridContainer.new()
	grid.columns=2
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",6)
	h.body.add_child(grid)
	for data:Array in people:
		var who:String=data[1]
		var rank:int=data[2]
		var entry:Dictionary=data[3]
		var action:Dictionary=data[4]
		var review:Dictionary=data[5]
		var panel:=U.box(grid,U.MINT if review.ok else U.SOFT,9,6,11)
		U.grow(panel)
		var row:=U.row(panel,7)
		h.portraits.add_card(row,who,46)
		var detail:=U.col(row,2,true)
		U.label(detail,"%s　·　%s %d 级"%[C.name_of(who),course.skill,rank],15,U.IRIS,true)
		var note:String=review.message
		if review.ok:
			var f:=t.staff.projection(t,who,day,half,review.order)
			note="收工精力 %d　压力 %d"%[f.after.x,f.after.z]
			if not entry.is_empty():note="已排"+S.job_name(entry.job)+"，点击查看"
			if who==booked:note="已登记本班实习"
			if f.note!="":note=f.note
		U.wrap(detail,note,13,U.MUTED if review.ok else U.CINNAMON)
		if review.ok:U.button(row,"查看" if entry else "选用",h.visit_ui.bind("shift",action),U.IRIS if not entry else U.PAPER,69,35,14)
		else:U.button(row,"档案",h.visit_ui.bind("student",{"id":who}),U.PAPER,69,35,14)
