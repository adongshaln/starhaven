extends RefCounted
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Press=preload("res://scripts/settlement/FruitHouse.gd")
const T=preload("res://scripts/settlement/Town.gd")
const Cooker=preload("res://scripts/settlement/ui/Cooktop.gd")
var h
var t:T
var shop:Press
var id:=""
var tab:=0
var high:=false
var keep:=3

func render(host,args:Dictionary) -> void:
	h=host
	t=h.t
	shop=t.preserves
	id=args.get("id",shop.tolerance.get("id",Press.BATCHES.keys()[C.season(t.day)]))
	if id not in Press.BATCHES:id=Press.BATCHES.keys()[0]
	tab=clampi(int(args.get("tab",0)),0,3)
	high=args.get("high",false)
	keep=args.get("keep",shop.tolerance.get("keep",3))
	h.panel_page("林间果坊","%s　·　已完成 %d 批"%[C.clock(t.minute),shop.completed],890,685)
	var titles:=["选料加工","在做 %d / %d"%[shop.line.size(),Press.LIMIT],"每日补做","成品和食谱"]
	for i in titles.size():h.tab(titles[i],_link.bind({"tab":i}),tab==i)
	if not t.active("fruit_house"):
		var why:=t.requirement("fruit_house")
		h.inline_item(h.body,"给果园添一间作坊","每三份同种水果和一份木料能制成两至三份果品。放在木架上可以跨年留存，随时能拿去做饭。","fruit_house",U.MINT,131)
		h.paragraph("先采下一批果实，就能给果坊选址。果坊需要 9 × 8 格、承载 2 级的平整地面。")
		h.paragraph(why if why!="" else "准备材料　"+C.pretty(C.cost(C.PROJECTS.fruit_house)),U.IRIS)
		h.footer("四季果园",h.visit_ui.bind("grove"),U.MINT)
		h.footer("看图纸",h.visit_ui.bind("build",{"focus":"fruit_house"}))
		return
	match tab:
		0:_prepare()
		1:_queue()
		2:_daily()
		3:_shelf()
	h.footer("看果坊",_show_house,U.SOFT)
	h.footer("巡园簿",h.visit_ui.bind("grove"),U.MINT)
	h.footer("河湾集市",h.visit_ui.bind("market"),U.SOFT)
	if shop.line:
		var label:="到 "+C.clock(t.next_bell())
		h.footer(label,h.advance_to.bind(t.next_bell()))
	else:h.footer("食堂",h.visit_ui.bind("kitchen"))

func _link(change:Dictionary) -> void:
	var next:={"id":id,"high":high,"keep":keep,"tab":tab}
	next.merge(change,true)
	h.visit_ui("preserves",next,false)

func _show_house() -> void:
	await h.travel(h.land.content_zone("fruit_house"),"fruit_house")
	var at:Vector3=h.land.pos("fruit_house")+Vector3.UP*1.379
	var yaw:float=-int(t.layout.pieces.fruit_house.turn)*PI*.5+.574
	h.land._set_shot(at,7.386,.441,yaw)

func _choose() -> void:
	var row:=U.row(h.body,6)
	for code in Press.BATCHES:
		var group:=U.col(U.box(row,U.MINT if code==id else U.SOFT,9,8,15),5)
		U.grow(group.get_parent())
		var lead:=U.row(group,5)
		lead.add_child(h._preview("sample_"+code,64))
		var info:=U.col(lead,3,true)
		U.label(info,C.name_of(code),16,U.IRIS,true)
		U.label(info,"存货 %d"%t.items[code],14,U.MUTED)
		var crop:String=Press.BATCHES[code].crop
		U.button(group,C.name_of(crop)+" 可用 %d"%t.available(crop),_link.bind({"id":code}),U.IRIS if id==code else U.PAPER,0,34,14)

func _prepare() -> void:
	_choose()
	var info:Dictionary=Press.BATCHES[id]
	var plan:=shop.plan(t,id,high)
	var lead:=U.row(U.box(h.body,U.SOFT,12,11,15),17)
	lead.add_child(h._preview("sample_"+info.crop,92))
	var note:=U.col(lead,6,true)
	U.label(note,info.task+"　·　"+shop.duration(info.minutes),18,U.IRIS,true)
	U.wrap(note,"本批用料　"+C.pretty(info.need),15,U.INK)
	var steps:=[]
	for q in 3:steps.append(C.GRADES[q]+" %d"%t.farm.grade_count(info.crop,q))
	U.wrap(note,"仓内　"+"　".join(steps)+"　·　预留 %d"%t.farm.reserves[info.crop],14,U.MUTED)
	var switch:=U.col(lead,6)
	U.button(switch,"普通优先",_link.bind({"high":false}),U.IRIS if not high else U.PAPER,97,35,14)
	U.button(switch,"特优优先",_link.bind({"high":true}),U.IRIS if high else U.PAPER,97,35,14)
	var forecast:=U.row(U.box(h.body,U.MINT if plan.ok else U.SOFT,13,12,15),9)
	var desc:=U.col(forecast,5,true)
	if plan.ok:
		U.label(desc,C.name_of(id)+" ×%d　·　"%plan.n+Press.time_label(plan.till)+" 出炉",17,U.IRIS,true)
		U.wrap(desc,"本批　普通 %d　优良 %d　特优 %d"%plan.parts,14,U.IRIS)
		U.wrap(desc,"品质分 %d / 6　·　"%plan.quality+plan.message,14,U.IRIS)
	else:
		U.label(desc,"暂不能投料",17,U.IRIS,true)
		U.wrap(desc,plan.message,15,U.CINNAMON)
	U.button(forecast,"立即投料" if not shop.line else "排入队列",_order,U.IRIS,122,42).disabled=not plan.ok
	h.paragraph("普通、优良、特优原料分别计 0、1、2 分。三份合计 4 分及以上能装三份，其余装两份。已预留的水果不投料。")
	h.paragraph("加工时小镇照常运转，过夜也能完成。按 X 快进会停在出炉或下一个重要时刻。",U.IRIS)

func _order() -> void:
	if h.handle(shop.enqueue(t,id,high)):
		h._save_now()
		_link({"tab":1})

func _queue() -> void:
	if shop.line.is_empty():h.inline_item(h.body,"铜锅空着","去选三份同种水果，做一批能留到下个季节的果品。","fruit_house",U.SOFT,84)
	var elapsed:=t.total_time()
	for i in shop.line.size():
		var entry:Dictionary=shop.line[i]
		var info:Dictionary=Press.BATCHES[entry.id]
		elapsed+=entry.left
		var header:=U.row(U.box(h.body,U.MINT if i==0 else U.SOFT,12,10,13),11)
		header.add_child(h._preview("sample_"+entry.id,71))
		var facts:=U.col(header,5,true)
		var label:String=info.task if i==0 else "等待"
		if entry.auto:label+=" · 补做"
		U.label(facts,"%02d　%s ×%d　·　%s"%[entry.serial,C.name_of(entry.id),entry.n,label],17,U.IRIS,true)
		U.wrap(facts,"预计 "+Press.time_label(elapsed)+"　·　"+C.pretty(info.need),14,U.INK)
		if i==0:
			var percent:=clampi(floori(100.*(1.-entry.left/float(info.minutes))),0,99)
			U.tag(header,"已完成 %d%%"%percent,U.PAPER,U.IRIS)
		else:
			if i>1:U.button(header,"提到下一批",_promote.bind(entry.serial),U.PAPER,105,36,14)
			U.button(header,"退料",_cancel.bind(entry.serial),U.BLUSH,68,36,14)
	h.paragraph("等待时可原样退料。第一批已经进锅，全部完成后可以搬迁。")
	U.button(h.body,"继续选料",_link.bind({"tab":0}),U.IRIS,0,39).disabled=shop.line.size()>=Press.LIMIT
	if shop.reports:
		h.section("出炉记录")
		for item:Dictionary in shop.reports:
			var bar:=U.row(h.body)
			U.label(bar,Press.time_label(item.at),14,U.MUTED,false,true)
			U.label(bar,C.name_of(item.id)+" ×%d"%item.n,15,U.INK,true)
			U.tag(bar,"每日补做" if item.auto else "手动选料",U.SOFT,U.IRIS)

func _promote(n:int) -> void:
	if h.handle(shop.reorder(t,n)):h._save_now();h.redraw()

func _cancel(n:int) -> void:
	if h.handle(shop.cancel(t,n)):h._save_now();h.redraw()

func _daily() -> void:
	if shop.completed<3:
		h.inline_item(h.body,"每日补做　%d / 3"%shop.completed,"完成三批果品后，解锁清晨检查和自动补做。每个早晨只排一批。","fruit_house",U.SOFT,95)
		return
	_choose()
	var current:=shop.tolerance
	if current:
		var note:="每天 6 时复查，留 %d 份未预留鲜果。"%current.keep
		if current.get("note","")!="":note+="\n"+C.date(current.day)+"　"+current.note
		var status:HBoxContainer=h.inline_item(h.body,"补做中　·　"+C.name_of(current.id),note,"sample_"+current.id,U.MINT,82)
		U.button(status,"停止补做",_stop,U.BLUSH,112)
	h.section("每次清晨额外留下多少鲜果")
	var buttons:=U.row(h.body)
	for n in [0,3,6,9]:U.grow(U.button(buttons,"%d 份"%n,_link.bind({"keep":n}),U.IRIS if n==keep else U.SOFT))
	var crop:String=Press.BATCHES[id].crop
	h.paragraph("当可用"+C.name_of(crop)+"有 %d 份、木料足够且锅有空位时，取 3 份普通优先的鲜果。祭坛预留的果实另算。若清晨不够，等次日复查。"%(3+keep))
	U.button(h.body,"明晨起补做"+C.name_of(id),_apply,U.IRIS,0,42)

func _apply() -> void:
	if h.handle(shop.configure(t,id,keep)):h._save_now();h.redraw()

func _stop() -> void:
	if h.handle(shop.stop(t)):h._save_now();h.redraw()

func _shelf() -> void:
	h.paragraph("果坊成品可以留到来年。做成整锅料理后，按食物柜的保鲜期限计算。")
	for code:String in Press.BATCHES:
		var recipe:String=Press.BATCHES[code].dish
		var meal:Dictionary=t.dining.MENU[recipe]
		var label:="在库 %d 份　·　累计 %d 份"%[t.items[code],shop.book.get(code,0)]
		var stock:=U.row(U.box(h.body,U.MINT if t.items[code] else U.SOFT,12,9,13),12)
		stock.add_child(h._preview("sample_"+code,61))
		var left:=U.col(stock,5,true)
		U.label(left,C.name_of(code),17,U.IRIS,true)
		U.wrap(left,label,14,U.MUTED)
		stock.add_child(h._preview(meal.art,68))
		var detail:=U.col(stock,4,true)
		U.label(detail,meal.name,17,U.IRIS,true)
		U.wrap(detail,t.dining.effect(meal.bonus),14,U.MUTED)
		U.button(stock,"去小灶",_cook.bind(recipe),U.IRIS,85).disabled=not t.active("kitchen")
	if not t.active("kitchen"):h.paragraph("放回食堂后可以进小灶。",U.CINNAMON)

func _cook(recipe:String) -> void:
	h._controller=Cooker.new()
	h._controller.enter(h,recipe)
