extends RefCounted
const C=preload("res://scripts/settlement/Charter.gd")
const M=preload("res://scripts/settlement/Market.gd")
const T=preload("res://scripts/settlement/Town.gd")
const U=preload("res://scripts/settlement/ui/Breeze.gd")
var h
var t:T
var m:M
var today:=0
var standby:=""
var tab:=0
var args:Dictionary
var shelf:=0
var pick:=""
var tier:=1
var grade:=0
var n:=0

func render(desk,page:String,opts:Dictionary) -> void:
	h=desk
	t=h.t
	m=t.market
	args=opts
	today=M.upcoming(t)
	standby=m.planned_clerk(t)
	if page=="market_stock":
		_stock()
		return
	tab=clampi(int(opts.get("tab",0)),0,3)
	var head:String=("累计 %d 场成交"%m.attended if tab==2 else C.date(today))+"　·　声望 %d"%m.reputation
	h.panel_page("河湾集市",head,878,691)
	var names:=["本周采购","摊位 %d / %d"%[m.stalls.size(),M.capacity(t)],"收摊账单","经营说明"]
	for i in names.size():h.tab(names[i],h.visit_ui.bind("market",{"tab":i},false),i==tab)
	if not t.achieved("kitchen"):
		h.inline_item(h.body,"集市在每周第六天开放","先修好露天食堂，收到各班的第一批采购单。开市前备货，14 时到 18 时可以自己看摊或安排同学值班。","market_hall",U.MINT,113)
		h.footer("去建食堂",h.visit_ui.bind("build",{"focus":"kitchen"}))
		return
	match tab:
		0:_orders()
		1:_booths()
		2:_report()
		3:_learn()
	if t.active("market_hall"):h.footer("平日订单",h.visit_ui.bind("orders"),U.SUN)
	else:h.footer("商廊图纸",h.visit_ui.bind("build",{"focus":"market_hall"}),U.SOFT)
	if today<=t.day+3 and (today>t.day or t.minute<840.):
		h.footer("安排值摊" if standby=="" else "调整值摊",h.visit_ui.bind("staff",{"job":"vendor","day":today}),U.MINT)
	if M.held_on(t.day) and t.minute<840.:
		h.footer("快进到 14 时",h.advance_to.bind(840),U.SUN)
	h.footer("进入集市" if M.open(t) else "预览摊位",h.open_stalls)

func _orders() -> void:
	var forecast:=m.forecast(t)
	var forecast_title:="按现有货品，余下 %d 轮可收入 %d 点"%[forecast.rounds.size(),forecast.income]
	if not forecast.rounds:forecast_title="五轮采购已结束，18 时自动退回余货"
	var status:=C.name_of(standby)+"值摊" if standby!="" else "没有排值摊班，需要老师亲自接待"
	var context:=status+"。优先按首选品成交，同类按总价择优。"
	if not forecast.in_range:context+="天气未报，暂按晴天估价。"
	var lead:HBoxContainer=h.inline_item(h.body,forecast_title,context,"counter_1",U.MINT,74)
	U.button(lead,"去摆货",h.visit_ui.bind("market",{"tab":1},false),U.IRIS,83)
	var needs:=M.demands(t,today)
	for row:Dictionary in needs:
		var plan:Dictionary={}
		for entry:Dictionary in forecast.rounds:
			if entry.request.code==row.code:plan=entry.offer;break
		var detail:="首选 "+C.name_of(row.choices[0])+"　·　替代 "+C.name_of(row.choices[1])+"、"+C.name_of(row.choices[2])
		var expectation:="常购 %d 份　·　预算 %s 起"%[row.count,M.TONES[row.budget]]
		if row.grade:expectation+="　·　鲜货需优良以上"
		if row.extra or row.loyal:expectation+="　·　回头客"
		var line:HBoxContainer=h.inline_item(h.body,C.clock(row.hour)+"   "+row.title,detail+"\n"+expectation,C.packaged(row.choices[0]),U.MINT if plan.get("ok",false) else U.SOFT,66)
		if plan.is_empty():
			var record:Dictionary={}
			if m.date==today:
				for v:Dictionary in m.receipts:
					if v.code==row.code:record=v;break
			U.tag(line,"已收 %d 点"%record.amount if record.get("ok",false) else "已过",U.PAPER,U.IRIS)
		elif plan.ok:
			var sales:=U.col(line,3)
			U.label(sales,"第 %d 摊   +%d 点"%[plan.slot+1,plan.amount],15,U.IRIS,true)
			U.label(sales,C.name_of(plan.id)+" ×"+str(plan.n),14,U.MUTED)
		else:
			var prompt:=U.button(line,"选货",_suggest.bind(row),U.PAPER,88)
			prompt.tooltip_text=plan.message
	h.paragraph("每季第 6、13 日开市。商贸、幸福、品质、风雨和定价都会影响实际成交。")

func _suggest(request:Dictionary) -> void:
	var i:=0
	while i<M.capacity(t) and str(i) in m.stalls:i+=1
	if i==M.capacity(t):
		h.visit_ui("market",{"tab":1},false)
		h.toast("摊位已满，可先收回一批货物。")
		return
	for id:String in request.choices:
		for q in [0,1,2]:
			if M.food(id) and q<request.grade:continue
			if M.count(t,id,q)<=0:continue
			var policy:=mini(2,int(request.budget)+int(id==request.choices[0])+int(q==2))
			h.visit_ui("market_stock",{"slot":i,"id":id,"grade":q,"n":request.count,"tier":policy})
			return
	h.visit_ui("market_stock",{"slot":i})

func _booths() -> void:
	h.paragraph("上架立即取出库存，每摊最多摆 8 份。预留的粮食不摆摊。想换品种或品质，可先收回。")
	for i in M.capacity(t):
		var lot:Dictionary=m.stalls.get(str(i),{})
		var shelf_line:=U.row(U.box(h.body,U.MINT if lot else U.SOFT,13,11,14),10)
		var name:="第 %d 摊"%(i+1)
		shelf_line.add_child(h._preview(C.packaged(lot.id) if lot else "counter_"+str(i),72))
		var notes:=U.col(shelf_line,5,true)
		if lot:
			var label:String=C.GRADES[lot.grade] if M.food(lot.id) else "果坊成品"
			U.label(notes,name+"　·　"+C.name_of(lot.id)+" ×%d"%lot.n,17,U.IRIS,true)
			U.label(notes,label+"    %d 点 / 份"%M.price(lot.id,lot.grade,lot.tier),15,U.INK)
			for x in 3:
				U.button(shelf_line,M.TONES[x],_price.bind(i,x),U.IRIS if lot.tier==x else U.PAPER,58,36,14)
			U.button(shelf_line,"收回",_take.bind(i),U.BLUSH,71,37)
		else:
			U.label(notes,name+"　·　空摊",17,U.IRIS,true)
			U.wrap(notes,"可上架田间作物、鲜果和果坊成品。",14,U.MUTED)
		U.button(shelf_line,"补货" if lot else "上架",h.visit_ui.bind("market_stock",{"slot":i}),U.IRIS if not lot else U.PAPER,79).disabled=lot.get("n",0)>=M.STOCK_MAX
	if M.capacity(t)==3:
		h.paragraph("建成商廊后多出一摊，也有了挡风遮雨的地方。")
	U.button(h.body,"按这批货估算成交",h.visit_ui.bind("market",{"tab":0},false),U.IRIS,0,43)

func _price(index:int,price:int) -> void:
	if h.handle(m.change_price(t,index,price)):h._save_now();h.redraw()

func _take(index:int) -> void:
	if h.handle(m.take_back(t,index)):h._save_now();h.redraw()

func _report() -> void:
	var entries:=m.history.duplicate()
	if m.date==t.day and M.open(t):entries.push_front({"day":t.day,"income":m.profit,"sales":m.success,"sold":m.sold,"left":0,"joy":0,"receipts":m.receipts,"live":true})
	if entries.is_empty():
		h.inline_item(h.body,"还没有账单","每次赶集后，账单会记下各轮采购人、实际售价、退货数量和幸福变化。","grain_scale",U.MINT,81)
		return
	var active:=clampi(int(args.get("record",0)),0,entries.size()-1)
	var nav:=U.row(h.body)
	U.button(nav,"‹  较新",h.visit_ui.bind("market",{"tab":2,"record":active-1},false),U.SOFT,96).disabled=active==0
	U.grow(U.label(nav,C.date(entries[active].day)+"　·　市场声望 %d"%m.reputation,17,U.IRIS,true)).horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	U.button(nav,"较早  ›",h.visit_ui.bind("market",{"tab":2,"record":active+1},false),U.SOFT,96).disabled=active>=entries.size()-1
	var day:Dictionary=entries[active]
	var label:="还在营业，18 时收摊" if day.get("live",false) else "余货 %d 份送回，幸福 +%d。"%[day.left,day.joy]
	h.inline_item(h.body,"售出 %d 份　·　%d 轮成交　·　收入 %d 点"%[day.sold,day.sales,day.income],label,"market_hall",U.MINT,68)
	for report:Dictionary in day.receipts:
		var who:String=C.name_of(report.who) if report.served else "无人值摊"
		var detail:String=C.clock(report.at)+"　"+M.GROUPS[report.code]+"　·　"+who
		var msg:String=report.message
		if report.ok:msg+="　·　"+M.TONES[report.tier]+"　·　第 %d 摊"%(report.slot+1)
		h.inline_item(h.body,detail,msg,C.packaged(report.id) if report.ok else "duty_book",U.MINT if report.ok else U.SOFT,47)

func _learn() -> void:
	h.section("声望 %d　·　回头客"%m.reputation)
	h.paragraph("每轮成交积 1 点声望，售出首选品再加 1 点。新加成从下一场开始，已经算进采购单。")
	for row in M.LEVELS:
		var ready:bool=m.reputation>=row[0]
		var line:=U.row(U.box(h.body,U.MINT if ready else U.SOFT,12,8,12),9)
		U.size_of(U.label(line,row[1],15,U.IRIS,true),99)
		U.grow(U.wrap(line,row[2],15,U.INK))
		U.tag(line,"已达成" if ready else "%d / %d"%[m.reputation,row[0]],U.PAPER,U.IRIS)
	h.section("摆摊办法")
	for row in [
		["备摊","每季第 6、13 日下午开市。可提前一周备货。每个摊位装一种同品质货品，18 时退回未售库存。","counter_0"],
		["轮流接待","14 时开市，每隔 40 分钟一轮，最后一轮在 17 时 20 分。老师在现场点击成交会推进时间。手头有事时，提前给同学排下午值摊班，她能自动接待。","duty_book"],
		["怎么定价","平价多卖一份。精选和珍藏分别多收基础价的 25%、50%。品质每级再加 16%。买家对首选品、特优鲜货各多接受一档报价。","grain_scale"],
		["熟手的优势","值摊的同学达到商贸 2 级时，有机会多谈一档售价。4 级起每轮多售一份。值摊也计入出勤、疲劳和晚饭。","study_desk"],
		["好天气和好心情","幸福到 70，来客每轮多买一份。风雨和雪天会少买一份，商廊能抵消。成交三轮幸福加一，五轮再加一。","market_hall"]
	]:h.inline_item(h.body,row[0],row[1],row[2],U.SOFT,71)

func _stock() -> void:
	shelf=clampi(int(args.get("slot",0)),0,M.capacity(t)-1)
	var lot:Dictionary=m.stalls.get(str(shelf),{})
	var offers:=[]
	for item:String in C.CROPS.keys()+C.FRUIT.keys()+M.RECIPES:
		if not lot.is_empty() and lot.id!=item:continue
		if t.available(item)>0:offers.append(item)
	h.panel_page("第 %d 摊　·　"%[shelf+1]+("补货" if lot else "挑选货物"),C.date(today),808,664)
	if not offers or lot.get("n",0)>=M.STOCK_MAX:
		var reason:="相同品种没有余货。收回原有货品后，可以换一种。" if lot else "暂时没有可用的货。可以先收田、去果坊加工，或调整预留。"
		h.inline_item(h.body,"没有可上架的货品",reason,"counter_"+str(shelf),U.SOFT,107)
		h.footer("回到集市",h.back,U.MINT)
		h.footer("去看库存",h.visit_ui.bind("altar"))
		return
	pick=args.get("id",offers[0])
	if not pick in offers:pick=offers.front()
	tier=clampi(int(args.get("tier",lot.get("tier",1))),0,2)
	grade=clampi(int(args.get("grade",lot.get("grade",0))),0,2)
	if lot:grade=lot.grade
	if not M.food(pick):grade=0
	if not lot and M.count(t,pick,grade)==0:
		for k in 3:
			if M.count(t,pick,k)>0:grade=k;break
	var remaining:=M.STOCK_MAX-int(lot.get("n",0))
	var capacity:=mini(M.count(t,pick,grade),remaining)
	n=clampi(int(args.get("n",mini(4,capacity))),1,maxi(1,capacity))
	if not lot:
		var grid:=GridContainer.new()
		grid.columns=4
		grid.add_theme_constant_override("h_separation",6)
		grid.add_theme_constant_override("v_separation",5)
		h.body.add_child(grid)
		for code:String in offers:
			var btn:=U.button(grid,C.name_of(code)+" ×"+str(t.available(code)),_change.bind({"id":code,"grade":0,"n":4}),U.IRIS if code==pick else U.SOFT,147,36,14)
			U.grow(btn)
	var intro:HBoxContainer=h.inline_item(h.body,C.name_of(pick)+"　·　还能摆 %d 份"%remaining,
		"当前可用 %d 份，预留 %d 份。每摊只放一个品质。"%[t.available(pick),t.farm.reserves[pick]] if M.food(pick) else "成品会从果坊存货中取用。",C.packaged(pick),U.MINT,72)
	if M.food(pick):
		var weights:=U.row(h.body)
		U.size_of(U.label(weights,"品质",15,U.IRIS,true),72)
		for q in 3:
			var have:=M.count(t,pick,q)
			var btn:=U.button(weights,C.GRADES[q]+"  ×"+str(have),_change.bind({"grade":q}),U.IRIS if grade==q else U.SOFT,90)
			U.grow(btn)
			btn.disabled=have<=0 or not lot.is_empty() and lot.grade!=q
	var pricing:=U.row(h.body)
	U.size_of(U.label(pricing,"单价",15,U.IRIS,true),72)
	for i in 3:
		var label:String=M.TONES[i]+"　%d 点"%M.price(pick,grade,i)
		U.grow(U.button(pricing,label,_change.bind({"tier":i}),U.IRIS if i==tier else U.SOFT,95))
	var count:=U.row(h.body)
	U.size_of(U.label(count,"数量",15,U.IRIS,true),72)
	for units in range(1,9):
		U.grow(U.button(count,str(units),_change.bind({"n":units}),U.SUN if units==n else U.SOFT,44)).disabled=units>capacity
	if not capacity:h.paragraph("这一档没有余货，先收回原来的货物才能改换品质。",U.CINNAMON)
	else:
		var figure:=M.price(pick,grade,tier)*(n+int(lot.get("n",0)))
		h.paragraph("该摊全部卖出可得 %d 点。补货时，摊上已有的货物也会改为这个价格。"%figure,U.IRIS)
		if pick in C.CROPS:
			var supper:=t.supper_after_sale(pick,n)
			if supper.risk:h.paragraph("上架后，备齐普通晚餐还缺 %d 份同种粮食。"%supper.missing,U.CINNAMON)
	h.footer("取消",h.back,U.SOFT)
	h.footer("上架 %d 份"%n,_confirm,U.IRIS).disabled=capacity<1

func _change(changes:Dictionary) -> void:
	var next:={"slot":shelf,"id":pick,"tier":tier,"n":n,"grade":grade,"dock":args.get("dock",false)}
	next.merge(changes,true)
	h.visit_ui("market_stock",next,false)

func _confirm() -> void:
	if not h.handle(m.consign(t,shelf,pick,n,grade,tier)):return
	h._save_now()
	if args.get("dock",false):
		h.back()
		h.open_stalls(shelf)
	elif h.history and h.history.back().page=="market":h.back()
	else:h.visit_ui("market",{"tab":1},false)
