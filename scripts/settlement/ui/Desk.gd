extends CanvasLayer

signal title_requested
signal checkpoint
signal chime(key: String)

const Sim = preload("res://scripts/sim/LifeSimEngine.gd")
const World = preload("res://scripts/settlement/view/Grounds.gd")
var game: Sim
var world: World
var speed := 1.0
var seed_key := "wheat"
var mode := ""
var root: Control
var normal: Control
var shade: ColorRect
var store: Button
var wish_button: Button
var work_button: Button
var stage_label: Label
var clock: Button
var weather: Button
var fast: Button
var badge: Label
var tip: Label
var _drag := false
var _tap := ""
var _hover := ""
var _ui_sig := ""
var miniatures:=preload("res://scripts/settlement/ui/Miniatures.gd").new()

## Controls at the edge of the world stay in place. A menu is an explicit
## simulation pause, while the world camera and characters keep animating.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Board=preload("res://scripts/settlement/SiteBoard.gd")
const School=preload("res://scripts/settlement/School.gd")
const Fields=preload("res://scripts/settlement/Fields.gd")
const Reader=preload("res://scripts/settlement/ui/StoryReader.gd")
const ProfileBook=preload("res://scripts/settlement/SaveShelf.gd")
const Town=preload("res://scripts/settlement/Town.gd")
var portraits:=preload("res://scripts/settlement/ui/Portraits.gd").new()
var t:Town
var land
var reader:Reader
var banter:=preload("res://scripts/settlement/ui/StreetTalk.gd").new()
var pause_panel:ColorRect
var notices:PanelContainer
var notice_label:Label
var notice_timer:=0.
var dirty:=false
var delay_save:=0.
var last_save:=-99.
var saved_at:Label
var elapsed:=0.
var modal_panel:PanelContainer
var content:VBoxContainer
var title_area:HBoxContainer
var body:VBoxContainer
var buttons:HBoxContainer
var scroll_area:ScrollContainer
var tabs:HBoxContainer
var side_panel:Control
const Steps=preload("res://scripts/settlement/FirstSteps.gd")
var star:=preload("res://scripts/settlement/view/MorningStar.gd").new()
var duty_button:Button
var invitation_strip:HBoxContainer
var invite_button:Button
var goal_button:Button
var goal_info:Label
var group_text:Label
var objective:PanelContainer
var place_button:Button
var account_button:Button
var step_button:Button
var mute_button:Button
var seed_button:Button
var page_keys:Callable
var atlas:=preload("res://scripts/settlement/ui/Atlas.gd").new()
var chapter:=preload("res://scripts/settlement/ui/Chapter.gd").new()
var satchel:=preload("res://scripts/settlement/ui/Satchel.gd").new()
const RequestPin=preload("res://scripts/settlement/ui/RequestPin.gd")
var pinned:=RequestPin.new()
var river:=preload("res://scripts/settlement/ui/RiverHUD.gd").new()
var active_tool:Button
var toasts:Array=[]
var offers_key:Button
var meal_button:Button
var message_badge:Button
var hovers:PanelContainer
var hover_words:Label
var overlay:Control
var context:Control
var selection_label:Label
var alert_button:Button
var alerts:Control
var history:Array=[]
var here:Dictionary={}
var current_plot:=""
var target_group:="garden"
var action_kind:="smart"
var night_menu:=false
var _last_tip:=""
var _measured:=""
var _walk_keys:=Vector2.ZERO
var _start_drag:=Vector2.ZERO
var _last_click:=Vector2.ZERO
var _stage_return:=false
var _ignored:=false
var _deferred_view:=""
var _silence:=false
var _controller
var _active_menu_pages:Dictionary={}
var _save_needed:=""
var _pause_for_story:=false
var _return_story_tab:=-1
var _studio:=false
var _open_advice:=false
var _pause_after_input:=false
var _last_clock:=-1
var _message_key:=""
var _cursor:=""
var _tool_held:=false
var _display_mode:=""
var next_summary:=false
var _reauthor_day:=false
var _hover_build:=false
var _scene_task:=false
var _busy:=false

func _preview(asset: String, px: int) -> TextureRect:
	return miniatures.card(asset,px)

func setup(sim:Sim,scene:World) -> void:
	game=sim
	world=scene
	t=game.township
	land=scene
	star.setup(land)
	add_child(miniatures)
	add_child(portraits)
	portraits.setup(land)
	seed_key=t.farm.selected
	root=U.full(self)
	root.theme=U.theme()
	U.reduced=land.display.less_motion()
	normal=U.full(root)
	river.attach(self)
	normal.add_child(banter)
	banter.setup(self)
	overlay=U.full(root)
	context=U.full(root)
	hovers=U.box(root,U.GLASS,14,9,18,Color(1,1,1,.3),4)
	hovers.mouse_filter=Control.MOUSE_FILTER_IGNORE
	hover_words=U.label(hovers,"",14,U.PAPER)
	hovers.hide()
	shade=U.full(root,U.DIM)
	shade.mouse_filter=Control.MOUSE_FILTER_STOP
	shade.gui_input.connect(_outside)
	shade.hide()
	reader=Reader.new()
	root.add_child(reader)
	reader.setup(t,land,portraits,miniatures)
	reader.save_point.connect(_save_now)
	reader.completed.connect(_story_ended)
	reader.sound.connect(_tone)
	notices=U.box(root,U.GLASS,20,10,24,Color(1,1,1,.36),6)
	notice_label=U.label(notices,"",16,U.CLOUD,true)
	notices.mouse_filter=Control.MOUSE_FILTER_IGNORE
	notices.hide()
	t.notice.connect(_notice)
	t.changed.connect(_settled)
	root.resized.connect(_on_size)
	speed=0.0
	refresh()
	if not t.book.current.is_empty() or not t.book.unread.is_empty():
		if t.book.current.get("props",{}).get("journal_only",false):
			_return_story_tab=4 if t.book.Week.channel(t.book.current)=="side" else 0
		read_event()
	elif not t.mine.is_empty():place_area("mine")
	elif t.sea.away():place_area("island" if t.sea.landed() else "aboard")
	elif t.first_bell or t.day>1:toast(C.date(t.day)+"   已暂停，空格继续")



func _tone(effect:="soft_click") -> void:
	chime.emit(effect)



func _open_invitation() -> void:
	var offer:=t.club.invitation(t)
	if offer:visit_ui("club",offer)
	else:visit_ui("club")

func _decline_invitation() -> void:
	handle(t.club.quiet(t))



func _on_size() -> void:
	if is_instance_valid(modal_panel) and shade.visible:_measure_panel()
	if is_instance_valid(notices) and notices.visible:_set_note()

func _set_note() -> void:
	var width:=minf(root.size.x-72.,maxf(205.,notice_label.get_minimum_size().x+39))
	var y:=6. if shade.visible else 63.
	if mode in ["map","build"]:y=85.
	U.place(notices,.5,.0,-width*.5,y,width,43)

func toast(message:String) -> void:
	_notice(message,false)

func _notice(message:String,warning:=false) -> void:
	if message=="":return
	if reader.visible:return
	notice_label.text=message.left(68)
	notice_label.add_theme_color_override("font_color",U.SUN if warning else U.CLOUD)
	notices.show()
	notice_timer=3.71 if warning else 2.77
	_set_note()
	U.appear(notices,.139)

func _save_now() -> void:
	dirty=false
	delay_save=0.
	last_save=elapsed
	checkpoint.emit()

func did_save(success:bool) -> void:
	var line:="已保存到本机   "+C.date(t.day)+" "+C.clock(t.minute)
	if not success:
		line="保存失败，请检查磁盘空间和写入权限。"
		dirty=true
		delay_save=10.
		_notice(line,true)
	if is_instance_valid(saved_at):
		saved_at.text=line
		saved_at.add_theme_color_override("font_color",U.IRIS if success else U.DANGER)

func _settled(kind:String,info:Dictionary) -> void:
	dirty=true
	delay_save=.54
	_measured=""
	if kind in ["dawn","sail","land","return","homecoming","enter_mine","mine_return","day"]:
		if kind=="dawn":
			if t.pause_at_dawn:speed=0.
			next_summary=true
		if kind=="sail" and t.sea.away():_deferred_view="aboard"
		if kind=="land" and t.sea.away():_deferred_view="island"
		if kind=="return" and t.sea.away():_deferred_view="aboard"
		if kind=="homecoming" and land.zone in ["island","aboard","map"]:_deferred_view="home"
		if kind in ["sail","land","return","homecoming"]:speed=0.
		if kind=="enter_mine":_deferred_view="mine"
		if kind=="mine_return":_deferred_view="home"
	match kind:
		"offered":_tone("crystal")
		"built","renovate","decorate","move":_tone("carpentry")
		"homecoming","sail":_tone("homeward")
		"meal","dish","preserves":_tone("supper")
		"exam","commission","study","schedule","batch_order":_tone("stamp")
		"enter_mine","mine_work":_tone("chisel")
		"spray","water":_tone("watering")
		"outing","visit","select","furniture","rotation":_tone("journal")
		"club","diploma":_tone("encore")
		"parcel":_tone("journal")
		"manual":_tone({"sow":"handful","fertilize":"soil_step","water":"watering","harvest":"reap"}.get(info.get("job",""),"soft_click"))
		"shift_done":
			for task:Dictionary in t.staff.work_log.slice(-t.staff.roster.size()):
				if task.day==t.day and task.half==info.get("half",-1) and task.job in ["smelt_i","smelt_c","can"]:
					_tone("kiln")
					break
	if kind in ["clock","manual","exam","shift_done","dawn","built","homecoming","offered","commission","day"]:_pause_for_story=true

func _story_ended(review:bool) -> void:
	mode=""
	normal.visible=land.zone in ["home","north"]
	overlay.show()
	context.show()
	_measured=""
	_area_buttons()
	var tab:=_return_story_tab
	_return_story_tab=-1
	if tab>=0:visit_ui("history",{"tab":tab})
	elif review:visit_ui("history")
	elif not t.book.unread.is_empty():read_event()
	elif not t.first_bell and t.day==1 and t.harvests==0 and not t.flags.get("legacy",false):
		land.focus_id("plot0",10.447)
		speed=0.
		toast("点金黄色的麦穗收获　·　右键拖动画面")
	refresh()

func open_alert() -> void:
	if t.staff.strike or t.papers or t.staff.requests or t.book.unread:
		visit_ui("updates")
	elif t.book.pending_main:
		read_event(t.book.pending_main.front())

func read_from_journal(id:String,tab:int) -> void:
	_return_story_tab=tab
	read_event(id)
	if not reader.visible:_return_story_tab=-1

func read_event(id:="") -> void:
	close()
	mode="story"
	normal.hide()
	overlay.hide()
	context.hide()
	notices.hide()
	hovers.hide()
	if not reader.present(id):
		mode=""
		normal.visible=land.zone in ["home","north"]
		overlay.show()
		context.show()

func refresh() -> void:
	if t==null:return
	var uid:="%d-%d-%d-%d-%s-%s-%s-%s-%s"%[t.day,int(t.minute),t.rev,t.farm.rev,speed,t.farm.selected,action_kind,land.zone,mode]
	if _measured==uid:return
	_measured=uid
	river.update()
	var mission:=t.tasks.goal(t)
	var tip:=Steps.advice(t) if t.guided else {}
	stage_label.text="今日记事"
	var title_text:String=mission[0]
	goal_button.text=title_text+"   ›"
	goal_info.text=mission[1]
	duty_button.visible=not tip.is_empty()
	if not tip.is_empty():
		var start:bool=t.day==1 and t.minute<840 and t.staff.workers_in(t.day).is_empty()
		goal_button.text=tip.title+"   ›"
		goal_info.text=tip.text
		stage_label.text="河湾值日簿    %d / 5"%Steps.completed(t)
		duty_button.text=("开工前 · 看轮值建议" if not t.first_bell else "给下午安排值日") if start else "今日安排　·　查看值日簿"
		U.paint(duty_button,U.SUN if start else U.MINT,14)
	var task:=t.Terms.pending(t)
	if task!="":
		var sample:Dictionary=t.Terms.LIST[task]
		stage_label.text="四季选章　/　"+sample.title
		goal_button.text=sample.goal+"　›"
		goal_info.text="点击查看玩法，或收起提示。"
		duty_button.hide()
		tip={}
	var request:=pinned.get_request(t)
	if request:
		stage_label.text="已置顶　·　"+RequestPin.when(request,t,true)
		goal_button.text=request.title+"   ›"
		goal_info.text=RequestPin.detail(request,t)
		duty_button.show()
		duty_button.text="取消置顶"
		U.paint(duty_button,U.MINT,14)
		tip={}
	goal_button.tooltip_text=goal_button.text.trim_suffix("   ›")
	var offer:=t.club.invitation(t)
	invitation_strip.visible=not offer.is_empty()
	if offer:
		invite_button.text=C.name_of(offer.leader)+"约你玩"+t.club.NIGHTS[offer.activity][0]+"　›"
		invite_button.tooltip_text="放学活动   U　·　21:20 前可以开桌"
	star.point(tip.get("spot","") if mode=="" and not reader.visible and not river.lens.active else "")
	var updated:int=t.staff.requests.size()+t.papers.size()
	alert_button.visible=updated>0 or not t.staff.strike.is_empty() or not t.book.unread.is_empty()
	alert_button.text="长桌会议" if not t.staff.strike.is_empty() else ("批阅试卷" if not t.papers.is_empty() else ("新剧情" if not t.book.unread.is_empty() else "换班请求  %d"%updated))
	if not alert_button.visible and not t.book.pending_main.is_empty():
		alert_button.visible=true
		alert_button.text=t.book.Week.UI.main_tab+"  "+t.book.Week.UI.new_badge+"  ›"
		alert_button.tooltip_text=t.book.Week.UI.journal_hint
	else:alert_button.tooltip_text=""
	var needed:=0
	for plot:Dictionary in t.farm.plots.values():
		if not plot.locked and not plot.ready and plot.crop!="" and not plot.wet and not plot.prewater:needed+=1
	var r:=t.farm.ready_count()
	var status:="成熟 %d    ·    缺水 %d    ·    "%[r,needed]
	if t.minute>=1080:status="成熟 %d    ·    已过收工时间    ·    "%r
	var short:="晚餐 %d / %d 锅"%[t.pots,t.required_meals()] if t.achieved("kitchen") else "点一畦作业，批量耕作请排班"
	if t.minute>=1320:short="休息到明早"
	group_text.text=status+short
	if t.day==1 and not t.first_bell:group_text.text="8 点的第一班还没开始    ·    点「班表」安排同学"
	if land.zone=="north":
		var local_ready:=0
		var local_dry:=0
		for p:Dictionary in t.farm.plots.values():
			if not p.group.begins_with("n") or p.locked:continue
			local_ready+=int(p.ready)
			local_dry+=int(not p.ready and p.crop!="" and not p.wet and not p.prewater)
		group_text.text="北原   ·   已开垦 %d / 24   ·   成熟 %d 畦   ·   缺水 %d 畦"%[t.layout.clearings.size(),local_ready,local_dry]

func _reset_camera() -> void:
	land.overview()

func _change_speed() -> void:
	speed=1. if speed==0. else 0.
	refresh()

func _next_time() -> void:
	advance_to(t.next_bell())

func advance_to(at:int) -> void:
	close()
	speed=0.
	handle(t.skip_to(at),false,false)
	refresh()

func handle(result:Dictionary,dismiss:=false,show_feedback:=true) -> bool:
	if not result.get("ok",false):
		_notice(result.get("message","当前不能这样做"),true)
		return false
	if dismiss:close()
	if show_feedback and result.get("message","")!="":toast(result.message)
	dirty=true
	delay_save=.46
	_measured=""
	refresh()
	return true

func visit_ui(which:String,args:Dictionary={},push:=true) -> void:
	if reader.visible:return
	# Student dossiers and companion mode can reopen a shift by its row.
	# Paired lectures and dated orders have dedicated cancellation rules.
	if which=="shift" and args.has_all(["id","day","half"]):
		var linked:=t.staff.entry(args.id,args.day,args.half)
		if linked.get("job","") in t.lessons.ROLES:
			which="lessons"
			args={"skill":linked.target,"tab":1}
		elif linked.get("job","")=="packing":
			which="orders"
			args={"day":linked.day}
	if push and not here.is_empty() and shade.visible and (here.page!=which or here.args!=args):
		var previous:=here.duplicate(true)
		if is_instance_valid(scroll_area):previous.scroll=scroll_area.scroll_vertical
		history.append(previous)
		if history.size()>11:history.pop_front()
	atlas.leave()
	here={"page":which,"args":args.duplicate(true)}
	mode=which
	hovers.hide()
	normal.hide()
	context.hide()
	overlay.hide()
	shade.show()
	if notices.visible:_set_note()
	_drag=false
	_tap=""
	U.remove_all(shade)
	shade.color=U.DIM
	page_keys=Callable()
	modal_panel=null
	scroll_area=null
	if which=="satchel":satchel.open(self,here.args)
	else:make_page(which,here.args)
	if is_instance_valid(modal_panel):U.appear(modal_panel,.131)
	_measured=""
	_tone()

func make_page(_which:String,_args:Dictionary) -> void:
	pass

func redraw(keep_scroll:=true) -> void:
	if here.is_empty():return
	var position:=scroll_area.scroll_vertical if is_instance_valid(scroll_area) and keep_scroll else 0
	visit_ui(here.page,here.args,false)
	if position>0 and is_instance_valid(scroll_area):scroll_area.set_deferred("scroll_vertical",position)

func back() -> void:
	if history.is_empty():close();return
	var record:Dictionary=history.pop_back()
	visit_ui(record.page,record.args,false)
	if record.get("scroll",0)>0 and is_instance_valid(scroll_area):scroll_area.set_deferred("scroll_vertical",record.scroll)

func _outside(event:InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:back()

func close() -> void:
	atlas.leave()
	mode=""
	page_keys=Callable()
	here.clear()
	history.clear()
	U.remove_all(shade)
	modal_panel=null
	shade.hide()
	if notices.visible:_set_note()
	normal.visible=land.zone in ["home","north"]
	overlay.show()
	context.show()
	_clear_hover()
	_drag=false
	_tap=""
	_measured=""
	refresh()

func _measure_panel() -> void:
	if not is_instance_valid(modal_panel):return
	var dims:Vector2=modal_panel.get_meta("dims")
	if modal_panel.get_meta("dock","")=="panorama":
		modal_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		return
	if modal_panel.get_meta("dock","")=="tray":
		U.place(modal_panel,.5,1.,-dims.x*.5,-dims.y-34.,dims.x,dims.y)
		return
	if modal_panel.get_meta("dock","")=="pocket":
		var height:=minf(root.size.y-64.,dims.y)
		U.place(modal_panel,.0,.5,54,-height*.5,dims.x,height)
		return
	var wide:=minf(root.size.x-56,dims.x)
	var tall:=minf(root.size.y-74,dims.y)
	U.place(modal_panel,.5,.5,-wide*.5,-tall*.5,wide,tall)

func panel_page(title_txt:String,sub_txt:="",width:=800,height:=638) -> void:
	chapter.start(self,title_txt,sub_txt,width,height)

func tab(title_txt:String,action:Callable,on:=false) -> Button:
	return chapter.tab(self,title_txt,action,on)

func footer(title_txt:String,action:Callable,fill:=U.IRIS,width:=0) -> Button:
	return chapter.action(self,title_txt,action,fill,width)

func block(parent:Node,color:=U.SOFT,x:=14,y:=11) -> VBoxContainer:
	var card:=U.box(parent,color,x,y,20)
	return U.col(card,7)

func inline_item(parent:Node,title_txt:String,subtitle:String,icon:="",color:=U.SOFT,size:=61) -> HBoxContainer:
	return chapter.item(self,parent,title_txt,subtitle,icon,color,size)

func section(txt:String,parent:Node=null) -> Label:
	return U.label(body if parent==null else parent,txt,18,chapter.color,true)

func paragraph(txt:String,color:=U.MUTED,parent:Node=null) -> Label:
	return U.wrap(body if parent==null else parent,txt,15,color)

func _duty_or_unpin() -> void:
	if pinned.get_request(t):
		pinned.clear()
		_measured=""
		refresh()
	else:visit_ui("duty")

func _follow(ignore_pin:=false) -> void:
	if not ignore_pin and pinned.get_request(t):
		visit_ui("request",{"code":pinned.code})
		return
	if t.Terms.pending(t)!="":visit_ui("term");return
	if t.guided and Steps.available(t):
		follow_advice()
		return
	_original_goal()

func follow_advice() -> void:
	var hint:=Steps.advice(t)
	if hint.is_empty():_original_goal();return
	speed=0.
	match hint.action:
		"bell":advance_to(hint.args.at)
		"build_at":
			var id:String=hint.args.id
			_controller=preload("res://scripts/settlement/ui/Planning.gd").new()
			_controller.enter(self,"build",id,t.layout.candidate(id))
		"field_action":
			if hint.spot in t.farm.plots:
				target_group=t.farm.plots[hint.spot].group
				current_plot=hint.spot
				if hint.spot in t.layout.pieces:
					var zone:String=t.layout.pieces[hint.spot].zone
					if zone!=land.zone:place_area(zone,hint.spot)
					else:land.focus_id(hint.spot,10.887)
			visit_ui("field",{"id":hint.spot,"suggestion":hint.args})
		_:visit_ui(hint.action,hint.args)

func _original_goal() -> void:
	var goal:=t.tasks.goal(t)
	var key:String=goal[2]
	if key=="field":
		var wanted:=""
		for group in ["harvest","water","sow"]:
			for id in t.farm.plots:
				if t.farm.suggested(t,id)==group:
					wanted=id
					break
			if wanted!="":break
		if wanted=="":visit_ui("field");return
		current_plot=wanted
		if wanted.begins_with("glass"):visit_ui("field",{"id":wanted});return
		land.focus_id(wanted)
		toast(t.farm.field_name(wanted)+"　"+_hint(wanted))
	elif key=="kitchen" and not t.achieved("kitchen"):visit_ui("build",{"focus":"kitchen"})
	elif key=="exam" and not t.papers.is_empty():visit_ui("exam",{"id":t.papers.keys()[0]})
	else:visit_ui(key)

# Transitions on explicit travel only. Planning and placement tools need
# their temporary camera and zone synchronously during validation.
func travel(zone:String,target:="") -> void:
	if _scene_task:return
	var blocked:bool=(not t.mine.is_empty() and zone!="mine") or (t.sea.away() and zone not in ["aboard","island"]) or (zone=="north" and not t.achieved("well") and not "loan" in t.farm.plots)
	if blocked or (zone==land.zone and zone!="map") or DisplayServer.get_name()=="headless":
		place_area(zone,target)
		return
	_scene_task=true
	var passage=get_node("/root/ResidentShelf").passage
	await passage.cover()
	place_area(zone,target)
	await get_tree().process_frame
	await passage.reveal()
	_scene_task=false

func place_area(zone:String,target:="") -> void:
	close()
	if not t.mine.is_empty() and zone!="mine":_notice("先把矿车开回去",true);return
	if t.sea.away() and zone not in ["aboard","island"]:_notice("等小船回到码头才能上岸",true);return
	if zone=="north" and not t.achieved("well") and not "loan" in t.farm.plots:
		_notice("修好引水井，才有通向北原的大路",true);return
	if zone!=land.zone or zone=="map":land.switch_zone(zone,target)
	elif target!="" and zone in ["home","north"]:land.focus_id(target)
	elif zone in ["home","north"]:land.overview()
	_area_buttons()
	refresh()

func classroom(subject:String,review:bool) -> void:
	if _controller!=null or reader.visible:return
	_controller=preload("res://scripts/settlement/ui/ClassVisit.gd").new()
	_controller.enter(self,subject,review)

func club_table(kind:String,activity:String,party:Array,corner:="",who:="") -> void:
	if _controller!=null or reader.visible:return
	_controller=preload("res://scripts/settlement/ui/ClubEvening.gd").new()
	_controller.enter(self,kind,activity,party,corner,who)

func accompany(id:="") -> void:
	if _controller!=null or reader.visible:return
	_controller=preload("res://scripts/settlement/ui/Companion.gd").new()
	_controller.enter(self,id)

func take_portrait(which:="town",id:="") -> void:
	if _controller!=null or reader.visible:return
	_controller=preload("res://scripts/settlement/ui/CameraClub.gd").new()
	_controller.enter(self,which,id)

func show_road(group:="",order:Dictionary={}) -> void:
	_controller=preload("res://scripts/settlement/ui/Lanes.gd").new()
	_controller.enter(self,group,order)

func _area_buttons() -> void:
	U.remove_all(overlay)
	if river.lens.active:return
	if land.zone=="north":
		var row:=U.row(U.box(overlay,U.PAPER,7,7,14,U.LINE,6),5)
		U.place(row.get_parent(),1.,.5,-154,-75 if t.active("shed") else -45,132,144 if t.active("shed") else 98)
		var column:=U.col(row,6,true)
		U.button(column,"北原图册",visit_ui.bind("north"),U.IRIS,0,40,15)
		if t.active("shed"):U.button(column,"车道预览",show_road,U.MINT,0,40,15)
		U.button(column,"返回河湾",travel.bind("home"),U.SOFT,0,40,15)

func _clear_hover() -> void:
	_hover=""
	_last_tip=""
	hovers.hide()
	land.hover("")

func _street_pick(screen:Vector2) -> String:
	if action_kind in ["smart","look"]:return land.pick_street(screen)
	return land.pick(screen)

func _hint(id:String) -> String:
	if river.lens.active and not id in t.farm.plots:return ""
	if id=="activity_stand":
		var offer:=t.club.invitation(t)
		if offer:return C.name_of(offer.leader)+"的邀请 · "+t.club.NIGHTS[offer.activity][0]
		return "放学活动室  ·  18:00 至 21:20   U"
	if id in t.orchard.trees:
		var p:Dictionary=t.orchard.trees[id]
		return C.name_of(C.FRUIT[p.crop].tree)+"　·　"+t.orchard.status(p,t.day)
	if id in t.farm.plots:
		var field:Dictionary=t.farm.plots[id]
		if field.locked:return "建谷仓后开放"
		if t.staff.field_locked(id):return "同学正在照料"
		var job:=_operation(id)
		var plant:String=C.name_of(field.crop) if field.crop!="" else "空地"
		if field.ready:plant+=" · 成熟"
		elif field.trial>0 and field.wet:plant+=" · %d 分钟后熟"%ceili(field.trial)
		elif field.crop!="":plant+=" · %d/%d 天"%[field.age,field.days]
		var moisture:="预浇" if field.prewater else ("湿润" if field.wet else "干燥")
		var next:String={"sow":"播"+C.name_of(t.farm.selected),"water":"浇水","harvest":"收获","fertilize":"堆肥","inspect":"查看"}.get(job,"查看")
		if job=="calendar":next="种植历 · 播"+C.name_of(t.rotation.next_seed(t,id))
		elif job=="inspect" and field.crop=="" and field.group in t.rotation.plans:next=t.rotation.explain(t,id)
		return plant+"  ·  "+moisture+"     "+next
	if id in t.staff.roster:
		var o:=t.staff.active_job(id)
		return C.name_of(id)+"  ·  "+School.job_name(o.get("job","rest"))
	if id in t.layout.pieces:
		if id in t.projects:return t.projects[id].name+"  ·  在建，余 %d 人班"%t.projects[id].remaining
		var kind:String=t.layout.pieces[id].kind
		if kind in ["tile","fence"] and not action_kind in ["edit","look"]:return ""
		if id in C.PROJECTS and kind!=id:return C.name_of(kind)+"  ›  升级为"+C.name_of(id)
		return C.name_of(kind)
	if id.begins_with("lot/"):return Board.lot_name(int(id.substr(4)))+"  ·  查看土质"
	return ""

func _operation(id:String) -> String:
	if river.lens.active:return "inspect"
	if action_kind=="smart":return t.smart_for(id)
	if action_kind in ["edit","look"]:return "inspect"
	return action_kind

func greenhouse() -> void:
	_controller=preload("res://scripts/settlement/ui/Hothouse.gd").new()
	_controller.enter(self)

func _click(id:String) -> void:
	if id=="":return
	if id=="activity_stand":_open_invitation();return
	if action_kind=="edit" and not river.lens.active and id in t.layout.pieces:
		visit_ui("property",{"id":id})
		return
	if id in t.farm.plots:
		current_plot=id
		target_group=t.farm.plots[id].group
		var operation:=_operation(id)
		if operation in ["locked","inspect"] or action_kind=="look":
			visit_ui("field",{"id":id})
			return
		handle(t.manual_one(id,operation))
		return
	if id in t.orchard.trees:
		if action_kind in ["water","harvest"]:handle(t.orchard.manual(t,id,action_kind))
		else:visit_tree(id)
		return
	if id in t.staff.roster:visit_ui("student",{"id":id});return
	if id.begins_with("lot/"):visit_ui("lot",{"lot":int(id.substr(4))});return
	if id=="altar":visit_ui("altar");return
	if id=="bridge":visit_ui("map");return
	if id not in t.layout.pieces:return
	if id=="glasshouse" and t.active(id):greenhouse()
	elif id in C.STATIONS and t.active(id):visit_ui("districts",{"id":id})
	elif id=="market_hall" and t.active(id):visit_ui("market")
	elif id=="fruit_house" and t.active(id):visit_ui("preserves")
	elif id=="kitchen" and t.active(id):visit_ui("kitchen")
	elif id in t.projects:visit_ui("projects",{"focus":id})
	elif id in C.PROJECTS and not t.active(id):visit_ui("build",{"focus":id})
	else:visit_ui("property",{"id":id})

func _tip(msg:String,at:Vector2) -> void:
	if msg=="":hovers.hide();return
	if hover_words.text!=msg:
		hover_words.text=msg
		hovers.reset_size()
	var w:=hover_words.get_minimum_size().x+29.
	hovers.position=Vector2(clampf(at.x-w*.5,14,root.size.x-w-14.),maxf(13.,at.y-62.))
	hovers.show()

func _release_mouse(at:Vector2) -> void:
	if not _tap.is_empty():
		if _last_click.distance_to(at)<6. and _tap==_street_pick(at):_click(_tap)
	elif action_kind=="edit" and not river.lens.active and _last_click.distance_to(at)<6. and _street_pick(at)=="" and land.zone in ["home","north"]:
		var cell:=Board.cell(land.ground(at,0.0))
		if t.layout.open_zone(land.zone,cell):
			var district:=Board.home_district(cell) if land.zone=="home" else "n"+str(Board.at_lot(cell))
			visit_ui("farmland",{"group":district,"at":cell})
	_tap=""
	if land.has_method("highlight"):land.highlight([])
	_clear_hover()

func _input(e:InputEvent) -> void:
	if _controller!=null and _controller.has_method("capture_ruler") and _controller.capture_ruler(e):
		get_viewport().set_input_as_handled()
		return
	if not e is InputEventKey or not e.pressed or e.echo or not is_instance_valid(reader) or reader.visible or _controller!=null:return
	if shade.visible and page_keys.is_valid() and page_keys.call(e.keycode):
		get_viewport().set_input_as_handled()
		return
	if mode=="satchel" and satchel.key(e.keycode):
		get_viewport().set_input_as_handled()
		return
	if e.keycode==KEY_TAB and not e.shift_pressed and mode=="" and normal.visible:
		visit_ui("satchel")
		get_viewport().set_input_as_handled()

func _unhandled_input(e:InputEvent) -> void:
	if reader==null or reader.visible:return
	if _controller!=null:
		_controller.event(e)
		return
	if e is InputEventKey and e.pressed and not e.echo:
		if mode!="":
			if e.keycode==KEY_ESCAPE:back()
			else:return
		else:
			match e.keycode:
				KEY_ESCAPE:
					if river.lens.active:river.lens.stop()
					else:visit_ui("options")
				KEY_6:river.lens.toggle()
				KEY_SPACE:_change_speed()
				KEY_F1:visit_ui("help")
				KEY_F2:visit_ui("recruit")
				KEY_U:visit_ui("club")
				KEY_I:visit_ui("lessons")
				KEY_C:visit_ui("rotation",{"group":target_group,"tab":2 if target_group in t.rotation.plans else 0})
				KEY_Y:accompany()
				KEY_P:take_portrait()
				KEY_N:visit_ui("districts")
				KEY_K:visit_ui("office")
				KEY_O:visit_ui("grove")
				KEY_V:visit_ui("market")
				KEY_B:visit_ui("build")
				KEY_F3:visit_ui("city")
				KEY_T:visit_ui("staff")
				KEY_M:visit_ui("map")
				KEY_F:visit_ui("altar")
				KEY_H:visit_ui("tasks")
				KEY_G:visit_ui("pupils")
				KEY_L:visit_ui("ledger")
				KEY_J:visit_ui("history")
				KEY_X:_next_time()
				KEY_R:_reset_camera()
				KEY_1,KEY_2,KEY_3,KEY_4,KEY_5:
					river.lens.stop()
					if notices.visible and (notice_label.text.begins_with("工具 · ") or notice_label.text.begins_with("选好") or notice_label.text.begins_with("改播")):notices.hide()
					var which:int=e.keycode-KEY_1
					action_kind=river.QUICK[which]
					refresh()
				_:return
		get_viewport().set_input_as_handled()
	elif mode=="" and e is InputEventMouseButton:
		match e.button_index:
			MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE:
				_drag=e.pressed
				if _drag:_start_drag=e.position
				elif e.button_index==MOUSE_BUTTON_RIGHT and e.position.distance_to(_start_drag)<6.:
					var id:String=land.pick(e.position)
					if id in t.farm.plots:visit_ui("field",{"id":id})
					elif id in t.layout.pieces:visit_ui("property",{"id":id})
			MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP:
				if e.pressed:land.zoom(-1.26 if e.button_index==MOUSE_BUTTON_WHEEL_UP else 1.26)
			MOUSE_BUTTON_LEFT:
				if e.pressed:_tap=_street_pick(e.position);_last_click=e.position
				else:_release_mouse(e.position)
		get_viewport().set_input_as_handled()
	elif mode=="" and e is InputEventMouseMotion:
		if _drag and (e.button_mask & (MOUSE_BUTTON_MASK_RIGHT|MOUSE_BUTTON_MASK_MIDDLE)):
			land.pan(-e.relative*land.camera.size/maxf(root.size.y,1))
			_clear_hover()
		elif not _tap.is_empty() and e.button_mask&MOUSE_BUTTON_MASK_LEFT:
			if _last_click.distance_to(e.position)>=6.:_tap=""
			_clear_hover()
		else:_drag=false
	elif mode=="" and e is InputEventMagnifyGesture:
		land.zoom((1.-e.factor)*13.0)

func open_stalls(i:=-1) -> void:
	if _controller!=null or reader.visible:return
	if not t.achieved("kitchen") or t.eligible_teacher()!="" or not land.zone in ["home","north"]:
		toast("先修好食堂，再从河湾或北原进入集市。")
		return
	_controller=preload("res://scripts/settlement/ui/TradingDay.gd").new()
	_controller.enter(self,i)

func visit_tree(id:String) -> void:
	if _controller!=null or reader.visible:return
	if not id in t.orchard.trees or not id in t.layout.pieces:return
	if not land.zone in ["home","north"] or t.eligible_teacher()!="":
		toast("回到镇上再去果园。")
		return
	_controller=preload("res://scripts/settlement/ui/TreeWalk.gd").new()
	_controller.enter(self,id)

func chart_room() -> void:
	if _controller!=null or reader.visible:return
	if not t.active("hall"):
		toast("先建好会堂，才能进海图室。")
		return
	if not land.zone in ["home","north"] or t.eligible_teacher()!="":
		toast("回到河湾或北原后，再进海图室。")
		return
	_controller=preload("res://scripts/settlement/ui/ChartDesk.gd").new()
	_controller.enter(self)

func tick(delta:float) -> void:
	elapsed+=delta
	if mode=="map":atlas.project()
	if mode in ["lanes","cooktop","camera","chart_room","follow","club_table"] and _controller!=null:_controller.tick(delta)
	elif _controller!=null and _controller.has_method("road_update"):_controller.road_update()
	river.lens.project()
	banter.refresh()
	if not reader.visible and not _deferred_view.is_empty():
		var zone:=_deferred_view
		_deferred_view=""
		travel(zone)
	if _scene_task:return
	if not reader.visible and mode=="" and _pause_for_story:
		_pause_for_story=false
		if not t.book.unread.is_empty():read_event()
	if mode=="" and next_summary and t.pause_at_dawn and land.zone in ["home","north"]:
		next_summary=false
		visit_ui("morning")
	if mode=="" and not reader.visible and land.zone in ["home","north"]:
		if _tap!="" and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):_tap=""
		if _drag and not (Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE)):_drag=false
		if not _drag and _tap.is_empty():
			if get_viewport().gui_get_hovered_control()==null and root.get_local_mouse_position().x>2.:
				var mouse:=root.get_local_mouse_position()
				_hover=_street_pick(mouse)
				land.hover(_hover)
				_tip(_hint(_hover),mouse)
			else:_clear_hover()
		var by:=Input.get_vector("ui_left","ui_right","ui_up","ui_down")
		if Input.is_key_pressed(KEY_A):by.x-=1
		if Input.is_key_pressed(KEY_D):by.x+=1
		if Input.is_key_pressed(KEY_W):by.y-=1
		if Input.is_key_pressed(KEY_S):by.y+=1
		if by.length_squared()>.01:land.pan(by*delta*land.camera.size*.58)
		if Input.is_key_pressed(KEY_Q):land._aim_yaw-=delta*.84
		if Input.is_key_pressed(KEY_E):land._aim_yaw+=delta*.84
		if Input.is_key_pressed(KEY_Z):land.zoom(-delta*6)
	if notices.visible:
		notice_timer-=delta
		if notice_timer<=0:notices.hide()
		else:notices.modulate.a=minf(1.,notice_timer/.29)
	if dirty:
		delay_save-=delta
		if delay_save<=0. or elapsed-last_save>12.:_save_now()
	elif mode=="" and speed>0 and elapsed-last_save>35.:_save_now()
	refresh()
