extends Node3D

const SaveShelf = preload("res://scripts/settlement/SaveShelf.gd")
const SeasonWorld = preload("res://scripts/settlement/view/TownView.gd")
const SeasonHUD = preload("res://scripts/settlement/ui/SeasonUI.gd")
var sim_engine := preload("res://scripts/sim/LifeSimEngine.gd").new()
var audio_manager := preload("res://scripts/settlement/Soundscape.gd").new()
var valley_hud: SeasonHUD
var valley_world: SeasonWorld
var _audio_sync_sig := ""
var _progress_path := ""
var _is_test_or_headless_mode := false
var _load_stopped := false
var _quitting := false
var arriving := false
var _save_warning: ConfirmationDialog

func _ready() -> void:
	var smoke := OS.get_cmdline_user_args().has("--smoke-test") or OS.get_cmdline_args().has("--smoke-test")
	_is_test_or_headless_mode = DisplayServer.get_name() == "headless" or smoke
	add_child(sim_engine)
	audio_manager.process_mode = Node.PROCESS_MODE_ALWAYS
	audio_manager.auto_load_settings = not _is_test_or_headless_mode
	add_child(audio_manager)
	var entry: Dictionary = {}
	if _is_test_or_headless_mode:
		sim_engine.begin_four_seasons(4421)
	else:
		get_tree().auto_accept_quit = false
		if get_tree().has_meta(SaveShelf.SELECTED):
			entry = get_tree().get_meta(SaveShelf.SELECTED)
			get_tree().remove_meta(SaveShelf.SELECTED)
		if not _open_town(entry):
			_load_stopped = true
			set_process(false)
			get_tree().set_meta("starhaven_issue", "无法读取这份进度，原文件已保留。")
			get_tree().change_scene_to_file.call_deferred(SaveShelf.TITLE)
			return
		get_window().title = "星穗镇  ·  四季篇"

	var shelf := get_node_or_null("/root/ResidentShelf")
	arriving = not _is_test_or_headless_mode and shelf != null and shelf.passage.active
	if arriving:
		set_process(false)
		await shelf.prepare(sim_engine.profiles, sim_engine.township.staff.roster)
		await get_tree().process_frame
	valley_world = SeasonWorld.new()
	add_child(valley_world)
	valley_world.setup(sim_engine, null, "home", "", arriving)
	if arriving:await valley_world.finish_arrival()
	if arriving:await get_tree().process_frame
	valley_hud = SeasonHUD.new()
	add_child(valley_hud)
	valley_hud.title_requested.connect(_return_to_title.call_deferred)
	valley_hud.chime.connect(_play_world_ui_chime)
	valley_hud.checkpoint.connect(_save_valley_progress)
	valley_hud.setup(sim_engine, valley_world)
	if arriving:await get_tree().process_frame
	if entry.has("term"):
		valley_hud.visit_ui("term")
	if entry.get("type", "") in ["new", "fork"]:
		_save_valley_progress()
	if not _is_test_or_headless_mode:_sync_world_audio(true)
	if arriving:
		arriving = false
		set_process(true)
		shelf.passage.reveal()
	if not _is_test_or_headless_mode and shelf!=null:shelf.warm_north(valley_world.art)
	if smoke:
		_run_smoke_test.call_deferred()


func _open_town(entry: Dictionary) -> bool:
	_progress_path = str(entry.get("path",""))
	if not _progress_path.begins_with("user://" + SaveShelf.PREFIX) or not _progress_path.ends_with(".json"):
		return false
	match entry.get("type",""):
		"new":
			sim_engine.begin_four_seasons(int(entry.seed), str(entry.name))
		"seasons", "fork":
			var source := str(entry.get("load", ""))
			if source.is_empty():return false
			if not sim_engine.load_from_file(source):
				if source != _progress_path:return false
				var recovered := SaveShelf.read_slot(_progress_path)
				if recovered.is_empty() or not sim_engine.load_from_file(recovered.load):return false
			if entry.type == "fork":
				sim_engine.township.star_name = str(entry.name).strip_edges().left(12)
				if entry.has("term"):
					sim_engine.township.Terms.start(sim_engine.township, str(entry.term))
		_:return false
	return true


func _process(delta: float) -> void:
	var running := not valley_hud._scene_task and valley_hud.mode in ["", "follow"]
	if running:
		sim_engine.step(delta * valley_hud.speed * 0.75)
	valley_world.tick(delta, valley_hud.speed, running)
	valley_hud.tick(delta)
	if not _is_test_or_headless_mode:_sync_world_audio()


func _sync_world_audio(instant := false) -> void:
	var live := valley_world
	var live_ui := valley_hud
	var region_id := live.zone
	if live_ui.mode != "jukebox": audio_manager.preview = ""
	match live_ui.mode:
		"hothouse": region_id = "glass"
		"fairground": region_id = "fairground"
		"club", "club_table":
			region_id = "recital" if live_ui.mode == "club_table" and live_ui._controller != null and live_ui._controller.playing_notes() else "club"
	if live._stage_active and not live.original_world: region_id = "inside"
	var outdoors := region_id not in ["mine", "glass", "inside", "class", "club", "recital"]
	var minute := live._daytime if live._daytime >= 0.0 else sim_engine.game_minutes
	var weather := "cloudy" if region_id == "mine" else live.town.audio_weather()
	audio_manager.select_world(live.town, region_id, live.active_record, minute)
	var track_key := audio_manager.resolve_bgm_track(outdoors, minute / 60.0, weather)
	var sig := "%s|%s|%s" % [str(outdoors), track_key, weather]
	if sig != _audio_sync_sig or instant:
		_audio_sync_sig = sig
		audio_manager.sync_scene_ambience(outdoors, minute / 60.0, weather, instant or _is_test_or_headless_mode)


func _play_world_ui_chime(kind: String) -> void:
	if not _is_test_or_headless_mode and not audio_manager.is_muted():
		audio_manager.play_ui_chime(kind)

func _commit_progress() -> bool:
	if not sim_engine.save_to_file(_progress_path):
		return false
	if sim_engine.township != null and sim_engine.game_minutes >= 360:
		if not SaveShelf.Archive.keep_day(_progress_path, sim_engine.current_day) and is_instance_valid(valley_hud):
			valley_hud.toast("进度已保存，未能写入今日留档。")
	return true

func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST or _is_test_or_headless_mode or not is_inside_tree() or _quitting:
		return
	if not _load_stopped and sim_engine != null:
		var written := _commit_progress()
		if not written:
			if not is_instance_valid(_save_warning):
				_save_warning = ConfirmationDialog.new()
				_save_warning.title = "未能保存本次进度"
				_save_warning.dialog_text = "请检查存储空间或写入权限。直接退出会失去上次保存后的改动。"
				_save_warning.ok_button_text = "直接退出"
				_save_warning.cancel_button_text = "留在游戏中"
				_save_warning.confirmed.connect(_close_after_audio)
				add_child(_save_warning)
			_save_warning.popup_centered()
			_save_warning.get_cancel_button().grab_focus()
			return
	_close_after_audio()

func _close_after_audio() -> void:
	if _quitting:
		return
	_quitting = true
	process_mode = Node.PROCESS_MODE_DISABLED
	if is_instance_valid(audio_manager):
		audio_manager.stop_all_and_release()
		await get_tree().create_timer(.35, true, false, true).timeout
	if is_inside_tree():
		get_tree().quit()

func _return_to_title() -> void:
	if _is_test_or_headless_mode:
		return
	if not _commit_progress():
		valley_hud.toast("未能保存进度，请检查本地存储空间。")
		return
	set_process(false)
	await get_node("/root/ResidentShelf").passage.cover()
	get_tree().change_scene_to_file(SaveShelf.TITLE)

func _save_valley_progress() -> void:
	if _is_test_or_headless_mode or _load_stopped:return
	valley_hud.did_save(_commit_progress())


func save_independent_town(title: String) -> bool:
	if _is_test_or_headless_mode or _load_stopped or sim_engine.township == null or title.strip_edges().is_empty():
		return false
	return sim_engine.save_to_file(SaveShelf.new_file(), title)

func _run_smoke_test() -> void:
	var town := sim_engine.township
	var valid := town.staff.roster.size() == 4 and town.farm.ready_count() > 0
	valid = valid and valley_hud.t == town and valley_world.town == town
	valid = valid and valley_world.camera.is_current() and _progress_path.is_empty()
	sim_engine.step(30.0)
	valid = valid and is_equal_approx(town.minute, 540.0) and town.first_bell
	sim_engine.jump_to_hour(6.0)
	valid = valid and town.day == 2 and is_equal_approx(town.minute, 360.0)
	if valid:
		print("[SMOKE_TEST] ALL CHECKS PASSED")
	else:
		push_error("新镇、首日农田或跨日结算异常")
	var tree := get_tree()
	set_process(false)
	audio_manager.stop_all_and_release()
	valley_hud.queue_free()
	valley_world.queue_free()
	await tree.process_frame
	tree.quit(0 if valid else 1)
