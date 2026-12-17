extends RefCounted

## 河湾空邮手账。主操作、选择态、说明和告警在标题、地图和各个内页上共用语义。
const DARK:=Color("#27375D")
const INK:=Color("#293754")
const IRIS:=Color("#485ABC")
const TIDE:=Color("#157474")
const FOAM:=Color("#85D9CB")
const MINT:=Color("#D9F4EA")
const CLOUD:=Color("#FFFFFF")
const SUN:=Color("#FFD765")
const CORAL:=Color("#FF846A")
const CINNAMON:=Color("#975126")
const DANGER:=Color("#BA3D4C")
const BLUSH:=Color("#FFE1D8")
const SOFT:=Color("#EBF1FB")
const LINE:=Color("#D6E0F1")
const PAPER:=Color("#FFFEF9")
const MUTED:=Color("#536581")
const DIM:=Color(.082,.135,.278,.54)
const VOID:=Color(0,0,0,0)
const SKY:=Color("#8198F3")
const WATER:=Color("#A8EAE5")
const LILAC:=Color("#EBE7FF")
const CUSTARD:=Color("#FFF0C2")
const KEY:=Color("#354368")
const GLASS:=Color(.102,.169,.333,.81)
const STATES:=["normal","hover","pressed","disabled","hover_pressed","focus"]
static var heavy:FontVariation
static var display:FontVariation
static var figures:SystemFont
static var reduced:=false
static var _theme:Theme

static func typeface(weight:int) -> SystemFont:
	var font:=ThemeHelper.get_chinese_font().duplicate() as SystemFont
	font.font_names=PackedStringArray(["PingFang SC","Hiragino Sans GB","Microsoft YaHei","Noto Sans CJK SC","Source Han Sans SC","WenQuanYi Micro Hei","Sans-Serif"])
	font.font_weight=weight
	return font

static func heavy_font(weight:int,amount:float) -> FontVariation:
	var result:=FontVariation.new()
	result.base_font=typeface(weight)
	result.variation_embolden=amount
	return result

static func title_font() -> FontVariation:
	if display==null:display=heavy_font(890,.83)
	return display

static func bold() -> FontVariation:
	if heavy==null:heavy=heavy_font(660,.41)
	return heavy

static func numbers() -> SystemFont:
	if figures==null:
		figures=typeface(790)
		figures.font_names=PackedStringArray(["Avenir Next","Trebuchet MS","Arial","Sans-Serif"])
	return figures

static func theme() -> Theme:
	if _theme!=null:return _theme
	_theme=ThemeHelper.get_global_theme().duplicate()
	_theme.set_stylebox("panel","TooltipPanel",frame(GLASS,13,8,15,Color(CLOUD,.26),4))
	_theme.set_color("font_color","TooltipLabel",CLOUD)
	_theme.set_font_size("font_size","TooltipLabel",15)
	_theme.set_stylebox("normal","LineEdit",frame(SOFT,17,9,18))
	_theme.set_stylebox("focus","LineEdit",frame(VOID,17,9,18,IRIS))
	_theme.set_color("font_color","LineEdit",INK)
	_theme.set_color("caret_color","LineEdit",IRIS)
	_theme.set_color("selection_color","LineEdit",Color(SKY,.49))
	_theme.set_stylebox("background","ProgressBar",frame(LINE,0,0,12))
	_theme.set_stylebox("fill","ProgressBar",frame(TIDE,0,0,12))
	return _theme

static func frame(fill:Color,h:=12,v:=10,r:=14,line:=VOID,shade:=0) -> StyleBoxFlat:
	var style:=StyleBoxFlat.new()
	style.bg_color=fill
	style.set_corner_radius_all(r)
	style.corner_detail=12
	style.anti_aliasing_size=1.2
	if line.a>.001:
		style.set_border_width_all(1)
		style.border_color=line
	style.content_margin_left=h
	style.content_margin_right=h
	style.content_margin_top=v
	style.content_margin_bottom=v
	if shade>0:
		style.shadow_size=shade
		style.shadow_color=Color(.067,.123,.274,.19)
		style.shadow_offset=Vector2(0,shade*.62)
	return style

static func box(parent:Node,color:=PAPER,x:=12,y:=10,r:=14,line:=VOID,shadow:=0) -> PanelContainer:
	var control:=PanelContainer.new()
	control.add_theme_stylebox_override("panel",frame(color,x,y,r,line,shadow))
	parent.add_child(control)
	return control

static func row(parent:Node,gap:=8,fill:=false) -> HBoxContainer:
	var b:=HBoxContainer.new()
	b.add_theme_constant_override("separation",gap)
	b.mouse_filter=Control.MOUSE_FILTER_IGNORE
	if fill:b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(b)
	return b

static func col(parent:Node,gap:=8,fill:=false) -> VBoxContainer:
	var b:=VBoxContainer.new()
	b.add_theme_constant_override("separation",gap)
	b.mouse_filter=Control.MOUSE_FILTER_IGNORE
	if fill:b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(b)
	return b

static func grow(control:Control,vert:=false):
	if vert:control.size_flags_vertical=Control.SIZE_EXPAND_FILL
	else:control.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	return control

static func size_of(control:Control,w:float,h:=.0):
	control.custom_minimum_size=Vector2(w,h)
	return control

static func label(parent:Node,txt:String,px:=15,color:=INK,fat:=false,fill:=false) -> Label:
	var l:=Label.new()
	l.text=txt
	l.add_theme_color_override("font_color",color)
	l.add_theme_font_size_override("font_size",px)
	l.mouse_filter=Control.MOUSE_FILTER_IGNORE
	if fat:l.add_theme_font_override("font",bold())
	if fill:l.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	l.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l

static func wrap(parent:Node,txt:String,px:=15,color:=MUTED) -> Label:
	var l:=label(parent,txt,px,color,false,true)
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_constant_override("line_spacing",3)
	return l

static func ink_on(color:Color) -> Color:
	if color==SUN:return Color("#56391A")
	if color==BLUSH:return DANGER
	if color==MINT:return Color("#195F62")
	if color==SOFT:return KEY
	if color in [IRIS,TIDE,DARK,DANGER] or color.a<.3 or color.srgb_to_linear().get_luminance()<.205:return CLOUD
	return INK

static func paint(btn:Button,color:Color,px:=15,r:=22) -> void:
	var fg:=ink_on(color)
	var bright:=fg!=CLOUD
	var primary:=color in [IRIS,TIDE,DARK,SUN,DANGER,CORAL]
	for state:String in STATES:
		var bg:=color
		var line:=VOID
		var raised:=primary
		match state:
			"focus":
				bg=VOID
				line=IRIS if bright else SUN
				raised=false
			"hover":
				bg=color.lightened(.126) if not bright or color==SUN else color.lerp(WATER,.48)
				raised=true
			"pressed","hover_pressed":
				bg=color.darkened(.089)
				raised=false
			"disabled":
				bg=Color("#E9EDF4")
				raised=false
		if color.a<.42:
			raised=false
			if state=="hover" or state=="pressed":bg=Color(CLOUD,.19)
		var style:=frame(bg,11,5,r,line,3 if raised else 0)
		if raised:
			style.shadow_offset=Vector2(0,2)
			style.shadow_color=Color(DARK,.117)
		if state=="focus":
			style.set_border_width_all(2)
			style.set_expand_margin_all(2.)
		elif state!="disabled" and color.a>.6 and bg.a>.55:
			style.border_width_bottom=3 if raised else 1
			style.border_color=bg.lerp(DARK,.16 if raised else .058)
		btn.add_theme_stylebox_override(state,style)
		btn.add_theme_color_override("font_"+state+"_color",Color("#68748A") if state=="disabled" else fg)
	btn.add_theme_color_override("font_color",fg)
	btn.add_theme_font_size_override("font_size",px)
	btn.add_theme_font_override("font",bold())

## Only scale buttons that have room around them. Geometry, hit testing and 
## automatic layout never depend on a Tween finishing.
static func spring(control:Control,factor:float,duration:=.12) -> void:
	if not control.is_inside_tree():return
	if control.has_meta("lift"):
		var old:Tween=control.get_meta("lift")
		if old and old.is_valid():old.kill()
	if reduced:
		control.scale=Vector2.ONE
		return
	control.pivot_offset=control.size*.5
	var tween:=control.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(control,"scale",Vector2.ONE*factor,duration)
	control.set_meta("lift",tween)

static func tactile(btn:Button,strength:=.04) -> void:
	btn.mouse_entered.connect(func():
		if not btn.disabled:spring(btn,1.+strength))
	btn.mouse_exited.connect(spring.bind(btn,1.))
	btn.button_down.connect(spring.bind(btn,.969,.066))
	btn.button_up.connect(func():spring(btn,1.+strength if btn.is_hovered() else 1.))

static func shade_text(view:Control,radius:=4,opacity:=.48,y:=2) -> void:
	view.add_theme_constant_override("outline_size",radius)
	view.add_theme_color_override("font_outline_color",Color(DARK,opacity*.65))
	view.add_theme_color_override("font_shadow_color",Color(DARK,opacity))
	view.add_theme_constant_override("shadow_offset_x",0)
	view.add_theme_constant_override("shadow_offset_y",y)
	view.add_theme_constant_override("shadow_outline_size",radius)

static func button(parent:Node,txt:String,cb:Callable,color:=SOFT,width:=0,height:=39,px:=15) -> Button:
	var b:=Button.new()
	b.text=txt
	b.custom_minimum_size=Vector2(width,height)
	b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.focus_mode=Control.FOCUS_ALL
	b.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	if cb.is_valid():b.pressed.connect(cb)
	else:b.disabled=true
	paint(b,color,px)
	if height>=44:tactile(b,.019)
	parent.add_child(b)
	return b

static func spacer(parent:Node,width:=0,height:=0) -> Control:
	var s:=Control.new()
	s.mouse_filter=Control.MOUSE_FILTER_IGNORE
	s.custom_minimum_size=Vector2(width,height)
	if width==0 and height==0:
		s.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		s.size_flags_vertical=Control.SIZE_EXPAND_FILL
	parent.add_child(s)
	return s

static func line(parent:Node,color:=LINE) -> ColorRect:
	var block:=ColorRect.new()
	block.color=color
	block.custom_minimum_size=Vector2(1,1)
	block.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(block)
	return block

static func full(parent:Node,color:=VOID) -> ColorRect:
	var block:=ColorRect.new()
	block.color=color
	block.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(block)
	block.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return block

static func place(control:Control,ax:float,ay:float,x:float,y:float,w:float,h:float) -> void:
	control.anchor_left=ax
	control.anchor_right=ax
	control.anchor_top=ay
	control.anchor_bottom=ay
	control.offset_left=x
	control.offset_top=y
	control.offset_right=x+w
	control.offset_bottom=y+h
	control.grow_horizontal=Control.GROW_DIRECTION_BOTH if ax==.5 else (Control.GROW_DIRECTION_BEGIN if ax==1. else Control.GROW_DIRECTION_END)
	control.grow_vertical=Control.GROW_DIRECTION_BOTH if ay==.5 else (Control.GROW_DIRECTION_BEGIN if ay==1. else Control.GROW_DIRECTION_END)

static func scroll(parent:Node,height:=0) -> ScrollContainer:
	var pane:=ScrollContainer.new()
	pane.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	pane.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_AUTO
	pane.custom_minimum_size.y=height
	pane.size_flags_vertical=Control.SIZE_EXPAND_FILL
	pane.follow_focus=true
	parent.add_child(pane)
	var rail:=pane.get_v_scroll_bar()
	rail.add_theme_stylebox_override("scroll",frame(SOFT,4,2,6))
	for k in ["grabber","grabber_highlight","grabber_pressed"]:
		rail.add_theme_stylebox_override(k,frame(SKY if k=="grabber" else IRIS,4,10,8))
	return pane

static func remove_all(parent:Node) -> void:
	for child in parent.get_children():
		parent.remove_child(child)
		child.queue_free()

static func appear(control:Control,duration:=.16) -> void:
	if reduced:
		control.modulate.a=1.
		return
	control.modulate.a=0.
	control.create_tween().tween_property(control,"modulate:a",1.,duration)

static func tag(parent:Node,title:String,color:=MINT,fg:=IRIS,px:=13) -> Label:
	var frame_box:=box(parent,color,10,4,17)
	frame_box.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	frame_box.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	return label(frame_box,title,px,fg,true)

const Keycap=preload("res://scripts/settlement/ui/Keycap.gd")
const Copy=preload("res://scripts/settlement/ui/BreezeCopy.gd")

static func keycap(parent:Node,key:String,dark:=false) -> Control:
	var view:=Keycap.new()
	parent.add_child(view)
	view.setup(key,dark)
	view.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	return view

## Icon controls keep the native label for focus, accessibility and shortcuts.
## The face is independent so the control does not reflow when a count changes.
static func hit(parent:Node,txt:String,cb:Callable,w:float,h:float,r:=24,lift:=.045) -> Button:
	var btn:=Button.new()
	btn.clip_text=true
	btn.text=txt
	btn.focus_mode=Control.FOCUS_ALL
	btn.custom_minimum_size=Vector2(w,h)
	btn.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	btn.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	btn.add_theme_color_override("font_color",VOID)
	btn.add_theme_font_size_override("font_size",1)
	for state:String in STATES:
		var style:=frame(Color(CLOUD,.17) if state=="hover" else VOID,0,0,r)
		if state=="focus":
			style.set_border_width_all(2)
			style.border_color=SUN
			style.set_expand_margin_all(2.)
		btn.add_theme_stylebox_override(state,style)
		btn.add_theme_color_override("font_"+state+"_color",VOID)
	if cb.is_valid():btn.pressed.connect(cb)
	else:btn.disabled=true
	if lift>0:tactile(btn,lift)
	parent.add_child(btn)
	return btn

static func shape(parent:Node,color:Color,r:=24,line:=VOID,shadow:=0) -> Panel:
	var sheet:=Panel.new()
	sheet.mouse_filter=Control.MOUSE_FILTER_IGNORE
	sheet.add_theme_stylebox_override("panel",frame(color,0,0,r,line,shadow))
	parent.add_child(sheet)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return sheet

static func centered(parent:Node,txt:String,px:=15,fg:=INK,fat:=true) -> Label:
	var copy:=label(parent,txt,px,fg,fat)
	copy.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	copy.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return copy

static func soft_edge(parent:Node,color:Color,vertical:=true) -> TextureRect:
	var grad:=GradientTexture2D.new()
	grad.gradient=Gradient.new()
	grad.gradient.set_color(0,color)
	grad.gradient.set_color(1,Color(color,0.))
	grad.gradient.interpolation_mode=Gradient.GRADIENT_INTERPOLATE_CUBIC
	grad.width=4 if vertical else 192
	grad.height=192 if vertical else 4
	grad.fill_from=Vector2.ZERO
	grad.fill_to=Vector2.DOWN if vertical else Vector2.RIGHT
	var block:=TextureRect.new()
	block.mouse_filter=Control.MOUSE_FILTER_IGNORE
	block.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	block.texture=grad
	parent.add_child(block)
	block.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return block

static func middle(control:Control,w:float,h:float,dx:=0.,dy:=0.) -> void:
	place(control,.5,.5,dx-w*.5,dy-h*.5,w,h)

const Stock=preload("res://scripts/settlement/ui/Stationery.gd")
static func stationery(host:Control,main:=IRIS,detail:=SUN,heading:=true,holes:=false) -> Stock:
	var sheet:=Stock.new()
	sheet.setup(host,main,detail,heading,holes)
	return sheet

static func label_button(parent:Node,copy:String,btn_text:String,cb:Callable,color:Color,w:=0,h:=42,px:=15) -> Button:
	var btn:=hit(parent,btn_text,cb,w,h,22,.055)
	shape(btn,color,22,Color(CLOUD,.75),4)
	centered(btn,copy,px,ink_on(color))
	return btn

static func track(parent:Node,value:float,max_value:float,color:Color,width:=66,height:=6,back:=LINE) -> ProgressBar:
	var meter:=ProgressBar.new()
	meter.max_value=maxf(1.,max_value)
	meter.value=value
	meter.show_percentage=false
	meter.mouse_filter=Control.MOUSE_FILTER_IGNORE
	meter.custom_minimum_size=Vector2(width,height)
	meter.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	meter.add_theme_stylebox_override("background",frame(back,0,0,height))
	meter.add_theme_stylebox_override("fill",frame(color,0,0,height))
	parent.add_child(meter)
	return meter
