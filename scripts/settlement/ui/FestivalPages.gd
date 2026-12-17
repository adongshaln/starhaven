extends RefCounted
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Desk=preload("res://scripts/settlement/ui/Desk.gd")
const F=preload("res://scripts/settlement/Festivals.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const Venue=preload("res://scripts/settlement/view/Fairground.gd")
const SECTIONS:=["本季筹备","四季收藏","历届会场"]
const KEYS:=["festivals","stall","arrival"]
var h:Desk
var t:Town
var f:F
var season:int
var deadline:=0
var venue:Venue
var controls:Control
var legend:PanelContainer
var legend_title:Label
var intro:Label
var gifts:Label
var row:HBoxContainer
var crowd:Button
var names:Array=[]
var msg:Label
var next:Button
var _selected:=-1

func render(desk,page:String,args:Dictionary) -> void:
	h=desk
	t=h.t
	f=t.fairs
	season=C.season(t.day)
	deadline=t.day+13-(t.day-1)%14
	if page=="stall":_details(args);return
	if page=="arrival":_review(args);return
	var tab:=int(args.get("tab",0))
	h.panel_page("四季庆典","第%d年　·　%s季"%[1+floori((t.day-1)/56.),C.SEASONS[season]],817,657)
	for i in SECTIONS.size():h.tab(SECTIONS[i],h.visit_ui.bind("festivals",{"tab":i},false),tab==i)
	match tab:
		0:_prepare()
		1:_collection()
		2:_archive()

func _prepare() -> void:
	var event:Dictionary=t.tasks.festival
	var remaining:=deadline-t.day
	var label:="今天 22:00 截止" if remaining==0 else "距离布展还有 %d 天"%remaining
	var final_day:=remaining==0
	var closed:=final_day and t.minute>=1320
	if not event.is_empty():label="正在举行"
	elif closed:label="已经落幕"
	var boxes:Dictionary=f.deposits if event.is_empty() else event.get("exhibits",{})
	var prize:String=F.REWARDS[season]
	var cost:="完成第一处展位，开幕时解锁"+C.name_of(prize)+"图纸。三个展位齐备会获得本季印章。"
	var status:String=["已有 %d 处轮作记录"%f.rotations.size(),"本季到港物资共 %d 件"%f.cargo,
		"已备好 %d 道菜"%boxes.size(),"已选好 %d 件展品"%boxes.size()][season]
	h.inline_item(h.body,C.FESTS[season]+"　/　"+label,status+"。"+cost,prize,U.MINT,81)
	if closed:
		h.paragraph("本季筹备已结束。可以看看历届手记，错过的外观来年还能再拿。")
		h.footer("查看回顾",h.visit_ui.bind("festivals",{"tab":2},false))
		return
	for i in 3:
		var display:Array=F.STALLS[season][i]
		var stand:Dictionary=boxes.get(str(i),{})
		var short:String=display[1]
		if stand.is_empty():
			if not display[2].is_empty():short+="\n"+C.pretty(display[2])
		else:short=stand.story
		var icon:String=display[3]
		var info:=h.inline_item(h.body,"%02d    %s"%[i+1,display[0]],short,icon,U.SOFT if stand.is_empty() else U.MINT,57)
		if event.is_empty():
			U.button(info,"准备" if stand.is_empty() else "已备好",h.visit_ui.bind("stall",{"index":i}),U.IRIS if stand.is_empty() else U.PAPER,89)
		elif not stand.is_empty():U.tag(info,C.name_of(stand.who),U.SUN)
	if event.is_empty():
		h.paragraph("开幕之前可以撤回。会场不动用已预留的作物。开幕时每处展位幸福 +1，最多 +3。")
		h.footer("历届手记",h.visit_ui.bind("festivals",{"tab":2},false),U.SOFT)
		var caption:="前往会场" if final_day else "预览会场"
		h.footer(caption,h.visit_ui.bind("arrival",{"theme":0}))
	else:
		h.paragraph(event.get("unlock","") if event.get("unlock","")!="" else "准备好的展品都在会场里。")
		h.footer("去会场看看",show.bind(event))

func _details(args:Dictionary) -> void:
	var slot:=int(args.index)
	var display:Array=F.STALLS[season][slot]
	var saved:Dictionary=f.deposits.get(str(slot),{})
	h.panel_page(str(display[0]),C.FESTS[season]+"　/　%s季 14 日"%C.SEASONS[season],709,580)
	h.inline_item(h.body,"展位 %02d"%(slot+1),display[1],display[3],U.MINT,83)
	if not saved.is_empty():
		h.section("已准备好")
		h.paragraph(C.name_of(saved.who)+"　·　"+saved.story)
		if not saved.cost.is_empty():h.paragraph("寄存物资　"+C.pretty(saved.cost))
		h.footer("取回展品",_retrieve.bind(slot),U.SOFT)
		h.footer("回筹备处",h.back)
		return
	var group:String=args.get("pick",f.rotations.keys().front() if not f.rotations.is_empty() else "")
	if season==0 and slot==0 and not f.rotations.is_empty():
		h.section("选择一处轮作记录")
		var choices:=GridContainer.new()
		choices.columns=3
		h.body.add_child(choices)
		for key:String in f.rotations:
			var land:Dictionary=f.rotations[key]
			U.grow(U.button(choices,land.name,_option.bind(args,"pick",key),U.IRIS if key==group else U.SOFT,150,37,14))
	if not display[2].is_empty():
		h.section("从可用库存取出")
		var list:=U.row(h.body,6)
		for key:String in display[2]:
			var n:=int(display[2][key])
			var ready:=t.available(key)
			U.grow(U.tag(list,"%s    %d / %d"%[C.name_of(key),ready,n],U.MINT if ready>=n else U.BLUSH))
	var choices:=f.hosts(t,season,slot)
	var person:String=args.get("who",choices.front() if not choices.is_empty() else "")
	if not choices.is_empty():
		h.section("展品署名")
		var grid:=GridContainer.new()
		grid.columns=4
		grid.add_theme_constant_override("h_separation",6)
		grid.add_theme_constant_override("v_separation",6)
		h.body.add_child(grid)
		for id:String in choices:
			U.grow(U.button(grid,C.name_of(id),_option.bind(args,"who",id),U.IRIS if person==id else U.SOFT,125,37))
		h.paragraph("署名不会占用她的班次。休养或出航时，同伴可以代为展出。")
	var plan:=f.offer(t,slot,person,group)
	h.paragraph(plan.message,U.IRIS if plan.ok else U.DANGER)
	h.footer("回筹备处",h.back,U.SOFT)
	h.footer("寄存展品",_submit.bind(slot,person,group)).disabled=not plan.ok

func _option(args:Dictionary,key:String,value:String) -> void:
	var next_data:=args.duplicate()
	next_data[key]=value
	h.visit_ui("stall",next_data,false)

func _submit(slot:int,person:String,group:String) -> void:
	if h.handle(f.offer(t,slot,person,group,true)):h.back()

func _retrieve(slot:int) -> void:
	if h.handle(f.withdraw(t,slot)):h.back()

func _review(args:Dictionary) -> void:
	if not t.tasks.festival.is_empty():h.back();return
	var theme:=int(args.get("theme",0))
	var data:=f.preview(t,theme)
	var opening:=t.day==deadline and t.minute<1320
	h.panel_page(C.FESTS[season],C.date(deadline)+"　22:00 之前",723,575)
	for i in 2:h.tab(F.THEMES[season][i],h.visit_ui.bind("arrival",{"theme":i},false),theme==i)
	var award:="完成第一处展位后解锁图纸" if data.prize=="" else "解锁"+C.name_of(data.prize)
	if data.prize in f.honors:award="本季图纸已收藏"
	if data.stamp:award+="　·　获得本季印章"
	h.inline_item(h.body,"已备 %d / 3　·　幸福 +%d"%[data.exhibits.size(),data.happiness],award,F.REWARDS[season],U.MINT,79)
	var names_list:=PackedStringArray()
	for id in data.guests:names_list.append(C.name_of(id))
	h.section("可到场的同学")
	h.paragraph("、".join(names_list) if not names_list.is_empty() else "同学们正忙，老师也可以自己逛逛。")
	h.paragraph("确认开幕后展品将用于庆典，本季不能再撤回或补交。" if opening else "正式活动在季末当天，今天可以看看布展效果。")
	if theme==1 and t.joy<90:h.paragraph("特别主题需要幸福达到 90。",U.DANGER)
	h.footer("回筹备处",h.back,U.SOFT)
	h.footer("看预览",show.bind(data,true),U.MINT)
	if opening:
		h.footer("确认开幕",_open.bind(theme)).disabled=(theme==1 and t.joy<90) or t.eligible_teacher()!=""

func _open(theme:int) -> void:
	var outcome:=t.tasks.celebrate(t,theme)
	if h.handle(outcome):
		h._save_now()
		show(t.tasks.festival)

func _collection() -> void:
	h.paragraph("每季第一项展品带来一张专属图纸。三个展位都备齐可盖本季印章。历年的印章可以合并。")
	for i in 4:
		var reward:String=F.REWARDS[i]
		var seal:String=str(i)
		var when:String="在"+C.FESTS[i]+"展出「"+F.STALLS[i][0][0]+"」"
		if f.honors.has(reward):when="获得于 "+C.date(f.honors[reward])
		var card:=h.inline_item(h.body,C.name_of(reward),when,reward,U.MINT if f.honors.has(reward) else U.SOFT,61)
		U.tag(card,C.SEASONS[i]+"印　"+("已盖" if seal in f.seals else "待收集"),U.SUN if seal in f.seals else U.PAPER)
	h.inline_item(h.body,"四时花钟　·　%d / 4"%f.seals.size(),"收齐四季印章，解锁会随时间转动的庭园钟。","four_winds",U.MINT,77)
	h.footer("使用图纸",h.visit_ui.bind("decor"))

func _archive() -> void:
	if t.tasks.fairs.is_empty():h.paragraph("第一场活动结束后，这里会留下当时的展品和到场名单。")
	for page:Dictionary in t.tasks.fairs:
		var text:="上次没有布展。筹备物资已返还。" if page.get("missed",false) else "%d 份展品　·　%d 位同学"%[page.get("exhibits",{}).size(),page.guests.size()]
		var row:=h.inline_item(h.body,C.date(page.day)+"　·　"+page.title,text,F.REWARDS[C.season(page.day)],U.SOFT,63)
		if not page.get("missed",false):U.button(row,"重访会场",show.bind(page,false,true),U.IRIS,98)
	h.footer("本季筹备",h.visit_ui.bind("festivals",{"tab":0},false))

func show(entry:Dictionary,preview:=false,past:=false) -> void:
	if not h.land.zone in ["north","home"]:h.toast("回到主岛后再去会场吧。");return
	h.close()
	h.normal.hide()
	h.notices.hide()
	h.overlay.hide()
	h.mode="fairground"
	h._controller=self
	venue=Venue.new()
	venue.open(h.land,entry)
	controls=U.full(h.context)
	var top:=U.box(controls,U.DARK,16,10,16,Color(1.,.95,.912,.26),5)
	U.place(top,.5,0.,-338,18,676,60)
	var head:=U.row(top,9)
	U.label(head,entry.title+("　·　预览" if preview else ("　·　重访" if past else "")),19,U.PAPER,true,true)
	U.label(head,C.date(entry.day)+"    "+F.THEMES[venue.season][venue.theme],14,U.MINT)
	U.button(head,"全景",_select.bind(-1),U.TIDE,79)
	U.button(head,"离开",cancel,U.MINT,76)
	legend=U.box(controls,U.PAPER,15,14,15,U.LINE,5)
	U.place(legend,0.,.5,22,-129,274,258)
	var layout:=U.col(legend,8)
	legend_title=U.label(layout,"",18,U.IRIS,true)
	intro=U.wrap(layout,"",15,U.INK)
	U.line(layout)
	gifts=U.wrap(layout,"",14,U.MUTED)
	U.spacer(layout)
	U.button(layout,"下一处",_next,U.IRIS,0,39)
	var bar:=U.box(controls,U.PAPER,10,9,14,U.LINE,5)
	U.place(bar,.5,1.,-321,-85,642,62)
	row=U.row(bar,9)
	names.clear()
	for i in 3:
		var label:="%d　%s"%[i+1,F.STALLS[venue.season][i][0]]
		names.append(U.grow(U.button(row,label,_select.bind(i),U.SOFT,183,43,15)))
	var plate:=U.box(controls,Color(U.DARK,.94),12,8,16)
	U.place(plate,.5,1.,-255,-136,510,39)
	plate.mouse_filter=Control.MOUSE_FILTER_IGNORE
	msg=U.label(plate,"",14,U.CLOUD)
	msg.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_select(-1)
	h._tone("celebration_chime")

func _select(i:int) -> void:
	_selected=i
	venue.display(i)
	legend.visible=i>=0
	for n in names.size():U.paint(names[n],U.IRIS if n==i else U.SOFT)
	var program:Dictionary=venue.record
	var exhibits:Dictionary=program.get("exhibits",{})
	if i<0:
		var gift:String=program.get("unlock","")
		msg.text=gift if gift!="" else "共 %d 份展品　·　点展台走近看看，或按 1 至 3"%exhibits.size()
		return
	var info:Array=F.STALLS[venue.season][i]
	legend_title.text=info[0]
	msg.text="方向键切换展位　·　右键回到全景"
	if str(i) in exhibits:
		var item:Dictionary=exhibits[str(i)]
		intro.text=item.story
		gifts.text="署名　"+C.name_of(item.who)+"　·　"+C.date(item.day)
		if not item.cost.is_empty():gifts.text+="\n"+C.pretty(item.cost)
	else:
		intro.text="这一处没有布展。"
		gifts.text=info[1]

func _next() -> void:_select((_selected+1)%3)

func cancel() -> void:
	venue.close()
	h.context.remove_child(controls)
	controls.queue_free()
	controls=null
	venue=null
	names.clear()
	h._controller=null
	h.close()
	h._area_buttons()

func event(e:InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		if e.button_index==1:_select(venue.pick(e.position))
		elif e.button_index==2:_select(-1)
		elif e.button_index in [4,5]:h.land._zoom=clampf(h.land._zoom+(-.64 if e.button_index==4 else .64),4.69,13.8)
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE:cancel()
			KEY_RIGHT:_next()
			KEY_LEFT:_select(posmod(_selected-1,3))
			KEY_1,KEY_2,KEY_3:_select(e.keycode-KEY_1)
			KEY_R:_select(-1)
			_:return
	else:return
	h.get_viewport().set_input_as_handled()
