extends RefCounted

const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const Grid=preload("res://scripts/settlement/ui/PocketGrid.gd")
const Preview=preload("res://scripts/settlement/ui/Exhibit.gd")
const CATEGORIES:=["小镇核心","生产与农机","交通与生活"]
var h
var t:Town
var begin:Callable
var selected_tab:=0
var preview:Preview
var names:HBoxContainer
var description:VBoxContainer
var button_row:HBoxContainer
var primary:Button
var icons:Grid
var options:Control
var arrangement:Node
var shortcuts_panel:VBoxContainer
var extras_button:Button

func open(desk,items:Array,tab:int,focus:String,place:Callable,edit:Callable) -> void:
	h=desk
	t=h.t
	begin=place
	selected_tab=tab
	h.page_keys=key
	h.shade.color=Color(U.DARK,.139)
	h.modal_panel=U.box(h.shade,U.VOID,0,0,0)
	h.modal_panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	h.modal_panel.set_meta("dock","panorama")
	h.modal_panel.set_meta("dims",Vector2.ZERO)
	h._measure_panel()
	var overlay:=U.full(h.modal_panel)
	var top:=U.soft_edge(overlay,Color(U.DARK,.55))
	top.anchor_bottom=0.
	top.offset_bottom=127
	var base:=U.soft_edge(overlay,Color(U.DARK,.854))
	base.flip_v=true
	base.anchor_top=1.
	base.offset_top=-321
	var header:=U.row(overlay,12)
	header.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	header.offset_top=17
	header.offset_left=30
	header.offset_right=-32
	header.offset_bottom=74
	if not h.history.is_empty():U.button(header,"返回",h.back,U.PAPER,66,39,15)
	header.add_child(h.miniatures.card("ui_hammer",61,true))
	var title:=U.label(header,"小镇建设",25,U.PAPER,true)
	title.add_theme_font_override("font",U.title_font())
	U.shade_text(title,5,.85,2)
	U.spacer(header,8,1)
	U.button(header,"镇务",h.visit_ui.bind("city"),U.SUN,76,41)
	for shortcut in [["farmland","建造农田"],["north","开垦北原"],["outline","地块整理"]]:
		U.button(header,shortcut[1],h.visit_ui.bind(shortcut[0]),U.MINT if shortcut[0]=="farmland" else U.GLASS,104,41)
	extras_button=U.button(header,"更多   ›",_toggle,U.PAPER,87,41)
	U.spacer(header)
	var budget:=U.row(U.box(header,Color(U.PAPER,.96),17,5,30,U.CLOUD,5),10)
	budget.add_child(h.miniatures.card("ui_coin",42,true))
	U.label(budget,str(t.points),18,U.INK,true)
	budget.add_child(h.miniatures.card("ui_wood",38,true))
	U.label(budget,str(t.items.wood),17,U.INK,true)
	budget.add_child(h.miniatures.card("ui_stone",38,true))
	U.label(budget,str(t.items.stone),17,U.INK,true)
	U.label_button(header,"×","关闭",h.close,U.PAPER,43,43,24)
	_options(overlay,edit)
	_card(overlay)
	_belt(overlay,items,focus)

func _toggle() -> void:
	shortcuts_panel.visible=not shortcuts_panel.visible
	extras_button.text="收起   ‹" if shortcuts_panel.visible else "更多   ›"
	h.here.args.extra=shortcuts_panel.visible
	if shortcuts_panel.visible:U.appear(shortcuts_panel,.15)

func _options(parent:Node,edit:Callable) -> void:
	shortcuts_panel=U.col(parent,9)
	U.place(shortcuts_panel,.0,.0,29,100,168,398)
	for cmd in [["施工  "+str(t.projects.size()),h.visit_ui.bind("projects")],["田园装饰",h.visit_ui.bind("decor")],["收纳  "+str(t.layout.stored.size()),h.visit_ui.bind("stored")],["搬迁与拆除",edit],["北原六站  N",h.visit_ui.bind("districts")],["四季果园  O",h.visit_ui.bind("grove")],["派人采集",h.visit_ui.bind("staff",{"job":"wood"})]]:
		U.button(shortcuts_panel,cmd[0],cmd[1],U.PAPER,148,43,15)
	shortcuts_panel.hide()
	if h.here.args.get("extra",false):_toggle()

func _card(parent:Node) -> void:
	var card:=U.box(parent,Color(U.PAPER,.987),17,15,29,U.CLOUD,9)
	U.place(card,1.,.0,-389,94,356,465)
	var column:=U.col(card,7)
	names=U.row(column,8)
	var window:=U.box(column,Color("#E6EDFC"),0,0,21)
	preview=Preview.new()
	preview.mount(window,316,163)
	description=U.col(column,6)
	U.grow(description,true)
	button_row=U.row(column,8)

func _status(id:String) -> String:
	if t.active(id):return "运营中"
	if id in t.projects:return "施工中"
	if id in t.layout.stored and t.layout.stored[id].kind==id:return "已收纳"
	if t.requirement(id)!="":return "未解锁"
	if t.missing(C.cost(C.PROJECTS[id]))!="":return "缺材料"
	return "可建造"

func _belt(parent:Node,items:Array,focus:String) -> void:
	var bottom:=U.col(parent,11)
	U.place(bottom,.5,1.,-535,-218,1070,192)
	var tabs:=U.row(bottom,9)
	tabs.alignment=BoxContainer.ALIGNMENT_CENTER
	U.keycap(tabs,"Q")
	for i in CATEGORIES.size():
		var btn:=U.button(tabs,CATEGORIES[i],h.visit_ui.bind("build",{"tab":i},false),U.SUN if i==selected_tab else U.GLASS,153,42,16)
		btn.tooltip_text="切换图纸分类"
	U.keycap(tabs,"E")
	icons=Grid.new()
	icons.layout(bottom,items.size(),U.SUN,U.PAPER,12)
	var candidate:=""
	for id:String in items:
		var spec:Dictionary=C.PROJECTS[id]
		var status:=_status(id)
		if status=="可建造" and candidate=="":candidate=id
		var price:=str(spec.get("cost",0))+" 点"
		var note:=status if status in ["施工中","运营中","已收纳"] else price
		var badge:="可建" if status=="可建造" else "已建" if status=="运营中" else ""
		var thumb:TextureRect=h.miniatures.card(id,95,true)
		var hit:=icons.slot(id,spec.name,thumb,note,badge,U.SUN if status=="可建造" else U.TIDE,status=="未解锁",149,143)
		hit.tooltip_text=spec.effect
	icons.picked.connect(_inspect)
	if candidate=="":
		for id:String in items:
			if _status(id)=="缺材料":
				candidate=id
				break
	if candidate=="":candidate=items[0]
	icons.choose(focus if focus in items else candidate)

func _inspect(id:String) -> void:
	h.here.args.focus=id
	h.here.args.tab=selected_tab
	var spec:Dictionary=C.PROJECTS[id]
	var dims:=B.profile(id)
	var need:=t.requirement(id)
	var cost:=C.cost(spec)
	var expense:=t.missing(cost)
	var status:=_status(id)
	var available:=status=="可建造"
	var price:=C.pretty(cost)
	var work:="立即完工" if spec.work==0 else str(spec.work)+" 人班"
	U.remove_all(names)
	U.remove_all(description)
	U.remove_all(button_row)
	U.label(names,spec.name,21,U.INK,true,true)
	U.tag(names,status,U.MINT if available or status=="运营中" else U.CUSTARD,U.TIDE if available or status=="运营中" else U.CINNAMON,14)
	preview.present(id)
	U.wrap(description,spec.effect,15,U.INK)
	var footprint:=U.row(description,8)
	U.tag(footprint,"%d × %d 格"%[dims.w,dims.h],U.LILAC,U.IRIS,14)
	U.label(footprint,"%.2f ㎡"%(dims.w*dims.h*.25),14,U.MUTED,true)
	U.line(description)
	U.wrap(description,price+"　·　"+work,15,U.INK)
	if spec.get("score",0)>0:U.label(description,"建设值 +"+str(spec.score),14,U.TIDE,true)
	if status=="施工中":U.label(description,"还需 %d 人班"%t.projects[id].remaining,15,U.TIDE,true)
	elif status=="缺材料":U.wrap(description,expense,14,U.DANGER)
	elif status=="未解锁":U.wrap(description,need,14,U.CINNAMON)
	elif status=="已收纳":U.wrap(description,"可以放回河湾或北原。",14,U.TIDE)
	var action:Callable
	var caption:=""
	match status:
		"运营中":
			caption="管理设施"
			action=h.visit_ui.bind("property",{"id":id})
		"施工中":
			caption="继续施工"
			action=h.visit_ui.bind("projects",{"focus":id})
		"已收纳":
			caption="重新放置"
			action=begin.bind("move",id,t.layout.stored[id])
		_:
			caption="选址建造" if available else "查看预计占地"
			action=begin.bind("build",id,t.layout.candidate(id))
	U.button(button_row,"图纸详情",h.visit_ui.bind("blueprint",{"id":id}),U.SOFT,111,46)
	primary=U.button(button_row,caption,action,U.IRIS,0,46,16)
	U.grow(primary)
	primary.disabled=status=="未解锁"

func key(code:int) -> bool:
	if not is_instance_valid(icons):return false
	match code:
		KEY_Q,KEY_E:
			var flip:=posmod(selected_tab+(1 if code==KEY_E else -1),CATEGORIES.size())
			h.visit_ui("build",{"tab":flip},false)
		KEY_LEFT,KEY_RIGHT:
			var slot:=posmod(icons.ids.find(icons.current)+(1 if code==KEY_RIGHT else -1),icons.ids.size())
			icons.choose(icons.ids[slot])
			icons.cells[icons.current].grab_focus()
		KEY_ENTER,KEY_KP_ENTER:
			var focus:Control=h.get_viewport().gui_get_focus_owner()
			if focus!=null and not icons.is_ancestor_of(focus):return false
			if not primary.disabled:primary.pressed.emit()
		_:return false
	return true
