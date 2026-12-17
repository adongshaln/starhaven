extends RefCounted

## The printed numbers are permanent addresses, not a reconstruction of the
## ground. A removed frame leaves its original address blank. Jump to the
## world to see its actual position after a move.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const F=preload("res://scripts/settlement/Fields.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const OPS:={"harvest":"收获","water":"浇水","sow":"播种","fertilize":"施肥","calendar":"按历播种"}
const PREVIOUS:={"grain":"谷物","carrot":"胡萝卜","tomato":"番茄","gourd":"瓜类","leaf":"叶菜","legume":"豆类","radish":"白萝卜","root":"根茎","berry":"浆果","oilseed":"油料","allium":"葱蒜"}
var h
var t:Town
var group:=""
var groups:Array=[]
var ids:Array=[]
var cells:Dictionary={}
var slots:Dictionary={}
var width:=3
var current:=""
var detail:PanelContainer
var position_button:Button
var suggestion:Dictionary={}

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
	suggestion=args.get("suggestion",{})
	var seed_id:String=args.get("id","")
	group=t.farm.plots[seed_id].group if seed_id in t.farm.plots else args.get("group",h.target_group)
	groups=t.farm.groups()
	if not t.farm.members("garden",true).is_empty() and "garden" not in groups:groups.push_front("garden")
	if group not in groups:group="garden" if groups.is_empty() else groups.front()
	h.target_group=group
	if seed_id in t.farm.plots and suggestion.get("id","")==seed_id and suggestion.get("job","") in OPS:
		_guided(seed_id)
		return
	h.panel_page("逐畦照料",C.clock(t.minute)+"    ·    "+("18 点查水" if t.minute<1080 else "现在浇水算明天"),1008,633)
	ids=t.farm.members(group,true)
	slots.clear()
	cells.clear()
	current=""
	position_button=null
	if ids.is_empty():
		h.inline_item(h.body,"给菜苗留一块地","把收起的田框放回来，或向祭坛借一畦公田。","ui_soil",U.MINT,116)
		h.footer("收纳箱",h.visit_ui.bind("stored"),U.MINT)
		h.footer("去祭坛",h.visit_ui.bind("altar"))
		return
	h.page_keys=key
	width=3 if group=="garden" else (2 if group=="glass" else (1 if group=="loan" else 4))
	for id:String in ids:slots[int(t.farm.plots[id].index)]=id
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
	if group=="glass":h.footer("进温室",h.greenhouse,U.MINT).disabled=not t.active("glasshouse")
	else:position_button=h.footer("看位置",_focus,U.SOFT,98)
	if group!="loan":h.footer("种植历   C",_calendar,U.MINT)
	h.footer("选种 · "+C.name_of(t.farm.selected),h.visit_ui.bind("seeds"),U.SOFT)
	h.footer("水利与喷头",_water_page,U.SOFT)
	h.footer("派同学照料",h.visit_ui.bind("staff",{"group":group}))
	_pick(seed_id if seed_id in ids else _first(args.get("priority","")),false)

func _guided(id:String) -> void:
	current=id
	h.current_plot=id
	h.target_group=group
	cells.clear()
	slots.clear()
	position_button=null
	var p:Dictionary=t.farm.plots[id]
	var job:String=suggestion.job
	var seed:String=suggestion.get("seed",t.farm.selected)
	var hint:Dictionary=h.Steps.advice(t)
	var reason:=t.direct_issue(id,job,seed)
	var place:=F.region_name(group)+"   ·   %02d 号畦"%(int(p.index)+1)
	h.panel_page("逐畦照料",place,602,342)
	var sheet:=U.col(U.box(h.body,U.SOFT,23,18,23),14)
	var row:=U.row(sheet,20)
	var asset:="sample_"+seed if job in ["sow","calendar"] else _asset(id,p)
	row.add_child(h.miniatures.card(asset,116,true))
	var explanation:=U.col(row,7,true)
	explanation.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	U.label(explanation,hint.get("title",_name(job)),21,U.INK,true)
	U.wrap(explanation,reason if reason!="" else str(hint.get("text","")),16,U.DANGER if reason!="" else U.MUTED)
	var summary:=U.row(sheet,9)
	U.tag(summary,_name(job),U.MINT,U.TIDE,15)
	U.tag(summary,"%d 分钟"%(4 if job=="water" and t.copper_can else 5),U.PAPER,U.INK,15)
	if job=="sow":U.tag(summary,C.name_of(seed)+"   %d 点"%int(C.CROPS[seed].seed),U.CUSTARD,U.CINNAMON,15)
	h.footer("田况本",h.visit_ui.bind("field",{"id":id}),U.SOFT,155)
	h.footer("照料这一畦 · "+_name(job),_advised.bind(id,job,seed)).disabled=reason!=""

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
			button.tooltip_text=data[2]+"的作物，跳到第一畦可由老师处理的田"
		else:U.tag(line,data[0]+" 0",U.SOFT,U.MUTED,14)
	U.tag(line,"空畦 %d"%empty,U.SOFT,U.MUTED,14)
	U.button(line,"田区一览",h.visit_ui.bind("farms",{"group":group}),U.MINT,102,38)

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
		var style:=U.frame(slot.tone,0,0,17,U.IRIS if selected else U.VOID,3 if selected else 0)
		if selected:style.set_border_width_all(3)
		slot.paper.add_theme_stylebox_override("panel",style)
		slot.flag.add_theme_stylebox_override("panel",U.frame(U.IRIS if selected else U.PAPER,0,0,12))
		slot.number.add_theme_color_override("font_color",U.CLOUD if selected else U.MUTED)

func _pick(id:String,sound:bool) -> void:
	if id not in ids:return
	current=id
	h.current_plot=current
	h.here.args.id=current
	_paint()
	_details()
	if sound:h._tone()

func _focus() -> void:
	if current in t.layout.pieces:
		h.close()
		h.travel(h.land.content_zone(current),current)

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
	var busy:=t.staff.field_locked(current)
	var water_time:=4 if t.copper_can else 5
	var prompt:="单畦作业　·　浇水 %d 分钟"%water_time if not f.ready else "收获  5 分钟"
	if busy:prompt="同学正在照料，等收工后再来看看。"
	elif t.eligible_teacher()!="":prompt=t.eligible_teacher()
	elif dry(f):
		if t.minute>=1080:prompt="现在可以预浇明天的水"
		elif t.minute+water_time>=1080:prompt="完成时已到 18 点，水会留到明天。"
		else:prompt="赶在 18 点前浇水"
	elif f.wet and f.crop!="" and not f.ready:prompt="已浇水"
	elif not f.ready and f.crop=="":
		var err:=t.direct_issue(current,"sow",t.farm.selected)
		if err!="":prompt=err
	U.wrap(sheet,prompt,14,U.DANGER if busy or dry(f) else U.MUTED)
	var direct:=GridContainer.new()
	direct.columns=2
	direct.add_theme_constant_override("h_separation",8)
	sheet.add_child(direct)
	var operations:=[]
	if f.ready:operations.append("harvest")
	if f.crop=="":
		if group in t.rotation.plans:operations.append("calendar")
		operations.append("sow")
		if f.fertility<3:operations.append("fertilize")
	if not f.prewater and (not f.wet or t.minute>=1080) and not f.ready:operations.append("water")
	if operations.size()==1:direct.columns=1
	var recommended:=t.smart_for(current)
	for op:String in operations:
		var err:=t.direct_issue(current,op,t.farm.selected)
		var caption:=_name(op)+("  "+C.name_of(t.farm.selected) if op=="sow" else "")
		var btn:=U.button(direct,caption,_act.bind(current,op),U.TIDE if recommended==op else U.PAPER,0,43)
		btn.disabled=err!=""
		btn.tooltip_text=err if err!="" else "只对 %d 号畦作业"%[int(f.index)+1]
		U.grow(btn)

func _advised(id:String,job:String,seed:String) -> void:
	if h.handle(t.manual_one(id,job,seed),true):h.back()

func _name(op:String) -> String:
	return "预浇" if op=="water" and t.minute>=1080 else OPS[op]

func _act(id:String,op:String) -> void:
	h.handle(t.manual_one(id,op,t.farm.selected),true)

func _water_page() -> void:
	h.visit_ui("irrigation",{"group":group,"row":current})

func _preset(label:String) -> void:
	for id:String in ids:
		var f:Dictionary=t.farm.plots[id]
		if f.locked or t.staff.field_locked(id):continue
		if (label=="只选缺水" and dry(f)) or (label=="只选成熟" and f.ready):
			_pick(id,true)
			return

## Old links may carry a selection; it is only a starting point for inspection.
func confirm(host,args:Dictionary) -> void:
	var selected:Array=args.get("ids",[])
	open(host,{"group":host.target_group,"id":str(selected.front()) if not selected.is_empty() else ""})
