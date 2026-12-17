extends GridContainer

## A disabled recipe/seed is still inspectable. The action in its description 
## explains why it is unavailable. No button here writes to a save.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
signal picked(id:String)
var current:=""
var ids:=[]
var surfaces:Dictionary={}
var captions:Dictionary={}
var cells:Dictionary={}
var accent:=U.TIDE
var tint:=U.MINT

func layout(parent:Node,count:int,ink:=U.TIDE,sheet:=U.MINT,gap:=10) -> void:
	columns=count
	accent=ink
	tint=sheet
	add_theme_constant_override("h_separation",gap)
	add_theme_constant_override("v_separation",gap)
	size_flags_horizontal=Control.SIZE_EXPAND_FILL
	mouse_filter=Control.MOUSE_FILTER_PASS
	parent.add_child(self)

func slot(id:String,words:String,shape:TextureRect,sub:="",badge:="",bg:=U.SUN,dim:=false,min_w:=106,min_h:=136) -> Button:
	var b:=U.hit(self,words,choose.bind(id),min_w,min_h,26,.039)
	U.grow(b)
	b.focus_entered.connect(func():
		if not b.is_hovered():choose(id))
	var backing:=U.shape(b,U.SOFT,25)
	shape.modulate=Color(1.,1.,1.,.54 if dim else 1.)
	b.add_child(shape)
	var area:=min_h-53 if not sub.is_empty() else min_h-32
	U.place(shape,.5,.0,-shape.size.x*.5,(area-shape.size.y)*.5+3.,shape.size.x,shape.size.y)
	var nameplate:=U.centered(b,words,16,U.INK)
	nameplate.clip_text=true
	nameplate.anchor_top=1.
	nameplate.offset_top=-(57 if sub!="" else 34)
	nameplate.offset_bottom=-(30 if sub!="" else 7)
	if sub!="":
		var line:=U.centered(b,sub,13,U.MUTED)
		line.clip_text=true
		line.anchor_top=1.
		line.offset_top=-31
		line.offset_bottom=-9
	if badge!="":
		var tag:=U.tag(b,badge,bg,U.ink_on(bg),12)
		var plaque:=tag.get_parent() as PanelContainer
		plaque.mouse_filter=Control.MOUSE_FILTER_IGNORE
		plaque.add_theme_stylebox_override("panel",U.frame(bg,7,2,14,U.CLOUD,2))
		U.place(plaque,1.,.0,-5,5,0,22)
	ids.append(id)
	cells[id]=b
	surfaces[id]=backing
	captions[id]=nameplate
	return b

func choose(id:String) -> void:
	if not cells.has(id) or current==id:return
	if current!="":
		surfaces[current].add_theme_stylebox_override("panel",U.frame(U.SOFT,0,0,25))
		captions[current].add_theme_color_override("font_color",U.INK)
	current=id
	var face:=U.frame(tint,0,0,25,accent,3)
	face.set_border_width_all(2)
	surfaces[id].add_theme_stylebox_override("panel",face)
	captions[id].add_theme_color_override("font_color",U.INK if accent==U.SUN else accent)
	picked.emit(id)
