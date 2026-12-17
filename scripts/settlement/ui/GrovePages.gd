extends RefCounted
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const F=preload("res://scripts/settlement/Fields.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const G=preload("res://scripts/settlement/Orchard.gd")
const Planning=preload("res://scripts/settlement/ui/Planning.gd")
const V=preload("res://scripts/settlement/view/OrchardView.gd")
const T=preload("res://scripts/settlement/Town.gd")
const HELP:=["两株樱桃同日开花，留意清晨的水。","暖风过后，粉色花瓣间能看到青果。","安排好秋收，多留几格粮仓。","冬天仍需浇水，下雪也不例外。"]
var h
var t:T
var g:G
var group:=""
var tab:=0
var args:Dictionary

func render(desk,opts:Dictionary) -> void:
	h=desk
	t=h.t
	g=t.orchard
	args=opts
	group=args.get("group","")
	var groups:=g.groups(t)
	if group!="" and not group in groups:group=""
	tab=clampi(int(args.get("tab",int(groups.is_empty()))),0,3)
	h.panel_page("四季果园","%s　·　%d 点"%[C.date(t.day),t.points],884,692)
	var titles:=["巡园","果苗铺","灌溉与养护","收成果册"]
	for i in titles.size():
		h.tab(titles[i],_link.bind({"tab":i}),tab==i)
	match tab:
		0:_inspect(groups)
		1:_trees()
		2:_water()
		3:_records()
	h.footer("林间果坊",h.visit_ui.bind("preserves"),U.SUN)
	h.footer("祭坛报价",h.visit_ui.bind("altar"),U.SOFT)
	h.footer("看班表",h.visit_ui.bind("staff"),U.MINT)
	if not t.achieved("well"):h.footer("引水井图纸",h.visit_ui.bind("build",{"focus":"well"}))
	elif groups.is_empty():h.footer("北原图册",h.visit_ui.bind("north"))
	else:h.footer("安排照料",h.visit_ui.bind("staff",{"job":"orchard","group":groups[0] if group=="" else group}))

func _link(change:Dictionary) -> void:
	var next:Dictionary={"tab":tab,"group":group}
	next.merge(change,true)
	h.visit_ui("grove",next,false)

func _scope(groups:Array) -> void:
	if groups.size()<2:return
	var row:=U.row(h.body,9)
	U.label(row,"查看田区",15,U.IRIS,true)
	var list:=[""]+groups
	var idx:=maxi(0,list.find(group))
	U.button(row,"‹   上一区",_link.bind({"group":list[posmod(idx-1,list.size())]}),U.SOFT,102,36)
	var l:=U.label(row,"所有果树" if group=="" else F.region_name(group),16,U.IRIS,true,true)
	l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	U.button(row,"下一区   ›",_link.bind({"group":list[(idx+1)%list.size()]}),U.SOFT,102,36)
	U.button(row,"全部",_link.bind({"group":""}),U.MINT,79,36)

func _inspect(groups:Array) -> void:
	var info:=g.stats(t,group)
	if groups.is_empty():
		h.inline_item(h.body,"从两株果苗开始","引水井落成后，去果苗铺挑一株。相距 6 米以内的同种果树在同一天开花，两株都浇透就能自然授粉。","cherry_tree_flower",U.MINT,109)
		h.paragraph("果苗可以栽在河湾或开垦后的北原。每株需要天然土层 5 × 5 格。移栽保留树龄，收纳期间暂停生长。")
		U.button(h.body,"看看果苗",_link.bind({"tab":1}),U.IRIS,0,46)
		if g.trees:U.button(h.body,"放回收纳的果树",h.visit_ui.bind("stored"),U.MINT)
		return
	_scope(groups)
	var summary:=U.row(h.body,7)
	for item in [["在园",info.count],["开花",info.blooms],["待补水",info.dry],["果实可摘",info.fruit],["空余仓位",t.sea.free_bins(t)]]:
		var panel:=U.box(summary,U.MINT if item[0]!="待补水" or not item[1] else U.BLUSH,13,9,12)
		U.grow(panel)
		var head:=U.col(panel,3)
		U.label(head,item[0],14,U.MUTED)
		U.label(head,str(item[1]),20,U.IRIS,true)
	var tasks:=[]
	for id:String in g.active(t,group):
		var p:Dictionary=g.trees[id]
		var priority:=0 if p.ripe else 1 if g.needs(p,t.day) and not p.wet else 2
		tasks.append([id,priority])
	tasks.sort_custom(func(a,b):return a[1]<b[1] if a[1]!=b[1] else a[0].naturalnocasecmp_to(b[0])<0)
	var page:=clampi(int(args.get("page",0)),0,maxi(0,ceili(tasks.size()/10.)-1))
	var top:=U.row(h.body)
	U.label(top,"先看熟果和缺水的树　·　点「近看」到树下照料",15,U.MUTED,false,true)
	if tasks.size()>10:
		U.button(top,"上一页",_link.bind({"page":page-1}),U.SOFT,81,31).disabled=page==0
		U.label(top,"%d / %d"%[page+1,ceili(tasks.size()/10.)],14,U.MUTED)
		U.button(top,"下一页",_link.bind({"page":page+1}),U.SOFT,81,31).disabled=(page+1)*10>=tasks.size()
	for slot in tasks.slice(page*10,(page+1)*10):
		var id:String=slot[0]
		var p:Dictionary=g.trees[id]
		var label:String=C.name_of(C.FRUIT[p.crop].tree)+"　·　"+F.region_name(g.region(t.layout.pieces[id]))
		var state:=g.status(p,t.day)
		if t.staff.field_locked(id):state+="　·　同学照料中"
		var row:HBoxContainer=h.inline_item(h.body,label,state,V.asset(p.crop,g.phase(p,t.day)),U.MINT if p.ripe else U.SOFT,79)
		var op:="harvest" if p.ripe else "water"
		if g.issue(t,id,op)=="":
			U.button(row,G.ACTIONS[op]+" %d 分钟"%g.minutes(t,op),_quick.bind(id,op),U.PAPER,118)
		U.button(row,"近看",h.visit_tree.bind(id),U.IRIS,71)

func _quick(id:String,task:String) -> void:
	if h.handle(g.manual(t,id,task)):
		h._save_now()
		h.redraw()

func _trees() -> void:
	h.paragraph("一次栽下，来年继续结果。需要 5 × 5 格天然土层。每个果季能反复采摘，幼树和果期需水，休眠或养树期可以省水。")
	for crop:String in C.FRUIT:
		var info:Dictionary=C.FRUIT[crop]
		var issue:=g.unlock_issue(t,crop)
		var line:=U.row(U.box(h.body,U.MINT if C.season(t.day)==info.season else U.SOFT,12,9,13),12)
		line.add_child(h._preview(info.tree,91))
		var notes:=U.col(line,5,true)
		var head:=U.row(notes,8)
		U.label(head,C.name_of(info.tree),18,U.IRIS,true)
		U.tag(head,C.SEASONS[info.season]+"季结果",U.PAPER,U.IRIS)
		U.label(head,"%d 点 / 株"%info.cost,15,U.CINNAMON,true)
		U.wrap(notes,"养根 %d 天　·　每 %d 天一批　·　每批 %d 份　·　基础价 %d 点"%[info.nursery,info.days,info["yield"],info.price],15,U.INK)
		var notes_text:String=HELP[info.season]
		if issue!="":notes_text=issue
		elif t.points<info.cost:notes_text="还差 %d 点"%(info.cost-t.points)
		else:
			var earliest:=g.next_pick(G.fresh(crop,t.day),t.day,t.minute+g.minutes(t,"water")>1080.)
			notes_text="今天栽下，按时浇水最快 "+C.date(earliest)+" 采摘。"
		U.wrap(notes,notes_text,14,U.MUTED if issue=="" else U.CINNAMON)
		U.button(line,"选址栽树" if issue=="" else "待解锁",_plant.bind(crop),U.IRIS,111,44).disabled=issue!="" or t.points<info.cost

func _plant(crop:String) -> void:
	if not h.land.zone in ["home","north"] or t.eligible_teacher()!="":h.toast("回到河湾或北原后再来栽树。");return
	var region:String=h.land.zone if group=="" else ("home" if group=="garden" else "north")
	var where:=g.suggest(t,crop,region,h.land._target,group)
	if where.is_empty():return
	h._controller=Planning.new()
	h._controller.enter(h,"add","",where)

func _water() -> void:
	h.inline_item(h.body,"从水壶到根滴管","清晨先给田畦和温室供水，余量按离成熟的天数从少到多分配。雨天会浇透露天果园。雪天的蜜橘仍要照管。","orchard_drip",U.MINT,98)
	h.paragraph("学到水利 2 级，就能给接通支渠的果树安装根滴管。每株需要 "+C.pretty(G.DRIP)+"，安装次晨投入使用。")
	var today:=t.ledger
	h.section("今天　滴灌 %d 株　·　雨水 %d 株　·　手浇 %d 株"%[today.drip,today.tree_rain,today.tree_water])
	for code:String in g.groups(t):
		var stats:=g.stats(t,code)
		var line:=U.row(U.box(h.body,U.SOFT,12,9,12),8)
		var col:=U.col(line,4,true)
		U.label(col,F.region_name(code)+"　·　%d 株"%stats.count,16,U.IRIS,true)
		var detail:="已接通" if t.farm.beds(t,code) else "未通水"
		U.wrap(col,"%s　·　滴管 %d 套　·　待浇 %d 株"%[detail,stats.drip,stats.dry],14,U.MUTED)
		U.button(line,"去巡园",_link.bind({"tab":0,"group":code}),U.MINT,90)
		U.button(line,"看水网",h.visit_ui.bind("irrigation",{"group":code}),U.IRIS,90)
	h.section("养护和收获")
	h.paragraph("同种树相距不超过 6 米，同日开花且都浇过水，可以自然授粉。单株可手工授粉。授粉和追肥各提高一级品质。长成后趁休眠或养树期整枝，以后每批多收一份。")
	h.paragraph("季末前尚未成熟，来年重新开花。已经成熟的果子能留到下季。安排同学值班可先摘果再补水，农艺达到 2 级时可在补水的同时授粉。")

func _records() -> void:
	h.paragraph("果实与其他收成共用粮仓，可按品质献祭和预留。水果不会被自动用作普通晚餐或出航口粮。")
	for crop:String in C.FRUIT:
		var log:Dictionary=g.records.get(crop,{})
		var units:=t.farm.quantity(crop)
		var title:=C.name_of(crop)+"　·　在库 %d 份"%units
		var text:String="等"+C.SEASONS[C.FRUIT[crop].season]+"季的第一篮"
		if log.get("total",0)>0:
			text=C.date(log.first)+" 初收　·　累计 %d 份　·　优良以上 %d　·　特优 %d"%[log.total,log.fine,log.perfect]
		var line:HBoxContainer=h.inline_item(h.body,title,text,"sample_"+crop,U.MINT if units else U.SOFT,82)
		U.button(line,"看报价",h.visit_ui.bind("sale",{"crop":crop}),U.IRIS,94).disabled=not t.farm.available(crop)
