extends RefCounted

const HealthPanel=preload("res://scripts/settlement/ui/HealthPanel.gd")
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const Exhibit=preload("res://scripts/settlement/ui/Exhibit.gd")
const ZonePanel=preload("res://scripts/settlement/ui/ZonePanel.gd")
const TABS:=["镇务总览","住宅与娱乐","分配住房","设施管理"]
## Nine drawings no longer fit one unscrolled column on a 1280×800 sheet.
## Grouping also keeps the selected drawing, its price and the place button
## on screen together when the window is as small as the panel allows.
const BLOCK_GROUPS:=[["住宅",["cottage","apartments"]],["休闲",["commons_park","bookshop","cafe","bakery"]],
	["照护",["infirmary","bathhouse"]],["绿化",["flower_shop"]]]
var h
var t:Town
var p:Dictionary
var begin:Callable
var zones:=ZonePanel.new()

func render(desk,args:Dictionary,place:Callable) -> void:
	h=desk
	t=h.t
	begin=place
	p=t.city.plan(t)
	var tab:=int(args.get("tab",0))
	zones.h=h
	zones.t=t
	if tab==5:
		if args.get("who","") in t.staff.roster:
			HealthPanel.detail(h,args.who)
			return
		tab=2
	if tab==4:
		if t.city.founded_day>0:
			var zone:String=args.get("zone",h.land.zone)
			zones.detail(zone if zone in ZonePanel.ZONES else B.HOME,TABS)
			return
		tab=0
	var who:String=args.get("who","")
	h.panel_page("镇务",t.star_name+"　·　%d 位居民"%p.total if tab!=1 else "%d 点　·　木料 %d　·　石料 %d"%[t.points,t.items.wood,t.items.stone],864,626)
	for i in TABS.size():h.tab(TABS[i],h.visit_ui.bind("city",{"tab":i},false),tab==i)
	match tab:
		1:_catalogue(args.get("kind","cottage"))
		2:
			if who in t.staff.roster:_assign(who)
			else:_residents()
		3:_properties()
		_:_overview()

func _catalog_link(kind:String) -> Callable:
	return h.visit_ui.bind("city",{"tab":1,"kind":kind,"zone":h.here.args.get("zone",h.land.zone)},false)

func _overview() -> void:
	var town:=t.city.founded_day>0
	var head:=U.row(U.box(h.body,U.CUSTARD,17,9,24),14)
	head.add_child(h.miniatures.card("hall" if town else "camp",99,true))
	var summary:=U.col(head,7,true)
	summary.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var line:=U.row(summary,8)
	U.label(line,"正式建镇" if town else "从营地到小镇",22,U.INK,true,true)
	if town:U.tag(line,C.date(t.city.founded_day)+" 成立",U.PAPER,U.CINNAMON,14)
	else:
		for i in t.city.NIGHTS:U.tag(line,"第 %d 晚"%(i+1),U.TIDE if i<t.city.streak else U.PAPER,U.PAPER if i<t.city.streak else U.MUTED,14)
	var status:=t.city.issue(t,p)
	if status=="":status="今晚已达标" if t.city.last.get("day",0)==t.day else "22:00 晚餐后验收"
	U.wrap(summary,status+"　·　"+("每日出勤上限 %d 人"%t.staff_limit() if town else "连续达标三晚，建设 +8，出勤名额 +2"),15,U.CINNAMON)
	zones.overview_row(h.body,town)
	var cards:=U.row(h.body,12)
	var home_kind:="apartments" if t.active("well") and p.total-p.housed>2 else "cottage"
	var leisure:="bookshop" if t.weather in ["rainy","snow"] or not p.venues.is_empty() else "commons_park"
	_stat(cards,"正式入住",p.housed,p.total,"cottage","通铺 %d 人　借宿 %d 人"%[p.camp,p.overflow.size()],"新建住宅" if p.housed<p.total else "调整分房",_catalog_link(home_kind) if p.housed<p.total else h.visit_ui.bind("city",{"tab":2},false))
	_stat(cards,"步行可达",p.covered,p.total,"commons_park","娱乐设施 %d 处　今日 %d 座"%[p.venues.size(),p.seats],"增设娱乐" if p.covered<p.total else "查看设施",_catalog_link(leisure) if p.covered<p.total else h.visit_ui.bind("city",{"tab":3},false))
	var water:=t.active("well")
	var food:=t.active("kitchen")
	var missing:="kitchen" if not food else "well"
	var link:Callable=h.visit_ui.bind("kitchen") if water and food else h.visit_ui.bind("build",{"focus":missing})
	if missing in t.projects:link=h.visit_ui.bind("projects",{"focus":missing})
	if missing in t.layout.stored:link=h.visit_ui.bind("stored")
	_stat(cards,"生活保障",int(water)+int(food),2,"well",("食堂已开" if food else "缺食堂")+"　"+("已供水" if water else "缺水井"),"准备晚餐" if water and food else "查看"+C.name_of(missing),link)
	if t.city.last:
		var last:=t.city.last
		h.paragraph("上次验收　"+C.date(last.day)+"　·　休闲 %d 人　·　"%last.guests+(last.issue if last.issue!="" else "全员保障，幸福 +2"))
	else:h.paragraph("营地可暂住 4 人。建好住宅后自动入住，20:00 结算娱乐，22:00 检查住宿和晚餐。")
	h.footer("施工队列  %d"%t.projects.size(),h.visit_ui.bind("projects"),U.SOFT)
	h.footer("挑选建筑",_catalog_link(home_kind if p.housed<p.total else leisure))

func _stat(parent,title:String,n:int,total:int,icon:String,detail:String,action:String,link:Callable) -> void:
	var box:PanelContainer=U.grow(U.box(parent,U.MINT if n==total else U.SOFT,14,12,20))
	var col:=U.col(box,9)
	var row:=U.row(col)
	var info:=U.col(row,2,true)
	U.label(info,title,16,U.MUTED,true)
	U.label(info,"%d / %d"%[n,total],24,U.TIDE if n==total else U.INK,true)
	row.add_child(h.miniatures.card(icon,75,true))
	U.wrap(col,detail,14)
	U.button(col,action,link,U.PAPER,0,37)

func effect(kind:String) -> String:
	var spec:Dictionary=C.BLOCKS[kind]
	if "beds" in spec:return "正式床位 %d　·　每晨体力 +5，压力 −2"%spec.beds
	if kind in ["flower_shop","bakery","infirmary","bathhouse"]:
		var fallback:String={"flower_shop":"绿化设施，无座位。","bakery":"室内茶点座位",
			"infirmary":"同区生效，降低缺觉致病概率并减半静养天数。",
			"bathhouse":"6座，20:00实际到访可减压并抬升当晚睡眠档。"}.get(kind,"")
		return zones.text("block."+kind+"_effect",{},fallback)
	if "seats" not in spec:return "被动环境设施"
	return "%d 座　·　步行 %d 分钟内　·　心情 +%d，压力 −%d"%[spec.seats,spec.reach,spec.mood,spec.relief]

## The first prerequisite the real build command would still refuse.
## A BLOCKS entry can carry one need (String) or several (Array).
func _waiting_need(spec:Dictionary) -> String:
	var needs:Variant=spec.get("needs","")
	if needs is String:return needs if needs!="" and not t.active(needs) else ""
	if needs is Array:
		for need:String in needs:
			if need!="" and not t.active(need):return need
	return ""

func _catalogue(kind:String) -> void:
	if not C.BLOCKS.has(kind):kind="cottage"
	var spec:Dictionary=C.BLOCKS[kind]
	var group:=0
	for i in BLOCK_GROUPS.size():
		if kind in BLOCK_GROUPS[i][1]:group=i
	var split:=U.row(h.body,18)
	var left:=U.col(split,6)
	var chooser:=GridContainer.new()
	chooser.columns=2
	chooser.add_theme_constant_override("h_separation",6)
	chooser.add_theme_constant_override("v_separation",6)
	left.add_child(chooser)
	for i in BLOCK_GROUPS.size():
		var pick:String=BLOCK_GROUPS[i][1][0]
		var tab_btn:=U.button(chooser,BLOCK_GROUPS[i][0],_catalog_link(pick),U.IRIS if i==group else U.SOFT,112,34,14)
		tab_btn.tooltip_text="切换图纸分类"
	var list:=U.col(left,6)
	for key:String in BLOCK_GROUPS[group][1]:
		var item:Dictionary=C.BLOCKS[key]
		var btn:=U.hit(list,item.name,_catalog_link(key),230,54,19)
		U.shape(btn,U.CUSTARD if key==kind else U.SOFT,18)
		var icon:TextureRect=h.miniatures.card(key,50,true)
		btn.add_child(icon)
		U.place(icon,0.,.5,12,-25,50,50)
		var title:=U.centered(btn,item.name,16,U.INK)
		title.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
		title.offset_left=80
		title.offset_bottom=-20
		var caption:="被动设施"
		if "beds" in item:caption="%d 床"%item.beds
		elif "seats" in item:caption="%d 座"%item.seats
		var note:=U.centered(btn,caption+"　·　%d 点"%item.cost,14,U.MUTED)
		note.horizontal_alignment=HORIZONTAL_ALIGNMENT_LEFT
		note.offset_left=80
		note.offset_top=25
	var card:=U.col(U.grow(U.box(split,U.SOFT,19,9,22)),5)
	var header:=U.row(card)
	U.label(header,spec.name,20,U.INK,true,true)
	var dims:=B.profile(kind)
	U.tag(header,"%d × %d 格　承载 %d 级"%[dims.w,dims.h,dims.grade],U.PAPER,U.MUTED)
	var stage:=Exhibit.new()
	stage.mount(card,295,174)
	stage.present(kind)
	U.wrap(card,effect(kind),16,U.INK)
	var hint:String={"commons_park":"雨雪天只开放 2 座。","bookshop":"室内阅读，雨雪天照常开放。","cafe":"需要食堂持续营业。","apartments":"集中安置，适合靠近娱乐设施的硬地。","cottage":"可重复建造，适合小块空地。",
		"infirmary":"被动照护设施，无座位，同区建多座不重复叠加。","bathhouse":"室内带暖灯，须同区步行可达且实际到访才生效。"}.get(kind,"")
	hint=zones.text("block."+kind+"_hint",{},hint)
	U.wrap(card,hint,14)
	U.line(card)
	U.label(card,C.pretty(C.cost(spec))+"　·　%d 人班"%spec.work,16,U.INK,true)
	var issue:=t.requirement(kind)
	var expense:=t.missing(C.cost(spec))
	U.wrap(card,issue if issue!="" else expense if expense!="" else "材料齐备，确认选址后安排施工。",14,U.TIDE if issue+expense=="" else U.CINNAMON)
	var waiting:=_waiting_need(spec)
	if issue!="" and waiting!="":
		h.footer("查看"+C.name_of(waiting),h.visit_ui.bind("build",{"focus":waiting}),U.SOFT)
	elif issue!="":
		h.footer("镇务总览",h.visit_ui.bind("city",{},false),U.SOFT)
	else:h.footer("施工队列  %d"%t.projects.size(),h.visit_ui.bind("projects"),U.SOFT)
	h.footer("选址建造",_start.bind(kind)).disabled=issue!=""

func _start(kind:String) -> void:
	var zone:String=h.here.args.get("zone",h.land.zone)
	begin.call("build","",t.city.candidate(t,kind,B.NORTH if zone==B.NORTH else B.HOME))

func _outing(who:String) -> String:
	if t.city.evening_day==t.day:
		var visit:Dictionary=t.city.visits.get(who,{})
		if visit:return "已到访"+C.name_of(visit.kind) if visit.attend else "今晚休息"
		return "今晚未分到座位"
	if not t.city.can_visit(t,who):return "暂不参加活动"
	if who not in p.destinations:
		if who not in p.address:return "需要先安置"
		if not p.options.get(p.address[who],[]):return "附近没有开放的设施"
		return "座位已满"
	return C.name_of(p.venues[p.destinations[who]].kind)+"　步行 %d 分钟"%p.minutes[who]

func _residents() -> void:
	h.paragraph("正式床位 %d　·　通铺 %d 人　·　借宿 %d 人。"%[p.beds,p.camp,p.overflow.size()])
	for who:String in t.staff.roster:
		var id:String=p.address.get(who,"")
		var row:=U.row(U.box(h.body,U.BLUSH if id=="" else U.SOFT,12,6,18),12)
		h.portraits.add_card(row,who,60)
		var details:=U.col(row,3,true)
		var title:=U.row(details)
		U.label(title,C.name_of(who),17,U.INK,true)
		var status:=HealthPanel.status(t,who)
		if status!="":
			var health:=U.button(title,status,h.visit_ui.bind("city",{"tab":5,"who":who}),U.BLUSH if t.city.health.is_sick(who) else U.PAPER,92,32,14)
			health.tooltip_text=HealthPanel.Text.get_text("health.btn_detail")
		if who in t.city.preferred:U.tag(title,"指定" if id==t.city.preferred[who] else "等待放回",U.PAPER,U.TIDE)
		U.wrap(details,t.city.label(t,id)+"　｜　"+_outing(who),14)
		if t.city.nearby(t,who):U.button(row,"看路线",_walk.bind(who),U.PAPER,82)
		if id!="":U.button(row,"定位",h.travel.bind(t.layout.pieces[id].zone,id),U.PAPER,70)
		U.button(row,"分房",h.visit_ui.bind("city",{"tab":2,"who":who}),U.MINT,78)
	h.footer("新建住宅",_catalog_link("cottage"))

func _walk(who:String) -> void:
	var id:String=p.address[who]
	var zone:String=t.layout.pieces[id].zone
	if h.land.zone!=zone:
		await h.travel(zone,id)
		if h.land.zone!=zone:return
		h.visit_ui("city",{"tab":2},false)
	h.visit_ui("map",{"walk":who})

func _assign(who:String) -> void:
	var current:String=p.address.get(who,"")
	h.section(C.name_of(who)+"　·　"+t.city.label(t,current))
	h.paragraph("可指定空床，或与另一位同学交换住处。收纳住宅后暂时自动安置，放回后恢复指定。")
	for id:String in p.homes:
		if id=="hall":continue
		var home:Dictionary=p.homes[id]
		var row:HBoxContainer=h.inline_item(h.body,t.city.label(t,id),"已住 %d / %d"%[home.people.size(),home.capacity],home.kind,U.MINT if current==id else U.SOFT,66)
		if current==id:U.button(row,"固定床位",_assign_to.bind(who,id),U.PAPER,104).disabled=t.city.preferred.get(who,"")==id
		elif home.people.size()<home.capacity:U.button(row,"搬入",_assign_to.bind(who,id),U.IRIS,96)
		else:
			var swaps:=GridContainer.new()
			swaps.columns=3
			h.body.add_child(swaps)
			for other:String in home.people:U.button(swaps,"与"+C.name_of(other)+"换房",_assign_to.bind(who,id,other),U.SOFT,0,34,14)
	if p.beds==0:h.inline_item(h.body,"暂无正式住房","建成住宅或学生宿舍后即可分房。","cottage",U.MINT,82)
	h.footer("自动分配",_assign_to.bind(who,""),U.SOFT).disabled=who not in t.city.preferred
	h.footer("新建住宅",_catalog_link("cottage"))

func _assign_to(who:String,id:String,swap:="") -> void:
	if h.handle(t.city.assign(t,who,id,swap)):h.back()

func _properties() -> void:
	h.paragraph("同一区域内，从家门步行到设施。每格普通路 2 分钟，石板路 1 分钟。名额有限，每日轮换。")
	for id:String in p.homes.keys()+p.venues.keys():
		var item:Dictionary=p.homes.get(id,p.venues.get(id))
		var names:=PackedStringArray()
		for who:String in item.people:names.append(C.name_of(who))
		var status:=("入住" if id in p.homes else "可接待")+" %d / %d　"%[names.size(),item.capacity]+"、".join(names)
		if item.capacity==0:status="食堂停用，暂停营业"
		if item.kind=="commons_park" and item.capacity==2:status+="　·　雨雪减半"
		var row:HBoxContainer=h.inline_item(h.body,t.city.label(t,id),status,item.kind,U.SOFT if id in p.homes else U.MINT,66)
		U.button(row,"定位",h.travel.bind(t.layout.pieces[id].zone,id),U.PAPER,70)
		U.button(row,"管理",h.visit_ui.bind("property",{"id":id}),U.PAPER,70)
	# Passive sites have no place in the bed or seat allocation.
	for id:String in t.layout.pieces:
		var site:Dictionary=t.layout.pieces[id]
		if site.kind not in C.BLOCKS or id in t.projects or id in p.homes or id in p.venues:continue
		var row:HBoxContainer=h.inline_item(h.body,t.city.label(t,id),effect(site.kind),site.kind,U.SOFT,66)
		U.button(row,"定位",h.travel.bind(site.zone,id),U.PAPER,70)
		U.button(row,"管理",h.visit_ui.bind("property",{"id":id}),U.PAPER,70)
	h.footer("收纳  %d"%t.layout.stored.size(),h.visit_ui.bind("stored"),U.SOFT)
	h.footer("施工队列  %d"%t.projects.size(),h.visit_ui.bind("projects"),U.SOFT)
	h.footer("挑选建筑",_catalog_link("cottage"))
