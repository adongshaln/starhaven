extends RefCounted
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const Sound=preload("res://scripts/settlement/Soundscape.gd")
const CAPTION:={"music":"背景音乐","weather":"环境声","action":"动作音效","ui":"菜单提示"}
const SETTING:={"classroom":"放学后的活动室","afterglow":"休息室的钢琴","tide":"离港与登岛","wildflowers":"夏季田野","chestnut":"秋收",
	"frost":"冬日雪景","lanterns":"四季庆典","caverns":"矿道深处"}
var h
var sound:Sound
var display:Label
var current:Label

func render(desk,which:String) -> void:
	h=desk
	sound=h.get_parent().audio_manager
	h.panel_page("声音与唱片","本机设置",715,632)
	h.tab("音量",h.visit_ui.bind("audio",{},false),which=="audio")
	h.tab("唱片架",h.visit_ui.bind("jukebox",{},false),which=="jukebox")
	var top=h.block(h.body,U.MINT)
	var tray:=U.row(top,14)
	tray.add_child(h._preview("evening_player",73))
	var texts:=U.col(tray,5,true)
	texts.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	display=U.label(texts,"",19,U.IRIS,true)
	current=U.label(texts,"",14,U.INK)
	U.button(tray,"取消静音" if sound.is_muted() else "静音",_mute,U.PAPER,90)
	update()
	if which=="audio":
		h.section("调整音量")
		_slider("master","总音量",sound.get_master_volume())
		for key in CAPTION:_slider(key,CAPTION[key],sound.trims[key])
		h.paragraph("总音量和静音在街区与小镇共用。下面四项只影响四季篇。设置自动保存在本机。")
		h.footer("试听浇水",sound.play_ui_chime.bind("watering"),U.SOFT)
		h.footer("恢复默认",_reset,U.SOFT)
	else:
		h.paragraph("点播四季篇中的原创音乐。离开唱片架后会恢复当前场景的曲目。")
		for id:String in SETTING:
			var cells:=U.row(U.box(h.body,U.SUN if sound.preview==id else U.SOFT,12,8,11),8)
			U.size_of(U.label(cells,Sound.TITLES[id],16,U.INK,true),211)
			U.label(cells,SETTING[id],14,U.MUTED,false,true)
			U.button(cells,"结束试听" if sound.preview==id else "试听",_play.bind(id),U.PAPER,94,35,14)
	h.footer("完成",h.back)

func _slider(key:String,title:String,value:float) -> void:
	var row:=U.row(U.box(h.body,U.SOFT,14,10,11),14)
	U.size_of(U.label(row,title,15,U.INK,true),92)
	var bar:=HSlider.new()
	bar.min_value=.0
	bar.max_value=100.
	bar.step=1.
	bar.value=roundf(value*100.)
	bar.add_theme_stylebox_override("slider",U.frame(Color("#D5CFB6"),0,3,3))
	bar.add_theme_stylebox_override("grabber_area",U.frame(U.TIDE,0,3,3))
	bar.add_theme_stylebox_override("grabber_area_highlight",U.frame(U.IRIS,0,3,3))
	bar.custom_minimum_size=Vector2(0,28)
	bar.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	row.add_child(bar)
	var percent:=U.label(row,"%d%%"%roundi(value*100.),15,U.IRIS,true)
	U.size_of(percent,53)
	bar.value_changed.connect(func(amount:float):
		percent.text="%d%%"%int(amount)
		if key=="master":sound.set_master_volume(amount*.01,false)
		else:sound.set_trim(key,amount*.01,false)
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):_save()
	)
	bar.drag_ended.connect(func(changed:bool):
		if changed:_save()
	)

func update() -> void:
	if not is_instance_valid(sound) or not is_instance_valid(display):return
	display.text=sound.get_current_track_display_name()
	var track:=sound.get_active_bgm_player()
	var total:=0.
	if track.stream!=null:total=track.stream.get_length()
	var at:=track.get_playback_position() if track.playing else 0.
	current.text=("静音中" if sound.is_muted() else ("唱片试听" if sound.preview!="" else "随场景播放"))+"　　%02d:%02d  /  %02d:%02d"%[floori(at/60),int(at)%60,floori(total/60),int(total)%60]

func _save() -> void:
	if not sound.save_settings(sound.get_config_path()) or not sound.save_trims():h.toast("声音设置已应用，这次没能写入文件。")

func _play(id:String) -> void:
	sound.preview="" if sound.preview==id else id
	h.redraw()

func _reset() -> void:
	sound.set_master_volume(sound.DEFAULT_MASTER_VOLUME,false)
	sound.set_muted(false,false)
	for c in Sound.DEFAULT_TRIMS:sound.set_trim(c,Sound.DEFAULT_TRIMS[c],false)
	_save()
	h.redraw()

func _mute() -> void:
	sound.toggle_mute()
	h.redraw()
