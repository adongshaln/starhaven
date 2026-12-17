extends RefCounted
const C=preload("res://scripts/settlement/Charter.gd")
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const Council=preload("res://scripts/settlement/Council.gd")
const Sea=preload("res://scripts/settlement/Isles.gd")
const T=preload("res://scripts/settlement/Town.gd")
const Outlook=preload("res://scripts/settlement/Outlook.gd")
const Marine=preload("res://scripts/settlement/view/Marine.gd")
var h
var t:T
var sea:Sea
var council:Council

func render(desk,args:Dictionary) -> void:
	h=desk
	t=h.t
	sea=t.sea
	council=t.tasks.council
	var tab:=int(args.get("tab",0))
	h.panel_page("联岛议事","%d 份地契　·　%d 条航线"%[sea.camps.size(),sea.service.lines.size()],866,678)
	var titles:=["共同目标","申请地契","驻点与轮航","发船预报","调度记录"]
	for i in titles.size():h.tab(titles[i],h.visit_ui.bind("council",{"tab":i},false),i==tab)
	match tab:
		0:_goals()
		1:_proposals()
		2:_routes()
		3:_forecast()
		4:_records()
	if t.active("hall"):h.footer("海图室",h.chart_room,U.SUN)
	h.footer("码头",h.visit_ui.bind("sea"),U.SOFT)
	h.footer("公共委托",h.visit_ui.bind("tasks",{"tab":2}),U.MINT)
	h.footer("航线设置",h.visit_ui.bind("shipping"))

func _goals() -> void:
	var unlocked:=t.tasks.milestones.has("7")
	if not unlocked:
		h.inline_item(h.body,"从第一座分岛仓开始","完成会堂，交付「第二个家」的材料后建仓。至少两批货物从同一座分岛仓回到河湾，就能为其他常驻岛申请地契。","outpost",U.MINT,87)
	else:
		h.inline_item(h.body,"同一张海图","每座常驻岛都可申请独立地契。在「驻点与轮航」安排补给，实际运回货物后记入海图。","boat",U.MINT,78)
	var totals:=council.totals(t)
	for i in Council.STOPS.size():
		var goal:Array=Council.STOPS[i]
		var reached:bool=goal[2] in council.stamps
		var line:HBoxContainer=h.inline_item(h.body,goal[0],goal[1]+"\n"+Council.REWARDS[goal[2]],["outpost","cargo","navigation_light","seaglass"][i],U.MINT if reached else U.SOFT,79)
		if reached:U.tag(line,C.date(council.stamps[goal[2]])+" 达成",U.PAPER,U.IRIS,13)
		else:U.button(line,"%d / %d    ›"%[totals[goal[2]],goal[3]],h.visit_ui.bind("council",{"tab":2 if i==1 else 1},false),U.PAPER,97)
	if "shapes" in council.stamps:
		var reward:HBoxContainer=h.inline_item(h.body,"群岛灯塔","已点亮　·　每班自动补给节省一份原粮。" if t.amenity("island_light") else "可以在河湾或北原选址，效果全镇共享。","island_light",U.MINT,81)
		U.button(reward,"看图纸",h.visit_ui.bind("decor",{"focus":"island_light"}),U.IRIS,94)
	h.section("各地的第一批货")
	var grid:=GridContainer.new()
	grid.columns=3
	grid.add_theme_constant_override("h_separation",6)
	grid.add_theme_constant_override("v_separation",6)
	h.body.add_child(grid)
	for i in Sea.TYPES.size():
		var sites:=[]
		for row:Dictionary in sea.islands.values():
			if row.shape==i and row.cargo>0 and row.outpost:sites.append(row.name)
		var plaque:=U.box(grid,U.SOFT if not sites else U.MINT,13,8,10)
		U.grow(plaque)
		var info:=U.col(plaque,4)
		U.label(info,Sea.TYPES[i][0],16,U.IRIS,true)
		U.label(info,"待运回" if not sites else "、".join(sites),14,U.MUTED).clip_text=true

func _proposal_row(island:Dictionary) -> void:
	var id:String=island.id
	var busy:=not sea.trip.is_empty()
	var name:String=island.name+"　·　"+Sea.GROUPS[island.distance]+" "+Sea.TYPES[island.shape][0]
	var issue:=Council.issue(t,id)
	var want:=Council.supplies(island.distance)
	var description:String=Sea.Colony.TRAITS[island.shape]
	var label:="送往当地　"+C.pretty(want)
	var code:=Council.CODE+id
	if code in t.tasks.accepted:label+="　·　已接"
	elif issue!="":label=issue
	var record:HBoxContainer=h.inline_item(h.body,name,description+"\n"+label,Marine.REPAIRS[island.repair],U.MINT if island.repaired else U.SOFT,76)
	if code in t.tasks.accepted:
		U.button(record,"查看委托",h.visit_ui.bind("request",{"code":code}),U.IRIS,105)
	elif island.deed:
		U.button(record,"驻点",h.visit_ui.bind("shipping",{"id":id}),U.PAPER,107)
	elif island.repaired:
		var btn:=U.button(record,"申请地契",_accept.bind(id),U.IRIS,110)
		btn.disabled=issue!=""
		btn.tooltip_text=issue
	else:
		U.button(record,"预约上岛",h.visit_ui.bind("booking",{"id":id}),U.PAPER,110).disabled=busy

func _proposals() -> void:
	if "7" not in t.tasks.milestones:
		h.inline_item(h.body,"第二座岛","完成第一座分岛仓的两次运货，再到会堂商议下一份地契。","outpost",U.SOFT,83)
		return
	h.paragraph("每份地契占用一格公共委托，无期限。通过预约把货送到对应岛屿，上岸亲自交接。已建仓的地方可以分别设定补给线。")
	var offers:=[]
	var blocked:=[]
	for id:String in sea.options():
		var island:Dictionary=sea.islands[id]
		if not island.deed and island.repaired:offers.append(island)
		elif not island.deed:blocked.append(island)
	if not offers.is_empty():
		h.section("可以签约的岛")
		for island in offers:_proposal_row(island)
	if not blocked.is_empty():
		h.section("先恢复岛上设施")
		for island in blocked:_proposal_row(island)
	if blocked.is_empty() and offers.is_empty():
		h.inline_item(h.body,"这片海域都登记过了","还可以升级船型，看看更远的岛屿。" if sea.outfitting<2 else "所有常驻岛都已经取得了地契。","wharf_deck",U.MINT,79)

func _accept(id:String) -> void:
	if h.handle(Council.propose(t,id)):
		h._save_now()
		h.visit_ui("request",{"code":Council.CODE+id})

func _routes() -> void:
	if sea.camps.is_empty():
		h.inline_item(h.body,"等候第一艘补给船","先去公共委托里签下「第二个家」。","cargo",U.MINT,83)
		return
	h.paragraph("每天 6 时按到期顺序检查，共用一艘船。玩家预约优先。遇到库存不足、长风或领航员休息，会检查下一座岛。")
	var waiting:=[]
	for line:Dictionary in sea.service.pending():waiting.append(line.isle)
	for id:String in sea.camps:
		if not id in waiting:waiting.append(id)
	var rank:=0
	for id:String in waiting:
		var camp:=sea.district(id)
		var island:=sea.location(id)
		var stats:=camp.status()
		var route:Dictionary=sea.service.lines.get(id,{})
		var card:VBoxContainer=h.block(h.body,U.MINT if route else U.SOFT)
		var header:=U.row(card,8)
		header.add_child(h._preview("outpost" if camp.port() else "packing_tent",59))
		var details:=U.col(header,4,true)
		U.label(details,island.name+"　·　"+Sea.TYPES[island.shape][0],17,U.IRIS,true)
		var status:="成熟 %d 畦　缺水 %d 畦　粮仓 %d / %d　可运 %d 件"%[stats.ready,stats.dry,stats.stock,stats.storage,mini(sea.total(sea.shippable(t,id)),sea.freight_limit(t,id))]
		U.wrap(details,status,14,U.MUTED)
		U.button(header,"预约上岛",h.visit_ui.bind("booking",{"id":id}),U.PAPER,101).disabled=not sea.trip.is_empty()
		U.button(header,"补给设置" if island.outpost else "去建仓",h.visit_ui.bind("shipping",{"id":id}),U.IRIS,101)
		if route:
			rank+=1
			var target:="明晨优先" if route.next<=t.day else C.date(route.next)
			U.wrap(card,"%02d　%s　·　%s 复查　·　每 %d 天　·　满 %d 件起运　·　%s优先"%[rank,C.name_of(route.who),target,route.get("period",2),route.get("minimum",1),"粮食" if route.get("priority","crops")=="crops" else "建材"],15,U.IRIS)
			if route.has("reserve"):U.wrap(card,"候补领航员　"+C.name_of(route.reserve),14,U.IRIS)
			if route.has("status"):U.wrap(card,C.date(route.checked)+"　"+route.status,14,U.IRIS if route.ready else U.CINNAMON)

func _records() -> void:
	if sea.service.records.is_empty():h.inline_item(h.body,"调度记录","定期航线会在清晨留下发船或延迟原因。","navigation_light",U.MINT,79)
	for entry:Dictionary in sea.service.records:
		var line:=U.row(U.box(h.body,U.MINT if entry.ok else U.SOFT,13,11,11),8)
		U.size_of(U.label(line,C.date(entry.day),14,U.MUTED),125)
		U.size_of(U.label(line,sea.location(entry.id).get("name","")+"  ·  "+C.name_of(entry.who),15,U.IRIS,true),161)
		U.wrap(line,entry.msg,14,U.INK if entry.ok else U.CINNAMON)

func _forecast() -> void:
	if sea.service.lines.is_empty() and sea.trip.is_empty():
		h.inline_item(h.body,"还没有轮航计划","在设有分岛仓的岛安排补给后，这里会预估船期、领航员与货单。","boat",U.MINT,82)
		return
	var horizon:=Outlook.visible_through(t)-t.day
	h.paragraph("试排未来 %d 天。沿用当前预约、班表、库存和晚餐安排，假定期间不再手动操作。"%horizon)
	if horizon<3:h.paragraph("建好测候台后可预估三天。")
	for row:Dictionary in Outlook.dispatches(t):
		var entry:VBoxContainer=h.block(h.body,U.MINT if row.away and not row.canceled else U.SOFT,14,12)
		var title:=U.row(entry,7)
		U.label(title,C.date(row.day)+"　/　"+C.WEATHER[row.weather],17,U.IRIS,true,true)
		U.tag(title,"傍晚粮仓　%d / %d"%[row.bins,row.capacity],U.PAPER,U.IRIS,14)
		if row.planned:
			var name:String=sea.location(row.id).get("name","预约航次")
			var trip:="预约已占船" if row.manual else "自动补给"
			if row.canceled:trip="出航前取消"
			elif not row.away:trip=C.date(row.start)+" 预约留船"
			elif row.reserve:trip="候补接班"
			var bar:=U.row(entry,9)
			h.portraits.add_card(bar,row.who,48)
			var detail:=U.col(bar,4,true)
			U.label(detail,name+"　·　"+C.name_of(row.who)+"　·　"+trip,16,U.IRIS,true)
			if row.manual:
				U.wrap(detail,"航程内按预约留船，途中手动采集和交割的物资另计。",14,U.MUTED)
			elif not row.canceled:
				U.wrap(detail,"启航　"+C.pretty(row.food)+"　　 运回　"+(C.pretty(row.cargo) if row.cargo else "空船"),14,U.INK)
			if row.id in sea.service.lines:U.button(bar,"调整",h.visit_ui.bind("shipping",{"id":row.id}),U.IRIS,79)
		else:U.label(entry,"暂不出航" if row.checks else "当天没有到期的轮航",15,U.MUTED)
		var waiting:=[]
		for item:Dictionary in row.checks:
			if item.ok:continue
			if item.msg.begins_with("船已有预约"):waiting.append(sea.location(item.id).name)
			else:
				var blocked:=U.row(entry,6)
				U.grow(U.wrap(blocked,sea.location(item.id).name+"　"+item.msg,14,U.CINNAMON))
				U.button(blocked,"调整",h.visit_ui.bind("shipping",{"id":item.id}),U.PAPER,74,32,14)
		if waiting:U.wrap(entry,"船忙，次晨复查　"+"、".join(waiting),14,U.MUTED)
		if row.canceled:
			for msg:String in row.problems:
				if msg.contains("退还补给"):U.wrap(entry,msg,14,U.CINNAMON)
