extends RefCounted

const HealthPanel=preload("res://scripts/settlement/ui/HealthPanel.gd")
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const S=preload("res://scripts/settlement/School.gd")
const F=preload("res://scripts/settlement/Fields.gd")
const Desk=preload("res://scripts/settlement/ui/Desk.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const KEYS:=["staff","shift","pupils","student","log","academy","exam","routine"]
const SUBJECTS:=["农田","采集与建设","加工与设备","课程与考证"]
const CATEGORIES:=[
	["rest","water","harvest","sow","care","fieldwork","reap","plant","orchard"],
	["rest","wood","stone","construct","copper","iron","quartz","vendor"],
	["rest","flour","bread","chef","smelt_c","smelt_i","can","spray4","spray8","spray16"],
	["rest","hydro","lesson","practice","exam","coach","pilot","chart","seminar"]
]
const LESSONS:={
	"hydro":"水利入门课每人两班。其余经验要在田边实作。",
	"lesson":"每班机械经验 +1，机械 1 级后可模拟练习。",
	"practice":"一次报名 120 点。完成后可以预约考试，补考免费。",
	"exam":"交卷后请老师批阅三张排程表，答对两题即通过。",
	"coach":"老师辅导一整班，按辅助模式完成排程考试。",
	"pilot":"每班航务经验 +1。2 级可以准备领航实习。",
	"chart":"领航实习需航务 2 级、报名 120 点。结业获得领航证。"
}
const Yearbook=preload("res://scripts/settlement/ui/Yearbook.gd")
var yearbook:=Yearbook.new()
var h:Desk
var t:Town
var s:S

func render(desk,key:String,args:Dictionary) -> void:
	h=desk
	t=h.t
	s=t.staff
	match key:
		"staff":calendar(args)
		"shift":edit(args)
		"pupils":pupils(args)
		"student":student(args)
		"log":logbook(args)
		"academy":academy(args)
		"exam":exam(args)
		"routine":routine(args)

func _tag_status(id:String) -> String:
	if t.city.health.is_sick(id):return HealthPanel.status(t,id)
	var p:Dictionary=s.pupils[id]
	if p.stop:return "休整中"
	if p.warn:return "想换班"
	if p.observe>0:return "复工观察"
	if p.pending:return "待批阅"
	if p.cert and p.pilot:return "持双证"
	if p.cert:return "驾驶员"
	if p.pilot:return "领航员"
	return C.student_interest(id)+"兴趣"

func _class_name(order:Dictionary) -> String:
	var title:=S.job_name(order.job)
	if order.get("repeat",false):title+="  ↻"
	if order.job=="construct":title=t.projects.get(order.get("target",""),{}).get("name","施工")
	elif order.job=="packing":title=t.counter.KINDS[order.index]+" · 装箱"
	elif order.job in S.LEARNING.ROLES:title=order.target+("主讲" if order.job=="instruct" else "听课")
	elif order.job=="seminar":title=C.name_of(order.target)+" · 实习"
	elif order.job in ["sow","plant"]:title+=" "+C.name_of(order.get("crop",t.farm.selected))
	elif order.job=="chef":title+=" "+t.dining.MENU.get(order.get("recipe","porridge"),{}).get("name","")
	return title

func _past(id:String,day:int,half:int) -> Dictionary:
	for line in s.work_log:
		if line.who==id and line.day==day and line.half==half:return line
	return {}

func _head(id:String,parent:Node,px:=67) -> VBoxContainer:
	h.portraits.add_card(parent,id,px)
	var info:=U.col(parent,5,true)
	info.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var line:=U.row(info,7)
	U.label(line,C.name_of(id),18,U.INK,true)
	var warning:bool=s.pupils[id].warn or s.pupils[id].stop
	U.tag(line,_tag_status(id),U.BLUSH if warning else U.LILAC,U.DANGER if warning else U.IRIS,13)
	Yearbook.states(info,S.state_of(t.resident(id)),68)
	return info

func _match_day(id:String,d:int,filter_by:int) -> bool:
	if filter_by==0:return true
	if t.city.health.is_sick(id):return filter_by==2
	var person:Dictionary=s.pupils[id]
	if filter_by==2:
		var now:=S.state_of(t.resident(id))
		return t.city.health.debt_of(id)>=2 or person.stop or person.warn or person.observe>0 or now.y<=40 or now.z>=60
	var first:=S.next_slot(t)
	for half in 2:
		if S.time_slot(d,half)>=S.time_slot(first.x,first.y) and s.entry(id,d,half).is_empty():return true
	return false

func _filter_day(d:int,settings:Dictionary) -> int:
	var current:=clampi(int(settings.get("visible",0)),0,2)
	var band:=U.row(h.content,7)
	h.content.move_child(band,h.scroll_area.get_index())
	for i in 3:
		var count:=0
		for id:String in s.roster:
			if _match_day(id,d,i):count+=1
		var words:String=["全班","有空班","需关照"][i]
		var new_args:=settings.duplicate(true)
		new_args.visible=i
		var hit:=U.button(band,words+" "+str(count),h.visit_ui.bind("staff",new_args,false),U.LILAC if i==current else U.PAPER,0,34,14)
		hit.tooltip_text=["显示所有同学","还有未开始、未安排的班次","静养、缺觉、换班、休整或复工观察"][i]
		if i==current:
			hit.add_theme_stylebox_override("normal",U.frame(U.LILAC,10,3,17,Color(U.IRIS,.46)))
			hit.add_theme_color_override("font_color",U.IRIS)
	U.spacer(band)
	for title in ["上午   08:00 – 12:00","下午   14:00 – 18:00"]:
		var l:=U.label(band,title,15,U.IRIS,true)
		l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		U.size_of(l,210)
	U.spacer(band,90,1)
	return current

func calendar(args:Dictionary) -> void:
	var next:=S.next_slot(t)
	var day:=clampi(int(args.get("day",next.x)),t.day,t.day+3)
	var requested:String=args.get("job","")
	var project:String=args.get("target","") if requested=="construct" else ""
	var plan:=s.construction_plan(t,project)
	if requested=="construct" and (plan.is_empty() or plan.open==0):
		requested=""
		args=args.duplicate()
		args.erase("job")
		args.erase("target")
	var group:String=args.get("group",h.target_group)
	var crew:=s.workers_in(day)
	var health:=HealthPanel.warning(t)
	var everyone_off:bool=health.get("sick",0)>0 and health.sick==s.roster.size()
	h.panel_page("学生班表","出勤 %d / %d 人　·　晚餐 %d 锅"%[crew.size(),t.staff_limit(),ceili(crew.size()/4.)],963,693)
	for d in range(t.day,t.day+4):
		var new_args:=args.duplicate()
		new_args.day=d
		h.tab(("今天　" if d==t.day else ("明天　" if d==t.day+1 else ""))+C.SEASONS[C.season(d)]+" %d 日"%[(d-1)%14+1],h.visit_ui.bind("staff",new_args,false),d==day)
	if requested!="":
		var caption:="请选择 "+S.job_name(requested)+" 的人和班次"
		if requested=="construct":caption=t.projects[project].name+"　·　"+S.construction_status(t,plan)+"　·　请选择空班"
		elif requested=="seminar":caption+="　·　"+C.name_of(args.get("target",C.STATIONS[0]))
		elif requested=="orchard" or requested in S.FARM_JOBS:caption+="　·　"+F.region_name(group)
		if requested=="construct":
			var band:=U.row(h.body,8)
			U.tag(band,caption,U.CUSTARD,U.INK,15)
			U.spacer(band)
			var reset:=args.duplicate()
			reset.erase("job")
			reset.erase("target")
			U.button(band,"切回普通排班",h.visit_ui.bind("staff",reset,false),U.SOFT,142,34,14)
		else:U.tag(h.body,caption,U.SUN,U.INK,15)
	elif not s.strike.is_empty():
		U.button(h.body,"同学们提出罢工  ·  到长桌听取意见",h.visit_ui.bind("meeting"),U.BLUSH)
	elif health:
		U.button(h.body,health.text+"　›",h.visit_ui.bind("city",{"tab":2}),U.BLUSH if health.sick else U.CUSTARD,0,39,15)
	else:
		h.paragraph("点空班安排工作，留空就能休息。连排重活会增加压力。")
	if "3" in t.tasks.milestones:
		var desk_hint:="农务簿    "+t.office.period(t)+"，开工时检查空班" if t.office.status(t)!="off" else "农务簿    同时安排多片田区，先看收工推演"
		U.button(h.body,desk_hint+"　·　K",h.visit_ui.bind("office",{"group":group}),U.MINT,0,38,15)
	var filter_by:=_filter_day(day,args)
	h.body.add_theme_constant_override("separation",8)
	var shown:=0
	for id:String in s.roster:
		if not _match_day(id,day,filter_by):continue
		shown+=1
		var band:=U.BLUSH if s.pupils[id].stop or s.pupils[id].warn else Color("#F0F4FC")
		var item:=U.row(U.box(h.body,band,11,8,22),9)
		_head(id,item)
		for half in 2:
			var entry:=s.entry(id,day,half)
			var job:String=entry.get("job","rest")
			var title:="安排工作" if requested=="" else "安排"+S.job_name(requested)
			var bg:=U.PAPER
			var disabled:=false
			var tooltip:="未安排会自动休息"
			var now:=S.time_slot(next.x,next.y)>S.time_slot(day,half)
			if now and entry.is_empty():
				var past:=_past(id,day,half)
				title=S.job_name(past.get("job","rest"))+"  ·  已结束"
				disabled=true
				tooltip=past.get("msg","已结束")
			elif not entry.is_empty():
				title=_class_name(entry)
				if entry.has("peer") and not entry.get("started",false):title+="  ·  "+C.name_of(entry.peer)+"同班"
				disabled=entry.get("started",false) or job=="sail" or entry.get("granted",false)
				if disabled:title+="  ·  "+("进行中" if entry.get("started",false) else ("约好休息" if entry.get("granted",false) else "在船上"))
				else:
					var result:=s.forecast(t,id,day,half)
					bg=U.BLUSH if result.z>=60 or result.y<=40 else U.MINT
					tooltip="预计结算后   精力 %d   心情 %d   压力 %d"%[result.x,result.y,result.z]
				if requested!="" and requested!="construct" and not disabled:tooltip+="。提议改为 "+S.job_name(requested)
			var options:=args.duplicate(true)
			options.merge({"id":id,"day":day,"half":half},true)
			# A project shortcut fills vacancies. Occupied seats must still
			# open their own job, so editing one cannot silently replace it.
			if requested in ["","construct"] and not entry.is_empty() and not disabled:options.merge(entry,true)
			if not options.has("group"):options.group=group
			var open:=h.visit_ui.bind("shift",options)
			if job=="packing":
				open=h.visit_ui.bind("orders",{"day":day})
				disabled=false
				tooltip="打开商廊查看备货，开工前可撤单。"
			if job in S.LEARNING.ROLES:
				open=h.visit_ui.bind("lessons",{"skill":entry.target})
				disabled=false
				tooltip="查看公开课安排，开课前可同时撤下两人。"
			if not now and t.city.health.is_sick(id):
				title=HealthPanel.status(t,id)
				disabled=true
				bg=U.BLUSH
				tooltip=HealthPanel.roster(t,id)
			var empty:=not disabled and entry.is_empty()
			var btn:=U.button(item,title,open,bg,210,54,15 if title.length()<=11 else 14)
			if empty:
				btn.add_theme_stylebox_override("normal",U.frame(U.CLOUD,15,6,17,Color(U.SKY,.43)))
				btn.add_theme_color_override("font_color",U.IRIS)
				var plus:=U.label(btn,"＋",17,U.IRIS,true)
				U.place(plus,0.,.5,13,-16,23,32)
			if title.length()>12:
				btn.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
				btn.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
				tooltip=title+"　"+tooltip
			btn.clip_text=true
			btn.disabled=disabled
			btn.tooltip_text=tooltip
		U.button(item,"档案",h.visit_ui.bind("student",{"id":id}),U.LILAC,68,39,14)
	if shown==0:
		h.inline_item(h.body,"大家都好" if filter_by==2 else "这一页排满了","目前没有同学需要特别关照。" if filter_by==2 else "看看下一天，或切回全班调整已排的工作。","ui_rosette" if filter_by==2 else "ui_register",U.MINT,82)
	if day==t.day and not t.first_bell:
		h.paragraph("按「开工」开始上午班。收割、播种、采矿和快进也会推进时间。",U.CINNAMON)
	var menu:Dictionary=args.duplicate()
	menu.more=not args.get("more",false)
	if menu.more:
		h.footer("更多   ›",h.visit_ui.bind("staff",menu,false),U.SOFT,122)
		h.footer("收工预估",h.visit_ui.bind("outlook",{"day":day}),U.MINT)
		if everyone_off:h.footer("分配住房",h.visit_ui.bind("city",{"tab":2}),U.MINT)
		else:h.footer("快速排班",h.visit_ui.bind("routine",{"day":day,"group":group}),U.MINT)
	else:
		h.footer("‹   返回",h.visit_ui.bind("staff",menu,false),U.SOFT,122)
		h.footer("工作记录",h.visit_ui.bind("log"),U.MINT)
		h.footer("课程与资格",h.visit_ui.bind("academy"),U.MINT)
		h.footer("搭档",h.visit_ui.bind("practicum",{"tab":1}),U.MINT)
		return
	var caption:="完成排班"
	if day==t.day and not t.first_bell:caption="开工  ›"
	h.footer(caption,_go.bind(day))

func _go(day:int) -> void:
	h.close()
	if day==t.day and not t.first_bell:
		if t.minute<480:t.skip_to(480)
		elif not t.first_bell:t.start_day()
		h.speed=1.
		h.toast("上午班已经开始，12 点收工")
		h.refresh()

func _option(args:Dictionary,changes:Dictionary) -> void:
	var values:=args.duplicate(true)
	values.merge(changes,true)
	h.visit_ui("shift",values,false)

func _list(parent:Node,items:Array,current,options:Dictionary,attr:String,display:Callable,columns:=5) -> void:
	var grid:=GridContainer.new()
	grid.columns=columns
	grid.add_theme_constant_override("h_separation",7)
	grid.add_theme_constant_override("v_separation",6)
	parent.add_child(grid)
	for key in items:
		var change:Dictionary={attr:key}
		if attr=="job":
			change["count"]=0
			change["index"]=-1
			change["repeat"]=false
		var btn:=U.button(grid,display.call(key),_option.bind(options,change),U.IRIS if current==key else U.SOFT,112,39,15)
		U.grow(btn)

func edit(args:Dictionary) -> void:
	var id:String=args.id
	if t.city.health.is_sick(id):
		h.panel_page(C.name_of(id),HealthPanel.status(t,id),686,410)
		h.paragraph(HealthPanel.roster(t,id))
		HealthPanel.summary(h,id)
		h.footer("查看班表",h.visit_ui.bind("staff"))
		return
	var d:=int(args.day)
	var half:=int(args.half)
	var g:String=args.get("group","garden")
	var job:String=args.get("job","water")
	var groups:Array=t.orchard.groups(t) if job=="orchard" else t.farm.groups()
	if g not in groups and groups:g=groups[0]
	if job=="tutor":job="rest"
	if not job in S.JOBS:job="rest"
	var tab:=int(args.get("tab",0))
	if not job in CATEGORIES[tab]:
		for i in CATEGORIES.size():
			if job in CATEGORIES[i]:tab=i;break
	var crop:String=args.get("crop",t.farm.selected)
	var target:String=args.get("target",t.projects.keys().front() if not t.projects.is_empty() else "")
	if job=="seminar" and target not in C.STATIONS:
		target=C.STATIONS[0]
		for station:String in C.STATIONS:
			if t.active(station):
				target=station
				break
	if job=="construct" and target not in t.projects and not t.projects.is_empty():target=t.projects.keys().front()
	var usually:bool=args.get("repeat",false) and job!="seminar"
	var order:={"who":id,"day":d,"half":half,"job":job,"group":g,"target":target,"crop":crop,
		"count":int(args.get("count",0)),"index":int(args.get("index",-1)),"vertical":bool(args.get("vertical",false)),"repeat":usually}
	if job=="chef":order.recipe=args.get("recipe","porridge")
	h.panel_page(C.name_of(id)+"的安排",S.slot_name(d,half),838,698)
	for i in SUBJECTS.size():h.tab(SUBJECTS[i],_option.bind(args,{"tab":i,"job":CATEGORIES[i][1],"count":0,"repeat":false}),tab==i)
	_list(h.body,CATEGORIES[tab],job,args,"job",S.job_name)
	if job=="seminar":
		var header:=U.row(h.body)
		U.label(header,"选择实习站",17,U.IRIS,true,true)
		U.button(header,"本站详情",h.visit_ui.bind("districts",{"id":target,"at":S.time_slot(d,half)}),U.MINT,106,34,14)
		_list(h.body,C.STATIONS,target,args,"target",C.name_of,3)
	if job=="orchard":
		h.section("选择果园")
		if groups.is_empty():U.button(h.body,"还没有果树，去看苗圃",h.visit_ui.bind("grove",{"tab":1}),U.MINT)
		else:_list(h.body,groups,g,args,"group",F.region_name,4)
	if job in S.FARM_JOBS+Town.SPRAYS:
		h.section("选择田区")
		if t.farm.groups().is_empty():h.paragraph("没有可工作的田，先放回田框。")
		else:_list(h.body,t.farm.groups(),g,args,"group",F.region_name,4)
	if job in ["sow","plant","fieldwork"]:
		_list(h.body,C.CROPS.keys(),crop,args,"crop",C.name_of,4)
	if job=="construct":
		if not t.projects.is_empty():_list(h.body,t.projects.keys(),target,args,"target",func(k):return t.projects[k].name,3)
		else:U.button(h.body,"没有待建工程，去建设簿立项",h.visit_ui.bind("build"),U.MINT)
	if job in Town.SPRAYS:
		var amount:=t._spray_slots(g,job,order.vertical).size()
		var keys:=[-1]
		for i in amount:keys.append(i)
		h.section("接口位置")
		_list(h.body,keys,order.index,args,"index",func(k):return "自动选择" if k<0 else "第 %d 组"%(k+1))
		if job=="spray8":U.button(h.body,"方向　"+("纵向" if order.vertical else "横向"),_option.bind(args,{"vertical":not order.vertical}),U.MINT)
	if job=="chef":
		h.section("收工后放进食物柜，便当直接装盒")
		_list(h.body,t.dining.MENU.keys(),order.recipe,args,"recipe",func(k):return t.dining.MENU[k].name,4)
		var capacity:=1+floori(s.level(id,"料理")/2.)
		order.count=clampi(order.count,1,capacity)
		var r:=U.row(h.body)
		U.label(r,"制作数量",15,U.IRIS,true)
		_list(r,range(1,capacity+1),order.count,args,"count",func(k):return str(k)+(" 份" if order.recipe=="bento" else " 锅"))
	if job in ["smelt_c","smelt_i","spray4","flour","bread"]:
		var item:=U.row(h.body)
		U.label(item,"加工数量",15,U.IRIS,true)
		var counts:=[1,2] if job in ["smelt_c","smelt_i","spray4"] else [1,2,3,4]
		if job!="spray4":counts.push_front(0)
		else:order.count=maxi(1,order.count)
		_list(item,counts,order.count,args,"count",func(k):return "尽量多" if k==0 else str(k)+" 批")
	var skill:String=Town.School.Care.skill_for(order,s)
	var burden:=s.load_for(t,order)
	var outlook:=s.projection(t,id,d,half,order)
	var projected:Vector3i=outlook.after
	var current:Vector3i=outlook.before
	var risk:=projected.z>=60 or projected.y<=40 or projected.x<25
	var summary:=h.block(h.body,U.BLUSH if risk else U.MINT)
	var state:=U.row(summary,12)
	h.portraits.add_card(state,id,54)
	var quality:=U.col(state,4,true)
	var load_name:String={"重":"重体力","普":"普通班","轻":"轻负荷","休":"休息"}[burden]
	U.label(quality,load_name+("    /    %s %d 级"%[skill,s.level(id,skill)] if skill!="" else ""),16,U.INK,true)
	U.label(quality,"精力 %d → %d       心情 %d → %d       压力 %d → %d"%[current.x,projected.x,current.y,projected.y,current.z,projected.z],15,U.INK)
	var report:=_job_blurb(order)
	U.wrap(summary,report,14,U.INK)
	if job in S.MACHINES and g.begins_with("n"):U.button(summary,"查看机耕路线",h.show_road.bind(g,order),U.PAPER,0,36)
	var checked:=s.review(t,id,d,half,order)
	var reason:=str(checked.message)
	if outlook.double:U.wrap(summary,"连续两个重班，下午额外心情 −4，压力 +6。",14,U.DANGER)
	if not outlook.assume.is_empty():U.wrap(summary,"。".join(outlook.assume)+"。",14,U.CINNAMON)
	if reason!="":h.paragraph(reason,U.DANGER)
	elif outlook.note!="":h.paragraph(outlook.note+"，开工前按实际状态再确认。",U.CINNAMON)
	elif risk:h.paragraph("预计负担偏高。压力达到 80 或心情降到 25 可能停工。可以换人、改上课或留一班休息。",U.DANGER)
	else:h.paragraph("预计数值包含前面的班次。实际开工时再查设备、天气、材料和个人状态。")
	if "3" in t.tasks.milestones and job in S.FARM_JOBS+["wood","stone","bread","flour","chef","smelt_c","smelt_i","copper","iron","quartz"]:
		h.footer("每日重复　"+("开" if usually else "关"),_option.bind(args,{"repeat":not usually}),U.MINT if usually else U.SOFT)
	var existing:=s.entry(id,d,half)
	if existing.get("job","rest") not in S.TRAINING+["rest","sail","hydro"] and not existing.get("started",false):
		h.footer("找人接班",h.visit_ui.bind("cover",{"id":id,"day":d,"half":half}),U.MINT)
	h.footer("改为休息",_assign.bind(id,d,half,{"job":"rest"}),U.SOFT)
	var label:="安排"+S.job_name(job)
	if job=="seminar" and not existing.is_empty() and (existing.job!=job or existing.get("target")!=target):
		h.paragraph("确认后会替换原安排「"+_class_name(existing)+"」。",U.CINNAMON)
		label="改为北原实习"
	h.footer(label,_assign.bind(id,d,half,order),U.IRIS).disabled=reason!=""

func _job_blurb(o:Dictionary) -> String:
	var job:String=o.job
	if job=="seminar":
		var course:Dictionary=t.districts.COURSES[o.target]
		var shortage:=t.missing(course.price)
		var details:String=course.title+"　·　开班交 "+C.pretty(course.price)+"，收工带回 "+C.pretty(course.goods)+"。"
		if o.target not in t.districts.rolls:details+="首班后"+course.advance
		if shortage!="":details+="目前"+shortage+"，不足会改为休息。"
		return details
	if job=="vendor":return "赶集日下午 14 至 18 时接待五轮来客。商贸 2 级可多谈一档售价，4 级时每轮多售一份。开工前先上架。"
	if job=="orchard":
		var plan:=t.orchard.plan(t,o,false)
		return ("本班可照料 %d 株，预计采果 %d 份。"%[plan.plots.size(),plan.incoming] if plan.ok else plan.message)+" 开工时先采果、再补水和授粉，农艺 2 级可在浇水时同时授粉。"
	if job in S.FARM_JOBS:
		var planned:=t.field_plan(o,false)
		if planned.ok:return "按当前田况可做 %d 畦，种子费 %d 点，机具费 %d 点。"%[planned.plots.size(),planned.seed_sum,planned.fee]
		return "按当前田况　"+planned.message+"。可先预约，开工时再核对。"
	if job=="chef":
		var menu:=t.dining.prepare(t,o.recipe,"store",o.who,o.count)
		if not menu.ok:return menu.message
		return "开工时取 "+C.pretty(menu.cost)+"，收工后完成 %d 份。"%menu.n+("料理 4 级保证好火候。" if s.level(o.who,"料理")>=4 else "每升两级多做一锅。")
	if job in Town.CRAFTS:return t.process_plan(job,o.who,o.count).message
	if job in Town.SPRAYS:return t.spray_plan(o).message
	if job in LESSONS:return LESSONS[job]
	if job in C.MINES:return "每趟带回 "+C.pretty(C.MINES[job].output)+"。老师和同学每天共用两个矿位。"
	if job=="construct":
		if o.target in t.projects:
			var plan:=s.construction_plan(t,o.target,o)
			return t.projects[o.target].name+"　·　排入本班后"+S.construction_status(t,plan)+"。开工时会再检查出勤。"
		return "选择要施工的工程。"
	if job in ["wood","stone"]:return "本班结束时取得 %d 份%s。"%[4+floori(s.level(o.who,"营造")/2.)+int(t.has_perk("haul")),C.ITEMS[job]]
	return "休息一班，精力 +25、心情 +6、压力 −10。"

func _assign(id:String,d:int,half:int,opts:Dictionary) -> void:
	var result:=s.assign(t,id,d,half,opts)
	if h.handle(result):
		var record:Dictionary=h.history.pop_back() if not h.history.is_empty() and h.history.back().page=="staff" else {}
		var previous:Dictionary=record.get("args",{})
		var settings:={"day":d,"group":opts.get("group","garden"),"visible":previous.get("visible",0)}
		var project:String=previous.get("target","")
		if previous.get("job","")=="construct" and project in t.projects:
			var plan:=s.construction_plan(t,project)
			if plan.open>0:
				settings.job="construct"
				settings.target=project
			else:h.toast(t.projects[project].name+"　·　"+S.construction_status(t,plan))
		h.visit_ui("staff",settings,false)
		if record.get("scroll",0)>0:h.scroll_area.set_deferred("scroll_vertical",record.scroll)

func routine(args:Dictionary) -> void:
	var group:String=args.get("group","garden")
	var day:=int(args.get("day",S.next_slot(t).x))
	var task:String=args.get("task","gather" if t.day==1 else "fields")
	if group not in t.farm.groups() and not t.farm.groups().is_empty():group=t.farm.groups()[0]
	h.panel_page("快速排班",C.date(day),815,628)
	for k in ["gather","fields","works","water","harvest"]:
		var opts:=args.duplicate()
		opts.task=k
		h.tab({"gather":"备木石","fields":"田间接力","works":"赶工程","water":"补浇","harvest":"抢收"}[k],h.visit_ui.bind("routine",opts,false),k==task)
	h.paragraph("只填空白班。按学生的特长和预计压力安排，保留你手动指定的工作和休息。")
	if task in ["fields","water","harvest"]:
		var groups:=U.row(h.body)
		for g in t.farm.groups():
			if groups.get_child_count()>=5 and g!=group:continue
			var opts:=args.duplicate()
			opts.group=g
			U.button(groups,F.region_name(g),h.visit_ui.bind("routine",opts,false),U.MINT if g==group else U.SOFT,88,36,14)
	var list:=s.suggest(t,day,group,task,t.farm.selected)
	for order:Dictionary in list:
		var row:=U.row(U.box(h.body,U.SOFT,12,8,11),12)
		h.portraits.add_card(row,order.who,46)
		U.size_of(U.label(row,C.name_of(order.who),16,U.INK,true),79)
		U.size_of(U.label(row,"下午" if order.half else "上午",15,U.MUTED),48)
		U.label(row,_class_name(order),16,U.IRIS,true,true)
		var v:Array=order.projection
		U.label(row,"精力 %d　心情 %d　压力 %d"%v,14,U.MUTED)
	if list.is_empty():h.paragraph("没有能填的班次。检查余下空班、田况和同学们的意愿。",U.CINNAMON)
	h.footer("回到班表",h.back,U.SOFT)
	h.footer("多田区共管　K",h.visit_ui.bind("office",{"group":group}),U.MINT)
	h.footer("使用这 %d 班安排"%list.size(),_approve.bind(list,day)).disabled=list.is_empty()

func _approve(list:Array,day:int) -> void:
	if h.handle(s.apply_suggestion(t,list),true):h.visit_ui("staff",{"day":day})

func pupils(args:Dictionary) -> void:
	yearbook.open(h,args,_invite)

func _invite(id:String) -> void:
	if h.handle(t.invite(id)):h.redraw()

func student(args:Dictionary) -> void:
	var id:String=args.id
	var data:Dictionary=s.pupils[id]
	var affinity:=t.affinity(id)
	var rank:="相识" if affinity<20 else ("信赖" if affinity<60 else ("挚友" if affinity<80 else "知己"))
	h.panel_page(C.name_of(id)+"的档案",rank+"   "+str(affinity),756,676)
	var hero:=U.row(U.box(h.body,U.MINT,14,10,14),14)
	h.portraits.add_card(hero,id,113)
	var info:=U.col(hero,6,true)
	info.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	U.label(info,_tag_status(id)+"　·　出勤 %d 班"%data.worked,17,U.IRIS,true)
	U.wrap(info,"想"+C.student_dream(id)+"。",15,U.INK)
	var now:=S.state_of(t.resident(id))
	U.label(info,"精力 %d      心情 %d      压力 %d"%[now.x,now.y,now.z],15,U.INK)
	var holder:=U.col(hero,7)
	holder.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	U.button(holder,"同行  Y",h.accompany.bind(id),U.IRIS,110,42)
	if id in s.requests:U.button(holder,"同意休班",_rest.bind(id),U.SUN)
	if data.stop or data.observe:
		h.paragraph("已实际休息 %d 班，复工观察剩余 %d 班。恢复要求精力 50、心情 45、压力不高于 55。"%[data.pause,data.observe],U.CINNAMON)
	var skills:=U.row(h.body)
	U.label(skills,"个人能力",17,U.IRIS,true,true)
	for label in ["驾驶证","领航证"]:
		var has:bool=data.cert if label=="驾驶证" else data.pilot
		U.tag(skills,label+"　"+("已取得" if has else "未取得"),U.SUN if has else U.SOFT)
	var list:=GridContainer.new()
	list.columns=2
	list.add_theme_constant_override("h_separation",8)
	list.add_theme_constant_override("v_separation",6)
	h.body.add_child(list)
	for subject:String in C.SKILLS:
		var score:=s.xp(id,subject)
		var level:=s.level(id,subject)
		var to:int=C.THRESHOLDS[level+1] if level<5 else C.THRESHOLDS[5]
		var cell:=U.box(list,U.SOFT,12,7,9)
		U.grow(cell)
		var part:=U.row(cell,9)
		U.label(part,subject+"  "+str(level)+" 级",15,U.INK,true)
		var progress:=ProgressBar.new()
		progress.min_value=C.THRESHOLDS[mini(4,level)]
		progress.max_value=to
		progress.value=score
		progress.show_percentage=false
		progress.custom_minimum_size=Vector2(91,9)
		progress.add_theme_stylebox_override("background",U.frame(U.LINE,0,0,5))
		progress.add_theme_stylebox_override("fill",U.frame(U.TIDE,0,0,5))
		progress.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		part.add_child(progress)
		U.grow(progress)
		if level<5:U.label(part,"%d / %d"%[score,to],13,U.MUTED)
		else:U.button(part,"开课",h.visit_ui.bind("lessons",{"skill":subject,"teacher":id}),U.MINT,64,30,14)
	for skill in t.lessons.projects:
		var project:Dictionary=t.lessons.projects[skill]
		if id in [project.teacher,project.pupil]:
			U.button(h.body,skill+"教学委托  ·  "+("主讲" if id==project.teacher else "学员"),h.visit_ui.bind("lessons",{"skill":skill}),U.MINT,0,40)
	var messages:=PackedStringArray()
	for peer in data.friends:
		if peer in s.roster:
			messages.append(C.name_of(peer)+" "+str(roundi(t.engine.rel_graph.get_affinity(id,peer))))
	if not messages.is_empty():h.paragraph("搭档关系　"+"　".join(messages))
	if data.district!="":h.paragraph("负责田区　"+F.region_name(data.district),U.IRIS)
	h.paragraph("兴趣岗位每完成四班额外获得 1 点经验。4 级可带教，5 级可主讲公开课。信任来自共同工作、谈心和兑现心愿。")
	if not data.hist.is_empty():
		h.section("最近的班次")
		for line:Dictionary in data.hist.slice(-3):
			_work_line(line,false)
	var next:=S.next_slot(t)
	h.footer("一起聊聊",_visit.bind(id),U.SOFT)
	h.footer("作息与预报",h.visit_ui.bind("wellbeing",{"id":id}),U.MINT)
	h.footer("个人研修",h.visit_ui.bind("bond",{"id":id,"tab":1}),U.SOFT)
	h.footer("安排下一班",h.visit_ui.bind("shift",{"id":id,"day":next.x,"half":next.y}))

func _visit(id:String) -> void:
	h.visit_ui("bond",{"id":id})

func _rest(id:String) -> void:
	if h.handle(s.accept_rest(t,id)):h.redraw()

func _work_line(log:Dictionary,include_name:=true) -> void:
	var row:=U.row(U.box(h.body,U.SOFT,11,8,10),9)
	var label:="上午" if log.half==0 else ("下午" if log.half==1 else "晚间")
	U.label(row,C.SEASONS[C.season(log.day)]+"%d "%[(int(log.day)-1)%14+1]+label,14,U.MUTED)
	if include_name:U.size_of(U.label(row,C.name_of(log.who),15,U.IRIS,true),65)
	U.wrap(row,log.msg,14,U.INK)
	U.label(row,"心情 %+d   压力 %+d"%[log.delta_mood,log.delta_stress],14,U.DANGER if log.delta_stress>9 else U.MUTED)

func logbook(args:Dictionary) -> void:
	h.panel_page("工作记录","按收工时间排列",792,635)
	var rest:bool=args.get("rest",false)
	h.tab("工作",h.visit_ui.bind("log",{},false),not rest)
	h.tab("全部班次",h.visit_ui.bind("log",{"rest":true},false),rest)
	var count:=0
	for i in range(s.work_log.size()-1,-1,-1):
		var line:Dictionary=s.work_log[i]
		if line.job=="rest" and not rest:continue
		_work_line(line)
		count+=1
		if count==50:break
	if count==0:h.paragraph("完成第一个班次后，收成和工作负荷会记在这里。")
	h.footer("返回班表",h.visit_ui.bind("staff"))

func academy(args:Dictionary) -> void:
	var selected:String=args.get("id","")
	h.panel_page("学园研修","个人资格　·　本人使用",803,663)
	h.inline_item(h.body,"农机排程课","机械 1 级后报名一次模拟练习，需 120 点。实考三题答对两题即通过，可免费补考，或安排一班老师辅导。","tractor",U.MINT,88)
	if not t.active("shed"):
		U.button(h.body,"先建农机棚，开放机械课程",h.visit_ui.bind("blueprint",{"id":"shed"}),U.SUN)
	elif not t.tractor:U.button(h.body,"先考证也可以　·　去冶炼房制造农机",h.visit_ui.bind("mines",{"tab":1}),U.SUN)
	for id:String in s.roster:
		if selected!="" and selected!=id:continue
		var p:Dictionary=s.pupils[id]
		var grade:=s.level(id,"机械")
		var row:=U.row(U.box(h.body,U.SOFT,11,10,12),10)
		h.portraits.add_card(row,id,61)
		var info:=U.col(row,5,true)
		info.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		U.label(info,C.name_of(id)+"     机械 %d 级　航务 %d 级　水利 %d 级"%[grade,s.level(id,"航务"),s.level(id,"水利")],16,U.IRIS,true)
		var step:String="上两班机械基础课，累计 2 点经验"
		if p.cert:step="驾驶证已登记"+(" · 可独立作业" if t.tractor else " · 等待造好农机")
		elif p.pending:step="三张排程表等老师批阅"
		elif p.mistake!="":step="上次错题 · "+p.mistake+"，补考免费"
		elif p.practice:step="模拟练习完成 · 可以考试"
		elif grade>=1:step="报名练习，需 120 点"
		U.label(info,step,14,U.MUTED)
		if p.pending:U.button(row,"批阅考卷",h.visit_ui.bind("exam",{"id":id}),U.IRIS)
		elif not p.cert:
			var job:="exam" if p.practice else ("practice" if grade>=1 else "lesson")
			U.button(row,S.job_name(job),_course.bind(id,job),U.IRIS,97).disabled=not t.active("shed")
			if p.practice:U.button(row,"辅导",_course.bind(id,"coach"),U.PAPER)
		elif p.cert and t.tractor:U.button(row,"机耕",_course.bind(id,"reap"),U.IRIS)
		if selected==id:
			var options:=U.row(h.body,8)
			for job in ["hydro","lesson","pilot","chart"]:
				var problem:=s.qualification(t,id,{"job":job})
				var btn:=U.button(options,S.job_name(job),_course.bind(id,job),U.SOFT)
				btn.disabled=problem!=""
				btn.tooltip_text=problem if problem!="" else LESSONS[job]
				U.grow(btn)
	h.section("航务与水利")
	h.paragraph("建码头可以学航务。航务 2 级后安排领航实习，取得本人的领航证。基础水利课每人两班，之后需实际浇水。")
	h.footer("学园实习簿",h.visit_ui.bind("practicum",{"a":selected}),U.SUN)
	h.footer("公开课   I",h.visit_ui.bind("lessons"),U.MINT)
	h.footer("水利课",h.visit_ui.bind("staff",{"job":"hydro"}),U.SOFT)
	h.footer("航务课",h.visit_ui.bind("staff",{"job":"pilot"}),U.SOFT)
	h.footer("查看班表",h.visit_ui.bind("staff"))

func _course(id:String,job:String) -> void:
	var next:=S.next_slot(t)
	var group:="n"+str(t.layout.clearings.front()) if not t.layout.clearings.is_empty() else "garden"
	h.visit_ui("shift",{"id":id,"job":job,"day":next.x,"half":next.y,"group":group})

func exam(args:Dictionary) -> void:
	var id:String=args.get("id",t.papers.keys().front() if not t.papers.is_empty() else "")
	if id not in t.papers:academy({});return
	var paper:Dictionary=t.papers[id]
	var count:int=paper.answers.size()
	h.panel_page(C.name_of(id)+"的考卷","排程考核　%d / 3"%count,716,617)
	var header:=U.row(U.box(h.body,U.MINT,12,11,11),14)
	h.portraits.add_card(header,id,84)
	var note:=U.col(header,6,true)
	note.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	U.label(note,"三道题 · 答对两题通过",17,U.IRIS,true)
	U.wrap(note,"每道题作答后会揭晓原因。考不过也能在下一空班免费补考。",14)
	if count>0:
		var last:Dictionary=S.EXAM[count-1]
		var right:bool=last.correct==paper.answers[count-1]
		var state:=h.block(h.body,U.MINT if right else U.BLUSH)
		U.wrap(state,("正确　" if right else "错题　")+last.why,15,U.IRIS if right else U.DANGER)
	if count<3:
		var question:Dictionary=S.EXAM[count]
		h.section("第 %d 题   ·   "%[count+1]+question.topic)
		h.paragraph(question.q,U.INK)
		for index in 3:
			var btn:=U.button(h.body,"  "+String.chr(65+index)+"     "+question.answers[index],_answer.bind(id,index),U.SOFT,0,45,16)
			btn.alignment=HORIZONTAL_ALIGNMENT_LEFT
	else:
		var score:=0
		for i in count:score+=int(S.EXAM[i].correct==paper.answers[i])
		h.section("本次答对 %d / 3 题"%score)
		h.footer("批阅完成，交还考卷",_grade.bind(id))
		return
	h.footer("稍后继续",h.close,U.SOFT)

func _answer(id:String,index:int) -> void:
	if h.handle(t.answer(id,index),false,false):
		h._save_now()
		h.redraw(false)

func _grade(id:String) -> void:
	if h.handle(t.grade_exam(id),true,false):h._save_now()
