extends RefCounted

## One ledger for the river, all northern farms, the greenhouse and the
## public loan. The water column is a forecast, never the day's actual count.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const F=preload("res://scripts/settlement/Fields.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const Book=preload("res://scripts/settlement/ui/FieldBook.gd")
const FILTERS:=["全部","河湾","北原","缺水","可收","空畦"]
const EMPTY_TAB:=5
const PAGE_SIZE:=6
const Water=preload("res://scripts/settlement/ui/WaterLedger.gd")
const Dots=preload("res://scripts/settlement/ui/PageDots.gd")
var h
var t:Town
var records:=[]
var active:=[]
var tab:=0
var page:=0
var destination:="field"
var focus:=""
var counts:=[0,0,0,0,0,0]

static func inspect(town:Town,group:String,forecast:Dictionary) -> Dictionary:
	var record:={"group":group,"name":F.region_name(group),"total":0,"dry":0,"ready":0,"vacant":0,
		"busy":0,"sowable":0,"native":0,"north":group.begins_with("n") or group=="loan","automatic":0,
		"first":"","dry_id":"","ripe_id":"","empty_id":"","crops":{},"foreman":town.steward(group)}
	for id:String in town.farm.members(group):
		var field:Dictionary=town.farm.plots[id]
		if record.first=="":record.first=id
		record.total+=1
		if town.layout.pieces.get(id,{}).get("earth",false):record.native+=1
		if field.ready:
			record.ready+=1
			if record.ripe_id=="":record.ripe_id=id
		if Book.dry(field):
			record.dry+=1
			if record.dry_id=="":record.dry_id=id
		var busy:=town.staff.field_locked(id)
		if busy:record.busy+=1
		if field.crop=="":
			record.vacant+=1
			if not busy and not field.locked:
				record.sowable+=1
				if record.empty_id=="":record.empty_id=id
		else:record.crops[field.crop]=int(record.crops.get(field.crop,0))+1
		if Water.moisture(town,id,forecast)!="":record.automatic+=1
	return record

func open(host,args:Dictionary) -> void:
	h=host
	t=h.t
	tab=clampi(int(args.get("tab",0)),0,FILTERS.size()-1)
	page=int(args.get("sheet",0))
	focus=args.get("group",h.target_group)
	destination="irrigation" if args.get("to","")=="irrigation" else "field"
	h.page_keys=key
	records.clear()
	active.clear()
	counts.fill(0)
	var beds:=0
	var dry:=0
	var ready:=0
	var forecast:=t.farm.water_report(t,t.day+1)
	var groups:=t.farm.groups()
	groups.sort_custom(_sort)
	for area:String in groups:
		var r:=inspect(t,area,forecast)
		records.append(r)
		beds+=r.total
		dry+=r.dry
		ready+=r.ready
		var included:=[true,not r.north,r.north,r.dry>0,r.ready>0,r.sowable>0]
		for i in included.size():counts[i]+=int(included[i])
		if not included[tab]:continue
		active.append(r)
	if tab in [3,4]:
		var metric:="dry" if tab==3 else "ready"
		active.sort_custom(func(a,b):return a[metric]>b[metric])
	if not args.has("sheet"):
		for i in active.size():
			if active[i].group==focus:
				page=floori(i/float(PAGE_SIZE))
				break
	page=clampi(page,0,_pages()-1)
	h.panel_page("田区一览","全镇 %d 畦　·　缺水 %d 畦　·　可收 %d 畦"%[beds,dry,ready],966,615 if not active.is_empty() else 423)
	for i in FILTERS.size():
		var filter_button:Button=h.tab(FILTERS[i]+"  "+str(counts[i])+" 处",_turn.bind(i,0),i==tab)
		if i==EMPTY_TAB:filter_button.tooltip_text="只统计未播种、未锁定且无人作业的田畦"
	var head:=U.row(h.body,8)
	head.add_child(h.miniatures.card("ui_"+t.forecast(t.day+1),42,true))
	U.label(head,"明日 "+C.WEATHER[t.forecast(t.day+1)],16,U.INK,true)
	U.label(head,"晨水含降雨、预浇、试种留水和预计喷灌。",14,U.MUTED,false,true)
	if _pages()>1:
		U.button(head,"‹  Q",_turn.bind(tab,page-1),U.SOFT,66,37,14).disabled=page==0
		var dots:=Dots.new()
		head.add_child(dots)
		dots.setup(_pages(),page)
		dots.chosen.connect(func(n:int):_turn(tab,n))
		U.button(head,"E  ›",_turn.bind(tab,page+1),U.SOFT,66,37,14).disabled=page+1==_pages()
	if active.is_empty():_empty()
	else:
		var grid:=GridContainer.new()
		grid.columns=2
		grid.add_theme_constant_override("v_separation",9)
		grid.add_theme_constant_override("h_separation",12)
		h.body.add_child(grid)
		for r:Dictionary in active.slice(page*PAGE_SIZE,(page+1)*PAGE_SIZE):_card(grid,r)
	h.footer("建造农田",h.visit_ui.bind("farmland",{"group":focus}),U.MINT)
	h.footer("北原开垦",h.visit_ui.bind("north"),U.SOFT)
	h.footer("农务共管",h.visit_ui.bind("office"),U.SOFT)
	h.footer("安排班表",h.visit_ui.bind("staff"))

func _pages() -> int:
	return maxi(1,ceili(active.size()/float(PAGE_SIZE)))

func _sort(a:String,b:String) -> bool:
	if a.begins_with("n") and b.begins_with("n"):return int(a.substr(1))<int(b.substr(1))
	var order:=["garden"]+F.Board.BANKS.keys()+["glass","loan"]
	var ai:=order.find(a) if a in order else order.size()
	var bi:=order.find(b) if b in order else order.size()
	return ai<bi

func _card(parent:Node,record:Dictionary) -> void:
	var key_:String=record.group
	var current:=focus==key_
	var card:=U.box(parent,U.MINT if current else U.SOFT,12,8,21,U.TIDE if current else U.VOID)
	U.grow(card)
	var body:=U.col(card,5)
	var row:=U.row(body,11)
	var notes:=record.crops as Dictionary
	var model:="ui_cropland" if record.native else ("glasshouse" if key_=="glass" else "soil")
	var ids:=notes.keys()
	ids.sort_custom(func(a,b):return notes[a]>notes[b])
	if ids:model="sample_"+str(ids.front())
	row.add_child(h.miniatures.card(model,61,true))
	var words:=U.col(row,2,true)
	words.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var title:=U.row(words,7)
	U.label(title,record.name,16,U.INK,true,true)
	var summary:="%d 畦"%record.total
	if record.busy:summary+=" · 作业 %d"%record.busy
	elif record.foreman!="":summary+=" · "+C.name_of(record.foreman)
	U.label(title,summary,13,U.MUTED,true)
	var stats:=U.row(words,14)
	var empty_stat:=["sowable","待播",U.TIDE] if tab==EMPTY_TAB else ["vacant","空畦",U.TIDE]
	for pair:Array in [["dry","缺水",U.DANGER],["ready","可收",U.CINNAMON],empty_stat]:
		var n:int=record[pair[0]]
		U.label(stats,pair[1]+" "+str(n),14,pair[2] if n else U.MUTED,true)
	var buttons:=U.row(body,8)
	var label:=U.label(buttons,"晨水 %d / %d"%[record.automatic,record.total],13,U.TIDE,true)
	label.tooltip_text="预计明早已有水的畦数，未计入之后才安排的手浇工作"
	label.mouse_filter=Control.MOUSE_FILTER_PASS
	U.grow(U.track(buttons,record.automatic,record.total,U.TIDE,40,6,U.CLOUD))
	var spot:String=record.first
	if tab==3:spot=record.dry_id
	elif tab==4:spot=record.ripe_id
	elif tab==EMPTY_TAB:spot=record.empty_id
	elif record.dry_id!="":spot=record.dry_id
	elif record.ripe_id!="":spot=record.ripe_id
	U.button(buttons,"定位",_focus.bind(spot),U.PAPER,67,35,14).disabled=key_=="glass" and not t.active("glasshouse")
	U.button(buttons,"喷灌",h.visit_ui.bind("irrigation",{"group":key_}),U.TIDE if destination=="irrigation" else U.PAPER,68,35,14).disabled=key_=="loan"
	U.button(buttons,"田况",h.visit_ui.bind("field",{"id":spot}),U.TIDE if destination=="field" else U.PAPER,70,35,14)

func _focus(id:String) -> void:
	if id not in t.farm.plots:return
	h.current_plot=id
	h.target_group=t.farm.plots[id].group
	h.close()
	if h.target_group=="glass":
		h.greenhouse()
		return
	h.place_area(h.land.content_zone(id),id)

func _empty() -> void:
	var line:="这里还没有田畦。"
	if tab==2:line="修好引水井，在北原图册选择一片荒地立项。"
	elif tab==3:line="没有正在等水的作物。"
	elif tab==4:line="还没有可收的作物，去看看今天的安排。"
	elif tab==EMPTY_TAB:line="没有可播种的空畦。收获后再来看看，或等同学结束作业。"
	h.inline_item(h.body,FILTERS[tab]+"　·　0 处",line,"ui_can" if tab==3 else "ui_cropland",U.MINT,107)

func _turn(filter:int,sheet:int) -> void:
	h.visit_ui("farms",{"tab":filter,"sheet":sheet,"group":focus,"to":destination},false)

func key(code:int) -> bool:
	match code:
		KEY_Q,KEY_PAGEUP:_turn(tab,maxi(0,page-1))
		KEY_E,KEY_PAGEDOWN:_turn(tab,mini(_pages()-1,page+1))
		KEY_LEFT:_turn(posmod(tab-1,FILTERS.size()),0)
		KEY_RIGHT:_turn(posmod(tab+1,FILTERS.size()),0)
		_:return false
	return true
