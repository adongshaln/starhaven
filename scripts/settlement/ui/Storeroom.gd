extends RefCounted

## The altar and supply room share one inventory model with filters. Looking at
## a pile or visiting a related facility does not reserve or consume stock.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const Notes=preload("res://scripts/settlement/ui/MaterialNotes.gd")
const Grid=preload("res://scripts/settlement/ui/PocketGrid.gd")
const SUPPLIES:=[
	["wood","stone","stalk","humus","loam"],
	["copper","iron","coal","quartz","bronze","steel","seaglass"],
	["flour","bread","bento","water"],
	["cherry_jam","peach_jar","apple_ring","citrus_tea"]]
const NAMES:=["木石建材","矿物金属","加工补给","果坊成品"]
var h
var t:Town
var material:=false
var grid:Grid
var side:VBoxContainer
var category:=-1
var available_only:=false
var previous_id:=""
var options:Dictionary

static func art(key:String) -> String:
	return ("sample_" if key in SUPPLIES[3] else "ui_")+key

func show(desk,args:Dictionary) -> void:
	h=desk
	t=h.t
	options=args
	h.page_keys=key
	material=args.get("items",false)
	category=clampi(args.get("type",-1),-1,3)
	available_only=args.get("own",false)
	previous_id=args.get("selected","")
	h.panel_page("仓库" if material else "星穗祭坛","小镇点数 %d　·　农产 %d / %d"%[t.points,t.farm.count(),t.capacity()],943,674)
	h.tab("收成与献祭",h.visit_ui.bind("altar",{},false),not material)
	h.tab("木石与加工品",h.visit_ui.bind("altar",{"items":true},false),material)
	var hero:=U.row(h.body,7)
	if material:_categories(hero)
	else:_status(hero)
	var region:=U.row(h.body,18)
	var shelf:=U.col(region,7,true)
	var panel:=U.box(region,U.MINT,18,13,26)
	panel.custom_minimum_size=Vector2(302,387)
	side=U.col(panel,8)
	side.alignment=BoxContainer.ALIGNMENT_CENTER
	grid=Grid.new()
	grid.layout(shelf,5 if material else 4,U.TIDE,U.MINT,8)
	grid.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	if material:_stock()
	else:_harvest(shelf)
	if grid.ids.size()>0:
		grid.picked.connect(_select)
		grid.choose(previous_id if previous_id in grid.ids else grid.ids[0])
	else:
		var model:TextureRect=h.miniatures.card("ui_basket",124,true)
		model.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
		side.add_child(model)
		U.wrap(side,"仓库里还没有收成。去田间找找金色的麦穗吧。",17,U.INK)
		U.button(side,"看看田地",h.visit_ui.bind("field"),U.TIDE,0,46,16)
	if material:
		if t.achieved("fruit_house"):h.footer("林间果坊",h.visit_ui.bind("preserves"),U.MINT)
		h.footer("下矿采集",h.visit_ui.bind("mines"),U.SOFT)
		h.footer("去建设簿",h.visit_ui.bind("build"),U.IRIS)
		return
	if t.achieved("kitchen"):h.footer("河湾集市",h.visit_ui.bind("market"),U.MINT)
	if t._count_permanent()==0:h.footer("恢复田地或借田",h.visit_ui.bind("reopen"),U.SUN)
	h.footer("查看账本",h.visit_ui.bind("ledger"),U.SOFT)
	h.footer("准备晚餐",h.visit_ui.bind("kitchen"),U.IRIS)

func _status(hero:HBoxContainer) -> void:
	var count:=t.farm.count()
	U.tag(hero,"今日偏好　"+C.name_of(t.farm.preferred)+"   +25%",U.CUSTARD,U.CINNAMON,15)
	if t.farm.bonus_today:U.tag(hero,"幸福 +10%",U.MINT,U.TIDE,14)
	if count>t.capacity():
		U.label(hero,"应急箱 "+str(count-t.capacity())+" 份，腾出空间后可恢复自动收获",14,U.DANGER,true,true)
	else:
		U.label(hero,"各前 12 份享正常价和偏好，超出按批量价。",14,U.MUTED,false,true)
	var meter:=U.track(hero,count,t.capacity(),U.CORAL if count>t.capacity() else U.TIDE,97,8)
	meter.tooltip_text="仓容 %d / %d"%[count,t.capacity()]
	U.button(hero,"看全部" if available_only else "只看已有",_switch,U.SOFT,98,36,14)

func _switch() -> void:
	options.own=not available_only
	h.redraw(false)

func _categories(hero:HBoxContainer) -> void:
	for i in range(-1,4):
		var title:String="全部" if i<0 else NAMES[i]
		var args:={"items":true,"type":i}
		var b:=U.button(hero,title,h.visit_ui.bind("altar",args,false),U.MINT if i==category else U.SOFT,0,36,15)
		U.grow(b)

func _stock() -> void:
	for i in SUPPLIES.size():
		if category!=-1 and category!=i:continue
		for id:String in SUPPLIES[i]:
			var n:=int(t.items.get(id,0))
			var tag:=str(n)
			var glyph:TextureRect=h.miniatures.card(art(id),64,true)
			var button:=grid.slot(id,C.ITEMS[id],glyph,"",tag,U.TIDE if n>0 else U.CLOUD,n==0,99,96)
			button.tooltip_text=Notes.NOTES[id]

func _harvest(shelf:VBoxContainer) -> void:
	var items:=t.farm.storage.keys()
	items.sort_custom(func(a,b):return int(t.farm.quantity(a)>0)>int(t.farm.quantity(b)>0))
	for id:String in items:
		var n:=t.farm.quantity(id)
		if available_only and n==0:continue
		var reserved:=int(t.farm.reserves[id])
		var name:=C.name_of(id)
		var label:="预留 %d 份"%reserved if reserved>0 else "%d 点 / 份"%t.farm.unit_price(id,0,t.farm.sold.get(id,0)>=12)
		var button:=grid.slot(id,name,h.miniatures.card(C.packaged(id),79,true),label,str(n),U.SUN if n>0 else U.CLOUD,n==0,120,132)
		button.tooltip_text=name+"　·　现有 %d 份，可献 %d 份"%[n,t.farm.available(id)]
	if grid.ids.is_empty():U.wrap(shelf,"今天的篮子还空着。按「看全部」可以查看所有作物的价格。",16,U.MUTED)

func _select(id:String) -> void:
	options.selected=id
	U.remove_all(side)
	var icon:TextureRect=h.miniatures.card(art(id) if material else C.packaged(id),132 if material else 104,true)
	icon.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	side.add_child(icon)
	var nameplate:=U.row(side,8)
	nameplate.alignment=BoxContainer.ALIGNMENT_CENTER
	if material:
		U.label(nameplate,C.ITEMS[id],22,U.INK,true)
		U.tag(nameplate,"×"+str(t.items.get(id,0)),U.PAPER,U.TIDE,15)
		U.wrap(side,Notes.NOTES[id],16,U.INK)
		U.spacer(side,0,5)
		var routes:={"loam":["建造农田","farmland",{}],"wood":["派人采木","staff",{"job":"wood"}],"stone":["派人采石","staff",{"job":"stone"}],
			"stalk":["建设堆肥设施","build",{"focus":"compost"}],"humus":["田况与施肥","field",{}],
			"water":["供水与喷灌","irrigation",{}],"seaglass":["河湾码头","sea",{}],
			"flour":["安排磨面","staff",{"job":"flour"}],"bread":["安排烘焙","staff",{"job":"bread"}],"bento":["去食堂","kitchen",{}]}
		var dest:Array=routes.get(id,["林间果坊","preserves",{}] if id in SUPPLIES[3] else ["去看矿务","mines",{}])
		U.button(side,dest[0],h.visit_ui.bind(dest[1],dest[2]),U.TIDE,0,47,16)
		return
	var total:=t.farm.quantity(id)
	var free:=t.farm.available(id)
	U.label(nameplate,C.name_of(id),22,U.INK,true)
	U.tag(nameplate,"×"+str(total),U.PAPER,U.TIDE,15)
	for grade in 3:
		var row:=U.row(side,7)
		U.label(row,C.GRADES[grade],15,U.INK,true,true)
		U.label(row,"%d 份"%t.farm.grade_count(id,grade),15,U.INK,true)
		var money:=U.label(row,"%d 点 / 份"%t.farm.unit_price(id,grade,t.farm.sold.get(id,0)>=12),14,U.MUTED)
		money.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		U.size_of(money,101)
	if total>0:
		var shelf:=U.row(side,8)
		U.wrap(shelf,"可献 %d 份\n已预留 %d 份"%[free,t.farm.reserves[id]],15,U.TIDE)
		U.button(shelf,"预留",h.visit_ui.bind("sale",{"crop":id,"reserve":true}),U.PAPER,91,42,15)
		var sale:=U.button(side,"献祭   +%d 点"%t.farm.quote(id,free).get("payment",0),h.visit_ui.bind("sale",{"crop":id}),U.TIDE,0,48,17)
		sale.disabled=free==0
		sale.tooltip_text="全部收成都已预留" if free==0 else "打开确认单，调整份数和品质"
	else:
		U.wrap(side,"还没有收成。成熟后在田里或果园采收，就会送到这里。",15,U.MUTED)
		if id in C.CROPS:U.button(side,"查看种子",h.visit_ui.bind("seeds",{"inspect":id}),U.TIDE,0,46)
		else:U.button(side,"去果园",h.visit_ui.bind("grove"),U.TIDE,0,46)

func key(code:int) -> bool:
	if not is_instance_valid(grid) or grid.ids.is_empty():return false
	match code:
		KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN:
			var step:int={KEY_LEFT:-1,KEY_RIGHT:1,KEY_UP:-grid.columns,KEY_DOWN:grid.columns}[code]
			var next:=posmod(grid.ids.find(grid.current)+step,grid.ids.size())
			grid.choose(grid.ids[next])
			grid.cells[grid.current].grab_focus()
			return true
		_:return false
