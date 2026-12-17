extends RefCounted

const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const SECTIONS:=["校园","田园","小镇"]
const INKS:=[U.IRIS,U.TIDE,Color("#AD4C5B")]
const PAPERS:=[U.LILAC,U.MINT,U.BLUSH]
const SLOTS:=[
	[["duty","duty_book",""],["staff","ui_register","T"],["pupils","ui_students","G"],["tasks","ui_letter","H"],
	["lessons","ui_lessons","I"],["academy","pass_stamp",""],["club","evening_chime","U"],["follow","field_cart","Y"],
	["history","ui_journal","J"],["camera","ui_camera","P"],["album","ui_album",""],["help","ui_lens","F1"]],
	[["field","ui_basket",""],["tools","ui_glove",""],["seeds","ui_seeds",""],["rotation","field_journal","C"],
	["irrigation","ui_can",""],["office","tractor","K"],["grove","sample_peach","O"],["north","ui_plot",""],
	["altar","ui_altar","F"],["kitchen","ui_supper",""],["pantry","lunch",""],["market","market_hall","V"]],
	[["map","ui_atlas","M"],["build","ui_hammer","B"],["projects","ui_cottage",""],["decor","sky_lamp",""],
	["districts","four_winds","N"],["ledger","ui_coin","L"],["sea","ui_boat",""],["council","chart_hall",""],
	["calendar","ui_almanac",""],["rest","ui_moon",""],["audio","ui_music",""],["options","ui_gear","Esc"]]
]
var h
var sheet:Control
var selected:=0
var section:=0
var cursor:Label
var cue:Label
var cap:Control
var desc:Label
var cells:Array=[]
var faces:Array=[]
var labels:Array=[]
var tiles:GridContainer
var tab_buttons:=[]
const Dots=preload("res://scripts/settlement/ui/PageDots.gd")

func open(desk,args:Dictionary) -> void:
	h=desk
	section=clampi(args.get("tab",section),0,2)
	selected=clampi(args.get("item",0),0,11)
	h.shade.color=Color(U.DARK,.31)
	h.modal_panel=U.box(h.shade,U.VOID,0,0,0)
	h.modal_panel.set_meta("dims",Vector2(553,648))
	h.modal_panel.set_meta("dock","pocket")
	h._measure_panel()
	sheet=h.modal_panel
	sheet.gui_input.connect(_wheel)
	var stock:=U.stationery(sheet,INKS[section],U.SUN,true,true)
	stock.offset_page=true
	stock.band_height=91
	var page:=U.col(U.box(sheet,U.VOID,32,19,0),14)
	var line:=U.row(page,9)
	line.custom_minimum_size.y=58
	var icon:TextureRect=h.miniatures.card("ui_satchel",71,true)
	line.add_child(icon)
	var title:=U.col(line,0,true)
	title.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var label:=U.label(title,"老师的书包",24,U.CLOUD,true)
	label.add_theme_font_override("font",U.title_font())
	U.label(title,h.t.star_name.left(10)+"　·　"+C.date(h.t.day),14,Color(U.CLOUD,.9))
	var indicator:=Dots.new()
	line.add_child(indicator)
	indicator.setup(3,section,true)
	indicator.chosen.connect(turn)
	indicator.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var exit:=U.label_button(line,"×","关闭",h.close,U.PAPER,39,39,25)
	exit.tooltip_text="收起书包    Tab / Esc"
	var chapters:=U.row(page,7)
	tab_buttons.clear()
	for i in 3:
		var b:=U.button(chapters,SECTIONS[i],turn.bind(i),INKS[i] if i==section else U.SOFT,0,40,17)
		U.grow(b)
		tab_buttons.append(b)
	tiles=GridContainer.new()
	tiles.columns=4
	tiles.add_theme_constant_override("h_separation",8)
	tiles.add_theme_constant_override("v_separation",6)
	tiles.size_flags_vertical=Control.SIZE_EXPAND_FILL
	tiles.mouse_filter=Control.MOUSE_FILTER_PASS
	page.add_child(tiles)
	cells.clear()
	faces.clear()
	labels.clear()
	for i in 12:
		var slot:Array=SLOTS[section][i]
		var nameplate:String=U.Copy.PAGES[slot[0]][0]
		var b:=U.hit(tiles,nameplate,activate.bind(i),99,104,29,.064)
		U.grow(b)
		U.grow(b,true)
		var base:=U.shape(b,Color(INKS[section],.042),27)
		var token:TextureRect=h.miniatures.card(slot[1],78,true)
		b.add_child(token)
		U.middle(token,78,78,0,-12.)
		var words:=U.centered(b,nameplate,16,U.INK)
		U.place(words,.5,1.,-55,-35,110,28)
		labels.append(words)
		b.mouse_entered.connect(highlight.bind(i))
		b.focus_entered.connect(highlight.bind(i))
		b.gui_input.connect(_wheel)
		cells.append(b)
		faces.append(base)
	var lower:=U.col(U.box(page,PAPERS[section],15,11,22),2)
	var topic:=U.row(lower,9)
	cursor=U.label(topic,"",17,INKS[section],true,true)
	cue=U.label(topic,"快捷键",13,U.MUTED)
	cap=U.keycap(topic,"Tab")
	desc=U.label(lower,"",15,U.INK)
	desc.clip_text=true
	highlight(selected)
	var signpost:=U.row(h.shade,10)
	U.place(signpost,1.,1.,-319,-71,287,38)
	signpost.alignment=BoxContainer.ALIGNMENT_END
	for word in [["Q","上一页"],["E","下一页"],["Tab","收起"]]:
		U.keycap(signpost,word[0])
		U.shade_text(U.label(signpost,word[1],15,U.CLOUD,true),4,.91,2)

func highlight(index:int) -> void:
	if h.mode!="satchel" or not is_instance_valid(cursor):return
	selected=index
	h.here.args.item=index
	h.here.args.tab=section
	for i in cells.size():
		var on:=i==index
		faces[i].add_theme_stylebox_override("panel",U.frame(PAPERS[section] if on else Color(INKS[section],.034),0,0,27,Color(INKS[section],.36) if on else U.VOID))
		labels[i].add_theme_color_override("font_color",INKS[section] if on else U.INK)
	var slot:Array=SLOTS[section][index]
	var entry:Array=U.Copy.PAGES[slot[0]]
	cursor.text=entry[0]
	desc.text=entry[1]
	cap.visible=slot[2]!="" and slot[2]!="Esc"
	cue.visible=cap.visible
	cap.setup(slot[2])

func turn(index:int) -> void:
	if h.mode!="satchel":return
	index=posmod(index,3)
	if section==index:return
	h.visit_ui("satchel",{"tab":index,"item":selected},false)

func _wheel(e:InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		h.get_viewport().set_input_as_handled()
		turn(section+(-1 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1))

func activate(index:int) -> void:
	var dest:String=SLOTS[section][index][0]
	highlight(index)
	match dest:
		"camera":h.take_portrait()
		"follow":h.accompany()
		"rotation":h.visit_ui("rotation",{"group":h.target_group,"tab":2 if h.target_group in h.t.rotation.plans else 0})
		_:h.visit_ui(dest)

func key(code:int) -> bool:
	var step:=0
	match code:
		KEY_Q,KEY_PAGEUP:turn(section-1)
		KEY_E,KEY_PAGEDOWN:turn(section+1)
		KEY_LEFT:step=-1
		KEY_RIGHT:step=1
		KEY_UP:step=-4
		KEY_DOWN:step=4
		KEY_ENTER,KEY_KP_ENTER,KEY_SPACE:activate(selected)
		KEY_TAB,KEY_ESCAPE:h.back()
		_:
			for shelf in SLOTS:
				for item in shelf:
					if item[2].length()==1 and item[2].unicode_at(0)==code or item[2]=="F1" and code==KEY_F1:
						section=SLOTS.find(shelf)
						activate(shelf.find(item))
						return true
			return false
	if step!=0:
		highlight(posmod(selected+step,12))
		cells[selected].grab_focus()
	return true
