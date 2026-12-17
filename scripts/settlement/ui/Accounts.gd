extends RefCounted

## A journal of settled days and today's open account. Point changes use the
## actual opening and closing balances, including temporarily held machine fees.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const Dots=preload("res://scripts/settlement/ui/PageDots.gd")
const METRICS:=["点数净变化","收成","幸福度","漏浇"]
const UNITS:=["点","份","","畦"]
var h
var t:Town
var chart:HBoxContainer
var details:VBoxContainer
var period:Label
var older:Button
var newer:Button
var dots:Dots
var metric:=0
var week:=0
var buttons:=[]
var days:=[]
var targets:Dictionary={}
var current_day:=0

func open(host,args:Dictionary) -> void:
	h=host
	t=h.t
	var tab:=clampi(int(args.get("tab",0)),0,2)
	h.panel_page("小镇账本","现有 %d 点"%t.points,856,676)
	for i in 3:
		h.tab(["今日","往日","数值影响"][i],h.visit_ui.bind("ledger",{"tab":i},false),i==tab)
	match tab:
		0:_today()
		1:_reports(args)
		2:_effects()
	h.footer("个人工作记录",h.visit_ui.bind("log"),U.SOFT)
	h.footer("前往祭坛",h.visit_ui.bind("altar"))

func _line(column:Node,caption:String,amount:String,ink:=U.INK) -> void:
	var r:=U.row(column,6)
	U.label(r,caption,15,U.MUTED,false,true)
	U.label(r,amount,16,ink,true)

func _column(parent:Node,tint:Color) -> VBoxContainer:
	var plate:=U.box(parent,tint,17,14,22)
	U.grow(plate)
	return U.col(plate,6)

func _overview(parent:Node,key:String,words:String,number:String) -> void:
	var strip:=U.row(parent,9,true)
	strip.add_child(h.miniatures.card(key,61,true))
	var detail:=U.col(strip,0,true)
	detail.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	U.label(detail,words,14,U.MUTED,true)
	var text:=U.label(detail,number,21,U.INK,true)
	text.add_theme_font_override("font",U.title_font())

func _today() -> void:
	var page:=t.ledger
	var daily:=U.row(U.box(h.body,U.CUSTARD,18,11,23),20)
	_overview(daily,"ui_coin","今日净变化","%+d 点"%(t.points-page.start))
	_overview(daily,"ui_basket","新收成","%d 份"%page.harvest)
	_overview(daily,"ui_supper","晚餐","%d / %d 锅"%[t.pots,t.required_meals()])
	var strips:=U.row(h.body,12)
	var sales:=_column(strips,U.MINT)
	U.label(sales,"点数收支",18,U.TIDE,true)
	_line(sales,"早晨结余",str(int(page.start)))
	_line(sales,"祭坛收入","+%d"%(page.income-page.market-page.get("wholesale",0)),U.TIDE)
	_line(sales,"集市与商廊","+%d"%(page.market+page.get("wholesale",0)),U.TIDE)
	_line(sales,"退还点数","+%d"%page.refund,U.TIDE)
	_line(sales,"种子支出","−%d"%page.seeds,U.DANGER)
	_line(sales,"建造与作业","−%d"%page.spent,U.DANGER)
	var pending:=int(t.points-(page.start+page.income+page.refund-page.seeds-page.spent))
	if pending!=0:_line(sales,"预扣与其他变动","%+d"%pending)
	U.line(sales,Color(U.TIDE,.22))
	_line(sales,"目前结余",str(t.points),U.TIDE)
	var labor:=_column(strips,U.SOFT)
	U.label(labor,"农田用水",18,U.IRIS,true)
	_line(labor,"老师手浇","%d 畦"%page.hand)
	_line(labor,"同学手浇","%d 畦"%page.student)
	_line(labor,"清晨降雨","%d 畦"%page.rain)
	_line(labor,"设备覆盖","%d 畦"%page.spray)
	_line(labor,"老师下田","%d 分钟"%page.teacher)
	_line(labor,"今日出勤","%d / %d 人"%[t.staff.workers_in(t.day).size(),t.staff_limit()])
	U.line(labor,Color(U.IRIS,.19))
	_line(labor,"仓库","%d / %d 份"%[t.farm.count(),t.capacity()],U.IRIS)
	if page.get("wholesale",0):U.button(h.body,"商廊订单　+%d 点　·　查看出货记录"%page.wholesale,h.visit_ui.bind("orders",{"tab":1}),U.MINT)
	if page.market:U.button(h.body,"集市收入　+%d 点　·　查看账单"%page.market,h.visit_ui.bind("market",{"tab":2}),U.MINT)
	if t.orchard.trees:
		h.inline_item(h.body,"果园  ·  摘果 %d 份"%page.fruit,"手浇 %d 株　雨水 %d 株　根滴管 %d 株"%[page.tree_water,page.tree_rain,page.drip],"sample_peach",U.BLUSH,54)
	if not page.crops.is_empty():h.paragraph("今日入仓　"+C.pretty(page.crops))
	if not page.affairs.is_empty():h.paragraph("镇上记事　"+"、".join(page.affairs))
	if not page.warnings.is_empty():
		h.section("需要留意")
		for detail in page.warnings:h.paragraph(detail,U.DANGER)
	if t.reports.is_empty():h.paragraph("午夜结账后，今天的记录会收进「往日」。")

func _reports(args:Dictionary) -> void:
	if t.reports.is_empty():
		h.inline_item(h.body,"还在第一天","明天清晨起，就能在这里逐日查看收成、用水、点数和幸福度。","ui_almanac",U.SOFT,132)
		return
	h.page_keys=key
	metric=clampi(args.get("metric",0),0,3)
	week=0
	current_day=args.get("date",t.reports.front().day)
	for i in t.reports.size():
		if t.reports[i].day==current_day:week=floori(i/7.);break
	buttons.clear()
	var legend:=U.row(h.body,9)
	for i in METRICS.size():
		var b:=U.button(legend,METRICS[i],_switch.bind(i),U.SOFT,0,37,15)
		U.grow(b)
		buttons.append(b)
	var header:=U.row(h.body,8)
	older=U.button(header,"‹  前七天",_shift.bind(1),U.SOFT,107,36,14)
	period=U.label(header,"",15,U.INK,true,true)
	period.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	dots=Dots.new()
	header.add_child(dots)
	dots.chosen.connect(_page)
	newer=U.button(header,"后七天  ›",_shift.bind(-1),U.SOFT,107,36,14)
	chart=U.row(h.body,8)
	chart.custom_minimum_size.y=182
	details=U.col(h.body,8)
	_switch(metric)

func _value(entry:Dictionary) -> int:
	match metric:
		0:return int(entry.end-entry.start)
		1:return int(entry.harvest)
		2:return int(entry.joy)
		_:return int(entry.get("missed",0))

func _pages() -> int:
	return ceili(t.reports.size()/7.)

func _page(i:int) -> void:
	week=_pages()-i-1
	current_day=t.reports[week*7].day
	_switch(metric)

func _shift(dx:int) -> void:
	_page(clampi(_pages()-week-1-dx,0,_pages()-1))

func _switch(index:int) -> void:
	metric=index
	h.here.args.metric=metric
	older.disabled=week==_pages()-1
	newer.disabled=week==0
	dots.setup(_pages(),_pages()-1-week)
	for i in buttons.size():
		U.paint(buttons[i],U.IRIS if i==metric else U.SOFT,15)
	U.remove_all(chart)
	targets.clear()
	days=t.reports.slice(week*7,mini(week*7+7,t.reports.size()))
	days.reverse()
	period.text=C.date(days.front().day)+"    –    "+C.date(days.back().day)
	var high:=100 if metric==2 else 1
	var low:=0
	for entry:Dictionary in days:
		high=maxi(high,_value(entry))
		low=mini(low,_value(entry))
	var scale:=99./(high-low)
	var origin:=34.+high*scale
	for entry:Dictionary in days:
		var value:=_value(entry)
		var date:="%s %d 日"%[C.SEASONS[C.season(entry.day)],(int(entry.day)-1)%14+1]
		var button:=U.hit(chart,date,_select.bind(entry.day),98,182,20,.032)
		U.grow(button)
		var bg:=U.shape(button,U.SOFT,18)
		targets[entry.day]=bg
		var baseline:=U.shape(button,Color(U.MUTED,.275),0)
		baseline.anchor_bottom=0.
		baseline.offset_left=6
		baseline.offset_right=-6
		baseline.offset_top=origin
		baseline.offset_bottom=origin+2
		var tint:=U.TIDE if metric!=3 and value>=0 else U.DANGER
		var length:=maxf(2.,absf(value)*scale)
		var graph:=U.shape(button,tint if value!=0 else U.MUTED,9)
		U.place(graph,.5,.0,-17,origin-length if value>=0 else origin,34,length)
		var label:=U.centered(button,"%+d"%value if metric==0 else str(value),15,tint)
		U.place(label,.5,.0,-45,origin-length-27 if value>=0 else origin+length,90,25)
		var stamp:=U.centered(button,date,14,U.INK)
		U.place(stamp,.5,1.,-46,-30,92,23)
		button.tooltip_text=C.date(entry.day)+"　"+METRICS[metric]+" "+str(value)+UNITS[metric]
		button.focus_entered.connect(_select.bind(entry.day))
	_select(current_day if current_day in targets else days.back().day)

func _select(d:int) -> void:
	current_day=d
	h.here.args.date=d
	U.remove_all(details)
	for entry:Dictionary in days:
		var selected:bool=int(entry.day)==d
		var skin:=U.frame(U.LILAC if selected else U.SOFT,0,0,20,U.IRIS if selected else U.VOID)
		if selected:skin.set_border_width_all(2)
		targets[entry.day].add_theme_stylebox_override("panel",skin)
		if not selected:continue
		var card:=U.col(U.box(details,U.SOFT,17,10,20),6)
		var title:=U.row(card,10)
		if entry.get("weather","") in C.WEATHER:title.add_child(h.miniatures.card("ui_"+entry.weather,42,true))
		U.label(title,C.date(d)+"　"+C.WEATHER.get(entry.get("weather",""),""),17,U.INK,true,true)
		U.tag(title,"结余 %d 点　净变化 %+d"%[entry.end,entry.end-entry.start],U.PAPER,U.IRIS,15)
		U.tag(title,"幸福 %d"%entry.joy,U.CUSTARD,U.CINNAMON,15)
		U.wrap(card,"收成 %d 份　手浇 %d 畦　喷灌 %d 畦　雨水 %d 畦　漏浇 %d 畦"%[entry.harvest,entry.hand+entry.student,entry.spray,entry.rain,entry.missed],15,U.INK)
		if not entry.supper.is_empty():U.wrap(card,entry.supper,14)
		if not entry.get("warnings",[]).is_empty():U.wrap(card,"　".join(entry.warnings),14,U.DANGER)

func key(code:int) -> bool:
	match code:
		KEY_LEFT,KEY_RIGHT:
			var next:=current_day+(1 if code==KEY_RIGHT else -1)
			if next in targets:_select(next)
			elif next<current_day and not older.disabled:_shift(1)
			elif next>current_day and not newer.disabled:
				_shift(-1)
				_select(days.front().day)
		KEY_PAGEUP:_shift(1)
		KEY_PAGEDOWN:_shift(-1)
		_:return false
	return true

func _effects() -> void:
	var pair:=U.row(h.body,11)
	_scale_card(pair,"ui_rosette","幸福度",t.joy,U.BLUSH,U.DANGER,[
		[60,"清晨达到，今日祭坛加价 10%"],[70,"集市顾客多要一份"],[75,"达到会堂的幸福要求"],[90,"可选特别庆典"]])
	_scale_card(pair,"ui_cottage","建设值",t.score,U.LILAC,U.IRIS,[
		[10,"达到引水井的建设要求"],[50,"同时接两项公共工程"],[72,"达到会堂的建设要求"]])
	h.paragraph("今日祭坛"+("已享受幸福加成。" if t.farm.bonus_today else "未享受幸福加成。")+"幸福按清晨结算。核心建筑首次建成才增加建设值，搬迁会保留进度。")
	var jobs:HBoxContainer=h.inline_item(h.body,"出勤 %d / %d 人　·　备餐 %d / %d 锅"%[t.staff.workers_in(t.day).size(),t.staff_limit(),t.pots,t.required_meals()],"每四人一锅。建造和扩建宿舍能提高出勤上限。出海的同学已经带了口粮。","ui_supper",U.CUSTARD,67)
	U.button(jobs,"备晚餐",h.visit_ui.bind("kitchen"),U.PAPER,99,41)
	var staff:HBoxContainer=h.inline_item(h.body,"工作负荷","心情降到 40 或压力升到 60 就会预警。轮休、吃饭和聚会都能帮助恢复。","ui_students",U.SOFT,67)
	U.button(staff,"看班表",h.visit_ui.bind("staff",{"visible":2}),U.PAPER,99,41)
	var field:HBoxContainer=h.inline_item(h.body,"仓库　%d / %d 份"%[t.farm.count(),t.capacity()],"满仓时自动收成留在田里。手动收获可用应急箱，记得及时清仓。","ui_basket",U.MINT,67)
	U.button(field,"看库存",h.visit_ui.bind("altar"),U.PAPER,99,41)

func _scale_card(parent:Node,id:String,txt:String,value:int,fill:Color,color:Color,list:Array) -> void:
	var column:=_column(parent,fill)
	var heading:=U.row(column,10)
	heading.add_child(h.miniatures.card(id,54,true))
	U.label(heading,txt,18,U.INK,true,true)
	U.label(heading,str(value),26,color,true).add_theme_font_override("font",U.numbers())
	var progress:=U.track(column,value,100,color,0,9,Color(U.CLOUD,.76))
	progress.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for entry in list:
		var line:=U.row(column,9)
		var enough:=value>=int(entry[0])
		U.tag(line,str(entry[0]),color if enough else U.PAPER,U.CLOUD if enough else U.INK,14)
		U.label(line,entry[1],14,U.INK,true,true)
		U.label(line,"达到" if enough else "差 "+str(entry[0]-value),14,color,true)
