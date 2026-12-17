extends RefCounted

## A stack of envelopes on the left, the opened letter on the right.
## Browsing the stack is local. Only the explicit action accepts a request.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Jobs=preload("res://scripts/settlement/Commissions.gd")
const Inventory=preload("res://scripts/settlement/ui/Storeroom.gd")
const Pin=preload("res://scripts/settlement/ui/RequestPin.gd")
const Stage=preload("res://scripts/settlement/ui/Exhibit.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const PICTURES:={"P01":"sign","P02":"oven","P03":"ui_boat","P04":"outpost","R01":"ui_supper"}
const STEPS:=["sample_wheat","kitchen","well","tractor","ui_boat","mill","hall","outpost","cottage"]
const EXTRA:=["ui_can","ui_copper","ui_bronze","spray4","tractor","ui_letter","ui_lessons"]
var h
var t:Town
var jobs:Jobs
var accept:Callable
var primary:Callable
var tab:=1
var index:=-1
var list:ScrollContainer
var letter:PanelContainer
var entries:Array=[]
var cells:Array=[]
var stamps:Array=[]
var showcase:Stage

static func art(request:Dictionary) -> String:
	return request.get("plan",PICTURES.get(request.get("code",""),"ui_letter"))

static func product(key:String) -> String:
	if key in C.CROPS or key in C.FRUIT:return "sample_"+key
	if key in C.ITEMS:return Inventory.art(key)
	return "ui_coin" if key=="cost" else "ui_basket"

func open(host,args:Dictionary,enroll:Callable,follow:Callable) -> void:
	h=host
	t=h.t
	jobs=t.tasks
	accept=enroll
	primary=follow
	tab=clampi(args.get("tab",1),0,4)
	h.page_keys=key
	entries.clear()
	cells.clear()
	stamps.clear()
	index=-1
	h.panel_page("镇务委托","已完成　心愿 %d  ·  公共工程 %d"%[jobs.wishes,jobs.public_count],970,658)
	var tabs:=["阶段目标","个人心愿","公共工程","进行中　%d"%(jobs.accepted.size()+t.lessons.projects.size()),"回信　%d"%jobs.archive.size()]
	for i in tabs.size():h.tab(tabs[i],_page.bind(i),tab==i)
	if tab==0:_milestones(args)
	else:_envelopes(args)
	h.footer("学园实习簿",h.visit_ui.bind("practicum"),U.SUN)
	h.footer("小镇日历",h.visit_ui.bind("calendar"),U.SOFT)
	h.footer("查看库存",h.visit_ui.bind("altar"))

func _page(id:int) -> void:
	h.visit_ui("tasks",{"tab":posmod(id,5)},false)

func _milestones(args:Dictionary) -> void:
	var summary:=U.row(U.box(h.body,U.MINT,13,7,22),12)
	summary.add_child(h.miniatures.card("ui_pin",60,true))
	var current:=t.tasks.goal(t)
	var goal:=U.col(summary,4,true)
	goal.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	U.label(goal,current[0],17,U.TIDE,true)
	U.wrap(goal,current[1],14,U.INK)
	U.button(summary,"去看看",primary,U.TIDE,106)
	var sub:=U.row(h.body,10)
	var extra:bool=args.get("optional",false)
	U.button(sub,"小镇成长",_section.bind(false),U.SOFT if extra else U.IRIS,122,36,14)
	U.button(sub,"生活与技术",_section.bind(true),U.IRIS if extra else U.SOFT,122,36,14)
	var all:=Jobs.OPTIONAL.keys() if extra else Jobs.MILESTONES
	var finished:=0
	for i in all.size():
		if (extra and all[i] in t.flags) or (not extra and str(i) in jobs.milestones):finished+=1
	U.spacer(sub)
	U.track(sub,finished,all.size(),U.TIDE,168,9)
	U.label(sub,"完成 %d / %d"%[finished,all.size()],15,U.TIDE,true)
	var grid:=GridContainer.new()
	grid.columns=2
	grid.add_theme_constant_override("v_separation",8)
	grid.add_theme_constant_override("h_separation",10)
	h.body.add_child(grid)
	var shortcuts:=["field","mines","mines","irrigation","office","map","lessons"]
	for i in all.size():
		var key_:String=all[i] if extra else str(i)
		var data:Array=Jobs.OPTIONAL[key_] if extra else all[i]
		var active:=key_ in t.flags if extra else key_ in jobs.milestones
		var icon:String=EXTRA[i] if extra else STEPS[i]
		var card:=U.box(grid,U.MINT if active else U.SOFT,9,6,17)
		U.grow(card)
		var row:=U.row(card,9)
		row.add_child(h.miniatures.card(icon,59,true))
		var col:=U.col(row,2,true)
		col.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		var title:=U.row(col,8)
		U.label(title,("%02d   "%(i+1) if not extra else "")+data[0],16,U.TIDE if active else U.INK,true,true)
		if active:U.label(title,"达成" if extra else C.date(jobs.milestones[key_]),13,U.TIDE,true)
		else:
			var route:String=shortcuts[i] if extra else data[2]
			var target:Callable=h.visit_ui.bind(route,{"tab":2} if route=="tasks" else {})
			U.button(title,"前往",target,U.PAPER,70,30,13)
		U.wrap(col,data[1],14,U.MUTED)

func _section(extra:bool) -> void:
	h.visit_ui("tasks",{"tab":0,"optional":extra},false)

func _envelopes(args:Dictionary) -> void:
	var hint:=U.row(h.body,8)
	U.keycap(hint,"Q")
	U.keycap(hint,"E")
	var caption:=""
	match tab:
		1:caption="今天接下 %d / 2 份心愿　·　可同时追踪 %d 份"%[jobs.news.signed,2+int(t.amenity("guest_board"))]
		2:
			caption="公共栏位 %d　·　建设达到 50 开放第二项"%(1+int(t.score>=50))
			U.button(hint,"周工程册",h.visit_ui.bind("programs"),U.CUSTARD,109,36,14)
		3:
			caption="到期当天 22 点结算，过期退还托管物资。罢工期间延期。"
			if t.lessons.projects:U.button(hint,"教学委托 %d 门"%t.lessons.projects.size(),h.visit_ui.bind("lessons",{"tab":1}),U.MINT,153,36,14)
		4:caption="签收之后，大家留下的回信会收在这里。"
	U.label(hint,caption,14,U.MUTED,false,true)
	if tab==4:entries=jobs.archive.duplicate()
	else:
		var choices:=jobs.accepted.values()
		if tab!=3:choices.append_array(jobs.choices(t))
		for data:Dictionary in choices:
			if tab==1 and not data.wish and data.code!="R01":continue
			if tab==2 and (data.wish or data.code=="R01"):continue
			entries.append(data)
	if entries.is_empty():
		_blank()
		return
	U.label(hint,"↑ ↓  选信",14,U.IRIS,true)
	var columns:=U.row(h.body,16)
	list=U.scroll(columns,410)
	list.custom_minimum_size.x=316
	list.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	var pile:=U.col(list,8,true)
	var open_at:=0
	for i in entries.size():
		var item:Dictionary=entries[i]
		if item.get("code",str(i))==args.get("code",""):open_at=i
		_stamp(pile,item,i)
	letter=U.box(columns,U.LILAC,16,12,24)
	U.grow(letter)
	_read(open_at)
	if open_at>0:list.call_deferred("ensure_control_visible",cells[open_at])

func _blank() -> void:
	var cover:=U.row(U.box(h.body,U.SOFT,24,13,28),29)
	cover.custom_minimum_size.y=336
	var asset:="ui_letter"
	var title:="公告栏"
	var text:=""
	var action:=""
	var route:=""
	var options:={}
	match tab:
		1:
			if not t.achieved("kitchen"):
				title="第一份心愿从食堂开始"
				text="把第一份收成放到祭坛，再到篝火旁搭一张长桌。建好食堂，爱丽丝会来留信。"
				asset="kitchen"
				action="看看露天食堂"
				route="kitchen"
			else:
				title="今天的心愿都读完了"
				text="去同学录看看大家的近况，日历上也会记下新安排。"
				action="打开同学录"
				route="pupils"
		2:
			title="工程册等着新图纸"
			text="在北原开出第一块田，就能帮大家修通东岸便道。" if t.layout.clearings.is_empty() else "修通东岸便道或建成会堂后，每季第 1、8 日发布新图纸。"
			asset="ui_hammer"
			action="看看周工程册"
			route="programs"
		3:
			title="没有待交付的委托"
			text="有想帮忙的事，就去个人心愿或公共工程选一封来信。"
			action="打开个人心愿"
			route="tasks"
			options={"tab":1}
		_:
			title="第一封回信"
			text="一起完成心愿或工程，就会收到大家的回信。"
			asset="ui_journal"
			action="去看看心愿"
			route="tasks"
			options={"tab":1}
	var exhibit:=Stage.new()
	exhibit.mount(cover,310,228)
	exhibit.present(asset)
	var col:=U.col(cover,15,true)
	col.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	U.label(col,title,21,U.INK,true)
	U.wrap(col,text,16)
	var button:=U.button(col,action,h.visit_ui.bind(route,options),U.IRIS,160,41,15)
	button.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN

func _stamp(parent:Node,data:Dictionary,i:int) -> void:
	var btn:=U.hit(parent,data.title,_read.bind(i),0,85,20,.015)
	U.grow(btn)
	cells.append(btn)
	var note:=U.shape(btn,U.SOFT,19)
	stamps.append(note)
	var who:String=data.get("who","")
	var approved:bool=data.get("code","") in jobs.accepted
	var stamp:TextureRect
	if C.is_student(who):stamp=h.portraits.portrait(btn,who,68)
	else:
		stamp=h.miniatures.card(art(data),63,true)
		btn.add_child(stamp)
	U.place(stamp,.0,.5,8,-34,68,68)
	var title:=U.label(btn,data.title,16,U.INK,true)
	title.clip_text=true
	title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	U.place(title,0.,0.,83,12,203,28)
	btn.tooltip_text=data.title
	var source:=C.name_of(who) if who!="" else "镇务组"
	var line:=""
	var ink:=U.MUTED
	if tab==4:line=C.date(data.day)+" · "+source
	elif approved:
		line=("置顶" if h.pinned.code==data.code else "已接")+" · "+str(Pin.meter(data,t)[2])
		ink=U.DANGER if data.until>0 and data.until<=t.day else U.TIDE
	else:line=source+(" · 长期" if data.days==0 else " · %d 天"%data.days)
	var sub:=U.label(btn,line,14,ink)
	sub.clip_text=true
	sub.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	U.place(sub,0.,0.,83,44,204,26)

func _read(i:int) -> void:
	if index==i:return
	if index>=0:stamps[index].add_theme_stylebox_override("panel",U.frame(U.SOFT,0,0,19))
	index=i
	var face:=U.frame(U.CUSTARD,0,0,19,U.CINNAMON,2)
	face.set_border_width_all(2)
	stamps[index].add_theme_stylebox_override("panel",face)
	var data:Dictionary=entries[index]
	h.here.args.code=data.get("code",str(i))
	U.remove_all(letter)
	var sheet:=U.col(letter,8)
	var row:=U.row(sheet,15)
	var who:String=data.get("who","")
	showcase=Stage.new()
	showcase.mount(row,149,151)
	if C.is_student(who):showcase.portrait(h.land,who,"happy" if tab==4 else "normal")
	else:showcase.present(art(data))
	var about:=U.col(row,6,true)
	about.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var top:=U.row(about,6)
	U.tag(top,C.name_of(who) if who!="" else "小镇公共工程",U.PAPER,U.IRIS,14)
	var accepted:bool=data.get("code","") in jobs.accepted
	var time:=""
	if tab==4:time=C.date(data.day)
	elif accepted:time=Pin.when(data,t)
	else:time="接下后 %d 天"%data.days if data.days else "长期"
	U.label(top,time,14,U.CINNAMON,true)
	var heading:=U.label(about,data.title,20,U.INK,true)
	heading.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	if tab!=4:U.wrap(about,data.text,15,U.INK)
	U.line(sheet,Color(U.IRIS,.21))
	if tab==4:
		var note:=U.col(U.box(sheet,U.PAPER,19,13,19),9)
		U.wrap(note,data.message,17,U.INK)
		var signature:=U.row(note,9)
		U.spacer(signature)
		U.label(signature,C.name_of(who) if who!="" else "镇务组",15,U.MUTED,true)
		signature.add_child(h.miniatures.card("pass_stamp",61,true))
		U.grow(U.spacer(sheet,1,1),true)
		var counter:=U.row(sheet,7)
		U.button(counter,"上一封",_turn.bind(-1),U.PAPER,107,37).disabled=index==0
		var count:=U.label(counter,"%d / %d"%[index+1,entries.size()],15,U.IRIS,true,true)
		count.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		U.button(counter,"下一封",_turn.bind(1),U.PAPER,107,37).disabled=index==entries.size()-1
		return
	if not data.cost.is_empty():supplies(sheet,data)
	if data.has("plan"):U.wrap(sheet,"奖励图纸　"+C.name_of(data.plan)+"　·　"+data.goal,14,U.IRIS)
	elif data.has("source"):U.wrap(sheet,"发布时　"+data.source,14,U.MUTED)
	if data.get("need",0)>0 or data.code=="W02":
		var row2:=U.row(sheet)
		var status:=Pin.meter(data,t)
		U.label(row2,data.get("goal","照料四畦"),15,U.INK,true,true)
		U.track(row2,status[0],status[1],U.IRIS,106)
		U.label(row2,"%d / %d"%[data.earned,data.get("need",4)],14,U.IRIS,true)
	U.grow(U.spacer(sheet,1,1),true)
	if data.wish:U.wrap(sheet,"签收后信任最多 +4，每天前两份心愿各加 2 幸福。",14,U.MUTED)
	elif data.code!="R01":U.wrap(sheet,"可以分批装箱。退回或过期时，托管物资会退还。",14,U.MUTED)
	var actions:=U.row(sheet,8)
	if accepted:
		U.grow(U.button(actions,"取消置顶" if h.pinned.code==data.code else "置顶到主画面",_pin.bind(data.code),U.PAPER,0,44))
		U.grow(U.button(actions,"查看进度",h.visit_ui.bind("request",{"code":data.code}),U.IRIS,0,44))
	else:
		var reason:=_capacity(data)
		if reason!="":U.wrap(actions,reason,14,U.DANGER)
		var btn:=U.button(actions,"接下委托" if data.code!="R01" else "领取邻里送汤",accept.bind(data.code),U.IRIS,176,45,16)
		btn.disabled=reason!=""
		btn.tooltip_text=reason
		U.grow(btn)

func _capacity(data:Dictionary) -> String:
	if data.code=="R01":return ""
	var count:=0
	for item:Dictionary in jobs.accepted.values():count+=int(item.wish==data.wish)
	if data.wish:
		if jobs.news.signed>=2:return "今天已经接过两份心愿。"
		if count>=2+int(t.amenity("guest_board")):return "心愿栏已满，先去签收。"
	elif count>=1+int(t.score>=50):return "公共栏已满，先完成手上的工程。"
	return ""

func supplies(parent:Node,data:Dictionary) -> void:
	var row:=U.row(parent,7)
	var price:Dictionary=data.cost
	for key_:String in price:
		var total:=int(price[key_])
		var packed:=int(data.paid.get(key_,0))
		var count:=mini(total-packed,t.available(key_,not data.has("activity")))
		var complete:=count+packed>=total
		var box:=U.box(row,U.MINT if complete else U.PAPER,7,5,17)
		U.grow(box)
		var card:=U.row(box,6)
		card.add_child(h.miniatures.card(product(key_),47,true))
		var words:=U.col(card,1,true)
		var label:String=C.ITEMS.get(key_,C.name_of(key_))
		U.label(words,label,14,U.INK,true)
		U.label(words,"%d / %d"%[packed+count,total],14,U.TIDE if complete else U.DANGER,true)
		box.tooltip_text="已装箱 %d，仓内可用 %d，合计需要 %d。"%[packed,t.available(key_,not data.has("activity")),total]

func _pin(code:String) -> void:
	h.pinned.toggle(t,code)
	h.redraw()

func _turn(step:int) -> void:
	if entries.is_empty():return
	_read(clampi(index+step,0,entries.size()-1))
	list.ensure_control_visible(cells[index])

func key(code:int) -> bool:
	match code:
		KEY_Q:_page(tab-1)
		KEY_E:_page(tab+1)
		KEY_UP,KEY_DOWN:
			if entries.is_empty():return false
			_turn(-1 if code==KEY_UP else 1)
		_:return false
	return true
