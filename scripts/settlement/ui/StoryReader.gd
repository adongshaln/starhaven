extends Control

const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
signal completed(review:bool)
signal save_point
signal sound(effect:String)
var town
var stage
var record:Dictionary={}
var surface:Control
var board:PanelContainer
var dialogue_box:VBoxContainer
var title:Label
var progress:Label
var caption:Label
var prompt:Label
var advanced:=false
var auto:=false
var auto_key:Button
var panel_tween:Tween
var gate:=0.
var auto_after:=0.
var silent:=false
var elapsed:=0.
var selected:=-1
var cues:=[]
var last_beat:Dictionary={}
var speed:=37.
var skip_button:Button
var show_text:=true
var gallery
var models
var log_panel:Control
var log_flow:ScrollContainer
var reader_log:VBoxContainer
var answers:Dictionary={}
var label_strip:Control
var chapter_date:Label
var position_meter:ProgressBar
var first_icon:TextureRect

func setup(data,scene,portraits=null,studio=null) -> void:
	town=data
	stage=scene
	gallery=portraits
	models=studio
	if models==null:
		models=preload("res://scripts/settlement/ui/Miniatures.gd").new()
		add_child(models)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	theme=U.theme()
	surface=U.full(self)
	var sky:=U.soft_edge(surface,Color(U.DARK,.567))
	sky.anchor_bottom=0.
	sky.offset_bottom=124
	var ground:=U.soft_edge(surface,Color(U.DARK,.502))
	ground.flip_v=true
	ground.anchor_top=1.
	ground.offset_top=-232
	var header:=U.row(surface,9)
	header.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	header.offset_left=31
	header.offset_top=20
	header.offset_right=-31
	header.offset_bottom=78
	first_icon=models.card("ui_journal",60,true)
	header.add_child(first_icon)
	var identity:=U.col(header,1)
	identity.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	title=U.label(identity,"",20,U.CLOUD,true)
	U.shade_text(title,5,.67,2)
	var marks:=U.row(identity,12)
	position_meter=U.track(marks,1,1,U.SUN,107,6,Color(U.DARK,.53))
	progress=U.label(marks,"",14,U.CLOUD,true)
	U.shade_text(progress,4,.62,2)
	U.spacer(header)
	var log_key:=U.button(header,"回顾",_backlog,U.GLASS,74,39,15)
	log_key.tooltip_text="查看这段对话    L"
	auto_key=U.button(header,"自动",_auto,U.GLASS,74,39,15)
	auto_key.tooltip_text="自动播放    A"
	U.button(header,"隐藏",_hide_text,U.GLASS,74,39,15).tooltip_text="仅看场景    H"
	skip_button=U.button(header,"跳过",advance.bind(-1,true),U.GLASS,74,39,15)
	skip_button.tooltip_text="离开这段剧情    Esc"
	board=U.box(surface,Color(U.PAPER,.973),38,21,41,U.PAPER,9)
	dialogue_box=U.col(board,8)
	label_strip=U.full(surface)
	U.place(label_strip,.0,.0,0,0,1,1)
	resized.connect(_measure)
	gui_input.connect(_on_surface)
	board.gui_input.connect(_on_surface)
	board.resized.connect(_place_role)
	log_panel=U.full(self,U.DIM)
	log_panel.mouse_filter=Control.MOUSE_FILTER_STOP
	log_panel.gui_input.connect(_outside_log)
	log_panel.hide()
	var journal:=U.box(log_panel,U.VOID,0,0,0)
	U.place(journal,.0,.5,52,-313,604,626)
	var stock:=U.stationery(journal,U.IRIS,U.SUN,true,true)
	stock.band_height=74
	var margin:=U.col(U.box(journal,U.VOID,30,17,0),13)
	var subject:=U.row(margin)
	U.label(subject,"刚才的对话",22,U.CLOUD,true,true)
	U.button(subject,"继续阅读",_close_log,U.PAPER,106,42,15)
	U.spacer(margin,1,1)
	log_flow=U.scroll(margin)
	reader_log=U.col(log_flow,14,true)
	hide()

func _measure() -> void:
	if not is_instance_valid(board):return
	var choosing:=last_beat.has("choices")
	var width:=minf(742. if choosing else 908.,size.x-220.)
	var h:float=164. if not choosing else 106.+65.*last_beat.choices.size()
	board.size=Vector2(width,h)
	U.place(board,.5,1.,-width*.5,-h-43.,width,h)
	board.grow_vertical=Control.GROW_DIRECTION_BEGIN
	_place_role()

func _place_role() -> void:
	if is_instance_valid(label_strip):
		label_strip.position=board.position
		label_strip.size=board.size

func _name(id:String) -> String:
	return {"teacher":"老师","narrator":"河谷手记","report":"留守日报","letter":"回信","silence":"静听"}.get(id,C.name_of(id))

func _role(id:String,role:String) -> void:
	U.remove_all(label_strip)
	label_strip.show()
	_place_role()
	var accent:=U.IRIS
	if id=="teacher":accent=U.SUN
	elif not C.is_student(id):accent=U.TIDE
	var face:Color=U.DARK if id=="teacher" else U.PAPER
	var nameplate:=U.shape(label_strip,accent,22,U.CLOUD,4)
	U.place(nameplate,.0,.0,48,-24,maxf(124.,role.length()*19.+54.),45)
	nameplate.pivot_offset=Vector2(64,22)
	nameplate.rotation_degrees=-3.
	var plate:=U.centered(nameplate,role,18,face)
	plate.offset_left=9
	if C.is_student(id) and gallery!=null:
		var ring:=U.shape(label_strip,U.PAPER,45,U.CLOUD,5)
		U.place(ring,.0,.0,-20,-52,86,86)
		var portrait:TextureRect=gallery.add_card(label_strip,id,79)
		var small:=portrait.get_parent() as PanelContainer
		small.mouse_filter=Control.MOUSE_FILTER_IGNORE
		small.add_theme_stylebox_override("panel",U.frame(U.LILAC,0,0,40))
		U.place(small,.0,.0,-17,-49,79,79)
	else:
		var icon:TextureRect=models.card("ui_satchel" if id=="teacher" else ("ui_letter" if id in ["letter","report"] else "ui_journal"),75,true)
		label_strip.add_child(icon)
		U.place(icon,.0,.0,-9,-44,75,75)
		icon.pivot_offset=Vector2(38,38)
		icon.rotation_degrees=-8.

func _backlog() -> void:
	if log_panel.visible:
		_close_log()
		return
	if not visible or not show_text:return
	U.remove_all(reader_log)
	log_panel.show()
	U.appear(log_panel,.16)
	for i in town.book.playhead+1:
		var beat:Dictionary=record.pages[i]
		var author:String=beat.speaker
		var text:String=beat.text
		if author=="silence":continue
		if beat.has("choices"):
			if i>=town.book.playhead:continue
			text=answers.get(i,"" if town.book.replay else record.get("choice_text",""))
			if text.is_empty():continue
		var entry:=U.col(reader_log,4)
		var heading:=U.row(entry,8)
		U.tag(heading,_name(author),U.CUSTARD if author=="teacher" else U.MINT,U.CINNAMON if author=="teacher" else U.TIDE,14)
		if i==town.book.playhead:U.label(heading,"读到这里",13,U.IRIS,true)
		U.wrap(entry,text,17,U.INK)
		if i<town.book.playhead:U.line(reader_log)
	if reader_log.get_child_count()==0:U.wrap(reader_log,"风吹过田埂，大家安静了片刻。",17)
	log_flow.set_deferred("scroll_vertical",999999)
	_scroll_end.call_deferred()

func _scroll_end() -> void:
	await get_tree().process_frame
	if log_panel.visible:log_flow.scroll_vertical=int(log_flow.get_v_scroll_bar().max_value)

func _outside_log(e:InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:_close_log()

func _close_log() -> void:
	log_panel.hide()
	gate=.14
	auto_after=maxf(auto_after,elapsed+.82)

func present(key:="") -> bool:
	if town.book.current.is_empty() and not town.book.begin(key):return false
	record=town.book.current
	if record.is_empty():return false
	if stage!=null and "display" in stage:speed=stage.display.SPEED[stage.display.index("pace")]
	title.text=("镇志回放　·　" if town.book.replay else "")+str(record.title)
	answers.clear()
	log_panel.hide()
	U.paint(auto_key,U.GLASS,15)
	skip_button.text="结束" if town.book.replay else "跳过"
	show_text=true
	auto=false
	auto_key.text="自动"
	visible=true
	surface.show()
	_measure()
	stage.start_scene(record)
	_display(true)
	U.appear(surface,.24)
	return true

func _auto() -> void:
	auto=not auto
	auto_key.text="手动" if auto else "自动"
	U.paint(auto_key,U.SUN if auto else U.GLASS,15)
	auto_after=maxf(auto_after,elapsed+.49)

func _hide_text() -> void:
	show_text=false
	surface.hide()

func _on_surface(e:InputEvent) -> void:
	if log_panel.visible:return
	if e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_WHEEL_UP and show_text:
		_backlog()
	elif e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
		if not show_text:
			show_text=true
			surface.show()
		else:advance()

func _display(first:=false) -> void:
	U.remove_all(dialogue_box)
	last_beat=town.book.page()
	var at:int=town.book.playhead
	var id:String=last_beat.speaker
	var role:=_name(id)
	stage.scene_beat(last_beat,first)
	silent=id=="silence"
	gate=.176
	elapsed=0.
	caption=null
	prompt=null
	progress.text="%02d / %02d"%[at+1,record.pages.size()]
	position_meter.max_value=record.pages.size()
	position_meter.value=at+1
	board.visible=not silent
	label_strip.visible=not silent
	if silent:
		sound.emit("event_chime")
		auto_after=3.0
		return
	_measure()
	_role(id,role)
	U.spacer(dialogue_box,1,4)
	if last_beat.has("choices"):
		var question:=U.wrap(dialogue_box,last_beat.text,20,U.INK)
		question.add_theme_font_override("font",U.bold())
		question.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		for i in last_beat.choices.size():
			var option:Dictionary=last_beat.choices[i]
			var answer:=U.button(dialogue_box,"  %d     %s"%[i+1,option.label],advance.bind(i,false),U.SOFT,0,56,17)
			answer.alignment=HORIZONTAL_ALIGNMENT_LEFT
			answer.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
			answer.clip_text=true
			answer.add_theme_stylebox_override("normal",U.frame(U.SOFT,19,6,26,U.LINE))
			answer.add_theme_stylebox_override("hover",U.frame(U.CUSTARD,19,6,26,U.SUN,3))
			answer.add_theme_stylebox_override("pressed",U.frame(U.SUN,19,6,26))
		auto_after=INF
	else:
		caption=U.wrap(dialogue_box,last_beat.text,21,U.INK)
		caption.add_theme_constant_override("line_spacing",6)
		caption.visible_ratio=1. if speed<=0. else .0
		caption.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		caption.size_flags_vertical=Control.SIZE_EXPAND_FILL
		var foot:=U.row(dialogue_box,9)
		U.label(foot,C.date(record.day),14,U.MUTED)
		U.spacer(foot)
		prompt=U.label(foot,"点击或按空格继续",14,U.IRIS,true)
		U.label(foot,"›",23,U.IRIS,true)
		auto_after=1.944+last_beat.text.length()*.084
		match last_beat.get("cue",""):
			"stamp":sound.emit("stamp")
			"arrival","festival":sound.emit("celebration_chime")
			"clue":sound.emit("crystal")
			"school","classroom":sound.emit("journal")
	U.appear(dialogue_box,.124)

func advance(answer:=-1,skip:=false) -> void:
	if not visible or gate>0. or not show_text or log_panel.visible:return
	if not skip and not silent and is_instance_valid(caption) and caption.visible_ratio<.999:
		caption.visible_ratio=1.
		auto_after=elapsed+1.48
		return
	if not skip and last_beat.has("choices") and answer<0:return
	if silent and elapsed<.53 and not skip:return
	if not skip and last_beat.has("choices") and answer>=0 and answer<last_beat.choices.size():
		answers[town.book.playhead]=last_beat.choices[answer].label
	var review:bool=town.book.replay
	if town.book.next(answer,skip):
		stage.finish_scene()
		visible=false
		record={}
		town.tasks.check(town)
		save_point.emit()
		completed.emit(review)
	else:
		_display()
		save_point.emit()

func _process(delta:float) -> void:
	if not visible or not show_text or log_panel.visible:return
	gate=maxf(0.,gate-delta)
	elapsed+=delta
	if is_instance_valid(caption) and caption.visible_ratio<1.:
		var chars:=maxi(1,caption.text.length())
		caption.visible_ratio=minf(elapsed*speed/chars,1.)
	if (auto or silent) and elapsed>=auto_after:advance()

func _input(e:InputEvent) -> void:
	if not visible:return
	if e is InputEventKey and e.pressed and not e.echo:
		if log_panel.visible:
			match e.keycode:
				KEY_L,KEY_ESCAPE,KEY_SPACE,KEY_ENTER,KEY_KP_ENTER:_close_log()
				KEY_UP,KEY_PAGEUP:log_flow.scroll_vertical-=154
				KEY_DOWN,KEY_PAGEDOWN:log_flow.scroll_vertical+=154
			get_viewport().set_input_as_handled()
			return
		if not show_text:
			show_text=true
			surface.show()
		else:
			match e.keycode:
				KEY_ESCAPE:advance(-1,true)
				KEY_H:_hide_text()
				KEY_L:_backlog()
				KEY_A:_auto()
				KEY_ENTER,KEY_KP_ENTER,KEY_SPACE:advance()
				KEY_1,KEY_2,KEY_3:
					var choice:int=e.keycode-KEY_1
					if last_beat.has("choices") and last_beat.choices.size()>choice:advance(choice)
				_:return
		get_viewport().set_input_as_handled()
