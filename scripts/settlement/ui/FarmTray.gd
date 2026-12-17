extends RefCounted

const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const F=preload("res://scripts/settlement/Fields.gd")
const River=preload("res://scripts/settlement/ui/RiverHUD.gd")
const Grid=preload("res://scripts/settlement/ui/PocketGrid.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const TIPS:={
	"smart":"成熟就收，空畦按种植历或当前选种播种，缺水便浇。",
	"water":"空畦也能提前浇水。18 点后浇水计入次日。",
	"sow":"播下当前选的种子。这次可以临时改种，不会修改种植历。",
	"harvest":"只收成熟的作物。仓库满了，人工收成可以暂存应急箱。",
	"fertilize":"播种前用堆肥养地，每份恢复 1 点肥力。",
	"look":"点开土壤和作物情况。右键单击也能查看。",
	"edit":"点建筑、田框、道路或装饰，安排搬迁或拆除。"
}
var h
var t:Town
var names:Dictionary
var tray:Grid
var detail:VBoxContainer
var accept:Button
var group:String
var confirm:Callable
var caption:Label
var message:Label
var seed_scroll:ScrollContainer

func seeds(host,action:Callable) -> void:
	h=host
	h.page_keys=key
	t=h.t
	confirm=action
	group=h.target_group if h.target_group in t.farm.groups() else "garden"
	h.panel_page("种子名录",F.region_name(group)+"　·　"+C.date(t.day),888,589)
	var top:=U.row(h.body,8)
	U.tag(top,C.SEASONS[C.season(t.day)]+"季",U.MINT,U.TIDE,15)
	U.label(top,"选好种子，再点空畦播种。已播下的作物可以跨季长完。",15,U.MUTED,false,true)
	top.add_child(h.miniatures.card("ui_coin",36,true))
	U.label(top,str(t.points)+" 点",17,U.INK,true)
	var row:=U.row(h.body,17)
	var left:=U.col(row,10,true)
	left.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	seed_scroll=ScrollContainer.new()
	var shelf:=seed_scroll
	shelf.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	shelf.custom_minimum_size=Vector2(515,312)
	U.grow(shelf)
	left.add_child(shelf)
	tray=Grid.new()
	tray.layout(shelf,4)
	var all:=C.CROPS.keys()
	var available:=all.filter(func(id):return t.farm.seed_issue(t,id,group)=="")
	var show_all:bool=h.here.args.get("all_seeds",false) or available.is_empty()
	var items:=available+all.filter(func(id):return id not in available) if show_all else available
	U.button(top,"仅看适种" if show_all else "全部 %d 种"%all.size(),_toggle_seeds.bind(not show_all),U.SOFT,105,36,14)
	for id:String in items:
		var crop:Dictionary=C.CROPS[id]
		var why:=t.farm.seed_issue(t,id,group)
		var badge:="在用" if id==t.farm.selected else ("偏好" if id==t.farm.preferred else "")
		var cost:="免费" if crop.seed==0 else "%d 点"%crop.seed
		var note:="暂不可种" if why!="" else cost+" · "+str(crop.days)+" 天"
		var btn:=tray.slot(id,crop.name,h.miniatures.card("sample_"+id,91,true),note,badge,U.SUN if badge=="偏好" else U.TIDE,why!="",119,152)
		btn.tooltip_text=why if why!="" else crop.name+"　·　适合"+F.seasons(id)+"季"
	var note:=U.row(U.box(left,U.CUSTARD,13,8,19),10)
	note.add_child(h.miniatures.card("ui_altar",42,true))
	U.wrap(note,"祭坛今天偏爱"+C.name_of(t.farm.preferred)+"，前 12 份献祭加价 25%。换着种有机会提高品质。",14,U.CINNAMON)
	var paper:=U.box(row,U.MINT,18,11,28)
	paper.custom_minimum_size.x=293
	detail=U.col(paper,7)
	detail.alignment=BoxContainer.ALIGNMENT_CENTER
	h.footer("查看田况",h.visit_ui.bind("field",{"group":group}),U.SOFT)
	h.footer("种植历   C",h.visit_ui.bind("rotation",{"group":group}),U.MINT)
	accept=h.footer("选用",_apply,U.IRIS,292)
	tray.picked.connect(_variety)
	var selected:String=h.here.args.get("inspect",t.farm.selected)
	tray.choose(selected if selected in items else items[0])
	if is_instance_valid(tray.cells.get(tray.current)):shelf.ensure_control_visible.call_deferred(tray.cells[tray.current])

func _toggle_seeds(value:bool) -> void:
	h.here.args.all_seeds=value
	h.redraw()

func _variety(id:String) -> void:
	h.here.args.inspect=id
	U.remove_all(detail)
	var info:Dictionary=C.CROPS[id]
	var issue:=t.farm.seed_issue(t,id,group)
	var fee:=int(info.seed)
	var days:=int(info.days)
	var faster:=days>=3 and t.districts.trained(t,"sun_nursery")
	var harvest_date:=t.day+days+int(t.minute>=1080)
	var token:TextureRect=h.miniatures.card("parcel_"+id,96,true)
	token.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	detail.add_child(token)
	var nameplate:=U.row(detail,9)
	nameplate.alignment=BoxContainer.ALIGNMENT_CENTER
	U.label(nameplate,info.name,23,U.INK,true)
	if id==t.farm.preferred:U.tag(nameplate,"今日偏好",U.SUN,U.CINNAMON)
	var months:=U.row(detail,6)
	months.alignment=BoxContainer.ALIGNMENT_CENTER
	for i in 4:
		var ok:bool=i in info["in"]
		var tag:=U.tag(months,C.SEASONS[i],U.TIDE if ok else Color(U.CLOUD,.76),U.CLOUD if ok else U.MUTED,14)
		tag.tooltip_text="适宜露天播种" if ok else "露天不适宜，可用温室"
		tag.mouse_filter=Control.MOUSE_FILTER_PASS
	U.spacer(detail,0,2)
	for pair in [["每畦种子",str(fee)+" 点" if fee else "免费"],["首熟天数","%d 至 %d 天"%[days-1,days] if faster else str(days)+" 天"],["每畦收成",str(info["yield"])+" 份"],["每份基础价",str(info.price)+" 点"]]:
		var row:=U.row(detail,5)
		U.label(row,pair[0],15,U.MUTED,false,true)
		U.label(row,pair[1],16,U.INK,true)
	var note:="今天播种，每日浇水，预计 "+C.date(harvest_date)+" 成熟。"
	if faster:note="肥力至少 2 时，首熟能提前一天。"
	if id=="tomato":
		note+=("两天后可二采。" if group=="glass" or C.season(harvest_date)==1 else "露天跨季只能采一次。") if not faster else "番茄再收时间不变。"
	if id=="bean":note+="青豆还能养地。"
	if C.crop_trait(id)!="":note+="\n"+C.crop_trait(id)
	if issue!="":note=issue
	elif fee>t.points:note+="目前点数不够，播种时需补足。"
	U.wrap(detail,note,14,U.DANGER if issue!="" else U.TIDE)
	accept.disabled=issue!=""
	accept.text=("选用"+info.name+"    ›") if issue=="" else "暂不可种"
	accept.tooltip_text=issue

func tools(host,ops:Dictionary,action:Callable) -> void:
	h=host
	h.page_keys=key
	t=h.t
	names=ops
	confirm=action
	h.shade.color=Color(U.DARK,.23)
	h.modal_panel=U.box(h.shade,Color(U.PAPER,.984),24,19,34,U.CLOUD,10)
	h.modal_panel.set_meta("dock","tray")
	h.modal_panel.set_meta("dims",Vector2(966,236))
	h._measure_panel()
	var column:=U.col(h.modal_panel,13)
	var top:=U.row(column,11)
	if not h.history.is_empty():U.button(top,"返回",h.back,U.SOFT,62,38,15)
	caption=U.label(top,"田间工具",20,U.TIDE,true)
	message=U.wrap(top,"",15,U.INK)
	message.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	accept=U.button(top,"使用",_apply,U.TIDE,134,48,16)
	U.label_button(top,"×","关闭",h.close,U.SOFT,41,41,25)
	tray=Grid.new()
	tray.layout(column,7)
	var ordered:=River.QUICK+["fertilize","edit"]
	for i in ordered.size():
		var id:String=ordered[i]
		var btn:=tray.slot(id,names[id],h.miniatures.card(River.TOOLS[id],91,true),"","使用中" if h.action_kind==id else "",U.TIDE,false,103,132)
		if i<5:
			var number:=U.keycap(btn,str(i+1))
			U.place(number,0.,0.,6,6,26,27)
		btn.tooltip_text=TIPS[id]
	tray.picked.connect(_tool)
	tray.choose(h.action_kind)

func _tool(id:String) -> void:
	caption.text="铜长嘴壶" if id=="water" and t.copper_can else names[id]
	message.text=TIPS[id]
	accept.text="使用"+{"smart":"随手模式","water":"水壶","sow":"种子袋","harvest":"镰刀","look":"放大镜","edit":"卷尺","fertilize":"堆肥箱"}.get(id,names[id])

func _apply() -> void:
	if not accept.disabled:confirm.call(tray.current)

func key(code:int) -> bool:
	if not is_instance_valid(tray) or not tray.is_visible_in_tree():return false
	if h.mode=="tools" and code>=KEY_1 and code<=KEY_5:
		confirm.call(River.QUICK[code-KEY_1])
		return true
	var offset:=0
	match code:
		KEY_LEFT:offset=-1
		KEY_RIGHT:offset=1
		KEY_UP:offset=-tray.columns
		KEY_DOWN:offset=tray.columns
		KEY_ENTER,KEY_KP_ENTER:
			var focus:Control=h.get_viewport().gui_get_focus_owner()
			if focus!=null and not tray.is_ancestor_of(focus):return false
			_apply()
			return true
		_:return false
	var id:String=tray.ids[posmod(tray.ids.find(tray.current)+offset,tray.ids.size())]
	tray.choose(id)
	tray.cells[id].grab_focus()
	if h.mode=="seeds" and is_instance_valid(seed_scroll):seed_scroll.ensure_control_visible(tray.cells[id])
	return true
