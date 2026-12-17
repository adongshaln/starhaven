extends RefCounted
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const S=preload("res://scripts/settlement/School.gd")
const F=preload("res://scripts/settlement/Fields.gd")
const T=preload("res://scripts/settlement/Town.gd")
const Office=preload("res://scripts/settlement/FarmOffice.gd")
const Outlook=preload("res://scripts/settlement/Outlook.gd")
var h
var t:T
var office:Office
var cfg:Dictionary
var tab:int
var focus:String
var groups:Array
var notes:Dictionary={}
var draft:Dictionary={}
const Dots=preload("res://scripts/settlement/ui/PageDots.gd")
const PER_PAGE:=6
var page:=0
var people_page:=0
var order:=[]
var area_filter:=0
var day_index:=0
var sheets:=1
var log_sheet:=0
var detail_page:=0
var reviewed_revision:=-1

func render(host,args:Dictionary) -> void:
	h=host;t=h.t;office=t.office
	if not args.has("edit"):
		args.edit=office.proposal(t,args.get("group",args.get("focus",h.target_group)))
		notes={}
	cfg=args.edit
	tab=args.get("tab",0)
	focus=args.get("focus",cfg.priority)
	groups=t.farm.groups().filter(func(g):return Office.accessible(t,g))
	if not focus in groups:focus=groups.front() if groups else ""
	args.focus=focus
	var lock:=Office.unlock_issue(t)
	if lock=="" and args.has("detail"):
		_detail(args.detail,tab==2)
		return
	var dates:=office.period(t)
	var compact:=lock!=""
	h.panel_page("河湾农务簿",dates,745 if compact else 976,393 if compact else 699)
	if lock!="":
		h.inline_item(h.body,"等同学们接过工具",lock,"duty_book",U.MINT,99)
		h.paragraph("先请同学收割并播种。由不同的两人接力收播同一批 4 畦，或取得首张农机驾驶证。两条路线都可解锁。")
		h.paragraph("解锁后可以按田区选择补浇、收获和轮作。每天两次开工时，农务簿只分配自愿参与的空班。")
		h.footer("阶段目标",h.visit_ui.bind("tasks",{"tab":0}),U.SOFT)
		h.footer("安排工作",h.visit_ui.bind("staff"))
		return
	h.page_keys=key
	area_filter=clampi(int(args.get("scope",0)),0,2)
	sheets=1
	people_page=int(args.get("people",0))
	day_index=int(args.get("day",0))
	log_sheet=int(args.get("log",0))
	for i in 4:h.tab(["田区　%d 处"%cfg.groups.size(),"同学　%d 人"%cfg.crew.size(),"收工推演","交班记录"][i],_edit.bind({"tab":i},false),tab==i)
	match tab:
		0:_land()
		1:_roster()
		2:_preview()
		3:_log()
	if office.status(t)!="off":h.footer("取消下期共管" if office.status(t)=="queued" else "暂停共管",_pause,U.BLUSH,142)
	if tab!=2:
		if tab==0:h.footer("选择同学",_edit.bind({"tab":1},false),U.MINT)
		elif tab==1:h.footer("选择田区",_edit.bind({"tab":0},false),U.MINT)
		h.footer("查看班表",h.visit_ui.bind("staff"),U.SOFT)
		h.footer("预估用工与收成",_edit.bind({"tab":2},false))
	else:
		h.footer("返回调整",_edit.bind({"tab":0},false),U.MINT)
		h.footer("确认共管 %d 天"%cfg.days,_commit,U.IRIS).disabled=not notes.get("ok",false)

func _edit(changes:Dictionary,keep:=true) -> void:
	h.here.args.merge(changes,true)
	h.redraw(keep)

func _set_option(k:String,val) -> void:
	cfg[k]=val
	h.redraw()

func _toggle(k:String) -> void:
	_set_option(k,not cfg[k])

func _pick(group:String) -> void:
	_edit({"focus":group})

func _apply(group:String,mode:String,crop:String) -> void:
	if mode=="":cfg.groups.erase(group)
	else:cfg.groups[group]={"mode":mode,"crop":crop}
	if not cfg.priority in cfg.groups:cfg.priority=""
	h.redraw()

func _each(mode:String) -> void:
	for group:String in order:
		if mode=="":cfg.groups.erase(group)
		else:cfg.groups[group]={"mode":mode,"crop":t.farm.selected}
	if cfg.priority not in cfg.groups:cfg.priority=""
	h.redraw()

func _mode(rule:Dictionary) -> String:
	if rule.is_empty():return "老师自管"
	if rule.mode=="seed":return C.name_of(rule.crop)
	return {"rotate":"轮作","gather":"收浇","tend":"补浇","calendar":"种植历"}[rule.mode]

func _sort(a:String,b:String) -> bool:
	var local:=["garden"]+F.Board.BANKS.keys()+["glass"]
	if a in local:return not b in local or local.find(a)<local.find(b)
	if b in local:return false
	return int(a.substr(1))<int(b.substr(1))

func _pages(n:int) -> int:
	return maxi(1,ceili(float(n)/PER_PAGE))

func _turn(index:int) -> void:
	index=clampi(index,0,sheets-1)
	match tab:
		0:
			if order:_edit({"focus":order[index*PER_PAGE]},false)
		1:_edit({"people":index},false)
		2:_edit({"day":index},false)
		3:_edit({"log":index},false)

func _pager(bar:Control,index:int) -> void:
	if sheets<=1:return
	U.button(bar,"‹  Q",_turn.bind(index-1),U.SOFT,56,35,14).disabled=index==0
	var dots:=Dots.new()
	bar.add_child(dots)
	dots.setup(sheets,index)
	dots.chosen.connect(_turn)
	U.button(bar,"E  ›",_turn.bind(index+1),U.SOFT,56,35,14).disabled=index>=sheets-1

func key(code:int) -> bool:
	var current:int=[page,people_page,day_index,log_sheet][tab]
	match code:
		KEY_LEFT:_edit({"tab":posmod(tab-1,4)},false)
		KEY_RIGHT:_edit({"tab":posmod(tab+1,4)},false)
		KEY_Q,KEY_PAGEUP:
			if current>0:_turn(current-1)
		KEY_E,KEY_PAGEDOWN:
			if current+1<sheets:_turn(current+1)
		_:return false
	return true

func _land() -> void:
	if groups.is_empty():
		h.inline_item(h.body,"还没有可以照料的田","先放回一处田框，或开一块北原田。","ui_cropland",U.SOFT,92)
		U.button(h.body,"建造农田",h.visit_ui.bind("farmland"),U.MINT)
		return
	var sorted:=groups.duplicate()
	sorted.sort_custom(_sort)
	var regions:=[sorted,[],[]]
	for g:String in sorted:regions[2 if g.begins_with("n") else 1].append(g)
	if regions[area_filter].is_empty():area_filter=0
	order=regions[area_filter]
	if focus not in order:
		focus=order[0]
		h.here.args.focus=focus
	page=floori(order.find(focus)/float(PER_PAGE))
	sheets=_pages(order.size())
	var quick:=U.row(h.body,8)
	var next:=S.next_slot(t)
	U.label(quick,S.slot_name(next.x,next.y)+"起　·　只安排空班",15,U.TIDE,true,true)
	var scope:String=["全部","河湾","北原"][area_filter]
	for mode in ["gather","rotate",""]:
		var text:=scope+str({"gather":"收浇","rotate":"轮作","":"取消"}[mode])
		var btn:=U.button(quick,text,_each.bind(mode),U.MINT if mode!="" else U.SOFT,103,35,14)
		btn.tooltip_text="调整"+scope+" %d 处田区，确认共管后生效。"%order.size()
	var strip:=U.row(h.body,14)
	var map_side:=U.col(strip,9,true)
	map_side.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	var choices:=U.row(map_side,6)
	for i in regions.size():
		if regions[i].is_empty():continue
		var text:String=["全部","河湾","北原"][i]+"  "+str(regions[i].size())
		U.button(choices,text,_edit.bind({"scope":i},false),U.TIDE if i==area_filter else U.SOFT,82,35,14)
	U.spacer(choices)
	_pager(choices,page)
	var grid:=GridContainer.new()
	grid.columns=2 if order.size()>1 else 1
	grid.add_theme_constant_override("h_separation",9)
	grid.add_theme_constant_override("v_separation",8)
	map_side.add_child(grid)
	for key_:String in order.slice(page*PER_PAGE,(page+1)*PER_PAGE):_card(grid,key_)
	if order.size()<=4:
		var aid:=U.row(U.box(map_side,U.SOFT,12,9,20),10)
		aid.add_child(h.miniatures.card("duty_book",56,true))
		var copy:=U.col(aid,3,true)
		U.label(copy,"空班留给谁",15,U.INK,true)
		U.wrap(copy,"先照顾缺水的幼苗，同一件事先做首选田。手动班表和明确安排的休息都会保留。",14)
	else:
		U.wrap(map_side,"优先给缺水的幼苗补浇，同类作业先去首选田。",14)
	_rules(strip)
	_constraints()

func _card(grid:GridContainer,group:String) -> void:
	var stat:=Office.fields(t,group)
	var rule:Dictionary=cfg.groups.get(group,{})
	var first:bool=group==cfg.priority
	var title:=F.region_name(group)
	var name:=title
	if group.begins_with("n"):
		var k:=int(group.substr(1))
		name=String.chr(65+k%6)+str(1+floori(k/6.))+"  "+title
	var chip:=_mode(rule)
	var bg:=U.SOFT if rule.is_empty() else U.MINT
	if group==focus:bg=U.CUSTARD
	var item:=U.hit(grid,name+"  "+chip,_pick.bind(group),228,74,17,.024)
	U.grow(item)
	item.tooltip_text=title+"　"+chip+("　·　同类作业首选" if first else "")
	U.shape(item,bg,17,U.SUN if group==focus else U.VOID,2 if group==focus else 0)
	var model:="soil"
	for id in t.farm.members(group):
		if t.layout.pieces.get(id,{}).get("earth",false):model="ui_cropland";break
	if group=="glass":model="glasshouse"
	if stat.ready>0:model="ui_sickle"
	if stat.dry>0:model="ui_can"
	if rule.get("mode","")=="seed":model="sample_"+str(rule.crop)
	var art:TextureRect=h.miniatures.card(model,50,true)
	item.add_child(art)
	U.place(art,.0,.5,4,-25,50,50)
	var heading:=U.label(item,title,15,U.INK,true)
	U.place(heading,0.,0.,56,7,116,26)
	var marked:=U.label(item,chip,14,U.TIDE if rule else U.MUTED,true)
	marked.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	U.place(marked,1.,0.,-83,7,71,26)
	var note:="可收 %d　缺水 %d"%[stat.ready,stat.dry] if stat.ready+stat.dry else "%d 畦　空畦 %d"%[t.farm.members(group).size(),stat.empty]
	U.place(U.label(item,note,14,U.DANGER if stat.dry else U.MUTED),0.,0.,56,36,150,26)
	if first:
		var badge:=U.label(item,"首选",13,U.CINNAMON,true)
		badge.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		U.place(badge,1.,0.,-54,37,42,24)

func _rules(strip:Control) -> void:
	var panel:=U.box(strip,U.SOFT,15,13,23)
	panel.custom_minimum_size.x=366
	panel.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	var detail:=U.col(panel,8)
	var stat:=Office.fields(t,focus)
	var rule:Dictionary=cfg.groups.get(focus,{"mode":"","crop":t.farm.selected})
	var header:=U.row(detail)
	U.label(header,F.region_name(focus),19,U.TIDE,true,true)
	var chosen:bool=cfg.priority==focus
	var preferred:=U.button(header,"取消首选" if chosen else "设为首选",_set_option.bind("priority","" if chosen else focus),U.SUN if chosen else U.PAPER,93,34,14)
	preferred.disabled=rule.mode==""
	U.label(detail,"成熟 %d　缺水 %d　空畦 %d　作业 %d"%[stat.ready,stat.dry,stat.empty,stat.locked],14,U.MUTED)
	var list:=GridContainer.new()
	list.columns=2
	list.add_theme_constant_override("h_separation",6)
	list.add_theme_constant_override("v_separation",6)
	detail.add_child(list)
	for key in Office.CHOICES:
		var btn:=U.button(list,Office.CHOICES[key],_apply.bind(focus,key,rule.crop),U.TIDE if rule.mode==key else U.PAPER,0,37,14)
		if key=="calendar":
			btn.disabled=focus not in t.rotation.plans
			btn.tooltip_text="先在种植历登记这片田。" if btn.disabled else "每畦按照实际收成换茬。"
		U.grow(btn)
	U.grow(U.button(list,"打开种植历",h.visit_ui.bind("rotation",{"group":focus}),U.SUN,0,37,14))
	U.button(detail,"留给老师与手动班表",_apply.bind(focus,"",rule.crop),U.TIDE if rule.mode=="" else U.PAPER,0,35,14)
	if rule.mode=="seed":
		var seeds:=GridContainer.new()
		seeds.columns=4
		detail.add_child(seeds)
		for crop:String in C.CROPS:
			var item:=U.button(seeds,C.name_of(crop),_apply.bind(focus,"seed",crop),U.SUN if rule.crop==crop else U.PAPER,0,36,14)
			item.disabled=not t.farm.unlocked(t,crop)
			item.tooltip_text=t.farm.seed_issue(t,crop,focus)
			U.grow(item)
		var issue:=t.farm.seed_issue(t,rule.crop,focus)
		U.wrap(detail,issue+"。本班只会收浇。" if not issue.is_empty() else "每畦种子 %d 点。季节不合时暂停播种。"%C.CROPS[rule.crop].seed,14,U.CINNAMON)
	elif rule.mode=="calendar":
		var book:Dictionary=t.rotation.plans.get(focus,{})
		U.wrap(detail,t.rotation.formula(book.steps)+"。按畦安排，只在适合的时段播种。" if book else "尚未登记，先打开种植历。",14,U.MUTED)
	elif rule.mode=="rotate":
		U.wrap(detail,"收割后按前作、肥力和当季选择新种子。贫瘠田优先青豆，麦子不足时会先留粮。",14,U.MUTED)
	elif not rule.mode.is_empty():
		var note:="只为缺水幼苗补浇，收获和下一次播种留给老师安排。"
		if rule.mode=="gather":note="同学帮忙补水并收取成熟作物。收完后把地空出来，等老师决定下一茬。"
		U.wrap(detail,note,14,U.MUTED)
	else:U.wrap(detail,"这片田没有加入共管。选择上面的做法就能加入。",14,U.MUTED)

func _constraints() -> void:
	var line:=U.row(h.body,7)
	U.label(line,"共管期限",15,U.IRIS,true)
	for days in Office.DURATIONS:U.button(line,"%d 天"%days,_set_option.bind("days",days),U.IRIS if cfg.days==days else U.SOFT,59,35,14)
	U.spacer(line)
	U.label(line,"点数至少保留",15,U.IRIS,true)
	for value in [0,50,200,500,1000]:
		U.button(line,str(value),_set_option.bind("min_cash",value),U.IRIS if cfg.min_cash==value else U.SOFT,55,35,14)
	_switches()

func _switches() -> void:
	var tools:=U.row(h.body,7)
	for item in [["machine","允许机耕"],["one_shift","每人每天最多一班"],["wet_only","下午只播湿地"]]:
		var key:String=item[0]
		U.grow(U.button(tools,item[1]+("   开" if cfg[key] else "   关"),_toggle.bind(key),U.MINT if cfg[key] else U.SOFT,0,37,14))

func _crew(all_members:bool) -> void:
	cfg.crew=members_if_ok() if all_members else []
	h.redraw()

func members_if_ok() -> Array:
	return t.staff.roster.filter(func(id):return not t.staff.pupils[id].stop and not t.staff.pupils[id].warn and id not in t.staff.requests)

func _member(id:String) -> void:
	if id in cfg.crew:cfg.crew.erase(id)
	else:cfg.crew.append(id)
	h.redraw()

func _reason(who:String,next:Vector2i) -> String:
	var booked:=t.staff.entry(who,next.x,next.y)
	if not booked.is_empty():return "已排休息" if booked.job=="rest" else "已排"+S.job_name(booked.job)
	var issue:=Office.barrier(t,who,next.x,next.y,cfg.one_shift)
	if issue!="":return issue
	if next.y==1 and cfg.one_shift and t.staff.entry(who,next.x,0).get("job","rest")!="rest":return "上午已排工作"
	return ""

func _roster() -> void:
	var next:=S.next_slot(t)
	var avail:=0
	for who:String in cfg.crew:
		if _reason(who,next)=="":avail+=1
	var pledge:=U.row(h.body,7)
	U.label(pledge,"出勤上限 %d 人　·　为其他岗位预留"%t.staff_limit(),15,U.TIDE,true)
	for n in range(0,mini(5,t.staff_limit())):
		U.button(pledge,"%d 人"%n,_set_option.bind("leave_room",n),U.TIDE if cfg.leave_room==n else U.SOFT,52,34,14)
	U.spacer(pledge)
	U.button(pledge,"选择在岗同学",_crew.bind(true),U.MINT,126,36,14).tooltip_text="跳过换班、预警和停工中的同学"
	U.button(pledge,"清空",_crew.bind(false),U.SOFT,64,36,14)
	var info:=U.row(h.body,8)
	U.label(info,S.slot_name(next.x,next.y),16,U.INK,true)
	U.tag(info,"名单 %d 人"%cfg.crew.size(),U.SOFT,U.INK)
	U.tag(info,"有空班 %d 人"%avail,U.MINT if avail else U.CUSTARD,U.TIDE if avail else U.CINNAMON)
	U.spacer(info)
	sheets=_pages(t.staff.roster.size())
	people_page=clampi(people_page,0,sheets-1)
	_pager(info,people_page)
	var grid:=GridContainer.new()
	grid.columns=2
	grid.add_theme_constant_override("h_separation",10)
	grid.add_theme_constant_override("v_separation",8)
	h.body.add_child(grid)
	for who:String in t.staff.roster.slice(people_page*PER_PAGE,(people_page+1)*PER_PAGE):_student(grid,who,next)
	_switches()
	if t.staff.strike:
		U.button(h.body,"同学们在等长桌会议，先去听听意见",h.visit_ui.bind("meeting"),U.BLUSH)
	else:
		U.wrap(h.body,"空班还需核对技能和体力。已排的休息照常，申请换班、需要休息或预计过劳的同学不会被加派。",14)

func _student(grid:GridContainer,who:String,next:Vector2i) -> void:
	var record:Dictionary=t.staff.pupils[who]
	var active:bool=who in cfg.crew
	var reason:=_reason(who,next)
	var warn:bool=record.stop or record.warn or who in t.staff.requests
	var bg:=U.BLUSH if warn else U.MINT if active else U.SOFT
	var panel:=U.box(grid,bg,10,7,20)
	U.grow(panel)
	var row:=U.row(panel,8)
	h.portraits.add_card(row,who,65)
	var labels:=U.col(row,3,true)
	var title:=U.row(labels,6)
	U.label(title,C.name_of(who),16,U.INK,true)
	var status:="空班" if active else "未参与"
	if reason!="":status=reason
	elif record.cert:status="持证司机"
	U.tag(title,status,U.PAPER,U.DANGER if warn else U.TIDE if active else U.MUTED,13)
	var state:=S.state_of(t.resident(who))
	U.label(labels,"农艺 %d　水利 %d　机械 %d"%[t.staff.level(who,"农艺"),t.staff.level(who,"水利"),t.staff.level(who,"机械")],14,U.MUTED)
	U.label(labels,"精力 %d　心情 %d　压力 %d"%[state.x,state.y,state.z],14,U.DANGER if warn else U.INK)
	var actions:=U.col(row,4)
	U.button(actions,"已选择" if active else "加入",_member.bind(who),U.TIDE if active else U.PAPER,82,36,14)
	U.button(actions,"看状态",h.visit_ui.bind("wellbeing",{"id":who}),U.PAPER,82,32,13)

func _preview() -> void:
	var start:=S.next_slot(t)
	var last:int=start.x+cfg.days-1
	var through:=mini(last,Outlook.visible_through(t))
	var issue:=office.issue(t,cfg)
	if issue!="":
		notes={}
		h.inline_item(h.body,"还不能交班",issue,"duty_book",U.BLUSH,78)
		return
	if draft!=cfg or notes.is_empty() or reviewed_revision!=t.rev:
		reviewed_revision=t.rev
		draft=cfg.duplicate(true)
		notes=Outlook.plan(t,start.x,through,{},cfg)
	if not notes.ok:h.paragraph(notes.message,U.DANGER);return
	if notes.days.is_empty():
		notes={}
		h.paragraph("当前没有可推演的班次，先确认下次开工时间。",U.CINNAMON)
		return
	sheets=notes.days.size()
	day_index=clampi(day_index,0,sheets-1)
	var entry:Dictionary=notes.days[day_index]
	var head:=U.row(h.body,9)
	head.add_child(h.miniatures.card("ui_"+entry.weather,54,true))
	var caption:=U.col(head,2,true)
	U.label(caption,C.date(entry.day)+"　"+C.WEATHER[entry.weather]+"　·　预计收工",17,U.INK,true)
	U.label(caption,"余点 %d　·　粮仓 %d / %d　·　幸福 %d"%[entry.points,entry.home,entry.capacity,entry.happiness],14,U.MUTED)
	_pager(head,day_index)
	var period:=S.slot_name(start.x,start.y)+"起，至 "+C.date(last)+"，预留 %d 点。"%cfg.min_cash
	if last>through:period+="目前只预报到 "+C.date(through)+"。"
	U.wrap(h.body,period,14)
	var risk:=Outlook.warnings(entry)
	if risk:U.wrap(h.body,"全镇需留意　"+"，".join(risk),14,U.DANGER)
	_pairs(entry.duties,true,entry.day,start)
	U.wrap(h.body,"仅列农务簿自动安排的人和费用。手动班表优先，实际开工前还会复核状态、仓位和田况。",14)

func _pairs(records:Array,predict:bool,date:int,start:=Vector2i.ZERO) -> void:
	var row:=U.row(h.body,12)
	for half in 2:
		var match_:Dictionary={}
		for r:Dictionary in records:
			if r.day==date and r.half==half:match_=r;break
		var past:=predict and date==start.x and half<start.y
		_shift(row,{} if past else match_,half,predict,past)

func _shift(parent:Node,record:Dictionary,half:int,predict:bool,passed:bool) -> void:
	var period:="上午" if half==0 else "下午"
	var color:=U.MINT if half==0 else U.SOFT
	var panel:=U.box(parent,color,14,11,23)
	U.grow(panel)
	panel.custom_minimum_size.y=329
	var stack:=U.col(panel,9)
	var band:=U.row(stack,8)
	U.label(band,period+"　"+("08:00 — 12:00" if half==0 else "14:00 — 18:00"),16,U.INK,true,true)
	if record.is_empty():
		U.tag(band,"已开班" if passed else "暂无记录",U.PAPER,U.MUTED)
		U.spacer(stack)
		var picture:TextureRect=h.miniatures.card("duty_book",90,true)
		picture.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
		stack.add_child(picture)
		U.wrap(stack,"共管从下一班生效，已经开始的工作照常完成。" if passed else "这一班还没有农务簿的安排。",15)
		U.spacer(stack)
		return
	var amount:int=record.orders.size()
	var label:="%d 人　·　%d 点"%[amount,record.cost]
	if not record.finished:label="进行中　·　%d 人"%amount
	U.tag(band,label,U.PAPER,U.TIDE)
	_metrics(stack,record)
	if amount>0:
		for item:Dictionary in record.orders.slice(0,3):
			var line:=U.row(stack,7)
			h.portraits.add_card(line,item.who,43)
			var words:=U.col(line,1,true)
			U.label(words,C.name_of(item.who)+"　·　"+F.region_name(item.group),15,U.INK,true)
			U.label(words,_operation(item),14,U.MUTED)
			var result:=_summary(item,predict)
			U.label(line,result,14,U.TIDE if predict or item.done else U.CINNAMON,true)
	else:
		U.spacer(stack)
		U.wrap(stack,"这班没有需要补上的田间工作。" if record.held.is_empty() else "暂无合适人选，未完成的工作会在下次开班时重新检查。",15)
	U.spacer(stack)
	if record.held:
		var problem:=U.label(stack,record.held.front(),14,U.CINNAMON)
		problem.clip_text=true
	else:
		U.label(stack,"还有 %d 位同学，详见分工。"%(amount-3) if amount>3 else "本班没有额外提醒。",14,U.MUTED)
	var action:=period+"分工　·　%d 人"%amount
	if record.held:action+="　/　%d 条提醒"%record.held.size()
	U.button(stack,action,_open_detail.bind(record),U.PAPER,0,39).disabled=amount==0 and record.held.is_empty()

func _metrics(parent:Node,record:Dictionary) -> void:
	var row:=U.row(parent,7)
	for bits:Array in [["water","补浇","ui_can"],["harvest","收获","ui_sickle"],["sow","播种","ui_seeds"]]:
		var n:int=record[bits[0]]
		if not record.finished:
			n=0
			for job in record.orders:
				if job.operation==bits[0]:n+=int(job.plots)
		var tile:=U.box(row,U.PAPER,7,4,15)
		U.grow(tile)
		var note:=U.row(tile,3)
		note.add_child(h.miniatures.card(bits[2],36,true))
		U.label(note,bits[1]+" "+str(n),14,U.INK if n else U.MUTED,true)

func _summary(order_:Dictionary,predict:bool) -> String:
	if predict:return "预计压力 %d"%order_.outlook[2]
	if not order_.done:return "进行中"
	return "已完成" if order_.get("count",0)>0 else "未完成"

func _operation(order_:Dictionary) -> String:
	var job:=S.job_name(order_.job)
	if order_.operation=="sow":job+=" "+C.name_of(order_.crop)
	return job+"　%d 畦"%order_.get("count",order_.plots)

func _log() -> void:
	if office.records.is_empty():
		h.inline_item(h.body,"等一次实际交班","首次确认后，农务簿会在每天 8 时和 14 时尝试填补空班。这里保留最近 14 班的结果。","duty_book",U.MINT,78)
		return
	var dates:=[]
	for r in office.records:
		if r.day not in dates:dates.append(r.day)
	sheets=dates.size()
	log_sheet=clampi(log_sheet,0,sheets-1)
	var day:int=dates[log_sheet]
	var bar:=U.row(h.body,10)
	bar.add_child(h.miniatures.card("field_journal",54,true))
	U.label(bar,C.date(day)+"　·　实际交班",18,U.INK,true,true)
	U.label(bar,"最近 %d 班"%office.records.size(),14,U.MUTED)
	_pager(bar,log_sheet)
	_pairs(office.records,false,day)
	U.wrap(h.body,"进行中的班次先列出领到的田畦，收工后改为实际完成量。可查看分工了解同学的工作和压力变化。",14)

func _open_detail(r:Dictionary) -> void:
	h.visit_ui("office",{"detail":r,"tab":tab,"edit":cfg})

func _detail(r:Dictionary,predict:bool) -> void:
	detail_page=clampi(int(h.here.args.get("part",0)),0,_pages(r.orders.size())-1)
	sheets=_pages(r.orders.size())
	h.page_keys=_detail_key
	var title:="预计分工" if predict else ("收工记录" if r.finished else "进行中")
	h.panel_page(title,S.slot_name(r.day,r.half),937,682)
	var head:=U.row(h.body,8)
	U.label(head,"共管班　%d 人　·　%d 点"%[r.orders.size(),r.cost],17,U.TIDE,true,true)
	if sheets>1:
		U.button(head,"‹  Q",_part.bind(-1),U.SOFT,66,37).disabled=detail_page==0
		U.label(head,"%d / %d"%[detail_page+1,sheets],15,U.INK,true)
		U.button(head,"E  ›",_part.bind(1),U.SOFT,66,37).disabled=detail_page+1==sheets
	_metrics(h.body,r)
	if r.orders:
		var grid:=GridContainer.new()
		grid.columns=2
		grid.add_theme_constant_override("v_separation",8)
		grid.add_theme_constant_override("h_separation",9)
		h.body.add_child(grid)
		for job:Dictionary in r.orders.slice(detail_page*PER_PAGE,(detail_page+1)*PER_PAGE):_detail_card(grid,r,job,predict)
	if r.held:
		var lines:=U.col(U.box(h.body,U.CUSTARD,12,9,18),5)
		U.label(lines,"未安排或有变动　·　%d 条"%r.held.size(),15,U.CINNAMON,true)
		for text:String in r.held:U.wrap(lines,text,14,U.INK)
	h.footer("返回推演" if predict else "返回交班记录",h.back,U.MINT)
	h.footer("查看班表",h.visit_ui.bind("staff"),U.SOFT)

func _detail_card(grid:GridContainer,r:Dictionary,job:Dictionary,predict:bool) -> void:
	var frame:=U.box(grid,U.SOFT,10,7,18)
	U.grow(frame)
	var row:=U.row(frame,9)
	h.portraits.add_card(row,job.who,61)
	var body:=U.col(row,3,true)
	var line:=U.row(body,5)
	U.label(line,C.name_of(job.who)+"　"+F.region_name(job.group),15,U.INK,true,true)
	U.label(line,"已退还" if job.done and job.get("count",0)==0 and job.cost>0 else "%d 点"%job.cost,14,U.MUTED)
	U.label(body,_operation(job)+("" if predict else "　·　"+_summary(job,false)),14,U.TIDE,true)
	var text:=""
	if predict or not r.finished:
		text="预计精力 %d　心情 %d　压力 %d"%job.outlook
	else:
		for log in t.staff.work_log:
			if log.day==r.day and log.half==r.half and log.who==job.who:
				text="精力 %d　心情 %d　压力 %d（%+d）"%[log.energy,log.mood,log.stress,log.delta_stress]
				break
	if text!="":U.label(body,text,13,U.MUTED)
	if not predict and r.finished and job.get("message","")!="":frame.tooltip_text=job.message

func _part(delta:int) -> void:
	var next:=clampi(detail_page+delta,0,sheets-1)
	if next!=detail_page:_edit({"part":next},false)

func _detail_key(code:int) -> bool:
	if code in [KEY_Q,KEY_LEFT,KEY_PAGEUP]:_part(-1)
	elif code in [KEY_E,KEY_RIGHT,KEY_PAGEDOWN]:_part(1)
	else:return false
	return true

func _commit() -> void:
	if h.handle(office.sign_on(t,cfg),true):
		h._save_now()

func _pause() -> void:
	if h.handle(office.suspend(t),true):h._save_now()
