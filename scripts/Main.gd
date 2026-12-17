extends Node3D

const START_MINUTES: float = 8.0 * 60.0  # 08:00
const TIME_PRESET_HOURS: Array[float] = [6.0, 9.5, 13.0, 17.5, 19.5, 22.75]
const TIME_PRESET_LABELS: Array[String] = ["清晨晨曦", "明媚上午", "清亮正午", "橘子海落日", "蓝调暮色", "星月深夜"]
const SAVE_FILE_PATH: String = "user://life_sim_save.json"
const DECOR_ROSTER_SAVE_PATH: String = "user://room_decor_and_roster.json"
const MAX_GUEST_COUNT: int = 2
const MAX_INTERIOR_AGENTS: int = 6
const MAX_STREET_WALKERS: int = 8
const MAX_LOBBY_AGENTS: int = 4
const BUDDY_WALK_OFFSET: float = 0.48
const NORTH_SIDEWALK_WALK_LIMIT: float = -1.02
const STREET_BUBBLE_DURATION: float = 4.2
const STREET_BUBBLE_FADE: float = 0.35
const GAMEPLAY_SIM_PACE: float = 0.25
const GAMEPLAY_WALK_PACE_SCALE: float = 0.44
const GAMEPLAY_CHOREO_PACE_SCALE: float = 1.65
const INTERIOR_DOOR_WAIT_POS: Vector3 = Vector3(3.16, 0.0, 1.68)
const INTERIOR_DOOR_ENTRY_POS: Vector3 = Vector3(3.26, 0.0, 1.68)
const INTERIOR_DOOR_SETTLE_POS: Vector3 = Vector3(2.20, 0.0, 1.52)
const INTERIOR_DOOR_FACE_POS: Vector3 = Vector3(3.82, 0.0, 1.68)

enum ViewMode { VIEW_INTERIOR, VIEW_BUILDING_LOBBY, VIEW_DISTRICT, VIEW_VALLEY }

const ValleyWorld = preload("res://scripts/world/ValleyWorld.gd")
const SeasonWorld = preload("res://scripts/settlement/view/TownView.gd")
const SeasonHUD = preload("res://scripts/settlement/ui/SeasonUI.gd")
const SaveShelf = preload("res://scripts/settlement/SaveShelf.gd")
var _progress_path := SAVE_FILE_PATH
var _entry: Dictionary = {}
var _load_stopped := false
const ValleyHUD = preload("res://scripts/ui/ValleyHUD.gd")
var valley_world: ValleyWorld
var valley_hud: ValleyHUD
var valley_button: Button

const TownPost = preload("res://scripts/ui/TownPost.gd")
const TownJournal = preload("res://scripts/sim/TownJournal.gd")
var post: TownPost
var _street_pressed_id := ""
var _cat_pressed := -1
var _post_busy := false

const _PlayerInteractionCtrlType = preload("res://scripts/PlayerInteractionController.gd")
const _LifeSimEngineType = preload("res://scripts/sim/LifeSimEngine.gd")
const _ResidentStateType = preload("res://scripts/sim/ResidentLifeState.gd")
const _RelationsType = preload("res://scripts/sim/RelationshipGraph.gd")
const _SocialDirectorType = preload("res://scripts/SocialDirector.gd")
const _AudioManagerType = preload("res://scripts/settlement/Soundscape.gd")
const _EmoteEffectsType = preload("res://scripts/ChibiEmoteEffects.gd")
const _CharacterCatalogType = preload("res://scripts/CharacterCatalog.gd")
const _FurnitureCatalogType = preload("res://scripts/FurnitureCatalog.gd")
const _WorldCatalogType = preload("res://scripts/world/WorldCatalog.gd")
const _WorldEventCatalogType = preload("res://scripts/world/WorldEventCatalog.gd")
const _DistrictBuilderType = preload("res://scripts/world/DistrictBuilder.gd")
const _BuildingLobbyBuilderType = preload("res://scripts/world/BuildingLobbyBuilder.gd")

var room_builder: RoomBuilder
var camera_rig: CameraRig
var chibi: ChibiAgent  # Primary agent (backward-compatible reference)
var guest_hina: ChibiAgent = null
var agents: Array[ChibiAgent] = []
var _primary_char_id: String = "ako_dress"
var _guest_agents: Array[ChibiAgent] = []
var sim_engine: _LifeSimEngineType
var social_director: _SocialDirectorType
var audio_manager: _AudioManagerType = null
var _audio_sync_sig: String = ""
var hud: HUD
var interaction_ctrl: _PlayerInteractionCtrlType
var district_builder: _DistrictBuilderType = null
var lobby_builder: _BuildingLobbyBuilderType = null
var view_mode: int = ViewMode.VIEW_INTERIOR
var active_district_id: String = _WorldCatalogType.RESIDENTIAL
var active_space_id: String = "room_ako"
var active_lobby_building_id: String = ""
var _changing_world_view: bool = false
var _is_view_transitioning: bool = false
var _leaving_interior_agents: Dictionary[String, bool] = {}
var _entering_interior_agents: Dictionary[String, bool] = {}
var _pending_interior_arrivals: Dictionary[String, bool] = {}
var _interior_door_hinge: Node3D
var _interior_door_tween: Tween
var _district_hovered_building_id: String = ""
var _district_lmb_down: bool = false
var _district_lmb_press_pos: Vector2 = Vector2.ZERO
var _lobby_hovered_door_id: String = ""
var _lobby_lmb_down: bool = false
var _lobby_lmb_press_pos: Vector2 = Vector2.ZERO
var _lobby_agents: Dictionary = {}
var _lobby_agent_patrol: Dictionary = {}
var _hud_last_lobby_sig: String = ""
var auto_run_smoke_test: bool = true
var _street_walkers: Dictionary[String, ChibiAgent] = {}
var _street_walker_targets: Dictionary[String, String] = {}
var _street_arrival_holds: Dictionary[String, bool] = {}
var _enable_street_arrival_hold: bool = false
var _park_stroll_timers: Dictionary[String, float] = {}
var _buddy_chatted_groups: Dictionary[String, bool] = {}
var _street_encounter_cooldowns: Dictionary[String, float] = {}
var _street_encounter_clock: float = 0.0
var _street_bubble_timers: Dictionary[String, float] = {}
var _street_pending_replies: Dictionary[String, Dictionary] = {}
var _view_nav_previous_iteration: int = -1
var _hud_last_world_sig: String = ""
var _picker_building_id: String = ""
var _picker_screen_pos: Vector2 = Vector2.ZERO
var _picker_last_signature: String = ""
var _world_diary_agent_id: String = "ako_dress"

var time_scale: float = 1.0
var nav_bake_info: Dictionary = {}

var _hud_focus_agent: ChibiAgent = null
var _is_test_or_headless_mode: bool = false
var _pending_prompt_agent_id: String = ""
var _suppress_spoke_bubble_for: String = ""
var _targeted_furniture_by_agent: Dictionary = {}  # agent_id (String) -> InteractableFurniture
var _last_player_affinity_map: Dictionary = {}     # agent_id (String) -> float
var _last_synced_sim_emotion: Dictionary = {}      # agent_id (String) -> String

# Cached HUD signatures so VBoxContainer lists & StyleBox overrides only rebuild on real changes
var _hud_last_day: int = -1
var _hud_last_affinity_sig: String = ""
var _hud_last_plan_sig: String = ""
var _hud_last_diary_sig: String = ""
var _hud_last_roster_sig: String = ""


func _ready() -> void:
	randomize()
	var args: PackedStringArray = OS.get_cmdline_args()
	var user_args: PackedStringArray = OS.get_cmdline_user_args()
	var is_headless: bool = (DisplayServer.get_name() == "headless")
	var explicit_smoke: bool = args.has("--smoke-test") or user_args.has("--smoke-test")
	_is_test_or_headless_mode = is_headless or explicit_smoke
	_enable_street_arrival_hold = not _is_test_or_headless_mode

	_build_world()
	_connect_signals()
	if not _is_test_or_headless_mode:
		get_tree().auto_accept_quit = false
		_entry = get_tree().get_meta(SaveShelf.SELECTED, {})
		get_tree().remove_meta(SaveShelf.SELECTED)
		_progress_path = str(_entry.get("path", SAVE_FILE_PATH))
		if _entry.get("type", "") != "new":
			_try_load_persisted_sim()
		if _load_stopped:
			set_process(false)
			get_tree().set_meta("starhaven_issue", "无法读取这份进度，原文件已保留。")
			get_tree().change_scene_to_file.call_deferred(SaveShelf.TITLE)
			return
		if _entry.get("type", "") in ["new", "copy"]:
			sim_engine.begin_four_seasons(int(_entry.seed), str(_entry.name), _entry.type == "copy")
		elif _entry.get("type", "") == "fork" and sim_engine.township != null:
			sim_engine.township.star_name = str(_entry.name).strip_edges().left(12)
			if _entry.has("term"):
				sim_engine.township.Terms.start(sim_engine.township, str(_entry.term))
		var subtitle := "四季篇" if sim_engine.township != null else "轻松农园"
		get_window().title = "星穗镇  ·  " + subtitle
	_sync_initial_ui()

	if not _is_test_or_headless_mode:
		var is_new_town := not sim_engine.world_mode_enabled
		enable_big_world_mode(false,true)
		if is_new_town or _entry.get("type", "") == "new":
			sim_engine.start_morning_rounds()
		if sim_engine.township != null and _entry.get("type", "") in ["new", "copy", "fork"]:
			_save_valley_progress()
	elif auto_run_smoke_test:
		call_deferred("_run_smoke_test", explicit_smoke)


func _commit_progress() -> bool:
	if not sim_engine.save_to_file(_progress_path):
		return false
	if sim_engine.township != null and sim_engine.game_minutes >= 360:
		if not SaveShelf.Archive.keep_day(_progress_path, sim_engine.current_day) and is_instance_valid(valley_hud):
			valley_hud.toast("进度已保存，未能写入今日留档。")
	return true


var _quitting := false
var _save_warning: ConfirmationDialog

func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST or _is_test_or_headless_mode or not is_inside_tree() or _quitting:
		return
	if not _load_stopped and sim_engine != null:
		var written := _commit_progress()
		if not sim_engine.world_mode_enabled:
			written = _save_decor_and_roster() and written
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


func _exit_tree() -> void:
	if not _is_test_or_headless_mode: get_tree().auto_accept_quit = true
	if _interior_door_tween != null and _interior_door_tween.is_valid():
		_interior_door_tween.kill()
		_interior_door_tween = null
	_clear_lobby_agents()
	if is_instance_valid(sim_engine):
		_changing_world_view = true
		_release_world_arrival_holds()


func _build_world() -> void:
	room_builder = RoomBuilder.new()
	add_child(room_builder)
	nav_bake_info = room_builder.build_room()
	district_builder = _DistrictBuilderType.new()
	district_builder.name = "DistrictBuilder"
	add_child(district_builder)
	district_builder.set_district_active(false)

	lobby_builder = _BuildingLobbyBuilderType.new()
	lobby_builder.name = "BuildingLobbyBuilder"
	add_child(lobby_builder)
	lobby_builder.set_lobby_active(false)

	district_builder.view_environment = room_builder.world_env.environment.duplicate()
	lobby_builder.view_environment = room_builder.world_env.environment.duplicate()
	camera_rig = CameraRig.new()
	add_child(camera_rig)
	var room_preset: Dictionary = room_builder.get_camera_framing_preset()
	camera_rig.apply_room_framing(room_preset, true)

	sim_engine = _LifeSimEngineType.new()
	sim_engine.name = "LifeSimEngine"
	add_child(sim_engine)
	sim_engine.set_space_whitelist("room_ako", room_builder.build_active_space_whitelist())

	social_director = _SocialDirectorType.new()
	social_director.name = "SocialDirector"
	add_child(social_director)
	social_director.setup(sim_engine, room_builder)

	audio_manager = _AudioManagerType.new()
	audio_manager.name = "AudioManager"
	audio_manager.process_mode = Node.PROCESS_MODE_ALWAYS
	audio_manager.auto_load_settings = not _is_test_or_headless_mode
	add_child(audio_manager)

	hud = HUD.new()
	add_child(hud)
	post = TownPost.new()
	hud.root_ctrl.add_child(post)
	post.setup(sim_engine,hud.streets.art)
	post.hide()
	valley_button = hud._make_world_button("返回星穗镇  ›", true)
	valley_button.name = "ReturnToValley"
	hud.streets.word_button(valley_button,"返回星穗镇","ui_emblem")
	valley_button.custom_minimum_size = Vector2(142,42)
	valley_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	valley_button.offset_left = -161
	valley_button.offset_right = -19
	valley_button.offset_top = -59
	valley_button.offset_bottom = -17
	valley_button.pressed.connect(enter_valley)
	hud.root_ctrl.add_child(valley_button)
	valley_button.hide()
	post.street_requested.connect(func() -> void:
		if view_mode != ViewMode.VIEW_DISTRICT:
			transition_to_district_view(active_district_id)
	)
	post.visit_requested.connect(_visit_workshop)
	post.delivery_requested.connect(_deliver_request)
	post.project_requested.connect(_visit_project)
	post.sound_requested.connect(_play_world_ui_chime)
	if room_preset.has("room_name"):
		hud.set_room_title(String(room_preset["room_name"]))

	interaction_ctrl = _PlayerInteractionCtrlType.new()
	add_child(interaction_ctrl)
	interaction_ctrl.setup(camera_rig, room_builder, hud)

	# Spawn high-detail Dress Ako as the default primary resident
	_primary_char_id = "ako_dress"
	chibi = spawn_chibi_agent(_CharacterCatalogType.create_profile(_primary_char_id), Vector3(0.05, 0.0, 0.65), -8.0)
	_hud_focus_agent = chibi


func _save_decor_and_roster() -> bool:
	if room_builder == null:
		return false
	var guest_ids: Array[String] = []
	for g: ChibiAgent in _guest_agents:
		if is_instance_valid(g) and not guest_ids.has(g.agent_id):
			guest_ids.append(g.agent_id)
	var data: Dictionary = {
		"primary_char_id": _primary_char_id,
		"guest_char_ids": guest_ids,
		"room_layout": room_builder.get_current_layout(),
	}
	var file: FileAccess = FileAccess.open(DECOR_ROSTER_SAVE_PATH, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data, "", true, true))
	file.flush()
	return file.get_error() == OK


func _try_load_persisted_sim() -> void:
	if sim_engine == null:
		return

	var loaded_sim: bool = false
	var source := str(_entry.get("load", SAVE_FILE_PATH))
	if source != "":
		loaded_sim = sim_engine.load_from_file(source)
		if not loaded_sim and source == _progress_path:
			for suffix in [SaveShelf.Archive.TEMP, SaveShelf.Archive.OLD]:
				if sim_engine.load_from_file(source + suffix):
					loaded_sim = true
					break
	if not loaded_sim and ((not _entry.is_empty() and source != "") or SaveShelf.Archive.exists(_progress_path)):
		_load_stopped = true
		return
	if loaded_sim:
		_apply_world_weather(sim_engine.get_weather_id())
		_sync_active_town_event_visuals()
	if loaded_sim and sim_engine.world_mode_enabled:
		var saved_district: String = _WorldCatalogType.get_district_for_space(sim_engine.active_view_space_id)
		if not saved_district.is_empty():
			active_district_id = saved_district
		for state: _ResidentStateType in sim_engine.residents.values():
			_continue_resident_offscreen(state)
		return

	var loaded_decor: bool = false
	if FileAccess.file_exists(DECOR_ROSTER_SAVE_PATH):
		var file: FileAccess = FileAccess.open(DECOR_ROSTER_SAVE_PATH, FileAccess.READ)
		if file != null:
			var json: JSON = JSON.new()
			if json.parse(file.get_as_text()) == OK and json.data is Dictionary:
				var data: Dictionary = json.data as Dictionary
				loaded_decor = true

				# 1. Restore saved room furniture layout & sync dynamic space whitelist
				var raw_layout: Variant = data.get("room_layout", null)
				if raw_layout is Dictionary and not (raw_layout as Dictionary).is_empty() and room_builder != null:
					nav_bake_info = room_builder.apply_layout(raw_layout as Dictionary, true)
					sim_engine.set_space_whitelist("room_ako", room_builder.build_active_space_whitelist())

				# 2. Restore saved primary resident without deleting off-room memories
				var saved_primary: String = String(data.get("primary_char_id", _primary_char_id)).strip_edges().to_lower()
				if _CharacterCatalogType.CHARACTER_IDS.has(saved_primary) and saved_primary != _primary_char_id:
					_switch_primary_resident(saved_primary, true)

				# 3. Restore up to 2 saved guests
				var raw_guests: Variant = data.get("guest_char_ids", [])
				if raw_guests is Array:
					for raw_gid: Variant in (raw_guests as Array):
						if _guest_agents.size() >= MAX_GUEST_COUNT:
							break
						var gid: String = String(raw_gid).strip_edges().to_lower()
						if _CharacterCatalogType.CHARACTER_IDS.has(gid) and gid != _primary_char_id and not _has_agent_id(gid):
							_invite_guest_resident(gid, true)

	if not loaded_sim and not loaded_decor:
		return

	if room_builder != null:
		sim_engine.set_space_whitelist("room_ako", room_builder.build_active_space_whitelist())

	# Reconcile in_room flags: NEVER unregister off-room residents so their cross-day memories stay intact!
	var live_ids: Dictionary = {}
	for ag: ChibiAgent in agents:
		if is_instance_valid(ag):
			live_ids[ag.agent_id] = true

	var saved_keys: Array = sim_engine.residents.keys()
	for raw_id: Variant in saved_keys:
		var sid: String = String(raw_id)
		if not live_ids.has(sid):
			sim_engine.set_resident_in_room(sid, false)

	# Ensure every spawned 3D agent is registered, active in_room, on clear floor & starts cleanly in idle
	for ag: ChibiAgent in agents:
		if not is_instance_valid(ag):
			continue
		var st: _ResidentStateType = sim_engine.get_resident(ag.agent_id)
		if st == null:
			var prof: ChibiProfile = ag.character_profile if ag.character_profile != null else _CharacterCatalogType.create_profile(ag.agent_id)
			st = sim_engine.register_resident(ag.agent_id, prof, "room_ako")
		if st != null:
			sim_engine.set_resident_in_room(ag.agent_id, true)
			sim_engine.notify_task_aborted(ag.agent_id, "")
			sim_engine.set_resident_paused(ag.agent_id, false)
			st.pending_negotiation.clear()
			ag.current_stress = st.stress
			ag.set_emotion(st.current_emotion)
			_last_synced_sim_emotion[ag.agent_id] = st.current_emotion
			_last_player_affinity_map[ag.agent_id] = sim_engine.rel_graph.get_affinity(_RelationsType.PLAYER_ID, ag.agent_id)
		var safe_floor: Vector3 = ag.find_clear_floor_position(ag.global_position, 2.2)
		if safe_floor.is_finite():
			ag.global_position = Vector3(safe_floor.x, 0.0, safe_floor.z)


func spawn_chibi_agent(
	profile: ChibiProfile,
	spawn_pos: Vector3,
	yaw_deg: float = -8.0,
	world_resident: _ResidentStateType = null,
	through_door: bool = false
) -> ChibiAgent:
	var resolved_profile: ChibiProfile = profile if profile != null else _CharacterCatalogType.create_profile("ako_dress")
	var base_id: String = resolved_profile.character_id.strip_edges()
	if base_id.is_empty():
		base_id = "chibi"

	# Ensure unique agent_id across active agents for slot locking & HUD bubble pooling
	var unique_id: String = base_id
	if world_resident != null:
		unique_id = world_resident.agent_id
	var suffix: int = 2
	while _has_agent_id(unique_id):
		unique_id = "%s_%d" % [base_id, suffix]
		suffix += 1

	var agent: ChibiAgent = ChibiAgent.new()
	agent.agent_id = unique_id
	agent.character_profile = resolved_profile
	agent.position = spawn_pos
	agent.rotation.y = deg_to_rad(yaw_deg)
	agent.time_scale = time_scale
	_apply_agent_gameplay_pace(agent)
	add_child(agent)
	if not through_door:
		var safe_spawn: Vector3 = agent.find_clear_floor_position(agent.global_position)
		if safe_spawn.is_finite():
			agent.global_position = safe_spawn

	agents.append(agent)

	if sim_engine != null:
		var reg_state: _ResidentStateType = world_resident
		if reg_state == null:
			reg_state = sim_engine.register_resident(agent.agent_id, resolved_profile, "room_ako")
		if reg_state != null:
			if world_resident == null and not reg_state.in_room:
				sim_engine.set_resident_in_room(agent.agent_id, true)
			agent.current_stress = reg_state.stress
			if world_resident != null:
				agent.set_emotion(reg_state.current_emotion)
			_last_synced_sim_emotion[agent.agent_id] = reg_state.current_emotion
		_last_player_affinity_map[agent.agent_id] = sim_engine.rel_graph.get_affinity(
			_RelationsType.PLAYER_ID,
			agent.agent_id
		)

	var captured_id: String = agent.agent_id
	agent.bubble_changed.connect(func(txt: String, emo: String) -> void:
		if hud != null:
			hud.set_agent_bubble(captured_id, txt, emo)
	)
	agent.arrived_at_target.connect(func(target_id: String, action_name: String) -> void:
		_on_resident_arrived(agent, target_id, action_name)
	)
	agent.navigation_failed.connect(func(target_id: String, action_name: String) -> void:
		_on_resident_navigation_failed(agent, target_id, action_name)
	)
	if hud != null:
		hud.set_agent_bubble(captured_id, agent.get_bubble_text(), agent.get_emotion_name())

	return agent


func _apply_agent_gameplay_pace(agent: ChibiAgent) -> void:
	if not _is_test_or_headless_mode:
		agent.walk_pace_scale = GAMEPLAY_WALK_PACE_SCALE
		agent.choreography_pace_scale = GAMEPLAY_CHOREO_PACE_SCALE


func remove_chibi_agent(agent: ChibiAgent, retain_sim_state: bool = false) -> void:
	if agent == null or not is_instance_valid(agent):
		return
	if sim_engine != null and sim_engine.world_mode_enabled:
		_despawn_3d_agent_visual_only(agent)
		return
	var aid: String = agent.agent_id
	if social_director != null:
		social_director.cancel_for_agent(aid)
	if sim_engine != null:
		if retain_sim_state:
			sim_engine.set_resident_in_room(aid, false)
		else:
			sim_engine.unregister_resident(aid)
	_clear_target_highlight_for_agent(aid)
	if not retain_sim_state:
		_last_player_affinity_map.erase(aid)
	_last_synced_sim_emotion.erase(aid)
	if _pending_prompt_agent_id == aid:
		_pending_prompt_agent_id = ""
		if hud != null:
			hud.set_thinking_state(false)
	agent.release_furniture_if_any()
	_guest_agents.erase(agent)
	agents.erase(agent)
	if camera_rig != null and camera_rig.get_focused_agent() == agent:
		camera_rig.reset_to_overview()
	if hud != null:
		hud.remove_agent_bubble(aid)
	if agent == guest_hina:
		guest_hina = null
	if agent == chibi:
		chibi = agents[0] if not agents.is_empty() else null
		if chibi != null and is_instance_valid(chibi):
			_primary_char_id = chibi.agent_id
	if _hud_focus_agent == agent:
		_set_hud_focus_agent(chibi)
	if agent.get_parent() != null:
		agent.get_parent().remove_child(agent)
	agent.queue_free()


func _has_agent_id(candidate_id: String) -> bool:
	for ag: ChibiAgent in agents:
		if is_instance_valid(ag) and ag.agent_id == candidate_id:
			return true
	return false


func _find_agent_by_id(agent_id: String) -> ChibiAgent:
	for ag: ChibiAgent in agents:
		if is_instance_valid(ag) and ag.agent_id == agent_id:
			return ag
	return null


func _get_focus_or_primary_agent() -> ChibiAgent:
	if _hud_focus_agent != null and is_instance_valid(_hud_focus_agent):
		return _hud_focus_agent
	if chibi != null and is_instance_valid(chibi):
		return chibi
	return null


func _connect_signals() -> void:
	sim_engine.day_changed.connect(_on_sim_day_changed)
	sim_engine.resident_task_assigned.connect(_on_resident_task_assigned)
	sim_engine.resident_action_rejected.connect(_on_resident_action_rejected)
	sim_engine.resident_spoke.connect(_on_resident_spoke)
	sim_engine.resident_negotiation_offered.connect(_on_resident_negotiation_offered)
	sim_engine.resident_negotiation_closed.connect(_on_resident_negotiation_closed)
	sim_engine.resident_reflection_ready.connect(_on_resident_reflection_ready)
	sim_engine.relationship_changed.connect(_on_relationship_changed)
	sim_engine.sim_log_emitted.connect(_on_sim_log_emitted)
	sim_engine.resident_commute_started.connect(_on_resident_commute_started)
	sim_engine.resident_space_changed.connect(_on_resident_space_changed)
	sim_engine.space_layout_changed.connect(_on_space_layout_changed)
	sim_engine.weather_changed.connect(_on_sim_weather_changed)
	sim_engine.town_event_started.connect(_on_town_event_started)
	sim_engine.town_event_ended.connect(_on_town_event_ended)
	sim_engine.buddy_outing_formed.connect(_on_buddy_outing_formed)
	if sim_engine.planner != null:
		sim_engine.planner.mode_changed.connect(_on_planner_mode_changed)

	if social_director != null:
		social_director.social_beat_triggered.connect(_on_social_beat_triggered)
	audio_manager.audio_state_changed.connect(_on_audio_state_changed)

	hud.user_prompt_submitted.connect(_on_user_prompt_submitted)
	hud.speed_toggled.connect(_on_speed_toggled)
	hud.api_config_saved.connect(_on_api_config_saved)
	hud.api_config_cleared.connect(_on_api_config_cleared)
	hud.modal_visibility_changed.connect(func(open: bool) -> void: camera_rig.set_input_locked(open or _is_view_transitioning))
	hud.furniture_action_requested.connect(_on_furniture_action_requested)
	hud.guest_toggle_requested.connect(_on_guest_toggle_requested)
	hud.camera_reset_requested.connect(_on_camera_reset_requested)
	hud.time_preset_cycle_requested.connect(_on_time_preset_cycle_requested)
	hud.weather_cycle_requested.connect(_on_weather_cycle_requested)
	hud.music_toggle_requested.connect(_on_music_toggle_requested)
	hud.town_event_banner_clicked.connect(_on_town_event_banner_clicked)
	hud.negotiation_choice_selected.connect(_on_negotiation_choice_selected)
	hud.primary_resident_switch_requested.connect(_on_primary_resident_switch_requested)
	hud.guest_resident_toggle_requested.connect(_on_guest_resident_toggle_requested)
	hud.theme_preset_requested.connect(_on_theme_preset_requested)
	hud.zone_furniture_selected.connect(_on_zone_furniture_selected)
	hud.district_switch_requested.connect(func(did: String) -> void:
		if not _is_view_transitioning:
			enter_district_view(did, _is_test_or_headless_mode)
	)
	hud.back_to_district_requested.connect(_on_back_to_district_requested)
	hud.direct_to_street_requested.connect(_on_direct_to_street_requested)
	hud.lobby_door_pin_clicked.connect(_on_lobby_door_pin_clicked)
	hud.building_pin_clicked.connect(func(building_id: String) -> void:
		_handle_district_building_click(building_id, get_viewport().get_mouse_position())
	)
	hud.enter_space_requested.connect(transition_to_interior_space)
	hud.resident_locate_requested.connect(_on_resident_locate_requested)
	hud.resident_invite_to_space_requested.connect(_on_resident_invite_to_space_requested)

	camera_rig.zoom_state_changed.connect(_on_camera_zoom_state_changed)

	interaction_ctrl.agent_head_patted.connect(_on_agent_head_patted)
	interaction_ctrl.agent_clicked.connect(_on_agent_clicked)
	interaction_ctrl.agent_body_poked.connect(_on_agent_body_poked)
	interaction_ctrl.agent_double_clicked.connect(_on_agent_double_clicked)
	interaction_ctrl.empty_space_double_clicked.connect(_on_empty_space_double_clicked)
	interaction_ctrl.agent_pickup_started.connect(_on_agent_pickup_started)
	interaction_ctrl.agent_dropped_on_furniture.connect(_on_agent_dropped_on_furniture)
	interaction_ctrl.agent_dropped_on_floor.connect(_on_agent_dropped_on_floor)


func _sync_initial_ui() -> void:
	var init_hour: float = sim_engine.game_minutes / 60.0
	room_builder.update_time_of_day(init_hour)
	_sync_world_audio(true)
	_apply_world_weather(sim_engine.get_weather_id())
	_sync_active_town_event_visuals()
	if sim_engine.planner != null:
		hud.set_mode_indicator(sim_engine.planner.is_online_mode(), sim_engine.planner.get_mode_display_text())
		hud.populate_api_fields(sim_engine.planner.base_url, sim_engine.planner.api_key, sim_engine.planner.model_name)
	hud.set_day_number(sim_engine.current_day)
	_hud_last_day = sim_engine.current_day
	hud.update_clock_with_phase(_format_clock(), init_hour)
	hud.set_camera_zoomed(camera_rig.is_zoomed_or_focused())
	_update_room_title_for_primary()
	_sync_guest_toggle_button()
	_refresh_decor_hud()
	_refresh_roster_hud(true)
	_set_hud_focus_agent(chibi)
	_refresh_hud()
	if not _is_test_or_headless_mode:
		_record_log("系统", "欢迎来到基沃托斯。点击街区建筑进入房间，或从「成员」查看学生位置。", "#128AFA")
		return
	var char_name: String = chibi.character_profile.display_name if (chibi != null and chibi.character_profile != null) else "亚子"
	_record_log(
		"系统",
		"欢迎来到阳光微缩盒景小屋！%s正在屋里等你——轻拂摸头、长按拎起投放、滚轮推近或双击小人特写互动吧~" % char_name,
		"#128AFA"
	)


func _sync_world_audio(instant: bool = false) -> void:
	var is_district: bool = view_mode in [ViewMode.VIEW_DISTRICT, ViewMode.VIEW_VALLEY]
	var hour: float = sim_engine.game_minutes / 60.0
	var weather: String = sim_engine.get_weather_id()
	if view_mode == ViewMode.VIEW_VALLEY and valley_world is SeasonWorld:
		var live := valley_world as SeasonWorld
		var live_ui := valley_hud as SeasonHUD
		var region_id := live.zone
		if not is_instance_valid(live_ui) or live_ui.mode != "jukebox": audio_manager.preview = ""
		if is_instance_valid(live_ui) and live_ui.mode == "hothouse": region_id = "glass"
		if is_instance_valid(live_ui) and live_ui.mode == "fairground": region_id = "fairground"
		if is_instance_valid(live_ui) and live_ui.mode in ["club","club_table"]:
			region_id = "recital" if live_ui.mode == "club_table" and live_ui._controller != null and live_ui._controller.playing_notes() else "club"
		if live._stage_active and not live.original_world: region_id = "inside"
		is_district = region_id not in ["mine","glass","inside","class","club","recital"]
		if live._daytime >= 0.0: hour = live._daytime / 60.0
		weather = "cloudy" if region_id == "mine" else live.town.street_weather()
		audio_manager.select_world(live.town,region_id,live.active_record,hour*60.0)
	else:
		audio_manager.preview = ""
		audio_manager.select_world(null,"")
	var track_key: String = audio_manager.resolve_bgm_track(is_district, hour, weather)
	var sig: String = "%s|%s|%s" % [str(is_district), track_key, weather]
	if sig != _audio_sync_sig or instant:
		_audio_sync_sig = sig
		audio_manager.sync_scene_ambience(is_district, hour, weather, instant or _is_test_or_headless_mode)
		hud.update_music_badge(audio_manager.is_muted(), audio_manager.get_current_track_display_name())


func _on_audio_state_changed(muted: bool, _track_id: String, _volume_linear: float) -> void:
	hud.update_music_badge(muted, audio_manager.get_current_track_display_name())


func _on_music_toggle_requested() -> void:
	if _is_test_or_headless_mode:
		audio_manager.set_muted(not audio_manager.is_muted(), false)
	elif not audio_manager.toggle_mute():
		_play_world_ui_chime("soft_click")


func _play_world_ui_chime(kind: String) -> void:
	if not _is_test_or_headless_mode and not audio_manager.is_muted():
		audio_manager.play_ui_chime(kind)


func _apply_world_weather(weather_id: String) -> void:
	room_builder.set_weather(weather_id)
	district_builder.set_weather(weather_id)
	if lobby_builder != null:
		lobby_builder.set_weather(weather_id)
	var spec: Dictionary = _WorldEventCatalogType.get_weather_spec(weather_id)
	hud.update_weather_badge(weather_id, spec["icon"], spec["display_name"], spec["summary_hint"])
	for walker: ChibiAgent in _street_walkers.values():
		walker.set_umbrella_active(weather_id == "rainy", walker.character_profile.accent_color)
	for agent: ChibiAgent in agents:
		agent.set_umbrella_active(false)
	for lobby_ag_var: Variant in _lobby_agents.values():
		if lobby_ag_var is ChibiAgent and is_instance_valid(lobby_ag_var):
			(lobby_ag_var as ChibiAgent).set_umbrella_active(false)
	_sync_world_audio()


func _pick_pedestrian(screen: Vector2) -> String:
	var id := ""
	var closest := INF
	var cam := camera_rig.camera
	for aid: String in _street_walkers:
		var actor: ChibiAgent = _street_walkers[aid]
		if not actor.visible or not cam.is_position_in_frustum(actor.global_position + Vector3.UP * 0.48):
			continue
		var feet := cam.unproject_position(actor.global_position)
		var head := cam.unproject_position(actor.global_position + Vector3.UP * 1.0)
		var distance := screen.distance_to(Geometry2D.get_closest_point_to_segment(screen, feet, head))
		if distance < maxf(15.0, feet.distance_to(head) * 0.46) and distance < closest:
			id = aid
			closest = distance
	return id


func _pet_cat(index: int) -> void:
	var life := district_builder.street_life
	var journal := sim_engine.journal
	if life == null or index < 0 or index >= life.cats.size():
		return
	life.pet(index)
	var cat_name: String = life.CatNames[index]
	if journal.pet(index):
		var line := "找到%s了！  邮票 +1   ·   今日寻猫 %d / 3" % [cat_name, journal.cats.size()]
		_record_log("街角寻猫", line, "#167965")
		_play_world_ui_chime("celebration_chime")
		hud.show_town_toast(line, Color("#e5ac43"))
	else:
		hud.show_town_toast("%s蹭了蹭你的手。" % cat_name)
		_play_world_ui_chime("soft_click")


func _greet_pedestrian(aid: String) -> void:
	for job: String in sim_engine.journal.parcels:
		if sim_engine.journal.letter(job)[0] == aid:
			_finish_delivery(job, aid)
			return
	var walker: ChibiAgent = _street_walkers[aid]
	_street_pending_replies.erase(aid)
	_show_street_line(walker, sim_engine.greet_on_street(aid), "note")
	_play_world_ui_chime("soft_click")


func _travel_to_post_space(space: String) -> void:
	if view_mode == ViewMode.VIEW_INTERIOR and active_space_id == space:
		return
	var place := _WorldCatalogType.get_space(space)
	if view_mode == ViewMode.VIEW_BUILDING_LOBBY and active_lobby_building_id != place.building_id:
		await transition_to_district_view(place.district_id, place.building_id)
	if view_mode == ViewMode.VIEW_DISTRICT and active_district_id != place.district_id:
		enter_district_view(place.district_id)
	await transition_to_interior_space(space)


func _visit_workshop(job: String) -> void:
	if _post_busy or _is_view_transitioning or not TownJournal.JOBS.has(job):
		return
	_post_busy = true
	hud.close_all_drawers()
	var space: String = TownJournal.JOBS[job].space
	await _travel_to_post_space(space)
	_post_busy = false
	if view_mode == ViewMode.VIEW_INTERIOR and active_space_id == space:
		post.play(job)


func _deliver_request(job: String) -> void:
	if _post_busy or _is_view_transitioning or not sim_engine.journal.parcels.has(job):
		return
	var aid: String = sim_engine.journal.letter(job)[0]
	var state := sim_engine.get_resident(aid)
	if state == null:
		return
	_post_busy = true
	hud.close_all_drawers()
	# Recheck the destination after the camera move. A walk can end while the
	# iris is closed, or a resident can leave a room just as we enter it.
	for attempt in 3:
		if state.is_commuting or state.current_space_id == "outdoor_park":
			var dest := state.commute_target_space if state.is_commuting else state.current_space_id
			if view_mode != ViewMode.VIEW_DISTRICT:
				await transition_to_district_view(_WorldCatalogType.get_district_for_space(dest))
			if not _is_test_or_headless_mode:
				for frame in 20:
					if _street_walkers.has(aid) or not state.is_commuting:
						break
					await get_tree().physics_frame
			var walker: ChibiAgent = _street_walkers.get(aid)
			if walker != null and is_instance_valid(walker):
				var target := walker.global_position
				target.y = 0.45
				camera_rig.glide_to_district_anchor(target, 15.5, 0.48, _is_test_or_headless_mode)
				if not _is_test_or_headless_mode:
					await get_tree().create_timer(0.53).timeout
				if _street_walkers.has(aid) and view_mode == ViewMode.VIEW_DISTRICT:
					_finish_delivery(job, aid)
					_post_busy = false
					return
		else:
			await _travel_to_post_space(state.current_space_id)
			if view_mode == ViewMode.VIEW_INTERIOR and active_space_id == state.current_space_id and not state.is_commuting:
				_finish_delivery(job, aid)
				_post_busy = false
				return
	_post_busy = false
	hud.show_town_toast("她刚换了位置，包裹已保留。稍后再去找她吧。")


func _finish_delivery(job: String, aid: String) -> void:
	var result := sim_engine.deliver_parcel(job, aid)
	if result.is_empty():
		return
	var recipient := sim_engine.get_resident(aid)
	if _street_walkers.has(aid):
		_street_pending_replies.erase(aid)
		_show_street_line(_street_walkers[aid], result.reply, "note")
	else:
		var actor := _find_agent_by_id(aid)
		if actor != null:
			_set_hud_focus_agent(actor)
			actor.set_bubble(result.reply, "happy")
	var message := "送给%s   ·   邮票 +%d   ·   好感 +%d" % [recipient.display_name, result.reward, roundi(result.affinity)]
	hud.show_town_toast(message, Color("#58bebb"), 4.2)
	_record_log("委托", message + "  " + str(result.reply), "#167965")
	_play_world_ui_chime("celebration_chime")
	post.refresh()


func _visit_project(key: String) -> void:
	if _is_view_transitioning or _post_busy or not TownJournal.PROJECTS.has(key):
		return
	var info: Dictionary = TownJournal.PROJECTS[key]
	var purchased := sim_engine.journal.build(key)
	if not purchased and key not in sim_engine.journal.built:
		return
	_post_busy = true
	hud.close_all_drawers()
	district_builder.set_improvements(sim_engine.journal.built)
	if view_mode != ViewMode.VIEW_DISTRICT:
		await transition_to_district_view(info.district)
	camera_rig.glide_to_district_anchor(Vector3(info.x, 0.45, info.z), 16.5, 0.78, _is_test_or_headless_mode)
	if purchased:
		_play_world_ui_chime("celebration_chime")
		hud.show_town_toast("「%s」已落成，街坊们谢谢你！" % info.name, Color("#f9ae4c"))
		_record_log("建设", info.name + "已落成", "#167965")
	post.refresh()
	_post_busy = false


func _on_weather_cycle_requested() -> void:
	sim_engine.cycle_weather()
	_play_world_ui_chime("soft_click")


func _on_sim_weather_changed(_old_weather: String, new_weather: String, _reason: String) -> void:
	_apply_world_weather(new_weather)
	var spec: Dictionary = sim_engine.get_weather_spec()
	hud.show_town_toast("%s %s · %s" % [spec["icon"], spec["display_name"], spec["summary_hint"]])


func _sync_active_town_event_visuals() -> void:
	var event: Dictionary = sim_engine.get_active_town_event()
	if event.is_empty() or not sim_engine.world_mode_enabled:
		district_builder.set_event_highlight_building("", false)
		hud.update_active_town_event({})
	else:
		var venue_building: String = str(event["venue_building_id"])
		var venue: Dictionary = _WorldCatalogType.get_space(str(event["venue_space_id"]))
		var accent: Color = event["accent_color"]
		district_builder.set_event_highlight_building(venue_building, true, accent)
		hud.update_active_town_event(event, str(venue.get("display_name", "")))
	_hud_last_world_sig = ""


func _on_town_event_started(event: Dictionary) -> void:
	_sync_active_town_event_visuals()
	if not sim_engine.world_mode_enabled:
		return
	_play_world_ui_chime("event_chime")
	var venue: Dictionary = _WorldCatalogType.get_space(str(event["venue_space_id"]))
	var accent: Color = event["accent_color"]
	var announcement: String = "%s %s开始了！前往 %s 看看吧~" % [event["icon"], event["title"], venue.get("display_name", "")]
	hud.show_town_toast(announcement, accent)
	_record_log("小镇活动", announcement, "#" + accent.to_html(false))


func _on_town_event_ended(event: Dictionary) -> void:
	_sync_active_town_event_visuals()
	_record_log("小镇活动", "%s %s结束了。" % [event["icon"], event["title"]], "#63729A")


func _on_town_event_banner_clicked(space_id: String, building_id: String) -> void:
	if _is_view_transitioning or not sim_engine.world_mode_enabled:
		return
	if view_mode == ViewMode.VIEW_DISTRICT and space_id == "outdoor_park":
		camera_rig.glide_to_district_anchor(Vector3(6.5, 0.45, -1.0), 22.0, 0.75, _is_test_or_headless_mode)
	else:
		transition_to_interior_space(space_id, building_id)


func _on_buddy_outing_formed(leader_id: String, partner_id: String, target_space: String, _group_id: String, _reason: String) -> void:
	var leader: _ResidentStateType = sim_engine.get_resident(leader_id)
	var partner: _ResidentStateType = sim_engine.get_resident(partner_id)
	var venue: Dictionary = _WorldCatalogType.get_space(target_space)
	var message: String = "👯 %s约了%s一起前往%s" % [leader.display_name, partner.display_name, venue["display_name"]]
	_record_log("结伴出行", message, "#63729A")
	if view_mode == ViewMode.VIEW_DISTRICT and not hud.town_toast_card.visible:
		hud.show_town_toast(message)


func _return_to_title() -> void:
	if _is_test_or_headless_mode:
		return
	if not _commit_progress():
		valley_hud.toast("未能保存进度，请检查本地存储空间。")
		return
	get_tree().change_scene_to_file(SaveShelf.TITLE)


func _save_valley_progress() -> void:
	if _is_test_or_headless_mode or _load_stopped:
		return
	var saved := _commit_progress()
	if is_instance_valid(valley_hud):
		if valley_hud is SeasonHUD: valley_hud.did_save(saved)
		elif not saved: valley_hud.toast("未能保存进度，请检查本地存储空间。")


func save_independent_town(title: String) -> bool:
	if _is_test_or_headless_mode or _load_stopped or sim_engine.township == null or title.strip_edges().is_empty():
		return false
	return sim_engine.save_to_file(SaveShelf.new_file(), title)


func enter_valley() -> void:
	if view_mode == ViewMode.VIEW_VALLEY or _is_view_transitioning or _post_busy or not sim_engine.world_mode_enabled:
		return
	if post.shade.visible or hud.modal_backdrop.visible or hud.is_unit_picker_open() or interaction_ctrl._dragging_agent != null:
		return
	_clear_world_view_visuals()
	_deactivate_lobby_view()
	hud.close_all_drawers()
	hud.hide_town_toast()
	hud.hide()
	post.hide()
	interaction_ctrl.process_mode = Node.PROCESS_MODE_DISABLED
	camera_rig.cancel_camera_glide()
	camera_rig.set_input_locked(true)
	room_builder.set_room_active(false)
	room_builder.process_mode = Node.PROCESS_MODE_DISABLED
	NavigationServer3D.region_set_map(room_builder.nav_region.get_rid(),RID())
	district_builder.set_district_active(false)
	if district_builder.nav_region != null:
		NavigationServer3D.region_set_map(district_builder.nav_region.get_rid(),RID())
	view_mode = ViewMode.VIEW_VALLEY
	active_space_id = ""
	sim_engine.set_active_view_space("")
	sim_engine.valley_active = true
	valley_world = SeasonWorld.new() if sim_engine.township != null else ValleyWorld.new()
	add_child(valley_world)
	valley_world.setup(sim_engine,room_builder.world_env.environment)
	valley_hud = SeasonHUD.new() if sim_engine.township != null else ValleyHUD.new()
	valley_hud.title_requested.connect(_return_to_title.call_deferred)
	add_child(valley_hud)
	valley_hud.chime.connect(_play_world_ui_chime)
	valley_hud.checkpoint.connect(_save_valley_progress)
	valley_hud.street_requested.connect(_leave_valley.call_deferred)
	valley_hud.setup(sim_engine,valley_world)
	if valley_hud is SeasonHUD and _entry.has("term"):
		_entry.erase("term")
		valley_hud.visit_ui("term")
	_sync_world_audio(true)


func _leave_valley() -> void:
	if view_mode != ViewMode.VIEW_VALLEY: return
	_save_valley_progress()
	enter_district_view(active_district_id)


func _unload_valley() -> void:
	if not is_instance_valid(valley_world): return
	sim_engine.valley_active = false
	NavigationServer3D.region_set_map(valley_world.region.get_rid(),RID())
	remove_child(valley_hud)
	valley_hud.queue_free()
	valley_hud = null
	remove_child(valley_world)
	valley_world.queue_free()
	valley_world = null
	camera_rig.camera.make_current()
	camera_rig.set_input_locked(false)
	hud.show()
	post.show()
	post.refresh()


func enable_big_world_mode(switch_to_district: bool = false, start_at_valley: bool = false) -> void:
	var migrate_ako_layout: bool = not sim_engine.world_mode_enabled
	_changing_world_view = true
	sim_engine.enable_world_simulation(true)
	post.show()
	valley_button.show()
	post.refresh()
	district_builder.set_improvements(sim_engine.journal.built)
	_changing_world_view = false
	if migrate_ako_layout:
		sim_engine.set_space_layout("room_ako", room_builder.get_current_layout(), room_builder.build_active_space_whitelist())

	if start_at_valley:
		enter_valley()
	elif switch_to_district or view_mode == ViewMode.VIEW_DISTRICT:
		enter_district_view(active_district_id)
	else:
		enter_interior_space(active_space_id)


func _despawn_3d_agent_visual_only(agent: ChibiAgent) -> void:
	if not is_instance_valid(agent):
		return
	var aid: String = agent.agent_id
	if agents.has(agent):
		social_director.cancel_for_agent(aid)
		_clear_target_highlight_for_agent(aid)
		if interaction_ctrl._pressed_agent == agent or interaction_ctrl._dragging_agent == agent:
			_cancel_world_room_input()
		if interaction_ctrl._last_clicked_agent == agent:
			interaction_ctrl._last_clicked_agent = null
		var state: _ResidentStateType = sim_engine.get_resident(aid)
		if state != null:
			_continue_resident_offscreen(state)
		if _pending_prompt_agent_id == aid:
			_pending_prompt_agent_id = ""
			hud.set_thinking_state(false)
		if hud.is_negotiation_bar_open() and hud._negotiation_agent_id == aid:
			hud.hide_negotiation_bar()
		agents.erase(agent)
		_guest_agents.erase(agent)
		_last_synced_sim_emotion.erase(aid)
		hud.remove_agent_bubble(aid)
		if camera_rig.get_focused_agent() == agent and not _is_view_transitioning:
			camera_rig.reset_to_overview()
		if guest_hina == agent:
			guest_hina = null
		if chibi == agent:
			chibi = null
		if _hud_focus_agent == agent:
			_hud_focus_agent = null
	else:
		_clear_street_collision_exceptions(agent)
		_street_walkers.erase(aid)
		_street_walker_targets.erase(aid)
		_park_stroll_timers.erase(aid)
		_street_bubble_timers.erase(aid)
		_street_pending_replies.erase(aid)
		hud.remove_agent_bubble(aid)
	agent.release_furniture_if_any()
	if agent.get_parent() != null:
		agent.get_parent().remove_child(agent)
	agent.queue_free()


func _continue_resident_offscreen(state: _ResidentStateType) -> void:
	if state.is_paused and state.pause_reason in ["held", "social", "door_entry"]:
		sim_engine.set_resident_paused(state.agent_id, false)
	# Without a 3D route to finish, the task continues on the simulation clock.
	if state.task_phase == "moving":
		sim_engine.notify_resident_arrived(state.agent_id, str(state.active_task.get("target", "")))


func _cancel_world_room_input() -> void:
	# The carried visual is about to leave the tree, so no player drop action is needed.
	interaction_ctrl._dragging_agent = null
	interaction_ctrl._cancel_drag_state()
	interaction_ctrl._clear_hover_and_gaze()
	interaction_ctrl._last_empty_click_time_sec = -10.0


func _clear_world_view_visuals() -> void:
	_unload_valley()
	# Releasing an expired hold can emit a space change synchronously.
	var was_changing: bool = _changing_world_view
	_changing_world_view = true
	_release_world_arrival_holds()
	_leaving_interior_agents.clear()
	_entering_interior_agents.clear()
	_pending_interior_arrivals.clear()
	if _interior_door_tween != null:
		_interior_door_tween.kill()
		_interior_door_tween = null
	if is_instance_valid(_interior_door_hinge):
		_interior_door_hinge.rotation.y = 0.0
	hud.hide_furniture_popup()
	hud.hide_unit_picker()
	hud.hide_negotiation_bar()
	hud.clear_lobby_door_pins()
	_picker_building_id = ""
	_picker_last_signature = ""
	_district_lmb_down = false
	_set_district_hover("")
	_lobby_lmb_down = false
	_set_lobby_hover("")
	_hud_last_lobby_sig = ""
	if lobby_builder != null:
		lobby_builder.reset_all_doors()
	_cancel_world_room_input()
	room_builder.clear_all_highlights()
	for agent: ChibiAgent in agents.duplicate():
		_despawn_3d_agent_visual_only(agent)
	for walker: ChibiAgent in _street_walkers.values():
		_despawn_3d_agent_visual_only(walker)
	_clear_lobby_agents()
	_changing_world_view = was_changing


func _deactivate_lobby_view() -> void:
	if lobby_builder == null:
		return
	lobby_builder.reset_all_doors()
	lobby_builder.set_lobby_active(false)
	var lnav: NavigationRegion3D = lobby_builder.get_navigation_region()
	if lnav != null and is_instance_valid(lnav):
		NavigationServer3D.region_set_map(lnav.get_rid(), RID())
	active_lobby_building_id = ""
	_lobby_hovered_door_id = ""
	_lobby_lmb_down = false
	_hud_last_lobby_sig = ""


func _release_world_arrival_holds() -> void:
	for aid: String in _street_arrival_holds:
		sim_engine.set_commute_arrival_hold(aid, false)
	_street_arrival_holds.clear()
	if not _is_test_or_headless_mode:
		for aid: String in _leaving_interior_agents:
			sim_engine.set_commute_arrival_hold(aid, false)


func enter_district_view(district_id: String = "", instant_camera: bool = true, focus_building_id: String = "") -> void:
	if not sim_engine.world_mode_enabled:
		return
	var target: String = district_id if not district_id.is_empty() else active_district_id
	var district: Dictionary = _WorldCatalogType.get_district(target)
	if district.is_empty():
		target = _WorldCatalogType.RESIDENTIAL
		district = _WorldCatalogType.get_district(target)
	if view_mode == ViewMode.VIEW_DISTRICT:
		hud.hide_unit_picker()
		_picker_building_id = ""
		_set_district_hover("")
		_set_active_district(target)
		var preset: Dictionary = district_builder.get_district_camera_preset(target)
		camera_rig.glide_to_district_anchor(preset["anchor"], -1.0, 0.85, instant_camera)
		_sync_world_audio(_is_test_or_headless_mode)
		return
	_clear_world_view_visuals()
	_deactivate_lobby_view()
	interaction_ctrl.process_mode = Node.PROCESS_MODE_DISABLED
	room_builder.set_room_active(false)
	room_builder.process_mode = Node.PROCESS_MODE_DISABLED
	NavigationServer3D.region_set_map(room_builder.nav_region.get_rid(), RID())
	view_mode = ViewMode.VIEW_DISTRICT
	camera_rig.camera.environment = district_builder.view_environment
	var map: RID = get_world_3d().navigation_map
	_view_nav_previous_iteration = NavigationServer3D.map_get_iteration_id(map)
	if not district_builder.is_continuous_world:
		district_builder.build_continuous_world()
		_sync_active_town_event_visuals()
	district_builder.set_district_active(true)
	NavigationServer3D.region_set_map(district_builder.nav_region.get_rid(), map)
	district_builder.update_time_of_day(sim_engine.game_minutes / 60.0)
	sim_engine.set_active_view_space("")
	camera_rig.set_district_mode(true)
	var bounds: Dictionary = district_builder.get_continuous_camera_bounds()
	camera_rig.set_district_pan_bounds(bounds["min"], bounds["max"])
	var preset: Dictionary = district_builder.get_district_camera_preset(target)
	if district_builder.hero_buildings.has(focus_building_id):
		var focus: Vector3 = district_builder.get_building_focus_anchor(focus_building_id)
		var anchor: Vector3 = preset["anchor"]
		preset["anchor"] = Vector3(focus.x, anchor.y, anchor.z).clamp(bounds["min"], bounds["max"])
	camera_rig.apply_room_framing(preset, true)
	var district_name: String = str(district["display_name"])
	hud.set_world_view_mode(true, true, district_name)
	_set_active_district(target)
	_hud_last_world_sig = ""
	_sync_district_view()
	_refresh_hud()
	_sync_world_audio(_is_test_or_headless_mode)


func _set_active_district(district_id: String) -> void:
	active_district_id = district_id
	var district: Dictionary = _WorldCatalogType.get_district(district_id)
	hud.set_room_title("🗺 %s" % str(district["display_name"]))
	hud.set_active_district_nav_button(district_id)


func _sync_district_camera_location() -> void:
	if _is_view_transitioning or camera_rig.is_camera_gliding():
		return
	var cam_district: String = district_builder.get_district_at_world_x(camera_rig.get_current_anchor().x)
	if not cam_district.is_empty() and cam_district != active_district_id:
		_set_active_district(cam_district)


func enter_building_lobby(building_id: String) -> bool:
	if sim_engine == null or not sim_engine.world_mode_enabled or lobby_builder == null:
		return false
	var bid: String = building_id.strip_edges()
	if not _BuildingLobbyBuilderType.is_multi_unit_building(bid):
		return false
	var building: Dictionary = _WorldCatalogType.get_building(bid)
	if building.is_empty():
		return false

	_clear_world_view_visuals()
	interaction_ctrl.process_mode = Node.PROCESS_MODE_DISABLED
	room_builder.set_room_active(false)
	room_builder.process_mode = Node.PROCESS_MODE_DISABLED
	NavigationServer3D.region_set_map(room_builder.nav_region.get_rid(), RID())
	district_builder.set_district_active(false)
	if district_builder.nav_region != null:
		NavigationServer3D.region_set_map(district_builder.nav_region.get_rid(), RID())

	if not lobby_builder.build_lobby(bid):
		return false

	view_mode = ViewMode.VIEW_BUILDING_LOBBY
	camera_rig.camera.environment = lobby_builder.view_environment
	active_lobby_building_id = bid
	active_district_id = String(building.get("district_id", _WorldCatalogType.RESIDENTIAL))
	sim_engine.set_active_view_space("")

	var map: RID = get_world_3d().navigation_map
	_view_nav_previous_iteration = NavigationServer3D.map_get_iteration_id(map)
	var lnav: NavigationRegion3D = lobby_builder.get_navigation_region()
	if lnav != null and is_instance_valid(lnav):
		NavigationServer3D.region_set_map(lnav.get_rid(), map)

	lobby_builder.update_time_of_day(sim_engine.game_minutes / 60.0)
	lobby_builder.set_weather(sim_engine.get_weather_id())

	var preset: Dictionary = lobby_builder.get_camera_framing_preset(bid)
	camera_rig.set_lobby_mode(true)
	camera_rig.apply_lobby_framing(preset, true)

	var district: Dictionary = _WorldCatalogType.get_district(active_district_id)
	hud.set_lobby_view_mode(
		true,
		String(building.get("display_name", bid)),
		String(district.get("display_name", ""))
	)
	_hud_last_lobby_sig = ""
	_sync_lobby_view(0.0)
	_sync_lobby_residents()
	_refresh_hud()
	_sync_world_audio(_is_test_or_headless_mode)
	return true


func enter_interior_space(space_id: String) -> void:
	if not sim_engine.world_mode_enabled:
		return
	var space: Dictionary = _WorldCatalogType.get_space(space_id)
	if space.is_empty():
		return

	_clear_world_view_visuals()
	_deactivate_lobby_view()
	active_space_id = space_id
	active_district_id = str(space["district_id"])
	view_mode = ViewMode.VIEW_INTERIOR
	camera_rig.camera.environment = null
	district_builder.set_district_active(false)
	if district_builder.nav_region != null:
		NavigationServer3D.region_set_map(district_builder.nav_region.get_rid(), RID())
	room_builder.process_mode = Node.PROCESS_MODE_INHERIT
	room_builder.set_room_active(true)
	var map: RID = get_world_3d().navigation_map
	_view_nav_previous_iteration = NavigationServer3D.map_get_iteration_id(map)
	NavigationServer3D.region_set_map(room_builder.nav_region.get_rid(), map)
	nav_bake_info = room_builder.apply_space_profile(space_id, sim_engine.get_space_layout(space_id), true)
	room_builder.update_time_of_day(sim_engine.game_minutes / 60.0)
	sim_engine.set_active_view_space(space_id)
	sim_engine.set_space_whitelist(space_id, room_builder.build_active_space_whitelist())
	if not _is_view_transitioning:
		interaction_ctrl.process_mode = Node.PROCESS_MODE_INHERIT
	camera_rig.set_lobby_mode(false)
	camera_rig.set_district_mode(false)
	camera_rig.apply_room_framing(room_builder.get_camera_framing_preset(), true)
	var district: Dictionary = _WorldCatalogType.get_district(active_district_id)
	hud.set_world_view_mode(true, false, str(district["display_name"]))
	var space_bldg_id: String = String(space.get("building_id", ""))
	var has_parent_lobby: bool = _BuildingLobbyBuilderType.is_multi_unit_building(space_bldg_id)
	var parent_bldg_name: String = ""
	if has_parent_lobby:
		var parent_bldg: Dictionary = _WorldCatalogType.get_building(space_bldg_id)
		parent_bldg_name = String(parent_bldg.get("display_name", ""))
	hud.set_room_parent_lobby(has_parent_lobby, parent_bldg_name)
	hud.set_room_title(str(space["display_name"]))
	_sync_interior_residents()
	_refresh_decor_hud()
	_refresh_hud()
	_sync_world_audio(_is_test_or_headless_mode)


func _project_world_to_uv(world_pos: Vector3) -> Vector2:
	if not world_pos.is_finite() or camera_rig == null or camera_rig.camera == null:
		return Vector2(0.5, 0.5)
	var cam: Camera3D = camera_rig.camera
	if cam.is_position_behind(world_pos):
		return Vector2(0.5, 0.5)
	var vp: Viewport = get_viewport()
	var vp_size: Vector2 = vp.get_visible_rect().size if vp != null else Vector2(1280.0, 800.0)
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		return Vector2(0.5, 0.5)
	var screen_pt: Vector2 = cam.unproject_position(world_pos)
	return Vector2(
		clampf(screen_pt.x / vp_size.x, 0.06, 0.94),
		clampf(screen_pt.y / vp_size.y, 0.06, 0.94)
	)


func transition_to_building_lobby(building_id: String, focus_world_pos: Vector3 = Vector3.INF) -> void:
	var bid: String = building_id.strip_edges()
	if _is_view_transitioning or not sim_engine.world_mode_enabled or not _BuildingLobbyBuilderType.is_multi_unit_building(bid):
		return
	var center_uv: Vector2 = _project_world_to_uv(focus_world_pos) if focus_world_pos.is_finite() else Vector2(0.5, 0.5)
	hud.set_transition_center_uv(center_uv)
	if _is_test_or_headless_mode:
		enter_building_lobby(bid)
		return
	if view_mode == ViewMode.VIEW_BUILDING_LOBBY and active_lobby_building_id == bid:
		return

	_play_world_ui_chime("door_enter")
	_begin_view_transition()
	var binfo: Dictionary = _WorldCatalogType.get_building(bid)
	var caption: String = "🏢 正在进入 %s" % String(binfo.get("display_name", bid))
	if view_mode == ViewMode.VIEW_DISTRICT:
		var focus: Vector3 = focus_world_pos if focus_world_pos.is_finite() else district_builder.get_building_focus_anchor(bid)
		var approach: Tween = camera_rig.animate_transition_pose(focus, -30.0, 14.0, 0.34, Tween.EASE_IN, 27.5)
		hud.fade_transition_veil(1.0, 0.30, caption, center_uv)
		if approach != null:
			await approach.finished
	else:
		var pull: Tween = camera_rig.animate_transition_pose(
			camera_rig.get_current_anchor(),
			-22.0,
			camera_rig.get_current_distance() * 1.08,
			0.28,
			Tween.EASE_IN,
			27.5
		)
		hud.fade_transition_veil(1.0, 0.28, caption, center_uv)
		if pull != null:
			await pull.finished

	hud.set_transition_veil_alpha(1.0, caption)
	enter_building_lobby(bid)
	# Digest mesh & navmesh build behind opaque iris for zero frame stutter
	await get_tree().process_frame
	await get_tree().process_frame

	var preset: Dictionary = lobby_builder.get_camera_framing_preset(bid)
	var preset_anchor: Vector3 = preset.get("anchor", Vector3(0.0, 3.88, -0.15)) as Vector3
	var preset_pitch: float = float(preset.get("pitch_deg", -9.5))
	var preset_fov: float = float(preset.get("fov", 34.0))
	camera_rig.snap_current_pose(preset_anchor, preset_pitch + 1.5, camera_rig.get_overview_distance() * 0.90, 30.0)
	hud.set_transition_center_uv(Vector2(0.5, 0.5))
	var reveal: Tween = camera_rig.animate_transition_pose(
		preset_anchor,
		preset_pitch,
		camera_rig.get_overview_distance(),
		0.44,
		Tween.EASE_OUT,
		preset_fov
	)
	hud.fade_transition_veil(0.0, 0.38)
	if reveal != null:
		await reveal.finished
	_end_view_transition()


func transition_to_interior_space(space_id: String, from_building_id: String = "") -> void:
	var space: Dictionary = _WorldCatalogType.get_space(space_id)
	if _is_view_transitioning or not sim_engine.world_mode_enabled or space.is_empty():
		return
	var building_id: String = from_building_id if not from_building_id.is_empty() else str(space["building_id"])
	var focus_world_pos: Vector3 = Vector3.INF
	if view_mode == ViewMode.VIEW_BUILDING_LOBBY and lobby_builder != null:
		focus_world_pos = lobby_builder.get_door_focus_anchor(space_id)
	elif view_mode == ViewMode.VIEW_DISTRICT and district_builder != null:
		focus_world_pos = district_builder.get_building_focus_anchor(building_id)
	var center_uv: Vector2 = _project_world_to_uv(focus_world_pos)
	hud.set_transition_center_uv(center_uv)

	if _is_test_or_headless_mode:
		if view_mode == ViewMode.VIEW_BUILDING_LOBBY and lobby_builder != null:
			lobby_builder.play_door_open_anim(space_id)
		enter_interior_space(space_id)
		return
	if view_mode == ViewMode.VIEW_INTERIOR and active_space_id == space_id:
		return

	_play_world_ui_chime("door_enter")
	_begin_view_transition()
	var caption: String = "🏠 正在进入 %s" % str(space["display_name"])
	if view_mode == ViewMode.VIEW_BUILDING_LOBBY and lobby_builder != null:
		lobby_builder.play_door_open_anim(space_id)
		var door_anchor: Vector3 = lobby_builder.get_door_focus_anchor(space_id)
		var approach_door: Tween = camera_rig.animate_transition_pose(door_anchor, -6.0, 6.2, 0.36, Tween.EASE_IN, 27.5)
		hud.fade_transition_veil(1.0, 0.32, caption, center_uv)
		if approach_door != null:
			await approach_door.finished
	elif view_mode == ViewMode.VIEW_DISTRICT:
		var focus: Vector3 = district_builder.get_building_focus_anchor(building_id)
		var approach: Tween = camera_rig.animate_transition_pose(focus, -30.0, 14.0, 0.38, Tween.EASE_IN, 27.5)
		hud.fade_transition_veil(1.0, 0.30, caption, center_uv)
		if approach != null:
			await approach.finished
	else:
		await _fade_out_interior(caption)

	hud.set_transition_veil_alpha(1.0, caption)
	enter_interior_space(space_id)
	# Digest room rebuild & navmesh behind opaque iris for zero frame stutter
	await get_tree().process_frame
	await get_tree().process_frame

	var preset: Dictionary = room_builder.get_camera_framing_preset()
	var anchor: Vector3 = preset["anchor"] as Vector3
	var preset_fov: float = float(preset.get("fov", 33.5))
	camera_rig.snap_current_pose(anchor, -17.5, float(preset["distance"]) * 0.88, 30.0)
	hud.set_transition_center_uv(Vector2(0.5, 0.5))
	var reveal: Tween = camera_rig.animate_transition_pose(
		anchor,
		float(preset["pitch_deg"]),
		camera_rig.get_overview_distance(),
		0.44,
		Tween.EASE_OUT,
		preset_fov
	)
	hud.fade_transition_veil(0.0, 0.38)
	if reveal != null:
		await reveal.finished
	_end_view_transition()


func transition_to_district_view(
	district_id: String = "",
	focus_building_id: String = "",
	focus_world_pos: Vector3 = Vector3.INF
) -> void:
	if _is_view_transitioning or not sim_engine.world_mode_enabled:
		return
	var target: String = district_id if not district_id.is_empty() else active_district_id
	var exited_building: String = focus_building_id
	if exited_building.is_empty():
		if view_mode == ViewMode.VIEW_INTERIOR:
			var space: Dictionary = _WorldCatalogType.get_space(active_space_id)
			exited_building = str(space.get("building_id", ""))
		elif view_mode == ViewMode.VIEW_BUILDING_LOBBY:
			exited_building = active_lobby_building_id

	var resolved_focus_pos: Vector3 = focus_world_pos
	if not resolved_focus_pos.is_finite() and view_mode == ViewMode.VIEW_BUILDING_LOBBY and lobby_builder != null:
		resolved_focus_pos = lobby_builder.get_door_focus_anchor(_BuildingLobbyBuilderType.EXIT_DOOR_ID)
	var center_uv: Vector2 = _project_world_to_uv(resolved_focus_pos)
	hud.set_transition_center_uv(center_uv)

	if _is_test_or_headless_mode or view_mode == ViewMode.VIEW_DISTRICT:
		enter_district_view(target, _is_test_or_headless_mode, exited_building)
		return

	_play_world_ui_chime("door_enter")
	_begin_view_transition()
	var district: Dictionary = _WorldCatalogType.get_district(target)
	if district.is_empty():
		target = _WorldCatalogType.RESIDENTIAL
		district = _WorldCatalogType.get_district(target)
	var caption: String = "🗺 返回 %s" % str(district["display_name"])
	if view_mode == ViewMode.VIEW_BUILDING_LOBBY and lobby_builder != null:
		lobby_builder.play_door_open_anim(_BuildingLobbyBuilderType.EXIT_DOOR_ID)
		var exit_anchor: Vector3 = lobby_builder.get_door_focus_anchor(_BuildingLobbyBuilderType.EXIT_DOOR_ID)
		var approach_exit: Tween = camera_rig.animate_transition_pose(exit_anchor, -7.0, 6.8, 0.34, Tween.EASE_IN, 27.5)
		hud.fade_transition_veil(1.0, 0.30, caption, center_uv)
		if approach_exit != null:
			await approach_exit.finished
	else:
		await _fade_out_interior(caption)

	hud.set_transition_veil_alpha(1.0, caption)
	enter_district_view(target, true, exited_building)
	# Digest district activation behind opaque iris for zero frame stutter
	await get_tree().process_frame
	await get_tree().process_frame

	var final_anchor: Vector3 = camera_rig.get_current_anchor()
	var focus: Vector3 = district_builder.get_building_focus_anchor(exited_building)
	if not district_builder.hero_buildings.has(exited_building):
		focus = final_anchor
	var target_fov: float = camera_rig.default_fov
	camera_rig.snap_current_pose(focus, -34.0, 16.5, 30.0)
	hud.set_transition_center_uv(_project_world_to_uv(focus))
	var reveal: Tween = camera_rig.animate_transition_pose(
		final_anchor,
		-44.0,
		camera_rig.get_overview_distance(),
		0.48,
		Tween.EASE_OUT,
		target_fov
	)
	hud.fade_transition_veil(0.0, 0.38)
	if reveal != null:
		await reveal.finished
	_end_view_transition()


func _on_back_to_district_requested() -> void:
	if _is_view_transitioning or not sim_engine.world_mode_enabled:
		return
	if view_mode == ViewMode.VIEW_INTERIOR:
		var space: Dictionary = _WorldCatalogType.get_space(active_space_id)
		var bldg_id: String = String(space.get("building_id", ""))
		if _BuildingLobbyBuilderType.is_multi_unit_building(bldg_id):
			transition_to_building_lobby(bldg_id, INTERIOR_DOOR_ENTRY_POS)
			return
		transition_to_district_view(active_district_id, bldg_id, INTERIOR_DOOR_ENTRY_POS)
	elif view_mode == ViewMode.VIEW_BUILDING_LOBBY:
		var exit_pos: Vector3 = (
			lobby_builder.get_door_focus_anchor(_BuildingLobbyBuilderType.EXIT_DOOR_ID)
			if lobby_builder != null
			else Vector3.INF
		)
		transition_to_district_view(active_district_id, active_lobby_building_id, exit_pos)


func _on_direct_to_street_requested() -> void:
	if _is_view_transitioning or not sim_engine.world_mode_enabled:
		return
	var exited_building: String = active_lobby_building_id
	var focus_pos: Vector3 = Vector3.INF
	if view_mode == ViewMode.VIEW_INTERIOR:
		var space: Dictionary = _WorldCatalogType.get_space(active_space_id)
		exited_building = String(space.get("building_id", ""))
		focus_pos = INTERIOR_DOOR_ENTRY_POS
	transition_to_district_view(active_district_id, exited_building, focus_pos)


func _on_lobby_door_pin_clicked(door_id: String) -> void:
	if _is_view_transitioning or view_mode != ViewMode.VIEW_BUILDING_LOBBY:
		return
	_handle_lobby_door_click(door_id)


func _begin_view_transition() -> void:
	_is_view_transitioning = true
	camera_rig.set_input_locked(true)
	if view_mode == ViewMode.VIEW_INTERIOR:
		interaction_ctrl._cancel_drag_state()
		interaction_ctrl.process_mode = Node.PROCESS_MODE_DISABLED
	hud.hide_unit_picker()
	hud.hide_furniture_popup()
	_set_district_hover("")
	_set_lobby_hover("")


func _fade_out_interior(caption: String) -> void:
	var pull_back: Tween = camera_rig.animate_transition_pose(
		camera_rig.get_current_anchor(),
		-24.0,
		camera_rig.get_current_distance() * 1.10,
		0.26,
		Tween.EASE_IN,
		27.5
	)
	hud.fade_transition_veil(1.0, 0.25, caption)
	if pull_back != null:
		await pull_back.finished


func _end_view_transition() -> void:
	_is_view_transitioning = false
	camera_rig.set_input_locked(hud.modal_backdrop.visible)
	if view_mode == ViewMode.VIEW_INTERIOR:
		interaction_ctrl.process_mode = Node.PROCESS_MODE_INHERIT


func _sync_interior_residents(arriving_id: String = "") -> void:
	var residents_here: Array[String] = sim_engine.get_residents_in_space(active_space_id)
	if not arriving_id.is_empty() and not _has_agent_id(arriving_id):
		_pending_interior_arrivals[arriving_id] = true
	for aid: String in _pending_interior_arrivals.keys():
		if not residents_here.has(aid):
			_pending_interior_arrivals.erase(aid)
	for agent: ChibiAgent in agents.duplicate():
		if not residents_here.has(agent.agent_id) and not _leaving_interior_agents.has(agent.agent_id):
			_despawn_3d_agent_visual_only(agent)
	for aid: String in residents_here:
		if agents.size() >= MAX_INTERIOR_AGENTS:
			break
		if _has_agent_id(aid):
			continue
		var through_door: bool = _pending_interior_arrivals.has(aid)
		if through_door and not _entering_interior_agents.is_empty():
			continue
		var state: _ResidentStateType = sim_engine.get_resident(aid)
		var profile: ChibiProfile = sim_engine.profiles[aid]
		if state.task_phase == "moving" or state.task_phase == "interacting":
			sim_engine.notify_task_aborted(aid, "")
		var spawn_pos: Vector3 = INTERIOR_DOOR_ENTRY_POS if through_door else _pick_guest_spawn_pos()
		var agent: ChibiAgent = spawn_chibi_agent(profile, spawn_pos, -90.0 if through_door else -8.0, state, through_door)
		if through_door:
			_pending_interior_arrivals.erase(aid)
			_entering_interior_agents[aid] = true
			sim_engine.set_resident_paused(aid, true, "door_entry")
			agent.remove_from_group("chibi_agents")
			agent.set_bubble("")
			_set_agent_visibility_at_door(agent, false, 0.0)
			_animate_room_door(68.0)
			var entry: Tween = agent.create_tween()
			entry.tween_interval(0.24)
			entry.tween_callback(func() -> void:
				if _entering_interior_agents.has(aid):
					_walk_through_interior_door(agent, false)
					_set_agent_visibility_at_door(agent, true, 0.24)
			)
	if chibi == null and not agents.is_empty():
		chibi = agents[0]
	if _hud_focus_agent == null:
		var space: Dictionary = _WorldCatalogType.get_space(active_space_id)
		hud.set_empty_room_state(chibi == null, str(space["display_name"]))
		if chibi != null:
			_set_hud_focus_agent(chibi)
		else:
			hud.update_day_plan_view(sim_engine.current_day, [], [])


func _on_resident_commute_started(aid: String, from_space: String, to_space: String, _minutes: float, _reason: String) -> void:
	if _changing_world_view:
		return
	var state: _ResidentStateType = sim_engine.get_resident(aid)
	var target: Dictionary = _WorldCatalogType.get_space(to_space)
	_record_log("通勤", "🚶 %s出门前往%s" % [state.display_name, str(target["display_name"])], "#0284c7")
	if view_mode == ViewMode.VIEW_DISTRICT:
		_sync_district_view()
	elif view_mode == ViewMode.VIEW_BUILDING_LOBBY:
		_sync_lobby_view(0.0)
	elif active_space_id == from_space:
		var agent: ChibiAgent = _find_agent_by_id(aid)
		if agent != null:
			_begin_interior_departure(agent, str(target["display_name"]))
	_refresh_roster_hud()


func _begin_interior_departure(agent: ChibiAgent, destination_name: String) -> void:
	var aid: String = agent.agent_id
	var was_entering: bool = _entering_interior_agents.erase(aid)
	_leaving_interior_agents[aid] = true
	if not _is_test_or_headless_mode:
		sim_engine.set_commute_arrival_hold(aid, true)
	if was_entering:
		_set_agent_visibility_at_door(agent, true, 0.15)
	if agent.is_in_group("chibi_agents"):
		agent.remove_from_group("chibi_agents")
	if interaction_ctrl._pressed_agent == agent or interaction_ctrl._dragging_agent == agent:
		interaction_ctrl._cancel_drag_state()
	social_director.cancel_for_agent(aid)
	_clear_target_highlight_for_agent(aid)
	agent.set_bubble("我去%s逛逛，一会儿见~" % destination_name, "happy")
	_walk_through_interior_door(agent, true)


func _walk_through_interior_door(agent: ChibiAgent, leaving: bool) -> void:
	var pending: Dictionary = _leaving_interior_agents if leaving else _entering_interior_agents
	if not agent.is_inside_tree() or not pending.has(agent.agent_id):
		return
	var goal: Vector3 = INTERIOR_DOOR_WAIT_POS
	var face: Vector3 = INTERIOR_DOOR_FACE_POS
	if not leaving:
		goal = agent.find_clear_floor_position(INTERIOR_DOOR_SETTLE_POS, 0.85)
		if not goal.is_finite():
			goal = INTERIOR_DOOR_SETTLE_POS
		face = Vector3(0.0, 0.0, 0.2)
	var callback: Callable = func(reached: bool) -> void:
		_on_interior_door_walk_finished(agent, leaving, reached)
	if not agent.walk_to_point_and_callback(goal, face, callback):
		_on_interior_door_walk_finished(agent, leaving, false)


func _is_using_interior_door(agent_id: String) -> bool:
	return _leaving_interior_agents.has(agent_id) or _entering_interior_agents.has(agent_id)


func _on_interior_door_walk_finished(agent: ChibiAgent, leaving: bool, reached: bool) -> void:
	if not reached:
		var retry: Tween = agent.create_tween()
		retry.tween_interval(0.45)
		retry.tween_callback(_walk_through_interior_door.bind(agent, leaving))
		return
	var aid: String = agent.agent_id
	if leaving:
		var departure: Tween = agent.create_tween()
		departure.tween_interval(0.28)
		departure.tween_callback(_animate_room_door.bind(68.0))
		departure.tween_callback(_set_agent_visibility_at_door.bind(agent, false, 0.26))
		departure.tween_interval(0.26)
		departure.tween_callback(_finish_interior_departure.bind(agent))
	elif _entering_interior_agents.erase(aid):
		agent.add_to_group("chibi_agents")
		var state: _ResidentStateType = sim_engine.get_resident(aid)
		agent.set_bubble("我回来啦~" if state.home_space_id == active_space_id else "打扰啦~", "happy")
		if state.pause_reason == "door_entry":
			sim_engine.set_resident_paused(aid, false)
		_animate_room_door(0.0)
		if not _pending_interior_arrivals.is_empty():
			_sync_interior_residents()


func _finish_interior_departure(agent: ChibiAgent) -> void:
	var aid: String = agent.agent_id
	_leaving_interior_agents.erase(aid)
	_despawn_3d_agent_visual_only(agent)
	_animate_room_door(0.0)
	if not _is_test_or_headless_mode:
		sim_engine.set_commute_arrival_hold(aid, false)
	_sync_interior_residents()
	_refresh_hud()


func _animate_room_door(angle_deg: float) -> void:
	if not is_instance_valid(_interior_door_hinge):
		var leaf: MeshInstance3D = room_builder.get_node_or_null("DoorLeaf") as MeshInstance3D
		if leaf == null:
			return
		_interior_door_hinge = Node3D.new()
		_interior_door_hinge.name = "InteriorDoorHinge"
		_interior_door_hinge.position = leaf.position + Vector3(0.0, 0.0, 0.45)
		room_builder.add_child(_interior_door_hinge)
		# The room shell is solid. Recess the jamb visually while retaining its collision.
		var jamb: MeshInstance3D = MeshInstance3D.new()
		var panel: BoxMesh = BoxMesh.new()
		panel.size = Vector3(0.026, 2.12, 0.87)
		jamb.mesh = panel
		var material: StandardMaterial3D = StandardMaterial3D.new()
		material.albedo_color = Color("#544638")
		jamb.material_override = material
		jamb.position = leaf.position + Vector3(-0.004, 0.0, 0.0)
		room_builder.add_child(jamb)
		for part_name: String in ["DoorLeaf", "DoorPanelTop", "DoorPanelBot", "DoorKnobBase", "DoorKnob"]:
			var part: Node3D = room_builder.get_node(part_name) as Node3D
			part.reparent(_interior_door_hinge)
	if _interior_door_tween != null:
		_interior_door_tween.kill()
	_interior_door_tween = _interior_door_hinge.create_tween().set_trans(Tween.TRANS_SINE)
	_interior_door_tween.tween_property(_interior_door_hinge, "rotation:y", deg_to_rad(angle_deg), 0.25)


func _set_agent_visibility_at_door(agent: ChibiAgent, showing: bool, duration: float) -> void:
	var transparency: float = 0.0 if showing else 1.0
	var meshes: Array[Node] = agent.find_children("*", "MeshInstance3D", true, false)
	if duration <= 0.0:
		for mesh: MeshInstance3D in meshes:
			mesh.transparency = transparency
		return
	var fade: Tween = agent.create_tween().set_parallel(true)
	for mesh: MeshInstance3D in meshes:
		fade.tween_property(mesh, "transparency", transparency, duration)


func _on_resident_space_changed(aid: String, old_space: String, new_space: String) -> void:
	if _changing_world_view:
		return
	_street_arrival_holds.erase(aid)
	if view_mode == ViewMode.VIEW_DISTRICT:
		_sync_district_view()
	elif view_mode == ViewMode.VIEW_BUILDING_LOBBY:
		_sync_lobby_view(0.0)
	elif active_space_id == new_space or active_space_id == old_space:
		_sync_interior_residents(aid if active_space_id == new_space else "")
	_refresh_roster_hud()


func _on_resident_locate_requested(aid: String) -> void:
	var state: _ResidentStateType = sim_engine.get_resident(aid)
	if _is_view_transitioning or state == null or not sim_engine.world_mode_enabled:
		return
	hud.close_all_drawers()
	if state.is_commuting:
		_world_diary_agent_id = aid
		var destination: Dictionary = _WorldCatalogType.get_space(state.commute_target_space)
		transition_to_district_view(str(destination["district_id"]), str(destination["building_id"]))
		return
	if view_mode != ViewMode.VIEW_INTERIOR or active_space_id != state.current_space_id:
		await transition_to_interior_space(state.current_space_id)
	var agent: ChibiAgent = _find_agent_by_id(aid)
	if agent != null:
		_set_hud_focus_agent(agent)
	else:
		_world_diary_agent_id = aid
		_refresh_hud()


func _on_resident_invite_to_space_requested(aid: String) -> void:
	if view_mode != ViewMode.VIEW_INTERIOR or not sim_engine.world_mode_enabled:
		return
	var result: Dictionary = sim_engine.invite_resident_to_space(aid, active_space_id, false)
	var state: _ResidentStateType = sim_engine.get_resident(aid)
	if state != null:
		_record_log("邀请", "%s · %s" % [state.display_name, str(result.get("reason", ""))], "#0284c7")


func _unhandled_input(event: InputEvent) -> void:
	if _is_view_transitioning or view_mode == ViewMode.VIEW_VALLEY:
		return
	if view_mode == ViewMode.VIEW_DISTRICT and event is InputEventMouse:
		_handle_district_mouse_input(event as InputEventMouse)
		return
	if view_mode == ViewMode.VIEW_BUILDING_LOBBY and event is InputEventMouse:
		_handle_lobby_mouse_input(event as InputEventMouse)
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if not _world_pointer_modal_open() and not hud.is_furniture_popup_open() and not hud.is_any_drawer_open():
			if camera_rig.is_zoomed_or_focused():
				camera_rig.reset_to_overview()
				get_viewport().set_input_as_handled()


func _world_pointer_modal_open() -> bool:
	return hud.modal_backdrop.visible or hud.is_unit_picker_open()


func _district_pointer_blocked() -> bool:
	var hovered: Control = get_viewport().gui_get_hovered_control()
	return _world_pointer_modal_open() or (hovered != null and hovered.mouse_filter != Control.MOUSE_FILTER_IGNORE)


func _handle_district_mouse_input(event: InputEventMouse) -> void:
	if _district_pointer_blocked():
		return
	if event is InputEventMouseMotion:
		if event.button_mask == 0:
			_set_district_hover(_pick_district_building(event.position))
		else:
			_set_district_hover("")
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_district_lmb_down = true
			_street_pressed_id = _pick_pedestrian(event.position)
			_cat_pressed = district_builder.street_life.pick(camera_rig.camera, event.position) if district_builder.street_life != null else -1
			_district_lmb_press_pos = event.position
		else:
			var clicked: bool = _district_lmb_down and event.position.distance_to(_district_lmb_press_pos) <= 10.0
			_district_lmb_down = false
			if clicked:
				if _cat_pressed >= 0:
					_pet_cat(_cat_pressed)
				elif _street_walkers.has(_street_pressed_id):
					_greet_pedestrian(_street_pressed_id)
				else:
					_handle_district_building_click(_pick_district_building(event.position), event.position)
			_street_pressed_id = ""
		get_viewport().set_input_as_handled()


func _pick_district_building(screen_pos: Vector2) -> String:
	var cam: Camera3D = camera_rig.camera
	return district_builder.pick_building_from_ray(cam.project_ray_origin(screen_pos), cam.project_ray_normal(screen_pos))


func _set_district_hover(building_id: String) -> void:
	if _district_hovered_building_id == building_id:
		return
	district_builder.set_building_hovered(_district_hovered_building_id, false)
	_district_hovered_building_id = building_id
	district_builder.set_building_hovered(building_id, true)


func _handle_district_building_click(building_id: String, screen_pos: Vector2) -> void:
	if _is_view_transitioning:
		return
	if building_id.is_empty():
		hud.hide_unit_picker()
		_picker_building_id = ""
		return
	if view_mode != ViewMode.VIEW_DISTRICT or not district_builder.hero_buildings.has(building_id):
		return
	var building: Dictionary = _WorldCatalogType.get_building(building_id)
	var spaces: PackedStringArray = building["unit_space_ids"]
	if _BuildingLobbyBuilderType.is_multi_unit_building(building_id):
		var focus_pos: Vector3 = district_builder.get_building_focus_anchor(building_id)
		transition_to_building_lobby(building_id, focus_pos)
	elif spaces.size() == 1 and spaces[0] != "outdoor_park":
		transition_to_interior_space(spaces[0], building_id)
	elif not spaces.is_empty():
		_picker_building_id = building_id
		_picker_screen_pos = screen_pos
		_picker_last_signature = ""
		_update_unit_picker()


func _handle_lobby_mouse_input(event: InputEventMouse) -> void:
	if _district_pointer_blocked():
		_set_lobby_hover("")
		return
	if event is InputEventMouseMotion:
		if event.button_mask == 0:
			_set_lobby_hover(_pick_lobby_door(event.position))
		else:
			_set_lobby_hover("")
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_lobby_lmb_down = true
			_lobby_lmb_press_pos = event.position
		else:
			var clicked: bool = _lobby_lmb_down and event.position.distance_to(_lobby_lmb_press_pos) <= 10.0
			_lobby_lmb_down = false
			if clicked:
				_handle_lobby_door_click(_pick_lobby_door(event.position))
		get_viewport().set_input_as_handled()


func _pick_lobby_door(screen_pos: Vector2) -> String:
	if lobby_builder == null or camera_rig == null or camera_rig.camera == null:
		return ""
	var cam: Camera3D = camera_rig.camera
	return lobby_builder.pick_door_from_ray(cam.project_ray_origin(screen_pos), cam.project_ray_normal(screen_pos))


func _set_lobby_hover(door_id: String) -> void:
	var target: String = door_id.strip_edges()
	if _lobby_hovered_door_id == target:
		return
	_lobby_hovered_door_id = target
	if lobby_builder != null:
		lobby_builder.set_door_hovered(target)
	if hud != null:
		hud.set_lobby_door_pin_hovered(target)


func _handle_lobby_door_click(door_id: String) -> void:
	if _is_view_transitioning or view_mode != ViewMode.VIEW_BUILDING_LOBBY or lobby_builder == null:
		return
	var target: String = door_id.strip_edges()
	if target.is_empty():
		return
	if target == _BuildingLobbyBuilderType.EXIT_DOOR_ID:
		lobby_builder.play_door_open_anim(target)
		var exit_pos: Vector3 = lobby_builder.get_door_focus_anchor(target)
		transition_to_district_view(active_district_id, active_lobby_building_id, exit_pos)
		return
	if lobby_builder.get_unit_space_ids().has(target):
		lobby_builder.play_door_open_anim(target)
		transition_to_interior_space(target, active_lobby_building_id)


func _sync_lobby_view(real_delta: float = 0.0) -> void:
	if lobby_builder == null or not lobby_builder.is_lobby_active():
		return
	var unit_ids: PackedStringArray = lobby_builder.get_unit_space_ids()
	var sig_parts: PackedStringArray = PackedStringArray([active_lobby_building_id])
	for space_id: String in unit_ids:
		var residents_here: Array[String] = sim_engine.get_residents_in_space(space_id)
		sig_parts.append("%s:%s" % [space_id, ",".join(residents_here)])
	for commute: Dictionary in sim_engine.get_commuting_residents():
		var from_s: String = String(commute.get("from_space", ""))
		var to_s: String = String(commute.get("to_space", ""))
		if unit_ids.has(from_s) or unit_ids.has(to_s):
			sig_parts.append("c:%s:%s>%s" % [String(commute.get("agent_id", "")), from_s, to_s])

	var sig: String = "|".join(sig_parts)
	if sig != _hud_last_lobby_sig:
		_hud_last_lobby_sig = sig
		var pin_items: Array[Dictionary] = []
		var binfo: Dictionary = _WorldCatalogType.get_building(active_lobby_building_id)
		var b_accent: Color = binfo.get("accent_color", Color("#128AFA")) as Color
		for space_id: String in unit_ids:
			var residents_here: Array[String] = sim_engine.get_residents_in_space(space_id)
			var occupied: bool = not residents_here.is_empty()
			lobby_builder.set_door_occupied(space_id, occupied)
			var sp: Dictionary = _WorldCatalogType.get_space(space_id)
			var unit_lbl: String = String(sp.get("unit_label", "")).strip_edges()
			var disp_name: String = String(sp.get("display_name", space_id)).strip_edges()
			var pin_title: String = disp_name
			if not unit_lbl.is_empty() and not disp_name.begins_with(unit_lbl):
				var paren_idx: int = disp_name.find("（")
				if paren_idx > 0:
					pin_title = "%s · %s" % [unit_lbl, disp_name.substr(paren_idx + 1).trim_suffix("）")]
				else:
					pin_title = "%s · %s" % [unit_lbl, disp_name]
			var colors: Array[Color] = []
			var names: PackedStringArray = PackedStringArray()
			for aid: String in residents_here:
				var st: _ResidentStateType = sim_engine.get_resident(aid)
				var prof_var: Variant = sim_engine.profiles.get(aid, null)
				if prof_var is ChibiProfile:
					colors.append((prof_var as ChibiProfile).accent_color)
				if st != null:
					names.append(st.display_name)
			pin_items.append({
				"door_id": space_id,
				"title": pin_title,
				"is_exit": false,
				"occupied": occupied,
				"accent_color": b_accent,
				"resident_colors": colors,
				"resident_names": names,
			})
		pin_items.append({
			"door_id": _BuildingLobbyBuilderType.EXIT_DOOR_ID,
			"title": "🚪 1F 大门 · 返回大街",
			"is_exit": true,
			"occupied": false,
			"accent_color": Color("#128AFA"),
			"resident_colors": [],
			"resident_names": PackedStringArray(),
		})
		hud.sync_lobby_door_pins(pin_items)
		_sync_lobby_residents()

	var anchors: Dictionary = {}
	for did: String in lobby_builder.get_door_ids():
		anchors[did] = lobby_builder.get_door_pin_anchor_world_pos(did)
	hud.update_lobby_door_pin_positions(camera_rig.camera, anchors)
	_step_lobby_residents(real_delta)


func _sync_lobby_residents() -> void:
	if lobby_builder == null or not lobby_builder.is_lobby_active() or sim_engine == null:
		_clear_lobby_agents()
		return
	var unit_ids: PackedStringArray = lobby_builder.get_unit_space_ids()
	var desired_floor_by_aid: Dictionary = {}

	# 1. Prioritize residents actively commuting from/to units inside this building
	for commute: Dictionary in sim_engine.get_commuting_residents():
		if desired_floor_by_aid.size() >= MAX_LOBBY_AGENTS:
			break
		var aid: String = String(commute.get("agent_id", ""))
		if aid.is_empty() or desired_floor_by_aid.has(aid):
			continue
		var from_s: String = String(commute.get("from_space", ""))
		var to_s: String = String(commute.get("to_space", ""))
		if unit_ids.has(from_s):
			desired_floor_by_aid[aid] = lobby_builder.get_door_floor(from_s)
		elif unit_ids.has(to_s):
			desired_floor_by_aid[aid] = 1

	# 2. Fill remaining hallway presence slots with residents currently home in this building
	for space_id: String in unit_ids:
		if desired_floor_by_aid.size() >= MAX_LOBBY_AGENTS:
			break
		var floor_idx: int = lobby_builder.get_door_floor(space_id)
		for aid: String in sim_engine.get_residents_in_space(space_id):
			if desired_floor_by_aid.size() >= MAX_LOBBY_AGENTS:
				break
			if not desired_floor_by_aid.has(aid):
				desired_floor_by_aid[aid] = floor_idx

	# Despawn stale hallway agents
	for existing_aid_var: Variant in _lobby_agents.keys():
		var existing_aid: String = String(existing_aid_var)
		if not desired_floor_by_aid.has(existing_aid):
			_despawn_lobby_agent(existing_aid)

	# Spawn new hallway agents on their assigned floors
	var floor_slot_counts: Dictionary = {}
	for aid_var: Variant in desired_floor_by_aid.keys():
		var aid: String = String(aid_var)
		var floor_idx: int = int(desired_floor_by_aid[aid])
		var slot_idx: int = int(floor_slot_counts.get(floor_idx, 0))
		floor_slot_counts[floor_idx] = slot_idx + 1
		if _lobby_agents.has(aid):
			continue
		var prof_var: Variant = sim_engine.profiles.get(aid, null)
		if not (prof_var is ChibiProfile):
			continue
		var patrol_pts: Array[Vector3] = lobby_builder.get_hallway_patrol_points(floor_idx)
		if patrol_pts.is_empty():
			patrol_pts.append(lobby_builder.get_hallway_floor_pos(floor_idx, 0.0))
		var start_idx: int = posmod(slot_idx, patrol_pts.size())
		var start_pos: Vector3 = patrol_pts[start_idx]
		var agent: ChibiAgent = ChibiAgent.new()
		agent.agent_id = aid
		agent.character_profile = prof_var as ChibiProfile
		agent.position = start_pos
		agent.time_scale = time_scale
		_apply_agent_gameplay_pace(agent)
		add_child(agent)
		agent.collision_layer = 0
		agent.collision_mask = 0
		agent.set_umbrella_active(false)
		agent.set_bubble("", "normal")
		_lobby_agents[aid] = agent
		var next_idx: int = (start_idx + 1) % patrol_pts.size()
		_lobby_agent_patrol[aid] = {
			"floor": floor_idx,
			"pts": patrol_pts,
			"idx": next_idx,
			"wait": randf_range(0.8, 2.2),
			"walking": false,
		}


func _step_lobby_residents(real_delta: float) -> void:
	if real_delta <= 0.0 or _lobby_agents.is_empty():
		return
	var dt: float = clampf(real_delta, 0.0, 0.15)
	for aid_var: Variant in _lobby_agents.keys():
		var aid: String = String(aid_var)
		var ag_var: Variant = _lobby_agents.get(aid, null)
		if not (ag_var is ChibiAgent) or not is_instance_valid(ag_var):
			continue
		var ag: ChibiAgent = ag_var as ChibiAgent
		var p_var: Variant = _lobby_agent_patrol.get(aid, null)
		if not (p_var is Dictionary):
			continue
		var patrol: Dictionary = p_var as Dictionary
		var pts_var: Variant = patrol.get("pts", [])
		if not (pts_var is Array):
			continue
		var pts: Array = pts_var as Array
		if pts.size() < 2:
			continue

		var wait_t: float = float(patrol.get("wait", 0.0))
		if wait_t > 0.0:
			patrol["wait"] = wait_t - dt
			if bool(patrol.get("walking", false)):
				patrol["walking"] = false
				ag._play_idle_anim()
			ag.rotation.y = lerp_angle(ag.rotation.y, 0.0, clampf(dt * 4.5, 0.0, 1.0))
			continue

		var idx: int = clampi(int(patrol.get("idx", 0)), 0, pts.size() - 1)
		var target_pt: Vector3 = pts[idx] as Vector3
		var to_pt: Vector3 = Vector3(target_pt.x - ag.global_position.x, 0.0, target_pt.z - ag.global_position.z)
		var dist: float = to_pt.length()
		var walk_speed: float = 0.62 * maxf(0.5, time_scale)
		if dist <= 0.08:
			ag.global_position = target_pt
			patrol["idx"] = (idx + 1) % pts.size()
			patrol["wait"] = randf_range(2.0, 4.2)
			patrol["walking"] = false
			ag._play_idle_anim()
		else:
			var move_dir: Vector3 = to_pt / dist
			var step_len: float = minf(dist, walk_speed * dt)
			var next_pos: Vector3 = ag.global_position + move_dir * step_len
			next_pos.y = target_pt.y
			ag.global_position = next_pos
			var target_yaw: float = atan2(move_dir.x, move_dir.z)
			ag.rotation.y = lerp_angle(ag.rotation.y, target_yaw, clampf(dt * 8.0, 0.0, 1.0))
			if not bool(patrol.get("walking", false)):
				patrol["walking"] = true
			ag._play_walk_anim(walk_speed)


func _despawn_lobby_agent(aid: String) -> void:
	var ag_var: Variant = _lobby_agents.get(aid, null)
	_lobby_agents.erase(aid)
	_lobby_agent_patrol.erase(aid)
	if ag_var is ChibiAgent:
		var ag: ChibiAgent = ag_var as ChibiAgent
		if is_instance_valid(ag):
			if hud != null:
				hud.remove_agent_bubble(aid)
			if ag.get_parent() != null:
				ag.get_parent().remove_child(ag)
			ag.queue_free()


func _clear_lobby_agents() -> void:
	for aid_var: Variant in _lobby_agents.keys():
		_despawn_lobby_agent(String(aid_var))
	_lobby_agents.clear()
	_lobby_agent_patrol.clear()


func _update_unit_picker() -> void:
	var building: Dictionary = _WorldCatalogType.get_building(_picker_building_id)
	var units: Array[Dictionary] = []
	var signature: PackedStringArray = PackedStringArray([_picker_building_id])
	for space_id: String in building["unit_space_ids"]:
		var space: Dictionary = _WorldCatalogType.get_space(space_id)
		var residents_here: Array[Dictionary] = []
		var is_open: bool = _WorldCatalogType.is_space_open(space_id, sim_engine.game_minutes / 60.0)
		signature.append("%s:%s" % [space_id, is_open])
		for aid: String in sim_engine.get_residents_in_space(space_id):
			var state: _ResidentStateType = sim_engine.get_resident(aid)
			var profile: ChibiProfile = sim_engine.profiles[aid]
			var action: String = str(state.active_task.get("action", ""))
			var label: String = state.display_name
			if not action.is_empty():
				label += " · %s" % HUD.action_to_cn(action)
			signature.append("%s:%s" % [aid, action])
			residents_here.append({"label": label, "accent_color": profile.accent_color})
		units.append({
			"space_id": space_id, "unit_label": space["unit_label"], "display_name": space["display_name"],
			"residents": residents_here, "is_open": is_open,
		})
	var sig: String = "|".join(signature)
	if sig == _picker_last_signature:
		return
	_picker_last_signature = sig
	var building_types: Dictionary = {"apartment": "公寓", "clubhouse": "社团楼", "outdoor_plaza": "公园"}
	var type_name: String = str(building_types.get(building["building_type"], "入口"))
	hud.show_unit_picker("%s  ·  %s" % [building["display_name"], type_name], units, _picker_screen_pos)


func _sync_district_view(real_delta: float = 0.0) -> void:
	var hour: float = sim_engine.game_minutes / 60.0
	var commuters: Array[Dictionary] = sim_engine.get_commuting_residents()
	var event: Dictionary = sim_engine.get_active_town_event()
	var signature: PackedStringArray = PackedStringArray([str(commuters.size()), str(event.get("event_id", ""))])
	for state: _ResidentStateType in sim_engine.residents.values():
		signature.append("%s:%s" % [state.agent_id, "" if state.is_commuting else state.current_space_id])
	for district_id: String in _WorldCatalogType.get_all_district_ids():
		for building: Dictionary in _WorldCatalogType.get_enterable_buildings(district_id):
			for space_id: String in building["unit_space_ids"]:
				signature.append(str(_WorldCatalogType.is_space_open(space_id, hour)))

	var sig: String = "|".join(signature)
	if sig != _hud_last_world_sig:
		_hud_last_world_sig = sig
		_refresh_district_occupancy(hour, commuters.size(), event)
	hud.update_building_pin_screen_positions(camera_rig.camera, district_builder.hero_pin_anchors)
	if hud.is_unit_picker_open() and not _picker_building_id.is_empty() and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_update_unit_picker()
	_sync_street_walkers(commuters, real_delta)


func _refresh_district_occupancy(hour: float, commuting_total: int, event: Dictionary) -> void:
	var counts_by_district: Dictionary = {}
	var town_buildings: Array[Dictionary] = []
	for district_id: String in _WorldCatalogType.get_all_district_ids():
		var occupancy: Dictionary = sim_engine.get_district_occupancy_summary(district_id)
		counts_by_district[district_id] = occupancy["total_residents"]
		town_buildings.append_array(occupancy["buildings"])
	hud.update_district_nav_bar(active_district_id, counts_by_district, commuting_total)

	var pin_items: Array[Dictionary] = []
	var event_building_id: String = str(event.get("venue_building_id", ""))
	for occupancy: Dictionary in town_buildings:
		var building_id: String = str(occupancy["building_id"])
		var building: Dictionary = _WorldCatalogType.get_building(building_id)
		var resident_count: int = int(occupancy["total_residents"])
		var colors: Array[Color] = []
		var is_open: bool = false
		for unit: Dictionary in occupancy["units"]:
			is_open = is_open or _WorldCatalogType.is_space_open(str(unit["space_id"]), hour)
			for snapshot: Dictionary in unit["residents"]:
				var profile: ChibiProfile = sim_engine.profiles[snapshot["agent_id"]]
				colors.append(profile.accent_color)
		district_builder.set_building_window_lit(building_id, resident_count > 0)
		var pin: Dictionary = {
			"building_id": building_id, "display_name": building["display_name"], "building_type": building["building_type"],
			"resident_colors": colors, "resident_count": resident_count, "is_open": is_open, "accent_color": building["accent_color"],
		}
		if building_id == event_building_id:
			pin["event_icon"] = str(event["icon"])
			pin["event_title"] = str(event["title"])
		pin_items.append(pin)
	hud.sync_district_building_pins(pin_items)


func _sync_street_walkers(commuters: Array[Dictionary], real_delta: float) -> void:
	var visible_ids: Dictionary[String, bool] = {}
	var nav_ready: bool = _is_view_navigation_ready()
	for commute: Dictionary in commuters:
		if visible_ids.size() >= MAX_STREET_WALKERS:
			break
		var aid: String = str(commute["agent_id"])
		visible_ids[aid] = true
		if _enable_street_arrival_hold and not _street_arrival_holds.has(aid):
			sim_engine.set_commute_arrival_hold(aid, true)
			_street_arrival_holds[aid] = true
		if nav_ready:
			_sync_commuting_walker(aid, commute)
	for aid: String in sim_engine.get_residents_in_space("outdoor_park"):
		if visible_ids.size() >= MAX_STREET_WALKERS:
			break
		visible_ids[aid] = true
		if nav_ready:
			_sync_park_walker(aid, real_delta)
	for aid: String in _street_walkers.keys():
		if not visible_ids.has(aid):
			_despawn_3d_agent_visual_only(_street_walkers[aid])


func _sync_commuting_walker(aid: String, commute: Dictionary) -> void:
	var group_id: String = str(commute.get("buddy_group_id", ""))
	var partner_id: String = str(commute.get("buddy_partner_id", ""))
	var target: String = "%s>%s|%s" % [commute["from_space"], commute["to_space"], group_id]
	if _street_walker_targets.get(aid) == target:
		return
	var origin: Dictionary = _WorldCatalogType.get_space(str(commute["from_space"]))
	var destination: Dictionary = _WorldCatalogType.get_space(str(commute["to_space"]))
	var from: Vector3 = district_builder.get_door_world_pos(str(origin["building_id"]))
	var to: Vector3 = district_builder.get_door_world_pos(str(destination["building_id"]))
	var same_door: bool = from.is_equal_approx(to)
	var map: RID = get_world_3d().navigation_map
	if not group_id.is_empty():
		from = _get_buddy_lane_point(map, from, aid > partner_id)
		to = _get_buddy_lane_point(map, to, aid > partner_id)
	var walker: ChibiAgent = _street_walkers.get(aid)
	var first_leg: Vector3 = Vector3.INF
	var progress: float = clampf(float(commute["progress"]), 0.0, 0.92)
	if walker == null:
		var start: Vector3 = from
		if same_door:
			var turnaround: Vector3 = from + (Vector3.BACK if group_id.is_empty() else Vector3.RIGHT) * 1.15
			turnaround = NavigationServer3D.map_get_closest_point(map, turnaround)
			if progress < 0.5:
				first_leg = turnaround
			start = from.lerp(turnaround, 1.0 - absf(progress * 2.0 - 1.0))
		elif progress > 0.04:
			var path: PackedVector3Array = NavigationServer3D.map_get_path(map, from, to, true)
			if path.size() >= 2:
				start = _sample_street_path(path, progress)
		walker = _spawn_street_walker(aid, start)
	_clear_street_collision_exceptions(walker)
	var partner: ChibiAgent = _street_walkers.get(partner_id)
	if partner != null:
		walker.add_collision_exception_with(partner)
		partner.add_collision_exception_with(walker)
	_park_stroll_timers.erase(aid)
	_street_walker_targets[aid] = target
	_walk_street_commute(walker, to, first_leg)


func _get_buddy_lane_point(map: RID, point: Vector3, outside_lane: bool) -> Vector3:
	# Leave a margin north of the curb before snapping each lane to the baked mesh.
	point.z = minf(point.z, NORTH_SIDEWALK_WALK_LIMIT - BUDDY_WALK_OFFSET)
	if outside_lane:
		point.z += BUDDY_WALK_OFFSET
	return NavigationServer3D.map_get_closest_point(map, point)


func _clear_street_collision_exceptions(walker: ChibiAgent) -> void:
	for other: PhysicsBody3D in walker.get_collision_exceptions():
		walker.remove_collision_exception_with(other)
		other.remove_collision_exception_with(walker)


func _sample_street_path(path: PackedVector3Array, progress: float) -> Vector3:
	var total_length: float = 0.0
	for i: int in range(1, path.size()):
		total_length += path[i - 1].distance_to(path[i])
	var remaining: float = total_length * progress
	for i: int in range(1, path.size()):
		var length: float = path[i - 1].distance_to(path[i])
		if length > 0.0 and remaining <= length:
			return path[i - 1].lerp(path[i], remaining / length)
		remaining -= length
	return path[-1]


func _spawn_street_walker(aid: String, spawn_pos: Vector3) -> ChibiAgent:
	var walker: ChibiAgent = ChibiAgent.new()
	walker.agent_id = aid
	walker.character_profile = sim_engine.profiles[aid]
	walker.position = spawn_pos
	walker.time_scale = time_scale
	_apply_agent_gameplay_pace(walker)
	add_child(walker)
	walker.set_umbrella_active(sim_engine.get_weather_id() == "rainy", walker.character_profile.accent_color)
	walker.set_bubble("", "normal")
	walker.bubble_changed.connect(func(txt: String, emo: String) -> void:
		if txt.is_empty():
			hud.remove_agent_bubble(aid)
		else:
			hud.set_agent_bubble(aid, txt, emo)
	)
	_street_walkers[aid] = walker
	return walker


func _walk_street_commute(walker: ChibiAgent, door: Vector3, first_leg: Vector3 = Vector3.INF) -> void:
	var has_first_leg: bool = first_leg.is_finite()
	var goal: Vector3 = first_leg if has_first_leg else door
	walker.walk_to_point_and_callback(goal, door + Vector3.FORWARD * 1.2, func(reached: bool) -> void:
		if not reached:
			var retry: Tween = walker.create_tween()
			retry.tween_interval(0.6)
			retry.tween_callback(_walk_street_commute.bind(walker, door, first_leg))
		elif has_first_leg:
			_walk_street_commute(walker, door)
		elif _street_arrival_holds.has(walker.agent_id):
			var pause: Tween = walker.create_tween()
			pause.tween_interval(0.25)
			var state: _ResidentStateType = sim_engine.get_resident(walker.agent_id)
			if state.commute_target_space != "outdoor_park":
				pause.tween_callback(_set_agent_visibility_at_door.bind(walker, false, 0.20))
				pause.tween_interval(0.20)
			pause.tween_callback(_complete_street_commute.bind(walker.agent_id))
	, "street_commute")


func _complete_street_commute(aid: String) -> void:
	if view_mode == ViewMode.VIEW_DISTRICT and _street_arrival_holds.erase(aid):
		sim_engine.complete_held_commute(aid)


func _sync_park_walker(aid: String, real_delta: float) -> void:
	var door: Vector3 = district_builder.get_door_world_pos("bldg_plaza_park")
	var walker: ChibiAgent = _street_walkers.get(aid)
	if walker == null:
		var start: Vector3 = door + Vector3(randf_range(-1.7, 1.7), 0.0, randf_range(0.3, 1.2))
		var map: RID = get_world_3d().navigation_map
		walker = _spawn_street_walker(aid, NavigationServer3D.map_get_closest_point(map, start))
	if not _park_stroll_timers.has(aid):
		_clear_street_collision_exceptions(walker)
		_street_walker_targets[aid] = "park"
		_park_stroll_timers[aid] = randf_range(18.0, 28.0)
		return
	if walker._is_moving:
		return
	_park_stroll_timers[aid] -= real_delta
	if _park_stroll_timers[aid] > 0.0:
		return
	_park_stroll_timers[aid] = randf_range(18.0, 28.0)
	var x_offset: float = randf_range(0.9, 1.8)
	if walker.global_position.x > door.x:
		x_offset = -x_offset
	var goal: Vector3 = door + Vector3(x_offset, 0.0, randf_range(0.55, 1.65))
	walker.move_to(goal, door, "park", "wander")


func _step_street_social(real_delta: float) -> void:
	_street_encounter_clock += real_delta
	for aid: String in _street_bubble_timers.keys():
		var remaining: float = _street_bubble_timers[aid] - real_delta
		if remaining <= 0.0:
			_street_bubble_timers.erase(aid)
			_street_walkers[aid].set_bubble("", "normal")
		else:
			_street_bubble_timers[aid] = remaining
			if remaining < STREET_BUBBLE_FADE:
				hud.set_agent_bubble_opacity(aid, remaining / STREET_BUBBLE_FADE)
	for aid: String in _street_pending_replies.keys():
		var reply: Dictionary = _street_pending_replies[aid]
		if _street_encounter_clock >= float(reply["due"]):
			_street_pending_replies.erase(aid)
			_show_street_line(_street_walkers[aid], reply["line"], reply["emote"])
	for group_id: String in _buddy_chatted_groups.keys():
		if not sim_engine.active_buddy_groups.has(group_id):
			_buddy_chatted_groups.erase(group_id)
	for pair_key: String in _street_encounter_cooldowns.keys():
		if _street_encounter_clock >= _street_encounter_cooldowns[pair_key]:
			_street_encounter_cooldowns.erase(pair_key)
	if _street_walkers.size() < 2:
		return

	var active_event: Dictionary = sim_engine.get_active_town_event()
	var weather_id: String = sim_engine.get_weather_id()
	var groups_by_walker: Dictionary[String, String] = {}
	for group_id: String in sim_engine.active_buddy_groups:
		var group: Dictionary = sim_engine.active_buddy_groups[group_id]
		var members: Array[String] = group["members"]
		for aid: String in members:
			if _street_walkers.has(aid) and not sim_engine.get_buddy_group_for_resident(aid).is_empty():
				groups_by_walker[aid] = group_id
		var leader: ChibiAgent = _street_walkers.get(members[0])
		var partner: ChibiAgent = _street_walkers.get(members[1])
		if (_buddy_chatted_groups.has(group_id) or groups_by_walker.get(members[0]) != group_id
				or groups_by_walker.get(members[1]) != group_id or not _can_start_street_exchange(leader, partner, 2.8)):
			continue
		var target_space: String = group["target_space"]
		var venue: Dictionary = _WorldCatalogType.get_space(target_space)
		var event_title: String = ""
		if active_event.get("venue_space_id") == target_space:
			event_title = str(active_event["title"])
		var lines: PackedStringArray = social_director.pick_buddy_walk_dialogue(leader.agent_id, partner.agent_id,
			str(venue.get("display_name", "")), weather_id, event_title)
		_buddy_chatted_groups[group_id] = true
		_start_street_exchange(leader, partner, lines, 1.8, "heart")

	var walker_ids: Array[String] = _street_walkers.keys()
	walker_ids.sort()
	for i: int in walker_ids.size():
		var first: ChibiAgent = _street_walkers[walker_ids[i]]
		if not first._is_moving:
			continue
		var group_id: String = str(groups_by_walker.get(first.agent_id, ""))
		for j: int in range(i + 1, walker_ids.size()):
			var second: ChibiAgent = _street_walkers[walker_ids[j]]
			if not second._is_moving or (not group_id.is_empty() and groups_by_walker.get(second.agent_id) == group_id):
				continue
			var pair_key: String = "%s|%s" % [first.agent_id, second.agent_id]
			if _street_encounter_cooldowns.has(pair_key) or not _can_start_street_exchange(first, second, 1.65):
				continue
			_street_encounter_cooldowns[pair_key] = _street_encounter_clock + 45.0
			var lines: PackedStringArray = social_director.pick_street_passing_greeting(first.agent_id, second.agent_id, weather_id)
			_start_street_exchange(first, second, lines, 1.2, "note")
			sim_engine.rel_graph.adjust_affinity(first.agent_id, second.agent_id, 0.8, "街头擦肩打招呼", sim_engine.current_day)
			_record_log("街头偶遇", "%s和%s擦肩时打了个招呼。" % [first.character_profile.display_name,
				second.character_profile.display_name], "#63729A")
			break


func _can_start_street_exchange(first: ChibiAgent, second: ChibiAgent, max_distance: float) -> bool:
	return first.global_position.distance_squared_to(second.global_position) <= max_distance * max_distance \
		and not _street_bubble_timers.has(first.agent_id) and not _street_bubble_timers.has(second.agent_id) \
		and not _street_pending_replies.has(first.agent_id) and not _street_pending_replies.has(second.agent_id)


func _start_street_exchange(first: ChibiAgent, second: ChibiAgent, lines: PackedStringArray, reply_delay: float, reply_emote: String) -> void:
	_show_street_line(first, lines[0], "note")
	_street_pending_replies[second.agent_id] = {"due": _street_encounter_clock + reply_delay,
		"line": lines[1], "emote": reply_emote}


func _show_street_line(walker: ChibiAgent, line: String, emote: String) -> void:
	walker.set_bubble(line, "happy")
	_street_bubble_timers[walker.agent_id] = STREET_BUBBLE_DURATION
	if walker.emote_fx != null:
		walker.emote_fx.show_emote(emote)


func _is_view_navigation_ready() -> bool:
	if _view_nav_previous_iteration < 0:
		return true
	var map: RID = get_world_3d().navigation_map
	var iteration: int = NavigationServer3D.map_get_iteration_id(map)
	if iteration <= 0 or iteration == _view_nav_previous_iteration:
		return false
	# The previous region can disappear a navigation iteration before the new one is ready.
	var region: NavigationRegion3D = room_builder.nav_region
	var probe: Vector3 = Vector3(0.05, 0.0, 0.65)
	if view_mode == ViewMode.VIEW_DISTRICT:
		region = district_builder.nav_region
		probe = district_builder.get_transit_stop_world_pos()
	elif view_mode == ViewMode.VIEW_BUILDING_LOBBY and lobby_builder != null:
		region = lobby_builder.get_navigation_region()
		probe = lobby_builder.get_hallway_floor_pos(1)
	if region == null or not is_instance_valid(region):
		return false
	if NavigationServer3D.map_get_closest_point_owner(map, probe) != region.get_rid():
		return false
	if view_mode == ViewMode.VIEW_INTERIOR and not room_builder.navigation_matches_room(map):
		return false
	_view_nav_previous_iteration = -1
	return true


func _process(delta: float) -> void:
	if view_mode == ViewMode.VIEW_VALLEY:
		var running := valley_hud.mode.is_empty() or valley_hud is SeasonHUD and valley_hud.mode=="follow"
		if running:
			sim_engine.step(delta * valley_hud.speed * 0.75, delta, {}, false)
		valley_world.tick(delta,valley_hud.speed,running)
		valley_hud.tick(delta)
		_sync_world_audio()
		return
	valley_button.disabled = post.shade.visible or _is_view_transitioning or _post_busy or hud.modal_backdrop.visible
	post.office_button.disabled = _is_view_transitioning or _post_busy or hud.modal_backdrop.visible or hud.is_unit_picker_open() or interaction_ctrl._dragging_agent != null
	var sim_pace: float = 1.0 if _is_test_or_headless_mode else GAMEPLAY_SIM_PACE
	var dt: float = delta * time_scale * sim_pace
	if view_mode == ViewMode.VIEW_DISTRICT:
		sim_engine.step(dt, delta, {}, false)
		_sync_world_audio()
		district_builder.update_time_of_day(sim_engine.game_minutes / 60.0)
		if district_builder.street_life != null:
			district_builder.street_life.advance(delta * time_scale, sim_engine.current_day, district_builder.lighting.lamps, _street_walkers)
		if _district_pointer_blocked():
			_set_district_hover("")
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_district_lmb_down = false
		_sync_district_camera_location()
		_sync_district_view(delta)
		_step_street_social(delta)
		for aid: String in _street_bubble_timers:
			var walker: ChibiAgent = _street_walkers[aid]
			hud.update_agent_bubble_position(aid, camera_rig.camera, walker.get_bubble_anchor_world_pos(), delta, true)
		_refresh_hud()
		return
	if view_mode == ViewMode.VIEW_BUILDING_LOBBY:
		sim_engine.step(dt, delta, {}, false)
		_sync_world_audio()
		if lobby_builder != null:
			lobby_builder.update_time_of_day(sim_engine.game_minutes / 60.0)
		if _district_pointer_blocked():
			_set_lobby_hover("")
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_lobby_lmb_down = false
		_sync_lobby_view(delta)
		_refresh_hud()
		return
	_street_encounter_clock += delta
	if sim_engine != null:
		var flat_snap: Dictionary = _build_furniture_snapshot()
		var snapshot: Dictionary = {active_space_id: flat_snap} if sim_engine.world_mode_enabled else flat_snap
		if not sim_engine.world_mode_enabled or _is_view_navigation_ready():
			sim_engine.step(dt, delta, snapshot, false)
	_sync_world_audio()
	if social_director != null and not _is_view_transitioning:
		if _leaving_interior_agents.is_empty() and _entering_interior_agents.is_empty():
			social_director.step(delta, agents)
		else:
			var settled_agents: Array[ChibiAgent] = []
			for agent: ChibiAgent in agents:
				if not _is_using_interior_door(agent.agent_id):
					settled_agents.append(agent)
			social_director.step(delta, settled_agents)

	for ag: ChibiAgent in agents:
		if not is_instance_valid(ag):
			continue
		var st: _ResidentStateType = sim_engine.get_resident(ag.agent_id) if sim_engine != null else null
		if st == null:
			continue
		ag.current_stress = st.stress
		var in_social: bool = social_director != null and social_director.is_in_social_theater(ag.agent_id)
		if not ag.is_being_held and not in_social and st.task_phase == "idle":
			var needs_dismount: bool = (
				ag._is_interacting
				and not ag.is_transitioning()
				and not ag.is_exiting_furniture()
				and not _leaving_interior_agents.has(ag.agent_id)
				and (
					(ag.is_engaged_on_furniture() and ag.get_engaged_furniture() != null)
					or ag._interaction_pose_mode == "window_gaze"
				)
			)
			if needs_dismount:
				ag.set_idle()
			elif not ag._is_moving and not ag.is_engaged_on_furniture() and not _is_agent_speaking(ag) and st.special_emotion_timer <= 0.0:
				var last_sim_emo: String = String(_last_synced_sim_emotion.get(ag.agent_id, ""))
				if st.current_emotion != last_sim_emo:
					_last_synced_sim_emotion[ag.agent_id] = st.current_emotion
					if ag.get_emotion_name() != st.current_emotion:
						ag.set_emotion(st.current_emotion)

	_sync_room_furniture_lights()
	if room_builder != null and sim_engine != null:
		room_builder.update_time_of_day(sim_engine.game_minutes / 60.0)
	_refresh_hud()

	# Update multi-agent floating bubbles across all active residents
	if hud != null:
		var vp: Viewport = get_viewport()
		var active_cam: Camera3D = vp.get_camera_3d() if vp != null else null
		if active_cam == null and camera_rig != null:
			active_cam = camera_rig.camera
		if active_cam != null:
			for ag: ChibiAgent in agents:
				if is_instance_valid(ag):
					hud.update_agent_bubble_position(
						ag.agent_id,
						active_cam,
						ag.get_bubble_anchor_world_pos(),
						delta
					)


func _build_furniture_snapshot() -> Dictionary:
	var snap: Dictionary = {}
	if room_builder != null:
		for raw_fid: Variant in room_builder.furniture_map.keys():
			var fid: String = String(raw_fid)
			var furn: InteractableFurniture = room_builder.get_furniture(fid)
			if furn != null and is_instance_valid(furn):
				var occ: Array[String] = furn.get_occupant_ids()
				snap[fid] = {
					"free_slots": maxi(0, furn.get_slot_count() - occ.size()),
					"occupants": occ,
				}
			else:
				snap[fid] = {
					"free_slots": 0,
					"occupants": [],
				}

	var win_occ: Array[String] = []
	for ag: ChibiAgent in agents:
		if is_instance_valid(ag) and ag._interaction_pose_mode == "window_gaze":
			win_occ.append(ag.agent_id)
	snap["Window_01"] = {
		"free_slots": 0 if win_occ.size() >= 1 else 1,
		"occupants": win_occ,
	}
	return snap


func _sync_room_furniture_lights() -> void:
	if room_builder == null:
		return
	var bed_f: InteractableFurniture = room_builder.get_furniture("Bed_01")
	var desk_f: InteractableFurniture = room_builder.get_furniture("Desk_01")
	room_builder.bed_in_use = bed_f != null and bed_f.get_occupant_ids().size() > 0
	room_builder.desk_in_use = desk_f != null and desk_f.get_occupant_ids().size() > 0


func _is_agent_speaking(agent: ChibiAgent) -> bool:
	return agent != null and is_instance_valid(agent) and agent.face_ctrl != null and agent.face_ctrl.is_speaking


func _set_target_highlight_for_agent(agent_id: String, furn: InteractableFurniture) -> void:
	_clear_target_highlight_for_agent(agent_id)
	if furn != null and is_instance_valid(furn):
		_targeted_furniture_by_agent[agent_id] = furn
		furn.set_targeted(true)


func _clear_target_highlight_for_agent(agent_id: String) -> void:
	if not _targeted_furniture_by_agent.has(agent_id):
		return
	var prev: InteractableFurniture = _targeted_furniture_by_agent[agent_id] as InteractableFurniture
	_targeted_furniture_by_agent.erase(agent_id)
	if prev == null or not is_instance_valid(prev):
		return
	for other_val: Variant in _targeted_furniture_by_agent.values():
		if other_val == prev:
			return
	prev.set_targeted(false)


# =============================================================================
# LifeSimEngine Task Dispatch, 3D Locomotion & Arrival Synchronization
# =============================================================================
func _on_resident_task_assigned(agent_id: String, task: Dictionary, mode: String) -> void:
	if view_mode != ViewMode.VIEW_INTERIOR or _is_using_interior_door(agent_id):
		return
	var agent: ChibiAgent = _find_agent_by_id(agent_id)
	if agent == null or not is_instance_valid(agent) or agent.is_being_held:
		return
	if social_director != null:
		social_director.cancel_for_agent(agent_id)

	var st: _ResidentStateType = sim_engine.get_resident(agent_id)
	var emo: String = st.current_emotion if st != null else agent.get_emotion_name()
	var target_id: String = String(task.get("target", ""))
	var action_name: String = String(task.get("action", "rest"))
	var bubble: String = String(task.get("bubble", "")).strip_edges()

	# Special case: PlayerInteractionController already placed the chibi on the furniture via drag-and-drop.
	# Keep LifeSimEngine's default "interacting" phase so duration ticks immediately without re-walking.
	if mode == "drag_drop" and agent.is_engaged_on_furniture():
		if not bubble.is_empty():
			agent.set_bubble(bubble, emo)
		elif st == null or st.special_emotion_timer <= 0.0:
			agent.set_bubble(_default_action_bubble(agent, action_name), "happy")
		_sync_room_furniture_lights()
		return

	# Regular dispatch: switch kernel phase from default "interacting" to "moving" before transit
	sim_engine.notify_task_moving(agent_id, task)
	_clear_target_highlight_for_agent(agent_id)

	var preserve_recent_reply: bool = (mode == "user" or mode == "negotiation") and bubble.is_empty()
	if not preserve_recent_reply:
		var move_bubble: String = bubble if not bubble.is_empty() else _default_action_bubble(agent, action_name)
		if not move_bubble.is_empty():
			agent.set_bubble(move_bubble, emo)

	if mode == "autonomous" or mode == "plan":
		var char_name: String = st.display_name if st != null else agent_id
		var tag_txt: String = "计划日程" if mode == "plan" else "自主生活"
		_record_log(
			tag_txt,
			"%s前往%s · %s" % [char_name, HUD.target_to_cn(target_id), HUD.action_to_cn(action_name)],
			"#0f766e"
		)

	if target_id == "Room" or action_name == "wander":
		var nav_map: RID = get_world_3d().navigation_map
		var dest: Vector3 = room_builder.get_random_walkable_point(nav_map)
		agent.move_to(dest, dest + Vector3(0.5, 0.0, 0.5), "Room", "wander")
		return

	if target_id == "Window_01" or action_name == "window_gaze":
		var win_slot: Dictionary = room_builder.get_window_gaze_slot()
		var win_pos: Vector3 = win_slot["pos"] as Vector3
		var win_face: Vector3 = win_slot["face_pos"] as Vector3
		agent.move_to(win_pos, win_face, "Window_01", "window_gaze")
		return

	var furn: InteractableFurniture = room_builder.get_furniture(target_id)
	if furn == null:
		sim_engine.notify_task_aborted(agent_id, "找不到目标家具")
		agent.set_idle()
		return

	_set_target_highlight_for_agent(agent_id, furn)
	var moved_ok: bool = false
	var slot_hint: int = int(task.get("slot_hint", -1))
	if slot_hint >= 0 and slot_hint < furn.get_slot_count() and not agent.is_engaged_on_furniture():
		var hint_occ: Array[String] = furn.get_occupant_ids()
		if hint_occ.size() < furn.get_slot_count() or hint_occ.has(agent_id):
			moved_ok = agent.move_to_furniture(furn, action_name)
	else:
		moved_ok = agent.move_to_furniture(furn, action_name)

	if not moved_ok:
		_clear_target_highlight_for_agent(agent_id)
		sim_engine.notify_task_aborted(agent_id, "目标家具暂时满座")
		agent.set_idle()


func _on_resident_arrived(agent: ChibiAgent, target_id: String, action_name: String) -> void:
	if agent == null or not is_instance_valid(agent) or agent.is_being_held:
		return
	var aid: String = agent.agent_id
	if _is_using_interior_door(aid):
		return
	_clear_target_highlight_for_agent(aid)

	var st: _ResidentStateType = sim_engine.get_resident(aid)
	if st == null or st.active_task.is_empty():
		agent.set_idle()
		return
	if String(st.active_task.get("target", "")) != target_id:
		return

	if target_id == "Room" or action_name == "wander":
		var finished_task: Dictionary = st.active_task.duplicate(true)
		sim_engine.notify_resident_arrived(aid, "Room")
		sim_engine.notify_task_completed(aid, finished_task)
		if st.task_phase == "idle":
			agent.set_idle()
		return

	if target_id == "Window_01" or action_name == "window_gaze":
		sim_engine.notify_resident_arrived(aid, "Window_01")
		var win_slot: Dictionary = room_builder.get_window_gaze_slot()
		var yaw_rad: float = float(win_slot.get("yaw_rad", deg_to_rad(-90.0)))
		agent.enter_window_gaze(yaw_rad)
		return

	var furn: InteractableFurniture = room_builder.get_furniture(target_id)
	var can_use: bool = furn != null and (furn.has_free_slot() or furn.get_occupant_ids().has(aid))
	if can_use and agent.enter_furniture_interaction(furn, action_name):
		sim_engine.notify_resident_arrived(aid, target_id)
		_sync_room_furniture_lights()
	else:
		sim_engine.notify_task_aborted(aid, "目标家具已被占用")
		agent.set_idle()


func _on_resident_navigation_failed(agent: ChibiAgent, target_id: String, _action_name: String) -> void:
	if agent == null or not is_instance_valid(agent):
		return
	var aid: String = agent.agent_id
	if _is_using_interior_door(aid):
		return
	_clear_target_highlight_for_agent(aid)
	if sim_engine != null:
		sim_engine.notify_task_aborted(aid, "暂时无法前往%s" % HUD.target_to_cn(target_id))
	if not agent.is_being_held:
		agent.set_idle()
		agent.set_bubble("这边暂时过不去，我先等等。", "normal")


# =============================================================================
# LifeSimEngine & SocialDirector Event Callbacks
# =============================================================================
func _on_sim_day_changed(new_day: int) -> void:
	if hud != null:
		hud.set_day_number(new_day)
	_hud_last_day = new_day
	post.refresh()
	_hud_last_plan_sig = ""
	_record_log("新的一天", "迎来 Day %d，新的每日作息已经展开~" % new_day, "#0284c7")


func _on_resident_spoke(agent_id: String, text: String, emotion: String, _verdict: String) -> void:
	var agent: ChibiAgent = _find_agent_by_id(agent_id)
	if view_mode != ViewMode.VIEW_INTERIOR or agent == null:
		return
	if _pending_prompt_agent_id == agent_id:
		_pending_prompt_agent_id = ""
		if hud != null:
			hud.set_thinking_state(false)

	if _suppress_spoke_bubble_for == agent_id:
		return

	agent.set_bubble(text, emotion)
	_last_synced_sim_emotion[agent_id] = emotion

	var st: _ResidentStateType = sim_engine.get_resident(agent_id)
	var char_name: String = st.display_name if st != null else agent_id
	var mode_tag: String = "LLM" if (sim_engine.planner != null and sim_engine.planner.is_online_mode()) else "模拟"
	_record_log("%s(%s)" % [char_name, mode_tag], text, "#be185d")


func _on_resident_action_rejected(
	agent_id: String,
	target_id: String,
	action_name: String,
	_verdict: String,
	bubble: String
) -> void:
	var agent: ChibiAgent = _find_agent_by_id(agent_id)
	if view_mode != ViewMode.VIEW_INTERIOR or agent == null:
		return
	if _pending_prompt_agent_id == agent_id:
		_pending_prompt_agent_id = ""
		if hud != null:
			hud.set_thinking_state(false)

	if agent.emote_fx != null:
		_show_rejection_emote(agent, agent.get_emotion_name())
	var st: _ResidentStateType = sim_engine.get_resident(agent_id)
	var char_name: String = st.display_name if st != null else agent_id
	_record_log(
		"拒绝请求",
		"%s拒绝前往%s（%s）：%s" % [char_name, HUD.target_to_cn(target_id), HUD.action_to_cn(action_name), bubble],
		"#b91c1c"
	)


func _on_resident_negotiation_offered(agent_id: String, prompt_text: String, options: Array[Dictionary]) -> void:
	var ag: ChibiAgent = _find_agent_by_id(agent_id)
	if view_mode != ViewMode.VIEW_INTERIOR or ag == null:
		return
	if _pending_prompt_agent_id == agent_id:
		_pending_prompt_agent_id = ""
		if hud != null:
			hud.set_thinking_state(false)

	_set_hud_focus_agent(ag)
	var st: _ResidentStateType = sim_engine.get_resident(agent_id)
	var char_name: String = st.display_name if st != null else agent_id
	if hud != null:
		hud.show_negotiation_bar(agent_id, char_name, prompt_text, options)
	_record_log("商量一下", "%s希望与你商量：%s" % [char_name, prompt_text], "#d97706")


func _on_resident_negotiation_closed(agent_id: String, resolution: String) -> void:
	if sim_engine.world_mode_enabled and (view_mode != ViewMode.VIEW_INTERIOR or hud._negotiation_agent_id != agent_id):
		return
	if hud != null:
		hud.hide_negotiation_bar()
	if resolution == "expired":
		_record_log("商量超时", "刚才的商量提议已过期关闭。", "#64748b")


func _on_negotiation_choice_selected(agent_id: String, choice_id: String) -> void:
	if sim_engine == null:
		return
	var res: Dictionary = sim_engine.resolve_negotiation_choice(agent_id, choice_id)
	if res.is_empty():
		return
	var choice_cn: String = "体贴先休息"
	if choice_id == "compromise_short":
		choice_cn = "只短做一会儿"
	elif choice_id == "force_obey":
		choice_cn = "强硬要求照做"
	var st: _ResidentStateType = sim_engine.get_resident(agent_id)
	var char_name: String = st.display_name if st != null else agent_id
	_record_log("商量结果", "对%s选择了「%s」" % [char_name, choice_cn], "#0284c7")


func _on_relationship_changed(
	id_a: String,
	id_b: String,
	new_affinity: float,
	tier_id: String,
	reason: String
) -> void:
	var other_id: String = ""
	if id_a == _RelationsType.PLAYER_ID:
		other_id = id_b
	elif id_b == _RelationsType.PLAYER_ID:
		other_id = id_a
	if other_id.is_empty():
		return

	var prev_aff: float = float(_last_player_affinity_map.get(other_id, new_affinity))
	var delta_val: float = new_affinity - prev_aff
	_last_player_affinity_map[other_id] = new_affinity

	var tier_cn: String = _RelationsType.get_tier_cn(new_affinity)
	var focus_ag: ChibiAgent = _get_focus_or_primary_agent()
	if hud != null and focus_ag != null and focus_ag.agent_id == other_id:
		var pulse: float = delta_val if absf(delta_val) >= 0.5 else 1.0
		hud.update_affinity_display(new_affinity, tier_id, tier_cn, pulse)
		_hud_last_affinity_sig = "%s|%d|%s" % [other_id, roundi(new_affinity), tier_id]

	var st: _ResidentStateType = sim_engine.get_resident(other_id)
	var char_name: String = st.display_name if st != null else other_id
	var sign_str: String = "%+.1f" % delta_val if absf(delta_val) >= 0.05 else ""
	var reason_txt: String = "（%s）" % reason if not reason.strip_edges().is_empty() else ""
	var col: String = "#16a34a" if delta_val >= 0.0 else "#dc2626"
	_record_log(
		"好感变化",
		"%s好感 %s -> %.1f [%s]%s" % [char_name, sign_str, new_affinity, tier_cn, reason_txt],
		col
	)


func _on_resident_reflection_ready(agent_id: String, reflected_day: int, _reflection: Dictionary) -> void:
	var st: _ResidentStateType = sim_engine.get_resident(agent_id)
	var char_name: String = st.display_name if st != null else agent_id
	_record_log("睡眠手账", "%s完成了 Day %d 的睡前手账与明日计划~" % [char_name, reflected_day], "#7c3aed")

	var focus_ag: ChibiAgent = _get_focus_or_primary_agent()
	if hud != null and st != null and focus_ag != null and focus_ag.agent_id == agent_id:
		hud.update_diary_view(st.display_name, st.diary_entries, st.long_term_memories, true)
		_hud_last_diary_sig = _compute_diary_sig(agent_id, st)
		_hud_last_plan_sig = ""


func _on_sim_log_emitted(tag: String, message: String, color_hex: String) -> void:
	var tag_cn: String = tag
	if tag == "task_aborted":
		tag_cn = "日程中断"
	elif tag == "sleep_reflection":
		tag_cn = "睡前复盘"
	elif tag == "weather":
		tag_cn = "天气"
	elif tag == "town_event":
		tag_cn = "小镇活动"
	_record_log(tag_cn, message, color_hex)


func _on_social_beat_triggered(id_a: String, id_b: String, kind: String) -> void:
	var st_a: _ResidentStateType = sim_engine.get_resident(id_a)
	var st_b: _ResidentStateType = sim_engine.get_resident(id_b)
	var name_a: String = st_a.display_name if st_a != null else id_a
	var name_b: String = st_b.display_name if st_b != null else id_b
	var desc: String = "在房间里偶遇并愉快寒暄~"
	if kind == "sofa_chat":
		desc = "在阳光沙发上聊了起来~"
	elif kind == "tea_chat":
		desc = "在下午茶圆桌旁优雅地聊了起来~"
	elif kind == "music_listen":
		desc = "分享了一段现场演奏~"
	elif kind == "shop_browse_chat":
		desc = "一边逛店一边分享了新发现~"
	_record_log("角色互动", "%s与%s%s" % [name_a, name_b, desc], "#ec4899")


func _on_planner_mode_changed(is_online: bool, status_text: String) -> void:
	if hud != null and sim_engine != null and sim_engine.planner != null:
		hud.set_mode_indicator(is_online, status_text)
		hud.populate_api_fields(
			sim_engine.planner.base_url,
			sim_engine.planner.api_key,
			sim_engine.planner.model_name
		)


# =============================================================================
# Player Direct 3D Interaction & Furniture Capsule Handlers
# =============================================================================
func _show_rejection_emote(agent: ChibiAgent, emotion: String) -> void:
	if agent == null or agent.emote_fx == null:
		return
	var kind: String = "angry"
	if not _EmoteEffectsType.SUPPORTED_EMOTES.has(kind):
		kind = "sweat" if emotion == "panic" else "exclaim"
	agent.emote_fx.show_emote(kind, 1.6)


func _on_agent_head_patted(agent: ChibiAgent, consecutive_count: int) -> void:
	if agent == null or not is_instance_valid(agent) or sim_engine == null:
		return
	var aid: String = agent.agent_id
	var char_name: String = agent.character_profile.display_name if agent.character_profile != null else aid
	if social_director != null:
		social_director.cancel_for_agent(aid)

	_suppress_spoke_bubble_for = aid
	var res: Dictionary = sim_engine.notify_player_interaction(aid, "headpat", consecutive_count)
	_suppress_spoke_bubble_for = ""

	if bool(res.get("rejected", false)):
		var rej_bubble: String = String(res.get("bubble", "别碰我，请保持距离。"))
		var rej_emo: String = String(res.get("emotion", "angry"))
		agent.set_bubble(rej_bubble, rej_emo)
		_last_synced_sim_emotion[aid] = agent.get_emotion_name()
		_show_rejection_emote(agent, rej_emo)
		_record_log("摸头被拒", "%s避开了你的手：%s" % [char_name, rej_bubble], "#b91c1c")
		return

	if consecutive_count >= 3:
		var st: _ResidentStateType = sim_engine.get_resident(aid)
		if st != null:
			st.current_emotion = "shy"
			st.special_emotion_timer = 4.5
		_last_synced_sim_emotion[aid] = "shy"
		agent.set_emotion("shy")
	else:
		_last_synced_sim_emotion[aid] = agent.get_emotion_name()

	var shy_note: String = "（脸红害羞了！）" if consecutive_count >= 3 else ""
	_record_log(
		"摸头互动",
		"轻轻摸了摸%s的头（连摸第%d次）%s" % [char_name, consecutive_count, shy_note],
		"#db2777"
	)


func _on_agent_body_poked(agent: ChibiAgent) -> void:
	if agent == null or not is_instance_valid(agent) or sim_engine == null:
		return
	var aid: String = agent.agent_id
	var char_name: String = agent.character_profile.display_name if agent.character_profile != null else aid
	if social_director != null:
		social_director.cancel_for_agent(aid)

	_suppress_spoke_bubble_for = aid
	var res: Dictionary = sim_engine.notify_player_interaction(aid, "poke", 1)
	_suppress_spoke_bubble_for = ""

	if bool(res.get("rejected", false)):
		var rej_bubble: String = String(res.get("bubble", "请停下，我不想被戳。"))
		var rej_emo: String = String(res.get("emotion", "angry"))
		agent.set_bubble(rej_bubble, rej_emo)
		_last_synced_sim_emotion[aid] = agent.get_emotion_name()
		_show_rejection_emote(agent, rej_emo)
		_record_log("轻戳被拒", "%s：%s" % [char_name, rej_bubble], "#b91c1c")
		return

	_last_synced_sim_emotion[aid] = agent.get_emotion_name()
	_record_log("轻戳互动", "轻轻戳了戳%s，她立刻回头搭话啦~" % char_name, "#0284c7")


func _on_agent_clicked(agent: ChibiAgent) -> void:
	_set_hud_focus_agent(agent)


func _on_agent_double_clicked(agent: ChibiAgent) -> void:
	if agent == null or not is_instance_valid(agent):
		return
	_set_hud_focus_agent(agent)
	if camera_rig != null:
		camera_rig.focus_on_agent(agent)
	var char_name: String = agent.character_profile.display_name if agent.character_profile != null else agent.agent_id
	_record_log("特写镜头", "拉近特写聚焦到%s，滚轮拉远、按 Esc 或双击空白处可返回全景~" % char_name, "#0369a1")


func _on_empty_space_double_clicked() -> void:
	if camera_rig != null and camera_rig.is_zoomed_or_focused():
		camera_rig.reset_to_overview()


func _on_camera_reset_requested() -> void:
	if camera_rig != null and not _is_view_transitioning:
		camera_rig.reset_to_overview()


func _on_camera_zoom_state_changed(is_zoomed: bool) -> void:
	if hud != null:
		hud.set_camera_zoomed(is_zoomed)


func _set_hud_focus_agent(agent: ChibiAgent) -> void:
	if agent == null or not is_instance_valid(agent):
		agent = chibi
	_hud_focus_agent = agent
	_hud_last_affinity_sig = ""
	_hud_last_plan_sig = ""
	_hud_last_diary_sig = ""
	if hud == null:
		return
	if agent == null or not is_instance_valid(agent):
		hud.set_focus_agent_display("亚子", Color("#5B8FF9"))
		return
	if sim_engine.world_mode_enabled:
		_world_diary_agent_id = agent.agent_id
	var char_name: String = agent.character_profile.display_name if agent.character_profile != null else "亚子"
	var accent: Color = agent.character_profile.accent_color if agent.character_profile != null else Color("#5B8FF9")
	hud.set_focus_agent_display(char_name, accent)
	_refresh_hud()


func _on_agent_pickup_started(agent: ChibiAgent) -> void:
	if agent == null or not is_instance_valid(agent) or sim_engine == null:
		return
	var aid: String = agent.agent_id
	var char_name: String = agent.character_profile.display_name if agent.character_profile != null else aid
	if social_director != null:
		social_director.cancel_for_agent(aid)
	_clear_target_highlight_for_agent(aid)
	sim_engine.notify_task_aborted(aid, "")
	sim_engine.set_resident_paused(aid, true, "held")

	_suppress_spoke_bubble_for = aid
	var res: Dictionary = sim_engine.notify_player_interaction(aid, "pickup", 1)
	_suppress_spoke_bubble_for = ""
	if sim_engine.rel_graph.get_affinity(_RelationsType.PLAYER_ID, aid) < -20.0:
		var cold_line: String = String(res.get("bubble", "先把我放下来。"))
		var cold_emo: String = String(res.get("emotion", "panic"))
		agent.set_bubble(cold_line, cold_emo)
		_show_rejection_emote(agent, cold_emo)
	_last_synced_sim_emotion[aid] = agent.get_emotion_name()

	_sync_room_furniture_lights()
	_record_log("拎起互动", "轻轻拎起了%s，靠近空闲家具可看到蓝圈投放预览" % char_name, "#7c3aed")


func _on_agent_dropped_on_furniture(
	agent: ChibiAgent,
	furn: InteractableFurniture,
	action_name: String
) -> void:
	if agent == null or not is_instance_valid(agent) or furn == null or not is_instance_valid(furn) or sim_engine == null:
		return
	var aid: String = agent.agent_id
	if _is_using_interior_door(aid):
		return
	var char_name: String = agent.character_profile.display_name if agent.character_profile != null else aid
	var act_cn: String = HUD.action_to_cn(action_name)
	if social_director != null:
		social_director.cancel_for_agent(aid)
	if _pending_prompt_agent_id == aid:
		_pending_prompt_agent_id = ""
		if hud != null:
			hud.set_thinking_state(false)

	# Release "held" pause BEFORE submitting direct action so LifeSimEngine can evaluate & dispatch cleanly
	sim_engine.set_resident_paused(aid, false)
	var dec: Dictionary = sim_engine.submit_direct_action(aid, furn.furniture_id, action_name, "drag_drop", true)
	var verdict: String = String(dec.get("verdict", ""))
	if verdict == "refuse" or verdict == "ignore_cold":
		var reject_bubble: String = agent.get_bubble_text()
		var reject_emo: String = agent.get_emotion_name()
		if agent.global_position.y <= 0.08:
			# Dismount directly from approach floor without climbing onto the chair/bed first
			agent.release_furniture_if_any()
			agent.exit_furniture_interaction()
		agent.set_idle()
		if furn.get_occupant_ids().has(aid):
			furn.release_slot(aid)
		if not reject_bubble.is_empty():
			agent.set_bubble(reject_bubble, reject_emo)
		_last_synced_sim_emotion[aid] = agent.get_emotion_name()
		_sync_room_furniture_lights()
		_record_log("投放被拒", "%s抗拒被放到%s（%s）" % [char_name, furn.display_name, act_cn], "#b91c1c")
		return

	_sync_room_furniture_lights()
	_record_log("精准投放", "将%s轻轻放到了%s（%s）" % [char_name, furn.display_name, act_cn], "#0284c7")


func _on_agent_dropped_on_floor(agent: ChibiAgent, _world_pos: Vector3) -> void:
	if agent == null or not is_instance_valid(agent) or sim_engine == null:
		return
	var aid: String = agent.agent_id
	if _is_using_interior_door(aid):
		return
	var char_name: String = agent.character_profile.display_name if agent.character_profile != null else aid
	sim_engine.set_resident_paused(aid, false)

	_suppress_spoke_bubble_for = aid
	var res: Dictionary = sim_engine.notify_player_interaction(aid, "drop_gentle", 1)
	_suppress_spoke_bubble_for = ""
	if sim_engine.rel_graph.get_affinity(_RelationsType.PLAYER_ID, aid) < -20.0:
		agent.set_bubble(String(res.get("bubble", "终于到地面了。")), "normal")
	_last_synced_sim_emotion[aid] = agent.get_emotion_name()

	_sync_room_furniture_lights()
	_record_log("轻放地面", "将%s稳稳放回了房间木地板上~" % char_name, "#0f766e")


# =============================================================================
# 16-Resident Roster Management (1 Primary + Up to 2 Guests, Memory Retained!)
# =============================================================================
func _on_guest_toggle_requested() -> void:
	if sim_engine.world_mode_enabled:
		return
	if guest_hina != null and is_instance_valid(guest_hina):
		_on_guest_resident_toggle_requested(guest_hina.agent_id)
		return
	var quick_cid: String = "ako_dress" if _primary_char_id == "hina_dress" else "hina_dress"
	if _find_guest_agent_by_id(quick_cid) != null:
		_on_guest_resident_toggle_requested(quick_cid)
		return
	if _guest_agents.size() >= MAX_GUEST_COUNT:
		_record_log("访客已满", "当前已有 2 位访客在场，请在「👥 成员」面板中先送别一位~", "#7c3aed")
		return
	_on_guest_resident_toggle_requested(quick_cid)


func _on_primary_resident_switch_requested(character_id: String) -> void:
	if sim_engine.world_mode_enabled:
		return
	_switch_primary_resident(character_id, false)


func _on_guest_resident_toggle_requested(character_id: String) -> void:
	if sim_engine.world_mode_enabled:
		return
	var cid: String = character_id.strip_edges().to_lower()
	if cid.is_empty() or not _CharacterCatalogType.CHARACTER_IDS.has(cid):
		return
	if cid == _primary_char_id:
		return

	var existing_guest: ChibiAgent = _find_guest_agent_by_id(cid)
	if existing_guest != null:
		var leaving_name: String = (
			existing_guest.character_profile.display_name
			if existing_guest.character_profile != null
			else cid
		)
		remove_chibi_agent(existing_guest, true)
		_sync_guest_toggle_button()
		_refresh_roster_hud(true)
		if (
			cid == "hina_dress"
			and _primary_char_id.begins_with("ako")
			and chibi != null
			and is_instance_valid(chibi)
			and not chibi.is_being_held
			and chibi._interaction_pose_mode != "sleep_bed"
		):
			chibi.set_bubble("委员长一路顺风！房间随时为您留着哦~", "happy")
		_record_log("访客告别", "礼貌送别了%s，她的全部记忆与好感已完整保留~" % leaving_name, "#7c3aed")
		return

	if _guest_agents.size() >= MAX_GUEST_COUNT:
		_record_log("访客已满", "当前屋内已达 3 人上限（主住户 + 2 位访客），请先送别一位再邀请~", "#d97706")
		_refresh_roster_hud(true)
		return

	_invite_guest_resident(cid, false)


func _switch_primary_resident(character_id: String, silent: bool) -> void:
	var cid: String = character_id.strip_edges().to_lower()
	if cid.is_empty() or not _CharacterCatalogType.CHARACTER_IDS.has(cid):
		return
	if cid == _primary_char_id and chibi != null and is_instance_valid(chibi):
		_set_hud_focus_agent(chibi)
		_refresh_roster_hud(true)
		return

	var old_primary: ChibiAgent = chibi
	var promoted_guest: ChibiAgent = _find_guest_agent_by_id(cid)

	if promoted_guest != null:
		_guest_agents.erase(promoted_guest)
		if promoted_guest == guest_hina:
			guest_hina = null
		chibi = promoted_guest
		_primary_char_id = cid
		if old_primary != null and is_instance_valid(old_primary):
			remove_chibi_agent(old_primary, true)
	else:
		var spawn_pos: Vector3 = _pick_primary_spawn_pos(old_primary)
		if old_primary != null and is_instance_valid(old_primary):
			chibi = null
			remove_chibi_agent(old_primary, true)
		var profile: ChibiProfile = _CharacterCatalogType.create_profile(cid)
		_primary_char_id = cid
		chibi = spawn_chibi_agent(profile, spawn_pos, -8.0)
		if not silent:
			if chibi.emote_fx != null:
				chibi.emote_fx.show_emote("twinkle", 1.8)
			if chibi.face_ctrl != null:
				chibi.face_ctrl.speak_for_text(chibi.get_bubble_text(), "normal")

	_update_room_title_for_primary()
	_sync_guest_toggle_button()
	_set_hud_focus_agent(chibi)
	_refresh_roster_hud(true)

	if not silent and chibi != null and is_instance_valid(chibi):
		var new_name: String = chibi.character_profile.display_name if chibi.character_profile != null else cid
		_record_log("切换主角", "已切换主住户为 %s，离场学生的记忆与好感均已安全保留~" % new_name, "#128AFA")


func _invite_guest_resident(character_id: String, silent: bool) -> ChibiAgent:
	var cid: String = character_id.strip_edges().to_lower()
	if cid.is_empty() or not _CharacterCatalogType.CHARACTER_IDS.has(cid):
		return null
	if cid == _primary_char_id or _guest_agents.size() >= MAX_GUEST_COUNT or _has_agent_id(cid):
		return null

	var spawn_pos: Vector3 = _pick_guest_spawn_pos()
	var profile: ChibiProfile = _CharacterCatalogType.create_profile(cid)
	var guest: ChibiAgent = spawn_chibi_agent(profile, spawn_pos, 18.0)
	_guest_agents.append(guest)
	if cid == "hina_dress":
		guest_hina = guest

	if not silent:
		if guest.emote_fx != null:
			guest.emote_fx.show_emote("twinkle", 2.0)
		if guest.face_ctrl != null:
			guest.face_ctrl.speak_for_text(guest.get_bubble_text(), "normal")
		if (
			cid == "hina_dress"
			and _primary_char_id.begins_with("ako")
			and chibi != null
			and is_instance_valid(chibi)
			and not chibi.is_being_held
			and chibi._interaction_pose_mode != "sleep_bed"
		):
			var chibi_st: _ResidentStateType = sim_engine.get_resident(chibi.agent_id) if sim_engine != null else null
			if chibi_st != null:
				chibi_st.current_emotion = "surprised"
				chibi_st.special_emotion_timer = 4.2
			chibi.set_bubble("委、委员长？！请、请先到沙发上休息吧！", "surprised")

		var gname: String = profile.display_name if profile != null else cid
		_record_log("访客来访", "邀请了 %s 来小屋做客！（当前 %d / 3 人同屋）" % [gname, agents.size()], "#7c3aed")

	_sync_guest_toggle_button()
	_refresh_roster_hud(true)
	return guest


func _find_guest_agent_by_id(character_id: String) -> ChibiAgent:
	for g: ChibiAgent in _guest_agents:
		if is_instance_valid(g) and g.agent_id == character_id:
			return g
	return null


func _sync_guest_toggle_button() -> void:
	if hud == null:
		return
	hud.set_guest_present(guest_hina != null and is_instance_valid(guest_hina))


func _update_room_title_for_primary() -> void:
	if hud == null or chibi == null or not is_instance_valid(chibi):
		return
	if _primary_char_id == "ako_dress":
		hud.set_room_title("亚子的小屋")
		return
	var raw_name: String = chibi.character_profile.display_name if chibi.character_profile != null else _primary_char_id
	var short_name: String = raw_name.get_slice("(", 0).strip_edges()
	if short_name.is_empty():
		short_name = raw_name
	hud.set_room_title("%s的小屋" % short_name)


func _pick_primary_spawn_pos(old_primary: ChibiAgent) -> Vector3:
	if (
		old_primary != null
		and is_instance_valid(old_primary)
		and not old_primary.is_engaged_on_furniture()
		and absf(old_primary.global_position.y) < 0.05
	):
		return Vector3(old_primary.global_position.x, 0.0, old_primary.global_position.z)
	return Vector3(0.05, 0.0, 0.65)


func _pick_guest_spawn_pos() -> Vector3:
	var candidates: Array[Vector3] = [
		Vector3(-0.78, 0.0, 0.96),
		Vector3(0.86, 0.0, 1.02),
		Vector3(-0.08, 0.0, 1.42),
		Vector3(0.55, 0.0, 0.25),
		Vector3(-0.65, 0.0, 0.15),
	]
	if sim_engine.world_mode_enabled:
		candidates.append(Vector3(1.85, 0.0, 1.55))
	var chosen: Vector3 = candidates[0]
	var best_min_dist: float = -1.0
	for cand: Vector3 in candidates:
		var nearest: float = INF
		for ag: ChibiAgent in agents:
			if is_instance_valid(ag):
				nearest = minf(nearest, cand.distance_to(ag.global_position))
		if nearest >= 0.85:
			chosen = cand
			break
		if nearest > best_min_dist:
			best_min_dist = nearest
			chosen = cand
	if is_inside_tree() and (not sim_engine.world_mode_enabled or _is_view_navigation_ready()):
		var nav_map: RID = get_world_3d().navigation_map
		if nav_map.is_valid() and NavigationServer3D.map_get_iteration_id(nav_map) > 0:
			var snapped: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, chosen)
			chosen = Vector3(snapped.x, 0.0, snapped.z)
	return chosen


# =============================================================================
# Live Room Theme & Per-Zone Furniture Hot-Swap (Safe Detach + Whitelist Sync)
# =============================================================================
func _on_theme_preset_requested(preset_id: String) -> void:
	if view_mode != ViewMode.VIEW_INTERIOR or room_builder == null or sim_engine == null:
		return
	var target_layout: Dictionary = _FurnitureCatalogType.get_preset_layout(preset_id)
	if target_layout.is_empty():
		return

	var cur_layout: Dictionary = room_builder.get_current_layout()
	var affected_fids: Dictionary = {}
	for zid: String in _FurnitureCatalogType.get_zone_ids():
		var old_iid: String = String(cur_layout.get(zid, "none"))
		var new_iid: String = String(target_layout.get(zid, "none"))
		if old_iid != new_iid:
			_collect_zone_furniture_ids(zid, old_iid, new_iid, affected_fids)

	_prepare_agents_for_furniture_swap(affected_fids)
	nav_bake_info = room_builder.apply_theme_preset(preset_id, true)
	_finalize_furniture_swap()

	var preset_name: String = preset_id
	for p: Dictionary in _FurnitureCatalogType.get_theme_presets():
		if String(p.get("preset_id", "")) == preset_id:
			preset_name = String(p.get("display_name", preset_id))
			break
	_record_log("主题换装", "房间已切换为「%s」并完成导航与交互同步~" % preset_name, "#0284c7")


func _on_zone_furniture_selected(zone_id: String, item_id: String) -> void:
	if view_mode != ViewMode.VIEW_INTERIOR or room_builder == null or sim_engine == null:
		return
	if not _FurnitureCatalogType.get_zone_ids().has(zone_id):
		return
	var spec: Dictionary = _FurnitureCatalogType.get_item_spec(zone_id, item_id)
	if spec.is_empty():
		return

	var cur_layout: Dictionary = room_builder.get_current_layout()
	var old_iid: String = String(cur_layout.get(zone_id, "none"))
	if old_iid == item_id:
		_refresh_decor_hud()
		return

	var affected_fids: Dictionary = {}
	_collect_zone_furniture_ids(zone_id, old_iid, item_id, affected_fids)

	_prepare_agents_for_furniture_swap(affected_fids)
	nav_bake_info = room_builder.set_zone_item(zone_id, item_id, true)
	_finalize_furniture_swap()

	var zone_label: String = _FurnitureCatalogType.get_zone_label(zone_id)
	var item_label: String = String(spec.get("display_name", item_id))
	_record_log("单品装潢", "已将「%s」更换为「%s」~" % [zone_label, item_label], "#0284c7")


func _collect_zone_furniture_ids(
	zone_id: String,
	old_item_id: String,
	new_item_id: String,
	out_fids: Dictionary
) -> void:
	var old_spec: Dictionary = _FurnitureCatalogType.get_item_spec(zone_id, old_item_id)
	var old_fid: String = String(old_spec.get("furniture_id", "")).strip_edges()
	if not old_fid.is_empty():
		out_fids[old_fid] = true
	var new_spec: Dictionary = _FurnitureCatalogType.get_item_spec(zone_id, new_item_id)
	var new_fid: String = String(new_spec.get("furniture_id", "")).strip_edges()
	if not new_fid.is_empty():
		out_fids[new_fid] = true


func _prepare_agents_for_furniture_swap(affected_fids: Dictionary) -> void:
	if hud != null and hud.is_furniture_popup_open():
		hud.hide_furniture_popup()
	if room_builder != null:
		room_builder.clear_all_hover_highlights()
		room_builder.clear_all_highlights()

	for ag: ChibiAgent in agents:
		if not is_instance_valid(ag):
			continue
		var aid: String = ag.agent_id
		var engaged: InteractableFurniture = ag.get_engaged_furniture()
		var reserved: InteractableFurniture = ag._reserved_furniture
		var st: _ResidentStateType = sim_engine.get_resident(aid) if sim_engine != null else null
		var task_target: String = String(st.active_task.get("target", "")) if st != null else ""

		var hit_engaged: bool = engaged != null and is_instance_valid(engaged) and affected_fids.has(engaged.furniture_id)
		var hit_reserved: bool = reserved != null and is_instance_valid(reserved) and affected_fids.has(reserved.furniture_id)
		var hit_target: bool = affected_fids.has(ag._current_target_id) or affected_fids.has(task_target)

		if hit_engaged or hit_reserved or hit_target:
			if social_director != null:
				social_director.cancel_for_agent(aid)
			_clear_target_highlight_for_agent(aid)
			if sim_engine != null:
				sim_engine.notify_task_aborted(aid, "")
			if not ag.is_being_held:
				ag._interact_token += 1
				if ag._hop_tween != null and ag._hop_tween.is_valid():
					ag._hop_tween.kill()
					ag._hop_tween = null
				ag._is_transitioning = false
				ag._release_reservation()
				ag.release_furniture_if_any()
				ag.global_position.y = 0.0
				ag._set_ground_collision(true)
				if ag.foot_contact_shadow != null:
					ag.foot_contact_shadow.visible = true
					ag.foot_contact_shadow.position.y = 0.014
				if ag.halo_ctrl != null:
					ag.halo_ctrl.set_sleeping(false)
				if ag.emote_fx != null:
					ag.emote_fx.set_continuous_zzz(false)
				ag.set_idle()
				var safe_before: Vector3 = ag.find_clear_floor_position(ag.global_position, 2.0)
				if safe_before.is_finite():
					ag.global_position = Vector3(safe_before.x, 0.0, safe_before.z)


func _finalize_furniture_swap() -> void:
	if room_builder != null and sim_engine != null:
		var whitelist: Dictionary = room_builder.build_active_space_whitelist()
		if sim_engine.world_mode_enabled:
			sim_engine.set_space_layout(active_space_id, room_builder.get_current_layout(), whitelist)
		else:
			sim_engine.set_space_whitelist("room_ako", whitelist)
		room_builder.update_time_of_day(sim_engine.game_minutes / 60.0)
	_sync_room_furniture_lights()

	for ag: ChibiAgent in agents:
		if not is_instance_valid(ag) or ag.is_being_held or ag.is_engaged_on_furniture():
			continue
		var safe_pos: Vector3 = ag.find_clear_floor_position(ag.global_position, 2.2)
		if safe_pos.is_finite():
			ag.global_position = Vector3(safe_pos.x, 0.0, safe_pos.z)
		else:
			var fallback: Vector3 = ag.find_clear_floor_position(Vector3(0.05, 0.0, 0.65), 2.5)
			if fallback.is_finite():
				ag.global_position = Vector3(fallback.x, 0.0, fallback.z)

	_refresh_decor_hud()


func _on_space_layout_changed(space_id: String, layout: Dictionary) -> void:
	if view_mode != ViewMode.VIEW_INTERIOR or space_id != active_space_id:
		return
	var current: Dictionary = room_builder.get_current_layout()
	if layout == current:
		return
	var affected_furniture: Dictionary = {}
	for zone_id: String in _FurnitureCatalogType.get_zone_ids():
		# Applying a space profile replaces all its furniture nodes.
		_collect_zone_furniture_ids(zone_id, str(current.get(zone_id, "none")), str(layout.get(zone_id, "none")), affected_furniture)
	_prepare_agents_for_furniture_swap(affected_furniture)
	nav_bake_info = room_builder.apply_space_profile(space_id, layout, true)
	_finalize_furniture_swap()


func _build_roster_entries() -> Array[Dictionary]:
	var summaries: Array[Dictionary] = _CharacterCatalogType.get_roster_summary_list()
	var out: Array[Dictionary] = []
	for entry: Dictionary in summaries:
		var row: Dictionary = entry.duplicate(true)
		var cid: String = String(row.get("character_id", ""))
		var aff: float = float(row.get("initial_player_affinity", 35.0))
		if sim_engine != null and sim_engine.rel_graph.has_relation(_RelationsType.PLAYER_ID, cid):
			aff = sim_engine.rel_graph.get_affinity(_RelationsType.PLAYER_ID, cid)
		row["affinity"] = aff
		row["tier_id"] = _RelationsType.get_tier_id(aff)
		row["tier_cn"] = _RelationsType.get_tier_cn(aff)
		out.append(row)
	return out


func _get_active_guest_char_ids() -> Array[String]:
	var out: Array[String] = []
	for g: ChibiAgent in _guest_agents:
		if is_instance_valid(g) and not out.has(g.agent_id):
			out.append(g.agent_id)
	return out


func _compute_roster_sig() -> String:
	var parts: PackedStringArray = PackedStringArray([_primary_char_id])
	for gid: String in _get_active_guest_char_ids():
		parts.append("g:" + gid)
	for cid: String in _CharacterCatalogType.CHARACTER_IDS:
		var aff: float = 0.0
		if sim_engine != null and sim_engine.rel_graph.has_relation(_RelationsType.PLAYER_ID, cid):
			aff = sim_engine.rel_graph.get_affinity(_RelationsType.PLAYER_ID, cid)
		else:
			aff = -999.0
		parts.append("%s=%d" % [cid, roundi(aff)])
	return "|".join(parts)


func _refresh_roster_hud(force: bool = false) -> void:
	if hud == null:
		return
	var sig: String = _compute_roster_sig()
	if sim_engine.world_mode_enabled:
		var context: PackedStringArray = PackedStringArray([sig, str(view_mode), active_space_id, active_lobby_building_id])
		for state: _ResidentStateType in sim_engine.residents.values():
			context.append("%s:%s:%s" % [state.agent_id, state.current_space_id, state.commute_target_space])
		sig = "|".join(context)
	if not force and sig == _hud_last_roster_sig:
		return
	_hud_last_roster_sig = sig
	var entries: Array[Dictionary] = _build_roster_entries()
	if sim_engine.world_mode_enabled:
		for entry: Dictionary in entries:
			var state: _ResidentStateType = sim_engine.get_resident(str(entry["character_id"]))
			if state == null:
				continue
			entry["space_id"] = state.current_space_id
			entry["is_commuting"] = state.is_commuting
			var location_id: String = state.commute_target_space if state.is_commuting else state.current_space_id
			var location: Dictionary = _WorldCatalogType.get_space(location_id)
			var location_name: String = str(location.get("display_name", location_id))
			entry["location_label"] = ("🚶 前往%s" if state.is_commuting else "📍 %s") % location_name
		var not_in_interior: bool = view_mode != ViewMode.VIEW_INTERIOR
		hud.update_world_roster_view(entries, "" if not_in_interior else active_space_id, not_in_interior)
	else:
		hud.update_roster_view(entries, _primary_char_id, _get_active_guest_char_ids())


func _refresh_decor_hud() -> void:
	if hud == null or room_builder == null:
		return
	var presets: Array[Dictionary] = _FurnitureCatalogType.get_theme_presets()
	var active_preset: String = room_builder.get_active_preset_id()
	var zone_groups: Array[Dictionary] = []
	for zid: String in _FurnitureCatalogType.get_zone_ids():
		zone_groups.append({
			"zone_id": zid,
			"zone_label": _FurnitureCatalogType.get_zone_label(zid),
			"items": _FurnitureCatalogType.get_zone_options(zid),
		})
	hud.update_decor_view(presets, active_preset, zone_groups, room_builder.get_current_layout())


func _on_furniture_action_requested(furniture_id: String, action_name: String) -> void:
	var target_ag: ChibiAgent = _get_focus_or_primary_agent()
	if target_ag == null or target_ag.is_being_held or sim_engine == null or _is_using_interior_door(target_ag.agent_id):
		return
	var aid: String = target_ag.agent_id
	if social_director != null:
		social_director.cancel_for_agent(aid)
	if _pending_prompt_agent_id == aid:
		_pending_prompt_agent_id = ""
		if hud != null:
			hud.set_thinking_state(false)

	var tgt_cn: String = HUD.target_to_cn(furniture_id)
	var act_cn: String = HUD.action_to_cn(action_name)
	var char_name: String = target_ag.character_profile.display_name if target_ag.character_profile != null else aid
	_record_log("家具胶囊", "向%s派单：前往%s · %s" % [char_name, tgt_cn, act_cn], "#128AFA")
	sim_engine.submit_direct_action(aid, furniture_id, action_name, "furniture_popup", true)


func _default_action_bubble(agent: ChibiAgent, action_name: String) -> String:
	match action_name:
		"play_piano":
			return "弹一首轻柔的曲子放松一下吧~"
		"play_guitar":
			return "来试一下新编的贝斯节奏！"
		"paint_art":
			return "趁灵感还在，把这一笔涂上去~"
		"tune_bike":
			return "检查一下胎压和链条状态。"
		"groom_vanity":
			return "照照镜子整理一下发饰吧☆"
		"browse_shelf":
			return "看看货架上今天有什么新品~"
		"shop_checkout":
			return "选好了，去收银台结账吧！"
		"stretch_exercise":
			return "拉伸活动一下筋骨，保持好状态！"
	var cid: String = agent.character_profile.character_id.to_lower() if (agent != null and agent.character_profile != null) else ""
	if cid.begins_with("hina"):
		match action_name:
			"sleep":
				return "……嗯，被子很暖和。稍微小睡片刻，晚安……"
			"study", "work":
				return "书桌很安静呢……我稍微整理一下手头的事情。"
			"eat_snack":
				return "唔……甜点的味道真治愈，补充一点糖分吧。"
			"rest":
				return "呼……沙发软软的，坐在这里听听音乐真好……"
			"play_phone":
				return "……我先确认一下风纪委员会有没有紧急消息。"
			"window_gaze":
				return "……窗外的光线真温柔，好想一直这样安静地看着。"
			"wander":
				return "……这个小屋布置得很温馨呢。"
			"play_arcade":
				return "……偶尔玩一局游戏放松一下，应该也没关系吧。"
			"brew_coffee":
				return "……冲一杯温热的咖啡提提神吧。"
			"tea_party":
				return "……安静地享用一会儿下午茶，真是难得的惬意。"
			"read_book":
				return "……挑一本安静的书翻翻吧。"
			_:
				return "……嗯，就在这里稍微歇一会儿吧。"

	match action_name:
		"sleep":
			return "好呀，盖好被子安心补个觉~"
		"study":
			return "明白！这就拿笔认真整理学习笔记！"
		"work":
			return "收到，先把书桌上的事务处理得井井有条~"
		"eat_snack":
			return "稍微补充点糖分，去看看焦糖布丁吧~"
		"rest":
			return "端杯暖红茶靠在沙发上，真惬意呀~"
		"play_phone":
			return "好吧，那我就在沙发上稍微刷会儿手机~"
		"window_gaze":
			return "去窗边晒晒太阳看风景吧~"
		"wander":
			return "在房间里走动巡视一下~"
		"play_arcade":
			return "太好了！这就去游戏娱乐角挑战高分纪录~"
		"brew_coffee":
			return "去吧台手冲一杯香气四溢的特调咖啡吧~"
		"tea_party":
			return "来享用精致的英式下午茶与点心吧~"
		"read_book":
			return "去书柜挑一本喜欢的藏书安静翻阅一下~"
		_:
			return "收到啦，这就去办~"


# =============================================================================
# Chat, Speed, Time Presets & API Config Handlers
# =============================================================================
func _on_user_prompt_submitted(text: String) -> void:
	var target_ag: ChibiAgent = _get_focus_or_primary_agent()
	if target_ag == null or sim_engine == null or _is_using_interior_door(target_ag.agent_id):
		return
	var aid: String = target_ag.agent_id
	if social_director != null:
		social_director.cancel_for_agent(aid)

	_record_log("玩家", text, "#1d4ed8")
	_pending_prompt_agent_id = aid
	if hud != null:
		hud.set_thinking_state(true)
	target_ag.set_bubble("嗯……让我对照日程想想看…", "thinking")
	var dec: Dictionary = sim_engine.submit_user_message(aid, text, false, true)
	if dec.is_empty():
		_pending_prompt_agent_id = ""
		if hud != null:
			hud.set_thinking_state(false)


func _on_speed_toggled(new_speed: float) -> void:
	time_scale = new_speed
	for ag: ChibiAgent in agents:
		if is_instance_valid(ag):
			ag.time_scale = new_speed
	for walker: ChibiAgent in _street_walkers.values():
		walker.time_scale = new_speed
	for lobby_ag_var: Variant in _lobby_agents.values():
		if lobby_ag_var is ChibiAgent and is_instance_valid(lobby_ag_var):
			(lobby_ag_var as ChibiAgent).time_scale = new_speed
	_record_log("系统", "游戏速度切换为 %dx" % int(new_speed), "#475569")


func _on_time_preset_cycle_requested() -> void:
	if sim_engine == null:
		return
	var cur_hour: float = fposmod(sim_engine.game_minutes / 60.0, 24.0)
	var next_idx: int = 0
	for i: int in range(TIME_PRESET_HOURS.size()):
		if TIME_PRESET_HOURS[i] > cur_hour + 0.02:
			next_idx = i
			break

	var target_hour: float = TIME_PRESET_HOURS[next_idx]
	var target_label: String = TIME_PRESET_LABELS[next_idx]
	sim_engine.jump_to_hour(target_hour)
	var new_hour: float = sim_engine.game_minutes / 60.0
	if view_mode == ViewMode.VIEW_DISTRICT:
		district_builder.update_time_of_day(new_hour)
		_sync_district_view()
	elif view_mode == ViewMode.VIEW_BUILDING_LOBBY and lobby_builder != null:
		lobby_builder.update_time_of_day(new_hour)
		_sync_lobby_view(0.0)
	elif room_builder != null:
		room_builder.update_time_of_day(new_hour)
	if hud != null:
		hud.set_day_number(sim_engine.current_day)
		_hud_last_day = sim_engine.current_day
		hud.update_clock_with_phase(_format_clock(), new_hour)
	_record_log("时段切换", "光线切换至 %s（Day %d · %s）" % [target_label, sim_engine.current_day, _format_clock()], "#0284c7")


func _on_api_config_saved(url: String, key: String, model: String) -> void:
	if sim_engine != null and sim_engine.planner != null:
		sim_engine.planner.save_user_config(url, key, model)
		_record_log("系统", "已更新 API 设置：%s" % sim_engine.planner.get_mode_display_text(), "#2563eb")


func _on_api_config_cleared() -> void:
	if sim_engine != null and sim_engine.planner != null:
		sim_engine.planner.clear_user_config()
		_record_log("系统", "已清空 API Key，恢复为离线模拟大脑", "#d97706")


func _record_log(tag: String, msg: String, color_hex: String) -> void:
	if hud != null:
		hud.append_log(_format_clock(), tag, msg, color_hex)


func _format_clock() -> String:
	var mins: float = sim_engine.game_minutes if sim_engine != null else START_MINUTES
	var total: int = int(floor(mins)) % 1440
	var h: int = total / 60
	var m: int = total % 60
	return "%02d:%02d" % [h, m]


func _compute_plan_sig(agent_id: String, day_num: int, st: _ResidentStateType) -> String:
	var parts: PackedStringArray = PackedStringArray([agent_id, str(day_num), str(st.plan_revision), str(st.task_queue.size())])
	for item: Dictionary in st.day_plan:
		parts.append("1" if bool(item.get("done", false)) else "0")
	for q_item: Dictionary in st.task_queue:
		parts.append("%s:%s:%d" % [
			String(q_item.get("action", "")),
			String(q_item.get("target", "")),
			roundi(float(q_item.get("duration", 10.0))),
		])
	return "|".join(parts)


func _compute_diary_sig(agent_id: String, st: _ResidentStateType) -> String:
	var latest_day: int = 0
	var latest_len: int = 0
	if not st.diary_entries.is_empty():
		var back_entry: Dictionary = st.diary_entries.back()
		latest_day = int(back_entry.get("day", 0))
		latest_len = String(back_entry.get("summary", "")).length()
	return "%s|%d|%d|%d|%d" % [
		agent_id,
		st.diary_entries.size(),
		st.long_term_memories.size(),
		latest_day,
		latest_len,
	]


func _refresh_hud() -> void:
	if hud == null or sim_engine == null:
		return

	if sim_engine.current_day != _hud_last_day:
		_hud_last_day = sim_engine.current_day
		hud.set_day_number(sim_engine.current_day)
	hud.update_clock_with_phase(_format_clock(), sim_engine.game_minutes / 60.0)

	var focus_ag: ChibiAgent = _get_focus_or_primary_agent()
	if sim_engine.world_mode_enabled:
		_refresh_roster_hud()
		_refresh_resident_diary(_world_diary_agent_id)
	if focus_ag == null:
		return
	var focus_id: String = focus_ag.agent_id
	var st: _ResidentStateType = sim_engine.get_resident(focus_id)
	var snap: Dictionary = sim_engine.get_resident_snapshot(focus_id)
	if st == null or snap.is_empty():
		return

	hud.update_stats(
		float(snap.get("energy", st.energy)),
		float(snap.get("hunger", st.hunger)),
		float(snap.get("mood", st.mood)),
		float(snap.get("stress", st.stress)),
		float(snap.get("social", st.social))
	)

	var aff_val: float = float(snap.get("affinity", 0.0))
	var tier_id: String = String(snap.get("tier_id", "distant"))
	var tier_cn: String = String(snap.get("tier_cn", ""))
	var aff_sig: String = "%s|%d|%s" % [focus_id, roundi(aff_val), tier_id]
	if aff_sig != _hud_last_affinity_sig:
		_hud_last_affinity_sig = aff_sig
		hud.update_affinity_display(aff_val, tier_id, tier_cn, 0.0)

	var emo: String = String(snap.get("emotion", focus_ag.get_emotion_name()))
	if focus_ag.is_being_held:
		hud.update_current_action("正被温柔拎起中…", "surprised", 0.5)
	elif social_director != null and social_director.is_in_social_theater(focus_id):
		hud.update_current_action("愉快互动闲聊中…", focus_ag.get_emotion_name(), 0.5)
	elif st.active_task.is_empty() or st.task_phase == "idle":
		var idle_label: String = "悠闲做客中" if _guest_agents.has(focus_ag) else "自由放松中"
		hud.update_current_action(idle_label, emo, 0.0)
	else:
		var act_cn: String = HUD.action_to_cn(String(st.active_task.get("action", "")))
		var tgt_cn: String = HUD.target_to_cn(String(st.active_task.get("target", "")))
		if st.task_phase == "moving":
			hud.update_current_action("前往 %s (%s)" % [tgt_cn, act_cn], emo, 0.15)
		else:
			var dur: float = maxf(float(st.active_task.get("duration", 10.0)), 1.0)
			hud.update_current_action("%s · %s" % [act_cn, tgt_cn], emo, st.task_elapsed / dur)

	var plan_sig: String = _compute_plan_sig(focus_id, sim_engine.current_day, st)
	if plan_sig != _hud_last_plan_sig:
		_hud_last_plan_sig = plan_sig
		hud.update_day_plan_view(sim_engine.current_day, st.day_plan, st.task_queue)

	if not sim_engine.world_mode_enabled:
		_refresh_resident_diary(focus_id)
		_refresh_roster_hud(false)


func _refresh_resident_diary(aid: String) -> void:
	var state: _ResidentStateType = sim_engine.get_resident(aid)
	if state == null:
		return
	var diary_sig: String = _compute_diary_sig(aid, state)
	if diary_sig != _hud_last_diary_sig:
		_hud_last_diary_sig = diary_sig
		hud.update_diary_view(state.display_name, state.diary_entries, state.long_term_memories, false)


# =============================================================================
# Headless Automated Smoke Self-Test (Full Multi-Character, 3D Mouth & Slot Suite)
# =============================================================================
func _run_smoke_test(quit_on_finish: bool) -> void:
	# Prevent autonomous utility timer from racing with deterministic test assertions
	var smoke_ako_state: _ResidentStateType = sim_engine.get_resident(chibi.agent_id) if (sim_engine != null and chibi != null) else null
	if smoke_ako_state != null:
		smoke_ako_state.idle_decision_timer = 120.0

	var nav_map: RID = get_world_3d().navigation_map
	for _frame: int in range(15):
		await get_tree().physics_frame
		if NavigationServer3D.map_get_iteration_id(nav_map) > 0:
			break
	# Ensure process frames also advance so SkeletonModifier3D (ChibiMotionRig) & ChibiFaceController tick
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().physics_frame

	print("==========================================")
	print("[SMOKE_TEST] Starting Upgraded Automated Verification (nav_iter=%d)" % NavigationServer3D.map_get_iteration_id(nav_map))
	print("==========================================")

	var passed: bool = true

	# -------------------------------------------------------------------------
	# Check 1: Primary Dress Ako (ako_dress.glb) mesh, spring bones & halo
	# -------------------------------------------------------------------------
	var spring_count: int = chibi.motion_rig.discovered_spring_bone_count if chibi.motion_rig != null else 0
	var halo_ok: bool = chibi.halo_ctrl != null and chibi.halo_ctrl.has_halo_mesh
	print("[SMOKE_TEST] [1] Dress Ako: meshes=%d scale=%.3f spring_bones=%d has_halo=%s idle='%s' walk='%s' pickup='%s' cheer='%s' panic='%s' greet='%s'" % [
		chibi.loaded_mesh_count,
		chibi.normalized_scale,
		spring_count,
		str(halo_ok),
		chibi.idle_anim_name,
		chibi.walk_anim_name,
		chibi.pickup_anim_name,
		chibi.cheer_anim_name,
		chibi.panic_anim_name,
		chibi.greet_anim_name,
	])
	if chibi.loaded_mesh_count <= 0:
		push_error("[SMOKE_TEST] Dress Ako loaded_mesh_count == 0!")
		passed = false
	if spring_count <= 0:
		push_error("[SMOKE_TEST] Dress Ako motion_rig.discovered_spring_bone_count == 0!")
		passed = false
	if not halo_ok:
		push_error("[SMOKE_TEST] Dress Ako halo_ctrl.has_halo_mesh != true!")
		passed = false

	# -------------------------------------------------------------------------
	# Check 2: 3D Mouth_* Engine strict single-mouth & real-time lip-sync check
	# -------------------------------------------------------------------------
	var m_count: int = chibi.face_ctrl.mouth_count if chibi.face_ctrl != null else 0
	var idle_vis: int = chibi.face_ctrl.get_visible_mouth_count() if chibi.face_ctrl != null else -1
	print("[SMOKE_TEST] [2a] Dress Ako 3D Mouth idle: mouth_count=%d visible_mouths=%d active='%s'" % [
		m_count,
		idle_vis,
		chibi.face_ctrl.active_mouth_name if chibi.face_ctrl != null else "",
	])
	if m_count != 14:
		push_error("[SMOKE_TEST] Expected Dress Ako face_ctrl.mouth_count == 14, got %d!" % m_count)
		passed = false
	if idle_vis != 1:
		push_error("[SMOKE_TEST] Expected idle get_visible_mouth_count() == 1, got %d!" % idle_vis)
		passed = false

	chibi.set_bubble("测试说话口型切换！", "happy")
	for _sp_f: int in range(3):
		await get_tree().process_frame
	var speaking_flag: bool = chibi.face_ctrl.is_speaking if chibi.face_ctrl != null else false
	var speak_vis: int = chibi.face_ctrl.get_visible_mouth_count() if chibi.face_ctrl != null else -1
	print("[SMOKE_TEST] [2b] Dress Ako 3D Mouth speaking: is_speaking=%s visible_mouths=%d active='%s'" % [
		str(speaking_flag),
		speak_vis,
		chibi.face_ctrl.active_mouth_name if chibi.face_ctrl != null else "",
	])
	if not speaking_flag:
		push_error("[SMOKE_TEST] Expected face_ctrl.is_speaking == true after set_bubble!")
		passed = false
	if speak_vis != 1:
		push_error("[SMOKE_TEST] Expected speaking get_visible_mouth_count() == 1 (no stacked mouths!), got %d!" % speak_vis)
		passed = false

	# -------------------------------------------------------------------------
	# Check 3: Dual-slot Sofa_01 concurrency check
	# -------------------------------------------------------------------------
	var sofa: InteractableFurniture = room_builder.get_furniture("Sofa_01")
	if sofa == null:
		push_error("[SMOKE_TEST] Sofa_01 missing!")
		passed = false
	else:
		var slot_cnt: int = sofa.get_slot_count()
		var s0: int = sofa.claim_slot("smoke_agent_alpha")
		var s1: int = sofa.claim_slot("smoke_agent_beta")
		sofa.release_slot("smoke_agent_alpha")
		sofa.release_slot("smoke_agent_beta")
		var leftover: int = sofa.get_occupant_ids().size()
		print("[SMOKE_TEST] [3] Sofa_01 multi-slot check: slot_count=%d claim_a=%d claim_b=%d after_release_occupants=%d" % [
			slot_cnt,
			s0,
			s1,
			leftover,
		])
		if slot_cnt < 2 or s0 != 0 or s1 != 1 or leftover != 0:
			push_error("[SMOKE_TEST] Sofa_01 dual-slot concurrency failed (slots=%d, s0=%d, s1=%d, leftover=%d)!" % [slot_cnt, s0, s1, leftover])
			passed = false

	# -------------------------------------------------------------------------
	# Check 4: Multi-character reuse live spawn check (Uniform Ako -> ako.glb)
	# -------------------------------------------------------------------------
	var uniform_ako: ChibiAgent = spawn_chibi_agent(ChibiProfile.create_ako_uniform(), Vector3(0.8, 0.0, 0.8))
	await get_tree().process_frame
	await get_tree().process_frame
	var u_meshes: int = uniform_ako.loaded_mesh_count
	var u_mouths: int = uniform_ako.face_ctrl.mouth_count if uniform_ako.face_ctrl != null else 0
	var u_vis: int = uniform_ako.face_ctrl.get_visible_mouth_count() if uniform_ako.face_ctrl != null else -1
	print("[SMOKE_TEST] [4] Multi-character Uniform Ako (ako.glb): meshes=%d mouth_count=%d visible_mouths=%d active='%s'" % [
		u_meshes,
		u_mouths,
		u_vis,
		uniform_ako.face_ctrl.active_mouth_name if uniform_ako.face_ctrl != null else "",
	])
	if u_meshes <= 0:
		push_error("[SMOKE_TEST] Uniform Ako loaded_mesh_count == 0!")
		passed = false
	if u_mouths != 10:
		push_error("[SMOKE_TEST] Expected Uniform Ako face_ctrl.mouth_count == 10, got %d!" % u_mouths)
		passed = false
	if u_vis != 1:
		push_error("[SMOKE_TEST] Expected Uniform Ako get_visible_mouth_count() == 1, got %d!" % u_vis)
		passed = false

	remove_chibi_agent(uniform_ako)
	await get_tree().process_frame

	# -------------------------------------------------------------------------
	# Check 5: All 4 Furniture GLBs, NavMesh bake, Window_01 + 4 Furniture Reachability & Mock Movement
	# -------------------------------------------------------------------------
	var required_furniture: Array[String] = ["Bed_01", "Desk_01", "Fridge_01", "Sofa_01"]
	for fid: String in required_furniture:
		var f: InteractableFurniture = room_builder.get_furniture(fid)
		if f == null or f.mesh_count <= 0:
			push_error("[SMOKE_TEST] Furniture %s missing or has 0 meshes!" % fid)
			passed = false
		else:
			print("[SMOKE_TEST] Furniture %s OK: meshes=%d slots=%d interact_pt=%s" % [
				fid,
				f.mesh_count,
				f.get_slot_count(),
				str(f.get_interact_global_position()),
			])

	var nav_verts: int = int(nav_bake_info.get("vertices", 0))
	var nav_polys: int = int(nav_bake_info.get("polygons", 0))
	print("[SMOKE_TEST] NavigationMesh baked: vertices=%d polygons=%d" % [nav_verts, nav_polys])
	if nav_verts <= 0 or nav_polys <= 0:
		push_error("[SMOKE_TEST] NavigationMesh bake produced 0 vertices/polygons!")
		passed = false

	var start_snap: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, chibi.global_position)
	for fid: String in required_furniture:
		var f: InteractableFurniture = room_builder.get_furniture(fid)
		if f != null:
			var goal_pos: Vector3 = f.get_interact_global_position()
			var goal_snap: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, goal_pos)
			var p: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, start_snap, goal_snap, true)
			var snap_err: float = goal_snap.distance_to(goal_pos)
			print("[SMOKE_TEST] [5] Nav check -> %s: path_pts=%d snap_dist=%.3fm" % [fid, p.size(), snap_err])
			if p.size() < 2 or snap_err > 0.45:
				push_error("[SMOKE_TEST] Furniture %s InteractPoint unreachable (pts=%d, snap_err=%.3f)!" % [fid, p.size(), snap_err])
				passed = false

	# Window_01 navigation reachability check
	var win_slot: Dictionary = room_builder.get_window_gaze_slot()
	var win_goal: Vector3 = win_slot["pos"] as Vector3
	var win_snap: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, win_goal)
	var win_path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, start_snap, win_snap, true)
	var win_err: float = win_snap.distance_to(win_goal)
	print("[SMOKE_TEST] [5] Nav check -> Window_01: path_pts=%d snap_dist=%.3fm pos=%s" % [win_path.size(), win_err, str(win_goal)])
	if win_path.size() < 2 or win_err > 0.45:
		push_error("[SMOKE_TEST] Window_01 unreachable (pts=%d, snap_err=%.3f)!" % [win_path.size(), win_err])
		passed = false

	# Trigger mock planning instruction & verify schedule + navigation path + actual movement
	var start_pos: Vector3 = chibi.global_position
	var test_prompt: String = "快去书桌连学两小时，不许偷懒！"
	sim_engine.submit_user_message(chibi.agent_id, test_prompt, true, false)

	for _step: int in range(10):
		await get_tree().physics_frame

	var st_c5: _ResidentStateType = sim_engine.get_resident(chibi.agent_id)
	var active_c5: Dictionary = st_c5.active_task if st_c5 != null else {}
	var scheduled_total: int = (st_c5.task_queue.size() if st_c5 != null else 0) + (0 if active_c5.is_empty() else 1)
	var first_target: String = String(active_c5.get("target", ""))
	var path_pts: PackedVector3Array = chibi.get_last_path_points()
	var moved_dist: float = chibi.global_position.distance_to(start_pos)
	print("[SMOKE_TEST] Mock plan triggered: total_steps=%d active_target=%s path_points=%d moved=%.3fm" % [
		scheduled_total,
		first_target,
		path_pts.size(),
		moved_dist,
	])
	if scheduled_total <= 0 or active_c5.is_empty():
		push_error("[SMOKE_TEST] Mock sim engine failed to generate and dispatch a schedule!")
		passed = false
	if path_pts.size() < 2:
		push_error("[SMOKE_TEST] Navigation path to %s has < 2 points!" % first_target)
		passed = false
	if moved_dist < 0.05:
		push_error("[SMOKE_TEST] Chibi did not move along navigation path (moved=%.3fm)!" % moved_dist)
		passed = false

	# Stop Check 5 mock task so Checks 6~8 execute deterministically without task timer interference
	sim_engine.notify_task_aborted(chibi.agent_id, "")
	if st_c5 != null:
		st_c5.idle_decision_timer = 120.0
	chibi.set_idle()

	# -------------------------------------------------------------------------
	# Check 6: Bed_01 3-Piece Deformable Meshes (QuiltInteractive / PillowMain / Mattress + Shadow)
	# -------------------------------------------------------------------------
	var bed_furn: InteractableFurniture = room_builder.get_furniture("Bed_01")
	if bed_furn == null:
		push_error("[SMOKE_TEST] Bed_01 missing!")
		passed = false
	else:
		var quilt_mi: MeshInstance3D = bed_furn.get_quilt_interactive()
		var pillow_mi: MeshInstance3D = bed_furn.get_pillow_main()
		var mattress_mi: MeshInstance3D = bed_furn.get_mattress_mesh()
		var bed_shadow_mi: MeshInstance3D = bed_furn.get_bed_contact_shadow()
		if quilt_mi == null:
			push_error("[SMOKE_TEST] Bed_01 missing QuiltInteractive MeshInstance3D!")
			passed = false
		else:
			var bs_cnt: int = quilt_mi.get_blend_shape_count()
			var bs_open: int = quilt_mi.find_blend_shape_by_name("QuiltOpen")
			var bs_tucked: int = quilt_mi.find_blend_shape_by_name("QuiltTucked")
			var bs_ok: bool = (bs_cnt >= 2 and bs_open >= 0 and bs_tucked >= 0)
			var w_open_state := Vector2(-1.0, -1.0)
			var w_tucked_state := Vector2(-1.0, -1.0)
			var w_flat_state := Vector2(-1.0, -1.0)
			if bs_ok:
				bed_furn.set_bed_quilt_state("open", 0.0)
				w_open_state = Vector2(quilt_mi.get_blend_shape_value(bs_open), quilt_mi.get_blend_shape_value(bs_tucked))
				bed_furn.set_bed_quilt_state("tucked", 0.0)
				w_tucked_state = Vector2(quilt_mi.get_blend_shape_value(bs_open), quilt_mi.get_blend_shape_value(bs_tucked))
				bed_furn.set_bed_quilt_state("flat", 0.0)
				w_flat_state = Vector2(quilt_mi.get_blend_shape_value(bs_open), quilt_mi.get_blend_shape_value(bs_tucked))
			print("[SMOKE_TEST] [6a] Bed_01 QuiltInteractive: blend_shapes=%d open_idx=%d tucked_idx=%d open=%s tucked=%s flat=%s" % [
				bs_cnt,
				bs_open,
				bs_tucked,
				str(w_open_state),
				str(w_tucked_state),
				str(w_flat_state),
			])
			if not bs_ok:
				push_error("[SMOKE_TEST] Bed_01 QuiltInteractive missing QuiltOpen/QuiltTucked blend shapes (count=%d)!" % bs_cnt)
				passed = false
			else:
				var open_ok: bool = absf(w_open_state.x - 1.0) < 0.01 and absf(w_open_state.y) < 0.01
				var tucked_ok: bool = absf(w_tucked_state.x) < 0.01 and absf(w_tucked_state.y - 1.0) < 0.01
				var flat_ok: bool = absf(w_flat_state.x) < 0.01 and absf(w_flat_state.y) < 0.01
				if not (open_ok and tucked_ok and flat_ok):
					push_error("[SMOKE_TEST] Bed_01 set_bed_quilt_state blend weights mismatch!")
					passed = false

		if pillow_mi == null or mattress_mi == null or bed_shadow_mi == null:
			push_error("[SMOKE_TEST] Bed_01 missing PillowMain/Mattress/BedContactShadow!")
			passed = false
		else:
			var bs_pillow: int = pillow_mi.find_blend_shape_by_name("PillowIndented")
			var bs_mattress: int = mattress_mi.find_blend_shape_by_name("MattressIndented")
			var pm_ok: bool = (bs_pillow >= 0 and bs_mattress >= 0)
			var w_lying_exposed := Vector2(-1.0, -1.0)
			var vis_exposed: bool = false
			var w_lying_covered := Vector2(-1.0, -1.0)
			var vis_covered: bool = true
			var w_rebound := Vector2(-1.0, -1.0)
			var vis_rebound: bool = true
			if pm_ok:
				bed_furn.set_bed_body_weight(true, true, 0.0)
				w_lying_exposed = Vector2(pillow_mi.get_blend_shape_value(bs_pillow), mattress_mi.get_blend_shape_value(bs_mattress))
				vis_exposed = bed_shadow_mi.visible
				bed_furn.set_bed_body_weight(true, false, 0.0)
				w_lying_covered = Vector2(pillow_mi.get_blend_shape_value(bs_pillow), mattress_mi.get_blend_shape_value(bs_mattress))
				vis_covered = bed_shadow_mi.visible
				bed_furn.set_bed_body_weight(false, false, 0.0)
				w_rebound = Vector2(pillow_mi.get_blend_shape_value(bs_pillow), mattress_mi.get_blend_shape_value(bs_mattress))
				vis_rebound = bed_shadow_mi.visible
			print("[SMOKE_TEST] [6b] Bed_01 Pillow+Mattress+Shadow: pillow_idx=%d mattress_idx=%d lying_exp=%s(sh=%s) lying_cov=%s(sh=%s) rebound=%s(sh=%s)" % [
				bs_pillow,
				bs_mattress,
				str(w_lying_exposed),
				str(vis_exposed),
				str(w_lying_covered),
				str(vis_covered),
				str(w_rebound),
				str(vis_rebound),
			])
			if not pm_ok:
				push_error("[SMOKE_TEST] Bed_01 missing PillowIndented (%d) or MattressIndented (%d) blend shapes!" % [bs_pillow, bs_mattress])
				passed = false
			else:
				var exp_ok: bool = absf(w_lying_exposed.x - 1.0) < 0.01 and absf(w_lying_exposed.y - 1.0) < 0.01 and vis_exposed
				var cov_ok: bool = absf(w_lying_covered.x - 1.0) < 0.01 and absf(w_lying_covered.y - 1.0) < 0.01 and not vis_covered
				var reb_ok: bool = absf(w_rebound.x) < 0.01 and absf(w_rebound.y) < 0.01 and not vis_rebound
				if not (exp_ok and cov_ok and reb_ok):
					push_error("[SMOKE_TEST] Bed_01 set_bed_body_weight blend weights or BedContactShadow state mismatch!")
					passed = false

	# -------------------------------------------------------------------------
	# Check 7: Desk_01 Dress Ako desk_write anti-clipping (arms above DeskTop + back skirt clearance)
	# -------------------------------------------------------------------------
	var rig: ChibiMotionRig = chibi.motion_rig
	var desk_furn: InteractableFurniture = room_builder.get_furniture("Desk_01")
	if rig == null or desk_furn == null:
		push_error("[SMOKE_TEST] Missing ChibiMotionRig or Desk_01 for desk_write geometry check!")
		passed = false
	else:
		desk_furn.slide_desk_chair_to(InteractableFurniture.DESK_CHAIR_SEATED_OFFSET_Z, 0.0)
		chibi.global_position = desk_furn.get_action_anchor_global_position()
		chibi.rotation.y = desk_furn.get_action_world_yaw_rad()
		chibi._is_on_furniture = true
		chibi._is_interacting = true
		chibi._use_fixed_interact_yaw = true
		chibi._fixed_interact_yaw = desk_furn.get_action_world_yaw_rad()
		chibi._set_pose_mode("desk_write")
		if chibi.pencil_prop != null:
			chibi.pencil_prop.visible = true

		for _desk_f: int in range(85):
			await get_tree().physics_frame
			await get_tree().process_frame
			if rig._sit_blend >= 0.995 and _desk_f >= 55:
				break

		var has_hips: bool = rig.has_hip_helpers()
		var side_cnt: int = rig.get_skirt_side_bone_count()
		var skel: Skeleton3D = rig.get_skeleton()
		if skel != null:
			await skel.skeleton_updated

		var inv_desk: Transform3D = desk_furn.global_transform.affine_inverse()
		var b_lfarm: int = skel.find_bone("Bip001 L Forearm") if skel != null else -1
		var b_rfarm: int = skel.find_bone("Bip001 R Forearm") if skel != null else -1
		var b_lhand: int = skel.find_bone("Bip001 L Hand") if skel != null else -1
		var b_rhand: int = skel.find_bone("Bip001 R Hand") if skel != null else -1
		var b_l2: int = skel.find_bone("bone_dress_b_l_02") if skel != null else -1
		var b_r2: int = skel.find_bone("bone_dress_b_r_02") if skel != null else -1
		var b_l3: int = skel.find_bone("bone_dress_b_l_03") if skel != null else -1
		var b_r3: int = skel.find_bone("bone_dress_b_r_03") if skel != null else -1

		var lfarm_d: Vector3 = inv_desk * (skel.global_transform * skel.get_bone_global_pose(b_lfarm).origin) if (skel != null and b_lfarm >= 0) else Vector3.ZERO
		var rfarm_d: Vector3 = inv_desk * (skel.global_transform * skel.get_bone_global_pose(b_rfarm).origin) if (skel != null and b_rfarm >= 0) else Vector3.ZERO
		var lhand_d: Vector3 = inv_desk * (skel.global_transform * skel.get_bone_global_pose(b_lhand).origin) if (skel != null and b_lhand >= 0) else Vector3.ZERO
		var rhand_d: Vector3 = inv_desk * (skel.global_transform * skel.get_bone_global_pose(b_rhand).origin) if (skel != null and b_rhand >= 0) else Vector3.ZERO
		var bl2_d: Vector3 = inv_desk * (skel.global_transform * skel.get_bone_global_pose(b_l2).origin) if (skel != null and b_l2 >= 0) else Vector3(-99, -99, 99)
		var br2_d: Vector3 = inv_desk * (skel.global_transform * skel.get_bone_global_pose(b_r2).origin) if (skel != null and b_r2 >= 0) else Vector3(-99, -99, 99)
		var bl3_d: Vector3 = inv_desk * (skel.global_transform * skel.get_bone_global_pose(b_l3).origin) if (skel != null and b_l3 >= 0) else Vector3(-99, -99, 99)
		var br3_d: Vector3 = inv_desk * (skel.global_transform * skel.get_bone_global_pose(b_r3).origin) if (skel != null and b_r3 >= 0) else Vector3(-99, -99, 99)

		var pencil_tip_d: Vector3 = Vector3.ZERO
		if chibi.pencil_prop != null:
			pencil_tip_d = inv_desk * (chibi.pencil_prop.global_transform * Vector3(0.0, -0.060, 0.0))

		# Measure actual seated ChairBack front edge in Desk_01 local space
		var chair_back_front_z: float = 0.705
		var back_node: Node = desk_furn.model_root.find_child("ChairBack", true, false) if desk_furn.model_root != null else null
		if back_node is MeshInstance3D:
			var back_mi: MeshInstance3D = back_node as MeshInstance3D
			var back_aabb: AABB = back_mi.get_aabb()
			var rel_back: Transform3D = inv_desk * back_mi.global_transform
			var min_z: float = INF
			for corner_idx: int in range(8):
				var c_pt: Vector3 = rel_back * back_aabb.get_endpoint(corner_idx)
				if c_pt.z < min_z:
					min_z = c_pt.z
			if min_z < INF:
				chair_back_front_z = min_z

		print("[SMOKE_TEST] [7] Desk_01 desk_write check: sit_blend=%.3f hip_helpers=%s side_skirt=%d | L_Forearm.y=%.4f R_Forearm.y=%.4f L_Hand.y=%.4f R_Hand.y=%.4f pencil_tip=%s | b_l_02.y=%.4f b_r_02.y=%.4f (>=0.491) | b_l_03.z=%.4f b_r_03.z=%.4f (<back_front=%.4f)" % [
			rig._sit_blend,
			str(has_hips),
			side_cnt,
			lfarm_d.y,
			rfarm_d.y,
			lhand_d.y,
			rhand_d.y,
			str(pencil_tip_d),
			bl2_d.y,
			br2_d.y,
			bl3_d.z,
			br3_d.z,
			chair_back_front_z,
		])
		if not has_hips:
			push_error("[SMOKE_TEST] Dress Ako ChibiMotionRig failed to detect hip helper bones!")
			passed = false
		if side_cnt <= 0:
			push_error("[SMOKE_TEST] Dress Ako ChibiMotionRig failed to detect side skirt bones!")
			passed = false
		if lfarm_d.y < 0.772 or rfarm_d.y < 0.772:
			push_error("[SMOKE_TEST] Desk_01 forearms below DeskTop clearance (L=%.4f, R=%.4f < 0.772)!" % [lfarm_d.y, rfarm_d.y])
			passed = false
		if lhand_d.y < 0.778 or rhand_d.y < 0.778:
			push_error("[SMOKE_TEST] Desk_01 hands below DeskTop clearance (L=%.4f, R=%.4f < 0.778)!" % [lhand_d.y, rhand_d.y])
			passed = false
		if b_l2 < 0 or b_r2 < 0 or b_l3 < 0 or b_r3 < 0:
			push_error("[SMOKE_TEST] Dress Ako missing bone_dress_b_l_02/03 or b_r_02/03!")
			passed = false
		else:
			if bl2_d.y < 0.491 or br2_d.y < 0.491:
				push_error("[SMOKE_TEST] Back dress b_02 dipped below ChairSeat top 0.491 (l=%.4f, r=%.4f)!" % [bl2_d.y, br2_d.y])
				passed = false
			if bl3_d.z >= chair_back_front_z or br3_d.z >= chair_back_front_z:
				push_error("[SMOKE_TEST] Back dress tail b_03 poked past ChairBack front edge %.4f (l=%.4f, r=%.4f)!" % [chair_back_front_z, bl3_d.z, br3_d.z])
				passed = false

		# Also verify sit_desk arms clearance before exiting Desk_01
		chibi._set_pose_mode("sit_desk")
		for _sd_f: int in range(30):
			await get_tree().physics_frame
			await get_tree().process_frame
		if skel != null:
			await skel.skeleton_updated
			var sd_lf: float = (inv_desk * (skel.global_transform * skel.get_bone_global_pose(b_lfarm).origin)).y
			var sd_rf: float = (inv_desk * (skel.global_transform * skel.get_bone_global_pose(b_rfarm).origin)).y
			var sd_lh: float = (inv_desk * (skel.global_transform * skel.get_bone_global_pose(b_lhand).origin)).y
			var sd_rh: float = (inv_desk * (skel.global_transform * skel.get_bone_global_pose(b_rhand).origin)).y
			print("[SMOKE_TEST] [7b] Desk_01 sit_desk arms: L_Forearm.y=%.4f R_Forearm.y=%.4f L_Hand.y=%.4f R_Hand.y=%.4f" % [sd_lf, sd_rf, sd_lh, sd_rh])
			if sd_lf < 0.772 or sd_rf < 0.772 or sd_lh < 0.778 or sd_rh < 0.778:
				push_error("[SMOKE_TEST] Desk_01 sit_desk forearms/hands dipped below clearance!")
				passed = false

		if chibi.pencil_prop != null:
			chibi.pencil_prop.visible = false
		desk_furn.slide_desk_chair_to(0.0, 0.0)

	# -------------------------------------------------------------------------
	# Check 8: Bed_01 Dress Ako sleep_bed head-pillow clearance + relaxed sleep pose
	# -------------------------------------------------------------------------
	if rig == null or bed_furn == null:
		push_error("[SMOKE_TEST] Missing ChibiMotionRig or Bed_01 for sleep_bed head-pillow check!")
		passed = false
	else:
		bed_furn.set_bed_body_weight(true, false, 0.0)
		chibi.global_position = bed_furn.get_action_anchor_global_position()
		chibi.rotation.y = bed_furn.get_action_world_yaw_rad()
		chibi._is_on_furniture = true
		chibi._is_interacting = true
		chibi._use_fixed_interact_yaw = true
		chibi._fixed_interact_yaw = bed_furn.get_action_world_yaw_rad()
		chibi._set_pose_mode("sleep_bed")

		for _bed_f: int in range(90):
			await get_tree().physics_frame
			await get_tree().process_frame
			if rig._lie_blend >= 0.995 and rig._sit_blend <= 0.01 and absf(rad_to_deg(chibi.visual_bob_root.rotation.x) - (-81.0)) < 0.35 and _bed_f >= 55:
				break

		var skel_b: Skeleton3D = rig.get_skeleton()
		if skel_b != null:
			await skel_b.skeleton_updated

		var inv_bed: Transform3D = bed_furn.global_transform.affine_inverse()
		var b_head: int = skel_b.find_bone("Bip001 Head") if skel_b != null else -1
		var b_pelvis: int = skel_b.find_bone("Bip001 Pelvis") if skel_b != null else -1
		var b_lcalf: int = skel_b.find_bone("Bip001 L Calf") if skel_b != null else -1
		var b_rcalf: int = skel_b.find_bone("Bip001 R Calf") if skel_b != null else -1
		var b_dress_b2: int = skel_b.find_bone("bone_dress_b_l_02") if skel_b != null else -1

		var head_bed: Vector3 = inv_bed * (skel_b.global_transform * skel_b.get_bone_global_pose(b_head).origin) if (skel_b != null and b_head >= 0) else Vector3(-99, -99, -99)
		var pelv_bed: Vector3 = inv_bed * (skel_b.global_transform * skel_b.get_bone_global_pose(b_pelvis).origin) if (skel_b != null and b_pelvis >= 0) else Vector3.ZERO
		var lcalf_bed: Vector3 = inv_bed * (skel_b.global_transform * skel_b.get_bone_global_pose(b_lcalf).origin) if (skel_b != null and b_lcalf >= 0) else Vector3.ZERO
		var rcalf_bed: Vector3 = inv_bed * (skel_b.global_transform * skel_b.get_bone_global_pose(b_rcalf).origin) if (skel_b != null and b_rcalf >= 0) else Vector3.ZERO

		var back_scale_restored: bool = true
		if skel_b != null and b_dress_b2 >= 0:
			var cur_s: Vector3 = skel_b.get_bone_pose_scale(b_dress_b2)
			var rest_s: Vector3 = skel_b.get_bone_rest(b_dress_b2).basis.get_scale()
			back_scale_restored = (cur_s.distance_to(rest_s) < 0.01)

		print("[SMOKE_TEST] [8] Bed_01 sleep_bed check: lie_blend=%.3f tilt_x=%.2fdeg Head=%s (y>=0.695) Pelvis=%s L_Calf=%s R_Calf=%s back_skirt_scale_restored=%s" % [
			rig._lie_blend,
			rad_to_deg(chibi.visual_bob_root.rotation.x),
			str(head_bed),
			str(pelv_bed),
			str(lcalf_bed),
			str(rcalf_bed),
			str(back_scale_restored),
		])
		if b_head < 0:
			push_error("[SMOKE_TEST] Dress Ako missing Bip001 Head bone!")
			passed = false
		elif head_bed.y < 0.695:
			push_error("[SMOKE_TEST] Bed_01 sleep_bed Bip001 Head dipped below 0.695m pillow clearance (y=%.4f)!" % head_bed.y)
			passed = false
		if not back_scale_restored:
			push_error("[SMOKE_TEST] Back skirt bone pose_scale did not restore to rest scale after leaving seated pose!")
			passed = false

		bed_furn.set_bed_body_weight(false, false, 0.0)
		chibi._is_on_furniture = false
		chibi._is_interacting = false
		chibi._use_fixed_interact_yaw = false
		chibi._set_pose_mode("stand")

	# -------------------------------------------------------------------------
	# Check 9: 3rd Character Dress Hina (hina_dress.glb) Universal Engine Verification
	# -------------------------------------------------------------------------
	var hina: ChibiAgent = spawn_chibi_agent(ChibiProfile.create_hina_dress(), Vector3(-0.75, 0.0, 0.95), 16.0)
	var hina_c9_state: _ResidentStateType = sim_engine.get_resident(hina.agent_id)
	if hina_c9_state != null:
		hina_c9_state.idle_decision_timer = 120.0
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().physics_frame

	var h_rig: ChibiMotionRig = hina.motion_rig
	var h_skel: Skeleton3D = h_rig.get_skeleton() if h_rig != null else null
	var h_bones: int = h_skel.get_bone_count() if h_skel != null else 0
	var h_mouths: int = hina.face_ctrl.mouth_count if hina.face_ctrl != null else 0
	var h_idle_vis: int = hina.face_ctrl.get_visible_mouth_count() if hina.face_ctrl != null else -1
	var h_idle_active: String = hina.face_ctrl.active_mouth_name if hina.face_ctrl != null else ""

	hina.set_emotion("panic")
	await get_tree().process_frame
	await get_tree().process_frame
	var h_panic_vis: int = hina.face_ctrl.get_visible_mouth_count() if hina.face_ctrl != null else -1
	var h_panic_active: String = hina.face_ctrl.active_mouth_name if hina.face_ctrl != null else ""
	hina.set_emotion("normal")

	var h_hips: bool = h_rig.has_hip_helpers() if h_rig != null else false
	var h_frill_as_skirt: bool = h_rig.has_frill_marked_as_skirt() if h_rig != null else true
	var h_wings: int = h_rig.get_wing_bone_count() if h_rig != null else 0
	var h_ribbons: int = h_rig.get_back_ribbon_bone_count() if h_rig != null else 0
	var h_back_out_deg: float = -1.0
	if h_rig != null and h_skel != null:
		var b_sb00: int = h_skel.find_bone("bone_skirtB00")
		for sb_item in h_rig._spring_bones:
			if sb_item.bone_idx == b_sb00:
				h_back_out_deg = sb_item.rest_out_deg
				break

	print("[SMOKE_TEST] [9a] Dress Hina (hina_dress.glb): meshes=%d scale=%.3f ([0.88,1.15]) bones=%d (>=100) mouths=%d idle_vis=%d('%s') panic_vis=%d('%s') hips=%s frill_as_skirt=%s wings=%d back_ribbons=%d skirtB_rest_out=%.1fdeg" % [
		hina.loaded_mesh_count,
		hina.normalized_scale,
		h_bones,
		h_mouths,
		h_idle_vis,
		h_idle_active,
		h_panic_vis,
		h_panic_active,
		str(h_hips),
		str(h_frill_as_skirt),
		h_wings,
		h_ribbons,
		h_back_out_deg,
	])

	if hina.loaded_mesh_count <= 0:
		push_error("[SMOKE_TEST] Dress Hina loaded_mesh_count == 0!")
		passed = false
	if hina.normalized_scale < 0.88 or hina.normalized_scale > 1.15:
		push_error("[SMOKE_TEST] Dress Hina normalized_scale %.3f outside [0.88, 1.15]!" % hina.normalized_scale)
		passed = false
	if h_mouths != 6:
		push_error("[SMOKE_TEST] Expected Dress Hina mouth_count == 6, got %d!" % h_mouths)
		passed = false
	if h_idle_vis != 1 or h_panic_vis != 1:
		push_error("[SMOKE_TEST] Expected Dress Hina visible_mouths == 1 in idle (%d) & panic (%d)!" % [h_idle_vis, h_panic_vis])
		passed = false
	if h_panic_active != "Mouth_402" and h_panic_active != "Mouth_300":
		push_error("[SMOKE_TEST] Expected Dress Hina panic mouth fallback to Mouth_402/Mouth_300, got '%s'!" % h_panic_active)
		passed = false
	if h_bones < 100:
		push_error("[SMOKE_TEST] Dress Hina ChibiMotionRig bound wrong skeleton (bones=%d < 100)!" % h_bones)
		passed = false
	if not h_hips:
		push_error("[SMOKE_TEST] Dress Hina failed to detect hip helpers!")
		passed = false
	if h_frill_as_skirt:
		push_error("[SMOKE_TEST] Dress Hina upper-body frill bone was misclassified as is_skirt_garment!")
		passed = false
	if h_wings <= 0:
		push_error("[SMOKE_TEST] Dress Hina failed to detect wing bones!")
		passed = false
	if h_ribbons <= 0:
		push_error("[SMOKE_TEST] Dress Hina failed to detect back_ribbon bones!")
		passed = false

	# Check 9b: Dress Hina Desk_01 desk_write steady-state anti-clipping
	if h_rig == null or h_skel == null or desk_furn == null:
		push_error("[SMOKE_TEST] Missing Hina rig/skeleton or Desk_01 for [9b]!")
		passed = false
	else:
		desk_furn.slide_desk_chair_to(InteractableFurniture.DESK_CHAIR_SEATED_OFFSET_Z, 0.0)
		hina.global_position = desk_furn.get_action_anchor_global_position()
		hina.rotation.y = desk_furn.get_action_world_yaw_rad()
		hina._is_on_furniture = true
		hina._is_interacting = true
		hina._use_fixed_interact_yaw = true
		hina._fixed_interact_yaw = desk_furn.get_action_world_yaw_rad()
		hina._set_pose_mode("desk_write")

		for _hd_f: int in range(85):
			await get_tree().physics_frame
			await get_tree().process_frame
			if h_rig._sit_blend >= 0.995 and _hd_f >= 55:
				break
		await h_skel.skeleton_updated

		var inv_desk_h: Transform3D = desk_furn.global_transform.affine_inverse()
		var hb_lfarm: int = h_skel.find_bone("Bip001 L Forearm")
		var hb_rfarm: int = h_skel.find_bone("Bip001 R Forearm")
		var hb_lhand: int = h_skel.find_bone("Bip001 L Hand")
		var hb_rhand: int = h_skel.find_bone("Bip001 R Hand")
		var hb_wl3: int = h_skel.find_bone("bone_Wing_L_03")
		var hb_wr3: int = h_skel.find_bone("bone_Wing_R_03")
		var hb_sb2: int = h_skel.find_bone("bone_skirtB02")
		var hb_sb3: int = h_skel.find_bone("bone_skirtB03")
		var hb_rl2: int = h_skel.find_bone("bone_Ribbon_L_02")
		var hb_rr2: int = h_skel.find_bone("bone_Ribbon_R_02")

		var h_lfarm_d: Vector3 = inv_desk_h * (h_skel.global_transform * h_skel.get_bone_global_pose(hb_lfarm).origin) if hb_lfarm >= 0 else Vector3.ZERO
		var h_rfarm_d: Vector3 = inv_desk_h * (h_skel.global_transform * h_skel.get_bone_global_pose(hb_rfarm).origin) if hb_rfarm >= 0 else Vector3.ZERO
		var h_lhand_d: Vector3 = inv_desk_h * (h_skel.global_transform * h_skel.get_bone_global_pose(hb_lhand).origin) if hb_lhand >= 0 else Vector3.ZERO
		var h_rhand_d: Vector3 = inv_desk_h * (h_skel.global_transform * h_skel.get_bone_global_pose(hb_rhand).origin) if hb_rhand >= 0 else Vector3.ZERO
		var h_wl3_d: Vector3 = inv_desk_h * (h_skel.global_transform * h_skel.get_bone_global_pose(hb_wl3).origin) if hb_wl3 >= 0 else Vector3(-99, -99, 99)
		var h_wr3_d: Vector3 = inv_desk_h * (h_skel.global_transform * h_skel.get_bone_global_pose(hb_wr3).origin) if hb_wr3 >= 0 else Vector3(-99, -99, 99)
		var h_sb2_d: Vector3 = inv_desk_h * (h_skel.global_transform * h_skel.get_bone_global_pose(hb_sb2).origin) if hb_sb2 >= 0 else Vector3(-99, -99, 99)
		var h_sb3_d: Vector3 = inv_desk_h * (h_skel.global_transform * h_skel.get_bone_global_pose(hb_sb3).origin) if hb_sb3 >= 0 else Vector3(-99, -99, 99)
		var h_rl2_d: Vector3 = inv_desk_h * (h_skel.global_transform * h_skel.get_bone_global_pose(hb_rl2).origin) if hb_rl2 >= 0 else Vector3.ZERO
		var h_rr2_d: Vector3 = inv_desk_h * (h_skel.global_transform * h_skel.get_bone_global_pose(hb_rr2).origin) if hb_rr2 >= 0 else Vector3.ZERO

		print("[SMOKE_TEST] [9b] Dress Hina Desk_01 desk_write: sit_blend=%.3f | L_Forearm.y=%.4f R_Forearm.y=%.4f (>=0.768) L_Hand.y=%.4f R_Hand.y=%.4f (>=0.774) | Wing_L_03.y=%.4f Wing_R_03.y=%.4f (>=0.491) | skirtB02.y=%.4f (>=0.491) skirtB03.z=%.4f (<0.696) | Ribbon_L_02.y=%.4f Ribbon_R_02.y=%.4f" % [
			h_rig._sit_blend,
			h_lfarm_d.y,
			h_rfarm_d.y,
			h_lhand_d.y,
			h_rhand_d.y,
			h_wl3_d.y,
			h_wr3_d.y,
			h_sb2_d.y,
			h_sb3_d.z,
			h_rl2_d.y,
			h_rr2_d.y,
		])

		if h_lfarm_d.y < 0.768 or h_rfarm_d.y < 0.768:
			push_error("[SMOKE_TEST] Dress Hina forearms below 0.768m DeskTop clearance (L=%.4f, R=%.4f)!" % [h_lfarm_d.y, h_rfarm_d.y])
			passed = false
		if h_lhand_d.y < 0.774 or h_rhand_d.y < 0.774:
			push_error("[SMOKE_TEST] Dress Hina hands below 0.774m DeskTop clearance (L=%.4f, R=%.4f)!" % [h_lhand_d.y, h_rhand_d.y])
			passed = false
		if hb_wl3 < 0 or hb_wr3 < 0 or h_wl3_d.y < 0.491 or h_wr3_d.y < 0.491:
			push_error("[SMOKE_TEST] Dress Hina wing tips dipped below 0.491m ChairSeat top (L=%.4f, R=%.4f)!" % [h_wl3_d.y, h_wr3_d.y])
			passed = false
		if hb_sb2 < 0 or hb_sb3 < 0:
			push_error("[SMOKE_TEST] Dress Hina missing bone_skirtB02/03!")
			passed = false
		else:
			if h_sb2_d.y < 0.491:
				push_error("[SMOKE_TEST] Dress Hina bone_skirtB02 dipped below 0.491m ChairSeat top (y=%.4f)!" % h_sb2_d.y)
				passed = false
			if h_sb3_d.z >= 0.696:
				push_error("[SMOKE_TEST] Dress Hina bone_skirtB03 poked past 0.696m ChairBack clearance (z=%.4f)!" % h_sb3_d.z)
				passed = false

		desk_furn.slide_desk_chair_to(0.0, 0.0)

	# Check 9c: Dress Hina Bed_01 sleep_bed head-pillow clearance + wing/skirt scale restoration
	if h_rig == null or h_skel == null or bed_furn == null:
		push_error("[SMOKE_TEST] Missing Hina rig/skeleton or Bed_01 for [9c]!")
		passed = false
	else:
		bed_furn.set_bed_body_weight(true, false, 0.0)
		hina.global_position = bed_furn.get_action_anchor_global_position()
		hina.rotation.y = bed_furn.get_action_world_yaw_rad()
		hina._is_on_furniture = true
		hina._is_interacting = true
		hina._use_fixed_interact_yaw = true
		hina._fixed_interact_yaw = bed_furn.get_action_world_yaw_rad()
		hina._set_pose_mode("sleep_bed")

		for _hb_f: int in range(90):
			await get_tree().physics_frame
			await get_tree().process_frame
			if h_rig._lie_blend >= 0.995 and h_rig._sit_blend <= 0.01 and absf(rad_to_deg(hina.visual_bob_root.rotation.x) - (-81.0)) < 0.35 and _hb_f >= 55:
				break
		await h_skel.skeleton_updated

		var inv_bed_h: Transform3D = bed_furn.global_transform.affine_inverse()
		var hb_head: int = h_skel.find_bone("Bip001 Head")
		var h_head_bed: Vector3 = inv_bed_h * (h_skel.global_transform * h_skel.get_bone_global_pose(hb_head).origin) if hb_head >= 0 else Vector3(-99, -99, -99)

		var h_scales_ok: bool = true
		for check_bn: String in ["bone_Wing_L_00", "bone_Wing_L_03", "bone_Wing_R_00", "bone_Wing_R_03", "bone_Ribbon_L_02", "bone_Ribbon_R_02", "bone_skirtB01", "bone_skirtB02", "bone_skirtB03"]:
			var b_i: int = h_skel.find_bone(check_bn)
			if b_i >= 0:
				var cur_sc: Vector3 = h_skel.get_bone_pose_scale(b_i)
				var rest_sc: Vector3 = h_skel.get_bone_rest(b_i).basis.get_scale()
				if cur_sc.distance_to(rest_sc) >= 0.01:
					push_error("[SMOKE_TEST] Dress Hina bone '%s' scale did not restore after leaving seat (cur=%s, rest=%s)!" % [check_bn, str(cur_sc), str(rest_sc)])
					h_scales_ok = false

		print("[SMOKE_TEST] [9c] Dress Hina Bed_01 sleep_bed: lie_blend=%.3f Head=%s (y>=0.680) wing_ribbon_skirt_scales_restored=%s" % [
			h_rig._lie_blend,
			str(h_head_bed),
			str(h_scales_ok),
		])
		if hb_head < 0 or h_head_bed.y < 0.680:
			push_error("[SMOKE_TEST] Dress Hina sleep_bed Bip001 Head dipped below 0.680m pillow clearance (y=%.4f)!" % h_head_bed.y)
			passed = false
		if not h_scales_ok:
			passed = false

		bed_furn.set_bed_body_weight(false, false, 0.0)

	remove_chibi_agent(hina)
	await get_tree().process_frame

	# -------------------------------------------------------------------------
	# Check 10: V4.0 Fixed Camera Framing, Close-up Focus, Floating HUD & Sofa_01 Dual-Slot Nav
	# -------------------------------------------------------------------------
	var framing_preset: Dictionary = room_builder.get_camera_framing_preset()
	var preset_keys_ok: bool = (
		framing_preset.has("anchor")
		and framing_preset.has("fov")
		and framing_preset.has("yaw_deg")
		and framing_preset.has("pitch_deg")
		and framing_preset.has("distance")
		and framing_preset.has("min_distance")
		and framing_preset.has("max_distance")
	)
	var cam_h_off: float = camera_rig.camera.h_offset if (camera_rig != null and camera_rig.camera != null) else 999.0
	var cam_yaw: float = camera_rig.yaw_pivot.rotation_degrees.y if (camera_rig != null and camera_rig.yaw_pivot != null) else 999.0
	var cam_dist: float = camera_rig.default_distance if camera_rig != null else 999.0
	var drawer_init_open: bool = hud.is_any_drawer_open() if hud != null else true
	var initial_zoomed: bool = camera_rig.is_zoomed_or_focused() if camera_rig != null else true

	camera_rig.focus_on_agent(chibi)
	await get_tree().process_frame
	await get_tree().process_frame
	var focused_state: bool = camera_rig.is_zoomed_or_focused()
	var focused_h_off: float = camera_rig.camera.h_offset
	var focused_yaw: float = camera_rig.yaw_pivot.rotation_degrees.y

	camera_rig.reset_to_overview()
	await get_tree().process_frame
	await get_tree().process_frame
	var reset_state: bool = camera_rig.is_zoomed_or_focused()

	# Verify both Sofa_01 slots (0 & 1) and Room walkable point are reachable after 76-deg sofa angling
	var sofa_slots_ok: bool = true
	var sofa_nav_summary: String = ""
	var sofa_check: InteractableFurniture = room_builder.get_furniture("Sofa_01")
	if sofa_check == null or sofa_check.get_slot_count() < 2:
		sofa_slots_ok = false
		sofa_nav_summary = "missing"
	else:
		var slot_parts: Array[String] = []
		for s_idx: int in range(sofa_check.get_slot_count()):
			var s_goal: Vector3 = sofa_check.get_interact_global_position_for_slot(s_idx)
			var s_snap: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, s_goal)
			var s_path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, start_snap, s_snap, true)
			var s_err: float = s_snap.distance_to(s_goal)
			slot_parts.append("s%d(pts=%d,err=%.3fm)" % [s_idx, s_path.size(), s_err])
			if s_path.size() < 2 or s_err > 0.45:
				sofa_slots_ok = false
		sofa_nav_summary = ", ".join(slot_parts)

	var room_pt: Vector3 = room_builder.get_random_walkable_point(nav_map)
	var room_snap: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, room_pt)
	var room_path: PackedVector3Array = NavigationServer3D.map_get_path(nav_map, start_snap, room_snap, true)
	var room_nav_ok: bool = (room_path.size() >= 2 and room_snap.distance_to(room_pt) <= 0.45)

	print("[SMOKE_TEST] [10] V4.0 Fixed Camera & Floating HUD: preset_ok=%s h_offset=%.3f yaw=%.2f dist=%.2f(<=11.2) drawer_open=%s init_zoomed=%s focus_zoomed=%s(h=%.3f,yaw=%.2f) reset_zoomed=%s Sofa_01=[%s] Room_01_nav=%s" % [
		str(preset_keys_ok),
		cam_h_off,
		cam_yaw,
		cam_dist,
		str(drawer_init_open),
		str(initial_zoomed),
		str(focused_state),
		focused_h_off,
		focused_yaw,
		str(reset_state),
		sofa_nav_summary,
		str(room_nav_ok),
	])
	if not preset_keys_ok:
		push_error("[SMOKE_TEST] RoomBuilder.get_camera_framing_preset() missing required framing keys!")
		passed = false
	if absf(cam_h_off) > 0.0001 or absf(focused_h_off) > 0.0001:
		push_error("[SMOKE_TEST] Expected camera_rig.camera.h_offset == 0.0, got %.4f / %.4f!" % [cam_h_off, focused_h_off])
		passed = false
	if absf(cam_yaw) > 0.0001 or absf(focused_yaw) > 0.0001 or absf(camera_rig.default_yaw_deg) > 0.0001:
		push_error("[SMOKE_TEST] Expected fixed camera yaw == 0.0, got %.2f / %.2f!" % [cam_yaw, focused_yaw])
		passed = false
	if cam_dist > 11.2:
		push_error("[SMOKE_TEST] Expected camera_rig.default_distance <= 11.2, got %.2f!" % cam_dist)
		passed = false
	if drawer_init_open:
		push_error("[SMOKE_TEST] Expected HUD drawers collapsed by default (is_any_drawer_open() == false)!")
		passed = false
	if initial_zoomed or not focused_state or reset_state:
		push_error("[SMOKE_TEST] Camera focus/reset state machine mismatch (init=%s, focus=%s, reset=%s)!" % [str(initial_zoomed), str(focused_state), str(reset_state)])
		passed = false
	if not sofa_slots_ok:
		push_error("[SMOKE_TEST] Sofa_01 dual-slot NavMesh path check failed (%s)!" % sofa_nav_summary)
		passed = false
	if not room_nav_ok:
		push_error("[SMOKE_TEST] Room_01 walkable point NavMesh path check failed!")
		passed = false

	# -------------------------------------------------------------------------
	# Check 11: V4.1 6-Anchor Day-Night Lighting Contrast & Procedural Sky Shader
	# -------------------------------------------------------------------------
	var prev_bed_in_use: bool = room_builder.bed_in_use
	var prev_desk_in_use: bool = room_builder.desk_in_use
	room_builder.bed_in_use = false
	room_builder.desk_in_use = false

	var sky_node: MeshInstance3D = room_builder.find_child("ExteriorSunnySkyPanel", true, false) as MeshInstance3D
	var sky_shader_mat: ShaderMaterial = (
		sky_node.material_override as ShaderMaterial
		if (sky_node != null and sky_node.material_override is ShaderMaterial)
		else null
	)
	var sky_is_shader: bool = (sky_shader_mat != null)

	# Morning (09:30)
	room_builder.update_time_of_day(9.5)
	var morn_amb: float = room_builder._env.ambient_light_energy if room_builder._env != null else 0.0
	var morn_ceil: float = room_builder.ceiling_bounce.light_energy if room_builder.ceiling_bounce != null else 0.0
	var morn_bed_lamp: float = room_builder.bedside_lamp_light.light_energy if room_builder.bedside_lamp_light != null else 0.0
	var morn_stars: float = float(sky_shader_mat.get_shader_parameter("star_intensity")) if sky_is_shader else -1.0

	# Sunset (17:30)
	room_builder.update_time_of_day(17.5)
	var sunset_col: Color = room_builder.sun_light.light_color if room_builder.sun_light != null else Color.BLACK
	var sunset_warmth: float = sunset_col.r - sunset_col.b

	# Deep Night (22:45)
	room_builder.update_time_of_day(22.75)
	var night_amb: float = room_builder._env.ambient_light_energy if room_builder._env != null else 999.0
	var night_ceil: float = room_builder.ceiling_bounce.light_energy if room_builder.ceiling_bounce != null else 999.0
	var night_bed_lamp: float = room_builder.bedside_lamp_light.light_energy if room_builder.bedside_lamp_light != null else 0.0
	var night_col: Color = room_builder.sun_light.light_color if room_builder.sun_light != null else Color.BLACK
	var night_stars: float = float(sky_shader_mat.get_shader_parameter("star_intensity")) if sky_is_shader else -1.0

	var amb_drop_ratio: float = (morn_amb - night_amb) / maxf(morn_amb, 0.0001)
	var ceil_drop_ratio: float = (morn_ceil - night_ceil) / maxf(morn_ceil, 0.0001)
	var bed_lamp_delta: float = night_bed_lamp - morn_bed_lamp

	print("[SMOKE_TEST] [11] V4.1 Day-Night Lighting & Sky: amb=%.2f->%.2f(-%.1f%%) ceil=%.2f->%.2f(-%.1f%%) bed_lamp=%.2f->%.2f(+%.2f) sunset_r-b=%.2f night_sun=(r=%.2f,b=%.2f) sky_shader=%s stars=%.2f->%.2f" % [
		morn_amb,
		night_amb,
		amb_drop_ratio * 100.0,
		morn_ceil,
		night_ceil,
		ceil_drop_ratio * 100.0,
		morn_bed_lamp,
		night_bed_lamp,
		bed_lamp_delta,
		sunset_warmth,
		night_col.r,
		night_col.b,
		str(sky_is_shader),
		morn_stars,
		night_stars,
	])

	if amb_drop_ratio < 0.55:
		push_error("[SMOKE_TEST] Night ambient_light_energy drop %.1f%% < 55%% (morn=%.2f, night=%.2f)!" % [amb_drop_ratio * 100.0, morn_amb, night_amb])
		passed = false
	if ceil_drop_ratio < 0.55:
		push_error("[SMOKE_TEST] Night ceiling_bounce.light_energy drop %.1f%% < 55%% (morn=%.2f, night=%.2f)!" % [ceil_drop_ratio * 100.0, morn_ceil, night_ceil])
		passed = false
	if bed_lamp_delta < 1.5:
		push_error("[SMOKE_TEST] Night bedside_lamp_light boost +%.2f < 1.5 (morn=%.2f, night=%.2f)!" % [bed_lamp_delta, morn_bed_lamp, night_bed_lamp])
		passed = false
	if sunset_warmth < 0.45:
		push_error("[SMOKE_TEST] Sunset sun_light.light_color not warm orange enough (r - b = %.3f < 0.45)!" % sunset_warmth)
		passed = false
	if not (night_col.b > night_col.r):
		push_error("[SMOKE_TEST] Night sun_light.light_color not cool moonlight blue (r=%.3f, b=%.3f)!" % [night_col.r, night_col.b])
		passed = false
	if not sky_is_shader:
		push_error("[SMOKE_TEST] ExteriorSunnySkyPanel does not use ShaderMaterial!")
		passed = false
	else:
		if night_stars < 0.7:
			push_error("[SMOKE_TEST] Night sky star_intensity %.3f < 0.7!" % night_stars)
			passed = false
		if morn_stars > 0.05:
			push_error("[SMOKE_TEST] Morning sky star_intensity %.3f > 0.05!" % morn_stars)
			passed = false

	# Restore initial morning period cleanly
	room_builder.bed_in_use = prev_bed_in_use
	room_builder.desk_in_use = prev_desk_in_use
	sim_engine.game_minutes = START_MINUTES
	room_builder.update_time_of_day(START_MINUTES / 60.0)
	if hud != null:
		hud.update_clock_with_phase(_format_clock(), START_MINUTES / 60.0)

	# -------------------------------------------------------------------------
	# Check 12: Phase 2 LifeSimEngine + HUD + SocialDirector E2E Check
	# -------------------------------------------------------------------------
	var ako_st_12: _ResidentStateType = sim_engine.get_resident(chibi.agent_id)
	var desk_12: InteractableFurniture = room_builder.get_furniture("Desk_01")
	if ako_st_12 == null or desk_12 == null:
		push_error("[SMOKE_TEST] [12] Missing Ako ResidentLifeState or Desk_01!")
		passed = false
	else:
		_set_hud_focus_agent(chibi)
		ako_st_12.idle_decision_timer = 120.0

		# 12a: Hostile (-65) drag-drop onto Desk_01 must be rejected & evict from Desk_01
		sim_engine.rel_graph.set_affinity(_RelationsType.PLAYER_ID, chibi.agent_id, -65.0, "smoke_12a", sim_engine.current_day)
		_last_player_affinity_map[chibi.agent_id] = -65.0
		chibi.enter_furniture_interaction(desk_12, "study")
		sim_engine.set_resident_paused(chibi.agent_id, true, "held")
		_on_agent_dropped_on_furniture(chibi, desk_12, "study")
		await get_tree().process_frame
		await get_tree().process_frame

		var c12a_phase: String = ako_st_12.task_phase
		var c12a_desk_occ: Array[String] = desk_12.get_occupant_ids()
		var c12a_aff_txt: String = hud.affinity_label.text if (hud != null and hud.affinity_label != null) else ""
		var c12a_badge_ok: bool = c12a_aff_txt.contains("抵触") and c12a_aff_txt.contains("-")
		print("[SMOKE_TEST] [12a] Hostile drag-drop Desk_01 reject: phase=%s desk_occ=%s badge='%s'" % [
			c12a_phase,
			str(c12a_desk_occ),
			c12a_aff_txt,
		])
		if c12a_phase != "idle":
			push_error("[SMOKE_TEST] [12a] Expected task_phase == 'idle' after hostile drop reject, got '%s'!" % c12a_phase)
			passed = false
		if c12a_desk_occ.has(chibi.agent_id):
			push_error("[SMOKE_TEST] [12a] Expected Desk_01 occupants to exclude Ako after reject, got %s!" % str(c12a_desk_occ))
			passed = false
		if not c12a_badge_ok:
			push_error("[SMOKE_TEST] [12a] Expected HUD affinity badge to show hostile/negative state, got '%s'!" % c12a_aff_txt)
			passed = false

		# Cleanly settle Ako back onto the floor after 12a chair-dismount animation
		if chibi._hop_tween != null and chibi._hop_tween.is_valid():
			chibi._hop_tween.kill()
			chibi._hop_tween = null
		chibi._is_transitioning = false
		chibi.release_furniture_if_any()
		chibi.set_idle()
		desk_12.slide_desk_chair_to(0.0, 0.0)

		# 12b: High-affinity (+75) fatigued negotiation bar & choice loop
		sim_engine.rel_graph.set_affinity(_RelationsType.PLAYER_ID, chibi.agent_id, 75.0, "smoke_12b", sim_engine.current_day)
		_last_player_affinity_map[chibi.agent_id] = 75.0
		ako_st_12.energy = 15.0
		ako_st_12.stress = 24.0
		ako_st_12.mood = 76.0
		ako_st_12.idle_decision_timer = 120.0
		sim_engine.submit_user_message(chibi.agent_id, "去书桌学习吧", true, false)

		var c12b_bar_opened: bool = hud.is_negotiation_bar_open() if hud != null else false
		hud.negotiation_choice_selected.emit(chibi.agent_id, "accept_rest")
		var c12b_bar_closed: bool = (not hud.is_negotiation_bar_open()) if hud != null else false
		var c12b_aff_after: float = sim_engine.rel_graph.get_affinity(_RelationsType.PLAYER_ID, chibi.agent_id)
		print("[SMOKE_TEST] [12b] Fatigued negotiation loop: opened=%s closed=%s affinity_after=%.1f (>75.0)" % [
			str(c12b_bar_opened),
			str(c12b_bar_closed),
			c12b_aff_after,
		])
		if not c12b_bar_opened:
			push_error("[SMOKE_TEST] [12b] Expected hud.is_negotiation_bar_open() == true!")
			passed = false
		if not c12b_bar_closed:
			push_error("[SMOKE_TEST] [12b] Expected hud.is_negotiation_bar_open() == false after accept_rest!")
			passed = false
		if c12b_aff_after <= 75.0:
			push_error("[SMOKE_TEST] [12b] Expected affinity > 75.0 after accept_rest, got %.2f!" % c12b_aff_after)
			passed = false

		sim_engine.notify_task_aborted(chibi.agent_id, "")
		ako_st_12.idle_decision_timer = 120.0
		chibi.set_idle()

		# 12c: Guest Hina dual-resident registration & 3D social micro-theater
		_on_guest_toggle_requested()
		var c12c_hina_spawned: bool = guest_hina != null and is_instance_valid(guest_hina)
		var c12c_hina_state: _ResidentStateType = sim_engine.get_resident(guest_hina.agent_id) if c12c_hina_spawned else null
		var c12c_theater_ok: bool = false
		var c12c_pair_aff: float = 0.0
		if c12c_hina_spawned and c12c_hina_state != null:
			ako_st_12.idle_decision_timer = 120.0
			c12c_hina_state.idle_decision_timer = 120.0
			chibi.set_idle()
			guest_hina.set_idle()
			chibi.global_position = Vector3(-0.30, 0.0, 0.90)
			guest_hina.global_position = Vector3(0.45, 0.0, 0.90)
			c12c_theater_ok = social_director.trigger_micro_theater_now(chibi, guest_hina)
			c12c_pair_aff = sim_engine.rel_graph.get_affinity(chibi.agent_id, guest_hina.agent_id)

		print("[SMOKE_TEST] [12c] Guest Hina & SocialDirector: spawned=%s registered=%s theater_ok=%s pair_aff=%.1f (>68.0)" % [
			str(c12c_hina_spawned),
			str(c12c_hina_state != null),
			str(c12c_theater_ok),
			c12c_pair_aff,
		])
		if not c12c_hina_spawned or c12c_hina_state == null:
			push_error("[SMOKE_TEST] [12c] Guest Hina failed to spawn or register in LifeSimEngine!")
			passed = false
		if not c12c_theater_ok:
			push_error("[SMOKE_TEST] [12c] social_director.trigger_micro_theater_now returned false!")
			passed = false
		if c12c_pair_aff <= 68.0:
			push_error("[SMOKE_TEST] [12c] Expected Ako-Hina affinity > 68.0 after social theater, got %.2f!" % c12c_pair_aff)
			passed = false

		# Dismiss guest Hina & restore Ako initial state cleanly
		if c12c_hina_spawned:
			_on_guest_toggle_requested()
		if ako_st_12.is_paused:
			push_error("[SMOKE_TEST] [12c] Ako remained paused after dismissing Hina from social theater!")
			passed = false

		var init_aff: float = chibi.character_profile.initial_player_affinity if chibi.character_profile != null else 35.0
		sim_engine.rel_graph.set_affinity(_RelationsType.PLAYER_ID, chibi.agent_id, init_aff, "", sim_engine.current_day)
		_last_player_affinity_map[chibi.agent_id] = init_aff
		ako_st_12.energy = 78.0
		ako_st_12.hunger = 72.0
		ako_st_12.mood = 76.0
		ako_st_12.stress = 24.0
		ako_st_12.social = 70.0
		ako_st_12.idle_decision_timer = 120.0
		chibi.global_position = Vector3(0.05, 0.0, 0.65)
		chibi.set_idle()
		_refresh_hud()

	# -------------------------------------------------------------------------
	# Check 13: Phase 3A Roster Switch, Memory Retention & Live Theme Decoration Check
	# -------------------------------------------------------------------------
	var ako_st_13: _ResidentStateType = sim_engine.get_resident("ako_dress")
	if ako_st_13 == null:
		push_error("[SMOKE_TEST] [13] Missing Ako ResidentLifeState!")
		passed = false
	else:
		# 13a: Switch primary to arisu_maid + invite 2 guests (yuuka_pajama & noa_pajama -> 3 in room)
		#      Verify Seminar micro-theater auto-triggers with affinity > 84.0 & off-room Ako memory stays intact!
		ako_st_13.add_long_term_memory("Phase3_Ako_Memory")
		hud.primary_resident_switch_requested.emit("arisu_maid")
		hud.guest_resident_toggle_requested.emit("yuuka_pajama")
		hud.guest_resident_toggle_requested.emit("noa_pajama")
		await get_tree().process_frame
		await get_tree().physics_frame
		await get_tree().process_frame

		var c13a_count: int = agents.size()
		var arisu_13: ChibiAgent = _find_agent_by_id("arisu_maid")
		var yuuka_13: ChibiAgent = _find_agent_by_id("yuuka_pajama")
		var noa_13: ChibiAgent = _find_agent_by_id("noa_pajama")
		var c13a_theater_ok: bool = false
		var c13a_pair_aff: float = 0.0
		if arisu_13 != null and yuuka_13 != null and noa_13 != null:
			for ag13: ChibiAgent in [arisu_13, yuuka_13, noa_13]:
				var st13: _ResidentStateType = sim_engine.get_resident(ag13.agent_id)
				if st13 != null:
					sim_engine.notify_task_aborted(ag13.agent_id, "")
					sim_engine.set_resident_paused(ag13.agent_id, false)
					st13.idle_decision_timer = 120.0
				ag13.set_idle()
			# Place Arisu away (>2m) and Yuuka & Noa together so SocialDirector auto-triggers Seminar micro-theater
			arisu_13.global_position = Vector3(0.05, 0.0, -1.25)
			yuuka_13.global_position = Vector3(-0.35, 0.0, 1.05)
			noa_13.global_position = Vector3(0.35, 0.0, 1.05)
			social_director._cooldown_elapsed = _SocialDirectorType.BEAT_COOLDOWN_SEC
			social_director.step(0.05, agents)
			c13a_theater_ok = (
				social_director.is_in_social_theater("yuuka_pajama")
				and social_director.is_in_social_theater("noa_pajama")
			)
			c13a_pair_aff = sim_engine.rel_graph.get_affinity("yuuka_pajama", "noa_pajama")

		# Switch primary back to ako_dress and dismiss both guests
		hud.primary_resident_switch_requested.emit("ako_dress")
		hud.guest_resident_toggle_requested.emit("yuuka_pajama")
		hud.guest_resident_toggle_requested.emit("noa_pajama")
		await get_tree().process_frame
		await get_tree().physics_frame

		var ako_st_13_back: _ResidentStateType = sim_engine.get_resident("ako_dress")
		var c13a_mem_retained: bool = (
			ako_st_13_back != null
			and ako_st_13_back.in_room
			and ako_st_13_back.long_term_memories.has("Phase3_Ako_Memory")
		)
		var c13a_back_count: int = agents.size()
		print("[SMOKE_TEST] [13a] Roster 3-in-room & Memory Retention: peak_agents=%d (==3) seminar_theater=%s yuuka_noa_aff=%.1f (>84.0) restored_agents=%d ako_mem_retained=%s" % [
			c13a_count,
			str(c13a_theater_ok),
			c13a_pair_aff,
			c13a_back_count,
			str(c13a_mem_retained),
		])
		if c13a_count != 3:
			push_error("[SMOKE_TEST] [13a] Expected agents.size() == 3 with primary + 2 guests, got %d!" % c13a_count)
			passed = false
		if not c13a_theater_ok:
			push_error("[SMOKE_TEST] [13a] Expected SocialDirector to auto-trigger Seminar micro-theater between Yuuka & Noa!")
			passed = false
		if c13a_pair_aff <= 84.0:
			push_error("[SMOKE_TEST] [13a] Expected Yuuka-Noa affinity > 84.0 after micro-theater, got %.2f!" % c13a_pair_aff)
			passed = false
		if c13a_back_count != 1 or chibi == null or chibi.agent_id != "ako_dress":
			push_error("[SMOKE_TEST] [13a] Expected clean restore to solo primary ako_dress, got count=%d primary=%s!" % [c13a_back_count, chibi.agent_id if chibi != null else "null"])
			passed = false
		if not c13a_mem_retained:
			push_error("[SMOKE_TEST] [13a] Ako long-term memory 'Phase3_Ako_Memory' was lost across roster switch!")
			passed = false

		# 13b: One-click millennium_gamedev theme swap + Arcade_01 play_arcade dispatch & pathing
		if ako_st_13_back != null:
			sim_engine.notify_task_aborted(chibi.agent_id, "")
			ako_st_13_back.idle_decision_timer = 120.0
		chibi.global_position = Vector3(0.05, 0.0, 0.65)
		chibi.set_idle()

		var prev_nav_iter_13b: int = NavigationServer3D.map_get_iteration_id(nav_map)
		_on_theme_preset_requested("millennium_gamedev")
		for _nf13: int in range(12):
			await get_tree().physics_frame
			if _nf13 >= 1 and NavigationServer3D.map_get_iteration_id(nav_map) > prev_nav_iter_13b:
				break

		var arcade_13b: InteractableFurniture = room_builder.get_furniture("Arcade_01")
		var wl_13b: Dictionary = sim_engine.get_space_whitelist("room_ako")
		var c13b_has_arcade_node: bool = arcade_13b != null and is_instance_valid(arcade_13b)
		var c13b_has_arcade_wl: bool = wl_13b.has("Arcade_01")

		if ako_st_13_back != null:
			sim_engine.rel_graph.set_affinity(_RelationsType.PLAYER_ID, chibi.agent_id, 80.0, "smoke_13b", sim_engine.current_day)
			_last_player_affinity_map[chibi.agent_id] = 80.0
			ako_st_13_back.energy = 85.0
			ako_st_13_back.hunger = 80.0
			ako_st_13_back.mood = 80.0
			ako_st_13_back.stress = 15.0
			ako_st_13_back.idle_decision_timer = 120.0

		sim_engine.submit_user_message(chibi.agent_id, "去打会儿街机游戏吧", true, false)
		for _mv13: int in range(4):
			await get_tree().physics_frame

		var active_13b: Dictionary = ako_st_13_back.active_task if ako_st_13_back != null else {}
		var c13b_target: String = String(active_13b.get("target", ""))
		var c13b_action: String = String(active_13b.get("action", ""))
		var c13b_path_pts: int = chibi.get_last_path_points().size() if chibi != null else 0

		print("[SMOKE_TEST] [13b] Theme millennium_gamedev & Arcade_01 E2E: node=%s whitelist=%s task=%s@%s path_pts=%d (>=2)" % [
			str(c13b_has_arcade_node),
			str(c13b_has_arcade_wl),
			c13b_action,
			c13b_target,
			c13b_path_pts,
		])
		if not c13b_has_arcade_node:
			push_error("[SMOKE_TEST] [13b] Expected room_builder.get_furniture('Arcade_01') != null after millennium_gamedev!")
			passed = false
		if not c13b_has_arcade_wl:
			push_error("[SMOKE_TEST] [13b] Expected sim_engine whitelist('room_ako') to contain 'Arcade_01'!")
			passed = false
		if c13b_target != "Arcade_01" or c13b_action != "play_arcade":
			push_error("[SMOKE_TEST] [13b] Expected task play_arcade@Arcade_01, got %s@%s!" % [c13b_action, c13b_target])
			passed = false
		if c13b_path_pts < 2:
			push_error("[SMOKE_TEST] [13b] Expected Arcade_01 nav path >= 2 points, got %d!" % c13b_path_pts)
			passed = false

		# Restore default_schale theme & Ako's clean initial state
		var prev_nav_restore: int = NavigationServer3D.map_get_iteration_id(nav_map)
		_on_theme_preset_requested("default_schale")
		for _nfr: int in range(12):
			await get_tree().physics_frame
			if _nfr >= 1 and NavigationServer3D.map_get_iteration_id(nav_map) > prev_nav_restore:
				break
		if ako_st_13_back != null:
			ako_st_13_back.long_term_memories.erase("Phase3_Ako_Memory")
			var init_aff_13: float = chibi.character_profile.initial_player_affinity if chibi.character_profile != null else 35.0
			sim_engine.rel_graph.set_affinity(_RelationsType.PLAYER_ID, chibi.agent_id, init_aff_13, "", sim_engine.current_day)
			_last_player_affinity_map[chibi.agent_id] = init_aff_13
			ako_st_13_back.energy = 78.0
			ako_st_13_back.hunger = 72.0
			ako_st_13_back.mood = 76.0
			ako_st_13_back.stress = 24.0
			ako_st_13_back.social = 70.0
			ako_st_13_back.idle_decision_timer = 120.0
		chibi.global_position = Vector3(0.05, 0.0, 0.65)
		chibi.set_idle()
		_refresh_hud()

	var world_passed: bool = await _run_world_smoke_checks()
	var phase5_passed: bool = await _run_phase5_smoke_checks()
	var phase6_passed: bool = await _run_phase6_smoke_checks()
	var phase7_passed: bool = await _run_phase7_lobby_smoke_checks()
	passed = passed and world_passed and phase5_passed and phase6_passed and phase7_passed

	print("==========================================")
	if passed:
		print("[SMOKE_TEST] ALL CHECKS PASSED")
	else:
		print("[SMOKE_TEST] FAILED")
	print("==========================================")

	if quit_on_finish:
		get_tree().quit(0 if passed else 1)
	else:
		_sync_world_audio(true)

func _run_world_smoke_checks() -> bool:
	# Keep the clock deterministic while waiting for navigation and queued node cleanup.
	set_process(false)
	enable_big_world_mode(false)
	sim_engine.jump_to_hour(13.0)
	for state: _ResidentStateType in sim_engine.residents.values():
		state.idle_decision_timer = 120.0
		sim_engine.set_resident_paused(state.agent_id, true, "smoke_fixture")

	enter_district_view("district_residential")
	var stats: Dictionary = district_builder.get_performance_stats()
	var backdrop_ok: bool = (
		int(stats["backdrop_light_count"]) == 0 and int(stats["backdrop_script_count"]) == 0
		and int(stats["backdrop_instance_count"]) == 15 and int(stats["backdrop_multimesh_count"]) <= 6
	)
	var a: bool = (
		sim_engine.world_mode_enabled and sim_engine.residents.size() == 16
		and view_mode == ViewMode.VIEW_DISTRICT and camera_rig.is_district_mode()
		and district_builder.visible and not room_builder.visible
		and not room_builder.nav_region.enabled and district_builder.nav_region.enabled
		and district_builder.is_continuous_world and district_builder.hero_buildings.size() == 11
		and hud.world_district_bar.visible and hud._building_pins.size() == 11 and backdrop_ok
	)
	print("[SMOKE_TEST] [14a] District startup: continuous=%s heroes=%d pins=%d residents=%d room_nav=%s district_nav=%s backdrop=%d/%d batches, lights=%d, scripts=%d" % [
		district_builder.is_continuous_world, district_builder.hero_buildings.size(), hud._building_pins.size(),
		sim_engine.residents.size(), room_builder.nav_region.enabled, district_builder.nav_region.enabled,
		stats["backdrop_multimesh_count"], stats["backdrop_instance_count"],
		stats["backdrop_light_count"], stats["backdrop_script_count"],
	])

	var redbrick: Node3D = district_builder.hero_buildings["bldg_apt_redbrick"]
	var district_region: NavigationRegion3D = district_builder.nav_region
	var anchor_x: Array[float] = []
	var same_world: bool = true
	for did: String in ["district_commercial", "district_academy", "district_residential"]:
		enter_district_view(did, true)
		anchor_x.append(camera_rig.get_current_anchor().x)
		same_world = same_world and district_builder.hero_buildings.size() == 11 and district_builder.nav_region == district_region
		same_world = same_world and is_instance_valid(redbrick) and district_builder.hero_buildings["bldg_apt_redbrick"] == redbrick
	_handle_district_building_click("bldg_apt_redbrick", Vector2(640, 400))
	var picker_ok: bool = hud.is_unit_picker_open() or (
		view_mode == ViewMode.VIEW_BUILDING_LOBBY
		and lobby_builder != null
		and lobby_builder.get_current_building_id() == "bldg_apt_redbrick"
	)
	hud.hide_unit_picker()
	if view_mode != ViewMode.VIEW_DISTRICT:
		enter_district_view("district_residential", true)
	var b: bool = same_world and anchor_x == [0.0, 30.0, -30.0] and picker_ok
	print("[SMOKE_TEST] [14b] District switching: anchors=%s same_world=%s redbrick_picker=%s" % [
		anchor_x, same_world, picker_ok,
	])

	enter_interior_space("apt_red_201")
	var apartment_theme: String = room_builder.get_active_interior_theme()
	var apartment_ok: bool = (
		apartment_theme == "residential_crisp" and _find_agent_by_id("yuuka_pajama") != null
		and sim_engine.active_view_space_id == "apt_red_201" and hud.back_to_district_btn.visible
	)
	enter_interior_space("club_gamedev")
	var club_theme: String = room_builder.get_active_interior_theme()
	var club_whitelist: Dictionary = sim_engine.get_space_whitelist("club_gamedev")
	var club_ok: bool = (
		club_theme == "academy_clubroom" and room_builder.get_furniture("Arcade_01") != null
		and room_builder.get_furniture("Bed_01") == null and club_whitelist.has("Arcade_01")
	)
	enter_interior_space("shop_cafe")
	var cafe_theme: String = room_builder.get_active_interior_theme()
	var cafe_ok: bool = (
		cafe_theme == "commercial_cafe" and room_builder.get_furniture("TeaSet_01") != null
		and room_builder.get_furniture("Bed_01") == null and room_builder.get_furniture("Desk_01") == null
		and agents.is_empty() and hud.focus_agent_label.text == "当前无人" and hud.send_btn.disabled
	)
	var c: bool = apartment_ok and club_ok and cafe_ok
	print("[SMOKE_TEST] [14c] Interior profiles: apartment=%s (%s) club=%s (%s) cafe=%s (%s)" % [
		apartment_theme, apartment_ok, club_theme, club_ok, cafe_theme, cafe_ok,
	])

	enter_interior_space("apt_red_201")
	_on_zone_furniture_selected("feature", "ba_arcade")
	var apartment_feature: String = str(sim_engine.get_space_layout("apt_red_201").get("feature", ""))
	var ako_feature: String = str(sim_engine.get_space_layout("room_ako").get("feature", ""))
	var apartment_layout_ok: bool = room_builder.get_furniture("Arcade_01") != null
	var noa_state: _ResidentStateType = sim_engine.get_resident("noa_pajama")
	var noa_origin: String = noa_state.current_space_id
	var invitation: Dictionary = sim_engine.invite_resident_to_space("noa_pajama", "shop_cafe", false)
	_enable_street_arrival_hold = true
	enter_district_view("district_residential", true)
	for frame: int in range(60):
		await get_tree().physics_frame
		if _is_view_navigation_ready():
			break
	_sync_district_view()
	var walker: ChibiAgent = _street_walkers.get("noa_pajama")
	var normal_speed: bool = is_instance_valid(walker) and is_equal_approx(walker.time_scale, time_scale)
	var street_map: RID = get_world_3d().navigation_map
	var from: Vector3 = district_builder.get_door_world_pos("bldg_apt_redbrick")
	var to: Vector3 = district_builder.get_door_world_pos("bldg_shop_cafe")
	var walk_path_points: int = walker.get_last_path_points().size() if is_instance_valid(walker) else 0
	var corridor: PackedVector3Array = NavigationServer3D.map_get_path(street_map, from, to, false)
	var time_to_arrive: float = noa_state.commute_remaining_min / _LifeSimEngineType.GAME_MINUTES_PER_SCALED_SEC
	sim_engine.step(time_to_arrive + 0.01, 0.0, {}, true)
	var held_on_street: bool = noa_state.is_commuting and is_zero_approx(noa_state.commute_remaining_min) and _street_walkers.get("noa_pajama") == walker
	var completed: bool = sim_engine.complete_held_commute("noa_pajama")
	var walker_removed: bool = not _street_walkers.has("noa_pajama")
	var d: bool = (
		apartment_feature == "ba_arcade" and ako_feature == "none" and apartment_layout_ok
		and noa_origin == "apt_red_202" and bool(invitation.get("commute_started", false))
		and normal_speed and walk_path_points >= 4 and corridor.size() >= 4
		and held_on_street and completed and noa_state.current_space_id == "shop_cafe" and walker_removed
	)
	print("[SMOKE_TEST] [14d] Layout and commute: apartment=%s Ako=%s %s -> %s speed_match=%s path_points=%d corridor_points=%d held_at_zero=%s completed=%s walker_removed=%s" % [
		apartment_feature, ako_feature, noa_origin, noa_state.current_space_id, normal_speed, walk_path_points,
		corridor.size(), held_on_street, completed, walker_removed,
	])

	var pan_districts: Array[String] = []
	for x: float in [28.0, -28.0]:
		camera_rig._pan_district(Vector3(x - camera_rig.get_current_anchor().x, 0.0, 0.0))
		camera_rig._process(0.1)
		_sync_district_camera_location()
		pan_districts.append(active_district_id)
	var pan_ok: bool = pan_districts == ["district_academy", "district_residential"] and hud._active_district_button_id == "district_residential"
	hud.set_transition_veil_alpha(0.65, "🏠 正在进入")
	var veil_on: bool = hud.is_transition_veil_active() and hud.transition_veil.mouse_filter == Control.MOUSE_FILTER_STOP
	hud.set_transition_veil_alpha(0.0)
	var veil_off: bool = not hud.is_transition_veil_active() and hud.transition_veil.mouse_filter == Control.MOUSE_FILTER_IGNORE
	transition_to_interior_space("apt_red_201")
	var yuuka: ChibiAgent = _find_agent_by_id("yuuka_pajama")
	var leaving_started: bool = sim_engine.start_resident_commute("yuuka_pajama", "shop_cafe", "smoke door walk")
	var leaving_visible: bool = (
		leaving_started and is_instance_valid(yuuka) and _find_agent_by_id("yuuka_pajama") == yuuka
		and _leaving_interior_agents.has("yuuka_pajama") and yuuka._raw_target_pos == INTERIOR_DOOR_WAIT_POS
	)
	var e: bool = pan_ok and veil_on and veil_off and leaving_visible and not _is_view_transitioning
	print("[SMOKE_TEST] [14e] Roaming and door: districts=%s veil_on=%s veil_off=%s Yuuka_retained_with_door_route=%s" % [
		pan_districts, veil_on, veil_off, leaving_visible,
	])

	transition_to_district_view()
	var held_on_return: bool = _street_arrival_holds.has("yuuka_pajama")
	var yuuka_state: _ResidentStateType = sim_engine.get_resident("yuuka_pajama")
	var yuuka_seconds: float = yuuka_state.commute_remaining_min / _LifeSimEngineType.GAME_MINUTES_PER_SCALED_SEC
	sim_engine.step(yuuka_seconds + 0.01, 0.0, {}, true)
	enter_interior_space("room_ako")
	var release_arrived: bool = not yuuka_state.is_commuting and yuuka_state.current_space_id == "shop_cafe"
	_enable_street_arrival_hold = false
	enter_district_view("district_residential", true)
	await get_tree().process_frame
	await get_tree().physics_frame
	var active_residents: int = 0
	for state: _ResidentStateType in sim_engine.residents.values():
		active_residents += int(state.in_room)
		if state.pause_reason == "smoke_fixture":
			sim_engine.set_resident_paused(state.agent_id, false)
	var interior_visuals: int = agents.size()
	var world_visuals: int = get_tree().get_nodes_in_group("chibi_agents").size()
	var f: bool = (
		active_residents == 16 and interior_visuals == 0 and world_visuals == 0 and _street_walkers.is_empty()
		and chibi == null and _hud_focus_agent == null and camera_rig.get_focused_agent() == null
		and _targeted_furniture_by_agent.is_empty() and not hud.is_unit_picker_open()
		and _street_arrival_holds.is_empty() and _leaving_interior_agents.is_empty() and _entering_interior_agents.is_empty()
		and _pending_interior_arrivals.is_empty()
		and held_on_return and release_arrived
	)
	print("[SMOKE_TEST] [14f] Cleanup: active_residents=%d interior_agents=%d chibi_nodes=%d walkers=%d hold_released=%s passed=%s" % [
		active_residents, interior_visuals, world_visuals, _street_walkers.size(), release_arrived, f,
	])
	set_process(true)
	for check: Array in [["14a", a], ["14b", b], ["14c", c], ["14d", d], ["14e", e], ["14f", f]]:
		if not bool(check[1]):
			push_error("[SMOKE_TEST] [%s] World integration check failed" % check[0])
	return a and b and c and d and e and f


func _run_phase5_smoke_checks() -> bool:
	set_process(false)
	enter_district_view("district_commercial", true)
	for frame: int in range(60):
		if _is_view_navigation_ready():
			break
		await get_tree().physics_frame
	sim_engine.set_weather("sunny", "smoke_15a")
	hud.weather_btn.pressed.emit()
	var cycle_ok: bool = sim_engine.get_weather_id() == "cloudy"
	sim_engine.set_weather("rainy", "smoke_15a")
	var rainy_badge: String = hud.weather_btn.text
	var rain_synced: bool = (sim_engine.get_weather_id() == "rainy" and district_builder.get_weather() == "rainy"
		and room_builder.get_weather() == "rainy" and rainy_badge.contains("细雨"))
	var noa: _ResidentStateType = sim_engine.get_resident("noa_pajama")
	sim_engine.start_resident_commute(noa.agent_id, noa.home_space_id, "smoke_15a setup", true)
	var commute_started: bool = sim_engine.start_resident_commute(noa.agent_id, "shop_cafe", "smoke_15a")
	_sync_district_view()
	var rainy_walker: ChibiAgent = _street_walkers.get(noa.agent_id)
	var umbrella_open: bool = is_instance_valid(rainy_walker) and rainy_walker.is_umbrella_active()
	sim_engine.set_weather("sakura", "smoke_15a")
	var umbrella_closed: bool = is_instance_valid(rainy_walker) and not rainy_walker.is_umbrella_active()
	var sakura_synced: bool = district_builder.get_weather() == "sakura" and room_builder.get_weather() == "sakura"
	var a: bool = cycle_ok and rain_synced and commute_started and umbrella_open and umbrella_closed and sakura_synced
	print("[SMOKE_TEST] [15a] Weather: cycle=%s rain_synced=%s badge=%s commute=%s umbrella_open=%s sakura=%s umbrella_closed=%s" % [
		cycle_ok, rain_synced, rainy_badge, commute_started, umbrella_open, sakura_synced, umbrella_closed,
	])
	if commute_started:
		sim_engine.set_commute_arrival_hold(noa.agent_id, true)
		sim_engine.complete_held_commute(noa.agent_id)

	var park_started: bool = sim_engine.trigger_town_event_now("park_sakura_picnic")
	hud.event_banner_btn.pressed.emit()
	var park_focused: bool = park_started and view_mode == ViewMode.VIEW_DISTRICT and camera_rig.get_current_anchor().is_equal_approx(Vector3(6.5, 0.45, -1.0))
	sim_engine.set_weather("rainy", "smoke_15b")
	var park_closed: bool = not hud.is_event_banner_visible() and district_builder.get_event_highlighted_building_id().is_empty()
	var event_started: bool = sim_engine.trigger_town_event_now("cafe_dessert_fair")
	_sync_district_view()
	var banner_visible: bool = hud.is_event_banner_visible() and is_equal_approx(hud.event_banner_btn.offset_top, 60.0)
	var highlighted_id: String = district_builder.get_event_highlighted_building_id()
	var pin: Button = hud._building_pins.get("bldg_shop_cafe")
	var pin_item: Dictionary = pin.get_meta("pin_item", {}) if pin != null else {}
	var roof_badge: bool = pin_item.get("event_icon") == "🍰" and pin_item.get("event_title") == "限定草莓松饼特卖"
	hud.event_banner_btn.pressed.emit()
	var entered_cafe: bool = view_mode == ViewMode.VIEW_INTERIOR and active_space_id == "shop_cafe"
	var interior_banner: bool = hud.is_event_banner_visible() and is_equal_approx(hud.event_banner_btn.offset_top, 14.0)
	var indoor_umbrellas_closed: bool = not agents.is_empty()
	for agent: ChibiAgent in agents:
		indoor_umbrellas_closed = indoor_umbrellas_closed and not agent.is_umbrella_active()
	var b: bool = (park_focused and park_closed and event_started and banner_visible and highlighted_id == "bldg_shop_cafe"
		and roof_badge and entered_cafe and interior_banner and indoor_umbrellas_closed)
	print("[SMOKE_TEST] [15b] Event: park_focus=%s rain_ends_park=%s district_banner=%s highlight=%s roof_badge=%s cafe_entry=%s interior_banner=%s indoor_umbrellas_closed=%s" % [
		park_focused, park_closed, banner_visible, highlighted_id, roof_badge, entered_cafe, interior_banner, indoor_umbrellas_closed,
	])

	var buddy_lines: PackedStringArray = social_director.pick_buddy_walk_dialogue("yuuka_pajama", "noa_pajama", "街角甜品咖啡馆", "rainy", "限定草莓松饼特卖")
	var greetings: PackedStringArray = social_director.pick_street_passing_greeting("ako_dress", "hina_dress", "sakura")
	enter_district_view("district_commercial", true)
	for frame: int in range(60):
		if _is_view_navigation_ready():
			break
		await get_tree().physics_frame
	_clear_world_view_visuals()
	sim_engine.set_weather("sakura", "smoke_15c")
	var first: ChibiAgent = _spawn_street_walker("ako_dress", Vector3(-1.0, 0.0, -1.45))
	var second: ChibiAgent = _spawn_street_walker("hina_dress", Vector3(0.0, 0.0, -1.45))
	first.move_to(Vector3(4.0, 0.0, -1.45), Vector3(5.0, 0.0, -1.45), "smoke_15c", "wander")
	second.move_to(Vector3(-4.0, 0.0, -1.45), Vector3(-5.0, 0.0, -1.45), "smoke_15c", "wander")
	var rel_before: Dictionary = sim_engine.rel_graph.to_dict()
	var aff_before: float = sim_engine.rel_graph.get_affinity(first.agent_id, second.agent_id)
	_step_street_social(0.1)
	var aff_after: float = sim_engine.rel_graph.get_affinity(first.agent_id, second.agent_id)
	var lead_bubble: bool = (not first.get_bubble_text().is_empty() and hud._bubble_pool.has(first.agent_id)
		and second.get_bubble_text().is_empty())
	_step_street_social(1.3)
	var reply_bubble: bool = not second.get_bubble_text().is_empty() and hud._bubble_pool.has(second.agent_id)
	var kept_walking: bool = first._is_moving and second._is_moving
	_step_street_social(4.3)
	var bubbles_expired: bool = _street_bubble_timers.is_empty() and not hud._bubble_pool.has(first.agent_id) and not hud._bubble_pool.has(second.agent_id)
	var cooldown_held: bool = is_equal_approx(sim_engine.rel_graph.get_affinity(first.agent_id, second.agent_id), aff_after)
	sim_engine.rel_graph.from_dict(rel_before)
	sim_engine.set_weather("sunny", "smoke_cleanup")
	sim_engine._end_town_event(true)
	_sync_district_view()
	_clear_world_view_visuals()
	hud.hide_town_toast()
	_street_encounter_cooldowns.clear()
	_street_encounter_clock = 0.0
	await get_tree().process_frame
	var cleaned: bool = (sim_engine.get_weather_id() == "sunny" and district_builder.get_weather() == "sunny"
		and room_builder.get_weather() == "sunny" and not hud.is_event_banner_visible() and not hud.town_toast_card.visible
		and district_builder.get_event_highlighted_building_id().is_empty() and _street_walkers.is_empty()
		and _street_pending_replies.is_empty() and get_tree().get_nodes_in_group("chibi_agents").is_empty())
	var c: bool = (buddy_lines.size() == 2 and greetings.size() == 2 and lead_bubble and reply_bubble
		and aff_after > aff_before and kept_walking and bubbles_expired and cooldown_held and cleaned)
	print("[SMOKE_TEST] [15c] Street social: buddy_lines=%d greeting_lines=%d lead=%s reply=%s affinity=%.2f→%.2f walking=%s expiry=%s cooldown=%s cleanup=%s" % [
		buddy_lines.size(), greetings.size(), lead_bubble, reply_bubble, aff_before, aff_after, kept_walking, bubbles_expired, cooldown_held, cleaned,
	])
	set_process(true)
	for check: Array in [["15a", a], ["15b", b], ["15c", c]]:
		if not bool(check[1]):
			push_error("[SMOKE_TEST] [%s] Phase 5 integration check failed" % check[0])
	return a and b and c


func _run_phase6_smoke_checks() -> bool:
	set_process(false)
	var audio_ok: bool = _check_phase6_audio()
	var spaces_ok: bool = await _check_phase6_spaces()
	var music_ok: bool = _check_phase6_music_listen()

	enter_district_view(_WorldCatalogType.RESIDENTIAL)
	sim_engine.set_weather("sunny", "smoke_16c cleanup")
	sim_engine._end_town_event(true)
	_clear_world_view_visuals()
	hud.hide_town_toast()
	audio_manager.stop_all_and_release()
	# Let the AudioServer mixer reap the stopped WAV playbacks before quitting.
	await get_tree().process_frame
	var audio_drain_until: int = Time.get_ticks_msec() + 200
	while Time.get_ticks_msec() < audio_drain_until:
		await get_tree().process_frame
	var audio_released: bool = (audio_manager.get_active_bgm_player().stream == null
		and audio_manager.get_inactive_bgm_player().stream == null
		and audio_manager.get_ambient_player("rain").stream == null
		and audio_manager.get_ambient_player("breeze").stream == null)
	var clean: bool = (audio_released and sim_engine.get_weather_id() == "sunny"
		and _street_walkers.is_empty() and get_tree().get_nodes_in_group("chibi_agents").is_empty())
	print("[SMOKE_TEST] [16c] Cleanup: sunny=%s audio_released=%s passed=%s" % [
		sim_engine.get_weather_id() == "sunny", audio_released, clean,
	])
	for check: Array in [["16a", audio_ok], ["16b", spaces_ok], ["16c", music_ok and clean]]:
		if not bool(check[1]):
			push_error("[SMOKE_TEST] [%s] Phase 6 integration check failed" % check[0])
	set_process(true)
	return audio_ok and spaces_ok and music_ok and clean


func _check_phase6_audio() -> bool:
	var tracks: Array[String] = []
	var ambient: Array[String] = []
	sim_engine.jump_to_hour(12.0)
	sim_engine.set_weather("sunny", "smoke_16a")
	enter_district_view(_WorldCatalogType.RESIDENTIAL)
	tracks.append(audio_manager.get_current_track_id())
	ambient.append(audio_manager.get_active_ambient_id())
	enter_interior_space("room_ako")
	tracks.append(audio_manager.get_current_track_id())
	ambient.append(audio_manager.get_active_ambient_id())
	sim_engine.set_weather("rainy", "smoke_16a")
	tracks.append(audio_manager.get_current_track_id())
	ambient.append(audio_manager.get_active_ambient_id())
	sim_engine.set_weather("sunny", "smoke_16a")
	sim_engine.jump_to_hour(22.5)
	_process(0.0)
	tracks.append(audio_manager.get_current_track_id())
	ambient.append(audio_manager.get_active_ambient_id())

	var settings_isolated: bool = not _is_test_or_headless_mode or not audio_manager.auto_load_settings
	var initial_status: String = hud.music_btn.text
	hud.music_toggle_requested.emit()
	var muted_status: String = hud.music_btn.text
	var muted: bool = audio_manager.is_muted() and muted_status == "🔇"
	hud.music_btn.pressed.emit()
	var final_status: String = hud.music_btn.text
	var restored: bool = (not audio_manager.is_muted() and final_status == "🎵"
		and hud.music_btn.tooltip_text.contains("星月深夜"))
	print("[SMOKE_TEST] [16a] Audio: tracks=%s ambient=%s music_badge=%s → %s → %s muted=%s restored=%s settings_isolated=%s" % [
		tracks, ambient, initial_status, muted_status, final_status, muted, restored, settings_isolated,
	])
	return (tracks == ["town_day", "room_cozy", "rainy_cafe", "night_starry"]
		and ambient == ["breeze", "", "rain", ""] and initial_status == "🎵" and muted and restored and settings_isolated)


func _check_phase6_spaces() -> bool:
	enter_interior_space("shop_angel24")
	var checkout: bool = room_builder.get_furniture("Checkout_01") != null
	var shelf: bool = room_builder.get_furniture("Shelf_01") != null
	var hud_names: bool = (HUD.action_to_cn("browse_shelf") == "逛架挑选"
		and HUD.target_to_cn("Checkout_01") == "便利店收银台")

	_move_phase6_smoke_resident("ako_dress", "shop_cafe")
	enter_interior_space("shop_cafe")
	sim_engine.trigger_town_event_now("cafe_dessert_fair")
	var cafe_tea: bool = await _check_phase6_tea_seat("ako_dress", "ba_cafe_bistro_booth", true)
	await get_tree().process_frame
	var button_size: Vector2 = hud.music_btn.size
	var layout_ok: bool = (button_size.is_equal_approx(Vector2(34, 26)) and hud.is_event_banner_visible()
		and not hud.room_name_label.get_global_rect().intersects(hud.event_banner_btn.get_global_rect()))

	_move_phase6_smoke_resident("kisaki", "apt_green_302")
	enter_interior_space("apt_green_302")
	var apartment: bool = (room_builder.get_furniture("Bed_01") != null and room_builder.get_furniture("Bookcase_01") != null
		and room_builder.get_furniture("TeaSet_01") != null and room_builder.get_furniture("Desk_01") == null
		and room_builder.get_furniture("Fridge_01") == null and room_builder.get_furniture("Sofa_01") == null)
	var cushion_tea: bool = await _check_phase6_tea_seat("kisaki", "ba_kisaki_oriental_tea_pavilion", false)

	_move_phase6_smoke_resident("ako_dress", "room_hina")
	_move_phase6_smoke_resident("hina_dress", "room_hina")
	enter_interior_space("room_hina")
	var hina: ChibiAgent = _find_agent_by_id("hina_dress")
	var piano: InteractableFurniture = room_builder.get_furniture("Piano_01")
	var playing: bool = await _enter_phase6_smoke_pose(hina, piano, "play_piano")
	print("[SMOKE_TEST] [16b] Spaces: piano=%s playing=%s checkout=%s shelf=%s HUD_names=%s music_button=%s HUD_layout=%s Kisaki_apartment=%s" % [
		piano != null, playing, checkout, shelf, hud_names, button_size, layout_ok, apartment,
	])
	return playing and checkout and shelf and hud_names and cafe_tea and cushion_tea and layout_ok and apartment


func _move_phase6_smoke_resident(agent_id: String, space_id: String) -> void:
	var state: _ResidentStateType = sim_engine.get_resident(agent_id)
	if state != null and state.is_commuting:
		sim_engine.set_commute_arrival_hold(agent_id, true)
		sim_engine.complete_held_commute(agent_id)
	sim_engine.start_resident_commute(agent_id, space_id, "smoke_16 fixture", true)


func _enter_phase6_smoke_pose(agent: ChibiAgent, furniture: InteractableFurniture, action: String) -> bool:
	if agent == null or furniture == null:
		return false
	agent.global_position = furniture.get_interact_global_position_for_slot(0)
	if not agent.enter_furniture_interaction(furniture, action):
		return false
	for frame: int in range(90):
		await get_tree().physics_frame
		if not agent.is_transitioning() and agent._interaction_pose_mode == action:
			return true
	return false


func _check_phase6_tea_seat(agent_id: String, model_id: String, high_seat: bool) -> bool:
	var tea_set: InteractableFurniture = room_builder.get_furniture("TeaSet_01")
	if tea_set == null or tea_set.glb_path.get_file().get_basename() != model_id:
		return false
	var guest: ChibiAgent = _find_agent_by_id(agent_id)
	if not await _enter_phase6_smoke_pose(guest, tea_set, "tea_party"):
		return false
	var height: float = guest.global_position.y
	var rig_pose: String = guest.motion_rig.pose_mode
	var shadow_visible: bool = guest.foot_contact_shadow.visible
	guest.exit_furniture_interaction()
	for frame: int in range(90):
		await get_tree().physics_frame
		if not guest.is_transitioning():
			break
	var dismounted: bool = (not guest.is_engaged_on_furniture() and is_zero_approx(guest.global_position.y)
		and guest.foot_contact_shadow.visible)
	print("[SMOKE_TEST] [16b] Tea seat: model=%s y=%.4f m rig=%s shadow=%s dismounted=%s" % [
		model_id, height, rig_pose, shadow_visible, dismounted,
	])
	return height > 0.15 and rig_pose == "sofa_drink_tea" and shadow_visible != high_seat and dismounted


func _check_phase6_music_listen() -> bool:
	var listener: ChibiAgent = _find_agent_by_id("ako_dress")
	var musician: ChibiAgent = _find_agent_by_id("hina_dress")
	if listener == null or musician == null or musician._interaction_pose_mode != "play_piano":
		return false
	var piano: InteractableFurniture = musician.get_engaged_furniture()
	var near_piano: Vector3 = piano.get_interact_global_position_for_slot(0) + Vector3(-0.75, 0.0, 0.65)
	var clear_floor: Vector3 = listener.find_clear_floor_position(near_piano)
	if not clear_floor.is_finite():
		return false
	listener.global_position = clear_floor
	var listener_state: _ResidentStateType = sim_engine.get_resident(listener.agent_id)
	var musician_state: _ResidentStateType = sim_engine.get_resident(musician.agent_id)
	var affinity_before: float = sim_engine.rel_graph.get_affinity(listener.agent_id, musician.agent_id)
	var beats: Array[Array] = []
	var capture: Callable = func(id_a: String, id_b: String, kind: String) -> void:
		beats.append([id_a, id_b, kind])
	var pair: Array[ChibiAgent] = [musician, listener]
	social_director.setup(sim_engine, room_builder)
	social_director.social_beat_triggered.connect(capture)
	social_director.step(_SocialDirectorType.BEAT_COOLDOWN_SEC - 0.1, pair)
	var cooldown_held: bool = beats.is_empty()
	social_director.step(0.1, pair)
	var triggered: bool = beats == [[listener.agent_id, musician.agent_id, "music_listen"]]
	var listening: bool = listener_state.is_paused and listener_state.pause_reason == "social"
	var affinity_after: float = sim_engine.rel_graph.get_affinity(musician.agent_id, listener.agent_id)
	social_director.step(_SocialDirectorType.REPLY_DELAY_SEC, pair)
	var replied: bool = not musician.get_bubble_text().is_empty()
	var playing: bool = not musician_state.is_paused and musician._interaction_pose_mode == "play_piano"
	social_director.step(_SocialDirectorType.BEAT_DURATION_SEC - _SocialDirectorType.REPLY_DELAY_SEC, pair)
	var released: bool = not listener_state.is_paused and not social_director.is_in_social_theater(listener.agent_id)
	social_director.social_beat_triggered.disconnect(capture)
	print("[SMOKE_TEST] [16c] Music listen: cooldown=%s triggered=%s listener_paused=%s replied=%s kept_playing=%s affinity=%.2f→%.2f released=%s" % [
		cooldown_held, triggered, listening, replied, playing, affinity_before, affinity_after, released,
	])
	return cooldown_held and triggered and listening and replied and playing and affinity_after > affinity_before and released


func _run_phase7_lobby_smoke_checks() -> bool:
	set_process(false)
	sim_engine.jump_to_hour(13.0)
	sim_engine.set_weather("sunny", "smoke_17a")
	_move_phase6_smoke_resident("yuuka_pajama", "apt_red_201")
	enter_district_view(_WorldCatalogType.RESIDENTIAL, true)
	_handle_district_building_click("bldg_apt_redbrick", Vector2(640, 400))
	await get_tree().physics_frame
	await get_tree().process_frame

	var in_lobby: bool = (
		view_mode == ViewMode.VIEW_BUILDING_LOBBY
		and active_lobby_building_id == "bldg_apt_redbrick"
		and lobby_builder != null and lobby_builder.is_lobby_active()
		and camera_rig.is_lobby_mode() and not camera_rig.is_district_mode()
		and not district_builder.visible and not room_builder.visible
	)
	var anchor_201: Vector3 = lobby_builder.get_door_focus_anchor("apt_red_201")
	var picked_201: String = lobby_builder.pick_door_from_ray(anchor_201 + Vector3(0.0, 0.0, 6.0), Vector3(0.0, 0.0, -1.0))
	_set_lobby_hover("apt_red_201")
	for _hi: int in range(45):
		lobby_builder.step_animations(0.05)
	var hover_deg: float = lobby_builder.get_door_open_angle_deg("apt_red_201")
	lobby_builder.play_door_open_anim("apt_red_201")
	for _oi: int in range(55):
		lobby_builder.step_animations(0.05)
	var open_deg: float = lobby_builder.get_door_open_angle_deg("apt_red_201")
	var transom_energy: float = lobby_builder.get_door_transom_energy("apt_red_201")
	var pins_ok: bool = (
		hud._lobby_door_pins.has("apt_red_201")
		and hud._lobby_door_pins.has(_BuildingLobbyBuilderType.EXIT_DOOR_ID)
	)
	var a: bool = (
		in_lobby and picked_201 == "apt_red_201"
		and absf(hover_deg - _BuildingLobbyBuilderType.DOOR_HOVER_ANGLE_DEG) < 1.0
		and absf(open_deg - _BuildingLobbyBuilderType.DOOR_OPEN_ANGLE_DEG) < 1.0
		and transom_energy > 1.0 and pins_ok
	)
	print("[SMOKE_TEST] [17a] Lobby entry: in_lobby=%s picked=%s hover=%.1f open=%.1f transom=%.2f pins=%s" % [
		in_lobby, picked_201, hover_deg, open_deg, transom_energy, pins_ok,
	])

	# [17b]: Door click -> Interior room (direct_to_street_btn visible) -> Back -> Lobby -> Exit Door -> District -> Direct shortcut
	_handle_lobby_door_click("apt_red_201")
	var entered_room: bool = (
		view_mode == ViewMode.VIEW_INTERIOR and active_space_id == "apt_red_201"
		and hud.direct_to_street_btn.visible and hud.back_to_district_btn.text == "← 返回走廊"
		and not lobby_builder.is_lobby_active()
	)
	hud.back_to_district_btn.pressed.emit()
	var back_to_lobby: bool = (
		view_mode == ViewMode.VIEW_BUILDING_LOBBY and active_lobby_building_id == "bldg_apt_redbrick"
		and not hud.direct_to_street_btn.visible and hud.back_to_district_btn.text == "← 返回大街"
	)
	_handle_lobby_door_click(_BuildingLobbyBuilderType.EXIT_DOOR_ID)
	var exited_to_street: bool = (
		view_mode == ViewMode.VIEW_DISTRICT and active_district_id == _WorldCatalogType.RESIDENTIAL
		and not lobby_builder.is_lobby_active()
	)
	enter_building_lobby("bldg_apt_redbrick")
	_handle_lobby_door_click("apt_red_201")
	hud.direct_to_street_btn.pressed.emit()
	var direct_street_ok: bool = (
		view_mode == ViewMode.VIEW_DISTRICT and active_district_id == _WorldCatalogType.RESIDENTIAL
		and not hud.direct_to_street_btn.visible
	)
	var b: bool = entered_room and back_to_lobby and exited_to_street and direct_street_ok
	print("[SMOKE_TEST] [17b] Lobby flow: room=%s back_lobby=%s exit_door=%s direct_street=%s" % [
		entered_room, back_to_lobby, exited_to_street, direct_street_ok,
	])

	# [17c]: Radial iris shader + projected center UV + CameraRig FOV & lobby framing + full zero-leak cleanup
	var has_shader: bool = hud.has_radial_transition_shader()
	var proj_uv: Vector2 = _project_world_to_uv(district_builder.get_building_focus_anchor("bldg_apt_redbrick"))
	hud.set_transition_center_uv(proj_uv)
	var uv_matches: bool = hud.get_transition_center_uv().is_equal_approx(proj_uv)
	hud.set_transition_center_uv(Vector2(-1.0, 2.0))
	var uv_clamped: bool = hud.get_transition_center_uv().is_equal_approx(Vector2(0.06, 0.94))
	hud.set_transition_center_uv(Vector2(0.5, 0.5))
	hud.set_transition_veil_alpha(0.55, "建筑过渡测试")
	var progress_on: bool = hud.is_transition_veil_active() and is_equal_approx(hud.get_transition_progress(), 0.55)
	hud.set_transition_veil_alpha(0.0)
	var progress_off: bool = not hud.is_transition_veil_active() and is_zero_approx(hud.get_transition_progress())

	var fov_before: float = camera_rig.get_fov()
	camera_rig.set_fov(28.5)
	var fov_ok: bool = is_equal_approx(camera_rig.get_fov(), 28.5)
	camera_rig.set_fov(fov_before)

	enter_district_view(_WorldCatalogType.RESIDENTIAL, true)
	sim_engine.set_weather("sunny", "smoke_17c cleanup")
	sim_engine._end_town_event(true)
	_clear_world_view_visuals()
	hud.hide_town_toast()
	audio_manager.stop_all_and_release()
	await get_tree().process_frame
	var audio_drain_until: int = Time.get_ticks_msec() + 200
	while Time.get_ticks_msec() < audio_drain_until:
		await get_tree().process_frame
	var audio_released: bool = (
		audio_manager.get_active_bgm_player().stream == null
		and audio_manager.get_inactive_bgm_player().stream == null
		and audio_manager.get_ambient_player("rain").stream == null
		and audio_manager.get_ambient_player("breeze").stream == null
	)
	var zero_visuals: bool = (
		agents.is_empty() and _lobby_agents.is_empty() and _street_walkers.is_empty()
		and hud._lobby_door_pins.is_empty()
		and get_tree().get_nodes_in_group("chibi_agents").is_empty()
	)
	var c: bool = (
		has_shader and uv_matches and uv_clamped and progress_on and progress_off
		and fov_ok and audio_released and zero_visuals
	)
	print("[SMOKE_TEST] [17c] Shader & cleanup: shader=%s uv=%s/%s prog=%s/%s fov=%s audio_released=%s zero_visuals=%s" % [
		has_shader, uv_matches, uv_clamped, progress_on, progress_off, fov_ok, audio_released, zero_visuals,
	])
	for check: Array in [["17a", a], ["17b", b], ["17c", c]]:
		if not bool(check[1]):
			push_error("[SMOKE_TEST] [%s] Phase 7 lobby integration check failed" % check[0])
	set_process(true)
	return a and b and c
