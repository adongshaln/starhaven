extends RefCounted

const Colony=preload("res://scripts/settlement/Colony.gd")
const Outlook=preload("res://scripts/settlement/Outlook.gd")
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const S=preload("res://scripts/settlement/School.gd")
const Sea=preload("res://scripts/settlement/Isles.gd")
const Desk=preload("res://scripts/settlement/ui/Desk.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const KEYS:=["trails","hull","sea","voyage","booking","shipping","away_log","isle_work","isles"]
var h:Desk
var t:Town
var sea:Sea
var chart_labels:Dictionary={}
var overlay:Control
var panel:Control
var project:=""
var area:=""
var msg:Label
var trip_button:Button
var operation:Button
var take_button:Button
var departure_date:=0
var _last:=""

func render(desk,key:String,args:Dictionary) -> void:
	h=desk
	t=h.t
	sea=t.sea
	match key:
		"trails":trails(args)
		"hull":shipyard()
		"sea":harbor(args)
		"isles":locations(args)
		"voyage","booking":booking(args)
		"shipping":shipping(args)
		"away_log":away_log()
		"isle_work":isle_work()

func _crew(list:Array) -> String:
	return "、".join(list.map(func(who):return C.name_of(who)))

func _detail(island:Dictionary) -> String:
	if island.get("seasonal",false):
		return "季节浅滩　·　"+C.date(island.until)+" 退潮结束。\n特产 "+C.name_of(island.stock)+" ×%d 和海玻璃，不开放永久工程。"%island["yield"]
	var d:=int(island.distance)
	var shape:Array=Sea.TYPES[island.shape]
	var reward:Array=Sea.REPAIRS[island.repair]
	var status:="已修复" if island.repaired else "待修复"
	var info:="%s · %s%s。%s\n本地可取　%s ×%d"%[shape[1],reward[0],status,reward[2],C.name_of(island.stock),island["yield"]]
	if island.deed:info+="　·　海边农场　"+str(sea.district(island.id).farm.plots.size())+" 畦"
	return info

func _asset(island:Dictionary) -> String:
	return preload("res://scripts/settlement/view/Marine.gd").REPAIRS[island.repair]

func harbor(args:Dictionary) -> void:
	if t.sea.away():away_log();return
	if "project" in args:project=args.project
	elif project not in t.tasks.accepted:project=""
	h.panel_page("河湾码头","往返 %d 次   ·   %s航行"%[sea.trips,Sea.GROUPS[sea.outfitting]],827,661)
	h.tab("航次",h.visit_ui.bind("sea",{},false),true)
	h.tab("航海记录",h.visit_ui.bind("isles",{},false))
	h.tab("岛间补给",h.visit_ui.bind("shipping",{},false))
	h.tab("联岛议事",h.visit_ui.bind("council",{},false))
	var active:=t.active("pier")
	if not active:
		h.inline_item(h.body,"先从本岛启程","修好引水井，在北原开垦第一块田。之后到建设簿的交通与生活页，修复河上的旧码头。","pier",U.MINT,101)
		h.paragraph("可以提前查看海图。首航只需老师和一名学生，携带两份同种收成，上午 8 点出发，傍晚 6 点归来。")
		h.footer("查看海图",_open_chart.bind(0),U.SOFT)
		h.footer("码头图纸",h.visit_ui.bind("blueprint",{"id":"pier"}))
		return
	if not sea.trip.is_empty():
		var route:=sea.trip
		var island:Dictionary=sea.location(route.target)
		var label:String=C.date(route.start)+"　08:00　"+island.name
		h.inline_item(h.body,label,"随行　"+_crew(route.crew)+"\n往返口粮已备好。目的地  "+Sea.TYPES[island.shape][0], "boat",U.MINT,91)
		h.paragraph("已锁定航次期间的班表和物资。出发前可以取消，当次补给全部退回。")
		if not route.cargo_out.is_empty():h.paragraph("托运　"+C.pretty(route.cargo_out),U.IRIS)
		if route.get("pack","")!="":h.paragraph("驻点建材　"+C.pretty(sea.bundle(route))+"　·　靠岸后到海边农场卸货。",U.IRIS)
		_home_summary()
		h.footer("取消预约",_cancel,U.BLUSH)
		h.footer("留守班表",h.visit_ui.bind("staff"),U.SOFT)
		if not route.at_sea:h.footer("到出发时间",_leave)
		else:h.footer("查看补给记录",h.visit_ui.bind("shipping"))
		return
	var view:=h.inline_item(h.body,"选择一座岛屿","近海往返需要两份同种原粮。可用一名学生的两班时间，家里照常收工。","boat",U.MINT,78)
	U.button(view,"打开航图",_open_chart.bind(0),U.IRIS,109)
	if sea.camps.size()>1:
		var cabin:=h.inline_item(h.body,"%d 座驻点    ·    %d 条补给线"%[sea.camps.size(),sea.service.lines.size()],"核对各岛的成熟田、集货和发船顺序。","outpost",U.SOFT,67)
		U.button(cabin,"查看驻点",h.visit_ui.bind("council",{"tab":2}),U.IRIS,104)
	else:
		for id:String in sea.camps:
			var camp:=sea.district(id)
			var cabin:=h.inline_item(h.body,sea.location(id).name+"   /   海边农场",_status(camp),"packing_tent",U.SOFT,66)
			U.button(cabin,"前往驻点",h.visit_ui.bind("booking",{"id":id}),U.IRIS,104)
	if project in t.tasks.accepted:
		h.paragraph("随船运送　"+t.tasks.accepted[project].title+"　"+C.pretty(t.tasks.accepted[project].cost),U.CINNAMON)
	h.section("可选海域")
	for distance in 3:
		var accessible:=distance<=sea.outfitting
		var text:String=["小船 24 件　·　老师与 1 名学生　·　当日返港",
			"需近海工程和中海改装。两名学生中有领航员。36 件，2 个面包。",
			"需会堂、测候台、中海工程和远航改装。48 件，4 个面包，次日返港。"][distance]
		var item:=h.inline_item(h.body,Sea.GROUPS[distance],text,"",U.SOFT)
		if accessible:U.button(item,"看岛",_open_chart.bind(distance),U.IRIS,95)
		elif distance==sea.outfitting+1:U.button(item,"查看改装",h.visit_ui.bind("module",{"id":"skiff" if distance==1 else "cutter"}),U.PAPER)
	if not sea.tide_options().is_empty():
		var islands_line:=h.inline_item(h.body,"季节浅滩","每季变换两处岸线。带回海玻璃，可改装船舱或观潮镜。","seaglass",U.MINT,67)
		U.button(islands_line,"去浅滩",_open_chart.bind(3),U.IRIS,98)
	if not sea.records.is_empty():
		var last:Dictionary=sea.records.front()
		h.paragraph("上次靠港　"+sea.port_name(last)+"　"+last.report)
	h.footer("领航员研修",h.visit_ui.bind("academy"),U.SOFT)
	h.footer("船坞改装",h.visit_ui.bind("hull"),U.MINT)
	h.footer("航图与预约",_open_chart.bind(sea.outfitting))

func locations(args:Dictionary) -> void:
	h.panel_page("航海记录","发现 %d / 18 岛"%sea.islands.values().filter(func(v):return v.seen>0).size(),804,645)
	h.tab("航次",h.visit_ui.bind("sea",{},false))
	h.tab("航海记录",h.visit_ui.bind("isles",{},false),true)
	h.tab("岛间补给",h.visit_ui.bind("shipping",{},false))
	h.tab("联岛议事",h.visit_ui.bind("council",{},false))
	if not sea.trips:h.paragraph("还没出航。先在北原开田、修码头，再和同学选一座岛。")
	for island:Dictionary in sea.islands.values():
		if island.seen==0:continue
		var item:=h.inline_item(h.body,island.name+"  ·  "+Sea.TYPES[island.shape][0],_detail(island),_asset(island),U.SOFT,64)
		U.button(item,"再去一次",h.visit_ui.bind("booking",{"id":island.id}),U.IRIS,102)
	for island:Dictionary in sea.shoals.values():
		if island.seen==0:continue
		var item:=h.inline_item(h.body,island.name+"　·　季节浅滩",_detail(island),"seaglass",U.MINT,59)
		U.button(item,"再去一次",h.visit_ui.bind("booking",{"id":island.id}),U.IRIS,102)
	if not sea.records.is_empty():h.section("靠港小记")
	for record:Dictionary in sea.records.slice(0,12):
		h.inline_item(h.body,C.date(record.day)+"　"+sea.port_name(record),record.report+"\n带回　"+(C.pretty(record.cargo) if not record.cargo.is_empty() else "这次是空船返港。"))
	h.footer("查看线索",h.visit_ui.bind("history",{"tab":1}),U.SOFT)
	h.footer("航图",_open_chart.bind(0))

func _open_chart(depth:int) -> void:
	h.close()
	area="map"
	h.speed=0.
	h.notices.hide()
	h.land.switch_zone("map",str(depth))
	h._area_buttons()
	h.refresh()

func _cancel() -> void:
	if h.handle(sea.cancel(t)):h.redraw()

func _leave() -> void:
	var route:=sea.trip
	if route.is_empty() or route.at_sea:return
	h.close()
	h.speed=0.
	if route.start==t.day and is_equal_approx(t.minute,480.) and not t.first_bell:t.start_day()
	elif route.start-t.day<=1:t.skip_to(480)
	else:t.skip_to(360)
	h.next_summary=false
	h.refresh()

func _home_summary(proposal:Dictionary={}) -> void:
	var proposed:bool=proposal.get("ok",false)==true
	var ticket:=proposal if proposed else sea.trip
	if ticket.is_empty():
		h.paragraph("选好出航人员和物资，就能预估留守班表。老师在海上不能亲手照料主镇。")
		return
	var through:=mini(int(ticket.end),Outlook.visible_through(t))
	var start:=maxi(int(ticket.start),t.day)
	if through<start:
		h.paragraph("这趟船期超出天气预报范围。建测候台后，能提前三天核对留守班表。",U.CINNAMON)
		return
	var prediction:=Outlook.plan(t,start,through,ticket if proposed else {})
	if not prediction.ok:return
	if prediction.canceled:
		h.paragraph("按现有安排，本次航行可能取消。"+prediction.reason,U.DANGER)
		return
	for day:Dictionary in prediction.days:
		var issues:=Outlook.warnings(day)
		var line:="%s　预估收成 %d 份　·　%s"%[C.date(day.day),day.ledger.harvest,"、".join(issues) if not issues.is_empty() else "留守安排顺利"]
		h.paragraph(line,U.CINNAMON if not issues.is_empty() else U.IRIS)
	if int(ticket.end)>through:h.paragraph("后一天尚无天气预报。")
	var args:={"day":start}
	if proposed:args.ticket=ticket
	var link:=U.row(h.body,8)
	U.wrap(link,"按现有班表推演，未计途中采集和老师额外操作。",14)
	U.button(link,"留守明细",h.visit_ui.bind("outlook",args),U.MINT,105,34,14)

func _choose(id:String) -> void:
	var args:={"id":id}
	if project in t.tasks.accepted and id in sea.islands:args.project=project
	h.visit_ui("booking",args)

func booking(args:Dictionary) -> void:
	var id:String=args.id
	var data:Dictionary=sea.location(id)
	var depth:=int(data.distance)
	var shape:Array=Sea.TYPES[data.shape]
	var next:=S.next_slot(t)
	var earliest:=next.x+int(next.y==1)
	var day:=int(args.get("day",earliest))
	var crew:Array=args.get("crew",[])
	var required:=1 if depth==0 else 2
	var commission:String=args.get("project","")
	var tide:bool=data.get("seasonal",false)
	var pack:String=args.get("pack","") if data.deed else ""
	if tide or not commission in t.tasks.accepted:commission=""
	h.panel_page(data.name+"   ·   "+shape[0],Sea.GROUPS[depth]+"   /   "+(C.WEATHER[t.forecast(day)] if day<=Outlook.visible_through(t) else "天气待报"),857,703)
	var info:=_detail(data)
	h.inline_item(h.body,shape[2],info,_asset(data),U.MINT,81)
	if not tide:
		h.paragraph(("驻点　" if data.deed else "定居后　·　最多 16 畦　")+Colony.TRAITS[data.shape],U.IRIS)
	var trip_row:=U.row(h.body,6)
	for d in range(earliest,min(t.day+3,earliest+2)):
		var opts:=args.duplicate(true)
		opts.day=d
		U.button(trip_row,C.date(d),h.visit_ui.bind("booking",opts,false),U.IRIS if day==d else U.SOFT,121,35,14)
	var change:=int(depth==0 and sea.has_perk("cargo"))*60
	var timing:="08:00 走　%s 到　%s%s 返　18:00 归"%[C.clock(Sea.ARRIVE[depth]-change),"次日 " if depth==2 else "",C.clock(Sea.RETURN[depth]+change)]
	U.label(trip_row,timing,14,U.MUTED)
	h.section("同行学生　%d / %d"%[crew.size(),required]+("　·　第一位需持领航证" if depth>0 else ""))
	var grid:=GridContainer.new()
	grid.columns=4
	grid.add_theme_constant_override("h_separation",6)
	grid.add_theme_constant_override("v_separation",5)
	h.body.add_child(grid)
	for who:String in t.staff.roster:
		var chosen:bool=who in crew
		var card:=U.box(grid,U.MINT if chosen else U.SOFT,6,5,11)
		U.grow(card)
		var row:=U.row(card,3)
		h.portraits.add_card(row,who,43)
		var label:=C.name_of(who)+(" "+str(crew.find(who)+1) if chosen else "")
		var button:=U.button(row,label,_select_crew.bind(args,who,required),U.IRIS if chosen else U.PAPER,0,37,14)
		U.grow(button)
		button.tooltip_text=("持有领航证" if t.staff.pupils[who].pilot else "航务 %d 级"%t.staff.level(who,"航务"))+"　·　水利 %d 级"%t.staff.level(who,"水利")
	var order_box:=U.row(h.body,7)
	var bento:bool=args.get("bento",false)
	var regular:="2 份同种原粮" if not depth else str(depth*2)+" 面包"
	if "P02" in t.tasks.finished or t.items.bento>0:
		var rations:=args.duplicate(true)
		rations.bento=not bento
		var menu:="便当 %d 份"%(2 if depth==2 else 1)
		U.label(order_box,"补给　"+(menu if bento else regular),15,U.IRIS,true)
		var btn:=U.button(order_box,"改用"+(regular if bento else menu),h.visit_ui.bind("booking",rations,false),U.MINT,132,36,14)
		btn.tooltip_text="食堂小灶制作　·　现有便当 %d 份"%t.items.bento
	else:U.label(order_box,"同行补给　"+regular,15,U.IRIS,true)
	for code:String in t.tasks.accepted:
		if tide or not Sea.Council.transport(code):continue
		if t.tasks.accepted[code].isle not in ["",id]:continue
		if code=="P04" and (data.repaired==0 or data.deed):continue
		var opts:=args.duplicate(true)
		opts.project=code if commission!=code else ""
		U.grow(U.button(order_box,("已装" if commission==code else "带上")+t.tasks.accepted[code].title,h.visit_ui.bind("booking",opts,false),U.SUN if commission==code else U.SOFT,0,39,14))
	if commission!="":h.paragraph("要带的货　"+C.pretty(t.tasks.accepted[commission].cost),U.CINNAMON)
	if data.deed:
		var options:=U.row(h.body,6)
		for key in [""]+Colony.PACKS.keys():
			var item:=args.duplicate(true)
			item.pack=key
			var text:String=Colony.PACKS[key].name if key!="" else "不带建材"
			U.grow(U.button(options,text,h.visit_ui.bind("booking",item,false),U.SUN if key==pack else U.SOFT,0,37,14))
		if pack!="":
			var spec:Dictionary=Colony.PACKS[pack]
			h.paragraph(C.pretty(spec.items)+"　·　"+spec.tip,U.IRIS)
	var plan:=sea.prepare(t,id,crew,day,commission,false,pack,bento)
	_home_summary(plan)
	var trouble:String=plan.get("message","")
	if plan.ok:
		if depth>0 and day<=Outlook.visible_through(t) and t.forecast(day)=="wind":trouble="长风天暂不远航，请改期"
	if trouble!="":h.paragraph(trouble,U.DANGER)
	else:
		if day>Outlook.visible_through(t):h.paragraph("长风天会自动停航并全额退还补给。",U.CINNAMON)
		h.paragraph("已占 %d / %d 个舱位　·　出航扣除　%s"%[plan.used,plan.capacity,C.pretty(plan.need)],U.IRIS)
	h.footer("返回航图",_open_chart.bind(3 if tide else depth),U.SOFT)
	h.footer("留守班表",h.visit_ui.bind("staff",{"day":day}),U.SOFT)
	h.footer("确认预约",_reserve.bind(id,crew,day,commission,pack,bento)).disabled=trouble!=""

func _select_crew(args:Dictionary,who:String,required:int) -> void:
	var options:=args.duplicate(true)
	var crew:Array=options.get("crew",[])
	if who in crew:crew.erase(who)
	else:
		if crew.size()>=required:crew.pop_back()
		crew.append(who)
	options.crew=crew
	h.visit_ui("booking",options,false)

func _reserve(id:String,crew:Array,day:int,code:String,pack:String,bento:bool) -> void:
	var booked:=sea.book_route(t,id,crew,day,code,false,pack,bento)
	if not h.handle(booked,true):return
	project=""
	h.place_area("home","pier")
	h.visit_ui("sea")
	h._save_now()

func shipping(args:Dictionary) -> void:
	h.panel_page("岛间补给","共用一船　·　定期检查",845,690)
	h.tab("航次",h.visit_ui.bind("sea",{},false))
	h.tab("航海记录",h.visit_ui.bind("isles",{},false))
	h.tab("岛间补给",h.visit_ui.bind("shipping",{},false),true)
	h.tab("联岛议事",h.visit_ui.bind("council",{},false))
	var options:=sea.islands.values().filter(func(i):return i.deed)
	if options.is_empty():
		h.inline_item(h.body,"分岛仓与栈桥","完成会堂，接下「第二个家」，把物资运去已修复的岛。地契附送四畦，建仓后可开通补给线。","outpost",U.MINT,107)
		h.footer("去公共工程",h.visit_ui.bind("tasks",{"tab":2}))
		return
	var current:String=args.get("id",sea.service.first)
	var outpost:Dictionary=sea.islands.get(current,{})
	if not outpost.get("deed",false):outpost=options.front()
	if options.size()>1:
		var selection:=U.row(h.body)
		var rank:=options.find(outpost)
		var before:Dictionary=options[posmod(rank-1,options.size())]
		var after:Dictionary=options[(rank+1)%options.size()]
		U.button(selection,"‹  "+before.name,h.visit_ui.bind("shipping",{"id":before.id},false),U.SOFT,111)
		U.grow(U.button(selection,"所有驻点　%d / %d"%[rank+1,options.size()],h.visit_ui.bind("council",{"tab":2}),U.MINT))
		U.button(selection,after.name+"  ›",h.visit_ui.bind("shipping",{"id":after.id},false),U.SOFT,111)
	var site:=sea.district(outpost.id)
	var intro:=h.inline_item(h.body,outpost.name+"　·　海边农场",_status(site)+"\n"+Colony.TRAITS[outpost.shape],"packing_tent",U.MINT,92)
	U.button(intro,"预约上岛",h.visit_ui.bind("booking",{"id":outpost.id}),U.IRIS,97).disabled=not sea.trip.is_empty()
	if not site.previous.is_empty():
		var y:Dictionary=site.previous
		h.paragraph("%s 田况　·　自动浇灌 %d 畦，缺水 %d 畦。"%[C.date(y.day),y.spray,y.dry],U.CINNAMON if y.dry>0 else U.MUTED)
	if not outpost.outpost:
		h.paragraph("岛上已有临时存放处，可手动运回作物。建好分岛仓与栈桥，驻点粮仓增至 120 份，并开启定期集货。")
		h.footer("分岛仓立项",h.visit_ui.bind("module",{"id":"outpost","target":outpost.id}))
		return
	var stock:=site.stock(outpost)
	var desc:="待运　"+(C.pretty(stock) if not stock.is_empty() else "等待集货")+"　·　已送达 %d 次"%outpost.cargo
	if not site.port():desc="分岛仓已收纳，库存保留。下次登岛请在布置页放回仓库。"
	h.paragraph(desc,U.IRIS if site.port() else U.CINNAMON)
	if not t.active("hub"):
		h.footer("本岛集货站图纸",h.visit_ui.bind("blueprint",{"id":"hub"}))
		return
	var selected:Dictionary=sea.service.lines.get(outpost.id,{})
	var period:=int(args.get("period",selected.get("period",2)))
	var max_load:=sea.freight_limit(t,outpost.id)
	var minimum:=clampi(int(args.get("minimum",selected.get("minimum",1))),1,max_load)
	var priority:String=args.get("priority",selected.get("priority","crops"))
	var active:bool=not selected.is_empty()
	h.section("每班最多 %d 件　·　启航消耗 %d 份同种原粮"%[max_load,sea.delivery_rations(t)])
	if active:
		var backup:String="　候补 "+C.name_of(selected.reserve) if selected.has("reserve") else ""
		h.paragraph("领航员 "+C.name_of(selected.who)+backup+"　下次 "+C.date(selected.next)+"　满 %d 件起运　·　%s优先"%[selected.get("minimum",1),"粮食" if selected.get("priority","crops")=="crops" else "建材"],U.IRIS)
		h.footer("停止此线",_stop_shipping.bind(outpost.id),U.BLUSH)
	if not site.port():return
	var periods:=U.row(h.body,6)
	U.label(periods,"复查间隔",15,U.INK,true)
	for interval in sea.service.intervals(t):
		var options_for:=args.duplicate(true)
		options_for.id=outpost.id
		options_for.period=interval
		U.button(periods,"%d 天"%interval,h.visit_ui.bind("shipping",options_for,false),U.IRIS if interval==period else U.SOFT,71,35,14)
	U.spacer(periods)
	U.button(periods,"查看轮航顺序",h.visit_ui.bind("council",{"tab":2}),U.MINT,135,35,14)
	var buttons:=U.row(h.body,6)
	U.label(buttons,"起运下限",15,U.INK,true)
	for n in [1,8,16,max_load]:
		U.button(buttons,"%d 件"%n,h.visit_ui.bind("shipping",{"id":outpost.id,"minimum":n,"priority":priority,"period":period},false),U.SUN if n==minimum else U.SOFT,64,36,14)
	U.spacer(buttons)
	for key in ["crops","materials"]:
		U.button(buttons,"粮食优先" if key=="crops" else "建材优先",h.visit_ui.bind("shipping",{"id":outpost.id,"minimum":minimum,"priority":key,"period":period},false),U.MINT if priority==key else U.SOFT,93,36,14)
	var amount:=sea.total(sea.shippable(t,outpost.id))
	h.paragraph("当前可发运 %d 件。每 %d 天复查，未达下限就留仓。预约优先，船忙时次晨重试。"%[mini(amount,max_load),period])
	if active:h.paragraph("候补只在主领航员缺席、过累或已有安排时接班，两位同学都须持证。")
	var any_pilot:=false
	for id in t.staff.roster:
		if not t.staff.pupils[id].pilot:continue
		any_pilot=true
		var row:=U.row(U.box(h.body,U.SOFT,10,6,12),7)
		h.portraits.add_card(row,id,46)
		U.label(row,C.name_of(id)+"　·　持领航证　·　占用两班",15,U.IRIS,true,true)
		if active and id!=selected.who:
			var standby:bool=selected.get("reserve","")==id
			U.button(row,"撤下候补" if standby else "设为候补",_standby.bind(outpost.id,"" if standby else id),U.MINT if standby else U.PAPER,104)
		U.button(row,"应用新安排" if active else "明天起定期发船",_route.bind(id,outpost.id,minimum,priority,period),U.IRIS,146)
	if not any_pilot:h.paragraph("还没有同学取得领航证，先安排航务课程。",U.CINNAMON)
	h.footer("安排航务课程",h.visit_ui.bind("academy"),U.SOFT)

func _route(id:String,target:String,minimum:int,priority:String,period:int) -> void:
	if h.handle(sea.schedule(t,target,id,minimum,priority,period)):
		h._save_now()
		h.visit_ui("shipping",{"id":target},false)

func _standby(target:String,who:String) -> void:
	if h.handle(sea.service.standby(t,target,who)):
		h._save_now()
		h.redraw()

func _stop_shipping(target:String) -> void:
	if h.handle(sea.service.stop(t,target)):
		h._save_now()
		h.redraw()

func away_log() -> void:
	if sea.trip.is_empty():locations({});return
	var route:=sea.trip
	h.panel_page("本岛留守日报",C.date(t.day)+"  "+C.clock(t.minute),729,576)
	h.paragraph("随行　"+_crew(route.crew)+"。正在前往或停靠 "+sea.location(route.target).name+"。")
	h.section("在家里的同学")
	var count:=0
	for id:String in t.staff.roster:
		if id in route.crew:continue
		var history:=PackedStringArray()
		for line:Dictionary in t.staff.work_log:
			if line.who==id and line.day>=route.start and line.job!="rest":history.append(line.msg)
		var order:=t.staff.active_job(id)
		if not order.is_empty() and order.job!="rest":history.append("正在"+S.job_name(order.job))
		if history.is_empty():continue
		count+=1
		var row:=U.row(U.box(h.body,U.SOFT,11,9),9)
		h.portraits.add_card(row,id,45)
		U.label(row,C.name_of(id),15,U.IRIS,true)
		U.wrap(row,"　".join(history),15,U.INK)
	if not count:h.paragraph("现在还没有生产记录。")
	for issue in route.problems:h.paragraph(issue,U.DANGER)
	h.footer("调整未来班表",h.visit_ui.bind("staff"),U.SOFT)
	h.footer("回到同行人身边",h.close)

func isle_work() -> void:
	if not sea.landed():h.close();return
	var route:=sea.trip
	var isle:Dictionary=sea.location(route.target)
	var info:Array=Sea.REPAIRS[isle.repair]
	h.panel_page(isle.name+"   /   岸上工作",C.name_of(route.crew[0])+"同行",649,486)
	h.inline_item(h.body,("已修复" if isle.repaired else "修复")+info[0],info[2],_asset(isle),U.MINT,106)
	h.paragraph("每趟同行同学可以做一项岸上工程。采集特产不占用这次机会。")
	if route.project!="" and not route.cargo_out.is_empty():
		h.paragraph("本趟带来了委托物资　"+C.pretty(route.cargo_out),U.CINNAMON)
		h.footer("交付岸上委托",_do.bind("commission"),U.SUN).disabled=route.worked
	if isle.deed:
		var camp:=sea.district(isle.id)
		h.section("海边农场")
		h.paragraph(_status(camp))
		h.footer("岛仓装货",_beach.bind("cargo"),U.MINT)
		h.footer("海边农场",_beach.bind("farm"),U.IRIS)
	if not isle.repaired:h.footer("修复"+info[0],_do.bind("repair")).disabled=route.worked
	if isle.repaired and route.project=="":h.footer("返回岛上",h.close)

func _do(op:String) -> void:
	if not sea.landed():return
	var deed:bool=op=="commission" and Sea.Council.deed(sea.trip.project)
	var res:=sea.work(t,op)
	if h.handle(res,true):
		h._save_now()
		if deed:
			h._area_buttons()
			_beach("farm")
			h.toast("签好地契了。四个田框已经放好，离岛前记得浇水。")
		elif op=="repair" and not t.book.unread.is_empty():
			h.read_event()
		else:
			h.land.marine.focus("work" if op=="commission" else "boat")
			h._tone("event_chime")
			h._area_buttons()

func show_area(desk) -> void:
	h=desk
	t=h.t
	sea=t.sea
	area=h.land.zone
	_last=""
	h.normal.hide()
	h.speed=0.
	h.next_summary=false
	overlay=U.full(h.overlay)
	chart_labels.clear()
	if area=="map":_chart_buttons()
	else:_landing_buttons()

func _chart_buttons() -> void:
	var model=h.land.marine
	var top:=U.box(overlay,U.DARK,11,8,16,Color(1,1,.9,.26),7)
	U.place(top,.5,0.,-341.,17.,682.,62.)
	var bar:=U.row(top,9)
	U.label(bar,"　群岛航图",18,U.PAPER,true,true)
	for i in 3:
		var item:=U.button(bar,Sea.GROUPS[i],_open_chart.bind(i),U.SUN if i==model.depth else U.TIDE,82,42)
		item.disabled=i>sea.outfitting
	if not sea.tide_options().is_empty():U.button(bar,"潮滩",_open_chart.bind(3),U.SUN if model.depth==3 else U.TIDE,70,42)
	U.button(bar,"码头",h.visit_ui.bind("sea"),U.TIDE,83,42)
	U.button(bar,"回河湾",h.place_area.bind("home","pier" if t.active("pier") else ""),U.PAPER,100,42)
	for id:String in model.centers:
		var isle:Dictionary=sea.location(id)
		var line:String=Sea.REPAIRS[isle.repair][1]
		var tag:=U.button(overlay,isle.name+"   /   "+line,_choose.bind(id),U.IRIS if isle.repaired else U.PAPER,157,40,15)
		tag.tooltip_text=Sea.TYPES[isle.shape][0]+"  ·  "+Sea.REPAIRS[isle.repair][2]
		chart_labels[id]=tag
	var info:=U.box(overlay,Color(.05,.161,.148,.95),16,9,13,U.VOID,4)
	U.place(info,.5,1.,-283,-66,566,44)
	var prompt:="点击一座岛查看航程和特产。修复一座岛后，航图会再标出三处。"
	if model.depth==3:prompt="只在本季出现，采得的海玻璃可以带到船坞改装。"
	elif chart_labels.size()>=6:prompt="选择一座岛，查看靠岸时间、船舱和同行人。"
	var tip:=U.label(info,prompt,15,U.PAPER)
	tip.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	tick()

func _landing_buttons() -> void:
	if sea.trip.is_empty():return
	var trip:=sea.trip
	var isle:Dictionary=sea.location(trip.target)
	var at_sea:=area=="aboard"
	var stage:String="正在返航" if trip.phase=="back" else ("前往 "+isle.name if at_sea else isle.name+"　·　"+Sea.TYPES[isle.shape][0])
	var head:=U.row(overlay,9)
	head.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	head.offset_left=19
	head.offset_right=-19
	head.offset_top=18
	head.offset_bottom=72
	var line:=U.row(U.box(head,U.DARK,16,8,15,Color(1.,1.,.93,.3),5),14)
	U.label(line,stage,18,U.PAPER,true)
	U.label(line,C.date(t.day)+"　"+C.clock(t.minute),15,U.SUN)
	U.spacer(head)
	U.button(head,"留守日报",h.visit_ui.bind("away_log"),U.PAPER,101,49)
	U.button(head,"保存",h._save_now,U.PAPER,73,49)
	U.button(head,"全景",h._reset_camera,U.PAPER,78,49)
	var foot:=U.box(overlay,U.PAPER,19,13,18,U.LINE,7)
	U.place(foot,.5,1.,-458,-159,916,135)
	var content:=U.col(foot,9)
	var desc:=U.row(content,11)
	U.label(desc,"同行　"+_crew(trip.crew),17,U.IRIS,true,true)
	U.label(desc,"船舱  %d / %d"%[trip.used,trip.capacity],16,U.INK,true)
	msg=U.label(content,"",14,U.MUTED)
	var row:=U.row(content,8)
	var text:="在海上"
	if at_sea:
		text="航行期间可以查看本岛工作日报，修改未来班表。"
		U.grow(U.button(row,"安排留守同学",h.visit_ui.bind("staff"),U.SOFT,0,43))
		var destination:String="抵达 "+isle.name if trip.phase=="out" else "靠岸回镇"
		trip_button=U.button(row,destination+"   ›",_sail_next,U.IRIS,287,43,16)
	elif sea.landed():
		var info:Array=Sea.REPAIRS[isle.repair]
		text=("本次工程已完成。 " if trip.worked else info[2]+" ")+("船舱　"+C.pretty(trip.cargo) if not trip.cargo.is_empty() else "特产　"+C.pretty({isle.stock:isle["yield"]}))
		operation=U.button(row,"岸上工作" if isle.repaired else "修复"+info[0],h.visit_ui.bind("isle_work"),U.IRIS,151,44)
		operation.disabled=trip.worked or (isle.repaired>0 and trip.project=="")
		if isle.get("seasonal",false):operation.hide()
		take_button=U.button(row,"采集"+C.name_of(isle.stock) if not trip.gathered else "已装船",_do.bind("gather"),U.SUN,148,44)
		take_button.disabled=trip.gathered
		U.button(row,"勘探小径",h.visit_ui.bind("trails"),U.MINT,112,44)
		if isle.deed:
			U.button(row,"海边农场",_beach.bind("farm"),U.IRIS,109,44)
			operation.visible=trip.project!="" and not trip.worked
		if t.day<trip.end:U.button(row,"扎营",_camp,U.SOFT,73,44)
		U.grow(U.button(row,"班表",h.visit_ui.bind("staff"),U.SOFT,75,44))
		trip_button=U.button(row,("次日 " if t.day<trip.end else "")+C.clock(trip["return"])+" 返航  ›",_sail_next,U.IRIS,175,44)
	msg.text=text

func _beach(key:String) -> void:
	if not sea.landed():return
	h._controller=preload("res://scripts/settlement/ui/BeachDesk.gd").new()
	h._controller.enter(h,key)

func _sail_next() -> void:
	var route:=sea.trip
	if route.is_empty():return
	var target:int=route.arrival if route.phase=="out" else (route["return"] if route.phase=="island" else 1080)
	h.advance_to(target)
	h.next_summary=false
	h._save_now()
	if sea.away() and h._deferred_view=="":h._area_buttons()

func _camp() -> void:
	if not sea.landed() or t.day>=sea.trip.end:return
	h.advance_to(360)
	h.next_summary=false
	h._area_buttons()
	h._save_now()

func _status(camp:Colony) -> String:
	var stats:=camp.status()
	return "已放田框 %d / %d　·　成熟 %d　·　缺水 %d　·　存粮 %d / %d"%[stats.plots,camp.opened,stats.ready,stats.dry,stats.stock,stats.storage]

func tick() -> void:
	if area!="map" or h.land.marine==null or h.mode!="":return
	var many:bool=chart_labels.size()>3
	for id in chart_labels:
		var label:Button=chart_labels[id]
		if not is_instance_valid(label) or id not in h.land.marine.centers:continue
		var p:Vector3=h.land.marine.centers[id]
		var at:Vector2=h.land.camera.unproject_position(p+Vector3(0,0,3.27 if many else 3.74))
		label.position=Vector2(at.x-label.size.x*.5,minf(h.root.size.y-119.,at.y-13.))

func input(e:InputEvent) -> void:
	if e is InputEventMouseButton:
		if e.button_index==MOUSE_BUTTON_LEFT and e.pressed:
			var id:String=h.land.pick(e.position)
			if area=="map" and not sea.location(id).is_empty():_choose(id)
			elif id.begins_with("walk/"):h.visit_ui("trails",{"focus":int(id.substr(5))})
			elif id=="work":
				if sea.location(sea.trip.target).get("seasonal",false):h.visit_ui("trails")
				else:h.visit_ui("isle_work")
			elif id=="gather":_do("gather")
			elif id in ["farm","deed","quay"]:
				if sea.location(sea.trip.target).deed:_beach("cargo" if id=="quay" else "farm")
				else:h.visit_ui("isle_work")
		elif area=="island" and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			h.land.zoom(-1.25 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1.25)
	elif e is InputEventMouseMotion and area=="island" and e.button_mask&MOUSE_BUTTON_MASK_RIGHT:
		h.land.pan(-e.relative*h.land.camera.size/h.root.size.y)
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE:
				if area=="map":h.place_area("home")
				else:h.visit_ui("away_log")
			KEY_R:h.land.overview()
			KEY_T:h.visit_ui("staff")
			_:return
	else:return
	h.get_viewport().set_input_as_handled()

func trails(args:Dictionary) -> void:
	if not sea.landed():h.close();return
	var dest:=sea.location(sea.trip.target)
	sea.ensure_map(dest)
	h.panel_page(dest.name+"　·　勘探小径","余舱 %d 件"%sea.remaining(),755,615)
	h.paragraph("距离返航 %d 分钟。同行学生实地往返，耗用岛上时间，不占岸上工程名额。采集点每七天恢复。"%sea.minutes_left(t))
	if dest.get("seasonal",false):h.paragraph("这处浅滩在 "+C.date(dest.until)+" 结束后消失，带回的物资和笔记保留。",U.CINNAMON)
	for i in dest.survey.nodes.size():
		var route:Dictionary=dest.survey.nodes[i]
		var highlight:bool=i==args.get("focus",-1)
		var task:=sea.survey_offer(t,i)
		var claim:String=task.message if task.ok else route.text+"\n"+task.message
		var asset:String=preload("res://scripts/settlement/TrailMap.gd").ICONS[route.item]
		var item:=h.inline_item(h.body,"%d  %s　·　单程 %.1f 米"%[i+1,route.name,route.distance],claim,asset,U.MINT if highlight else U.SOFT,82)
		U.button(item,"定位",_where.bind(i),U.PAPER,68)
		U.button(item,"出发",_walk.bind(i),U.IRIS,72).disabled=not task.ok
	if not sea.trip.get("walks",[]).is_empty():h.paragraph("本次见闻　"+"、".join(sea.trip.walks))
	if t.day<sea.trip.end:h.footer("扎营过夜",_camp,U.MINT)
	h.footer("回到岛上",h.close)

func _where(i:int) -> void:
	h.close()
	h.land.marine.focus("walk/"+str(i))

func _walk(i:int) -> void:
	var controller:=preload("res://scripts/settlement/ui/CoastWalk.gd").new()
	h._controller=controller
	controller.start(h,i)

func shipyard() -> void:
	h.panel_page("船坞改装","海玻璃 %d 片"%t.items.seaglass,719,586)
	h.inline_item(h.body,"货舱和观潮镜","在近海修复一处设施后，航图会标出本季的两处潮滩。可在潮滩采集或走小径寻找海玻璃。","seaglass",U.MINT,85)
	for id:String in Sea.HULLS:
		var q:Dictionary=Sea.HULLS[id]
		var cost:=C.cost(q)
		var row:=h.inline_item(h.body,q.name,q.effect+"\n"+C.pretty(cost),"cargo" if id=="locker" else "tide_pole",U.SOFT,77)
		if id in sea.fittings:U.tag(row,"已装好",U.MINT)
		else:
			var btn:=U.button(row,"安装",_fit.bind(id),U.IRIS,81)
			btn.disabled=not sea.trip.is_empty() or t.missing(cost)!=""
			btn.tooltip_text="等返航后再安装" if not sea.trip.is_empty() else t.missing(cost)
	h.footer("回码头",h.back,U.SOFT)
	if not sea.tide_options().is_empty():h.footer("看看潮滩",_open_chart.bind(3))

func _fit(id:String) -> void:
	if h.handle(sea.ship_gear(t,id)):h.redraw()
