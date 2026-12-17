extends RefCounted
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Desk=preload("res://scripts/settlement/ui/Desk.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const Club=preload("res://scripts/settlement/AfterClass.gd")
const TINT:=[Color("#F5DDC0"),Color("#DEECD1"),Color("#D1EBE8"),Color("#DFE2F6")]
var h:Desk
var t:Town
var social:Club
var choice:=""
var party:Array=[]
var tab:=0

func render(desk,args:Dictionary) -> void:
	h=desk
	t=h.t
	social=t.club
	choice=args.get("activity",social.favorite(t))
	if not choice in Club.NIGHTS:choice="pages"
	tab=int(args.get("tab",0))
	party=args.get("crew",social.suggestion(t,choice)).duplicate()
	var spot:=Club.room(t)
	var venue:String={"camp":"双帐营地","dorm":"合住宿舍","hall":"星穗会堂"}.get(spot,"暂未开放")
	h.panel_page("放学后的活动室",venue+"    ·    "+C.date(t.day)+"   "+C.clock(t.minute),871,691)
	for i in 3:
		h.tab(["今晚围桌","四个角落   %d / 14"%social.furniture.size(),"活动簿   %d"%social.count][i],_go.bind(i),tab==i)
	match tab:
		0:_attend()
		1:_exhibit(args)
		2:_memories()

func _go(page:int) -> void:
	h.visit_ui("club",{"tab":page,"activity":choice,"crew":party},false)

func _choose_activity(kind:String) -> void:
	choice=kind
	_go(0)

func _select(id:String) -> void:
	if id in party:party.erase(id)
	elif party.size()<4 and social.decline(t,id)=="":party.append(id)
	else:h.toast("座位已满，先空出一个位置。");return
	_go(0)

func _suggest() -> void:
	party=social.suggestion(t,choice)
	_go(0)

func _show(mode:String,corner:="",who:="") -> void:
	h.club_table(mode,choice,party,corner,who)

func _attend() -> void:
	var is_open:=social.opening(t)
	var info:Array=Club.NIGHTS[choice]
	var issue:=social.together(t,choice,party)
	var theme:Color=TINT[Club.NIGHTS.keys().find(choice)]
	var buttons:=U.row(h.body,8)
	for key:String in Club.NIGHTS:
		var label:String=Club.NIGHTS[key][0]
		if key in social.best:label+="  "+"★".repeat(social.best[key])
		U.grow(U.button(buttons,label,_choose_activity.bind(key),U.IRIS if choice==key else U.SOFT,0,42))
	var line:=h.inline_item(h.body,info[0]+"　/　35 分钟",info[2]+"\n"+("今晚还没聚过。每天可开一桌。" if is_open=="" else is_open),info[3],theme,84)
	U.button(line,"自己试试",_show.bind("practice"),U.PAPER,108,39).disabled=social.room_issue(t)!=""
	var heading:=U.row(h.body)
	U.label(heading,"邀请同学　%d / 4"%party.size(),17,U.IRIS,true,true)
	U.label(heading,"每次 2 至 4 人",14,U.MUTED)
	U.button(heading,"换成推荐名单",_suggest,U.MINT,136,35,14)
	var grid:=GridContainer.new()
	grid.columns=2
	grid.add_theme_constant_override("h_separation",9)
	grid.add_theme_constant_override("v_separation",7)
	h.body.add_child(grid)
	var order:=t.staff.roster.duplicate()
	order.sort_custom(func(a,b):return int(a not in party)<int(b not in party))
	for who:String in order:
		var reason:=social.decline(t,who)
		var selected:=who in party
		var panel:=U.box(grid,U.MINT if selected else U.SOFT,10,7,12)
		U.grow(panel)
		var card:=U.row(panel,9)
		h.portraits.add_card(card,who,54)
		var detail:=U.col(card,4,true)
		detail.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		var name_row:=U.row(detail)
		U.label(name_row,C.name_of(who),16,U.IRIS,true)
		if Club.supports(who,choice):U.tag(name_row,"喜欢这项",U.SUN,U.CINNAMON)
		var favorite:String=Club.NIGHTS[Club.preferred_activity(who)][0]
		var label:String="喜欢"+favorite+"  ·  来过 %d 次"%social.visits.get(who,0)
		U.label(detail,reason if reason!="" else label,14,U.CINNAMON if reason!="" else U.MUTED)
		var action:=U.button(card,"已选" if selected else "邀请",_select.bind(who),U.IRIS if selected else U.PAPER,75,38)
		action.disabled=reason!="" and not selected
	if issue!="" and is_open=="":h.paragraph(issue,U.DANGER)
	h.paragraph("到场心情 +3、压力 −3、信任 +1。喜欢这项活动再加 1 心情。三星再加 1 信任。搭档关系每天至多加一次。")
	h.paragraph("自己试试不计时间和奖励。正式聚会完成后结算，晚饭仍需另外准备。")
	h.footer("参观布置",_show.bind("room"),U.MINT).disabled=social.room_issue(t)!=""
	if t.achieved("kitchen"):h.footer("晚餐 %d / %d 锅"%[t.pots,t.required_meals()],h.visit_ui.bind("kitchen"),U.SOFT)
	h.footer("开始聚会   ·   35 分钟",_show.bind("visit"),U.IRIS).disabled=issue!=""

func _corner(key:String) -> void:
	h.visit_ui("club",{"tab":1,"spot":key,"activity":choice,"crew":party},false)

func _exhibit(args:Dictionary) -> void:
	var chosen:String=args.get("spot",choice)
	var row:=U.row(h.body)
	for key:String in Club.NIGHTS:U.grow(U.button(row,Club.NIGHTS[key][1],_corner.bind(key),U.IRIS if key==chosen else U.MINT))
	h.paragraph("同学参加过两次聚会，或完成她的个人邀约，就可以添置一件她喜欢的家具。每个角落可摆一件。换下来的会妥善保管，再摆回不收费。")
	var owner:String=social.displayed.get(chosen,"")
	for who:String in Club.LOANS:
		var spec:Array=Club.LOANS[who]
		if spec[0]!=chosen:continue
		var owned:=who in social.furniture
		var pending:=not owned and not social.ready(t,who)
		var line:=U.row(U.box(h.body,U.MINT if owner==who else U.SOFT,14,9,12),11)
		h.portraits.add_card(line,who,63)
		var description:=U.col(line,5,true)
		U.label(description,C.name_of(who)+"的"+spec[1],17,U.IRIS,true)
		var cost:=C.pretty(social.costs(who))
		var label:="正在使用" if owner==who else ("已收好" if owned else cost)
		if pending:label+=("　·　先邀请她来镇上" if who not in t.staff.roster else "　·　已参加 %d / 2 次"%social.visits.get(who,0))
		U.wrap(description,label,14,U.MUTED)
		U.button(line,"看实景",_show.bind("room",chosen,who),U.PAPER,101,37).disabled=social.room_issue(t)!=""
	h.paragraph("参观时可以预览。摆放后，这件家具的主人每次到场都额外恢复 1 心情、降低 1 压力。")
	h.footer("看看全景",_show.bind("room"),U.MINT).disabled=social.room_issue(t)!=""
	h.footer("选今晚的活动",_go.bind(0))

func _memories() -> void:
	h.paragraph("活动簿保留最近 28 次围桌。最高星、个人到场次数和已添置的家具会一直保留。")
	if social.best.size()==Club.NIGHTS.size():
		h.inline_item(h.body,"窗台上的四季星徽","四项活动都聚过了。大家把纪念摆件留在窗前，镇上幸福因此增加了 2。","class_keepsake",U.SUN,91)
	else:
		var todo:=[]
		for key in Club.NIGHTS:
			if not key in social.best:todo.append(Club.NIGHTS[key][0])
		h.paragraph("再一起完成"+"、".join(todo)+"，就能把四季星徽摆上窗台，幸福 +2。")
	if not social.records:
		h.inline_item(h.body,"留给今晚的第一张桌子","每天 18:00 到 21:20，选一项活动，再约上两至四位同学。","club_book",U.MINT,106)
	for row:Dictionary in social.records:
		var card:=h.block(h.body,U.SOFT)
		var head:=U.row(card,9)
		U.label(head,C.date(row.date)+"    "+C.clock(row.at),15,U.MUTED)
		U.label(head,Club.NIGHTS[row.event][0],17,U.IRIS,true,true)
		U.tag(head,"★".repeat(row.stars),U.SUN,U.CINNAMON,14)
		var body:=U.row(card,10)
		for id in row.crew:h.portraits.add_card(body,id,42)
		U.wrap(body,row.detail,14,U.MUTED)
	h.footer("选今晚的活动",_go.bind(0))
