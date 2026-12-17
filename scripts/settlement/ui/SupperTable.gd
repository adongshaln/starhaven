extends RefCounted

## The table holds one course per four diners. Confirmed orders use
## Town.cook, including the choice of quality and the use of reserved crops.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const Meals=preload("res://scripts/settlement/Meals.gd")
const Grid=preload("res://scripts/settlement/ui/PocketGrid.gd")
const Stage=preload("res://scripts/settlement/ui/Exhibit.gd")
const DISHES:={"carrot":"carrot_pot","wheat":"grain_broth","bean":"green_stew","tomato":"summer_pot","corn":"corn_broth","pumpkin":"stockpot","radish":"daikon_broth","spinach":"green_stew"}
var h
var t:Town
var grid:Grid
var view:Stage
var basket:VBoxContainer
var target:=0
var cook:Callable
var guide:=""
var selected:=""
var ready:=false
var ordinary:Button
var rich:Button

static func dish(pan:Dictionary) -> String:
	if pan.id=="rich":return "ui_bento"
	if pan.id in Meals.MENU:return Meals.MENU[pan.id].art
	return DISHES.get(pan.get("crop",""),"wheat_bowl")

func open(host,args:Dictionary,recipes:Callable,make:Callable,automate:Callable) -> void:
	h=host
	t=h.t
	cook=make
	target=maxi(0,t.required_meals()-t.pots)
	guide=args.get("guide","")
	selected=""
	ready=target==0 or t.minute>=1320
	if not t.achieved("kitchen"):
		_introduction()
		return
	var prep:=t.active("kitchen")
	h.panel_page("今晚吃什么","22:00 开饭　·　每锅四人",963,570 if ready else 646)
	var top:=U.row(U.box(h.body,U.MINT,16,7,23),13)
	top.add_child(h.miniatures.card("kitchen" if prep else "camp",77,true))
	var header:=U.col(top,4,true)
	header.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var guests:=t.diners().size()
	var title:="已备 %d / %d 锅　·　本岛出勤 %d 人"%[t.pots,t.required_meals(),guests]
	if t.minute>=1320:title=t.ledger.supper
	elif guests==0:title="还没人排班　·　已备 %d 锅"%t.pots
	U.label(header,title,18,U.TIDE,true)
	var words:="吃饱幸福 +3，缺餐 −2。出海的同学自带口粮。"
	if not prep:words="食堂已收起，篝火旁还可以煮普通餐。"
	elif guests==0 and t.minute<1320:words="可以先备一锅，等安排好今天的班次再入席。"
	U.wrap(header,words,14,U.INK)
	if prep:
		U.button(top,"食物柜  %d / %d"%[t.dining.pantry.size(),t.dining.limit(t)],h.visit_ui.bind("pantry"),U.PAPER,137)
		U.button(top,"河湾小灶",recipes,U.TIDE,115)
	if ready:_table()
	else:_market(args)
	if "3" in t.tasks.milestones and prep:
		h.footer("自动留粮　"+("已开" if t.staff.auto_feed else "已关"),automate,U.SOFT)
	else:
		U.label(h.body,"完成「谁来接班」后，食堂可以在晚餐前自动备粮。",14,U.MUTED)
	h.footer("当日班表",h.visit_ui.bind("staff"),U.SOFT)
	if prep:h.footer("安排值厨",h.visit_ui.bind("staff",{"job":"chef"}),U.MINT)
	h.footer("今晚分餐",h.visit_ui.bind("pantry",{"tab":1}))

func _introduction() -> void:
	h.panel_page("篝火旁的第一餐","22:00 开饭",688,429)
	var row:=U.row(U.box(h.body,U.MINT,16,13,26),10)
	view=Stage.new()
	view.mount(row,285,180)
	view.present("kitchen")
	var details:=U.col(row,8,true)
	details.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	U.label(details,"一起把长桌搭起来",19,U.TIDE,true)
	U.wrap(details,"把收成送到祭坛，攒够 %d 点建露天食堂。记得留下两份同一种作物，晚上就能煮一锅热汤。"%C.PROJECTS.kitchen.cost,15,U.INK)
	U.label(details,"已有 %d 点"%t.points,16,U.TIDE,true)
	h.footer("去看田地",h.visit_ui.bind("field"),U.SOFT)
	h.footer("前往祭坛",h.visit_ui.bind("altar"),U.MINT)
	h.footer("建食堂",h.visit_ui.bind("build",{"focus":"kitchen"}))

func _market(args:Dictionary) -> void:
	var layout:=U.row(h.body,16)
	var left:=U.col(layout,9,true)
	var top:=U.row(left,7)
	U.label(top,"从仓库选食材",17,U.INK,true,true)
	U.tag(top,"还缺 %d 锅"%target,U.CUSTARD,U.CINNAMON,14)
	U.tag(top,"面包 %d"%t.items.bread,U.SOFT,U.MUTED,14)
	grid=Grid.new()
	grid.layout(left,4,U.TIDE,U.MINT,8)
	var first:=""
	var some:=""
	var best:=t.meal_crop(2*target)
	for id:String in C.CROPS:
		var count:=t.farm.quantity(id)
		var can_cook:bool=count>=2*target or (id!="wheat" and count>=target and t.items.bread>=target and t.active("kitchen"))
		if first=="" and can_cook:first=id
		if some=="" and count>0:some=id
		var badge:="推荐" if id==guide else ("预留" if int(t.farm.reserves[id])>0 else "")
		var cell:=grid.slot(id,C.name_of(id),h.miniatures.card("sample_"+id,69,true),"%d 份"%count if count>0 else "暂无",badge,U.CUSTARD if id!=guide else U.SUN,not can_cook,107,128)
		cell.tooltip_text="现有 %d 份，含预留 %d 份"%[count,t.farm.reserves[id]]
	var wish:bool="W01" not in t.tasks.finished and t.farm.quantity("carrot")>0
	var memo:=U.row(U.box(left,U.CUSTARD if wish else U.SOFT,12,7,18),9)
	memo.add_child(h.miniatures.card("sample_carrot" if wish else "ui_seeds",48,true))
	if wish:
		U.wrap(memo,"爱丽丝想留两份胡萝卜做配菜。也可以用两份小麦交付。",14,U.CINNAMON)
		var link:Callable=h.visit_ui.bind("request",{"code":"W01"}) if "W01" in t.tasks.accepted else h.visit_ui.bind("tasks",{"tab":1})
		U.button(memo,"查看心愿",link,U.PAPER,95,37,14)
	elif first=="":
		U.wrap(memo,"现在的食材不够。可以先去收获，或看看柜里有没有存饭。",14)
		U.button(memo,"去收获",h.visit_ui.bind("field"),U.PAPER,99,37,14)
	else:U.wrap(memo,"做饭会用到预留的收成，先取普通品质。食物柜里存好的饭也能直接上桌。",14)
	var panel:=U.box(layout,U.CUSTARD,16,12,23)
	panel.custom_minimum_size.x=339
	var right:=U.col(panel,6)
	right.alignment=BoxContainer.ALIGNMENT_CENTER
	view=Stage.new()
	view.mount(right,283,114)
	basket=U.col(right,6)
	grid.picked.connect(_select)
	var choice:String=args.get("ingredient",guide)
	if choice not in C.CROPS:
		for id:String in [best,first,some,"wheat"]:
			if id!="":choice=id;break
	grid.choose(choice)
	h.page_keys=key

func _select(id:String) -> void:
	selected=id
	h.here.args.ingredient=id
	view.present(DISHES[id])
	U.remove_all(basket)
	var amount:=t.farm.quantity(id)
	var name:=C.name_of(id)
	var bar:=U.row(basket)
	U.label(bar,name+"热汤",18,U.INK,true,true)
	U.label(bar,"仓内 %d 份"%amount,14,U.CINNAMON,true)
	var n:=target*2
	var normal:=t.missing({id:n},true)
	var held:=mini(n,int(t.farm.reserves[id]))
	var note:="用 %d 份%s，做完还剩 %d 份。"%[n,name,amount-n] if normal=="" else "每锅两份%s，%s。"%[name,normal]
	U.wrap(basket,note,14,U.INK)
	if held and normal=="":U.label(basket,"会用掉预留的 %d 份%s。"%[held,name],14,U.DANGER,true)
	ordinary=U.button(basket,"下锅    ·    普通餐 %d 锅"%target,_confirm.bind(false),U.TIDE,0,43,16)
	var block:=t.eligible_teacher()
	ordinary.disabled=normal!="" or block!=""
	ordinary.tooltip_text=block if block!="" else normal
	U.line(basket,Color(U.CINNAMON,.24))
	var richer:=t.missing({id:target,"bread":target},true)
	var text:="%s和面包各 %d 份。额外恢复 10 精力。"%[name,target]
	if not t.active("kitchen"):richer="先放回食堂。";text=richer
	elif id=="wheat":richer="换一种蔬菜，再配面包做营养餐。";text=richer
	elif richer!="":text="每锅一份蔬菜配一份面包，"+richer+"。"
	else:
		var kept:=mini(target,int(t.farm.reserves[id]))
		if kept:text+="含预留 %d 份。"%kept
	U.wrap(basket,text,14,U.CINNAMON)
	rich=U.button(basket,"营养餐    ·    %d 锅"%target,_confirm.bind(true),U.PAPER,0,41,15)
	rich.disabled=richer!="" or block!=""
	rich.tooltip_text=block if block!="" else richer

func _confirm(special:bool) -> void:
	cook.call(selected,special)

func key(code:int) -> bool:
	if ready or not is_instance_valid(grid):return false
	var offset:int={KEY_LEFT:-1,KEY_RIGHT:1,KEY_UP:-grid.columns,KEY_DOWN:grid.columns}.get(code,0)
	if offset==0:return false
	var next:String=grid.ids[posmod(grid.ids.find(selected)+offset,grid.ids.size())]
	grid.choose(next)
	grid.cells[next].grab_focus()
	return true

func _table() -> void:
	var row:=U.row(h.body,18)
	var cover:=U.box(row,U.CUSTARD,14,11,25)
	view=Stage.new()
	view.mount(cover,270,219)
	var list:=U.col(row,8,true)
	list.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	U.label(list,"今晚的菜单" if t.minute<1320 else "今晚的记录",19,U.TIDE,true)
	if t.dining.table.is_empty():
		view.present("ui_supper")
		U.wrap(list,"今天没有上桌的饭菜。",15,U.MUTED)
	else:
		view.present(dish(t.dining.table.front()))
		for pan:Dictionary in t.dining.table:
			var item:=U.row(U.box(list,U.SOFT,10,6,17),11)
			item.add_child(h.miniatures.card(dish(pan),51,true))
			var text:=U.col(item,2,true)
			U.label(text,Meals.dish_name(pan),16,U.INK,true)
			U.wrap(text,Meals.effect(pan.bonus),14)
			U.button(item,"查看",view.present.bind(dish(pan)),U.PAPER,72,36,14)
	if t.minute<1320:U.wrap(list,"晚餐已备好。22 点按当天的出勤名单分餐，精力少、压力高的同学先挑。",14)
	else:U.wrap(list,"去「今晚分餐」看每锅分给了谁。",14)
