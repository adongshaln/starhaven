extends RefCounted

const C=preload("res://scripts/settlement/Charter.gd")
const F=preload("res://scripts/settlement/Fields.gd")
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const T=preload("res://scripts/settlement/Town.gd")
const R=preload("res://scripts/settlement/Rotation.gd")
const Preview=preload("res://scripts/settlement/CropOutlook.gd")
const Office=preload("res://scripts/settlement/FarmOffice.gd")
const COLORS:=[Color("#D9EBCA"),Color("#CAEBE5"),Color("#F8E2BF"),Color("#E3EBF9")]
var h
var t:T
var group:=""
var tab:=0
var rule:Dictionary={}
var args:Dictionary={}
var stored:Dictionary={}
var targets:Array=[]
var focus:=-1
var all:Array=[]
var preview:Dictionary={}
var token:=""

func render(desk,opts:Dictionary) -> void:
	h=desk
	t=h.t
	args=opts
	all=t.farm.groups().filter(func(key):return R.accessible(t,key))
	tab=clampi(args.get("tab",0),0,3)
	group=args.get("group",h.target_group)
	if group not in all and group not in t.rotation.plans:group=all.front() if all else ""
	if group=="":tab=3
	stored=t.rotation.plans.get(group,{})
	if "rule" not in args:
		var seeds:Array=stored.steps.duplicate() if stored else _presets()[0].duplicate()
		args.rule=R.draft(seeds,stored.get("cycle",true),stored.get("bridge",false),t.day)
	rule=args.rule
	focus=clampi(args.get("focus",-1),-1,rule.steps.size()-1)
	targets=args.get("targets",[group] if group in all else [])
	var tag:="已登记" if R.same(stored,rule) else "草稿"
	if tab==2:tag="实际田况"
	var caption:="已记 %d 处"%t.rotation.plans.size() if tab==3 else F.region_name(group)+"　·　"+tag
	h.panel_page("种植历",caption+"    /    "+C.date(t.day),922,707)
	if group!="":
		for i in 4:
			h.tab(["种植顺序","十四天推演","今天要做","田区与套用"][i],_go.bind(i),i==tab)
	if args.get("ask","")!="":_confirm();return
	if tab in [0,1] and group in all:
		var line:=U.row(h.body)
		U.label(line,F.region_name(group)+"　·　%d 畦"%t.farm.members(group).size(),17,U.IRIS,true,true)
		U.button(line,"切换田区",_go.bind(3),U.MINT,102,33,14)
		if stored:U.button(line,"撤销草稿",_reset,U.SOFT,102,33,14).disabled=R.same(stored,rule)
	if tab!=3 and not group in all:
		h.paragraph("这里暂时没有可用田畦。原计划仍保留，放回田框后可以继续。")
		if stored:h.footer("取消计划",_ask.bind("cancel"),U.BLUSH)
		h.footer("换田区",_go.bind(3))
		return
	match tab:
		0:_editor()
		1:_forecast()
		2:_active()
		3:_areas()

func _edit(change:Dictionary,keep:=false) -> void:
	args.merge(change,true)
	args.group=group
	h.redraw(keep)

func _go(index:int) -> void:
	_edit({"tab":index,"ask":"","date":-1})

func _reset() -> void:
	h.visit_ui("rotation",{"group":group,"tab":tab},false)

func _presets() -> Array:
	var current:Array=[["bean","carrot","wheat"],["bean","corn","wheat"],["carrot","corn",R.REST],["radish","spinach",R.REST]][C.season(t.day)]
	if group=="glass":current=["tomato","bean","carrot"]
	return [current,["wheat","wheat",R.REST],["bean",R.REST,"wheat"],[t.farm.selected]]

func _preset(index:int) -> void:
	rule.steps=_presets()[index].duplicate()
	_edit({"focus":-1})

func _change_step(crop:String) -> void:
	if focus>=0:rule.steps[focus]=crop
	elif rule.steps.size()<R.MAX_STEPS:rule.steps.append(crop)
	else:return
	_edit({"focus":-1})

func _drop() -> void:
	if not rule.steps:return
	rule.steps.remove_at(focus if focus>=0 else rule.steps.size()-1)
	_edit({"focus":-1})

func _move(direction:int) -> void:
	var to:=focus+direction
	if focus==-1 or to<0 or to>=rule.steps.size():return
	var item:String=rule.steps[focus]
	rule.steps.remove_at(focus)
	rule.steps.insert(to,item)
	_edit({"focus":to})

func _toggle(key:String) -> void:
	rule[key]=not rule[key]
	_edit({})

func _editor() -> void:
	var tools:=U.row(h.body,8)
	U.label(tools,"快速填入",14,U.MUTED,false,true)
	for i in 4:U.button(tools,["当季轮作","主粮田","养一养地","当前种子"][i],_preset.bind(i),U.SOFT,115,37,15)
	var sequence:=U.row(h.body,9)
	for i in R.MAX_STEPS:
		var planted:bool=i<rule.steps.size()
		var color:=U.SUN if focus==i else U.MINT if planted else U.SOFT
		var slot:=U.col(U.grow(U.box(sequence,color,6,7,13)),3)
		var symbol:=U.row(slot)
		symbol.alignment=BoxContainer.ALIGNMENT_CENTER
		var title:="＋"
		if planted:
			var key:String=rule.steps[i]
			symbol.add_child(h._preview("soil" if key==R.REST else "sample_"+key,64))
			symbol.mouse_filter=Control.MOUSE_FILTER_STOP
			symbol.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
			symbol.gui_input.connect(_icon.bind(i))
			title="%d　%s"%[i+1,R.title(key)]
		else:U.spacer(symbol,60,64)
		var choose:=U.button(slot,title,_edit.bind({"focus":i if i!=focus and planted else -1}),U.IRIS if focus==i else U.PAPER,112,34,14)
		choose.disabled=i>rule.steps.size()
		choose.tooltip_text="选中后替换、移动或删除这一步。" if planted else "下一步从下面选一种作物。"
	var control:=U.row(h.body)
	U.label(control,"替换第 %d 步"%(focus+1) if focus>=0 else "追加下一步　·　每一畦收完各自的作物后再换茬",15,U.IRIS,true,true)
	U.button(control,"前移",_move.bind(-1),U.SOFT,69,34,14).disabled=focus<=0
	U.button(control,"后移",_move.bind(1),U.SOFT,69,34,14).disabled=focus<0 or focus+1>=rule.steps.size()
	U.button(control,"删除" if focus>=0 else "删末步",_drop,U.BLUSH,87,34,14).disabled=not rule.steps
	var seeds:=U.row(h.body,6)
	for key:String in C.CROPS.keys()+[R.REST]:
		var available:=key==R.REST or t.farm.seed_issue(t,key,group)==""
		var btn:=U.button(seeds,R.title(key),_change_step.bind(key),U.MINT if available else U.SOFT,0,41,15)
		btn.disabled=focus<0 and rule.steps.size()>=R.MAX_STEPS
		btn.tooltip_text="让地完整空一天，肥力 +1。" if key==R.REST else (F.seasons(key)+"季　·　每畦种子 %d 点"%C.CROPS[key].seed if available else t.farm.seed_issue(t,key,group)+"，可提前写入计划。")
		U.grow(btn)
	var flags:=U.row(h.body)
	U.grow(U.button(flags,"循环种植　开" if rule.cycle else "只种一轮",_toggle.bind("cycle"),U.IRIS if rule.cycle else U.SOFT,0,39,15))
	U.grow(U.button(flags,"不适种时先种小麦" if rule.bridge else "不适种时留空等待",_toggle.bind("bridge"),U.SUN if rule.bridge else U.SOFT,0,39,15))
	var tip:="随手工具会照计划选种。专门的播种工具可临时改种。要自动派人，登记后还要在农务簿里确认共管。"
	if rule.steps:
		var waiting:=[]
		for key in rule.steps:
			if key!=R.REST and t.farm.seed_issue(t,key,group)!="" and key not in waiting:waiting.append(key)
		if waiting:tip=R.title(waiting[0])+" · "+t.farm.seed_issue(t,waiting[0],group)+"。"+("先种小麦，到下一次适种时再接着种。" if rule.bridge else "轮到这一步时会留空等待。")
	h.paragraph(tip)
	if rule.steps:
		var result:=_report()
		if result.ok:
			var v:Dictionary=result.tended
			var strip:=U.row(U.box(h.body,U.SOFT,12,8,11),11)
			U.tag(strip,"补齐水 · 十四天",U.MINT)
			U.label(strip,"收 %d 份    需补水 %d 畦次    种子 %d 点"%[v.count,v.water,v.seed_cost],15,U.IRIS,false,true)
			U.label(strip,"估算净额 %+d 点"%v.net,16,U.IRIS if v.net>=0 else U.CINNAMON,true)
			if v.cash_needed>t.points:
				h.paragraph("按计划及时播种预计至少需垫付 %d 点，当前只有 %d 点。"%[v.cash_needed,t.points],U.CINNAMON)
	h.footer("今天要做",_go.bind(2),U.SOFT)
	h.footer("十四天推演",_go.bind(1),U.MINT).disabled=not rule.steps
	_submit_button()

func _icon(event:InputEvent,i:int) -> void:
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed:
		h.get_viewport().set_input_as_handled()
		_edit({"focus":i if focus!=i else -1})

func _report() -> Dictionary:
	# Calculations stay private to this page. Reuse them while changing the
	# selected day; never store a result in the save or the menu history.
	var sig:="%s/%d/%d/%d/%d/%s/%d/%d/%d"%[group,t.rev,t.farm.rev,t.rotation.revision,t.day,JSON.stringify(rule),int(t.minute),t.layout.revision,t.farm.gear_revision]
	if token!=sig:
		preview=Preview.compare(t,group,rule)
		token=sig
	return preview

func _forecast() -> void:
	if not rule.steps:
		h.paragraph("先写下第一步。")
		h.footer("选择作物",_go.bind(0))
		return
	var data:=_report()
	if not data.ok:h.paragraph(data.message,U.DANGER);return
	var passive:bool=args.get("passive",false)
	var report:Dictionary=data.passive if passive else data.tended
	var at:int=args.get("date",-1)
	if at>=0 and at<report.days.size():
		_date(report,at)
		return
	h.paragraph(R.formula(rule.steps)+("　·　循环" if rule.cycle else "　·　一次")+("　·　不适种时种小麦" if rule.bridge else "　·　不适种时等候"),U.IRIS)
	var cards:=U.row(h.body,9)
	for i in 2:
		var d:Dictionary=data.tended if i==0 else data.passive
		var chosen:=int(passive)==i
		var panel:=U.col(U.grow(U.box(cards,U.MINT if chosen else U.SOFT,11,9,12)),4)
		var row:=U.row(panel)
		U.label(row,("每天补齐水" if i==0 else "只靠雨水与喷头"),17,U.IRIS,true,true)
		U.button(row,"正在查看" if chosen else "看这份",_edit.bind({"passive":bool(i)}),U.IRIS if chosen else U.PAPER,92,33,14)
		U.label(panel,"净额 %+d 点   ·   收 %d 份   ·   特优 %d"%[d.net,d.count,d.excellent],16,U.IRIS,true)
		var phrase:="需补水 %d 畦次"%d.water if i==0 else "缺水 %d 畦次"%d.missed
		U.label(panel,phrase+"　·　种子 %d 点"%d.seed_cost,14,U.MUTED)
	var when:="期内没有成熟批次" if report.first==0 else "最早 "+C.date(report.first)+" 采收"
	h.paragraph("%s。平均肥力 %.1f → %.1f，期末次晨另有 %d 畦成熟。峰值垫资 %d 点。"%[when,float(report.initial)/maxi(1,report.area),float(report.final)/maxi(1,report.area),report.ripe_tomorrow,report.cash_needed])
	var assumptions:="假定可及时收种并把本区新增收成当天献祭，先售普通品。不含人班和农机费，未扣口粮。"
	if report.pending:assumptions="已开工的班次先收工，再算后续。"+assumptions
	assumptions+=" "+C.date(report.through)+" 之后按无雨估计。"
	h.paragraph(assumptions)
	var header:=U.row(h.body,4)
	for label in ["日期　·　天气","播 / 收","需补水" if not passive else "缺水","种子费","献祭","净额"]:
		var size:int=172 if header.get_child_count()==0 else 111
		U.size_of(U.label(header,label,14,U.IRIS,true),size)
	for i in report.days.size():
		var d:Dictionary=report.days[i]
		var bar:=U.row(h.body,4)
		var name:="%s %d 日   ·   "%[C.SEASONS[C.season(d.date)],(d.date-1)%14+1]
		name+=C.WEATHER.get(d.weather,"未报")
		var item:=U.button(bar,name,_edit.bind({"date":i}),COLORS[C.season(d.date)],168,36,14)
		item.tooltip_text="打开逐畦日历"
		for v in ["%d 畦 / %d 份"%[d.sown,d.count],str(d.missed if passive else d.water),str(d.seed_cost),str(d.gross),"%+d"%d.net]:
			U.size_of(U.label(bar," "+v,14,U.INK),111)
		U.grow(U.button(bar,"逐畦",_edit.bind({"date":i}),U.SOFT,0,35,14))
	if report.cash_needed>t.points:h.paragraph("现有点数少于预计垫资。可换成小麦或减少面积。",U.DANGER)
	h.footer("调整顺序",_go.bind(0),U.SOFT)
	h.footer("看喷灌",h.visit_ui.bind("irrigation",{"group":group}),U.MINT)
	_submit_button()

func _date(report:Dictionary,at:int) -> void:
	var d:Dictionary=report.days[at]
	var top:=U.row(h.body)
	U.button(top,"前一天",_edit.bind({"date":at-1}),U.SOFT,86,35).disabled=at==0
	var name:=U.label(top,C.date(d.date)+"　·　"+C.WEATHER.get(d.weather,"无雨假设"),18,U.IRIS,true,true)
	name.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	U.button(top,"后一天",_edit.bind({"date":at+1}),U.SOFT,86,35).disabled=at==report.days.size()-1
	h.paragraph("播种 %d 畦，收获 %d 份，其中优良 %d 份、特优 %d 份。种子 %d 点，献祭 %d 点。"%[d.sown,d.count,d.good,d.excellent,d.seed_cost,d.gross],U.IRIS)
	var grid:=_grid(group)
	for id in d.beds:
		var row:Dictionary=d.beds[id]
		var title:="空畦"
		var note:=""
		if row.has("crop") and row.crop!="":title=C.name_of(row.crop)+("二采" if row.second else "")
		if row.get("rest",false):title="休耕"
		if row.has("wait"):title="等"+R.title(row.wait)
		if row.has("pick"):note="收"+C.name_of(row.pick)+" ×%d"%row.units
		if row.has("plant"):note+=("、" if note else "")+("过渡" if row.bridge else "播")+C.name_of(row.plant)
		elif row.get("dry",false):note="缺水，暂停生长"
		if note=="":note="照料中" if row.crop!="" else "空闲"
		var bg:=U.BLUSH if row.get("dry",false) else (U.MINT if row.has("pick") else U.SOFT)
		var box:=U.col(U.grow(U.box(grid,bg,10,8,11)),3)
		U.label(box,"%02d   %s　·　肥力 %d"%[t.farm.plots[id].index+1,title,row.soil],14,U.IRIS,true)
		U.wrap(box,note,14,U.INK)
	h.paragraph("每格显示当天收种后的作物、当晚结算后的肥力。按当前种植顺序推演，实际班表仍由你决定。")
	h.footer("返回十四天",_go.bind(1),U.MINT)
	h.footer("调整顺序",_go.bind(0),U.SOFT)
	_submit_button()

func _grid(region:String) -> GridContainer:
	var grid:=GridContainer.new()
	grid.columns=3 if region=="garden" else (2 if region=="glass" else 4)
	grid.add_theme_constant_override("h_separation",7)
	grid.add_theme_constant_override("v_separation",7)
	h.body.add_child(grid)
	return grid

func _active() -> void:
	if not stored:
		h.inline_item(h.body,"还没有登记","新计划从下一次播种算起。先写好顺序，再确认要应用的田区。","lesson_farm",U.MINT,113)
		h.footer("写种植顺序",_go.bind(0))
		if rule.steps:_submit_button()
		return
	var status:="循环" if stored.cycle else "一轮"
	var delegated:bool=t.office.status(t)!="off" and t.office.settings.get("groups",{}).get(group,{}).get("mode")=="calendar"
	var note:=t.office.period(t) if delegated else "由老师随手播种，或交给农务簿按历共管。"
	var lead:HBoxContainer=h.inline_item(h.body,R.formula(stored.steps),status+"　·　"+note,"lesson_farm",U.MINT,68)
	U.button(lead,"调整顺序",_go.bind(0),U.PAPER,102,39,15)
	var members:=t.farm.members(group)
	var care:=members.filter(func(id):return t.farm.plots[id].crop!="" and not t.farm.plots[id].ready)
	var batch:=U.row(h.body,8)
	for job:String in ["harvest","calendar","water"]:
		var chosen:Array=care if job=="water" else members
		var quote:=t.manual_quote(chosen,job)
		var label:String={"harvest":"收获","calendar":"按历播种","water":"补水"}[job]
		var count:int=quote.ids.size() if quote.ok else 0
		var btn:=U.button(batch,label+"　%d 畦"%count,h.visit_ui.bind("batch",{"ids":chosen,"job":job,"seed":t.farm.selected}),U.IRIS if job=="calendar" else U.MINT,0,42)
		btn.disabled=not quote.ok
		btn.tooltip_text=quote.message if not quote.ok else "%d 分钟，种子 %d 点"%[quote.minutes,quote.cost]
		U.grow(btn)
	var grid:=_grid(group)
	for id in members:
		var p:Dictionary=t.farm.plots[id]
		var row:=R.state(stored,id)
		var expect:=R.target(stored,row)
		var current:=C.name_of(p.crop) if p.crop!="" else "空畦"
		var text:=t.rotation.explain(t,id)
		var line:="已完成" if expect=="" else "第 %d 步 · "%[1+int(row.step)%stored.steps.size()]+R.title(expect)
		if p.crop!="" and row.planted==0:line="收后接 "+R.title(expect) if expect!="" else "计划已完"
		elif p.second:line="保留到第二采"
		elif p.crop=="" and expect!="" and expect!=R.REST and t.rotation.next_seed(t,id)!=expect:
			line="小麦过渡" if stored.bridge else "等待适种"
		if t.staff.field_locked(id):line="同学作业中"
		var color:=U.SUN if p.ready else (U.MINT if p.wet else U.SOFT)
		var title:="%02d    %s   ·   肥力 %d\n%s"%[p.index+1,current,p.fertility,line]
		var card:=U.button(grid,title,h.visit_ui.bind("field",{"id":id}),color,0,61,14)
		card.tooltip_text=text
		U.grow(card)
	h.paragraph("金色表示成熟，浅绿表示土壤湿润。点田块看详情，使用专门的播种工具可临时换种。")
	h.footer("取消计划",_ask.bind("cancel"),U.BLUSH)
	h.footer("十四天推演",_go.bind(1),U.MINT)
	_office_button()

func _office_button() -> void:
	var allowed:=Office.unlock_issue(t)==""
	if not allowed:
		h.footer("解锁共管条件",h.visit_ui.bind("office",{"group":group}),U.SOFT)
		return
	h.footer("交给农务簿",_office)

func _office() -> void:
	var data:=t.office.proposal(t,group)
	if not h.history.is_empty():
		var last:Dictionary=h.history.back()
		if last.page=="office" and last.args.has("edit"):
			data=last.args.edit.duplicate(true)
	for g in targets:
		if g in t.rotation.plans and g in all and R.same(t.rotation.plans[g],stored):
			data.groups[g]={"mode":"calendar","crop":t.farm.selected}
	data.groups[group]={"mode":"calendar","crop":t.farm.selected}
	if data.priority not in data.groups:data.priority=group
	h.visit_ui("office",{"edit":data,"focus":group,"tab":0})

func _areas() -> void:
	var groups:=all.duplicate()
	for g:String in t.rotation.plans:
		if g not in groups:groups.append(g)
	if not groups:
		h.inline_item(h.body,"种植历需要自有耕地","可以先把河湾的田框放回来，或在北原开出一块新田。公田只种临时小麦。","soil",U.MINT,93)
		h.footer("去建设簿",h.visit_ui.bind("build"))
		return
	if rule.steps:h.paragraph("当前草稿　"+R.formula(rule.steps)+"。勾选田区后统一应用。点「查看」切换到另一个田区，未登记的草稿会放下。")
	var top:=U.row(h.body)
	U.label(top,"已选 %d / %d 处"%[targets.size(),all.size()],16,U.IRIS,true,true)
	U.button(top,"全选可用田区",_edit.bind({"targets":all.duplicate()}),U.MINT,139,36,14)
	U.button(top,"只留当前",_edit.bind({"targets":[group] if group in all else []}),U.SOFT,101,36,14)
	for key:String in groups:
		var plan:Dictionary=t.rotation.plans.get(key,{})
		var row:=U.row(U.box(h.body,U.MINT if key in targets else U.SOFT,11,9,13))
		var mark:=U.button(row,"已选" if key in targets else "勾选",_toggle_target.bind(key),U.IRIS if key in targets else U.PAPER,74,37,14)
		mark.disabled=key not in all
		var details:=U.col(row,3,true)
		U.label(details,F.region_name(key)+"　·　"+("%d 畦"%t.farm.members(key).size() if key in all else "已收起"),15,U.IRIS,true)
		U.wrap(details,R.formula(plan.steps) if plan else "尚无计划",14,U.MUTED)
		if key==group:U.tag(row,"当前",U.SUN)
		U.button(row,"查看",h.visit_ui.bind("rotation",{"group":key,"tab":2 if plan else 0}),U.PAPER,78,38)
	if group!="":h.footer("返回草稿",_go.bind(0),U.MINT)
	_submit_button()

func _toggle_target(key:String) -> void:
	var updated:=targets.duplicate()
	if key in updated:updated.erase(key)
	elif key in all:updated.append(key)
	_edit({"targets":updated},true)

func _submit_button() -> void:
	var same:=not targets.is_empty()
	for key in targets:
		if not R.same(t.rotation.plans.get(key,{}),rule):same=false
	if same:
		h.footer("查看登记进度",_go.bind(2))
		return
	var label:="登记到 %d 处"%targets.size()
	var btn:Button=h.footer(label,_ask.bind("save"))
	btn.disabled=not targets or not rule.steps or t.eligible_teacher()!=""
	btn.tooltip_text=t.eligible_teacher()

func _ask(reason:String) -> void:
	_edit({"ask":reason})

func _confirm() -> void:
	if args.ask=="cancel":
		h.inline_item(h.body,"取消"+F.region_name(group)+"的计划","该田区的步骤进度会清除，现有作物保留。正在按种植历共管的同学会改为收获和补浇。","soil",U.BLUSH,100)
		h.footer("保留计划",_go.bind(2),U.MINT)
		h.footer("确认取消",_cancel,U.BLUSH)
		return
	var list:=PackedStringArray()
	var existing:=0
	for key:String in targets:
		list.append(F.region_name(key))
		if key in t.rotation.plans and not R.same(t.rotation.plans[key],rule):existing+=1
	h.inline_item(h.body,R.formula(rule.steps),("循环执行" if rule.cycle else "完成一轮就停止")+"　·　"+("不适种时先种小麦" if rule.bridge else "等到能种时再播"),"lesson_farm",U.MINT,95)
	h.paragraph("登记到　"+"、".join(list),U.INK)
	if existing:h.paragraph("%d 处原计划会替换成新顺序。这些田区从第一步重新开始，相同计划保留进度。"%existing,U.CINNAMON)
	h.paragraph("保留已有作物，下一次播种起生效。随手工具会按计划选种。除非已经开启按历共管，同学不会自动来播种。")
	h.footer("再调整",_go.bind(tab),U.SOFT)
	h.footer("确认登记",_save)

func _save() -> void:
	if not h.handle(t.rotation.set_plan(t,targets,rule.steps,rule.cycle,rule.bridge)):return
	h._save_now()
	if group not in targets:group=targets[0]
	h.target_group=group
	h.visit_ui("rotation",{"group":group,"tab":2,"targets":targets},false)

func _cancel() -> void:
	if h.handle(t.rotation.cancel(t,group)):
		h._save_now()
		h.visit_ui("rotation",{"group":group},false)
