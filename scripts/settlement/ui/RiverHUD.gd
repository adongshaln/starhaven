extends RefCounted

## The walking screen only shows controls that make sense over a live field.
## Counts, hit areas and reading order are independent from the decorative layers.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const QUICK:=["smart","water","sow","harvest","look"]
const TOOLS:={"smart":"ui_glove","water":"ui_can","sow":"ui_seeds","harvest":"ui_sickle","look":"ui_lens","fertilize":"ui_soil","edit":"ui_plot"}
var h
var calendar:Label
var hour:Label
var weather_text:Label
var sky:TextureRect
var meter:=[]
var tool:TextureRect
var seed:TextureRect
var tool_name:Label
var seed_name:Label
var plates:Dictionary={}
var lens:=preload("res://scripts/settlement/ui/FieldLens.gd").new()
var objective_box:VBoxContainer
var detail:VBoxContainer
var reduce:Button
var folded:=false
var satchel:Button
var dim_controls:=[]
var hot:Dictionary={}

func attach(host) -> void:
	h=host
	var top:=U.soft_edge(h.normal,Color(U.DARK,.37))
	top.anchor_bottom=0.
	top.offset_bottom=126
	var bottom:=U.soft_edge(h.normal,Color(U.DARK,.616))
	bottom.flip_v=true
	bottom.anchor_top=1.
	bottom.offset_top=-163
	_clock()
	_accounts()
	_assignment()
	_belt()
	_edges()
	lens.attach(h,dim_controls)

func _clock() -> void:
	var page:=U.full(h.normal)
	U.place(page,.0,.0,22,15,330,85)
	h.clock=U.hit(page,"群岛历",h.visit_ui.bind("calendar"),151,69,27,.025)
	U.place(h.clock,0.,0.,0,0,151,69)
	h.clock.tooltip_text="查看群岛历和天气预报"
	hour=U.centered(h.clock,"06:00",42,U.CLOUD)
	hour.add_theme_font_override("font",U.numbers())
	U.shade_text(hour,6,.57,3)
	U.place(hour,.5,.0,-76,-7,152,53)
	calendar=U.centered(h.clock,"",15,U.CLOUD)
	U.shade_text(calendar,4,.58,2)
	U.place(calendar,.5,.0,-86,45,172,24)
	h.weather=U.hit(page,"天气",h.visit_ui.bind("calendar"),68,71)
	U.place(h.weather,0.,0.,144,0,68,71)
	sky=h.miniatures.card("ui_"+h.t.weather,51,true)
	h.weather.add_child(sky)
	U.place(sky,.5,0.,-26,-2,51,51)
	weather_text=U.centered(h.weather,"",15,U.CLOUD)
	U.place(weather_text,.5,0.,-34,45,68,24)
	U.shade_text(weather_text,4,.59,2)
	h.fast=U.button(page,"",h._change_speed,U.SUN,76,33,15)
	U.place(h.fast,0.,0.,222,2,77,32)
	h.fast.tooltip_text="空格键暂停或继续　·　右键切换三倍速"
	h.fast.gui_input.connect(_pace)
	h.step_button=U.button(page,"",h._next_time,U.GLASS,90,32,14)
	U.place(h.step_button,0.,0.,216,40,90,32)
	h.step_button.tooltip_text="快进到试种成熟、开工、收工或晚餐    X"

func _pace(event:InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_RIGHT and event.pressed:
		h.speed=3. if h.speed!=3. else 1.
		h.refresh()

func _accounts() -> void:
	var bar:=U.row(h.normal,16)
	U.place(bar,1.,0.,-453,19,425,48)
	for tuple in [["ui_coin","小镇点数",125],["ui_rosette","幸福度",90],["ui_cottage","建设值",90]]:
		var btn:=U.hit(bar,"账本 · "+tuple[1],h.visit_ui.bind("ledger"),tuple[2],48)
		btn.tooltip_text=tuple[1]+"　·　打开账本    L"
		var bubble:=U.shape(btn,Color(U.PAPER,.962),22,U.CLOUD,4)
		bubble.offset_left=13
		bubble.offset_top=6
		bubble.offset_bottom=-6
		var model:TextureRect=h.miniatures.card(tuple[0],49,true)
		btn.add_child(model)
		U.middle(model,49,49,-.5*tuple[2]+20.,-1.)
		var stat:=U.centered(btn,"",20,U.INK)
		stat.add_theme_font_override("font",U.numbers())
		stat.offset_left=34
		meter.append(stat)
		if meter.size()==1:h.account_button=btn
	var settings:=_pin(bar,"菜单","ui_gear",h.visit_ui.bind("options"),"Esc",53,54,false)
	settings.tooltip_text="保存、设置、经营手册    Esc"

func _assignment() -> void:
	h.objective=U.box(h.normal,U.VOID,0,0,0)
	U.place(h.objective,0.,0.,0,106,307,76)
	h.objective.custom_minimum_size.x=307
	h.objective.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var inside:=U.col(h.objective,8)
	var banner:=U.box(inside,U.VOID,0,0,0)
	var layer:=U.full(banner)
	var edge:=U.soft_edge(layer,Color(U.DARK,.9),false)
	edge.texture.gradient.offsets=PackedFloat32Array([0.,.63,1.])
	edge.texture.gradient.colors=PackedColorArray([Color(U.DARK,.868),Color(U.DARK,.731),Color(U.DARK,0.)])
	var stripe:=U.shape(layer,U.SUN,3)
	stripe.anchor_right=0.
	stripe.offset_left=13
	stripe.offset_right=18
	stripe.offset_top=6
	stripe.offset_bottom=-6
	objective_box=U.col(U.box(banner,U.VOID,29,8,1),1)
	var row:=U.row(objective_box,3)
	h.stage_label=U.label(row,"",14,U.SUN,true,true)
	h.stage_label.clip_text=true
	U.shade_text(h.stage_label,1,.56,1)
	reduce=U.button(row,"−",_fold,U.GLASS,32,26,15)
	reduce.tooltip_text="折叠今日目标"
	h.goal_button=U.button(objective_box,"",h._follow,U.VOID,0,32,19)
	h.goal_button.alignment=HORIZONTAL_ALIGNMENT_LEFT
	h.goal_button.clip_text=true
	h.goal_button.add_theme_stylebox_override("normal",U.frame(U.VOID,0,1,12))
	h.goal_button.add_theme_stylebox_override("hover",U.frame(Color(U.CLOUD,.159),0,1,12))
	h.goal_button.add_theme_stylebox_override("pressed",U.frame(U.VOID,1,1,12))
	U.shade_text(h.goal_button,3,.52,2)
	detail=U.col(objective_box,4)
	h.goal_info=U.wrap(detail,"",15,U.CLOUD)
	h.goal_info.custom_minimum_size.x=238
	U.shade_text(h.goal_info,3,.8,1)
	h.duty_button=U.button(detail,"开工前 · 看轮值建议",h._duty_or_unpin,U.SUN,0,33,14)
	h.duty_button.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	h.duty_button.hide()
	h.invitation_strip=U.row(inside,5)
	U.spacer(h.invitation_strip,22)
	h.invite_button=U.button(h.invitation_strip,"",h._open_invitation,U.MINT,0,36,14)
	var quiet:=U.button(h.invitation_strip,"×",h._decline_invitation,U.GLASS,36,36,16)
	quiet.tooltip_text="今晚不再提醒，按 U 仍可聚会"
	h.invitation_strip.hide()
	h.alert_button=U.button(h.normal,"",h.open_alert,U.SUN,128,39,15)
	U.place(h.alert_button,1.,0.,-242,92,130,39)
	h.alert_button.hide()
	dim_controls.append(h.objective)

func _fold() -> void:
	folded=not folded
	detail.visible=not folded
	reduce.text="+" if folded else "−"
	reduce.tooltip_text="展开今日目标" if folded else "折叠今日目标"
	h.objective.size=Vector2(307,76)

func _pin(parent:Node,txt:String,id:String,cb:Callable,key:="",width:=72,height:=81,visible_text:=true) -> Button:
	var hit:=U.hit(parent,txt,cb,width,height,28,.096)
	var thumb:TextureRect=h.miniatures.card(id,mini(width,height-(19 if visible_text else 0)),true)
	hit.add_child(thumb)
	U.middle(thumb,thumb.size.x,thumb.size.y,0.,-9. if visible_text else 0.)
	hit.tooltip_text=txt+("    "+key if key!="" else "")
	hot[hit]=thumb
	if visible_text:
		var legend:=U.centered(hit,txt,15,U.CLOUD)
		U.place(legend,.5,1.,-.5*width,-23,width,24)
		U.shade_text(legend,5,.91,2)
		plates[hit]=legend
	return hit

func _belt() -> void:
	var belt:=U.row(h.normal,13)
	U.place(belt,.5,1.,-254,-102,508,82)
	belt.alignment=BoxContainer.ALIGNMENT_CENTER
	h.store=_pin(belt,"祭坛","ui_altar",h.visit_ui.bind("altar"),"F")
	h.meal_button=_pin(belt,"食堂","ui_supper",h.visit_ui.bind("kitchen"))
	h.work_button=_pin(belt,"班表","ui_register",h.visit_ui.bind("staff"),"T")
	_pin(belt,"建设","ui_hammer",h.visit_ui.bind("build"),"B")
	h.wish_button=_pin(belt,"委托","ui_letter",h.visit_ui.bind("tasks"),"H")
	_pin(belt,"休息","ui_moon",h.visit_ui.bind("rest"))
	dim_controls.append(belt)
	h.group_text=U.label(h.normal,"",14,U.CLOUD,true)
	h.group_text.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	U.place(h.group_text,.5,1.,-237,-132,474,28)
	U.shade_text(h.group_text,5,.83,2)
	dim_controls.append(h.group_text)
	var tray:=U.full(h.normal)
	U.place(tray,.0,1.,25,-120,232,104)
	h.active_tool=U.hit(tray,"随手",h.visit_ui.bind("tools"),96,96,48,.07)
	U.place(h.active_tool,.0,.5,0,-48,96,96)
	h.active_tool.tooltip_text="换工具　·　1 至 5 快速切换"
	var ring:=U.shape(h.active_tool,Color(U.PAPER,.962),53,U.CLOUD,6)
	ring.add_theme_stylebox_override("panel",U.frame(U.PAPER,0,0,49,U.CLOUD,6))
	tool=h.miniatures.card("ui_glove",79,true)
	h.active_tool.add_child(tool)
	U.middle(tool,79,79,-1,-6)
	var strap:=U.shape(h.active_tool,U.IRIS,18,Color(U.CLOUD,.7),2)
	U.place(strap,.5,1.,-37,-19,74,29)
	tool_name=U.centered(strap,"随手",15,U.CLOUD)
	h.seed_button=U.hit(tray,"种子",h.visit_ui.bind("seeds"),122,61,31)
	U.place(h.seed_button,.0,.5,107,-21,122,61)
	var paper:=U.shape(h.seed_button,U.PAPER,24,U.CLOUD,4)
	U.middle(paper,112,43,6,0)
	seed=h.miniatures.card("sample_"+h.t.farm.selected,59,true)
	h.seed_button.add_child(seed)
	U.middle(seed,59,59,-35.,-2.)
	seed_name=U.centered(h.seed_button,"",16,U.INK)
	U.place(seed_name,.5,.5,-11,-21,69,42)
	h.seed_button.tooltip_text="选种与当季生长情况"
	dim_controls.append(tray)

func _edges() -> void:
	var rail:=U.col(h.normal,13)
	U.place(rail,1.,0.,-89,87,66,156)
	h.place_button=_pin(rail,"地图","ui_atlas",h.visit_ui.bind("map"),"M",65,67)
	_pin(rail,"留影","ui_camera",h.take_portrait,"P",65,67)
	h.message_badge=_pin(rail,"镇志","ui_journal",h.visit_ui.bind("history"),"J",65,67)
	dim_controls.append(rail)
	satchel=U.hit(h.normal,"书包",h.visit_ui.bind("satchel"),113,111,48,.07)
	U.place(satchel,1.,1.,-144,-131,113,111)
	satchel.tooltip_text="老师的书包　·　全部功能    Tab"
	var bag:TextureRect=h.miniatures.card("ui_satchel",111,true)
	satchel.add_child(bag)
	U.middle(bag,111,111,.0,-8.)
	var band:=U.row(satchel,6)
	band.alignment=BoxContainer.ALIGNMENT_CENTER
	U.place(band,.5,1.,-55,-26,110,30)
	U.keycap(band,"Tab")
	var caption:=U.label(band,"书包",16,U.CLOUD,true)
	U.shade_text(caption,4,.7,2)
	var trail:=U.row(h.normal,10)
	U.place(trail,1.,1.,-362,-98,214,82)
	_pin(trail,"招募","ui_rosette",h.visit_ui.bind("recruit"),"F2",63,74)
	_pin(trail,"同学","ui_students",h.visit_ui.bind("pupils"),"G",63,74)
	_pin(trail,"全景","ui_pin",h._reset_camera,"R",63,74)
	dim_controls.append(trail)

func update() -> void:
	var t=h.t
	var count:int=t.book.pending_main.size()+t.book.pending_side.size()
	var legend:Label=plates[h.message_badge]
	legend.text="镇志" if count==0 else "镇志 "+str(count)
	legend.add_theme_color_override("font_color",U.SUN if count else U.CLOUD)
	h.message_badge.tooltip_text=t.book.Week.UI.journal_hint+("\n"+t.book.Week.UI.side_alert%t.book.pending_side.size() if t.book.pending_side else "")
	hour.text=C.clock(t.minute)
	calendar.text="第 %d 年   %s  %d 日"%[floori((t.day-1)/56.)+1,C.SEASONS[C.season(t.day)],(t.day-1)%14+1]
	weather_text.text=C.WEATHER.get(t.weather,"晴朗")
	h.clock.text="群岛历　"+calendar.text+"  "+hour.text
	h.weather.text=weather_text.text
	if sky.get_meta("miniature")!="ui_"+t.weather:h.miniatures.set_icon(sky,"ui_"+t.weather,true)
	var pace:="暂停中" if h.speed==0. else ("播放 %d×"%h.speed)
	if pace!=h.fast.text:
		h.fast.text=pace
		U.paint(h.fast,U.SUN if h.speed==0. else U.IRIS,14)
	h.step_button.text="到 "+C.clock(t.next_bell())
	h.place_button.text="地图　"+("北原" if h.land.zone=="north" else "河湾")
	var counts:=[t.points,t.joy,t.score]
	for i in 3:
		var display:=str(counts[i])
		if meter[i].text!=display:
			meter[i].text=display
			meter[i].add_theme_font_size_override("font_size",20 if display.length()<7 else 15)
			if not U.reduced and h.normal.visible:
				U.spring(meter[i],1.1,.09)
				var tween:Tween=meter[i].get_meta("lift")
				tween.tween_property(meter[i],"scale",Vector2.ONE,.22)
	h.account_button.text="小镇点数  %d"%t.points
	var n:int=t.tasks.accepted.size()+t.lessons.projects.size()
	plates[h.store].text="祭坛"+(" %d"%t.farm.count() if t.farm.count()>0 else "")
	plates[h.meal_button].text="已备饭" if t.fed else "食堂"
	plates[h.wish_button].text="委托"+(" %d"%n if n else "")
	h.store.text=plates[h.store].text
	h.meal_button.text=plates[h.meal_button].text
	h.wish_button.text=plates[h.wish_button].text
	var id:String=TOOLS.get(h.action_kind,"ui_glove")
	if tool.get_meta("miniature")!=id:h.miniatures.set_icon(tool,id,true)
	tool_name.text={"smart":"随手","water":"浇水","sow":"播种","harvest":"收获","fertilize":"施肥","look":"查看","edit":"整地"}.get(h.action_kind,"随手")
	h.active_tool.text=tool_name.text
	h.seed_key=t.farm.selected
	id="sample_"+h.seed_key
	if seed.get_meta("miniature")!=id:h.miniatures.set_icon(seed,id,true)
	seed_name.text=C.name_of(h.seed_key)
	h.seed_button.text=seed_name.text
