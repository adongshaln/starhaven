extends RefCounted

## Both ends of the day use the same field addresses. Nothing here advances a
## clock or accepts an order until the player chooses the explicit sleep action.
const HealthPanel=preload("res://scripts/settlement/ui/HealthPanel.gd")
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const F=preload("res://scripts/settlement/Fields.gd")
const Fields=preload("res://scripts/settlement/ui/FieldBook.gd")
const Steps=preload("res://scripts/settlement/FirstSteps.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const SKY:={"rainy":Color("#D7EDF8"),"sunny":U.CUSTARD,"sakura":U.BLUSH,"cloudy":U.SOFT,"snow":Color("#DFEFFF"),"wind":U.MINT}
var t:Town
var h
var ripe:Array=[]
var dry:Array=[]
var vacant:Array=[]
var normals:Array=[]
var due:Array=[]

func _read(host) -> void:
	h=host
	t=h.t
	ripe.clear()
	dry.clear()
	vacant.clear()
	normals.clear()
	due.clear()
	for id:String in t.farm.plots:
		var field:Dictionary=t.farm.plots[id]
		if field.locked:continue
		if field.ready:ripe.append(id)
		elif Fields.dry(field):
			dry.append(id)
			if field.trial<0:normals.append(id)
		elif field.crop=="":vacant.append(id)
	for code:String in t.tasks.accepted:
		var item:Dictionary=t.tasks.accepted[code]
		if item.until>0 and item.until<=t.day and t.minute<1320:due.append(code)

func _field(list:Array) -> Dictionary:
	if list.is_empty():return {}
	for id:String in list:
		var field:Dictionary=t.farm.plots[id]
		if not t.staff.field_locked(id) and (field.group!="glass" or t.active("glasshouse")):return {"id":id}
	return {"id":list.front()}

func _crop_line(list:Array) -> String:
	var groups:={}
	for id:String in list:
		var crop:String=t.farm.plots[id].crop
		groups[crop]=int(groups.get(crop,0))+1
	var keys:=groups.keys()
	keys.sort_custom(func(a,b):return groups[a]>groups[b])
	var parts:=PackedStringArray()
	for id:String in keys.slice(0,2):parts.append(C.name_of(id)+" "+str(groups[id]))
	return "　".join(parts)+(" 等" if groups.size()>2 else "")

func _tile(parent:Node,word:String,number:String,sub:String,art:String,action:Callable,bg:Color,ink:Color) -> Button:
	var btn:=U.hit(parent,word+" "+number,action,0,114,22,.021)
	U.grow(btn)
	U.shape(btn,bg,22)
	var icon:TextureRect=h.miniatures.card(art,74,true)
	btn.add_child(icon)
	U.place(icon,0.,0.,9,5,74,74)
	var nameplate:=U.label(btn,word+"  ›",15,ink,true)
	U.place(nameplate,0.,0.,85,12,121,26)
	var amount:=U.label(btn,number,21,U.INK,true)
	U.place(amount,0.,0.,85,39,127,33)
	var caption:=U.centered(btn,sub,14,ink)
	caption.anchor_top=1.
	caption.offset_top=-35
	caption.offset_bottom=-9
	caption.clip_text=true
	caption.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	btn.tooltip_text=word+"　"+number+"　"+sub
	return btn

func _entry(parent:Node,asset:String,title:String,copy:String,action:String,to:Callable,tint:=U.SOFT,ink:=U.INK) -> void:
	var line:=U.row(U.box(parent,tint,12,7,20),9)
	line.add_child(h.miniatures.card(asset,54,true))
	var words:=U.col(line,2,true)
	words.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var heading:=U.label(words,title,16,ink,true)
	heading.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	U.wrap(words,copy,14,U.MUTED)
	if to.is_valid():U.button(line,action,to,U.PAPER,93,39,14)

func _forecast(parent:Node,first:int) -> void:
	var today:=t.weather
	var tomorrow:=t.forecast(first+1)
	var card:=U.row(U.box(parent,SKY.get(today,U.SOFT),14,6,24),13)
	card.add_child(h.miniatures.card("ui_"+today,86,true))
	var words:=U.col(card,2,true)
	words.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	U.label(words,C.date(first)+"　"+C.WEATHER[today],21,U.INK,true)
	U.label(words,"晨雨浇了 %d 畦　·　喷灌浇了 %d 畦"%[t.ledger.rain,t.ledger.spray],15,U.MUTED)
	var next:=U.row(U.box(card,Color(U.PAPER,.78),12,2,22),5)
	next.add_child(h.miniatures.card("ui_"+tomorrow,48,true))
	U.label(next,"明日　"+C.WEATHER[tomorrow],15,U.INK,true)
	U.button(card,"群岛历",h.visit_ui.bind("calendar"),U.PAPER,90)

func morning(host) -> void:
	_read(host)
	var reminders:=int(not t.staff.strike.is_empty() or not t.staff.requests.is_empty())+int(not due.is_empty())+int(not t.orchard.trees.is_empty())
	reminders+=int(not t.sea.trip.is_empty() and t.sea.trip.start==t.day)+int(t.market.held_on(t.day) and t.achieved("kitchen"))
	reminders+=int(t.day%14 in [0,8,12,13] or t.day%14==1 and not t.fairs.closing.is_empty())
	h.panel_page("河湾晨报","第 %d 期　·　早安，老师"%t.day,933,572+mini(2,maxi(0,reminders-2))*50)
	_forecast(h.body,t.day)
	var cards:=U.row(h.body,9)
	var mark:=t.farm.preferred
	var remain:=maxi(0,12-int(t.farm.sold.get(mark,0)))
	var quote:="前 %d 份加价 25%%"%remain if remain else "今日偏好额度已用完"
	if t.farm.bonus_today:quote="偏好 +25% · 幸福 +10%" if remain else "幸福加价 10%"
	_tile(cards,"祭坛偏好",C.name_of(mark),quote,"sample_"+mark,h.visit_ui.bind("altar",{"selected":mark}),U.CUSTARD,U.CINNAMON)
	var ripe_note:=_crop_line(ripe) if ripe else "空畦 %d　·　去选种"%vacant.size()
	var harvest:Callable=h.visit_ui.bind("field",_field(ripe)) if ripe else h.visit_ui.bind("seeds")
	_tile(cards,"可以收获","%d 畦"%ripe.size(),ripe_note,"ui_basket",harvest,U.MINT,U.TIDE)
	var thirsty:=not dry.is_empty()
	_tile(cards,"需要浇水" if thirsty else "田间水分","%d 畦"%dry.size() if thirsty else "无须浇水",_crop_line(dry) if thirsty else "查看水利与喷头","ui_can",h.visit_ui.bind("field",_field(dry)) if thirsty else h.visit_ui.bind("irrigation"),U.BLUSH if thirsty else U.SOFT,U.DANGER if thirsty else U.IRIS)
	var shift:="%d / %d 人"%[t.staff.workers_in(t.day).size(),t.staff_limit()]
	var alerts:=t.staff.requests.size()
	_tile(cards,"今日出勤",shift,"%d 人希望调班"%alerts if alerts else "看看今天的轮值","ui_register",h.visit_ui.bind("staff"),U.LILAC,U.IRIS)
	var page:=U.row(h.body,13)
	var news:=U.col(page,8,true)
	news.size_flags_stretch_ratio=1.57
	var headline:=U.row(news)
	U.label(headline,"今天别忘了",18,U.INK,true,true)
	if not t.staff.strike.is_empty():
		_entry(news,"class_keepsake","长桌会议","有同学停工了，先听听大家的想法。","查看安排",h.visit_ui.bind("staff"),U.BLUSH,U.DANGER)
	elif alerts:
		var names:=PackedStringArray()
		for id in t.staff.requests:names.append(C.name_of(id))
		_entry(news,"ui_letter","想换个班次","、".join(names),"调整班表",h.visit_ui.bind("staff"),U.BLUSH,U.DANGER)
	var tip:=Steps.week_tip(t)
	var health:=HealthPanel.warning(t)
	if health:
		_entry(news,"infirmary",HealthPanel.Text.get_text("sleep.report_title"),health.text,"分配住房",h.visit_ui.bind("city",{"tab":2}),U.BLUSH if health.sick else U.CUSTARD,U.INK)
		if tip and tip.action=="staff" and tip.args.get("job")=="construct" and health.sick<t.staff.roster.size():
			_entry(news,tip.icon,tip.title,tip.text,"前往",h.visit_ui.bind(tip.action,tip.args),U.MINT,U.TIDE)
	elif tip:
		_entry(news,tip.icon,tip.title,tip.text,"前往",h.visit_ui.bind(tip.action,tip.args),U.MINT,U.TIDE)
	if not t.sea.trip.is_empty() and t.sea.trip.start==t.day:
		_entry(news,"ui_boat","08:00　码头发船","目的地　"+t.sea.location(t.sea.trip.target).name,"查航次",h.visit_ui.bind("sea"),U.SOFT)
	if t.market.held_on(t.day) and t.achieved("kitchen"):
		_entry(news,"market_hall","14:00　河湾开市","已摆 %d 摊，今天有新的采购单。"%t.market.stalls.size(),"看采购单",h.visit_ui.bind("market"),U.CUSTARD,U.CINNAMON)
	_deadlines(news)
	_festival(news)
	if t.orchard.trees:
		var fruit:=t.orchard.stats(t)
		_entry(news,"sample_peach","果园有 %d 份可采"%fruit.fruit,"滴灌 %d 株　·　缺水 %d 株"%[t.ledger.drip,fruit.dry],"去巡园",h.visit_ui.bind("grove"),U.MINT,U.TIDE)
	if news.get_child_count()==1:
		var goal:=t.tasks.goal(t)
		var guidance:Dictionary=Steps.advice(t) if t.guided else {}
		_entry(news,"ui_pin",guidance.get("title",goal[0]),guidance.get("text",goal[1]),"阶段目标",h.visit_ui.bind("tasks",{"tab":0}),U.MINT,U.TIDE)
		if ripe or dry:
			var id:String=_field(ripe if ripe else dry).id
			var name:=t.farm.field_name(id)
			_entry(news,"sample_"+str(t.farm.plots[id].crop),name,C.name_of(t.farm.plots[id].crop)+("可以收获了。" if ripe else "需要在 18 点前浇水。"),"看这畦",h.visit_ui.bind("field",{"id":id}),U.CUSTARD,U.CINNAMON)
	_yesterday(page)
	h.footer("去田边",h.close,U.SOFT)
	h.footer("查看委托",h.visit_ui.bind("tasks",{"tab":3 if not due.is_empty() else 1}),U.SOFT)
	h.footer("安排班表",h.visit_ui.bind("staff"))

func _yesterday(parent:Node) -> void:
	var col:=U.col(U.grow(U.box(parent,U.SOFT,16,8,21)),5)
	var head:=U.row(col,6)
	head.add_child(h.miniatures.card("ui_journal",42,true))
	U.label(head,"昨天的小镇" if t.reports else "小镇第一天",17,U.INK,true,true)
	U.button(head,"账本",h.visit_ui.bind("ledger",{"tab":1 if t.reports else 0}),U.PAPER,71,34,14)
	if not t.reports:
		U.wrap(col,"把第一份收获带到星穗祭坛，换回建设小镇的点数。")
		return
	var report:Dictionary=t.reports.front()
	var joy:=int(report.get("joy",t.joy))
	var gain:=int(report.end-report.start)
	for pair:Array in [["收入","+%d 点"%report.income],["点数变化","%+d 点"%gain],["收成","%d 份"%report.harvest],["幸福度","%d　(%+d)"%[joy,joy-int(report.start_joy)]]]:
		var line:=U.row(col)
		U.label(line,pair[0],14,U.MUTED,false,true)
		U.label(line,pair[1],15,U.TIDE if pair[0]!="点数变化" or gain>=0 else U.DANGER,true)
	U.line(col)
	if t.city.last.get("day",-1)==report.day and (t.city.last.housed>0 or t.city.last.guests>0 or -1 in t.city.last.rest.values()):
		U.button(col,"镇务　安居 %d/%d　休闲 %d 人"%[t.city.last.housed,t.city.last.total,t.city.last.guests],h.visit_ui.bind("city"),U.MINT,0,35,14)
	if report.supper!="":U.wrap(col,report.supper,14,U.INK)
	if report.missed>0:U.wrap(col,"昨晚有 %d 畦漏浇，生长推迟一天。"%report.missed,14,U.DANGER)

func _deadlines(parent:Node) -> void:
	if due.is_empty():return
	var code:String=due.front()
	var title:String=t.tasks.accepted[code].title
	_entry(parent,"ui_letter","22:00　%d 份委托到期"%due.size(),"「"+title+"」"+("等，趁晚饭前看看。" if due.size()>1 else "，趁晚饭前看看。"),"去交付",h.visit_ui.bind("request",{"code":code}) if due.size()==1 else h.visit_ui.bind("tasks",{"tab":3}),U.BLUSH,U.DANGER)

func _festival(parent:Node) -> void:
	var day:=t.day%14
	var festival:String=C.FESTS[C.season(t.day)]
	if day==0 or day in [8,12,13]:
		var title:="今天是"+festival if day==0 else "离"+festival+"还有 %d 天"%(14-day)
		_entry(parent,"evening_chime",title,"已备好 %d / 3 份展品"%t.fairs.deposits.size(),"看筹备",h.visit_ui.bind("festivals"),U.CUSTARD,U.CINNAMON)
	elif day==1 and t.day>1 and not t.fairs.closing.is_empty():
		_entry(parent,"harvest_seal","上季回顾",t.fairs.closing.title,"查看回顾",h.visit_ui.bind("festivals",{"tab":2}),U.CUSTARD,U.CINNAMON)

func rest(host) -> void:
	_read(host)
	var tomorrow:=t.day+1 if t.minute>=360 else t.day
	var forecast:=t.forecast(tomorrow)
	var trip:=t.sea.trip
	var departure:bool=not trip.is_empty() and trip.start==t.day and not trip.delivery and not trip.at_sea
	var arrival:bool=t.sea.away() and trip.end==t.day
	var rows:=int(not due.is_empty())+int(departure or arrival)
	h.panel_page("休息到明早","现在  "+C.clock(t.minute),746,403+rows*80)
	var dusk:=U.row(U.box(h.body,U.DARK,14,8,24),12)
	dusk.add_child(h.miniatures.card("camp",88,true))
	var schedule:=U.col(dusk,3,true)
	schedule.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	U.label(schedule,"06:00　"+C.date(tomorrow),21,U.CLOUD,true)
	U.wrap(schedule,"已排班的同学会继续完成今天余下的工作。",14,U.SOFT)
	dusk.add_child(h.miniatures.card("ui_"+forecast,68,true))
	U.label(dusk,C.WEATHER[forecast],17,U.CLOUD,true)
	if arrival or departure:
		_entry(h.body,"ui_boat","今天还有船期" if departure else "今天返港","建议先到码头看看。" if departure else "现在休息将直接返港，未完成的采集会错过。","查看船期",h.visit_ui.bind("sea"),U.BLUSH,U.DANGER)
	_deadlines(h.body)
	var before:=t.minute<1080
	var problem:=not dry.is_empty()
	var title:="18:00　田间查水"
	var words:="作物不缺水。"
	if not t.farm.plots:words="暂时没有在耕的田地。"
	elif before and problem:
		words="还有 %d 畦缺水。"%dry.size()
		words+="其中 %d 畦到点仍缺水会少长一天。"%normals.size() if normals else "试种作物浇过水才会继续长。"
	elif not before:
		words="今天漏浇 %d 畦。"%t.ledger.missed if t.ledger.missed>0 else "今天已经查过水。"
		words+="现在可以为明天预浇。"
	_entry(h.body,"ui_can",title,words,"查看田地",h.visit_ui.bind("field",_field(dry)),U.BLUSH if problem and before else U.MINT,U.DANGER if problem and before else U.TIDE)
	var diners:=t.diners().size()
	var remaining:=maxi(0,t.required_meals()-t.pots) if diners>0 and t.minute<1320 else 0
	var supper:="今晚没有本岛出勤。"
	if t.minute>=1320:supper=t.ledger.supper
	elif remaining:
		supper="%d 位同学用餐，还缺 %d 锅。"%[diners,remaining]
		supper+="食堂会尝试自动备粮。" if t.staff.auto_feed and t.active("kitchen") else "缺餐会影响心情和幸福。"
	elif diners>0:supper="已备 %d 锅饭，够 %d 位同学吃。"%[t.pots,diners]
	_entry(h.body,"ui_supper","22:00　晚餐",supper,"先去食堂" if remaining else "查看食堂",h.visit_ui.bind("kitchen"),U.CUSTARD if remaining>0 else U.SOFT,U.CINNAMON if remaining>0 else U.INK)
	h.footer("再等一会",h.back,U.SOFT)
	if t.minute>=1080 and t.minute<1260 and not t.sea.away():h.footer("晚间互助",h.visit_ui.bind("evening"),U.MINT)
	h.footer("休息到清晨",h.advance_to.bind(360))
