extends RefCounted

## Dates can be inspected without fast-forwarding. The forecast uses the same
## horizon as the observatory, including the signal house internship upgrade.
const C=preload("res://scripts/settlement/Charter.gd")
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const Market=preload("res://scripts/settlement/Market.gd")
const TINTS:=[U.BLUSH,U.MINT,U.CUSTARD,U.SOFT]
const INKS:=[Color("#AB475D"),U.TIDE,Color("#925222"),Color("#296193")]
const EMBLEMS:=["ui_sakura","ui_sunny","ui_wind","ui_snow"]
const BELLS:=[360,480,720,840,1080,1320]
const HOURS:=["晨起喷灌","上午开工","午间交班","下午开工","收工查水","晚餐结算"]
var t:Town
var h
var day_cells:Dictionary={}
var cards:Dictionary={}
var picked:VBoxContainer
var selected:=0
var season:int
var first:int
var year:int
var limit:int
var observations:Dictionary={}
var dates:Dictionary={}

func open(host,args:Dictionary) -> void:
	h=host
	t=h.t
	h.page_keys=key
	limit=t.day+t.districts.range_days(t)
	year=floori((t.day-1)/56.)+1
	season=clampi(args.get("tab",C.season(t.day)),0,3)
	first=56*(year-1)+14*season+1
	observations.clear()
	dates.clear()
	for entry:Dictionary in t.reports:
		if entry.has("weather"):observations[entry.day]=entry.weather
	for code:String in t.tasks.accepted:
		var deadline:int=t.tasks.accepted[code].until
		if deadline not in dates:dates[deadline]=[]
		dates[deadline].append(code)
	h.panel_page("群岛历",C.date(t.day)+"　"+C.clock(t.minute),941,670)
	for i in 4:
		h.tab(C.SEASONS[i]+"季",h.visit_ui.bind("calendar",{"tab":i},false),i==season)
	var head:=U.row(h.body,10)
	head.add_child(h.miniatures.card(EMBLEMS[season],41,true))
	U.label(head,"第 %d 年　%s季"%[year,C.SEASONS[season]],18,INKS[season],true)
	U.label(head,"天气预报到 "+C.date(limit),14,U.MUTED,false,true)
	U.button(head,"河湾集市",h.visit_ui.bind("market"),U.MINT,108,39,15)
	if season==C.season(t.day):
		var festival:="筹备展品　%d / 3"%t.fairs.deposits.size()
		if t.day%14==0:festival="前往会场" if t.minute<1320 else "查看回顾"
		U.button(head,festival,h.visit_ui.bind("festivals"),U.SUN if t.day%14==0 else U.IRIS,151)
	else:U.button(head,"四季收藏",h.visit_ui.bind("festivals",{"tab":1}),U.MINT,125)
	day_cells.clear()
	cards.clear()
	var month:=GridContainer.new()
	month.columns=7
	month.add_theme_constant_override("h_separation",8)
	month.add_theme_constant_override("v_separation",8)
	h.body.add_child(month)
	for i in 14:_tile(month,first+i)
	picked=U.col(U.box(h.body,TINTS[season],14,9,19),3)
	picked.custom_minimum_size.y=61
	_select(clampi(args.get("date",t.day if C.season(t.day)==season else first),first,first+13))
	var clock:=U.row(h.body,7)
	U.label(clock,"今天的时间",17,U.INK,true)
	U.label(clock,"点选时刻快进，午夜结束当天。",14,U.MUTED,false,true)
	var times:=U.row(h.body,7)
	for i in BELLS.size():
		var at:int=BELLS[i]
		var btn:=U.button(times,C.clock(at)+"\n"+HOURS[i],h.advance_to.bind(at),U.MINT,0,57,15)
		btn.disabled=at<=t.minute
		U.grow(btn)
	h.footer("收工预估",h.visit_ui.bind("outlook"),U.MINT)
	h.footer("打开今日班表",h.visit_ui.bind("staff"),U.SOFT)
	h.footer("下个时段    "+C.clock(t.next_bell()),h._next_time,U.SOFT)
	h.footer("休息到明早",h.visit_ui.bind("rest"))

func _weather(d:int) -> String:
	if d==t.day:return t.weather
	if d<t.day:return observations.get(d,"")
	if d<=limit:return t.forecast(d)
	return ""

func _events(d:int) -> PackedStringArray:
	var notes:=PackedStringArray()
	if Market.held_on(d):notes.append("河湾集市")
	if d-first==6:notes.append("半季聚会")
	if d-first==13:notes.append(C.FESTS[season])
	if (d-first)%7==0 and t.tasks.news.week>0:notes.append("新周工程")
	if dates.has(d):notes.append("%d 份到期"%dates[d].size())
	return notes

func _tile(parent:Node,d:int) -> void:
	var wd:=_weather(d)
	var notes:=_events(d)
	var cell:=U.hit(parent,C.SEASONS[season]+" "+str(d-first+1)+" 日",_select.bind(d),114,114,22,.046)
	U.grow(cell)
	cards[d]=cell
	var sheet:=U.shape(cell,U.SOFT,22)
	day_cells[d]=sheet
	var date:=U.label(sheet,"%02d"%(d-first+1),20,U.INK,true)
	date.add_theme_font_override("font",U.numbers())
	U.place(date,.0,.0,11,6,44,30)
	if d==t.day:
		var tag:=U.tag(sheet,"今天",U.IRIS,U.PAPER,12)
		tag.get_parent().mouse_filter=Control.MOUSE_FILTER_IGNORE
		U.place(tag.get_parent(),1.,0.,-57,8,48,27)
	if wd!="":
		var shot:TextureRect=h.miniatures.card("ui_"+wd,42,true)
		sheet.add_child(shot)
		U.place(shot,.5,.0,-45,35,42,42)
		var climate:=U.label(sheet,C.WEATHER.get(wd,""),14,U.INK,true)
		U.place(climate,.5,.0,5,37,48,37)
	elif notes.size()>0:
		var icon:TextureRect=h.miniatures.card("ui_letter" if d in dates else ("ui_basket" if Market.held_on(d) else ("ui_rosette" if d-first==13 else "ui_register")),39,true)
		sheet.add_child(icon)
		U.place(icon,.5,.0,-20,34,39,39)
	if notes.size()>0:
		var text:=notes[-1]
		if notes.size()>1:text+=" +"+str(notes.size()-1)
		var note:=U.centered(sheet,text,13,U.DANGER if dates.has(d) else INKS[season])
		U.place(note,.5,1.,-56,-33,112,25)
		note.clip_text=true
	cell.tooltip_text=C.date(d)+"　"+C.WEATHER.get(wd,"尚无预报")+"　"+"、".join(notes)
	cell.focus_entered.connect(_select.bind(d))

func _select(d:int) -> void:
	selected=d
	h.here.args.date=d
	for day:int in day_cells:
		var current:=selected==day
		var fill:Color=TINTS[season] if current or day-first==13 else (U.MINT if Market.held_on(day) else U.SOFT)
		var skin:=U.frame(fill,0,0,21,INKS[season] if current else U.VOID)
		if current:skin.set_border_width_all(2)
		day_cells[day].add_theme_stylebox_override("panel",skin)
	U.remove_all(picked)
	var row:=U.row(picked,9)
	var detail:=U.col(row,4,true)
	var details:=_events(d)
	var wd:=_weather(d)
	var weather:String=C.WEATHER.get(wd,"待预报" if d>t.day else "暂无记录")
	var note:="　·　".join(details) if details.size() else "自由安排"
	U.label(detail,"%s %d 日　%s　·　%s"%[C.SEASONS[season],d-first+1,weather,note],16,INKS[season],true)
	var crops:=PackedStringArray()
	for id:String in C.CROPS:
		if season in C.CROPS[id]["in"]:crops.append(C.name_of(id))
	U.wrap(detail,"露天可种 "+"、".join(crops)+"。在田作物可跨季成熟。",14,U.INK)
	if d in dates:U.button(row,"查看到期委托",h.visit_ui.bind("tasks",{"tab":3}),U.PAPER,125)
	if d>=t.day and d<=t.day+3:
		U.button(row,"安排这天",h.visit_ui.bind("staff",{"day":d}),U.PAPER,109,43,15)
	elif d<t.day and observations.has(d):
		U.button(row,"查看记录",h.visit_ui.bind("ledger",{"tab":1,"date":d}),U.PAPER,109,43,15)
	else:U.button(row,"去选种",h.visit_ui.bind("seeds"),U.PAPER,109,43,15)

func key(code:int) -> bool:
	if code not in [KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN]:return false
	var step:int={KEY_LEFT:-1,KEY_RIGHT:1,KEY_UP:-7,KEY_DOWN:7}[code]
	var pos:=clampi(selected+step,first,first+13)
	if selected!=pos:
		_select(pos)
		cards[pos].grab_focus()
	return true
