extends RefCounted

## The printed numbers are permanent addresses, not a reconstruction of the
## ground. A removed frame leaves its original address blank. Jump to the
## world to see its actual position after a move.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const F=preload("res://scripts/settlement/Fields.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const OPS:={"harvest":"收获","water":"浇水","sow":"播种","fertilize":"施肥","calendar":"按历播种"}
const PREVIOUS:={"grain":"谷物","carrot":"胡萝卜","tomato":"番茄","gourd":"瓜类","leaf":"叶菜","legume":"豆类","radish":"白萝卜"}
const ICON:={"harvest":"ui_sickle","water":"ui_can","sow":"ui_seeds","fertilize":"ui_humus","calendar":"field_journal"}
var h
var t:Town
var group:=""
var groups:Array=[]
var ids:Array=[]
var cells:Dictionary={}
var slots:Dictionary={}
var width:=3
var current:=""
var marked:Array=[]
var choosing:=false
var detail:PanelContainer
var tray:VBoxContainer
var toolbar:HBoxContainer
var position_button:Button
var actions:Dictionary={}

static func dry(f:Dictionary) -> bool:
	return not f.locked and f.crop!="" and not f.ready and not f.wet and not f.prewater

static func state(f:Dictionary,busy:bool) -> Array:
	if busy:return ["照料中",U.LILAC,U.IRIS]
	if f.locked:return ["待开垦",U.SOFT,U.MUTED]
	if f.ready:return ["可收获",U.CUSTARD,U.CINNAMON]
	if f.prewater:return ["已预浇",Color("#D7F0FC"),Color("#1B6898")]
	if dry(f):return ["缺水",U.BLUSH,U.DANGER]
	if f.wet:return ["已浇水",U.MINT,U.TIDE]
	return ["可播种",Color("#F4EFE6"),U.CINNAMON]

static func model(f:Dictionary) -> String:
	if f.locked:return "stump"
	if f.crop=="":return "ui_soil"
	return "sample_"+str(f.crop)

func _asset(id:String,f:Dictionary) -> String:
	if f.crop!="" or f.locked or not t.layout.pieces.has(id):return model(f)
	var wet:bool=f.wet or f.prewater
	if t.layout.pieces[id].get("earth",false):return "field_wet" if wet else "field_dry"
	return "watered" if wet else "soil"

func open(host,args:Dictionary) -> void:
	h=host
	t=h.t
	var seed_id:String=args.get("id","")
	group=t.farm.plots[seed_id].group if seed_id in t.farm.plots else args.get("group",h.target_group)
	groups=t.farm.groups()
	if not t.farm.members("garden",true).is_empty() and "garden" not in groups:groups.push_front("garden")
	if group not in groups:group="garden" if groups.is_empty() else groups.front()
	h.target_group=group
	h.panel_page("田况与作业",C.clock(t.minute)+"    ·    "+("18 点查水" if t.minute<1080 else "现在浇水算明天"),1008,633)
	ids=t.farm.members(group,true)
	slots.clear()
	cells.clear()
	actions.clear()
	marked.clear()
	current=""
	position_button=null
	if ids.is_empty():
		h.inline_item(h.body,"给菜苗留一块地","把收起的田框放回来，或向祭坛借一畦公田。","ui_soil",U.MINT,116)
		h.footer("收纳箱",h.visit_ui.bind("stored"),U.MINT)
		h.footer("去祭坛",h.visit_ui.bind("altar"))
		return
	h.page_keys=key
	width=3 if group=="garden" else (2 if group=="glass" else (1 if group=="loan" else 4))
	for id:String in ids:
		slots[int(t.farm.plots[id].index)]=id
		if id in args.get("marked",[]) and not t.farm.plots[id].locked and not t.staff.field_locked(id):marked.append(id)
	choosing=args.get("choosing",false)
	_navigation()
	var main:=U.row(h.body,17)
	var tilemap:=GridContainer.new()
	tilemap.columns=width
	tilemap.add_theme_constant_override("h_separation",7)
	tilemap.add_theme_constant_override("v_separation",6)
	tilemap.custom_minimum_size.x=536
	tilemap.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	main.add_child(tilemap)
	var rows:=maxi(width,ceili((slots.keys().max()+1)/float(width)))
	if group in F.Board.BANKS:
		# New river districts can consist of only one or two strips.
		tilemap.columns=mini(3,ids.size()) if ids.size()<=9 else 4
		width=tilemap.columns
		rows=maxi(1,ceili(ids.size()/float(width)))
		for plot:String in ids:_tile(tilemap,t.farm.plots[plot].index,mini(146,floori(344./rows)-6))
	else:
		for index in rows*width:_tile(tilemap,index,mini(151,floori(344./rows)-6))
	detail=U.box(main,U.SOFT,16,10,23)
	U.grow(detail)
	tray=U.col(h.body,6)
	if group=="glass":h.footer("进温室",h.greenhouse,U.MINT).disabled=not t.active("glasshouse")
	else:position_button=h.footer("看位置",_focus,U.SOFT,98)
	if group!="loan":h.footer("种植历   C",_calendar,U.MINT)
	h.footer("选种 · "+C.name_of(t.farm.selected),h.visit_ui.bind("seeds"),U.SOFT)
	h.footer("水利与喷头",_water_page,U.SOFT)
	h.footer("派同学照料",h.visit_ui.bind("staff",{"group":group}))
	_pick(seed_id if seed_id in ids else _first(args.get("priority","")),false)
	_batch()

func _first(priority:String) -> String:
	for status:String in [priority,"ready","dry","open"]:
		for id:String in ids:
			var f:Dictionary=t.farm.plots[id]
			if t.staff.field_locked(id):continue
			if (status=="ready" and f.ready) or (status=="dry" and dry(f)) or (status=="open" and not f.locked):return id
	return ids[0]

func _navigation() -> void:
	var line:=U.row(h.body,8)
	var i:=groups.find(group)
	if groups.size()>1:
		U.label_button(line,"‹  Q","上个田区",_move.bind(-1),U.SOFT,63,40)
	U.label(line,F.region_name(group),21,U.TIDE,true)
	if groups.size()>1:
		U.label(line,"%d / %d"%[i+1,groups.size()],14,U.MUTED)
		U.label_button(line,"E  ›","下个田区",_move.bind(1),U.SOFT,63,40)
	U.spacer(line)
	var empty:=0
	var thirsty:=0
	for id:String in ids:
		var f:Dictionary=t.farm.plots[id]
		empty+=int(not f.locked and f.crop=="")
		thirsty+=int(dry(f))
	var ripe:=t.farm.ready_count(group)
	for data:Array in [["可收",ripe,"只选成熟",U.CUSTARD],["缺水",thirsty,"只选缺水",U.BLUSH]]:
		if data[1]>0:
			var button:=U.button(line,"%s %d"%[data[0],data[1]],_preset.bind(data[2]),data[3],76,36,14)
			button.tooltip_text=data[2]+"的作物，跳过同学照料中的田畦"
		else:U.tag(line,data[0]+" 0",U.SOFT,U.MUTED,14)
	U.tag(line,"空畦 %d"%empty,U.SOFT,U.MUTED,14)
	U.button(line,"田区一览",h.visit_ui.bind("farms",{"group":group}),U.MINT,102,38)
	toolbar=U.row(line,6)

func _tile(parent:GridContainer,index:int,height:int) -> void:
	if index not in slots:
		var space:=U.label(parent,"%02d   空位"%(index+1),14,U.MUTED,false)
		space.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		U.grow(space)
		space.custom_minimum_size.y=height
		return
	var id:String=slots[index]
	var f:Dictionary=t.farm.plots[id]
	var label:String="树桩" if f.locked else ("空畦" if f.crop=="" else C.name_of(f.crop))
	var info:=state(f,t.staff.field_locked(id))
	var cell:=U.hit(parent,"%02d  %s  %s"%[index+1,label,info[0]],_pick.bind(id,true),0,height,17,.026)
	U.grow(cell)
	cell.tooltip_text=t.farm.field_name(id)+"　"+label+" · "+info[0]
	var paper:=U.shape(cell,info[1],17)
	var w:=mini(82,height-9)
	var icon:TextureRect=h.miniatures.card(_asset(id,f),w,true)
	if f.locked:icon.modulate=Color(1.,1.,1.,.66)
	cell.add_child(icon)
	U.middle(icon,w,w,-32. if width==4 else -40.,2.)
	var dx:=1. if width==4 else 4.
	var x:=U.label(cell,label,15,U.MUTED if f.locked else U.INK,true)
	U.place(x,.5,.5,dx,-25,66,25)
	var status:=U.label(cell,info[0],14,info[2],true)
	U.place(status,.5,.5,dx,1,66,22)
	var flag:=U.shape(cell,U.PAPER,11)
	U.place(flag,0.,0.,4,4,27,21)
	var number:=U.centered(flag,"%02d"%(index+1),12,U.MUTED)
	cells[id]={"btn":cell,"paper":paper,"flag":flag,"number":number,"tone":info[1],"index":index}

func _paint() -> void:
	for id:String in cells:
		var slot:Dictionary=cells[id]
		var selected:=current==id
		var checked:=choosing and id in marked
		var dim:bool=choosing and (t.farm.plots[id].locked or t.staff.field_locked(id))
		slot.btn.modulate.a=.62 if dim else 1.
		var style:=U.frame(slot.tone,0,0,17,U.TIDE if checked else (U.IRIS if selected else U.VOID),3 if selected else 0)
		if selected or checked:style.set_border_width_all(3 if selected else 2)
		slot.paper.add_theme_stylebox_override("panel",style)
		slot.flag.add_theme_stylebox_override("panel",U.frame(U.TIDE if checked else (U.IRIS if selected else U.PAPER),0,0,12))
		slot.number.add_theme_color_override("font_color",U.CLOUD if checked or selected else U.MUTED)
		slot.flag.offset_right=46 if checked else 31
		slot.number.text=("✓ " if checked else "")+"%02d"%(int(slot.index)+1)

func _pick(id:String,toggle:bool) -> void:
	if id not in ids:return
	current=id
	h.current_plot=id
	h.here.args.id=id
	if choosing and toggle and not t.farm.plots[id].locked and not t.staff.field_locked(id):
		if id in marked:marked.erase(id)
		else:marked.append(id)
		_batch()
	_paint()
	_details()
	if toggle:h._tone()

func _focus() -> void:
	if current in t.layout.pieces:
		h.close()
		h.place_area(h.land.content_zone(current),current)

func _move(step:int) -> void:
	if groups.size()<2:return
	h.visit_ui("field",{"group":groups[posmod(groups.find(group)+step,groups.size())]},false)

func _calendar() -> void:
	h.visit_ui("rotation",{"group":group,"tab":2 if group in t.rotation.plans else 0})

func key(code:int) -> bool:
	match code:
		KEY_Q:_move(-1)
		KEY_E:_move(1)
		KEY_C:
			if group=="loan":return false
			_calendar()
		KEY_R:_pick_row()
		KEY_SPACE:
			if not choosing:_mode(true)
			_pick(current,true)
		KEY_ESCAPE:
			if not choosing:return false
			_mode(false)
		KEY_LEFT,KEY_RIGHT,KEY_UP,KEY_DOWN:
			var step:int={KEY_LEFT:-1,KEY_RIGHT:1,KEY_DOWN:width,KEY_UP:-width}[code]
			if group in F.Board.BANKS:
				var at:=ids.find(current)+step
				if at>=0 and at<ids.size():_pick(ids[at],false)
				return true
			var i:int=t.farm.plots[current].index+step
			while i>=0 and i<=int(slots.keys().max()):
				if i in slots:
					_pick(slots[i],false)
					break
				i+=step
		_:return false
	return true

func _details() -> void:
	U.remove_all(detail)
	var f:Dictionary=t.farm.plots[current]
	var info:=state(f,t.staff.field_locked(current))
	if position_button:position_button.disabled=not current in t.layout.pieces
	var sheet:=U.col(detail,7)
	var row:=U.row(sheet,10)
	row.add_child(h.miniatures.card(_asset(current,f),74,true))
	var title:=U.col(row,3,true)
	title.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var crop:String=C.name_of(f.crop) if f.crop!="" else ("树桩" if f.locked else "空畦")
	U.label(title,"%02d 号畦　%s"%[int(f.index)+1,crop],19,U.INK,true)
	var type_:="露地" if t.layout.pieces.get(current,{}).get("earth",false) else "预制框"
	if group=="glass":type_="温室"
	if group=="loan":type_="公田"
	if f.locked:type_="草地"
	U.label(title,info[0]+(" · "+C.GRADES[f.quality] if f.crop!="" else "")+" · "+type_,14,info[2],true)
	if group!="glass" and current!="loan":U.button(row,"整理",h.visit_ui.bind("property",{"id":current}),U.PAPER,69,37)
	if f.locked:
		U.wrap(sheet,"红瓦谷仓建成后，树桩旁就能开田。也可以通过「整理」在这里退耕。",16)
		U.button(sheet,"查看谷仓",h.visit_ui.bind("build",{"focus":"barn"}),U.PAPER)
		return
	var soil:=U.row(sheet,7)
	U.label(soil,"肥力  %d / 3"%f.fertility,14,U.INK,true)
	for n in 3:U.track(soil,int(n<int(f.fertility)),1,U.TIDE,25,8,U.CLOUD)
	U.spacer(soil)
	U.label(soil,"前作　"+PREVIOUS.get(f.last,"无"),14,U.MUTED)
	var note:=""
	if f.ready:note="这一畦可以收了，仓里还可放 %d 份。"%maxi(0,t.capacity()-t.farm.count())
	elif f.crop=="":
		var variety:=t.farm.planting(t,f,t.farm.selected)
		note="%s种子 %d 点　·　生长 %d 天　·　%s"%[C.name_of(t.farm.selected),C.CROPS[t.farm.selected].seed,variety.days,C.GRADES[variety.quality]]
	elif f.trial>=0:
		note="试种　·　"+("再过 %d 分钟成熟"%ceili(f.trial) if f.wet else ("明早开始生长" if f.prewater else "浇水后 %d 分钟成熟"%ceili(f.trial)))
		U.track(sheet,f.trial_duration-f.trial,f.trial_duration,U.TIDE,80,7,U.PAPER)
	else:
		var end:=t.day+int(f.days-f.age)+int(t.minute>=1080 and not f.eligible)
		note="已长 %d / %d 天　·　每天浇水，预计%s收成"%[f.age,f.days,C.date(end)]
		U.track(sheet,f.age,f.days,U.TIDE,80,7,U.PAPER)
	U.wrap(sheet,note,15,U.INK)
	if group in t.rotation.plans:U.wrap(sheet,"种植历　"+t.rotation.explain(t,current),14,U.IRIS)
	var gap:=U.spacer(sheet,1,1)
	U.grow(gap,true)
	if choosing:
		U.label(sheet,"自选作业　·　已选 %d 畦"%marked.size(),16,U.TIDE,true)
		U.wrap(sheet,"点选地块，或用方向键和空格勾选。作业前可核对时间和花费。同学正在照料的畦会跳过。",14)
		var adjust:=U.row(sheet,6)
		for what in ["只选缺水","只选成熟","清空"]:
			U.grow(U.button(adjust,what,_preset.bind(what),U.PAPER,0,40,14))
		return
	var busy:=t.staff.field_locked(current)
	var prompt:="单畦作业　·　每次 5 分钟"
	if busy:prompt="同学正在照料，等收工后再来看看。"
	elif t.eligible_teacher()!="":prompt=t.eligible_teacher()
	elif dry(f):
		if t.minute>=1080:prompt="现在可以预浇明天的水"
		elif t.minute+5>=1080:prompt="完成时已到 18 点，水会留到明天。"
		else:prompt="赶在 18 点前浇水"
	elif not f.ready and f.crop=="":
		var err:=t.direct_issue(current,"sow",t.farm.selected)
		if err!="":prompt=err
	U.wrap(sheet,prompt,14,U.DANGER if busy or dry(f) else U.MUTED)
	var direct:=GridContainer.new()
	direct.columns=2
	direct.add_theme_constant_override("h_separation",7)
	direct.add_theme_constant_override("v_separation",6)
	sheet.add_child(direct)
	for op:String in ["harvest","water","sow","fertilize"]:
		var err:=t.direct_issue(current,op,t.farm.selected)
		var caption:=_name(op)+("  "+C.name_of(t.farm.selected) if op=="sow" else "")
		var btn:=U.button(direct,caption,_act.bind(current,op),U.TIDE if t.smart_for(current)==op else U.PAPER,0,41)
		btn.disabled=err!=""
		btn.tooltip_text=err if err!="" else "只对 %d 号畦作业"%[int(f.index)+1]
		U.grow(btn)

func _name(op:String) -> String:
	return "预浇" if op=="water" and t.minute>=1080 else OPS[op]

func _act(id:String,op:String) -> void:
	h.handle(t.manual([id],op,t.farm.selected),true)

func _water_page() -> void:
	h.visit_ui("irrigation",{"group":group,"row":current})

func _pick_row() -> void:
	choosing=true
	marked.clear()
	for id:String in t.row_items(current):
		if not t.staff.field_locked(id):marked.append(id)
	_reselect()

func _mode(value:bool) -> void:
	choosing=value
	marked.clear()
	_reselect()

func _preset(label:String) -> void:
	choosing=true
	marked.clear()
	for id:String in ids:
		var f:Dictionary=t.farm.plots[id]
		if f.locked or t.staff.field_locked(id):continue
		if (label=="只选缺水" and dry(f)) or (label=="只选成熟" and f.ready):marked.append(id)
	if not marked.is_empty() and current not in marked:
		current=marked.front()
		h.current_plot=current
		h.here.args.id=current
	_reselect()

func _reselect() -> void:
	_batch()
	_paint()
	_details()

func _batch() -> void:
	# Most work follows printed order. The copper can follows the ground
	# so a row remains a row after rotating, moving or reusing a frame.
	var members:=[]
	for id:String in ids:
		if not t.farm.plots[id].locked and (not choosing or id in marked):members.append(id)
	h.here.args.choosing=choosing
	h.here.args.marked=marked.duplicate()
	U.remove_all(toolbar)
	U.button(toolbar,"结束自选" if choosing else "自选作业",_mode.bind(not choosing),U.TIDE if choosing else U.CUSTARD,110,40)
	U.remove_all(tray)
	var header:=U.row(tray,10)
	var caption:="自选　%d 畦"%members.size() if choosing else "整片作业"
	U.label(header,caption,17,U.INK,true)
	var assigned:=t.steward(group)
	if assigned!="":U.label(header,"负责人  "+C.name_of(assigned),14,U.TIDE,true)
	U.label(header,"只算当前能操作的畦",14,U.MUTED,false,true)
	var row:=U.button(header,"选这一行   R",_pick_row,U.MINT,122,34,14)
	row.tooltip_text="按实地垄向选择相邻田畦，跳过同学正在照看的畦。"
	U.label(header,"空格  勾选地块" if not choosing else "Esc  结束自选",14,U.IRIS,true)
	var line:=U.row(tray,9)
	var options:=["harvest","water","sow","fertilize"]
	if group in t.rotation.plans:options.append("calendar")
	actions.clear()
	for op:String in options:
		var order:=t.water_order(group,members) if op=="water" and t.copper_can else members
		var plan:=t.manual_quote(order,op)
		var count:int=plan.ids.size() if plan.ok else 0
		var label:="%s %d 畦"%[_name(op),count]
		var btn:=U.hit(line,label,h.visit_ui.bind("batch",{"ids":order,"job":op,"seed":t.farm.selected}) if plan.ok else Callable(),0,66,19,.022)
		actions[op]=btn
		U.grow(btn)
		U.shape(btn,U.MINT if plan.ok else U.SOFT,19)
		var pic:TextureRect=h.miniatures.card(ICON[op],53,true)
		btn.add_child(pic)
		U.middle(pic,53,53,-60.,0.)
		var top:=U.label(btn,label,16,U.INK if plan.ok else U.MUTED,true)
		U.place(top,.5,.5,-20,-25,111,27)
		var hint:="暂不可用" if not choosing or not members.is_empty() else "先选地块"
		if plan.ok:hint="%d 分钟"%plan.minutes+(" · %d 点"%plan.cost if plan.cost else "")
		if plan.ok and op=="water":
			var vacant:=empty_count(t,plan.ids)
			if vacant:hint+=" · 含空畦 %d"%vacant
		var sub:=U.label(btn,hint,13,U.TIDE if plan.ok else U.MUTED)
		U.place(sub,.5,.5,-22,2,127,22)
		if not plan.ok:
			pic.modulate.a=.53
			btn.tooltip_text=plan.message

static func empty_count(town:Town,selected:Array) -> int:
	var vacant:=0
	for id:String in selected:
		if town.farm.plots[id].crop=="":vacant+=1
	return vacant

func confirm(host,args:Dictionary) -> void:
	h=host
	t=h.t
	var plan:=t.manual_quote(args.ids,args.job,args.seed)
	var operation:=_name(args.job) if args.job in OPS else "作业"
	h.panel_page("批量"+operation,"老师亲手操作",692,399+mini(3,floori((args.ids.size()-1)/4.))*59)
	if not plan.ok:
		h.inline_item(h.body,"现在没有能操作的畦",plan.message,"ui_glove",U.BLUSH,89)
		h.footer("调整田区",h.back)
		return
	var region:String=F.region_name(t.farm.plots[plan.ids[0]].group)
	var summary:=U.row(U.box(h.body,U.MINT,15,9,20),14)
	summary.add_child(h.miniatures.card(ICON[args.job],79,true))
	var stats:=U.col(summary,5,true)
	stats.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var price:="  ·  种子 %d 点"%plan.cost if plan.cost else ""
	if args.job=="fertilize":price="  ·  堆肥 %d 份"%plan.ids.size()
	var label:="%s　·　%d 畦"%[region,plan.ids.size()]
	var vacant:=empty_count(t,plan.ids)
	if args.job=="water" and vacant:label+="　含 %d 畦空地"%vacant
	U.label(stats,label,19,U.TIDE,true)
	U.label(stats,C.clock(t.minute)+"    →    "+C.clock(plan.at)+"　·　%d 分钟"%plan.minutes+price,16,U.INK,true)
	var time:=U.row(h.body)
	U.label(time,"作业顺序",17,U.INK,true,true)
	var dif:int=args.ids.size()-plan.ids.size()
	if dif>0:U.tag(time,"跳过 %d 畦"%dif,U.SOFT,U.MUTED)
	if args.job=="calendar":U.label(time,"按种植历播种",14,U.TIDE,true)
	var list:=GridContainer.new()
	list.columns=mini(4,plan.ids.size())
	list.add_theme_constant_override("h_separation",6)
	list.add_theme_constant_override("v_separation",6)
	h.body.add_child(list)
	for n in plan.ids.size():
		var id:String=plan.ids[n]
		var f:Dictionary=t.farm.plots[id]
		var crop:String=plan.by_plot.get(id,f.crop)
		var asset:=_asset(id,f) if crop=="" else "sample_"+crop
		var tint:=U.SOFT if f.crop!="" or crop!="" else Color("#F5EDE0")
		var cell:=U.box(list,tint,9,3,17)
		U.grow(cell)
		var row:=U.row(cell,6)
		row.add_child(h.miniatures.card(asset,48,true))
		var target:="%02d  "%(int(f.index)+1)+(C.name_of(crop) if crop!="" else "空畦")
		U.label(row,target,15,U.INK,true)
		if plan.ids.size()==1:U.label(row,"　·　"+state(f,false)[0],14,U.MUTED)
	if t.minute<1080 and plan.at>=1080:
		var count:=0
		for end:int in plan.ends:count+=int(end+t.minute>=1080)
		h.paragraph("有 %d 畦在 18 点查水时或之后完成。"%count+("这些水会留到明天。" if args.job=="water" else "缺水的作物今天不会生长。"),U.DANGER)
	elif args.job=="water" and t.minute>=1080:h.paragraph("这些水会留到明天，今天的生长已经结算。",U.CINNAMON)
	h.paragraph("同学开工时会先接手自己的田。时间和花费按老师实际完成的畦数计算。")
	h.footer("返回",h.back,U.SOFT)
	h.footer("确认"+operation,_work.bind(plan.ids,args.job,args.seed))

func _work(work:Array,job:String,seed:String) -> void:
	h.handle(t.manual(work,job,seed),true)
