extends RefCounted

const Outlook=preload("res://scripts/settlement/Outlook.gd")
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Desk=preload("res://scripts/settlement/ui/Desk.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const S=preload("res://scripts/settlement/School.gd")
const Commission=preload("res://scripts/settlement/Commissions.gd")
const KEYS:=["programs","outlook","tasks","request","calendar","ledger","morning","history","memory","rest","map","help"]
const Pin=preload("res://scripts/settlement/ui/RequestPin.gd")
const Board=preload("res://scripts/settlement/ui/Noticeboard.gd")
var notices:=Board.new()
var manual:=preload("res://scripts/settlement/ui/Handbook.gd").new()
var accounts:=preload("res://scripts/settlement/ui/Accounts.gd").new()
var days:=preload("res://scripts/settlement/ui/DaySheet.gd").new()
var almanac:=preload("res://scripts/settlement/ui/Almanac.gd").new()
var h:Desk
var t:Town
var jobs:Commission

func render(desk,key:String,args:Dictionary) -> void:
	h=desk
	t=h.t
	jobs=t.tasks
	match key:
		"programs":programs()
		"tasks":board(args)
		"request":request(args)
		"calendar":calendar(args)
		"outlook":outlook(args)
		"ledger":ledger(args)
		"morning":days.morning(h)
		"history":history(args)
		"memory":memory(args)
		"rest":days.rest(h)
		"map":places()
		"help":guide(args)

func _tabs(which:String,index:int,titles:Array) -> void:
	for i in titles.size():h.tab(titles[i],h.visit_ui.bind(which,{"tab":i},false),index==i)



func board(args:Dictionary) -> void:
	notices.open(h,args,_accept,_goal)

func _goal() -> void:
	h.close()
	h._follow(true)

func _accept(code:String) -> void:
	if h.handle(jobs.accept(t,code)):
		if jobs.accepted.has(code):h.visit_ui("request",{"code":code})
		else:h.redraw()

func request(args:Dictionary) -> void:
	var code:String=args.get("code","")
	if not jobs.accepted.has(code):h.back();return
	var data:Dictionary=jobs.accepted[code]
	if args.get("withdraw",false):_withdraw(data);return
	var timed:bool=int(data.until)>0 and int(data.until)<=t.day
	var transport:=Commission.Council.transport(code)
	var height:=457+mini(3,maxi(0,data.cost.size()-1))*56+int(data.has("plan") or data.has("activity"))*87
	h.panel_page(data.title,Pin.when(data,t),803,height)
	var row:=U.row(U.box(h.body,U.BLUSH if timed else U.LILAC,15,10,22),15)
	if C.is_student(str(data.who)):h.portraits.add_card(row,data.who,84)
	else:row.add_child(h.miniatures.card(Board.art(data),83,true))
	var about:=U.col(row,4,true)
	about.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var caption:=U.row(about,6)
	U.label(caption,C.name_of(data.who) if data.who!="" else "小镇公共工程",17,U.IRIS,true,true)
	var mark:bool=h.pinned.get_request(t).get("code","")==code
	var pin:=U.button(caption,"取消置顶" if mark else "置顶到主画面",_pin.bind(code),U.CUSTARD if mark else U.PAPER,137,34,14)
	pin.tooltip_text="在这次游玩中，主画面的目标栏会显示这份委托，直到交付、退回或过期。"
	U.wrap(about,data.text,15,U.INK)
	if transport:
		var port:="请从码头装船。"
		if data.isle!="" and data.isle in t.sea.islands:port="送往 "+t.sea.islands[data.isle].name+"。"
		h.paragraph(port+"预约航次会同时锁定往返口粮和交付物资。")
	if data.has("source"):h.paragraph("发布时　"+data.source,U.CINNAMON)
	if data.has("plan"):
		h.paragraph("图纸 · "+C.name_of(data.plan)+"　"+jobs.news.PROGRAMS[data.plan][7],U.IRIS)
		h.paragraph("领取后在「建设 → 田园装饰」选择位置。安放后才生效，同类效果不叠加。")
	if data.get("need",0)>0:_progress(data)
	var err:=t.eligible_teacher()
	if not data.cost.is_empty():
		var issue:=_box_items(data,transport)
		if err=="":err=issue
	if code=="W02":
		var water:=U.row(U.box(h.body,U.MINT,13,9,18),11)
		water.add_child(h.miniatures.card("ui_can",57,true))
		var progress:=U.col(water,6,true)
		var cared:=mini(4,data.earned)
		U.label(progress,"已照料 %d / 4 畦"%cared,17,U.TIDE,true)
		U.track(progress,cared,4,U.TIDE,110,8,U.PAPER)
		if cared<4:
			U.button(water,"安排"+C.name_of(data.who)+"照料",_assign_wish.bind(data.who,"water"),U.PAPER)
			err="再照料 %d 畦就能签收。"%(4-cared)
	if code=="W03":
		var issue:=t.class_issue(data.who)
		h.paragraph(issue if issue!="" else "到教室坐一会儿，需要 30 分钟。",U.CINNAMON if issue!="" else U.IRIS)
		if issue!="":
			err=issue
			U.button(h.body,"给"+C.name_of(data.who)+"留一下午",_assign_wish.bind(data.who,"rest"),U.MINT)
	if data.earned<data.get("need",0):err=data.goal
	var withdraw:=h.footer("退回委托",h.visit_ui.bind("request",{"code":code,"withdraw":true}),U.SOFT,123)
	withdraw.disabled=t.sea.trip.get("project","")==code or t.projects.get(code,{}).get("held",0)>0
	withdraw.tooltip_text="物资已上船或已有同学在施工。" if withdraw.disabled else "查看退回后的物资和进度变化"
	h.footer("查看库存",h.visit_ui.bind("altar"),U.MINT)
	if transport:
		var direction:="booking" if data.isle!="" else "sea"
		h.footer("装船与出航",h.visit_ui.bind(direction,{"id":data.isle,"project":code}))
	elif code in t.projects:h.footer("安排修路",h.visit_ui.bind("staff",{"job":"construct","target":code}))
	else:
		var label:="交付物资，准备施工" if code=="P01" else ("去教室见面" if code=="W03" else "完成心愿" if data.wish else "确认交付")
		var action:=h.footer(label,_contribute.bind(code,false,false))
		action.tooltip_text=err
		action.disabled=err!=""

func _box_items(data:Dictionary,transport:bool) -> String:
	var code:String=data.code
	var target:=jobs.balance(code)
	var reserved:=not data.has("activity")
	var err:=t.missing(target,reserved)
	var header:=U.row(h.body,7)
	U.label(header,"物资清单",17,U.INK,true,true)
	U.tag(header,"按可用库存交付" if not reserved else "可以动用预留",U.SOFT,U.MUTED)
	var some:=false
	for id:String in data.cost:
		var amount:=t.available(id,reserved)
		var need:=int(data.cost[id])
		var paid:=int(data.paid.get(id,0))
		var missing:=maxi(0,need-paid-amount)
		var usable:=mini(need-paid,amount)
		var stock:=U.row(U.box(h.body,U.MINT if missing==0 else U.SOFT,12,6,19),13)
		stock.add_child(h.miniatures.card(Board.product(id),61,true))
		var info:=U.col(stock,5,true)
		var title:=U.row(info,7)
		U.label(title,C.ITEMS.get(id,C.name_of(id)),16,U.INK,true,true)
		U.label(title,"可用 %d　　已装箱 %d / %d"%[amount,paid,need],14,U.INK,true)
		U.track(info,paid+usable,need,U.IRIS if missing else U.TIDE,170,7,U.PAPER)
		var label:="还缺 %d"%missing if missing else ("已装齐" if paid>=need else "已备齐")
		U.tag(stock,label,U.BLUSH if missing else U.PAPER,U.DANGER if missing else U.TIDE,14)
		if usable>0:some=true
	if not transport and not target.is_empty():
		var active:=t.eligible_teacher()==""
		var partial:bool=some and (err!="" or data.earned<data.get("need",0))
		var swap:bool=code=="W01" and data.paid.is_empty() and "carrot" in target
		if partial or swap or err!="":
			var supply:=U.row(h.body,10)
			if err!="":U.wrap(supply,err,14,U.DANGER)
			if partial:
				var put:=U.button(supply,"现有物资先入箱",_contribute.bind(code,true,false),U.SOFT,176)
				put.disabled=not active
				put.tooltip_text="先装这一批。退回委托时，箱内物资会回到仓库。"
			if swap:
				var enough:=t.farm.quantity("wheat")>=2
				var wheat:=U.button(supply,"改用两份小麦交付",_contribute.bind(code,false,true),U.CUSTARD,197)
				wheat.disabled=not enough or not active
				wheat.tooltip_text="现有 %d 份小麦。交付两份即可完成。"%t.farm.quantity("wheat")
	return err

func _pin(code:String) -> void:
	h.pinned.toggle(t,code)
	h.redraw()

func _withdraw(data:Dictionary) -> void:
	h.panel_page("退回这份委托","核对物资",635,377)
	var message:="还没有装箱的物资。"
	if data.paid:message="会退还 "+C.pretty(data.paid)+"。"
	if data.wish:message+="今天已使用的接单次数不会恢复。"
	h.inline_item(h.body,data.title,message,"ui_letter",U.CUSTARD,86)
	h.paragraph("退回后，本次的进度会清除。以后能否重接取决于公告栏。",U.DANGER)
	h.footer("继续保留",h.back,U.MINT)
	h.footer("确认退回",_cancel.bind(data.code),U.BLUSH)

func _assign_wish(id:String,job:String) -> void:
	var slot:=S.next_slot(t)
	var group:=h.target_group
	if job in S.FARM_JOBS:
		for tag:String in t.farm.groups():
			if t.field_plan({"who":id,"job":job,"group":tag,"crop":t.farm.selected},false).ok:
				group=tag
				break
	h.visit_ui("shift",{"id":id,"job":job,"day":slot.x,"half":1 if job=="rest" else slot.y,"group":group})

func _cancel(code:String) -> void:
	if h.handle(jobs.cancel(t,code)):
		if not h.history.is_empty() and h.history.back().page=="request":h.history.pop_back()
		h.back()

func _contribute(code:String,partial:bool,swap:bool) -> void:
	var result:=jobs.contribute(t,code,partial,swap)
	if h.handle(result):
		if result.has("scene"):h.read_event(result.scene)
		elif code in jobs.accepted:h.redraw()
		else:h.back()

func calendar(args:Dictionary) -> void:
	almanac.open(h,args)



func ledger(args:Dictionary) -> void:
	accounts.open(h,args)

func _journal_pages(tab:int) -> void:
	var kind:String={0:"main",4:"side",5:"other"}[tab]
	var words:Dictionary=t.book.Week.UI
	if tab==4:h.paragraph(words.side_tip)
	var waiting:Array=[]
	var previous:Array=[]
	for event:Dictionary in t.book.records:
		if t.book.Week.channel(event)!=kind:continue
		if event.completed:previous.append(event)
		else:waiting.append(event)
	previous.reverse()
	if waiting.is_empty() and previous.is_empty():
		h.paragraph(words.side_empty if tab==4 else words.main_empty)
		return
	for event:Dictionary in waiting+previous:
		var accent:Color=U.CUSTARD if tab==4 else U.MINT
		var row:=U.row(U.box(h.body,U.SOFT if event.completed else accent,12,12,12),13)
		var overview:=U.col(row,5,true)
		var heading:=U.row(overview,8)
		U.label(heading,event.title,17,U.IRIS,true,true)
		if not event.completed:U.tag(heading,words.new_badge,U.PAPER,U.TIDE)
		U.label(overview,C.date(event.day)+("   ·   已略过" if event.skipped else ""),14,U.MUTED)
		# Keep the resolution out of the list before the first read.
		if event.completed:
			if event.props.has("payment"):U.tag(heading,"+%d 点"%event.props.payment,U.PAPER,U.TIDE)
			U.wrap(overview,event.summary,14,U.INK)
			if event.get("choice_text","")!="":U.wrap(overview,"老师　"+event.choice_text,14,U.CINNAMON)
		if event.id!="letter":
			U.button(row,words.read if event.completed else words.resume,h.read_from_journal.bind(event.key,tab),U.IRIS,82)

func history(args:Dictionary) -> void:
	var tab:=int(args.get("tab",0))
	var words:Dictionary=t.book.Week.UI
	h.panel_page(t.star_name+"镇志" if not t.star_name.ends_with("镇") else t.star_name+"志","收录 %d 篇"%t.book.records.size(),872,659)
	# Keep the old island, work and mail indices for links from other pages.
	var labels:=[words.main_tab,"海岛见闻","工作提醒","委托回信",words.side_tab,"回忆"]
	if t.book.pending_main:labels[0]+=" "+str(t.book.pending_main.size())
	if t.book.pending_side:labels[4]+=" "+str(t.book.pending_side.size())
	for index in [0,4,5,1,2,3]:h.tab(labels[index],h.visit_ui.bind("history",{"tab":index},false),tab==index)
	if tab in [0,4,5]:
		_journal_pages(tab)
	elif tab==1:
		for key in t.book.leads:
			var lead:Dictionary=t.book.leads[key]
			h.inline_item(h.body,lead.name+"   ·   "+C.date(lead.day),lead.text,"boat",U.MINT,78)
		if t.book.leads.is_empty():h.paragraph("出海修好设施后，海图上的小见闻会记在这里。")
	elif tab==2:
		for detail:Dictionary in t.notes.slice(0,46):
			var line:=U.row(h.body,8)
			U.tag(line,C.date(detail.day)+"  "+C.clock(detail.time),U.BLUSH if detail.warning else U.SOFT,U.INK)
			U.wrap(line,detail.msg,15,U.DANGER if detail.warning else U.IRIS)
		if t.notes.is_empty():h.paragraph("开工和一天的提醒会收在这里。")
	elif tab==3:
		for note in t.tasks.archive:h.inline_item(h.body,C.date(note.day)+"　"+note.title,note.message,"",U.SOFT)
		if t.tasks.archive.is_empty():h.paragraph("把大家托付的东西送到手里，收件人会给老师留一封信。")
	h.footer("查看手册",h.visit_ui.bind("help"),U.SOFT)
	h.footer("阶段目标",h.visit_ui.bind("tasks",{"tab":0}))

func memory(_args:Dictionary) -> void:
	history({})



func places() -> void:
	h.atlas.open(h)

func guide(args:Dictionary) -> void:
	manual.render(h,args)

func outlook(args:Dictionary) -> void:
	var ticket:Dictionary=args.get("ticket",{})
	if not t.sea.trip.is_empty():ticket={}
	var preview:=not ticket.is_empty()
	var earliest:=t.day if not preview else maxi(t.day,ticket.start)
	var latest:=Outlook.visible_through(t)
	if preview:latest=mini(latest,ticket.end)
	var target:=clampi(int(args.get("day",earliest)),earliest,latest)
	h.panel_page("留守明细" if preview else "收工预估",C.date(target)+"　·　"+C.WEATHER[t.forecast(target)],829,678)
	for d in range(earliest,latest+1):
		var options:=args.duplicate(true)
		options.day=d
		h.tab(("今天  " if d==t.day else ("明天  " if d==t.day+1 else ""))+C.SEASONS[C.season(d)]+" %d 日"%[(d-1)%14+1],h.visit_ui.bind("outlook",options,false),d==target)
	var result:=Outlook.plan(t,target,target,ticket)
	if not result.ok:
		h.paragraph(result.message,U.DANGER)
		h.footer("返回",h.back)
		return
	var data:Dictionary=result.days[0]
	var risks:=Outlook.warnings(data)
	var stamp:Dictionary=data.ledger
	var note:="已排的工作照常进行，老师不再手动干预。"
	if preview:note="假设按当前选择出航，扣除同行口粮和货物。未计沿途收获。"
	if int(args.get("day",target))>latest:note+="天气只报到这天，测候台可延长预报。"
	h.inline_item(h.body,"预计一切顺利" if risks.is_empty() else "　·　".join(risks),note,"sign" if not risks.is_empty() else "sprig",U.MINT if risks.is_empty() else U.BLUSH,60)
	if result.canceled:h.paragraph("船期可能取消。"+result.reason,U.DANGER)
	var band:=U.row(h.body,9)
	for item in [["日间收获","%d 份"%stamp.harvest],["18 点库存","%d / %d"%[data.home,data.capacity]],["留田成熟","%d 畦"%data.ready],["晚间幸福","%d"%data.after_supper],["剩余点数","%d"%data.points]]:
		var box:=U.box(band,U.SOFT,12,9,12)
		U.grow(box)
		var pair:=U.col(box,2)
		U.label(pair,item[0],14,U.MUTED)
		U.label(pair,item[1],18,U.IRIS,true)
	h.section("18:00   ·   田间和仓库")
	h.paragraph("雨水 %d 畦　·　喷灌 %d 畦　·　学生手浇 %d 畦　·　%s"%[stamp.rain,stamp.spray,stamp.student,C.pretty(stamp.crops) if not stamp.crops.is_empty() else "暂无收成入仓"])
	if data.trials>0:h.paragraph("河湾还有 %d 畦试种作物在等水。"%data.trials,U.CINNAMON)
	if stamp.get("wholesale",0)>0:h.paragraph("预计商廊订单入账 %d 点。"%stamp.wholesale,U.IRIS)
	if stamp.market>0:
		h.paragraph("预计集市入账 %d 点。快进只会计算值摊同学接待的来客。"%stamp.market,U.IRIS)
	elif t.market.held_on(data.day) and not t.market.stalls.is_empty():
		h.paragraph("这天没有预计成交。可以调整货品与值摊班，或让老师亲自接待。",U.CINNAMON)
	if data.trees.count:
		h.paragraph("果园　摘果 %d 份　·　留树 %d 份　·　缺水 %d 株　·　滴灌 %d 株"%[stamp.fruit,data.trees.fruit,stamp.tree_dry,stamp.drip],U.CINNAMON if stamp.tree_dry else U.IRIS)
	for region:String in data.regions:
		var dry:Array=data.regions[region]
		var msg:=t.farm.region_name(region)+"有 %d 畦缺水，会推迟生长。"%dry.size()
		var line:=U.row(U.box(h.body,U.BLUSH,10,7,11),9)
		U.wrap(line,msg,15,U.CINNAMON)
		if target>t.day or t.minute<840:
			U.button(line,"安排浇水",h.visit_ui.bind("staff",{"day":target,"job":"water","group":region}),U.PAPER,103,35,14)
		elif t.minute<1080 and not t.sea.away():
			U.button(line,"查看田区",h.visit_ui.bind("field",{"group":region}),U.PAPER,100,35,14)
	for island:Dictionary in data.islands:
		h.paragraph(island.name+"　·　成熟 %d 畦　·　缺水 %d 畦　·　存粮 %d 份"%[island.ready,island.dry,island.count],U.CINNAMON if island.dry else U.MUTED)
	if not data.missed.is_empty():
		h.section("预计未能开工")
		for item in data.missed:
			h.paragraph(C.name_of(item.who)+("　上午　" if item.half==0 else "　下午　")+item.msg,U.DANGER)
	h.section("22:00   ·   晚餐和休息")
	var hungry:PackedStringArray=[]
	for who:String in data.hungry:hungry.append(C.name_of(who))
	var text:String="需要留饭给"+"、".join(hungry) if hungry.size() else data.supper
	h.paragraph(text,U.DANGER if not hungry.is_empty() else U.IRIS)
	if data.evening_stop:h.paragraph("到晚饭时可能需要开长桌会议。空出班次能减少压力。",U.DANGER)
	for who:String in data.people:
		var p:Dictionary=data.people[who]
		if not p.tired and not p.stop:continue
		var warning:=U.row(U.box(h.body,U.BLUSH,10,7,11),9)
		h.portraits.add_card(warning,who,42)
		U.wrap(warning,"%s　·　%s　18 点心情 %d，压力 %d"%[C.name_of(who),"需要停工" if p.stop else "想换班",p.mood,p.stress],15,U.CINNAMON)
		U.button(warning,"看看班次",h.visit_ui.bind("student",{"id":who}),U.PAPER,99,35,14)
	if not data.jobs.is_empty():
		h.section("各班完成情况")
		for item in data.jobs:
			var line:=U.row(U.box(h.body,U.SOFT,12,7,10),11)
			U.label(line,C.name_of(item.who),15,U.IRIS,true)
			U.label(line,"上午" if item.half==0 else "下午",14,U.MUTED)
			U.wrap(line,item.msg,14,U.INK)
			U.label(line,"压力 %d"%item.stress,14,U.CINNAMON if item.stress>=60 else U.MUTED)
	if not t.active("observatory"):h.paragraph("测候台建成后，最多能推演到三天后。")
	h.footer("返回",h.back,U.SOFT)
	if not t.sea.away():h.footer("查看食堂",h.visit_ui.bind("kitchen"),U.MINT)
	if target<=t.day+3:h.footer("调整班表",h.visit_ui.bind("staff",{"day":target}))
	else:h.footer("查看班表",h.visit_ui.bind("staff",{"day":t.day+3}))

func programs() -> void:
	var news:=jobs.news
	h.panel_page("周工程册","拥有 %d / %d 张图纸"%[news.known.size(),news.PROGRAMS.size()],815,670)
	if news.week<=0:h.paragraph("修通东岸便道或建成会堂，便能提议第一项周工程。优先发布还没取得的图纸。")
	else:h.paragraph("未接的工程将在 "+C.date(news.monday(t.day)+7)+" 更新。已经接下的任务保留到截止日。重复图纸可换 3 份堆肥和 2 份储水。")
	var active:String=news.public_note.get("plan","")
	for id:String in news.PROGRAMS:
		var spec:Array=news.PROGRAMS[id]
		var earned:bool=id in news.known
		var on:=t.amenity(id)
		var state:="已启用" if on else "待放置" if earned else "本周" if id==active else "未解锁"
		var line:HBoxContainer=h.inline_item(h.body,C.name_of(id)+"    "+state,spec[7],id,U.MINT if on else U.SOFT,76)
		var queued:=""
		for code:String in jobs.accepted:
			if jobs.accepted[code].get("plan","")==id:queued=code
		if earned:U.button(line,"去布置  %d 点"%C.DECOR[id],h.visit_ui.bind("decor",{"focus":id}),U.IRIS,128)
		elif queued!="":U.button(line,"查看进度",h.visit_ui.bind("request",{"code":queued}),U.IRIS,114)
		elif id==active:U.button(line,"查看周工程",h.visit_ui.bind("tasks",{"tab":2}),U.SUN,119)
		else:U.tag(line,spec[0],U.PAPER,U.MUTED)
	h.footer("田园装饰",h.visit_ui.bind("decor"),U.MINT)
	h.footer("公共工程",h.visit_ui.bind("tasks",{"tab":2}))

func _progress(data:Dictionary) -> void:
	var card:VBoxContainer=h.block(h.body,U.MINT if data.earned>=data.need else U.SOFT)
	var line:=U.row(card)
	U.label(line,data.goal,15,U.IRIS,true,true).clip_text=true
	U.tag(line,"%d / %d"%[data.earned,data.need],U.SUN if data.earned<data.need else U.MINT,U.INK,14)
	if data.earned>=data.need:
		U.label(card,"活动条件已达到，物资备齐后即可签收。",14,U.IRIS)
		return
	var who:String=data.who
	match data.activity:
		"shift":
			if who!="":
				var recipient:="安排"+C.name_of(who)+" · "+S.job_name(data.job)
				U.button(card,recipient,_assign_wish.bind(who,data.job),U.PAPER,0,38,15)
			else:
				var picks:=U.row(card,6)
				for job in data.jobs:U.grow(U.button(picks,"安排"+S.job_name(job),h.visit_ui.bind("staff",{"job":job}),U.PAPER))
			U.wrap(card,"从接单后新开工的班次开始计数。只有实际完工才能留下记录。",14,U.MUTED)
		"chat":
			if who!="":U.button(card,"和"+C.name_of(who)+"谈心",h.visit_ui.bind("bond",{"id":who}),U.PAPER)
			else:U.button(card,"到同学录邀请谈心",h.visit_ui.bind("pupils"),U.PAPER)
		"break":U.button(card,"找一位同学参加茶歇",h.visit_ui.bind("practicum",{"tab":1,"a":who}),U.PAPER)
		"meal":
			U.wrap(card,"在 22 时开饭，备好当晚餐食并让出勤的同学都吃饱。",14,U.MUTED)
			U.button(card,"去食堂",h.visit_ui.bind("kitchen"),U.PAPER)
		"harvest":U.button(card,"查看成熟地块",h.visit_ui.bind("field"),U.PAPER)
		"free":
			U.wrap(card,"休息班和没有排班的空档都算。工作失败或临时停工不计入。",14,U.MUTED)
			U.button(card,"为"+C.name_of(who)+"留一班休息",_assign_wish.bind(who,"rest"),U.PAPER)
