extends RefCounted
const C=preload("res://scripts/settlement/Charter.gd")
const Counter=preload("res://scripts/settlement/CounterOrders.gd")
const S=preload("res://scripts/settlement/School.gd")
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const T=preload("res://scripts/settlement/Town.gd")
const BG:=[U.MINT,U.SOFT,Color("#FAE5C5")]
var h
var t:T
var orders:Counter
var date:=0
var selected:=-1

func render(desk,opts:Dictionary) -> void:
	h=desk
	t=h.t
	orders=t.counter
	var active:=orders.booking(t,t.day)
	var nearest:int=t.day if active else S.next_slot(t).x
	if not active and Counter.M.held_on(nearest):nearest+=1
	date=clampi(opts.get("day",nearest),t.day,t.day+3)
	var receipts:bool=opts.get("tab",0)==1
	selected=clampi(opts.get("index",-1),-1,2)
	h.panel_page("河湾商廊　/　平日订单","交付 %d 单　·　累计 %d 点"%[orders.count,orders.revenue],866,692)
	for d in range(t.day,t.day+4):
		var text:String=["今天","明天","后天","三天后"][d-t.day]
		text+="   "+C.SEASONS[C.season(d)]+str((d-1)%14+1)+"日"
		h.tab(text,_go.bind(d),not receipts and d==date)
	h.tab("出货记录",_history,receipts)
	if receipts:_receipts()
	elif not t.active("market_hall"):
		h.inline_item(h.body,"先建好河湾商廊","赶集日摆摊成交，之后建好商廊，就能在平日让同学接单。三张订单中挑一张装箱，收工时结清。","market_hall",U.MINT,101)
		h.footer("商廊图纸",h.visit_ui.bind("build",{"focus":"market_hall"}))
	elif Counter.M.held_on(date):
		h.inline_item(h.body,"这天赶集","商廊要接待到访的客人，平日订单休一天。摊位上架后可以安排同学值摊。","counter_1",U.MINT,95)
		h.footer("查看下个平日",_go.bind(mini(t.day+3,date+1)),U.MINT).disabled=date==t.day+3
	elif orders.completed(date):
		_record(orders.records[0])
		h.paragraph("今天的货已经发走了。再看看接下来几天的采购单吧。")
		h.footer("收支明细",h.visit_ui.bind("ledger"),U.MINT)
	else:
		var ticket:=orders.booking(t,date)
		if ticket:_assigned(ticket)
		elif selected<0:_day()
		else:_staff()
	h.footer("河湾集市",h.visit_ui.bind("market",{},false),U.SOFT)

func _go(day:int,index:=-1) -> void:
	h.visit_ui("orders",{"day":day,"index":index},false)

func _history() -> void:
	h.visit_ui("orders",{"day":date,"tab":1},false)

func _day() -> void:
	var passed:=date<S.next_slot(t).x
	h.paragraph("今天两班已经开始了。换个日期安排下一单。" if passed else "每天选一单，占用一位同学的一个普通班。现在只预排，货物在开工时取出。")
	for i in 3:
		var quote:=orders.quote(t,date,i)
		var sub:String=C.pretty(quote.goods)+"　　"+quote.message
		var first:String=quote.goods.keys()[0]
		var title:String=Counter.KINDS[i]+"　·　参考收入 %d 点"%quote.amount
		var card:HBoxContainer=h.inline_item(h.body,title,sub,C.packaged(first),BG[i],79)
		U.button(card,"选择同学",_go.bind(date,i),U.IRIS,115).disabled=passed
	h.paragraph("先用低品级库存，预留量不动。缺货时按普通品估价，来不及补齐就整班休息。当天还没交付过，可再选空班。")
	h.paragraph("参考收入按当前库存与商贸 0 级估计。商贸每级加价 3 个百分点，集市声望达到 20 再加 4 个百分点。")
	h.footer("看收工预估",h.visit_ui.bind("outlook",{"day":date}),U.MINT)
	h.footer("查看班表",h.visit_ui.bind("staff",{"day":date}),U.SOFT)

func _staff() -> void:
	var quote:=orders.quote(t,date,selected)
	h.inline_item(h.body,Counter.KINDS[selected],C.pretty(quote.goods)+"　"+quote.message,C.packaged(quote.goods.keys()[0]),BG[selected],73)
	h.paragraph("点一个空班接单。金额按当前库存估计，开工时锁定品级和报价。若上班前缺货，整班改为休息。")
	for who:String in t.staff.roster:
		var bill:=orders.quote(t,date,selected,who)
		var card:=U.row(U.box(h.body,U.SOFT,11,7,11),10)
		h.portraits.add_card(card,who,50)
		var info:=U.col(card,3,true)
		info.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		U.label(info,C.name_of(who)+"   ·   商贸 %d 级"%t.staff.level(who,"商贸"),16,U.IRIS,true)
		U.label(info,"预计 %d 点　·　加价 %d%%"%[bill.amount,bill.extra],14,U.CINNAMON)
		for half in 2:
			var title:String="上午" if half==0 else "下午"
			var issue:=t.staff.review(t,who,date,half,{"job":"packing","index":selected},false)
			var reason:String=issue.message
			var color:=U.IRIS
			if issue.ok:
				var outlook:=t.staff.projection(t,who,date,half,issue.order)
				if outlook.note!="":reason=outlook.note
				elif outlook.after.z>=80 or outlook.after.y<=25:reason="预计过劳，建议留作休息。"
				else:
					title+="　体力 %d"%outlook.after.x
					if outlook.after.z>=60 or outlook.after.y<=40:color=U.SUN
			if reason!="":title+="　"+("已排班" if t.staff.entry(who,date,half) else "不可排")
			var btn:=U.button(card,title,_assign.bind(who,half),color,141,42,15)
			btn.disabled=reason!=""
			btn.tooltip_text=reason if reason!="" else "安排"+C.name_of(who)+"装箱，预计入账 %d 点。"%bill.amount
	h.footer("换一单",_go.bind(date),U.MINT)

func _assign(who:String,half:int) -> void:
	if h.handle(t.staff.assign(t,who,date,half,{"job":"packing","index":selected},false)):_go(date)

func _cancel() -> void:
	if h.handle(orders.cancel(t,date)):_go(date)

func _assigned(ticket:Dictionary) -> void:
	var bill:Dictionary=ticket.parcel if ticket.started else orders.quote(t,date,ticket.index,ticket.who)
	var state:="装箱中" if ticket.started else "已预排"
	var label:String="%s　·　%s　·　%s"%[C.name_of(ticket.who),S.slot_name(date,ticket.half),state]
	h.inline_item(h.body,Counter.KINDS[ticket.index]+"    /    "+label,C.pretty(bill.goods),"lesson_trade",U.MINT,96)
	if ticket.started:
		h.paragraph("已取货。%s 收工结算 %d 点。"%["12:00" if ticket.half==0 else "18:00",bill.amount],U.IRIS)
		h.paragraph("作物品级　"+_grades(bill))
	else:
		h.paragraph("预计入账 %d 点。%s"%[bill.amount,bill.message],U.IRIS if not bill.missing else U.DANGER)
		h.paragraph("装箱时优先使用普通品，不动预留量。开工前撤单不扣库存。")
		h.footer("撤下订单",_cancel,U.BLUSH)
	h.footer("收工预估",h.visit_ui.bind("outlook",{"day":date}),U.MINT)
	h.footer("查看班表",h.visit_ui.bind("staff",{"day":date}),U.SOFT)

func _grades(bill:Dictionary) -> String:
	var parts:=PackedStringArray()
	for crop in bill.lots:
		for i in 3:
			if bill.lots[crop][i]>0:parts.append(C.name_of(crop)+" · "+C.GRADES[i]+" ×%d"%bill.lots[crop][i])
	return "　".join(parts)

func _record(bill:Dictionary) -> void:
	var card:VBoxContainer=h.block(h.body,U.SOFT,12,9)
	var head:=U.row(card)
	U.label(head,S.slot_name(bill.day,bill.half),14,U.MUTED)
	U.label(head,Counter.KINDS[bill.index]+"　·　"+C.name_of(bill.who),17,U.IRIS,true,true)
	U.tag(head,"+%d 点"%bill.amount,U.SUN,U.CINNAMON)
	U.wrap(card,C.pretty(bill.goods)+"　　加价 %d%%"%bill.extra,15,U.INK)
	if bill.lots:U.wrap(card,_grades(bill),14,U.MUTED)

func _receipts() -> void:
	if not orders.records:
		h.inline_item(h.body,"还没有出货记录","同学收工后会自动结清货款，留下明细。","lesson_trade",U.MINT,86)
	else:
		h.paragraph("保留最近 %d 次装箱的品级、加价和收入。总单数与收入长期保留。"%Counter.KEEP)
		for row:Dictionary in orders.records:_record(row)
	h.footer("采购单",_go.bind(date),U.IRIS)
