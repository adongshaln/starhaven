extends RefCounted

## Section colours and identifiable objects link a route to its location in the bag.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const CAMPUS:=0
const FARM:=1
const TOWN:=2
const SEA:=3
const DESK:=4
const COLORS:=[U.IRIS,U.TIDE,Color("#AD4C5B"),Color("#286CA0"),Color("#41516F")]
const TINTS:=[U.LILAC,U.MINT,U.BLUSH,Color("#DDEFFD"),U.SOFT]
const SHELVES:=[
	["duty","staff","shift","academy","lessons","pupils","student","recruit","tasks","request","club","wellbeing","bond","exam","evening","meeting","cover","routine","log","updates","practicum","cooperate","term","reopen"],
	["farms","farmland","seeds","rotation","tools","field","pantry","kitchen","irrigation","altar","sale","grove","preserves","market","market_stock","orders","north","office","lot"],
	["city","build","projects","blueprint","decor","remove","stored","property","module","leveling","outline","mines","districts","festivals","stall","arrival","ledger","programs"],
	["map","sea","trails","hull","voyage","booking","shipping","away_log","isle_work","isles","council"],
	["rest","help","history","memory","album","outlook","morning","calendar","options","audio","jukebox","picture","snapshot"]
]
const ICONS:={
	"staff":"ui_register","shift":"ui_register","pupils":"ui_students","recruit":"ui_rosette","academy":"pass_stamp","student":"ui_students","album":"ui_album",
	"tasks":"ui_letter","request":"ui_letter","updates":"ui_letter","duty":"duty_book","lessons":"ui_lessons","practicum":"lesson_build",
	"cooperate":"lesson_build","wellbeing":"ui_rosette","bond":"ui_rosette","club":"evening_chime","evening":"evening_chime","meeting":"class_keepsake",
	"exam":"pass_stamp","log":"duty_book","reopen":"ui_satchel","term":"ui_satchel","outlook":"ui_lens",
	"farms":"ui_plot","farmland":"ui_cropland","field":"ui_basket","tools":"ui_glove","seeds":"ui_seeds","rotation":"field_journal","irrigation":"ui_can",
	"altar":"ui_altar","sale":"ui_coin","kitchen":"ui_supper","pantry":"lunch","market":"market_hall","market_stock":"parcel_carrot",
	"orders":"parcel_wheat","office":"tractor","north":"ui_plot","lot":"ui_cropland","grove":"sample_peach","preserves":"sample_peach_jar",
	"city":"cottage","build":"ui_hammer","property":"ui_cottage","decor":"sky_lamp","projects":"ui_cottage","stored":"garden_box","districts":"four_winds",
	"mines":"rail_cart","festivals":"evening_chime","stall":"market_hall","ledger":"ui_coin",
	"sea":"ui_boat","shipping":"ui_boat","council":"chart_hall","map":"ui_atlas","hull":"ui_boat","voyage":"ui_boat",
	"calendar":"ui_almanac","morning":"ui_almanac","rest":"ui_moon","help":"ui_lens","history":"ui_journal","memory":"ui_journal",
	"audio":"ui_music","jukebox":"ui_music","snapshot":"ui_satchel","picture":"ui_camera"
}
var color:=U.IRIS
var tint:=U.LILAC
var shelf:=CAMPUS

static func section(id:String) -> int:
	for i in SHELVES.size():
		if id in SHELVES[i]:return i
	return DESK

static func icon(id:String) -> String:
	return ICONS.get(id,["ui_register","ui_seeds","ui_hammer","ui_atlas","ui_gear"][section(id)])

func start(h,title:String,subtitle:String,width:float,height:float) -> void:
	shelf=section(h.mode)
	color=COLORS[shelf]
	tint=TINTS[shelf]
	h.modal_panel=U.box(h.shade,U.VOID,0,0,0)
	h.modal_panel.set_meta("dims",Vector2(width+18,minf(height+31,730)))
	h._measure_panel()
	var stationery:=U.stationery(h.modal_panel,color,U.SUN,true,width>=705)
	stationery.band_height=75
	h.content=U.col(U.box(h.modal_panel,U.VOID,27,13,0),11)
	h.title_area=U.row(h.content,11)
	h.title_area.custom_minimum_size.y=49
	if not h.history.is_empty():
		var previous:=U.label_button(h.title_area,"‹","返回",h.back,U.PAPER,37,37,24)
		previous.tooltip_text="返回上一页    Esc"
	var badge:=U.full(h.title_area)
	badge.custom_minimum_size.x=59
	badge.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	var symbol:TextureRect=h.miniatures.card(icon(h.mode),69,true)
	badge.add_child(symbol)
	U.middle(symbol,69,69,0.,-2.)
	var heading:=U.label(h.title_area,title,23,U.CLOUD,true,true)
	heading.add_theme_font_override("font",U.title_font())
	heading.clip_text=true
	heading.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.mouse_filter=Control.MOUSE_FILTER_PASS
	heading.tooltip_text=title
	if subtitle!="":
		var label:=U.label(h.title_area,subtitle,15,U.CLOUD,true)
		label.custom_minimum_size.x=minf(label.get_minimum_size().x,width*.55)
		label.clip_text=true
		label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		label.tooltip_text=subtitle
		label.mouse_filter=Control.MOUSE_FILTER_PASS
	var exit:=U.label_button(h.title_area,"×","关闭",h.close,U.PAPER,39,39,25)
	exit.tooltip_text="合上手账，回到小镇"
	U.spacer(h.content,1,1)
	h.tabs=U.row(h.content,6)
	h.tabs.hide()
	h.scroll_area=U.scroll(h.content)
	h.body=U.col(h.scroll_area,10,true)
	h.buttons=U.row(h.content,8)
	h.buttons.hide()

func tab(h,caption:String,cb:Callable,on:bool) -> Button:
	h.tabs.show()
	var btn:=U.button(h.tabs,caption,cb,color if on else U.SOFT,0,39,15)
	if on:
		var style:=U.frame(color,10,5,19)
		style.border_width_bottom=3
		style.border_color=color.darkened(.14)
		btn.add_theme_stylebox_override("normal",style)
	else:
		btn.add_theme_stylebox_override("normal",U.frame(Color(U.SOFT,.72),10,5,20))
	U.grow(btn)
	return btn

func action(h,caption:String,cb:Callable,fill:Color,width:int) -> Button:
	h.buttons.show()
	var bg:=color if fill==U.IRIS else fill
	var button:=U.button(h.buttons,caption,cb,bg,width,46,16)
	if width<=0:U.grow(button)
	return button

func item(h,parent:Node,caption:String,blurb:String,model:String,fill:Color,px:int) -> HBoxContainer:
	var card:=U.box(parent,fill,13,10,21)
	var row:=U.row(card,13)
	if model!="":
		var image:TextureRect=h._preview(model,px)
		row.add_child(image)
	var desc:=U.col(row,3,true)
	desc.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var title:=U.label(desc,caption,17,U.INK,true)
	title.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if blurb!="":U.wrap(desc,blurb,14)
	return row
