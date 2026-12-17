extends RefCounted

## Same sprinkler allocation as a normal dawn, without dispatching any shifts.
## Dry, empty beds are distinguished from crops that actually need hand water.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const F=preload("res://scripts/settlement/Fields.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const W=preload("res://scripts/settlement/WaterGrid.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const Plan=preload("res://scripts/settlement/ui/WaterPlan.gd")
const STYLES:={
	"手浇":[U.BLUSH,U.DANGER,"ui_can"],
	"喷灌":[U.MINT,U.TIDE,"spray4"],
	"预浇":[U.MINT,U.TIDE,"ui_water"],
	"留水":[U.MINT,U.TIDE,"ui_water"],
	"晨雨":[U.SOFT,U.IRIS,"ui_rainy"],
	"空畦":[Color("#F4EFE6"),U.MUTED,"soil"],
	"待收":[U.CUSTARD,U.CINNAMON,"ui_sickle"]
}
var h
var t:Town
var group:=""
var districts:=[]
var tabs:=0
var members:=[]
var devices:=[]
var spare:=[]
var report:Dictionary
var expected:Dictionary
var labels:Dictionary={}
var hand:=[]
var source_capacity:=0
var pour:Dictionary
var anchor:=""

static func moisture(town:Town,id:String,forecast:Dictionary) -> String:
	var day:=W.dawn(town,town.farm.plots[id],town.day+1)
	return "喷灌" if id in forecast.ids else day.water

static func status(town:Town,id:String,forecast:Dictionary) -> String:
	var p:Dictionary=town.farm.plots[id]
	var day:=W.dawn(town,p,town.day+1)
	if id in forecast.ids:return "喷灌"
	if day.water!="":return day.water
	if p.crop=="":return "空畦"
	return "待收" if day.ripe else "手浇"

func open(host,args:Dictionary) -> void:
	h=host
	t=h.t
	districts=t.farm.groups()
	group=args.get("group",h.target_group)
	if not group in districts:group="garden" if districts.is_empty() else districts.front()
	h.target_group=group
	tabs=clampi(int(args.get("tab",0)),0,2)
	h.page_keys=key
	members=t.farm.members(group)
	devices.clear()
	spare.clear()
	for i in t.farm.sprinklers.size():
		var u:Dictionary=t.farm.sprinklers[i]
		if u.get("stored",false):spare.append(i)
		elif u.group==group:devices.append(i)
	source_capacity=t.farm.network_capacity(t,group)
	report=t.farm.water_report(t,t.day+1)
	expected=W.distribute(t,t.farm.sprinklers,t.day+1)
	labels.clear()
	hand.clear()
	for id:String in members:
		var cause:=status(t,id,report)
		labels[id]=cause
		if cause=="手浇":hand.append(id)
	h.panel_page("供水与喷灌","最高等级　水利 %d　·　机械 %d"%[t.staff.best("水利"),t.staff.best("机械")],936,647)
	var headings:=["明晨水分","已装 %d  ·  收纳 %d"%[devices.size(),spare.size()],"安装与升级"]
	for i in 3:h.tab(headings[i],_page.bind(i),tabs==i)
	anchor=args.get("row","")
	pour=t.bottle_quote(group,anchor) if tabs==0 and t.items.water>0 else {}
	_region()
	match tabs:
		0:_weather()
		1:_equipment()
		2:_schemes()
	h.footer("查看田况",h.visit_ui.bind("field",{"group":group}),U.SOFT)
	h.footer("采矿与冶炼",h.visit_ui.bind("mines"),U.SOFT)
	h.footer("水利课",h.visit_ui.bind("staff",{"job":"hydro"}),U.MINT)
	h.footer("安排手浇",h.visit_ui.bind("staff",{"group":group,"job":"water"}))

func _region() -> void:
	var strip:=U.row(h.body,10)
	if districts.size()>1:U.label_button(strip,"‹  Q","上个田区",_switch.bind(-1),U.SOFT,68,37)
	U.label(strip,F.region_name(group),18,U.TIDE,true)
	if districts.size()>1:U.label_button(strip,"E  ›","下个田区",_switch.bind(1),U.SOFT,68,37)
	if group.begins_with("n"):
		if not group in t.farm.irrigated:U.button(strip,"接通支渠",h.visit_ui.bind("module",{"id":"canal","target":group}),U.CUSTARD,100,38,14)
		elif source_capacity<=0:
			U.button(strip,"取水口扩容",h.visit_ui.bind("module",{"id":"intake"}),U.CUSTARD,107,38,14)
			if t.active("well") and t.farm.irrigated.front()!=group:U.button(strip,"优先供水",_priority,U.MINT,99,38,14)
	elif not t.active("well"):
		if not t.achieved("well"):U.button(strip,"建引水井",h.visit_ui.bind("build",{"focus":"well"}),U.CUSTARD,106,38,14)
		else:U.button(strip,"放回水井",h.visit_ui.bind("stored"),U.CUSTARD,106,38,14)
	U.spacer(strip)
	U.button(strip,"田区一览",h.visit_ui.bind("farms",{"group":group,"to":"irrigation"}),U.MINT,112,39,15)

func _weather() -> void:
	var box:=U.row(U.box(h.body,U.SOFT,13,6,19),12)
	var sky:=t.forecast(t.day+1)
	box.add_child(h.miniatures.card("ui_"+sky,67,true))
	var day:=U.col(box,4,true)
	day.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	U.label(day,"明早 06:00　·　"+C.WEATHER[sky]+("　温室不接雨" if group=="glass" else ""),17,U.INK,true)
	var note:="按现有作物、水分和设备推算，不含之后的作业。"
	if source_capacity==0:note="暂未通水。请老师或同学手浇，远途提水属于重活。"
	U.wrap(day,note,14)
	var right:=U.col(box,5)
	right.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var home:=F.Board.local_group(group) or group=="glass"
	var pool:="garden" if home else group
	var used:=int(report.usage.get(pool,0))
	var supply:=("共用井水" if home else "支渠配额")+"　%d / %d"%[used,source_capacity]
	if source_capacity==0:supply="未接井水" if home else "支渠未通水"
	U.label(right,supply,14,U.TIDE,true)
	U.track(right,used,source_capacity,U.TIDE,164,7,U.CLOUD)
	var line:=U.row(h.body,15)
	var left:=U.col(line,8,true)
	var heading:=U.row(left,7)
	U.label(heading,"逐畦预估",17,U.INK,true,true)
	U.tag(heading,"需手浇 %d 畦"%hand.size(),U.BLUSH if hand else U.MINT,U.DANGER if hand else U.TIDE,14)
	var grid:=GridContainer.new()
	grid.columns=mini(4,maxi(1,members.size()))
	if group=="garden":grid.columns=3
	grid.add_theme_constant_override("h_separation",6)
	grid.add_theme_constant_override("v_separation",6)
	left.add_child(grid)
	for id:String in members:_tile(grid,id)
	if members.is_empty():U.wrap(left,"这里还没有可以浇水的田。",15)
	var right_panel:=U.box(line,U.MINT,13,11,23)
	right_panel.custom_minimum_size.x=311
	var stats:=U.col(right_panel,8)
	var title:=U.row(stats)
	title.add_child(h.miniatures.card("spray4",52,true))
	U.label(title,"本区设备 %d 套"%devices.size(),16,U.TIDE,true)
	_metric(stats,"晴天可喷",expected.groups.get(group,[]).size())
	_metric(stats,"预计喷灌",report.groups.get(group,[]).size())
	var shortage:=0
	for id in members:
		if id in report.quota:shortage+=1
	if shortage:_metric(stats,"供水配额不足",shortage)
	U.wrap(stats,"河湾各处和温室共用井水。优先设备先分水，再按作物成熟时间排序。" if home else "要让喷头出水，先接好支渠。调高优先级会影响其他田区。",14)
	U.grow(U.spacer(stats,1,1),true)
	U.button(stats,"管理设备" if devices else "查看安装图纸",_page.bind(1 if devices else 2),U.TIDE,0,40)
	if t.items.water>0:
		var plan:=pour
		var opt:=U.row(stats,6)
		var caption:="储水浇一行　·　%d 畦"%plan.ids.size() if plan.ok else "储水浇一行"
		var bottle:=U.button(opt,caption,_bottle,U.PAPER,0,39,14)
		U.grow(bottle)
		if plan.ok and plan.choices.size()>1:
			U.button(opt,"换一行",_next_row,U.CUSTARD,82,39,14).tooltip_text="只切换预览，不消耗储水。"
		bottle.disabled=not plan.ok
		if plan.ok:
			var slots:=PackedStringArray()
			var empty:=0
			for id:String in plan.ids:
				slots.append(str(int(t.farm.plots[id].index)+1))
				empty+=int(t.farm.plots[id].crop=="")
			bottle.tooltip_text="消耗 1 份储水，现有 %d 份。"%t.items.water
			var when:="现在浇" if t.minute<1080 else "为明天预浇"
			U.wrap(stats,"用 1 份"+when+" "+"、".join(slots)+" 畦"+("，含 %d 畦空地。"%empty if empty else "。"),13)
		else:bottle.tooltip_text=plan.message

func _metric(parent:Node,words:String,n:int) -> void:
	var row:=U.row(parent,7)
	U.label(row,words,14,U.MUTED,false,true)
	U.label(row,"%d / %d 畦"%[n,members.size()],15,U.INK,true)

func _tile(grid:GridContainer,id:String) -> void:
	var state:String=labels[id]
	var style:Array=STYLES[state]
	var f:Dictionary=t.farm.plots[id]
	var name:=C.name_of(f.crop) if f.crop!="" else ("空畦" if state!="空畦" else "未播")
	var words:="%02d  %s"%[int(f.index)+1,name]
	var btn:=U.hit(grid,words+"　"+state,h.visit_ui.bind("field",{"id":id}),0,59,16,.03)
	U.grow(btn)
	var paper:=U.shape(btn,style[0],16)
	if pour.get("ok",false) and id in pour.ids:
		var border:=U.frame(style[0],0,0,16,U.TIDE)
		border.set_border_width_all(2)
		paper.add_theme_stylebox_override("panel",border)
	var art:String=style[2] if f.crop=="" else "sample_"+str(f.crop)
	if state=="空畦" and t.layout.pieces.get(id,{}).get("earth",false):art="ui_cropland"
	var image:TextureRect=h.miniatures.card(art,47,true)
	btn.add_child(image)
	U.middle(image,47,47,-35.,0)
	var info:=U.label(btn,words,14,U.INK,true)
	U.place(info,.5,.5,-9,-24,72,24)
	var short:=U.label(btn,state,14,style[1],true)
	U.place(short,.5,.5,-9,1,70,22)
	btn.tooltip_text=t.farm.field_name(id)+"　·　"+state+("　·　设备重叠" if id in report.overlap else "")+("　·　配额不足" if id in report.quota else "")

func _equipment() -> void:
	if devices.is_empty():
		var intro:HBoxContainer=h.inline_item(h.body,"本区还没有喷头","先把水源接到田边。图纸可以预览实际范围，选择安装班后才安排施工。","spray4",U.MINT,85)
		U.button(intro,"看图纸",_page.bind(2),U.PAPER,97)
	for i in devices:
		var unit:Dictionary=t.farm.sprinklers[i]
		var lines:=PackedStringArray()
		for id:String in report.ids:
			if report.origin.get(id,-1)==i:lines.append(str(int(t.farm.plots[id].index)+1))
		var status_:String=report.reason.get(i,"明早负责 "+str(lines.size())+" 畦")
		if lines:status_+="　·　"+"、".join(lines)+" 号"
		var name:=C.name_of(unit.type)+"　%d 列 %d 行"%[unit.x+1,unit.y+1]
		var item:HBoxContainer=h.inline_item(h.body,name,status_,unit.type,U.MINT if unit.on else U.SOFT,65)
		var disabled:=t._device_error(i)
		for action:Array in [["优先中" if unit.get("priority",false) else "优先","priority"],["关阀" if unit.on else "启用","toggle"],["收纳","stow"],["移装","move"]]:
			var task:=_plan.bind(unit.type,i) if action[1]=="move" else _device.bind(i,action[1])
			var color:=U.CUSTARD if action[0]=="优先中" else U.PAPER
			var btn:=U.button(item,action[0],task,color,81,38,14)
			btn.disabled=disabled!=""
			btn.tooltip_text=disabled
	if spare:
		h.section("仓内喷头　·　%d 套"%spare.size())
		for i in spare:
			var unit:Dictionary=t.farm.sprinklers[i]
			var target:=_destination(unit.type)
			var text:="免费移装到"+F.region_name(target)+"，明早通水。" if target!="" else "暂时没有适用的田区。"
			var item:HBoxContainer=h.inline_item(h.body,C.name_of(unit.type),text,unit.type,U.SOFT,54)
			U.button(item,"免费放回",_plan.bind(unit.type,i),U.PAPER,105).disabled=target==""
	if devices or spare:h.paragraph("移装、关阀和收纳只改变后续供水。今天已经浇透的田仍会保持湿润。")

func _destination(kind:String) -> String:
	if not W.slots(group,kind,false).is_empty() and (group!="glass" or t.active("glasshouse")):return group
	for area:String in districts:
		if not W.slots(area,kind,false).is_empty() and (area!="glass" or t.active("glasshouse")):return area
	return ""

func _schemes() -> void:
	var row:=U.row(h.body,12)
	for job:String in W.TYPES:
		var target:=_destination(job)
		var rank:int=W.RANK[job]
		var enough:=t.staff.best("水利")>=rank
		var card:=U.box(row,U.MINT if enough else U.SOFT,13,11,23)
		U.grow(card)
		var col:=U.col(card,8)
		var title:=U.row(col,7)
		U.label(title,C.name_of(job),17,U.INK,true,true)
		U.tag(title,"水利 %d"%rank,U.PAPER,U.TIDE if enough else U.CINNAMON)
		var art:TextureRect=h.miniatures.card(job,106,true)
		art.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
		col.add_child(art)
		var cost:=C.cost(C.TRANSFORM[job])
		var summary:=U.wrap(col,C.pretty(cost,"　"),14,U.INK)
		summary.custom_minimum_size.y=49.
		var note:String={"spray4":"最早能用的喷头。可以同时安装两套。","spray8":"升级一套田角喷头，另需机械 2 级。","spray16":"升级一套带状喷灌，另需机械 3 级和一次首航。"}[job]
		var detail:=U.wrap(col,note,14)
		detail.custom_minimum_size.y=46.
		var area:="本田区可预览" if target==group else ("改在"+F.region_name(target)+"预览" if target!="" else "没有适用的田区")
		U.label(col,area,14,U.TIDE if target==group else U.CINNAMON,true)
		var action:=U.button(col,"预览布置",_plan.bind(job,-1),U.TIDE,0,43,16)
		action.disabled=target==""
	h.paragraph("先在田里比较覆盖，确认后选择合格的同学安装。开工时扣工料，完工后的次晨开始供水。")

func _next_row() -> void:
	if not pour.get("ok",false):return
	var next:=posmod(int(pour.selected)+1,pour.choices.size())
	h.here.args.row=pour.choices[next].front()
	h.redraw()

func _bottle() -> void:
	if not pour.get("ok",false):return
	if h.handle(t.bottled_water(group,anchor,pour.ids)):h.here.args.erase("row")
	h.redraw()

func _device(index:int,op:String) -> void:
	if h.handle(t.configure_head(index,op)):h.redraw()

func _priority() -> void:
	if h.handle(t.prioritize_canal(group)):h.redraw()

func _plan(kind:String,index:int) -> void:
	var target:=_destination(kind)
	if target=="":return
	h._controller=Plan.new()
	h._controller.enter(h,target,kind,index)

func _page(next:int) -> void:
	h.visit_ui("irrigation",{"group":group,"tab":next,"row":anchor},false)

func _switch(step:int) -> void:
	if districts.size()>1:h.visit_ui("irrigation",{"group":districts[posmod(districts.find(group)+step,districts.size())],"tab":tabs},false)

func key(code:int) -> bool:
	match code:
		KEY_Q:_switch(-1)
		KEY_E:_switch(1)
		KEY_LEFT:_page(posmod(tabs-1,3))
		KEY_RIGHT:_page(posmod(tabs+1,3))
		_:return false
	return true
