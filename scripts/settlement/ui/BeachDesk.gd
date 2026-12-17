extends RefCounted

const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const Site=preload("res://scripts/settlement/IslandSite.gd")
const Colony=preload("res://scripts/settlement/Colony.gd")
const Room=preload("res://scripts/settlement/view/IslandRoom.gd")
const VERBS:={"sow":"播种","water":"浇水","harvest":"收获","fertilize":"施肥"}
const PAGES:={"farm":"农场","works":"扩建","edit":"布置","cargo":"装船"}
var h
var w
var t:Town
var camp:Colony
var room:Room
var site:Site
var root:Control
var page:Control
var top:Control
var hint:Label
var meta:Label
var cargo_label:Label
var tabs:Dictionary={}
var seeds:Dictionary={}
var tools:Dictionary={}
var current:=""
var seed:="wheat"
var action:="smart"
var pane:=""
var field:Control
var mode_label:Label
var report:Label
var details:Label
var one:Button
var all:Dictionary={}
var build_box:Control
var permit:Button
var preview:={}
var moving:=""
var picked:=""
var shape_info:Label
var warning:Label
var install_well:=false
var title:Label
var drag:=false
var edge:=Vector2.ZERO
var soil:=false
var pinned:=false
var voyage:Dictionary={}

func enter(desk,mode:="farm") -> void:
	h=desk
	t=h.t
	w=h.land
	if not t.sea.landed():
		h._controller=null
		return
	voyage=t.sea.trip
	camp=t.sea.district(voyage.target)
	if camp==null:
		h._controller=null
		h.toast("请先交付「第二个家」。")
		return
	site=camp.layout
	h.close()
	h.mode="colony"
	h.normal.hide()
	h.overlay.hide()
	h.notices.hide()
	room=Room.new()
	room.open(w,camp)
	var plots:=camp.farm.members("coast")
	if not plots.is_empty():current=plots[0]
	if camp.farm.seed_issue(t,camp.farm.selected,"coast")=="":seed=camp.farm.selected
	root=U.full(h.context)
	_header()
	_change(mode)

func _header() -> void:
	var background:=U.box(root,U.DARK,15,10,15,Color(1,1,.95,.27),7)
	U.place(background,.5,.0,-556,18,1112,64)
	top=U.row(background,9)
	U.label(top,t.sea.islands[camp.address].name,18,U.CLOUD,true)
	meta=U.label(top,"",15,U.SUN,true,true)
	for key:String in PAGES:
		tabs[key]=U.button(top,PAGES[key],_change.bind(key),U.TIDE,72,42)
	cargo_label=U.label(top,"",15,U.MINT,false,true)
	cargo_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	U.button(top,"全景",_view.bind("overview"),U.TIDE,76,42)
	U.button(top,"保存",_save,U.TIDE,72,42)
	U.button(top,"回营地",cancel,U.PAPER,92,42)
	var chip:=U.box(root,Color(U.DARK,.932),13,9,14)
	U.place(chip,.5,1.,-291,-68,582,39)
	chip.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hint=U.label(chip,"",14,U.PAPER)
	hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	hint.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	_update()

func _update() -> void:
	meta.text="　%s　·　%s%s 返　·　%d 点"%[C.clock(t.minute),"次日 " if t.day<voyage.end else "",C.clock(voyage["return"]),t.points]
	cargo_label.text="船舱  %d / %d"%[voyage.used,voyage.capacity]
	for key in tabs:U.paint(tabs[key],U.SUN if key==pane else U.TIDE)
	room.update()

func _save() -> void:
	h._save_now()
	hint.text="已保存，读档时会回到岛上营地。"

func _view(place:String) -> void:
	room.view(place)

func _side(right:bool,width:int,height:int) -> Control:
	var panel:=U.box(page,U.PAPER,14,14,17,U.LINE,6)
	U.place(panel,1. if right else 0.,.5,-width-20 if right else 20,12-height*.5,width,height)
	return U.col(panel,7)

func _scroll(parent:Control,gap:=5) -> Control:
	var scroll:=ScrollContainer.new()
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)
	U.grow(scroll,true)
	return U.col(scroll,gap,true)

func _change(key:String,focus:=true) -> void:
	if is_instance_valid(page):
		root.remove_child(page)
		page.queue_free()
	pane=key
	page=U.full(root)
	preview={}
	picked=""
	moving=""
	pinned=false
	install_well=false
	room.clear_ghost()
	room.mark("")
	room.planning(pane=="edit" and soil)
	_update()
	if focus:room.view({"works":"market","edit":"edit","cargo":"quay"}.get(key,"farm"))
	match key:
		"farm":_farm()
		"works":_build()
		"cargo":_cargo()
		"edit":_layout()

func _farm() -> void:
	seeds.clear()
	tools.clear()
	all.clear()
	var menu:=_side(false,196,527)
	U.label(menu,"　"+C.SEASONS[C.season(t.day)]+"　·　种子袋",17,U.IRIS,true)
	for crop:String in C.CROPS:
		var line:=U.row(menu,4)
		line.add_child(h._preview("sample_"+crop,39))
		var pay:int=C.CROPS[crop].seed
		var b:=U.button(line,C.name_of(crop)+("　%d 点"%pay if pay>0 else "　留种"),_seed.bind(crop),U.SOFT,104,39,14)
		U.grow(b)
		b.tooltip_text=camp.farm.seed_issue(t,crop,"coast")
		b.disabled=b.tooltip_text!=""
		b.focus_mode=Control.FOCUS_NONE
		seeds[crop]=b
	U.line(menu)
	mode_label=U.wrap(menu,"",14)
	field=_side(true,238,475)
	title=U.label(field,"",17,U.IRIS,true)
	details=U.wrap(field,"",15,U.INK)
	one=U.button(field,"",_single,U.IRIS,0,42)
	U.line(field)
	U.label(field,"全田照料",16,U.INK,true)
	for op:String in VERBS:
		all[op]=U.button(field,"",_batch.bind(op),U.MINT,0,38,14)
	U.line(field)
	report=U.wrap(field,"",14,U.MUTED)
	U.spacer(field)
	U.button(field,"回到田边",_view.bind("farm"),U.SOFT,0,36,14)
	var dock:=U.box(page,U.PAPER,10,8,17,U.LINE,6)
	U.place(dock,.5,1.,-251,-140,502,59)
	var line:=U.row(dock,7)
	for op:String in ["smart","sow","water","harvest","fertilize"]:
		var b:=U.button(line,VERBS.get(op,"随手"),_tool.bind(op),U.SOFT,90,43,15)
		tools[op]=b
		b.focus_mode=Control.FOCUS_NONE
	_fields()
	_prompt()

func _prompt() -> void:
	if pane=="farm":
		hint.text="左键照料　·　右键查看或拖动　·　滚轮缩放　·　Q / E 转向"
		if voyage.get("pack","")!="":hint.text="船上有"+Colony.PACKS[voyage.pack].name+"。打开「扩建」卸下物资。"
	elif pane=="edit":hint.text="选取物件可搬动或收纳。按住右键拖动，滚轮缩放。"
	elif pane=="works":hint.text="建材在河湾码头预约船期时选择。外岛不直接取用主镇物资。"
	else:hint.text="优先装入高品质作物。没有带走的东西会留在岛上。"

func _seed(id:String) -> void:
	seed=id
	camp.farm.selected=id
	t.pulse("select")
	_tool("sow")

func _tool(op:String) -> void:
	action=op
	_fields()

func _op(id:String) -> String:
	return camp.farm.suggested(t,id) if action=="smart" else action

func _fields() -> void:
	var farm=camp.farm
	if current not in farm.plots:
		current="" if farm.plots.is_empty() else farm.members("coast").front()
	room.mark(current)
	for id:String in tools:U.paint(tools[id],U.IRIS if id==action else U.SOFT)
	for id:String in seeds:U.paint(seeds[id],U.SUN if id==seed else U.SOFT,14)
	var veg:Dictionary=C.CROPS[seed]
	mode_label.text="%s　·　%d 天收 %d 份\n适种%s季"%[veg.name,veg.days,veg["yield"],farm.seasons(seed)]
	if current in farm.plots:
		var data:Dictionary=farm.plots[current]
		title.text="%02d　%s"%[data.index+1,C.name_of(data.crop) if data.crop!="" else "空畦"]
		var note:String="可播种" if data.crop=="" else ("成熟可收" if data.ready else "生长 %d / %d 天"%[data.age,data.days])
		details.text="肥力 %d / 3　·　%s\n%s"%[data.fertility,"明日已浇" if data.prewater else ("湿润" if data.wet else "干燥"),note]
		if data.crop!="":details.text+="  ·  "+C.GRADES[data.quality]
		var op:=_op(current)
		var result:=camp.labor(t,[current],op,seed)
		one.disabled=not result.ok
		one.text=(VERBS.get(op,"照料")+"这一畦　%d 分钟"%result.minutes) if result.ok else ("作物正在生长" if op=="inspect" else "暂不可用")
		one.tooltip_text=result.get("message","")
	else:
		title.text="还没有田畦"
		details.text="打开布置页，\n放回收好的田框。"
		one.disabled=true
		one.text="无田可用"
	for code:String in VERBS:
		var ids:=camp.fields_for(code,t,seed)
		var plan:=camp.labor(t,ids,code,seed)
		var b:Button=all[code]
		b.text="%s %d 畦"%[VERBS[code],ids.size()]
		b.disabled=not plan.ok
		if plan.ok:
			b.text+="　%d 分钟"%plan.minutes
			if plan.cost:b.text+="  -%d 点"%plan.cost
		b.tooltip_text=plan.get("message","")
	var next_day:=t.day+1
	var auto:=camp.spray_limit(next_day,t.forecast(next_day))
	report.text="田边存粮 %d / %d　·　堆肥 %d\n明晨%s"%[farm.count(),camp.capacity(),farm.materials.get("humus",0),
		"有雨，露天田会浇透。" if t.forecast(next_day)=="rainy" else ("可自动浇 %d 畦。"%auto if auto else "需要手浇。")]

func _single() -> void:
	if current=="" or _op(current) not in VERBS:return
	_work([current],_op(current))

func _batch(code:String) -> void:
	_work(camp.fields_for(code,t,seed),code)

func _work(ids:Array,code:String) -> void:
	var crops:Dictionary={}
	for id in ids:crops[id]=camp.farm.plots[id].crop
	var result:=camp.hand(t,ids,code,seed)
	if result.ok:
		h._tone({"water":"watering","harvest":"reap","sow":"handful","fertilize":"soil_step"}[code])
		for id in ids:
			var p:Vector3=room.pieces[id].position
			if code=="water":w._water(p)
			if code=="harvest":w._fly(crops[id],p+Vector3.UP*.34,p+Vector3(.45,1.234,1.524))
		if action!="smart" and camp.fields_for(action,t,seed).is_empty():action="smart"
		_update()
		_fields()
	hint.text=result.message

func _build() -> void:
	var window:=_side(false,291,564)
	U.label(window,"本地建设　·　%d / 16 畦"%camp.opened,18,U.IRIS,true)
	U.wrap(window,Colony.TRAITS[site.shore.shape],14)
	U.line(window)
	var scroll:=_scroll(window,8)
	for key:String in Colony.PROJECTS:
		var spec:Dictionary=Colony.PROJECTS[key]
		var complete:bool=(key=="well" and ("well" in site.pieces or "well" in site.stored)) or (key=="frames" and camp.opened>=16) or (key=="pump" and camp.tier>0) or (key=="valve" and camp.tier>1)
		var card:=U.col(U.box(scroll,U.MINT if complete else U.SOFT,10,9,13),5)
		var row:=U.row(card,6)
		row.add_child(h._preview({"frames":"soil","pump":"shore_pump","valve":"spray16","well":"well"}[key],48))
		var desc:=U.col(row,1,true)
		U.label(desc,spec.name,15,U.IRIS,true)
		U.label(desc,"已完工" if complete else "%d 点  ·  %d 分钟"%[spec.fee,spec.minutes],14,U.MUTED)
		if complete:continue
		U.wrap(card,C.pretty(spec.cost),14,U.INK)
		var plan:=camp.upgrade_plan(t,key)
		var button:=U.button(card,"选择井位" if key=="well" else spec.name,_project.bind(key),U.IRIS,0,35,14)
		button.disabled=not plan.ok and key!="well"
		if not plan.ok:
			button.tooltip_text=plan.message
			U.wrap(card,plan.message,13,U.CINNAMON)
	var stores:=_side(true,248,430)
	U.label(stores,"卸货与物资",17,U.IRIS,true)
	var key:String=voyage.get("pack","")
	if key!="":
		var pack:Dictionary=Colony.PACKS[key]
		U.wrap(stores,pack.name+"　·　"+C.pretty(pack.items),15,U.INK)
		U.wrap(stores,pack.tip,14)
		U.button(stores,"卸下"+pack.name,_unload,U.SUN,0,41)
	else:U.wrap(stores,"本次没有待卸的物资。下次预约时可选择一包建材。",14)
	U.line(stores)
	U.label(stores,"存放在岛上",15,U.IRIS,true)
	U.wrap(stores,C.pretty(camp.farm.materials) if not camp.farm.materials.is_empty() else "暂时没有建材。",14,U.INK)
	U.line(stores)
	var pilots:=PackedStringArray()
	for id in voyage.crew:pilots.append(C.name_of(id)+"　水利 "+str(t.staff.level(id,"水利"))+" 级")
	U.wrap(stores,"\n".join(pilots),14,U.MUTED)
	U.wrap(stores,"学生工程本航次已用完。" if voyage.worked else "还可做一项学生工程。",14,U.CINNAMON)
	U.spacer(stores)
	var buttons:=U.row(stores,6)
	U.grow(U.button(buttons,"看井位",_view.bind("well"),U.MINT,0,35,14))
	U.grow(U.button(buttons,"看分拣棚",_view.bind("market"),U.SOFT,0,35,14))
	_prompt()

func _unload() -> void:
	var r:=camp.unload(t)
	if r.ok:
		h._tone("stamp")
		_change(pane,false)
	hint.text=r.message

func _project(key:String) -> void:
	if key=="well":
		_change("edit",false)
		install_well=true
		_start("","well")
		return
	var r:=camp.upgrade(t,key)
	if r.ok:
		h._tone("carpentry")
		_change(pane,false)
		room.view("farm" if key=="frames" else "well")
	hint.text=r.message

func _cargo() -> void:
	var container:=_side(false,284,497)
	U.label(container,"等待装船",18,U.IRIS,true)
	var farm:=camp.farm
	U.wrap(container,"粮食 %d / %d 份   ·   本岛可接 %d 份"%[farm.count(),camp.capacity(),t.sea.free_bins(t)],14)
	var cargo:=camp.stock(t.sea.islands[camp.address])
	var scroll:=_scroll(container,6)
	if cargo.is_empty():U.wrap(scroll,"目前没有可带回的货物。采收后可以在这里装船。")
	for id:String in cargo:
		var box:=U.col(U.box(scroll,U.SOFT,10,8),5)
		U.label(box,C.name_of(id)+"　× %d"%cargo[id],16,U.IRIS,true)
		if id in C.CROPS:
			var v:=PackedStringArray()
			for i in [2,1,0]:
				var n:=farm.grade_count(id,i)
				if n:v.append(C.GRADES[i]+" "+str(n))
			U.wrap(box,"　".join(v),14,U.INK)
		var options:=U.row(box,5)
		for n in [1,4,0]:
			var button:=U.button(options,"装 %d"%n if n else "尽量装",_load.bind(id,n),U.PAPER,0,35,14)
			U.grow(button)
			button.disabled=t.sea.remaining()<=0 or (id in C.CROPS and t.sea.free_bins(t)<1) or (n>0 and (n>cargo[id] or n>t.sea.remaining() or (id in C.CROPS and n>t.sea.free_bins(t))))
	var bulk:=U.button(container,"装满空舱",_load.bind("",0),U.IRIS)
	bulk.disabled=cargo.is_empty() or t.sea.remaining()<1 or t.sea.shippable(t,camp.address).is_empty()
	var right:=_side(true,233,376)
	U.label(right,"返航清单",17,U.IRIS,true)
	U.wrap(right,"余舱 %d 件"%t.sea.remaining(),15,U.CINNAMON)
	var content:=_scroll(right)
	U.wrap(content,C.pretty(voyage.cargo) if not voyage.cargo.is_empty() else "还没有带回的东西。",15,U.INK)
	if voyage.get("pack","")!="":
		U.wrap(content,"未卸的"+Colony.PACKS[voyage.pack].name+"会随船返还。",14,U.CINNAMON)
		U.button(content,"现在卸下",_unload,U.SUN)
	if not voyage.cargo_out.is_empty():U.wrap(content,"委托物资尚未交付。",14,U.CINNAMON)
	if not camp.port():
		U.line(content)
		U.wrap(content,"分岛仓暂停运转，暂时只能亲自运回作物。" if site.open_quay else "回镇立项分岛仓后，可请领航员定期运货。")
	U.button(right,"查看栈桥",_view.bind("quay"),U.SOFT)
	U.button(right,"回到营地",cancel,U.MINT)
	_prompt()

func _load(id:String,n:int) -> void:
	var r:=t.sea.transfer_stock(t,id,n)
	if r.ok:
		h._tone("stamp")
		_change("cargo",false)
	hint.text=r.message

func _layout() -> void:
	var left:=_side(false,218,485)
	U.label(left,"驻点布置",18,U.IRIS,true)
	var grid:=GridContainer.new()
	grid.columns=2
	grid.add_theme_constant_override("h_separation",5)
	grid.add_theme_constant_override("v_separation",6)
	left.add_child(grid)
	for kind:String in Colony.DECOR:
		var button:=U.button(grid,C.name_of(kind)+" "+str(C.DECOR[kind]),_new.bind(kind),U.SOFT,90,38,13)
		button.tooltip_text="布置一处%s需要 %d 点。"%[C.name_of(kind),C.DECOR[kind]]
	U.line(left)
	U.label(left,"收纳箱　%d 件"%site.stored.size(),15,U.IRIS,true)
	var log_list:=_scroll(left)
	if site.stored.is_empty():U.wrap(log_list,"点击现场的田框或设施可以移动和收纳。",14)
	for id:String in site.stored:
		var data:Dictionary=site.stored[id]
		var item_name:=C.name_of(data.kind)
		if data.kind=="soil":item_name+=" %02d 号"%(int(id.substr(6))+1)
		U.button(log_list,"放回"+item_name,_start.bind(id,data.kind),U.MINT,0,34,14)
	U.line(left)
	var camera:=U.row(left,5)
	U.grow(U.button(camera,"全田",_view.bind("edit"),U.SOFT,0,36,14))
	U.grow(U.button(camera,"井位",_view.bind("well"),U.SOFT,0,36,14))
	U.grow(U.button(camera,"栈桥",_view.bind("quay"),U.SOFT,0,36,14))
	var display:=U.button(left,"地质　"+("开" if soil else "关"),Callable(),U.MINT if soil else U.SOFT)
	display.disabled=false
	display.pressed.connect(_toggle.bind(display))
	build_box=_side(true,242,439)
	_edit_card()
	_prompt()

func _edit_card() -> void:
	U.remove_all(build_box)
	if not preview.is_empty():
		U.label(build_box,C.name_of(preview.kind)+"　·　选址",18,U.IRIS,true)
		shape_info=U.wrap(build_box,"",14,U.INK)
		warning=U.wrap(build_box,"",14,U.DANGER)
		U.line(build_box)
		U.wrap(build_box,"移动鼠标预览，左键定点。再点一次地面可以换位置。",14)
		var row:=U.row(build_box,6)
		U.grow(U.button(row,"转向  R",_rotate,U.SOFT,0,35,14))
		U.grow(U.button(row,"推荐位",_reset,U.MINT,0,35,14))
		if preview.kind=="well":U.wrap(build_box,"青色为淡水含水层。四个井心格都要落在含水层内。",14)
		if preview.kind=="outpost":U.wrap(build_box,"靠岸六排是承重陆基，向海四排需要可通航的水域。",14)
		U.spacer(build_box)
		permit=U.button(build_box,"确认打井" if install_well else "确认安放",_commit,U.IRIS)
		U.button(build_box,"取消放置",_clear,U.SOFT,0,37)
		_inspect()
		return
	if picked in site.pieces:
		var data:Dictionary=site.pieces[picked]
		var dims:=Site.shape(data.kind,data.turn)
		U.label(build_box,C.name_of(data.kind),18,U.IRIS,true)
		U.wrap(build_box,"%d × %d 格　·　%.2f 平方米"%[dims.x,dims.y,dims.x*dims.y*.25],14)
		var blocked:=camp.editable(picked)
		if blocked!="":U.wrap(build_box,blocked,14,U.CINNAMON)
		elif picked=="outpost":U.wrap(build_box,"收起后暂停集货与自动补给，已存物资会保留。",14,U.CINNAMON)
		elif picked=="well":U.wrap(build_box,"收起井会暂停灌溉，已装设备和工程进度保留。",14,U.CINNAMON)
		elif data.kind=="soil":U.wrap(build_box,"田框可以搬动，肥力和轮作记录留在原地。",14)
		U.button(build_box,"搬动"+C.name_of(data.kind),_start.bind(picked,data.kind),U.IRIS).disabled=blocked!=""
		U.button(build_box,"收纳"+C.name_of(data.kind),_pack.bind(picked),U.BLUSH).disabled=blocked!=""
	else:
		U.label(build_box,"点击一处物件",17,U.IRIS,true)
		U.wrap(build_box,"移动田框和设施不消耗点数。去扩建页购买田框、凿井或接通自动灌溉。",14)
		U.button(build_box,"去扩建",_change.bind("works"),U.MINT)
	U.line(build_box)
	U.label(build_box,"地质图例",15,U.IRIS,true)
	for tag in ["含水层","岩基","实土","松砂","软泥"]:
		var line:=U.row(build_box,9)
		var tile:=ColorRect.new()
		tile.color=Color(Room.SOIL[tag])
		U.size_of(tile,16,16)
		line.add_child(tile)
		U.label(line,tag+"   "+{"含水层":"可打井","岩基":"可建仓","实土":"可耕种","松砂":"只宜轻装饰","软泥":"不宜建造"}[tag],14,U.MUTED)

func _toggle(button:Button) -> void:
	soil=not soil
	room.planning(soil)
	button.text="地质　"+("开" if soil else "关")
	U.paint(button,U.MINT if soil else U.SOFT)

func _clear() -> void:
	if install_well:_change("works");return
	room.clear_ghost()
	moving=""
	preview={}
	pinned=false
	room.mark(picked)
	_edit_card()
	_prompt()

func _pack(id:String) -> void:
	var r:=camp.store(t,id)
	if r.ok:
		h._tone("carpentry")
		_change("edit",false)
	hint.text=r.message

func _new(kind:String) -> void:
	install_well=false
	_start("",kind)

func _start(id:String,kind:String) -> void:
	install_well=kind=="well" and id==""
	moving=id
	var old:Dictionary=site.pieces.get(id,site.stored.get(id,{}))
	preview=old.duplicate() if not old.is_empty() else Site.make(kind,Site.COAST,Site.WATERWELL if install_well else Site.cell(w._target))
	room.begin(id,kind)
	pinned=id!="" or install_well
	if pinned:
		var at:=Site.position(preview)
		w._set_shot(at+Vector3(.62,.168,.15),12.413,1.131,-.028)
		if kind in ["well","outpost"] and not soil:
			soil=true
			room.planning(true)
			for btn:Button in page.find_children("*","Button",true,false):
				if btn.text.begins_with("地质　"):
					btn.text="地质　开"
					U.paint(btn,U.MINT)
	_edit_card()

func _reset() -> void:
	var kind:String=preview.kind
	if kind=="well":preview=Site.make(kind,Site.COAST,Site.WATERWELL)
	elif kind=="outpost":preview=Site.make(kind,Site.COAST,Site.QUAY)
	elif kind=="soil":preview=Site.make(kind,Site.COAST,Site.slot(int(moving.substr(6))))
	elif moving!="":preview=site.pieces.get(moving,site.stored.get(moving,preview)).duplicate()
	else:preview=Site.make(kind,Site.COAST,Vector2i(-18,6))
	w._set_shot(Site.position(preview)+Vector3(.54,.19,.18),12.572,1.048,-.057)
	pinned=true
	_inspect()

func _position(at:Vector2i) -> void:
	var dims:=Site.shape(preview.kind,preview.turn)
	var p:=at-Vector2i(floori(dims.x*.5),floori(dims.y*.5))
	if p.x==preview.x and p.y==preview.y:return
	preview.x=p.x
	preview.y=p.y
	_inspect()

func _rotate() -> void:
	var center:=Site.bounds(preview).get_center()
	preview.turn=posmod(int(preview.turn)+1,4)
	var dims:=Site.shape(preview.kind,preview.turn)
	preview.x=center.x-floori(dims.x*.5)
	preview.y=center.y-floori(dims.y*.5)
	_inspect()

func _inspect() -> void:
	var result:=site.can_place("well",preview) if install_well else camp.plan_edit(t,moving,preview)
	var area:=Site.bounds(preview)
	room.draw(preview,result)
	var price:int=Colony.PROJECTS.well.fee if install_well else result.get("price",0)
	shape_info.text="%d × %d 格  ·  %.2f 平方米\n%s  ·  承载 %d 级\n高差 %d 厘米  ·  邻差 %d 厘米"%[area.size.x,area.size.y,area.get_area()*.25,site.geology(Site.COAST,area.get_center()),result.get("grade",0),result.get("rise",0),result.get("step",0)]
	if result.ok and install_well:result=camp.upgrade_plan(t,"well",preview)
	warning.text=("符合条件" + ("　·　%d 点"%price if price>0 else "　·　免收费用")) if result.ok else result.message
	warning.add_theme_color_override("font_color",U.IRIS if result.ok else U.DANGER)
	permit.disabled=not result.ok
	hint.text="已定点。WASD 可移一格，R 转向，回车确认。" if pinned else "左键定点，黄色是入口，红色表示不符合条件。"

func _commit() -> void:
	if preview.is_empty():return
	var r:=camp.upgrade(t,"well",preview) if install_well else camp.edit(t,moving,preview)
	if r.ok:
		h._tone("carpentry")
		_change("works" if install_well else "edit",false)
		if r.has("piece"):
			picked=r.piece
			room.mark(picked)
			_edit_card()
	hint.text=r.message

func _press(at:Vector2,button:int) -> void:
	var id:=room.pick(at)
	if pane=="edit":
		if button==2:
			if not preview.is_empty():_clear()
			return
		if not preview.is_empty():
			pinned=true
			_position(room.hit(at))
			_inspect()
		else:
			picked=id
			room.mark(id)
			_edit_card()
	elif id in camp.farm.plots:
		current=id
		if pane!="farm":_change("farm",false)
		else:
			_fields()
			if button==1:_single()
	elif id=="outpost" or room.hit(at) in [Site.LANDING]:
		_change("cargo")
	elif id=="well" or Site.GROVE.has_point(room.hit(at)):_change("works")

func _motion(mouse:Vector2) -> void:
	if pane=="edit" and not preview.is_empty():
		if not pinned:_position(room.hit(mouse))
		return
	if pane=="farm":
		var id:=room.pick(mouse)
		if id in camp.farm.plots:
			var p:Dictionary=camp.farm.plots[id]
			var action_id:=_op(id)
			hint.text="第 %d 畦  ·  %s  ·  %s"%[p.index+1,"空地" if p.crop=="" else C.name_of(p.crop),VERBS.get(action_id,"查看")]
			if action_id=="sow":hint.text+=C.name_of(seed)
			return
	_prompt()

func event(e:InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE:
				if not preview.is_empty():_clear()
				else:cancel()
			KEY_Q,KEY_E:w._aim_yaw+=.208 if e.keycode==KEY_E else -.208
			KEY_R:
				if not preview.is_empty():_rotate()
				else:room.view("overview")
			KEY_1,KEY_2,KEY_3,KEY_4,KEY_5:
				if pane=="farm":_tool(tools.keys()[e.keycode-KEY_1])
			KEY_ENTER,KEY_KP_ENTER:
				if not preview.is_empty():_commit()
			KEY_W,KEY_A,KEY_S,KEY_D:
				var by:Vector2i={KEY_W:Vector2i.UP,KEY_S:Vector2i.DOWN,KEY_A:Vector2i.LEFT,KEY_D:Vector2i.RIGHT}[e.keycode]
				if preview.is_empty():room.pan(Vector2(by)*-57.)
				else:
					pinned=true
					_position(Site.bounds(preview).get_center()+by)
			_:return
	elif e is InputEventMouseButton:
		if e.pressed and e.button_index in [4,5]:w._zoom=clampf(w._zoom+(-1.26 if e.button_index==4 else 1.26),6.9,40.)
		elif e.button_index==2:
			if e.pressed:
				drag=false
				edge=e.position
			elif not drag:_press(e.position,2)
		elif e.pressed and e.button_index==1:_press(e.position,1)
	elif e is InputEventMouseMotion:
		if e.button_mask&MOUSE_BUTTON_MASK_RIGHT and (drag or edge.distance_squared_to(e.position)>16.):
			drag=true
			room.pan(e.relative)
		else:_motion(e.position)
	elif e is InputEventMagnifyGesture:w._zoom=clampf(w._zoom+(1.-e.factor)*20.,6.9,40.)
	else:return
	h.get_viewport().set_input_as_handled()

func cancel() -> void:
	room.close()
	h.context.remove_child(root)
	root.queue_free()
	h._controller=null
	h.close()
	h._area_buttons()
	h._save_now()
