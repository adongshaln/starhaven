extends RefCounted

## Screen-space labels for existing 3D plots. One pool of buttons serves
## individual beds and large northern lots. The group positions come from
## the actual placed frames, including frames moved since planting.
const C=preload("res://scripts/settlement/Charter.gd")
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const F=preload("res://scripts/settlement/Fields.gd")
const Book=preload("res://scripts/settlement/ui/FieldBook.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const TINT:=[U.BLUSH,U.CUSTARD,U.SOFT,U.MINT,U.LILAC]
const INK:=[U.DANGER,U.CINNAMON,U.MUTED,U.TIDE,U.IRIS]
const WORDS:=["缺水","可收","空畦","湿润","照料中"]
const ICONS:=["ui_can","ui_basket","ui_seeds","ui_water","ui_register"]
const WIDE:=27.
const MAX_PINS:=45
var h
var t:Town
var active:=false
var launcher:Button
var handles:Control
var panel:Control
var hidden:=[]
var badges:=[]
var buttons:=[]
var box:Label
var seen:=[]
var sites:=[]
var groups:=[]
var counts:=[0,0,0,0,0]
var filter:=-1
var focus:=""
var stamp:=""
var previous:=""
var visible_ids:=[]
var zone:=""
var rendered:=-1

func attach(host,controls:Array) -> void:
	h=host
	t=h.t
	hidden=controls
	launcher=U.label_button(h.normal,"巡田   6","巡田",toggle,U.GLASS,112,36,14)
	U.place(launcher,0.,1.,142,-132,112,36)
	launcher.tooltip_text="查看缺水、成熟和空畦标记　·　6"
	handles=U.full(h.normal)
	handles.hide()
	panel=U.full(h.normal)
	panel.hide()
	var shelf:=U.box(panel,U.GLASS,12,9,33,Color(U.PAPER,.49),6)
	U.place(shelf,.5,1.,-419,-94,838,70)
	var row:=U.row(shelf,8)
	var home:=U.button(row,"全部",_choose.bind(-1),U.PAPER,79,46,15)
	buttons.append(home)
	for i in 3:
		var btn:=U.button(row,WORDS[i],_choose.bind(i),TINT[i],112,46,15)
		btn.tooltip_text="只标记"+WORDS[i]+"的田畦，再点一次跳到下一畦"
		buttons.append(btn)
	U.spacer(row)
	U.button(row,"田况本",_open,U.PAPER,88,46,15)
	U.button(row,"田区一览",h.visit_ui.bind("farms"),U.PAPER,103,46,15)
	U.button(row,"结束巡田   6",toggle,U.SUN,147,47,16)
	var hint:=U.box(panel,U.GLASS,15,5,22)
	U.place(hint,.5,1.,-259,-142,518,38)
	box=U.label(hint,"",15,U.CLOUD,true)
	box.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	box.clip_text=true
	box.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS

func toggle() -> void:
	if not active and (h.mode!="" or h.land.zone not in ["home","north"]):return
	active=not active
	filter=-1
	focus=""
	stamp=""
	previous=""
	panel.visible=active
	handles.visible=active
	launcher.visible=not active
	for item:Control in hidden:item.visible=not active
	h._area_buttons()
	h._clear_hover()
	h._tap=""
	h._batch.clear()
	h.land.highlight([])
	h._measured=""
	h.refresh()
	if active:project()
	h._tone()

func stop() -> void:
	if active:toggle()

func _open() -> void:
	var wanted:=focus
	if wanted=="" and not seen.is_empty():wanted=seen.front().id
	h.visit_ui("field",{"id":wanted} if wanted in t.farm.plots else {})

func _choose(which:int) -> void:
	if filter!=which:focus=""
	filter=which
	_sort()
	if filter==-1:
		focus=""
		h.land.overview()
	elif not seen.is_empty():
		var at:=-1
		for i in seen.size():
			if seen[i].id==focus:at=i;break
		focus=seen[posmod(at+1,seen.size())].id
		h.land.focus_id(focus,12.1)
	previous=""
	h._tone()

func _state(id:String,p:Dictionary) -> int:
	if t.staff.field_locked(id):return 4
	if Book.dry(p):return 0
	if p.ready:return 1
	return 2 if p.crop=="" else 3

func _read() -> void:
	var w=h.land
	if zone!=w.zone:
		zone=w.zone
		filter=-1
		focus=""
	sites.clear()
	counts.fill(0)
	for id:String in t.farm.plots:
		var p:Dictionary=t.farm.plots[id]
		if p.locked or id not in t.layout.pieces or w.content_zone(id)!=zone:continue
		var state:=_state(id,p)
		var plant:String=C.name_of(p.crop) if p.crop!="" else "空畦"
		var description:String=WORDS[state]
		if state==2 and (p.wet or p.prewater):description="湿空畦"
		if state==3:
			description="已预浇" if p.prewater else ("试种" if p.trial>0 else "%d/%d 天"%[p.age,p.days])
		var icon:String="sample_"+str(p.crop) if state in [1,3] and p.crop!="" else ICONS[state]
		var title:="%02d  %s"%[int(p.index)+1,description]
		if zone=="north" and p.group.begins_with("n"):title=F.region_name(p.group).get_slice(" ",1)+" · "+title
		elif p.group in F.Board.BANKS:title=F.region_name(p.group).right(2)+" · "+title
		var point:Vector3=w.pos(id)
		var tip:String=t.farm.field_name(id)+"　·　"+plant+"　·　"+description
		sites.append({"id":id,"group":p.group,"state":state,"title":title,"idx":p.index,"tip":tip,"icon":icon,"at":point})
		counts[state]+=1
	sites.sort_custom(func(a,b):
		if a.state!=b.state:return a.state<b.state
		if a.group!=b.group:return str(a.group).naturalnocasecmp_to(b.group)<0
		return a.idx<b.idx)
	if filter>=0 and counts[filter]==0:filter=-1;focus=""
	_sort()

func _sort() -> void:
	seen.clear()
	groups.clear()
	var by_group:={}
	var found:=false
	for site:Dictionary in sites:
		if filter!=-1 and site.state!=filter:continue
		seen.append(site)
		if focus==site.id:found=true
		if site.group not in by_group:
			by_group[site.group]={"pins":[],"point":Vector3.ZERO,"counts":[0,0,0,0,0]}
		var value:Dictionary=by_group[site.group]
		value.point+=site.at
		value.pins.append(site)
		value.counts[site.state]+=1
	if not found:focus=""
	for name:String in by_group:
		var cluster:Dictionary=by_group[name]
		var best:Dictionary=cluster.pins.front()
		var total:Array=cluster.counts
		var priority:int=best.state
		var note:="%s %d"%[WORDS[priority],total[priority]]
		if priority==0 and total[1]>0:note+="  可收 %d"%total[1]
		var title:=F.region_name(name)+" · "+note
		groups.append({"id":best.id,"state":priority,"icon":ICONS[priority],"tip":title,"title":title,"at":cluster.point/cluster.pins.size()})
	for i in buttons.size():
		var b:Button=buttons[i]
		var chosen:=filter==i-1
		if i>0:
			b.text=WORDS[i-1]+"  "+str(counts[i-1])
			b.disabled=counts[i-1]<=0
		U.paint(b,U.IRIS if chosen else (U.PAPER if i==0 else TINT[i-1]),15)
	previous=""

func _badge(n:int) -> Dictionary:
	if n<badges.size():return badges[n]
	var b:=U.hit(handles,"",_activate.bind(n),0,37,21,.048)
	b.focus_mode=Control.FOCUS_NONE
	var paper:=U.shape(b,U.PAPER,19,U.CLOUD,3)
	var icon:TextureRect=h.miniatures.card("ui_can",41,true)
	b.add_child(icon)
	U.place(icon,.0,.5,-8,-20,41,41)
	var words:=U.centered(b,"",14,U.INK)
	words.offset_left=27
	words.offset_right=-3
	var badge:={"b":b,"paper":paper,"icon":icon,"label":words,"id":"","signature":""}
	badges.append(badge)
	return badge

func _activate(n:int) -> void:
	if not active or n>=badges.size():return
	var id:String=badges[n].id
	if id not in t.farm.plots:return
	focus=id
	if h.land.camera.size>WIDE:
		h.land.focus_id(id,14.)
		h._tone()
	else:h.visit_ui("field",{"id":id})

func _place(n:int,data:Dictionary,rect:Rect2) -> void:
	var badge:=_badge(n)
	var b:Button=badge.b
	badge.id=data.id
	b.position=rect.position
	b.size=rect.size
	b.show()
	var pinned:bool=data.id==focus
	var key:String=data.tip+str(pinned)+data.icon
	if badge.signature==key:return
	badge.signature=key
	b.text=data.title
	b.tooltip_text=data.tip
	var color:Color=INK[data.state]
	var face:=U.frame(color if pinned else TINT[data.state],0,0,18,U.PAPER,5)
	face.set_border_width_all(2)
	badge.paper.add_theme_stylebox_override("panel",face)
	badge.label.text=data.title
	badge.label.add_theme_color_override("font_color",U.CLOUD if pinned else color)
	if badge.icon.get_meta("miniature")!=data.icon:h.miniatures.set_icon(badge.icon,data.icon,true)

func project() -> void:
	if not active or not h.normal.visible or h.mode!="" or not h.land.zone in ["home","north"]:return
	var camera:Camera3D=h.land.camera
	var key:="%s/%d/%d/%d/%d/%d"%[h.land.zone,t.day,t.rev,t.farm.rev,int(t.minute>=1080),t.layout.pieces.size()]
	if key!=stamp:
		stamp=key
		_read()
	var change:=str(camera.global_transform)+str(camera.size)+str(h.root.size)+focus+str(h.alert_button.visible)
	if h.notices.visible:change+=str(h.notices.get_global_rect())
	if change==previous:return
	previous=change
	var far:=camera.size>WIDE
	var records:=groups if far else seen
	var window:=Rect2(15,102,h.root.size.x-30,h.root.size.y-264)
	var rectangles:Array[Rect2]=[]
	if h.alert_button.visible:rectangles.append(h.alert_button.get_global_rect().grow(8))
	if h.notices.visible:rectangles.append(h.notices.get_global_rect().grow(8))
	var i:=0
	visible_ids.clear()
	for data:Dictionary in records:
		if i>=MAX_PINS:break
		var at:Vector3=data.at+Vector3.UP*.56
		if camera.is_position_behind(at):continue
		var point:=camera.unproject_position(at)
		var width:=207 if far else (139 if zone=="north" or data.group in F.Board.BANKS else 103 if data.title.length()>6 else 93)
		var rect:=Rect2((point-Vector2(width*.5,38.)).round(),Vector2(width,35))
		if not window.encloses(rect):continue
		var blocked:=false
		for other in rectangles:
			if rect.intersects(other):blocked=true;break
		if blocked:continue
		rectangles.append(rect.grow(5))
		_place(i,data,rect)
		visible_ids.append(data.id)
		i+=1
	for n in range(i,badges.size()):badges[n].b.hide()
	rendered=i
	var region:="河湾" if zone=="home" else "北原"
	var copy:="点标记查看详情，巡田时点地块不会作业"
	if far:copy="点田区放大，或用下方按钮逐畦定位"
	elif filter>=0:copy="再点「"+WORDS[filter]+"」定位下一畦"
	if seen.is_empty():copy="这里还没有田地，去田况本看看其他田区"
	elif rendered==0:copy="地块在画面外，点下方按钮定位"
	box.text="%s　·　%d 畦　　%s"%[region,seen.size(),copy]
