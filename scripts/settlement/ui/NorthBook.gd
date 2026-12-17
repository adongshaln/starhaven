extends RefCounted

## The grid follows the physical north-to-south ordering of SiteBoard. Each
## page reports actual cultivated beds separately from the 16 available slots.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const Display=preload("res://scripts/settlement/ui/FieldDisplay.gd")
const Book=preload("res://scripts/settlement/ui/FieldBook.gd")
const TYPES:=["dense","spaced","blank"]
const LABELS:=["连片大田","预留田埂","只整地"]
const MODELS:=["ui_water","birch","rock","field_cart","reed","wind_cups"]
var h
var t:Town
var focus:=0
var group:=""
var selected:=""
var turn:=0
var method:="dense"
var underway:=false
var opened:=false
var details:Display
var accept:Button
var legend:Label
var inspect:Button
var slots:={}
var order:Dictionary={}
var cost:Dictionary={}
var grid_buttons:=[]
var anchor:=0

func open(host,args:Dictionary) -> void:
	h=host
	t=h.t
	grid_buttons.clear()
	var count:=t.layout.clearings.size()
	var well:=t.achieved("well")
	anchor=clampi(int(args.get("focus",0)),0,23)
	h.panel_page("北原图册","已整地 %d / 24 片　·　支渠 %d / %d"%[count,t.farm.irrigated.size(),t.farm.connected_limit(t)],994,590)
	h.page_keys=_map_key
	var banner:=U.row(h.body,10)
	banner.add_child(h.miniatures.card("surveying",53,true))
	var lines:=U.col(banner,3,true)
	var heading_:="从南边选一块地，沿路向北开垦"
	var desc:="建好引水井后开放北路，可以先看看各地的地质与布局。"
	if well:
		desc="下一片连片大田　"+C.pretty(t.lot_cost())+"。只整地可少用 4 份木料。"
	if count==24:
		heading_="北原已全部开放"
		desc="选地查看田况、调整布局或接支渠。"
	U.label(lines,heading_,17,U.INK,true)
	U.wrap(lines,desc,14)
	if well:U.button(banner,"去北原",h.place_area.bind("north"),U.MINT,106,38)
	else:U.button(banner,"去建井",h.visit_ui.bind("build",{"focus":"well"}),U.CUSTARD,106,38)
	var grid:=GridContainer.new()
	grid.columns=6
	grid.add_theme_constant_override("h_separation",7)
	grid.add_theme_constant_override("v_separation",7)
	h.body.add_child(grid)
	grid_buttons.resize(24)
	for z in range(3,-1,-1):
		for x in 6:_area(grid,z*6+x)
	var foot:=U.row(h.body,10)
	U.label(foot,"南　·　农机棚与公田",14,U.TIDE,true,true)
	U.label(foot,"方向键选地　·　回车查看",14,U.MUTED)
	h.footer("返回河湾",h.place_area.bind("home"),U.SOFT)
	h.footer("北原六站   N",h.visit_ui.bind("districts"),U.CUSTARD)
	h.footer("农务簿    K",h.visit_ui.bind("office"),U.MINT)
	h.footer("建设簿",h.visit_ui.bind("build"))

func _area(parent:Node,i:int) -> void:
	var unblocked:=t.lot_issue(i)==""
	var prepared:bool=i in t.layout.clearings
	var working:bool="field:"+str(i) in t.projects
	var place:="n"+str(i)
	var records:=t.farm.members(place)
	var kind:=B.lot_type(i)
	var status:="可立项" if unblocked else "未接路"
	if not t.achieved("well"):status="待修井"
	var bg:=U.CUSTARD if unblocked else U.SOFT
	var ink:=U.CINNAMON if unblocked else U.MUTED
	if prepared:
		var ripe:=t.farm.ready_count(place)
		status="%d 畦"%records.size() if records else "可圈田"
		if ripe:status+="　熟 %d"%ripe
		elif not records.is_empty() and t.farm.beds(t,place):status+="　通水"
		ink=U.TIDE
		bg=U.MINT
	elif working:
		bg=U.LILAC
		status="整地中"
		ink=U.IRIS
	var name:=B.lot_name(i)
	var btn:=U.hit(parent,name+"　"+status,_go.bind(i),141,81,19,.038)
	U.grow(btn)
	U.shape(btn,bg,19)
	var art:TextureRect=h.miniatures.card(MODELS[kind],48,true)
	btn.add_child(art)
	U.place(art,0.,.5,4,-24,48,48)
	U.place(U.label(btn,name,14,U.INK,true),0.,.5,52,-28,98,27)
	U.place(U.label(btn,status,13,ink,true),0.,.5,52,1,96,25)
	grid_buttons[i]=btn
	btn.tooltip_text=C.ZONES[kind][1]+("　·　"+t.lot_issue(i) if not prepared and not working and not unblocked else "")

func _map_key(code:int) -> bool:
	match code:
		KEY_UP:anchor=mini(3,floori(anchor/6.)+1)*6+anchor%6
		KEY_DOWN:anchor=maxi(0,floori(anchor/6.)-1)*6+anchor%6
		KEY_LEFT:anchor=anchor-anchor%6+maxi(0,anchor%6-1)
		KEY_RIGHT:anchor=anchor-anchor%6+mini(5,anchor%6+1)
		KEY_ENTER,KEY_KP_ENTER:_go(anchor);return true
		KEY_N:h.visit_ui("districts");return true
		KEY_K:h.visit_ui("office");return true
		_:return false
	grid_buttons[anchor].grab_focus()
	h.here.args.focus=anchor
	return true

func _go(i:int) -> void:
	anchor=i
	h.here.args.focus=i
	h.visit_ui("lot",{"lot":i})

func lot(host,args:Dictionary) -> void:
	h=host
	t=h.t
	focus=clampi(int(args.get("lot",0)),0,23)
	group="n"+str(focus)
	selected="field:"+str(focus)
	var climate:=B.lot_type(focus)
	order=t.projects.get(selected,{})
	underway=not order.is_empty()
	opened=focus in t.layout.clearings
	turn=posmod(int(order.get("turn",args.get("turn",0))),2)
	method="dense" if args.get("dense",true) else "spaced"
	if args.get("style","") in TYPES:method=args.style
	if underway:method="blank" if order.get("prepare_only",false) else ("dense" if order.get("dense",false) else "spaced")
	if opened:method="current"
	slots.clear()
	if opened:
		h.target_group=group
		for id:String in t.farm.members(group):
			if id in t.layout.pieces:slots[id]=t.layout.pieces[id]
	h.panel_page(B.lot_name(focus),"%d 点　·　木料 %d　·　石料 %d"%[t.points,t.items.wood,t.items.stone],914,568)
	h.page_keys=_lot_key
	var heading_:=U.row(h.body,11)
	U.button(heading_,"‹  Q",_adjacent.bind(-1),U.SOFT,68,37,14).disabled=focus==0
	heading_.add_child(h.miniatures.card(MODELS[climate],53,true))
	U.label(heading_,C.ZONES[climate][1],16,U.INK,true,true)
	U.button(heading_,"E  ›",_adjacent.bind(1),U.SOFT,68,37,14).disabled=focus==23
	var body:=U.row(h.body,14)
	var left:=U.col(U.box(body,U.MINT,12,12,23),5)
	var title:="正在整地" if underway else "开垦方案"
	if opened:title="在用 %d / 16 畦"%slots.size()
	var heading:=U.label(left,title,17,U.TIDE,true)
	heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	details=Display.new()
	details.mount(left,386,261)
	details.arrange(h.land,focus,method,turn)
	var hint:="拖动查看田垄　·　双击还原"
	if method=="blank" or (opened and slots.is_empty()):hint="空地可圈田、留路、搭设施或种果树"
	var foot:=U.label(left,hint,14,U.MUTED)
	foot.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var rhs:=U.col(body,10,true)
	if opened:
		_active(rhs)
		if not slots.is_empty():
			legend=foot
			details.bed_picked.connect(_choose)
			details.inspect_bed.connect(_inspect)
			if args.has("view"):
				details.yaw=args.view.x
				details.pitch=args.view.y
				details._shot()
			_choose(args.get("bed",""))
	elif underway:_building(rhs)
	else:_proposal(rhs)

func _active(parent:Control) -> void:
	var native:=0
	var dry:=0
	var empty:=0
	var waiting:bool=slots.is_empty()
	for id:String in slots:
		var p:Dictionary=t.farm.plots[id]
		if slots[id].get("earth",false):native+=1
		if p.crop=="":empty+=1
		elif not p.ready and not p.wet and not p.prewater:dry+=1
	U.label(parent,"田区已开放" if waiting else "泥地 %d 畦　·　预制 %d 畦"%[native,slots.size()-native],18,U.INK,true)
	var stat:=U.row(parent,7)
	for item:Array in [["成熟",t.farm.ready_count(group)],["缺水",dry],["空畦",empty]]:
		U.tag(stat,item[0]+"  "+str(item[1]),U.BLUSH if item[0]=="缺水" and dry else U.SOFT,U.DANGER if item[0]=="缺水" and dry else U.INK,14)
	var note:="还可以布置 %d 畦，选址时要给设施和农机留出通道。"%(16-slots.size())
	if waiting:note="地已经整好。可以用木料围起大田，也能留给果园、道路和设施。"
	elif slots.size()==16:note="本区已满。想改布局时先收起空畦，也能预约收获后退耕。"
	U.wrap(parent,note,15)
	U.button(parent,"建造农田　·　"+("现在圈田" if waiting else "调整或扩种"),h.visit_ui.bind("farmland",{"group":group}),U.TIDE,0,42)
	var options:=U.row(parent,7)
	U.grow(U.button(options,"地块整理",h.visit_ui.bind("outline",{"group":group} if not waiting else {}),U.SOFT))
	if waiting:
		U.grow(U.button(options,"前往果园",h.visit_ui.bind("grove"),U.MINT))
	elif t.active("shed"):U.grow(U.button(options,"车道预览",h.show_road.bind(group),U.MINT))
	if not waiting:U.grow(U.button(options,"水利设施",h.visit_ui.bind("irrigation",{"group":group}),U.MINT))
	var water:=U.row(parent,6)
	var connected:=t.farm.beds(t,group)
	var canal:bool=group in t.farm.irrigated
	var text:="支渠通水" if connected else ("支渠已接，暂未供水" if canal else "未接支渠，可用手浇")
	U.label(water,text,14,U.TIDE if connected else U.CINNAMON,true,true)
	if not canal:U.button(water,"接支渠",h.visit_ui.bind("module",{"id":"canal","target":group}),U.CUSTARD,103,38)
	elif not connected:U.button(water,"取水口",h.visit_ui.bind("module",{"id":"intake"}),U.CUSTARD,103,38)
	if t.achieved("hall"):
		var station:String=C.STATIONS[B.lot_type(focus)]
		var band:=U.row(U.box(parent,U.SOFT,9,6,19),8)
		band.add_child(h.miniatures.card(station,56,true))
		U.label(band,C.name_of(station),16,U.INK,true,true)
		U.button(band,"本站详情",h.visit_ui.bind("districts",{"id":station,"lot":focus}),U.PAPER,96,36)
	h.footer("查看实地",_visit,U.SOFT)
	if waiting:
		h.footer("北原图册",_return_book,U.MINT)
		h.footer("选址圈田",_locate)
	else:
		inspect=h.footer("整片田况",_inspect,U.MINT)
		h.footer("安排班表",h.visit_ui.bind("staff",{"group":group}))

func _choose(id:String) -> void:
	if id not in slots:
		h.here.args.erase("bed")
		details.mark("",0)
		legend.text="点选田畦　·　拖动旋转　·　双击还原"
		legend.add_theme_color_override("font_color",U.MUTED)
		inspect.text="整片田况"
		return
	h.here.args.bed=id
	var bed:Dictionary=t.farm.plots[id]
	var number:=int(bed.index)+1
	var state:=Book.state(bed,t.staff.field_locked(id))
	var crop:String=C.name_of(bed.crop) if bed.crop!="" else "空畦"
	legend.text="%d 号畦　·　%s　·　%s　·　%s"%[number,"泥地" if slots[id].get("earth",false) else "预制",crop,state[0]]
	legend.add_theme_color_override("font_color",U.INK)
	details.mark(id,number)
	inspect.text="查看 %d 号畦　回车"%number

func _inspect() -> void:
	h.here.args.view=Vector2(details.yaw,details.pitch)
	h.visit_ui("field",{"group":group,"id":details.chosen})

func _building(parent:Control) -> void:
	U.label(parent,LABELS[TYPES.find(method)]+"　·　施工中",18,U.INK,true)
	var plan:=t.staff.construction_plan(t,selected)
	U.label(parent,"施工中 %d 人　·　预排 %d 班　·　"%[plan.active,plan.pending]+Town.School.construction_status(t,plan),15,U.TIDE,true)
	U.track(parent,order.work-order.remaining,order.work,U.TIDE,160,11)
	U.wrap(parent,"已付　"+C.pretty(order.price),15)
	U.wrap(parent,"完工后会留下空地和一袋泥土。可回图册手动圈田。" if method=="blank" else "完工后开放十六畦，同时筛出一袋泥土。",15)
	U.button(parent,"安排施工" if plan.open>0 else "查看班表",h.visit_ui.bind("staff",{"job":"construct","target":selected}),U.TIDE,0,42)
	h.footer("查看实地",_visit,U.SOFT)
	h.footer("查看工程",h.visit_ui.bind("projects",{"focus":selected}))

func _visit() -> void:
	h.close()
	h.place_area("north","lot/"+str(focus))

func _locate() -> void:
	h.visit_ui("farmland",{"group":group})
	h.works_pages.yard._locate(true)

func _proposal(parent:Control) -> void:
	var blank:=method=="blank"
	cost=t.lot_cost(blank)
	var labor:=1 if t.layout.clearings.is_empty() else 2
	var head:=U.row(parent,8)
	U.label(head,"选择完工布局",18,U.INK,true,true)
	U.tag(head,"%d 人班"%labor,U.CUSTARD,U.CINNAMON)
	var choices:=U.row(parent,6)
	for i in TYPES.size():
		U.grow(U.button(choices,LABELS[i],_change.bind(TYPES[i],turn),U.TIDE if method==TYPES[i] else U.SOFT,0,42,15))
	if not blank:
		var directions:=U.row(parent,6)
		for index in 2:
			U.grow(U.button(directions,["横向田垄","纵向田垄"][index],_change.bind(method,index),U.MINT if index==turn else U.SOFT,0,39,14))
	var words:="16 畦共 120 平方米。沿四周设栅栏，喷头可直接插入泥地。"
	if method=="spaced":words="16 畦之间留出窄路，便于查看和单独搬迁。可种面积仍为 120 平方米。"
	if blank:words="先腾空土地，不预设田畦。少用四份围栏木料，之后自行圈田时按实际畦数计费。"
	U.wrap(parent,words,15,U.INK)
	var invoice:=U.col(U.box(parent,U.SOFT,10,7,18),4)
	U.label(invoice,"立项　"+C.pretty(cost),15,U.INK,true)
	var delivery:="完工筛出泥土 %d 份"%C.FRAME_LOAM
	if B.lot_type(focus)==1:delivery+="，白桦林另返 8 木料"
	U.wrap(invoice,delivery,14,U.TIDE)
	var problem:=t.lot_issue(focus)
	if problem=="":problem=t.eligible_teacher()
	if problem=="":problem=t.missing(cost)
	U.wrap(parent,"材料足够。立项后在班表安排同学整地。" if problem=="" else problem,14,U.TIDE if problem=="" else U.CINNAMON)
	if not t.achieved("well"):h.footer("去建井",h.visit_ui.bind("build",{"focus":"well"}),U.CUSTARD)
	else:h.footer("查看实地",_visit,U.SOFT)
	h.footer("返回图册",_return_book,U.MINT)
	accept=h.footer("开垦立项",_claim)
	accept.disabled=problem!=""

func _claim() -> void:
	if accept.disabled:return
	if cost!=t.lot_cost(method=="blank"):h.redraw(false);return
	if h.handle(t.reclaim(focus,turn,method=="dense",method=="blank"),true):
		h.place_area("north","lot/"+str(focus))
		h.visit_ui("projects",{"focus":selected})

func _return_book() -> void:
	if not h.history.is_empty() and h.history.back().page=="north":h.back()
	else:h.visit_ui("north",{"focus":focus},false)

func _change(style:String,angle:int) -> void:
	h.visit_ui("lot",{"lot":focus,"turn":angle,"style":style},false)

func _adjacent(by:int) -> void:
	var target:=clampi(focus+by,0,23)
	if target==focus:return
	h.visit_ui("lot",{"lot":target,"turn":turn,"style":method},false)

func _lot_key(code:int) -> bool:
	match code:
		KEY_Q:_adjacent(-1)
		KEY_E:_adjacent(1)
		KEY_ENTER,KEY_KP_ENTER:
			if not opened or slots.is_empty():return false
			_inspect()
		KEY_LEFT,KEY_RIGHT:
			if opened and not slots.is_empty():
				var beds:=slots.keys()
				var n:=beds.find(details.chosen)
				if n<0:n=-1 if code==KEY_RIGHT else 0
				_choose(beds[posmod(n+(1 if code==KEY_RIGHT else -1),beds.size())])
			elif not opened and not underway:_change(TYPES[posmod(TYPES.find(method)+(1 if code==KEY_RIGHT else -1),3)],turn)
		KEY_R:
			if not opened and not underway and method!="blank":_change(method,1-turn)
		_:return false
	return true
