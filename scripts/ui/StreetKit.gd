extends RefCounted

const U=preload("res://scripts/settlement/ui/Breeze.gd")
const Mini=preload("res://scripts/settlement/ui/Miniatures.gd")
const ICONS:={"RosterDrawerBtn":"ui_students","DecorDrawerBtn":"ui_cottage","ScheduleDrawerBtn":"ui_register",
	"LogDrawerBtn":"ui_letter","DiaryDrawerBtn":"ui_journal","OverviewResetBtn":"ui_lens"}
const ZONES:={"district_residential":"ui_cottage","district_commercial":"ui_basket","district_academy":"ui_lessons"}
var h
var art:Mini
var climate:TextureRect
var track:TextureRect

func setup(owner) -> void:
	h=owner
	art=Mini.new()
	h.add_child(art)
	var edge:=U.soft_edge(h.root_ctrl,Color(U.DARK,.427))
	edge.anchor_bottom=0.
	edge.offset_bottom=121
	var foot:=U.soft_edge(h.root_ctrl,Color(U.DARK,.413))
	foot.flip_v=true
	foot.anchor_top=1.
	foot.offset_top=-114

func clock() -> void:
	var tray:=U.box(h.root_ctrl,U.VOID,0,0,0)
	tray.name="TopLeftIsland"
	h._top_left_island=tray
	U.place(tray,.0,.0,22,14,1,50)
	var row:=U.row(tray,10)
	var pair:=U.col(row,0)
	pair.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	h.clock_btn=U.button(pair,"08:00",h.time_preset_cycle_requested.emit,U.VOID,105,33,25)
	h.clock_btn.name="ClockPresetButton"
	h.clock_btn.add_theme_font_override("font",U.numbers())
	h.clock_btn.focus_mode=Control.FOCUS_NONE
	h.clock_btn.tooltip_text="切换时段"
	U.shade_text(h.clock_btn,5,.8,2)
	h.day_label=U.label(pair,"第 %d 天"%h._current_day,14,U.PAPER,true)
	h.day_label.name="DayLabel"
	h.day_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	U.shade_text(h.day_label,4,.74,1)
	h.clock_label=U.label(row,"08:00")
	h.clock_label.name="LegacyClockLabel"
	h.clock_label.hide()
	h.weather_btn=U.hit(row,"晴朗",h.weather_cycle_requested.emit,62,61)
	h.weather_btn.name="WeatherCycleButton"
	h.weather_btn.focus_mode=Control.FOCUS_NONE
	climate=art.card("ui_sunny",47,true)
	h.weather_btn.add_child(climate)
	U.place(climate,.5,.0,-23,-1,47,47)
	var weather_name:=U.centered(h.weather_btn,"晴朗",14,U.PAPER)
	weather_name.name="Weather"
	U.place(weather_name,.5,1.,-42,-19,84,24)
	U.shade_text(weather_name,4,.8,1)
	h.update_weather_badge("sunny","","晴朗","天晴了")
	h.speed_btn=U.button(row,"1×",h._on_speed_pressed,U.SUN,54,35,15)
	h.speed_btn.name="SpeedToggleButton"
	h.speed_btn.focus_mode=Control.FOCUS_NONE
	h._apply_speed_btn_style()
	h.music_btn=U.hit(row,"",h.music_toggle_requested.emit,34,26)
	h.music_btn.name="MusicToggleButton"
	h.music_btn.focus_mode=Control.FOCUS_NONE
	track=art.card("ui_music",43,true)
	h.music_btn.add_child(track)
	U.middle(track,43,43)
	h.update_music_badge(false,"")
	h.room_name_label=U.label(row,"街区",15,U.PAPER,true)
	h.room_name_label.name="RoomNameLabel"
	h.room_name_label.add_theme_stylebox_override("normal",U.frame(U.GLASS,13,7,22))
	h.room_name_label.size_flags_vertical=Control.SIZE_SHRINK_CENTER

func climate_icon(id:String,name:String) -> void:
	var token:="ui_"+id if id in ["sunny","rainy","cloudy","sakura","snow","wind"] else "ui_sunny"
	if climate.get_meta("miniature")!=token:art.set_icon(climate,token,true)
	h.weather_btn.get_node("Weather").text=name

func mute(on:bool) -> void:
	track.modulate=Color(.76,.8,.91,.65) if on else Color.WHITE
	h.music_btn.accessibility_name="开启音乐" if on else "关闭音乐"

func apply_button(btn:Button,active:bool,radius:int,x:int,y:int) -> void:
	var emblem:String=ICONS.get(str(btn.name),btn.get_meta("badge",""))
	var bg:=U.SUN if active else U.PAPER
	var icon_size:=0
	if not emblem.is_empty():
		icon_size=42 if str(btn.name) in ICONS else 34
		if not btn.has_node("Model"):
			var token:=art.card(emblem,icon_size,true)
			btn.add_child(token)
			token.name="Model"
			U.place(token,.0,.5,-3.,-.5*icon_size,icon_size,icon_size)
			U.tactile(btn,.05)
		btn.custom_minimum_size.y=maxf(40,btn.custom_minimum_size.y)
		btn.add_theme_font_size_override("font_size",15)
	elif btn.text!="":
		btn.add_theme_font_size_override("font_size",14)
	btn.add_theme_font_override("font",U.bold())
	for state in ["normal","hover","pressed"]:
		var fill:Color=bg if state=="normal" else (U.MINT if state=="hover" else U.WATER)
		var skin:=U.frame(fill,x,y,maxi(17,radius),Color(U.PAPER,.92),4 if state!="pressed" else 0)
		skin.content_margin_left=x+icon_size
		btn.add_theme_stylebox_override(state,skin)
		btn.add_theme_color_override("font_color" if state=="normal" else "font_"+state+"_color",U.INK)

func word_button(button:Button,word:String,icon:String) -> void:
	button.text=word
	button.set_meta("badge",icon)
	apply_button(button,true,24,14,5)

func drawer(book:PanelContainer) -> void:
	book.add_theme_stylebox_override("panel",U.frame(U.VOID,19,12,24))
	var sheet:=U.stationery(book,U.IRIS,U.SKY,false,false)
	sheet.depth=4

func header_icon(caption:String) -> String:
	if caption.contains("成员"):return "ui_students"
	if caption.contains("装潢"):return "ui_cottage"
	if caption.contains("日程"):return "ui_register"
	if caption.contains("日志"):return "ui_letter"
	return "ui_journal"
