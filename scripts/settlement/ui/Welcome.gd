extends Node3D

const U=preload("res://scripts/settlement/ui/Breeze.gd")
const Shelf=preload("res://scripts/settlement/SaveShelf.gd")
const Game=preload("res://scripts/sim/LifeSimEngine.gd")
const View=preload("res://scripts/settlement/view/Grounds.gd")
const Notices=preload("res://scripts/settlement/ui/Notices.gd")
const Sound=preload("res://scripts/settlement/Soundscape.gd")
const C=preload("res://scripts/settlement/Charter.gd")
var cover:=preload("res://scripts/settlement/ui/Cover.gd").new()
const Miniatures=preload("res://scripts/settlement/ui/Miniatures.gd")
var miniatures:Miniatures
var game:Game
var view:View
var sound:Sound
var overlay:CanvasLayer
var ui:Control
var menu:Control
var splash:Control
var form:VBoxContainer
var panel:PanelContainer
var town_name:LineEdit
var code:LineEdit
var saves:Array=[]
var damaged:Array=[]
var old_damaged:=false
var classic:Dictionary={}
var click_lock:=false
var angle:=.0
var page:="menu"
const TermMenu=preload("res://scripts/settlement/ui/TermMenu.gd")
var term_menu:TermMenu
var weather_index:=0
var light_label:Button
var loading:ColorRect
var error_text:Label
var selected:Dictionary={}
var disabled_sound:=false
var notice_text:TextEdit
var picture:=preload("res://scripts/settlement/ui/DisplayPanel.gd").new()

func _ready() -> void:
	if DisplayServer.get_name()=="headless" or OS.get_cmdline_user_args().has("--smoke-test"):
		get_tree().change_scene_to_file.call_deferred(Shelf.MAIN)
		set_process(false)
		return
	get_tree().auto_accept_quit=false
	get_window().title="星穗镇  ·  四季篇"
	var catalog:=Shelf.scan()
	saves=catalog.slots
	damaged=catalog.damaged
	classic=Shelf.read_slot(Shelf.CLASSIC)
	old_damaged=classic.is_empty() and Shelf.Archive.exists(Shelf.CLASSIC)
	if old_damaged:damaged.append("轻松农园")
	_make_scenery()
	overlay=CanvasLayer.new()
	add_child(overlay)
	ui=U.full(overlay)
	ui.theme=U.theme()
	U.reduced=view.display.less_motion()
	miniatures=Miniatures.new()
	add_child(miniatures)
	cover.backdrop(self)
	menu=U.full(ui)
	_front()
	if get_tree().has_meta("starhaven_issue"):
		var error:=U.tag(ui,str(get_tree().get_meta("starhaven_issue")),U.BLUSH,U.DANGER,15)
		U.place(error.get_parent(),.5,.0,-165,26,330,45)
		get_tree().remove_meta("starhaven_issue")
	loading=U.full(ui,U.DARK)
	loading.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var transition:=create_tween()
	transition.tween_interval(.06)
	transition.tween_property(loading,"modulate:a",0.,.36)
	if not disabled_sound:
		sound=Sound.new()
		add_child(sound)
		sound.select_world(game.township,"home")
		sound.sync_scene_ambience(true,9.5,"sunny",false)

func _make_scenery() -> void:
	game=Game.new()
	add_child(game)
	game.begin_four_seasons(4421)
	game.valley_active=true
	var t:=game.township
	for id:String in ["kitchen","well","glasshouse","barn","mill","hall","pier"]:
		t.built[id]=1
		t.layout.set_piece(id,t.layout.candidate(id))
	t.farm.unlock("garden")
	for i in 9:
		var row:Dictionary=t.farm.plots["plot%d"%i]
		row.crop=["wheat","carrot","bean","corn","tomato","wheat","wheat","pumpkin","radish"][i]
		row.wet=true
		row.ready=true
		t.layout.pieces["plot%d"%i].kind="soil"
	t.layout.reindex()
	t.score=100
	view=View.new()
	add_child(view)
	view.setup(game,null)
	view._daytime=585.
	view._aim_pitch=.493
	view._aim_yaw=-.214
	view.focus(Vector3(-6.44,1.89,-.48),14.96)
	view.snap_camera()
	view._petals.emitting=view.display.index("weather")==1

func _terms() -> void:
	if click_lock or term_menu!=null:return
	term_menu=TermMenu.new()
	term_menu.enter(self)

func _front() -> void:
	if term_menu!=null:
		term_menu.leave()
		term_menu=null
	page="menu"
	U.remove_all(menu)
	cover.main()

func _open(title:String,subtitle:String) -> void:
	U.remove_all(menu)
	panel=U.box(menu,U.VOID,0,0,0)
	U.place(panel,0.,.5,72,-261,472,522)
	var leaf:=U.stationery(panel,U.IRIS,U.SUN,true,true)
	leaf.offset_page=true
	leaf.band_height=75
	form=U.col(U.box(panel,U.VOID,30,17,0),12)
	var heading:=U.row(form,12)
	heading.custom_minimum_size.y=42
	var icon:=U.full(heading)
	icon.custom_minimum_size.x=51
	var stamp:=miniatures.card({"display":"ui_gear","credits":"ui_emblem","slots":"ui_journal","fork":"ui_register","notices":"ui_letter"}.get(page,"ui_satchel"),66,true)
	icon.add_child(stamp)
	U.middle(stamp,66,66,0.,-2.)
	var words:=U.label(heading,title,23,U.CLOUD,true,true)
	words.add_theme_font_override("font",U.title_font())
	U.button(heading,"返回",_front,U.PAPER,62,36,15)
	U.spacer(form,0,5)
	U.wrap(form,subtitle,15)
	U.appear(panel)
	if is_instance_valid(sound):sound.play_ui_chime()

func _new_game(copy:=false) -> void:
	page="new"
	_open("带上旧农园" if copy else "新学期","将田里的作物、小镇点数、建筑和街区关系复制进一份新档。原来的农园会完整保留。" if copy else "四名学生，两顶帐篷。河湾边的小麦已经熟了，今晚的饭还没有着落。")
	U.label(form,"给小镇起个名字",15,U.IRIS,true)
	town_name=_edit("星穗镇","填写镇名",12)
	U.label(form,"群岛种子",15,U.IRIS,true)
	code=_edit(str(randi_range(100000,99999999)),"正整数",9)
	U.wrap(form,"相同的数字会遇见同一片群岛。每座镇独立保存，可在标题页选择继续。",14)
	error_text=U.label(form,"",14,U.DANGER)
	U.spacer(form)
	U.button(form,"复制并进入" if copy else "前往河湾",_create.bind(copy),U.IRIS,0,51,17)

func _edit(default_value:String,hint:String,maximum:int) -> LineEdit:
	var value:=LineEdit.new()
	value.text=default_value
	value.placeholder_text=hint
	value.max_length=maximum
	value.select_all_on_focus=true
	value.add_theme_stylebox_override("normal",U.frame(U.SOFT,16,9,17,U.LINE))
	value.add_theme_stylebox_override("focus",U.frame(U.VOID,16,9,17,U.IRIS))
	value.add_theme_font_size_override("font_size",17)
	value.add_theme_color_override("font_color",U.INK)
	value.add_theme_color_override("caret_color",U.INK)
	value.add_theme_color_override("selection_color",U.IRIS)
	value.add_theme_color_override("font_selected_color",U.PAPER)
	value.custom_minimum_size.y=45
	form.add_child(value)
	return value

func _create(copy:bool) -> void:
	if town_name.text.strip_edges()=="":error_text.text="写一个喜欢的镇名吧。";return
	if not code.text.is_valid_int() or int(code.text)<1:error_text.text="群岛种子需要填写 1 至 9 位正整数。";return
	_play(Shelf.start(town_name.text,int(code.text),classic.load if copy else ""))

func _slots() -> void:
	page="slots"
	_open("小镇存档","用「副本」从当前、上一次备份或最近三天的留档开始另一条经营路线。")
	U.place(panel,0.,.5,71,-318,518,636)
	var content:=U.col(U.scroll(form,278 if classic.is_empty() else 222),12,true)
	if not damaged.is_empty():
		var alert:=U.col(U.box(content,U.BLUSH,12,8,11),6)
		U.label(alert,"%d 份进度未能读取"%damaged.size(),16,U.DANGER,true)
		U.wrap(alert,"原文件已经保留。可打开存档目录检查副本。",14,U.INK)
		for path in damaged:U.wrap(alert,path,13,U.MUTED)
	for record:Dictionary in saves:
		var item:=U.col(U.box(content,U.SOFT,13,10,12),5)
		var header:=U.row(item,6)
		U.label(header,record.name,17,U.IRIS,true,true).clip_text=true
		U.button(header,"副本",_fork_menu.bind(record),U.PAPER,58,34,14)
		U.button(header,"恢复" if record.previous else "进入",_play.bind(record),U.IRIS,60,34,14)
		U.label(item,Shelf.date(record),14,U.CINNAMON if record.previous else U.INK)
		U.label(item,"%d 点　幸福 %d　建设 %d"%[record.points,record.joy,record.score],14,U.MUTED)
		U.label(item,Shelf.when(record)+"   ·   群岛 "+str(record.seed),13,U.MUTED)
	U.spacer(form)
	if not classic.is_empty():U.button(form,"从旧农园复制一份",_new_game.bind(true),U.SUN,0,43,15)
	U.button(form,"打开存档目录",_show_files,U.SOFT,0,36,14)

func _show_files() -> void:
	if OS.shell_open(OS.get_user_data_dir())!=OK:
		DisplayServer.clipboard_set(OS.get_user_data_dir())
		_open("存档目录","目录位置已复制。")
		U.wrap(form,OS.get_user_data_dir(),14,U.IRIS)

func _fork_menu(slot:Dictionary) -> void:
	page="fork"
	_open("从哪一天开始？","从「"+slot.name+"」复制进度。副本有独立的自动保存，不会覆盖原镇。")
	town_name=_edit(slot.name.left(9)+"·副本","给副本起个名字",12)
	error_text=U.label(form,"",14,U.DANGER)
	var choices:=U.col(U.scroll(form,205),10,true)
	_fork_option(choices,slot,"从当前进度进入" if not slot.previous else "复制这份可用进度",U.IRIS)
	var previous:=Shelf.entry(slot.path,Shelf.Archive.OLD)
	if not previous.is_empty() and previous.load!=slot.load:_fork_option(choices,previous,"从上次备份进入",U.SUN)
	for day:Dictionary in Shelf.days(slot.path):
		if day.load==slot.load:continue
		_fork_option(choices,day,"从 "+C.date(day.day)+" 留档进入",U.MINT)
	U.spacer(form)
	U.button(form,"回到存档列表",_slots,U.SOFT,0,40,15)

func _fork_option(parent:Control,slot:Dictionary,label:String,tint:Color) -> void:
	var row:=U.row(parent,6)
	U.label(row,C.date(slot.day)+"   "+C.clock(slot.clock),15,U.IRIS,true,true)
	U.label(row,"%d 点  ·  幸福 %d"%[slot.points,slot.joy],14,U.CINNAMON)
	U.button(parent,label,_fork_play.bind(slot),tint,0,43,15)

func _fork_play(slot:Dictionary) -> void:
	var next:=Shelf.fork(slot,town_name.text)
	if next.is_empty():error_text.text="给这份副本起个名字吧。";return
	_play(next)

func _classic() -> void:
	if old_damaged:_slots();return
	if classic.get("daily",false):_slots();return
	if classic.is_empty():_play({"type":"classic","path":Shelf.CLASSIC,"load":""})
	else:_play(classic)

func _settings() -> void:
	page="display"
	_open("画面与阅读","可以切换右下角的季节，预览四季的光线。")
	U.place(panel,0.,.5,68,-323,511,646)
	picture.render(form,view,true)
	U.spacer(form)
	U.button(form,"完成",_front,U.IRIS,0,42,16)
	cover.climate()

func _credits() -> void:
	page="credits"
	_open("制作手记","星穗镇  ·  四季篇    v"+str(ProjectSettings.get_setting("application/config/version","")))
	U.place(panel,0.,.5,68,-301,496,602)
	U.label(form,"河湾边的第一晚",19,U.IRIS,true)
	U.wrap(form,"连同熟悉的几条街，老师和同学们来到了一个陌生的世界。收成可以换成小镇点数。至于为什么，或许答案就藏在海岛之间。",16,U.INK)
	U.label(form,"大家一起完成的小镇",18,U.IRIS,true)
	U.wrap(form,"原作同人企划与剧情样稿由项目创作者提供。主镇沿用 A 至 E 组交付的场景和建筑。反重力制作了活动室摆件、八门课教具和手账的立体物件。",14)
	U.wrap(form,"角色和街区音乐沿用项目素材。四季篇另含八首原创配乐和田间音效，使用说明见项目文档。",14)
	U.spacer(form)
	U.button(form,"素材与许可",_notices,U.MINT,0,41,15)
	U.button(form,"回到河湾",_front,U.IRIS,0,45,16)

func _notices(tab:=0) -> void:
	page="notices"
	_open("素材与许可","可在正文中选择和复制文字。")
	U.place(panel,.5,.5,-427,-320,854,640)
	var line:=U.row(form,6)
	for i in Notices.TABS.size():
		U.grow(U.button(line,Notices.TABS[i],_notices.bind(i),U.IRIS if i==tab else U.SOFT,0,38,14))
	notice_text=TextEdit.new()
	notice_text.editable=false
	notice_text.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	notice_text.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	notice_text.virtual_keyboard_enabled=false
	notice_text.add_theme_stylebox_override("read_only",U.frame(U.SOFT,17,13,14))
	notice_text.add_theme_stylebox_override("focus",U.frame(U.VOID,17,13,14,U.IRIS))
	notice_text.add_theme_color_override("font_readonly_color",U.INK)
	notice_text.add_theme_color_override("selection_color",U.TIDE)
	notice_text.add_theme_color_override("font_selected_color",U.PAPER)
	notice_text.add_theme_font_size_override("font_size",15)
	notice_text.add_theme_constant_override("line_spacing",6)
	notice_text.text=Notices.read(tab)
	form.add_child(notice_text)
	U.grow(notice_text,true)
	U.button(form,"回制作手记",_credits,U.IRIS,0,41,15)



func _cycle_weather() -> void:
	weather_index=(weather_index+1)%4
	game.township.day=1+weather_index*14
	game.township.weather=["sakura","sunny","wind","snow"][weather_index]
	view._daytime=[585.,1167.,975.,830.][weather_index]
	if is_instance_valid(sound):
		sound.select_world(game.township,"home",{},view._daytime)
		sound.sync_scene_ambience(true,view._daytime/60.,game.township.weather)
	cover.switch_season()

func _play(route:Dictionary) -> void:
	if click_lock:return
	if route.get("daily",false) and route.get("type")=="seasons":
		route=Shelf.fork(route,route.name.left(9)+"·恢复")
	click_lock=true
	selected=route
	get_tree().set_meta(Shelf.SELECTED,route)
	if is_instance_valid(sound):sound.play_ui_chime("soft_click")
	loading.mouse_filter=Control.MOUSE_FILTER_STOP
	var l:=U.label(loading,"正在渡过河湾…",18,U.PAPER)
	U.place(l,.5,.5,-150,-21,300,42)
	l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	await create_tween().tween_property(loading,"modulate:a",1.,.24).finished
	if not leaving:get_tree().change_scene_to_file(Shelf.MAIN)

var leaving:=false

func _notification(what:int) -> void:
	if what==NOTIFICATION_WM_CLOSE_REQUEST and is_inside_tree():_quit()

func _quit() -> void:
	if leaving:return
	leaving=true
	click_lock=true
	if is_instance_valid(sound):
		sound.stop_all_and_release()
		await get_tree().create_timer(.35, true, false, true).timeout
	if is_inside_tree():get_tree().quit()

func _exit_tree() -> void:
	get_tree().auto_accept_quit=true

func _unhandled_input(event:InputEvent) -> void:
	if click_lock:return
	if event is InputEventKey and event.pressed and not event.echo:
		if page=="terms" and term_menu!=null:
			term_menu.key(event.keycode)
			get_viewport().set_input_as_handled()
			return
		if event.keycode==KEY_ESCAPE and page=="notices":_credits()
		elif event.keycode==KEY_ESCAPE and page=="fork":_slots()
		elif event.keycode==KEY_ESCAPE and page!="menu":_front()
		elif event.keycode in [KEY_ENTER,KEY_KP_ENTER] and page=="menu":
			if saves.is_empty():_new_game()
			else:_play(saves[0])

func _process(delta:float) -> void:
	if page=="terms" and term_menu!=null:
		term_menu.tick(delta)
		return
	if not is_instance_valid(view):return
	if not view.display.less_motion():
		angle+=delta
		view._aim_yaw=-.215+.073*sin(angle*.104)
		cover.tick(angle)
		view._target.x=-6.44+.29*sin(angle*.16)
	view.tick(delta,.84,true)
