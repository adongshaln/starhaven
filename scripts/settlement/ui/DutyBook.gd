extends RefCounted

const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const Guide=preload("res://scripts/settlement/FirstSteps.gd")
const S=preload("res://scripts/settlement/School.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const Yearbook=preload("res://scripts/settlement/ui/Yearbook.gd")
const FieldBook=preload("res://scripts/settlement/ui/FieldBook.gd")
var draft:Array=[]
var chosen:Array[bool]=[]
var toggles:Array[Button]=[]
var sheets:Array[PanelContainer]=[]
var report:Label
var approve:Button
var h
var t:Town

func render(desk,args:Dictionary) -> void:
	h=desk
	t=h.t
	var plan:=Guide.recommended(t)
	var tab:=int(args.get("tab",int(not plan.is_empty() and t.staff.orders.is_empty())))
	h.panel_page("河湾值日簿",C.date(t.day)+"   "+C.clock(t.minute),930,665 if tab!=0 else 605)
	h.tab("今天先做什么",h.visit_ui.bind("duty",{"tab":0},false),tab==0)
	h.tab("轮值建议",h.visit_ui.bind("duty",{"tab":1},false),tab==1)
	h.tab("五件小事   %d / 5"%Guide.completed(t),h.visit_ui.bind("duty",{"tab":2},false),tab==2)
	if tab==1:_plan(plan)
	elif tab==2:_checklist()
	else:_today()

func _today() -> void:
	var step:=Guide.advice(t)
	var goal:=t.tasks.goal(t)
	var main:=U.row(U.box(h.body,U.MINT,14,7,23),13)
	main.add_child(h.miniatures.card(step.get("icon","duty_book"),80,true))
	var current:=U.col(main,3,true)
	current.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	U.label(current,step.get("title",goal[0]),18,U.TIDE,true)
	U.wrap(current,step.get("text",goal[1]),15,U.INK)
	if step.get("spot","") in t.layout.pieces or step.get("spot","") in t.staff.roster:
		U.button(main,"带我去",_focus.bind(step.spot),U.PAPER,106,41)
	var nav:=U.row(h.body,8)
	var focus:=clampi(int(h.here.args.get("focus",0)),0,2)
	for i in 3:
		var cb:Callable=h.visit_ui.bind("duty",{"tab":0,"focus":i},false)
		U.grow(U.button(nav,["田间","晚餐","今天值日"][i],cb,U.MINT if i==focus else U.SOFT,0,38,15))
	if focus==0:_fields()
	elif focus==1:_supper()
	else:_crew()
	h.footer("收工预估",h.visit_ui.bind("outlook"),U.MINT)
	h.footer("关闭值日提示" if t.guided else "打开值日提示",_toggle,U.SOFT)
	h.footer("按提示前往",_follow,U.IRIS)

func _fields() -> void:
	var dry:=0
	var empty:=0
	for plot:String in t.farm.plots:
		var bed:Dictionary=t.farm.plots[plot]
		if bed.locked or t.staff.field_locked(plot):continue
		if bed.crop=="":empty+=1
		elif FieldBook.dry(bed):dry+=1
	var left=h.body
	var field:=U.col(U.box(left,U.SOFT,14,10,19),7)
	var title:=U.row(field,8)
	title.add_child(h.miniatures.card("ui_basket",50,true))
	U.label(title,"田间　·　今天已收 %d 份"%t.ledger.harvest,16,U.INK,true,true)
	U.button(title,"看田况",h.visit_ui.bind("field"),U.PAPER,92,37,14)
	var shortcuts:=U.row(field,7)
	for record:Array in [["可收",t.farm.ready_count(),"ready",U.SUN],["缺水",dry,"dry",U.BLUSH],["空畦",empty,"empty",U.MINT]]:
		var options:={}
		for id:String in t.farm.plots:
			var p:Dictionary=t.farm.plots[id]
			if t.staff.field_locked(id):continue
			if (record[2]=="dry" and FieldBook.dry(p)) or (record[2]=="ready" and p.ready) or (record[2]=="empty" and not p.locked and p.crop==""):
				options={"id":id}
				break
		var shortcut:=U.button(shortcuts,"%s %d 畦"%[record[0],record[1]],h.visit_ui.bind("field",options),record[3],0,37,14)
		shortcut.disabled=record[1]==0
		U.grow(shortcut)
	U.wrap(field,"试种只要半小时。平常种下的作物要在 18 点前浇透，午夜才会长一天。",14)

func _supper() -> void:
	var supper:=U.col(U.box(h.body,U.CUSTARD,14,9,19),5)
	var line:=U.row(supper,8)
	line.add_child(h.miniatures.card("ui_supper",51,true))
	U.label(line,"22:00　晚餐",17,U.INK,true,true)
	U.button(line,"去食堂",h.visit_ui.bind("kitchen"),U.PAPER,92,37,14)
	var need:=maxi(0,t.required_meals()-t.pots)
	var dinner:="还需 %d 锅。每锅用两份同种作物，够四人吃。"%need if need else "今晚的饭已经备好。"
	if t.diners().is_empty():dinner="今晚还没有本岛出勤，排班后记得留粮。"
	if t.minute>=1320:dinner=t.ledger.supper
	U.wrap(supper,dinner,14,U.CINNAMON)

func _crew() -> void:
	var crew:=U.col(U.box(h.body,U.LILAC,14,12,19),10)
	U.grow(crew,true)
	var active:=t.staff.workers_in(t.day)
	var header:=U.row(crew,7)
	U.label(header,"今天值日　·　%d 人"%active.size(),18,U.INK,true,true)
	U.button(header,"看班表",h.visit_ui.bind("staff"),U.PAPER,91,39)
	for half in 2:
		var shift:=U.row(crew,6)
		U.tag(shift,"08:00 — 12:00" if half==0 else "14:00 — 18:00",U.PAPER,U.IRIS,13)
		var names:=PackedStringArray()
		for who:String in active:
			var ticket:=t.staff.entry(who,t.day,half)
			if not ticket:
				for work:Dictionary in t.staff.work_log:
					if work.who==who and work.day==t.day and work.half==half:ticket=work;break
			if ticket.get("job","rest")!="rest":names.append(C.name_of(who)+" · "+S.job_name(ticket.job))
		U.wrap(crew,"　".join(names) if names else "本班没有安排工作，空班自动休息。",14,U.INK)
	U.line(crew,Color(U.IRIS,.22))
	var note:="同一位同学连做两班重活，压力会多涨一些。"
	if t.day==1 and not t.first_bell:note="第一次收麦就会开始早班。可以先看轮值建议。"
	elif t.day==1 and t.minute<840:note="早班已经开始，还能安排下午班。"
	U.wrap(crew,note,14)

func _focus(id:String) -> void:
	h.close()
	await h.travel(h.land.content_zone(id),id)
	h.land.focus_id(id,10.3)

func _follow() -> void:
	h.close()
	h.follow_advice()

func _toggle() -> void:
	t.guided=not t.guided
	t.pulse("setting")
	h.visit_ui("duty",{"tab":0},false)

func _plan(plan:Array) -> void:
	var first:=t.day==1 and not t.first_bell
	draft=plan
	chosen.clear()
	toggles.clear()
	sheets.clear()
	if plan.is_empty():
		h.inline_item(h.body,"空班也有用","已经安排好的工作会保留。可以让大家休息，或打开班表，按需要填入几班。","duty_book",U.MINT,96)
		h.paragraph("值日的同学晚上要吃饭。想知道今天的安排能完成几畦、还缺几份粮，可以先看收工预估。")
		h.footer("收工预估",h.visit_ui.bind("outlook"),U.MINT)
		h.footer("快速排班",h.visit_ui.bind("routine",{"day":t.staff.next_slot(t).x,"group":"garden"}))
		return
	var lead:=U.row(h.body,9)
	U.label(lead,"第一天的轮值" if first else "下午还能安排",18,U.INK,true)
	U.label(lead,"只调整空班。下方是收工后的预估状态，可以逐人取消。",14,U.MUTED,false,true)
	U.button(lead,"全选",_all.bind(true),U.MINT,79,35,14)
	U.button(lead,"清空",_all.bind(false),U.SOFT,79,35,14)
	var wall:=GridContainer.new()
	wall.columns=2
	wall.add_theme_constant_override("h_separation",11)
	wall.add_theme_constant_override("v_separation",11)
	h.body.add_child(wall)
	for i in plan.size():
		var order:Dictionary=plan[i]
		var id:String=order.who
		var box:=U.box(wall,U.SOFT,12,9,22)
		U.grow(box)
		sheets.append(box)
		var col:=U.col(box,6)
		var row:=U.row(col,11)
		h.portraits.add_card(row,id,67)
		var info:=U.col(row,4,true)
		info.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		U.label(info,C.name_of(id),18,U.INK,true)
		var job:=U.row(info,6)
		U.tag(job,"上午" if order.half==0 else "下午",U.PAPER,U.IRIS if order.half==0 else U.CINNAMON)
		U.label(job,S.job_name(order.job),15,U.INK,true)
		var toggle:=U.button(row,"",_choose.bind(i),U.TIDE,102,39,14)
		toggle.tooltip_text="只改建议，点击采用时才写进班表。"
		toggles.append(toggle)
		var intended:=U.row(col,7)
		var icon:String={"water":"ui_can","wood":"ui_wood","stone":"ui_stone"}[order.job]
		intended.add_child(h.miniatures.card(icon,33,true))
		var why:String={"water":"先给菜园已经播种的田浇水。","wood":"给引水井和开荒备好木料。","stone":"为开垦北原存好石料。"}[order.job]
		U.label(intended,why,14,U.MUTED,false,true)
		var projection:=t.staff.projection(t,id,t.day,order.half,order)
		var load:=U.row(col,9)
		Yearbook.states(load,projection.after,81)
		U.spacer(load)
		U.label(load,projection.load+"班",13,U.MUTED,true)
		var token:=id+"/"+str(order.half)
		chosen.append(token not in h.here.args.get("skip",[]))
	var stats:=U.row(U.box(h.body,U.CUSTARD,14,5,20),9)
	stats.add_child(h.miniatures.card("ui_supper",54,true))
	var copy:=U.col(stats,2,true)
	copy.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	report=U.label(copy,"",16,U.CINNAMON,true)
	U.wrap(copy,"收第一束麦就会开始早班。老师记得收割、补种和照看试种田。" if first else "已经开始的工作会保留，没安排工作的同学可以休息。",14,U.MUTED)
	h.footer("先去田里",h.close,U.SOFT)
	h.footer("自行排班",h.visit_ui.bind("staff"),U.MINT)
	approve=h.footer("采用这份轮值",_commit)
	_bill()

func _all(yes:bool) -> void:
	chosen.fill(yes)
	_bill()

func _choose(i:int) -> void:
	chosen[i]=not chosen[i]
	_bill()

func _bill() -> void:
	var proposed:=0
	var present:=t.staff.workers_in(t.day)
	var skipped:=[]
	for i in chosen.size():
		var button:Button=toggles[i]
		var enabled:bool=chosen[i]
		var order:Dictionary=draft[i]
		button.text="已选　✓" if enabled else "加入轮值"
		U.paint(button,U.TIDE if enabled else U.SOFT,14)
		sheets[i].add_theme_stylebox_override("panel",U.frame(U.MINT if enabled else U.PAPER,12,9,22,U.VOID if enabled else U.LINE))
		if not enabled:
			skipped.append(order.who+"/"+str(order.half))
			continue
		proposed+=1
		if order.who not in present:present.append(order.who)
	h.here.args.skip=skipped
	var guests:=0
	for who:String in present:
		if t.sea.fed_today(who,t.day):continue
		if not t.sea.trip.is_empty() and t.day>=t.sea.trip.start and t.day<=t.sea.trip.end and who in t.sea.trip.crew:continue
		guests+=1
	report.text="新增 %d 班　·　预计出勤 %d 人　·　本岛晚餐 %d 锅"%[proposed,present.size(),ceili(guests/4.)]
	approve.disabled=proposed==0

func _commit() -> void:
	var orders:=[]
	for i in draft.size():
		if chosen[i]:orders.append(draft[i])
	_approve(orders)

func _approve(plan:Array) -> void:
	if h.handle(t.staff.apply_suggestion(t,plan),true,false):
		h.toast("轮值已经记下，开工前还可以调整。")
		h._save_now()

func _checklist() -> void:
	h.paragraph("按自己的节奏来。做完一件就会记在这里，跨天也会保留记录。")
	var tip:=Guide.week_tip(t)
	if tip:
		var suggestion=h.inline_item(h.body,tip.title,tip.text,tip.icon,U.CUSTARD,56)
		U.button(suggestion,"前往",h.visit_ui.bind(tip.action,tip.args),U.PAPER,73,36,14)
	var steps:=Guide.milestones(t)
	for item in steps:
		var card=h.inline_item(h.body,item[0],item[1],item[3],U.MINT if item[2] else U.SOFT,56)
		if item[2]:U.tag(card,"已完成",U.PAPER)
		else:
			var route:String=item[4]
			var args:={}
			if route=="build":args={"focus":"well"}
			if route=="kitchen" and not t.achieved("kitchen"):
				route="build"
				args={"focus":"kitchen"}
			U.button(card,"前往",h.visit_ui.bind(route,args),U.PAPER,73,36,14)
	h.footer("分阶段目标",h.visit_ui.bind("tasks",{"tab":0}),U.MINT)
	h.footer("看当前安排",h.visit_ui.bind("staff"),U.IRIS)

func reopen(desk) -> void:
	h=desk
	t=h.t
	h.panel_page("重新找块地","祭坛周围可以自由布置",746,595)
	var count:=0
	for zone:String in [B.HOME,B.NORTH]:
		var moves:=t.returnable_beds(zone)
		if moves.is_empty():continue
		var row=h.inline_item(h.body,("河湾" if zone==B.HOME else "北原")+"　·　可放回 %d 畦"%moves.size(),"只放回原址空着的田框。保留路面和装饰，肥力按原地土壤计算。可在布置页逐件调整位置。","soil",U.MINT,69)
		U.button(row,"放回 %d 畦"%moves.size(),_restore.bind(moves),U.IRIS,105)
		count+=moves.size()
	if count==0:h.paragraph("原址没有可直接放回的空位。可以自己选择新位置，不必拆动广场。")
	var item=h.inline_item(h.body,"重新选址　·　免费","在合适的土地上选一片 6 × 5 格的表土。露天田可放在河湾或已开垦的北原。","surveying",U.SOFT,74)
	U.button(item,"放新田框",_locate,U.IRIS,102)
	if t._count_permanent()==0:
		var loan:bool="loan" in t.farm.plots
		var line=h.inline_item(h.body,"北原南门　·　公田","没有在用田畦时，可以借一块地免费种小麦。恢复自己的田以后，收完手头这一茬再归还。","sample_wheat",U.SOFT,73)
		U.button(line,"去公田" if loan else "免费借田",_loan,U.SUN,106)
	h.footer("逐件放回",h.visit_ui.bind("stored"),U.SOFT)
	h.footer("回到镇上",h.close,U.IRIS)

func _restore(moves:Dictionary) -> void:
	if moves.is_empty():return
	if h.handle(t.renovate(moves),true):
		var item:String=moves.keys()[0]
		await h.travel(moves[item].zone,item)
		h._save_now()

func _locate() -> void:
	var zone:String=B.NORTH if h.land.zone==B.NORTH and not t.layout.clearings.is_empty() else B.HOME
	var start:=B.make("soil",zone,Vector2i(-21,-3))
	if zone==B.NORTH:start=B.make("soil",zone,B.field_loc(t.layout.clearings.front(),0))
	else:
		for i in 9:
			var at:=B.make("soil",B.HOME,Vector2i(-21+i%3*6,-3+floori(i/3.)*6))
			if t.preview("",at).ok:start=at;break
	h._controller=preload("res://scripts/settlement/ui/Planning.gd").new()
	h._controller.enter(h,"add","",start)

func _loan() -> void:
	if "loan" in t.farm.plots or h.handle(t.loan_field(),true):await h.travel("north","loan")
