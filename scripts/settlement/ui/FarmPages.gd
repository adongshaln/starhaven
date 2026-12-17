extends RefCounted

const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const F=preload("res://scripts/settlement/Fields.gd")
const Meals=preload("res://scripts/settlement/Meals.gd")
const OPS:={"smart":"随手","water":"浇水","sow":"播种","harvest":"收获","fertilize":"施肥","look":"查看","edit":"整地"}
const KEYS:=["farms","pantry","altar","sale","kitchen","seeds","tools","batch","field","irrigation"]
const Desk=preload("res://scripts/settlement/ui/Desk.gd")
const Town=preload("res://scripts/settlement/Town.gd")
var pantry_pages:=preload("res://scripts/settlement/ui/Storeroom.gd").new()
var offering:=preload("res://scripts/settlement/ui/OfferingSheet.gd").new()
const FieldsPage=preload("res://scripts/settlement/ui/FieldBook.gd")
const Supper=preload("res://scripts/settlement/ui/SupperTable.gd")
var supper:=Supper.new()
var fields:=FieldsPage.new()
var supply:=preload("res://scripts/settlement/ui/WaterLedger.gd").new()
var directory:=preload("res://scripts/settlement/ui/FieldIndex.gd").new()
var picker:=preload("res://scripts/settlement/ui/FarmTray.gd").new()
var h:Desk
var t:Town

func render(desk,key:String,args:Dictionary) -> void:
	h=desk
	t=h.t
	match key:
		"pantry":pantry(args)
		"altar":stock(args)
		"sale":sale(args)
		"kitchen":kitchen(args)
		"seeds":seeds()
		"tools":tools()
		"farms":directory.open(h,args)
		"field":plots(args)
		"batch":batch(args)
		"irrigation":irrigation(args)

func stock(args:Dictionary) -> void:
	pantry_pages.show(h,args)

func sale(args:Dictionary) -> void:
	offering.open(h,args,_sell,_reserve)

func _sell(id:String,n:int,high:bool) -> void:
	if h.handle(t.offer(id,n,high),true):
		if h.land.zone=="home":h.land.focus_id("altar",10.5)

func _reserve(id:String,n:int) -> void:
	if h.handle(t.reserve(id,n)):h.back()

func kitchen(args:Dictionary={}) -> void:
	supper.open(h,args,_recipes,_cook,_auto)

func _recipes() -> void:
	h._controller=preload("res://scripts/settlement/ui/Cooktop.gd").new()
	h._controller.enter(h)

func _cook(id:String,rich:bool) -> void:
	if h.handle(t.cook(id,rich),true) and "kitchen" in t.layout.pieces:h.land.focus_id("kitchen")

func _auto() -> void:
	t.staff.auto_feed=not t.staff.auto_feed
	t.pulse("auto")
	h.redraw()

func seeds() -> void:
	picker.seeds(h,_select)

func _select(id:String) -> void:
	h.river.lens.stop()
	t.farm.selected=id
	t.pulse("select")
	h.action_kind="sow" if t.rotation.plans else "smart"
	h.close()
	h.toast("改播"+C.name_of(id)+"，按 1 切回随手与种植历。" if t.rotation.plans else "选好"+C.name_of(id)+"，点击空畦播种")

func tools() -> void:
	picker.tools(h,OPS,_equip)

func _equip(tool:String) -> void:
	h.river.lens.stop()
	h.action_kind=tool
	h.close()
	h.toast("工具 · "+OPS[tool]+"　按 1 切回随手")

func batch(args:Dictionary) -> void:
	fields.confirm(h,args)



func plots(args:Dictionary) -> void:
	fields.open(h,args)

func irrigation(args:Dictionary) -> void:
	supply.open(h,args)

func pantry(args:Dictionary) -> void:
	var k:=t.dining
	var tab:=int(args.get("tab",0))
	h.panel_page("食物柜","可用 %d / %d 锅"%[k.pantry.size(),k.limit(t)],798,651)
	for i in 3:h.tab(["备好的饭","今晚分餐","过去两周"][i],h.visit_ui.bind("pantry",{"tab":i},false),tab==i)
	if tab==0:
		h.paragraph("食物从做好的当天起存三天。自动供餐开启后，会先拿出最早做好的饭。到期的食物可送去堆肥站。")
		var reserved:=k.reserved(t)
		if reserved:h.paragraph("正在值厨的同学预留了 %d 个位置。"%reserved,U.CINNAMON)
		if k.pantry.is_empty():
			h.inline_item(h.body,"还没准备余餐","老师可以去小灶做一份留在柜里，也能给同学安排食堂值厨。","green_stew",U.MINT,92)
		for item:Dictionary in k.pantry:
			var art:String=Supper.dish(item)
			var note:="%s做的　·　%s 前食用\n每锅四份　·　%s"%[C.name_of(item.chef),C.date(item.until)+"晚餐",Meals.effect(item.bonus)]
			var row:=h.inline_item(h.body,Meals.dish_name(item)+("　·　火候正好" if item.get("excellent",false) else ""),note,art,U.BLUSH if item.until==t.day else U.SOFT,68)
			var b:=U.button(row,"取出上桌",_serve.bind(item.serial),U.IRIS,113)
			b.disabled=t.pots>=t.required_meals() or t.minute>=1320 or t.eligible_teacher()!=""
			if b.disabled:b.tooltip_text="今晚不需要再添菜，或老师暂未回镇。"
		h.section("河湾便当　%d 份"%t.items.bento)
		h.paragraph("耐放便当单独存放。出航时可用一份代替当天的船餐，两日远航用两份。" if "P02" in t.tasks.finished else "完成公共委托「校园餐会」，获得耐放便当的食谱。")
	elif tab==1:
		var need:=t.required_meals()
		h.paragraph("今晚需要 %d 锅，已备 %d 锅。每锅四人，按实际出勤名单分配。恢复餐和船餐单独提供。"%[need,t.pots])
		for dish:Dictionary in k.table:
			var people:=PackedStringArray()
			for id in k.tickets:
				if k.tickets[id].serial==dish.serial:people.append(C.name_of(id))
			var comment:="优先照顾压力高、精力少的同学。" if t.minute<1320 else ("、".join(people) if not people.is_empty() else "今天没有人领这一锅。")
			h.inline_item(h.body,Meals.dish_name(dish),comment+"\n"+Meals.effect(dish.bonus),Supper.dish(dish),U.SOFT,67)
		if k.table.is_empty():h.paragraph("晚餐还没上桌。")
		h.paragraph("普通用餐恢复 4 心情、减轻 4 压力。每位同学只结算一次用餐效果。有额外效果的菜只照顾分到的同学。")
	else:
		if k.history.is_empty():h.paragraph("还没有开过晚餐。")
		for day:Dictionary in k.history:
			h.section(C.date(day.day))
			for dish:Dictionary in day.menu:
				var names:="、".join(dish.guests.map(func(who):return C.name_of(who)))
				h.inline_item(h.body,dish.name+"　·　"+C.name_of(dish.who),names if names!="" else "没有领用")
	h.footer("食堂",h.visit_ui.bind("kitchen"),U.SOFT)
	h.footer("安排值厨",h.visit_ui.bind("staff",{"job":"chef"}),U.MINT)
	h.footer("河湾小灶",_recipes,U.IRIS)

func _serve(serial:int) -> void:
	if h.handle(t.dining.serve(t,serial)):h.redraw()
