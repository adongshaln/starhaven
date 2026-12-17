extends SceneTree

const AudioMgr = preload("res://scripts/AudioManager.gd")

var _managers: Array[AudioMgr] = []
var _temp_cfg_paths: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var cases: Array[Callable] = [
		_test_wav_assets_loaded_without_import,
		_test_scene_track_resolution,
		_test_crossfade_and_ambient_attenuation,
		_test_mute_and_volume_control,
		_test_settings_save_and_load_roundtrip,
		_test_ui_chimes_and_clean_exit,
	]
	var passed: int = 0
	for test_case: Callable in cases:
		var success: bool = bool(test_case.call())
		_cleanup_managers()
		passed += int(success)
		print("[PHASE55_AUDIO] %s %s" % ["PASS" if success else "FAIL", test_case.get_method()])
	_cleanup_temp_files()
	# Consume the initial frame delta first, then wait briefly so AudioServer's
	# mixer thread + main-thread update() cleanly reap all stopped playbacks.
	await process_frame
	var t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 200:
		await process_frame
	print("[PHASE55_AUDIO] %d/%d PASS" % [passed, cases.size()])
	quit(0 if passed == cases.size() else 1)


func _expect(condition: bool, detail: String) -> bool:
	if not condition:
		printerr("[PHASE55_AUDIO] FAIL: " + detail)
	return condition


func _make_temp_cfg_path(tag: String) -> String:
	var path: String = "user://test_audio_cfg_%s_%d_%d.cfg" % [tag, OS.get_process_id(), Time.get_ticks_usec()]
	_temp_cfg_paths.append(path)
	return path


func _new_manager(tag: String = "case") -> AudioMgr:
	var mgr: AudioMgr = AudioMgr.new()
	mgr.auto_load_settings = false
	mgr.set_config_path(_make_temp_cfg_path(tag))
	root.add_child(mgr)
	_managers.append(mgr)
	return mgr


func _cleanup_managers() -> void:
	for mgr: AudioMgr in _managers:
		if is_instance_valid(mgr):
			mgr.stop_all_and_release()
			if mgr.get_parent() != null:
				mgr.get_parent().remove_child(mgr)
			mgr.free()
	_managers.clear()


func _cleanup_temp_files() -> void:
	for path: String in _temp_cfg_paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_temp_cfg_paths.clear()


func _test_wav_assets_loaded_without_import() -> bool:
	var mgr: AudioMgr = _new_manager("wav_load")

	var expected_tracks: PackedStringArray = PackedStringArray([
		"town_day",
		"room_cozy",
		"night_starry",
		"rainy_cafe",
	])
	for track_id: String in expected_tracks:
		var filename: String = str(AudioMgr.TRACK_FILES.get(track_id, ""))
		var abs_path: String = ProjectSettings.globalize_path(AudioMgr.AUDIO_DIR + filename)
		if not _expect(FileAccess.file_exists(abs_path), "Missing BGM WAV file: " + abs_path):
			return false
		var stream: AudioStreamWAV = mgr.preload_track_stream(track_id)
		if not _expect(stream != null, "Failed to load BGM stream: " + track_id):
			return false
		var expected_frames: int = int(stream.data.size() / 4)
		if not _expect(
			stream.stereo
			and stream.format == AudioStreamWAV.FORMAT_16_BITS
			and stream.mix_rate >= 24000
			and stream.data.size() > 0
			and stream.loop_mode == AudioStreamWAV.LOOP_FORWARD
			and stream.loop_begin == 0
			and stream.loop_end == expected_frames
			and stream.loop_end > 0
			and stream.get_length() >= 18.0,
			"Invalid BGM WAV properties for %s (stereo=%s, rate=%d, loop_mode=%d, loop_end=%d, len=%.2f)" % [
				track_id, str(stream.stereo), stream.mix_rate, stream.loop_mode, stream.loop_end, stream.get_length()
			]
		):
			return false

	# Verify cache reuse on repeat load
	var first_stream: AudioStreamWAV = mgr.preload_track_stream("town_day")
	var cached_stream: AudioStreamWAV = mgr.preload_track_stream("town_day")
	if not _expect(first_stream == cached_stream, "Expected AudioManager to cache loaded WAV stream"):
		return false

	var expected_ambients: PackedStringArray = PackedStringArray(["rain", "breeze"])
	for amb_id: String in expected_ambients:
		var filename: String = str(AudioMgr.AMBIENT_FILES.get(amb_id, ""))
		var abs_path: String = ProjectSettings.globalize_path(AudioMgr.AUDIO_DIR + filename)
		if not _expect(FileAccess.file_exists(abs_path), "Missing ambient WAV file: " + abs_path):
			return false
		var amb_stream: AudioStreamWAV = mgr.preload_ambient_stream(amb_id)
		if not _expect(amb_stream != null, "Failed to load ambient stream: " + amb_id):
			return false
		var expected_amb_frames: int = int(amb_stream.data.size() / 4)
		if not _expect(
			amb_stream.stereo
			and amb_stream.format == AudioStreamWAV.FORMAT_16_BITS
			and amb_stream.mix_rate >= 24000
			and amb_stream.data.size() > 0
			and amb_stream.loop_mode == AudioStreamWAV.LOOP_FORWARD
			and amb_stream.loop_begin == 0
			and amb_stream.loop_end == expected_amb_frames
			and amb_stream.loop_end > 0
			and amb_stream.get_length() >= 10.0,
			"Invalid ambient WAV properties for %s" % amb_id
		):
			return false

	return true


func _test_scene_track_resolution() -> bool:
	var mgr: AudioMgr = _new_manager("resolve")

	# Daytime district -> town_day
	if not _expect(mgr.resolve_bgm_track(true, 10.5, "sunny") == "town_day", "Daytime sunny district -> town_day"):
		return false
	if not _expect(mgr.resolve_bgm_track(true, 14.0, "sakura") == "town_day", "Daytime sakura district -> town_day"):
		return false
	if not _expect(mgr.resolve_bgm_track(true, 5.75, "cloudy") == "town_day", "Dawn boundary 5.75 district -> town_day"):
		return false
	if not _expect(mgr.resolve_bgm_track(true, 19.24, "sunny") == "town_day", "Pre-dusk 19.24 district -> town_day"):
		return false

	# Daytime indoor -> room_cozy
	if not _expect(mgr.resolve_bgm_track(false, 11.0, "sunny") == "room_cozy", "Daytime sunny indoor -> room_cozy"):
		return false
	if not _expect(mgr.resolve_bgm_track(false, 16.5, "cloudy") == "room_cozy", "Daytime cloudy indoor -> room_cozy"):
		return false
	if not _expect(mgr.resolve_bgm_track(false, 9.0, "sakura") == "room_cozy", "Daytime sakura indoor -> room_cozy"):
		return false

	# Nighttime district & indoor -> night_starry
	if not _expect(mgr.resolve_bgm_track(true, 19.25, "sunny") == "night_starry", "Dusk boundary 19.25 district -> night_starry"):
		return false
	if not _expect(mgr.resolve_bgm_track(false, 22.0, "sunny") == "night_starry", "Night indoor -> night_starry"):
		return false
	if not _expect(mgr.resolve_bgm_track(true, 0.5, "cloudy") == "night_starry", "Midnight district -> night_starry"):
		return false
	if not _expect(mgr.resolve_bgm_track(false, 5.74, "sakura") == "night_starry", "Pre-dawn 5.74 indoor -> night_starry"):
		return false

	# Rainy overrides all times & views -> rainy_cafe
	if not _expect(mgr.resolve_bgm_track(true, 14.0, "rainy") == "rainy_cafe", "Rainy day district -> rainy_cafe"):
		return false
	if not _expect(mgr.resolve_bgm_track(false, 14.0, "rainy") == "rainy_cafe", "Rainy day indoor -> rainy_cafe"):
		return false
	if not _expect(mgr.resolve_bgm_track(true, 23.0, "rainy") == "rainy_cafe", "Rainy night district -> rainy_cafe"):
		return false
	if not _expect(mgr.resolve_bgm_track(false, 2.5, "rainy") == "rainy_cafe", "Rainy late night indoor -> rainy_cafe"):
		return false

	return true


func _test_crossfade_and_ambient_attenuation() -> bool:
	var mgr: AudioMgr = _new_manager("crossfade")

	# 1) Daytime sunny district: town_day + breeze active
	mgr.sync_scene_ambience(true, 13.0, "sunny", true)
	var town_player: AudioStreamPlayer = mgr.get_active_bgm_player()
	if not _expect(
		mgr.get_current_track_id() == "town_day"
		and mgr.get_current_track_display_name() == "暖阳长街"
		and mgr.get_active_ambient_id() == "breeze"
		and is_equal_approx(mgr.get_ambient_target_gain("breeze"), AudioMgr.AMBIENT_BREEZE_OUTDOOR_GAIN)
		and is_equal_approx(mgr.get_ambient_target_gain("rain"), 0.0),
		"Daytime sunny district state mismatch"
	):
		return false

	# 2) Switch smoothly to rainy district: rainy_cafe crossfade on alternate slot + rain outdoor gain 0.42
	mgr.sync_scene_ambience(true, 14.0, "rainy", false)
	var rainy_player: AudioStreamPlayer = mgr.get_active_bgm_player()
	if not _expect(
		mgr.get_current_track_id() == "rainy_cafe"
		and mgr.get_current_track_display_name() == "雨日咖啡馆"
		and rainy_player != town_player
		and mgr.get_active_ambient_id() == "rain"
		and is_equal_approx(mgr.get_ambient_target_gain("rain"), AudioMgr.AMBIENT_RAIN_OUTDOOR_GAIN)
		and is_equal_approx(mgr.get_ambient_target_gain("breeze"), 0.0),
		"Rainy district crossfade initiation failed"
	):
		return false

	# Mid-crossfade check: both players have intermediate volume
	mgr.step_fades(0.9)
	if not _expect(
		rainy_player.volume_db > -20.0 and town_player.volume_db > -20.0,
		"Expected both A/B players active mid-crossfade (in=%.2f dB, out=%.2f dB)" % [
			rainy_player.volume_db, town_player.volume_db
		]
	):
		return false

	# Finish crossfade
	mgr.step_fades(2.0)
	var rain_player: AudioStreamPlayer = mgr.get_ambient_player("rain")
	var breeze_player: AudioStreamPlayer = mgr.get_ambient_player("breeze")
	if not _expect(rain_player != null and breeze_player != null, "Ambient players must exist"):
		return false
	var outdoor_rain_db: float = rain_player.volume_db
	if not _expect(
		town_player.volume_db <= -75.0
		and not town_player.playing
		and rainy_player.volume_db > -10.0
		and is_equal_approx(mgr.get_ambient_current_gain("rain"), AudioMgr.AMBIENT_RAIN_OUTDOOR_GAIN)
		and is_equal_approx(mgr.get_ambient_current_gain("breeze"), 0.0)
		and breeze_player.volume_db <= -75.0,
		"Post-crossfade rainy district gains mismatch"
	):
		return false

	# 3) Enter rainy indoor room: SAME rainy_cafe player stays uninterrupted, rain attenuates 0.42 -> 0.18
	mgr.sync_scene_ambience(false, 14.5, "rainy", false)
	if not _expect(
		mgr.get_current_track_id() == "rainy_cafe"
		and mgr.get_active_bgm_player() == rainy_player
		and mgr.get_active_ambient_id() == "rain"
		and is_equal_approx(mgr.get_ambient_target_gain("rain"), AudioMgr.AMBIENT_RAIN_INDOOR_GAIN),
		"Rainy indoor transition must keep same BGM player and lower rain target to 0.18"
	):
		return false
	mgr.step_fades(2.0)
	var indoor_rain_db: float = rain_player.volume_db
	if not _expect(
		is_equal_approx(mgr.get_ambient_current_gain("rain"), AudioMgr.AMBIENT_RAIN_INDOOR_GAIN)
		and indoor_rain_db < outdoor_rain_db - 4.0,
		"Indoor rain dB (%.2f) should be attenuated significantly below outdoor rain dB (%.2f)" % [
			indoor_rain_db, outdoor_rain_db
		]
	):
		return false

	# 4) Late-night clear indoor: switch to night_starry, ambient fades completely silent
	mgr.sync_scene_ambience(false, 22.5, "sunny", false)
	if not _expect(
		mgr.get_current_track_id() == "night_starry"
		and mgr.get_current_track_display_name() == "星月深夜"
		and mgr.get_active_ambient_id() == ""
		and is_equal_approx(mgr.get_ambient_target_gain("rain"), 0.0)
		and is_equal_approx(mgr.get_ambient_target_gain("breeze"), 0.0),
		"Nighttime indoor track or ambient targets mismatch"
	):
		return false
	mgr.step_fades(2.5)
	if not _expect(
		is_equal_approx(mgr.get_ambient_current_gain("rain"), 0.0)
		and is_equal_approx(mgr.get_ambient_current_gain("breeze"), 0.0)
		and rain_player.volume_db <= -75.0
		and not rain_player.playing,
		"Nighttime indoor ambient did not fade out cleanly"
	):
		return false

	return true


func _test_mute_and_volume_control() -> bool:
	var mgr: AudioMgr = _new_manager("mute_vol")
	var events: Array[Dictionary] = []
	mgr.audio_state_changed.connect(
		func(muted: bool, track_id: String, volume_linear: float) -> void:
			events.append({
				"muted": muted,
				"track_id": track_id,
				"volume": volume_linear,
			})
	)

	mgr.sync_scene_ambience(true, 11.0, "sunny", true)
	if not _expect(
		not mgr.is_muted()
		and is_equal_approx(mgr.get_master_volume(), AudioMgr.DEFAULT_MASTER_VOLUME),
		"Expected default unmuted state and 0.72 master volume"
	):
		return false

	var active_bgm: AudioStreamPlayer = mgr.get_active_bgm_player()
	var breeze_player: AudioStreamPlayer = mgr.get_ambient_player("breeze")
	if not _expect(breeze_player != null, "Expected breeze ambient player"):
		return false

	events.clear()
	var muted_now: bool = mgr.toggle_mute()
	if not _expect(
		muted_now
		and mgr.is_muted()
		and events.size() == 1
		and bool(events[0]["muted"]) == true
		and str(events[0]["track_id"]) == "town_day"
		and active_bgm.volume_db <= -75.0
		and breeze_player.volume_db <= -75.0,
		"Mute toggle failed to emit signal or silence players (bgm_db=%.2f, amb_db=%.2f)" % [
			active_bgm.volume_db, breeze_player.volume_db
		]
	):
		return false

	var unmuted_result: bool = mgr.toggle_mute()
	if not _expect(
		not unmuted_result
		and not mgr.is_muted()
		and events.size() == 2
		and bool(events[1]["muted"]) == false
		and active_bgm.volume_db > -10.0
		and active_bgm.playing
		and not active_bgm.stream_paused,
		"Unmute toggle failed to restore playback and gain (bgm_db=%.2f, playing=%s, paused=%s)" % [
			active_bgm.volume_db, str(active_bgm.playing), str(active_bgm.stream_paused)
		]
	):
		return false

	var db_at_default: float = active_bgm.volume_db
	mgr.set_master_volume(0.36, false)
	if not _expect(
		is_equal_approx(mgr.get_master_volume(), 0.36)
		and active_bgm.volume_db < db_at_default - 5.0,
		"Master volume reduction did not lower player dB as expected"
	):
		return false

	# Clamping bounds check
	mgr.set_master_volume(2.5, false)
	if not _expect(is_equal_approx(mgr.get_master_volume(), 1.0), "Volume upper clamp failed"):
		return false
	mgr.set_master_volume(-0.25, false)
	if not _expect(is_equal_approx(mgr.get_master_volume(), 0.0) and active_bgm.volume_db <= -75.0, "Volume lower clamp failed"):
		return false

	return true


func _test_settings_save_and_load_roundtrip() -> bool:
	var cfg_path: String = _make_temp_cfg_path("roundtrip")

	var writer: AudioMgr = _new_manager("writer")
	writer.set_muted(true, false)
	writer.set_master_volume(0.55, false)
	var saved_ok: bool = writer.save_settings(cfg_path)
	if not _expect(saved_ok and FileAccess.file_exists(cfg_path), "Failed to save audio settings to " + cfg_path):
		return false

	# Free writer cleanly before instantiating reader
	_cleanup_managers()

	var reader: AudioMgr = _new_manager("reader")
	if not _expect(
		not reader.is_muted()
		and is_equal_approx(reader.get_master_volume(), AudioMgr.DEFAULT_MASTER_VOLUME),
		"Fresh AudioManager should start at default settings before load_settings"
	):
		return false

	var loaded_ok: bool = reader.load_settings(cfg_path)
	if not _expect(
		loaded_ok
		and reader.is_muted()
		and is_equal_approx(reader.get_master_volume(), 0.55),
		"Loaded settings mismatch (loaded=%s, muted=%s, vol=%.3f)" % [
			str(loaded_ok), str(reader.is_muted()), reader.get_master_volume()
		]
	):
		return false

	var missing_ok: bool = reader.load_settings("user://nonexistent_phase55_audio_cfg.cfg")
	if not _expect(not missing_ok, "Loading nonexistent config path should return false"):
		return false

	# Clean temp file right away and confirm removal
	DirAccess.remove_absolute(ProjectSettings.globalize_path(cfg_path))
	if not _expect(not FileAccess.file_exists(cfg_path), "Failed to remove temp config file"):
		return false

	return true


func _test_ui_chimes_and_clean_exit() -> bool:
	var mgr: AudioMgr = _new_manager("ui_chimes")
	mgr.sync_scene_ambience(false, 12.0, "sunny", true)

	mgr.play_ui_chime("event_chime")
	mgr.play_ui_chime("door_enter")
	mgr.play_ui_chime("soft_click")
	mgr.play_ui_chime("unknown_fallback")

	var event_wav: AudioStreamWAV = mgr.get_ui_chime_stream("event_chime")
	var door_wav: AudioStreamWAV = mgr.get_ui_chime_stream("door_enter")
	if not _expect(
		event_wav != null
		and door_wav != null
		and event_wav.format == AudioStreamWAV.FORMAT_16_BITS
		and event_wav.data.size() > 0
		and door_wav.data.size() > 0
		and event_wav.loop_mode == AudioStreamWAV.LOOP_DISABLED,
		"Procedural UI chime streams were not generated cleanly"
	):
		return false

	# Verify safe execution while muted as well
	mgr.set_muted(true, false)
	mgr.play_ui_chime("event_chime")
	mgr.play_ui_chime("door_enter")

	return true
