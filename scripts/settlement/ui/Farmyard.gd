extends RefCounted

## Entry point for the two real construction methods. Existing, cultivated
## plots are never auto-replaced when the player starts a new footprint.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const F=preload("res://scripts/settlement/Fields.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const Survey=preload("res://scripts/settlement/FarmSurvey.gd")
const Farm=preload("res://scripts/settlement/Cropland.gd")
const Stage=preload("res://scripts/settlement/ui/Exhibit.gd")
const Display=preload("res://scripts/settlement/ui/FieldDisplay.gd")
var h
var t:Town
var begin:Callable
var group:=""
var options:Dictionary
var choices:Array=[]
var retrofit_plan_data:Dictionary={}
var retrofit_selected:Array=[]
var retrofit_compare:="after"
var retrofit_display:Display
var retrofit_confirm_btn:Button
var retrofit_stats:Label
var retrofit_summary:Label
var retrofit_focus:Label
var retrofit_bed_buttons:Dictionary={}
var _retrofit_compare_btns:Dictionary={}
var _retrofit_beds_by_id:Dictionary={}
var _retrofit_focus_id:=""
var _retrofit_tap_undo:Dictionary={}

func open(host,args:Dictionary,place:Callable) -> void:
	h=host
	t=h.t
	begin=place
	options=args
	choices=["garden"]
	for lot in t.layout.clearings:choices.append("n"+str(lot))
	for key:String in B.BANKS:
		if not t.farm.members(key).is_empty():choices.append(key)
	group=args.get("group",h.target_group)
	if group not in choices:group="garden"
	if not args.has("group") and h.land.zone=="home" and group not in B.BANKS:group="garden"
	elif not args.has("group") and h.land.zone=="north" and B.local_group(group) and t.layout.clearings.size()>0:group=choices[1]
	h.here.args.group=group
	match args.get("step","view"):
		"buy":_order(args.get("n",1))
		"convert":_confirm()
		_:_main()

func _main() -> void:
	h.panel_page("建造农田","木料 %d　·　泥土 %d　·　%d 点"%[t.items.wood,t.items.loam,t.points],940,590)
	var bar:=U.row(h.body,11)
	if choices.size()>1:U.label_button(bar,"‹  Q","上个田区",_step.bind(-1),U.SOFT,70,39)
	U.label(bar,F.region_name(group),20,U.TIDE,true)
	if choices.size()>1:U.label_button(bar,"E  ›","下个田区",_step.bind(1),U.SOFT,70,39)
	var used:=t.farm.members(group).size()
	var cap:=(9 if t.achieved("barn") else 6) if group=="garden" else 16
	U.tag(bar,"登记 %d 畦"%used if group in B.BANKS else "占用 %d / %d 畦"%[used,cap],U.MINT,U.TIDE,14)
	var note_:="按实际空地和田区余量选址"
	if used>=cap:note_="选址时会查找河湾其他空地" if B.local_group(group) else "先收起空畦，或原地改造"
	U.label(bar,note_,14,U.MUTED,false,true)
	U.button(bar,"整理地块",h.visit_ui.bind("outline",{"group":group}),U.SOFT,109,39)
	var pair:=U.row(h.body,14)
	for bare in [true,false]:_type(pair,bare)
	var survey:=t.retrofit_plan(group)
	var row:=U.row(U.box(h.body,U.LILAC,13,7,20),12)
	row.add_child(h.miniatures.card("ui_plot",59,true))
	var note:=U.col(row,3,true)
	note.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	U.label(note,"已有田框也能就地改造" if survey.ok else "原地改造",16,U.IRIS,true)
	var blurb:String=survey.message
	if survey.ok:
		blurb="可拆下 %d 个木框围作栅栏"%survey.count
		if survey.kept.size()>0:blurb+="，另有 %d 畦保留预制框。"%survey.kept.size()
		else:blurb+="，保留作物、肥力、喷灌与原来的畦号。"
	U.wrap(note,blurb,14,U.INK)
	U.button(row,"原地改造",h.visit_ui.bind("farmland",{"group":group,"step":"convert"}),U.PAPER,120,40).disabled=not survey.ok
	h.footer("开垦北原",h.visit_ui.bind("north"),U.SOFT)
	h.footer("派人采木",h.visit_ui.bind("staff",{"job":"wood"}),U.SOFT)
	h.footer("挖矿取土",h.visit_ui.bind("mines",{"route":"soil"}),U.MINT)
	h.footer("订购泥土",h.visit_ui.bind("farmland",{"group":group,"step":"buy"}))
	h.page_keys=_key

func _type(parent:Node,bare:bool) -> void:
	var card:=U.box(parent,U.MINT if bare else U.CUSTARD,16,10,24)
	U.grow(card)
	var col:=U.col(card,6)
	var top:=U.row(col,8)
	U.label(top,"泥地大田" if bare else "预制田框",19,U.TIDE if bare else U.CINNAMON,true,true)
	U.tag(top,"免填土" if bare else "泥土 ×%d / 畦"%C.FRAME_LOAM,U.PAPER,U.TIDE if bare else U.CINNAMON,14)
	var stage:=Stage.new()
	stage.mount(col,338,132)
	stage.present("ui_cropland" if bare else "soil")
	var description:="天然泥地可直接围栏。每四畦需一份木料，不满四畦按一份算。按 M 可给遇到铺装的畦单独配框。"
	if not bare:description="每畦 6 × 5 格，可成排铺设。石板、岩基和加固地面需要填土。搬走田框后，原来的路面会露出来。"
	var note:=U.wrap(col,description,15,U.INK)
	note.custom_minimum_size.y=66
	U.button(col,"选址圈田" if bare else "放置预制田框",_locate.bind(bare),U.TIDE if bare else U.PAPER,0,45,16)

func _key(code:int) -> bool:
	if code==KEY_Q:_step(-1)
	elif code==KEY_E:_step(1)
	else:return false
	return true

func _step(by:int) -> void:
	if choices.size()>1:h.visit_ui("farmland",{"group":choices[posmod(choices.find(group)+by,choices.size())]},false)

func _locate(outdoor:bool) -> void:
	var home:=B.local_group(group)
	var zone:=B.HOME if home else B.NORTH
	var at:=Vector2i(-21,-3) if home else B.field_loc(int(group.substr(1)),0)
	var dims:=Vector2i(2,2)
	var cap:=(9 if t.achieved("barn") else 6) if group=="garden" else 16
	var vacancies:=cap-t.farm.members(group).size()
	if vacancies==1:dims=Vector2i.ONE
	elif vacancies in [2,3]:dims=Vector2i(vacancies,1)
	elif not home and vacancies==16:dims=Vector2i(4,4)
	if options.get("at") is Vector2i:at=options.at
	elif group in B.BANKS:at=B.BANKS[group][1]-Vector2i(6,5)
	elif vacancies>0:
		var cells:=t.farm.members(group,true)
		var used:={}
		for id in cells:used[t.farm.plots[id].index]=true
		for slot in (9 if home else 16):
			if slot in used:continue
			at=Vector2i(-21+slot%3*6,-3+floori(slot/3.)*6) if home else B.field_loc(int(group.substr(1)),slot)
			break
	if not home and outdoor and dims==Vector2i(4,4) and not options.has("at"):
		at=Farm.north_origin(int(group.substr(1)),0)
	var site:=Farm.draft(zone,at,dims.x,dims.y) if outdoor else B.make("soil",zone,at)
	if not options.has("at"):
		var result:=t.preview("",site)
		if not result.get("survey_ok",result.ok):
			var finder:=Survey.new()
			var proposal:=finder.find(t,site,group,true)
			if not proposal.is_empty():site=proposal
	h.target_group=group
	begin.call("add","",site)

func _confirm() -> void:
	retrofit_plan_data=t.retrofit_plan(group)
	retrofit_selected.clear()
	retrofit_compare="after"
	retrofit_bed_buttons.clear()
	_retrofit_compare_btns.clear()
	_retrofit_beds_by_id.clear()
	_retrofit_focus_id=""
	_retrofit_tap_undo.clear()
	h.panel_page("原地改成大田",F.region_name(group),940,590)
	if not retrofit_plan_data.ok:
		h.paragraph(retrofit_plan_data.message,U.DANGER)
		h.footer("返回",h.back)
		return
	retrofit_selected=retrofit_plan_data.ready.duplicate()
	var body:=U.row(h.body,14)
	var left_card:=U.box(body,U.MINT,8,10,20)
	var left:=U.col(left_card,7)
	left.custom_minimum_size.x=392
	var toggle_row:=U.row(left,8)
	_retrofit_compare_btns["current"]=U.grow(U.button(toggle_row,"对比现场",_set_retrofit_compare.bind("current"),U.SOFT,0,34,14))
	_retrofit_compare_btns["after"]=U.grow(U.button(toggle_row,"改后围栏",_set_retrofit_compare.bind("after"),U.TIDE,0,34,14))
	retrofit_display=Display.new()
	retrofit_display.mount(left,392,250)
	retrofit_display.bed_picked.connect(_on_retrofit_bed_picked)
	retrofit_display.view_reset.connect(_on_retrofit_view_reset)
	retrofit_stats=U.wrap(left,"",13,U.TIDE)
	retrofit_focus=U.wrap(left,"点击沙盘田畦可切换或查看保留原因，拖动旋转，双击还原。",13,U.MUTED)
	var right:=U.col(body,8,true)
	var actions:=U.row(right,8)
	retrofit_summary=U.label(actions,"",16,U.TIDE,true,true)
	U.button(actions,"全选可改",_select_all_retrofit.bind(true),U.MINT,92,34,14)
	U.button(actions,"清空选择",_select_all_retrofit.bind(false),U.SOFT,92,34,14)
	var list_scroll:=U.scroll(right,310)
	list_scroll.custom_minimum_size=Vector2(450,310)
	var list:=U.col(list_scroll,6,true)
	for bed:Dictionary in retrofit_plan_data.beds:
		var id:String=bed.id
		_retrofit_beds_by_id[id]=bed
		var crop_label:String=C.name_of(bed.crop) if bed.crop!="" else "空畦"
		match bed.status:
			"ready":
				var btn:=U.button(list,"",_toggle_retrofit_bed.bind(id),U.MINT,0,42,14)
				btn.size_flags_horizontal=Control.SIZE_EXPAND_FILL
				btn.alignment=HORIZONTAL_ALIGNMENT_LEFT
				btn.clip_text=true
				btn.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
				retrofit_bed_buttons[id]=btn
			"kept":
				var card:=U.box(list,U.CUSTARD,12,7,16)
				card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
				var col:=U.col(card,2)
				U.label(col,"%02d 号畦　%s"%[int(bed.number),crop_label],14,U.CINNAMON,true)
				U.wrap(col,str(bed.reason),13,U.CINNAMON)
			"busy","missing":
				var card:=U.box(list,U.BLUSH,12,7,16)
				card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
				var col:=U.col(card,2)
				U.label(col,"%02d 号畦　%s"%[int(bed.number),crop_label],14,U.DANGER,true)
				U.wrap(col,str(bed.reason),13,U.DANGER)
			_:
				var card:=U.box(list,U.SOFT,12,7,16)
				card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
				U.label(card,"%02d 号畦　已是泥地大田"%int(bed.number),14,U.MUTED,false,true)
	U.wrap(right,"复用拆下木框作围栏，不返材料。保留作物、肥力、畦号、喷灌、铺装与排班，提交时复核现场。",13,U.MUTED)
	h.footer("保留田框",h.back,U.SOFT)
	retrofit_confirm_btn=h.footer("确认改造",_convert)
	_refresh_retrofit_ui(false)

func _set_retrofit_compare(mode:String) -> void:
	_retrofit_tap_undo.clear()
	retrofit_compare=mode
	_refresh_retrofit_ui(true)

func _select_all_retrofit(select_all:bool) -> void:
	_retrofit_tap_undo.clear()
	retrofit_selected=retrofit_plan_data.ready.duplicate() if select_all else []
	_refresh_retrofit_ui(true)

func _apply_retrofit_toggle(id:String) -> void:
	if id in retrofit_selected:retrofit_selected.erase(id)
	else:retrofit_selected.append(id)
	_retrofit_focus_id=id
	_refresh_retrofit_ui(true)

func _toggle_retrofit_bed(id:String) -> void:
	_retrofit_tap_undo.clear()
	_apply_retrofit_toggle(id)

func _on_retrofit_bed_picked(id:String) -> void:
	_retrofit_tap_undo={
		"selected":retrofit_selected.duplicate(),
		"focus":_retrofit_focus_id,
		"pos":retrofit_display.last_tap_pos if is_instance_valid(retrofit_display) else Vector2(-9999.,-9999.),
	}
	if id=="" or not _retrofit_beds_by_id.has(id):
		_retrofit_focus_id=""
		if is_instance_valid(retrofit_display):retrofit_display.mark("",0)
		retrofit_focus.text="点击沙盘田畦可切换或查看保留原因，拖动旋转，双击还原。"
		retrofit_focus.add_theme_color_override("font_color",U.MUTED)
		return
	_retrofit_focus_id=id
	var bed:Dictionary=_retrofit_beds_by_id[id]
	if bed.status=="ready":
		_apply_retrofit_toggle(id)
		return
	_update_retrofit_focus(bed)
	if is_instance_valid(retrofit_display):retrofit_display.mark(id,int(bed.number))

func _on_retrofit_view_reset(pos:Vector2) -> void:
	if not _retrofit_tap_undo.is_empty():
		var prev_pos:Vector2=_retrofit_tap_undo.get("pos",Vector2(-9999.,-9999.))
		if prev_pos.distance_to(pos)<=12.:
			retrofit_selected=_retrofit_tap_undo.selected.duplicate()
			_retrofit_focus_id=str(_retrofit_tap_undo.focus)
			_retrofit_tap_undo.clear()
			_refresh_retrofit_ui(true)
			return
	_retrofit_tap_undo.clear()

func _update_retrofit_focus(bed:Dictionary) -> void:
	var num:=int(bed.number)
	match bed.status:
		"ready":
			var on:bool=bed.id in retrofit_selected
			retrofit_focus.text="第 %d 号畦，%s。"%[num,"已选作泥地大田，拆下木框围栏" if on else "暂保留预制田框"]
			retrofit_focus.add_theme_color_override("font_color",U.TIDE if on else U.INK)
		"kept":
			retrofit_focus.text="第 %d 号畦，%s。"%[num,str(bed.reason).trim_suffix("。")]
			retrofit_focus.add_theme_color_override("font_color",U.CINNAMON)
		"busy","missing":
			retrofit_focus.text="第 %d 号畦，%s。"%[num,str(bed.reason).trim_suffix("。")]
			retrofit_focus.add_theme_color_override("font_color",U.DANGER)
		_:
			retrofit_focus.text="第 %d 号畦，已是泥地大田。"%num
			retrofit_focus.add_theme_color_override("font_color",U.MUTED)

func _refresh_retrofit_ui(preserve_view:bool) -> void:
	U.paint(_retrofit_compare_btns.current,U.TIDE if retrofit_compare=="current" else U.SOFT,14)
	U.paint(_retrofit_compare_btns.after,U.TIDE if retrofit_compare=="after" else U.SOFT,14)
	var overrides:={}
	if retrofit_compare=="after":
		for id:String in retrofit_selected:overrides[id]=true
	retrofit_display.show_group(h.land,group,overrides,preserve_view,true)
	if _retrofit_focus_id!="" and _retrofit_beds_by_id.has(_retrofit_focus_id):
		var focused:Dictionary=_retrofit_beds_by_id[_retrofit_focus_id]
		retrofit_display.mark(_retrofit_focus_id,int(focused.number))
		_update_retrofit_focus(focused)
	else:
		retrofit_display.mark("",0)
		retrofit_focus.text="点击沙盘田畦可切换或查看保留原因，拖动旋转，双击还原。"
		retrofit_focus.add_theme_color_override("font_color",U.MUTED)
	var earth_n:=0
	for id:String in retrofit_display.sites:
		if retrofit_display.sites[id].get("earth",false):earth_n+=1
	var frame_n:=retrofit_display.sites.size()-earth_n
	var view_name:="改后围栏" if retrofit_compare=="after" else "对比现场"
	retrofit_stats.text="%s　露地 %d 畦　预制 %d 畦"%[view_name,earth_n,frame_n]
	retrofit_summary.text="已选 %d / %d 畦改作大田"%[retrofit_selected.size(),retrofit_plan_data.ready.size()]
	for id:String in retrofit_bed_buttons:
		var bed:Dictionary=_retrofit_beds_by_id[id]
		var crop_label:String=C.name_of(bed.crop) if bed.crop!="" else "空畦"
		var on:bool=id in retrofit_selected
		var btn:Button=retrofit_bed_buttons[id]
		btn.text="%02d 号畦　%s　·　%s"%[int(bed.number),crop_label,"拆框围栏" if on else "保留预制"]
		U.paint(btn,U.MINT if on else U.SOFT,14,16)
	retrofit_confirm_btn.text="确认改造　%d 畦"%retrofit_selected.size()
	retrofit_confirm_btn.disabled=retrofit_selected.is_empty()

func _convert() -> void:
	var result:=t.retrofit_plots(group,retrofit_selected,retrofit_plan_data.get("stamp",{}))
	if h.handle(result,true):
		h.target_group=group
		var site:String=t.farm.members(group).front()
		await h.travel(h.land.content_zone(site),site)
		h.land.update_layout()
		var center:=Vector3.ZERO
		for id in t.farm.members(group):center+=h.land.pos(id)
		center/=t.farm.members(group).size()
		h.land.focus(center,14.1 if group=="garden" else 21.8)
		h._save_now()
	else:
		h.visit_ui("farmland",{"group":group,"step":"convert"},false)

func _order(packs:int) -> void:
	packs=clampi(packs,1,16)
	h.panel_page("订购泥土","现有 %d 点"%t.points,650,355)
	var line:=U.row(U.box(h.body,U.CUSTARD,12,7,20),15)
	line.add_child(h.miniatures.card("ui_loam",104,true))
	var details:=U.col(line,5,true)
	details.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	U.label(details,"一袋 %d 份　·　刚好填一畦"%C.FRAME_LOAM,17,U.CINNAMON,true)
	U.wrap(details,"泥土 %d → %d 份。还可以在矿道岔路取土，或开垦北原时带回一袋。"%[t.items.loam,t.items.loam+C.FRAME_LOAM*packs],14,U.INK)
	var row:=U.row(h.body,9)
	for count in [1,2,4,8,16]:
		U.grow(U.button(row,"%d 袋"%count,h.visit_ui.bind("farmland",{"step":"buy","group":group,"n":count},false),U.TIDE if count==packs else U.SOFT))
	var total:=C.SOIL_PRICE*packs
	h.paragraph("支出 %d 点，购买后还剩 %d 点。"%[total,t.points-total] if total<=t.points else "还差 %d 点，可以先去祭坛献祭。"%(total-t.points),U.TIDE if total<=t.points else U.DANGER)
	h.footer("返回",h.back,U.SOFT)
	h.footer("前往祭坛",h.visit_ui.bind("altar"),U.MINT)
	h.footer("确认订购　%d 点"%total,_buy.bind(packs)).disabled=t.points<total or t.eligible_teacher()!=""

func _buy(packs:int) -> void:
	if h.handle(t.order_loam(packs)):h.back()
