class_name AudioManager
extends Node

## Dual-track crossfading BGM & weather ambience manager for the cozy miniature town.
## Loads 16-bit PCM WAV files directly from disk via AudioStreamWAV.load_from_file
## (bypassing stale Godot .import caches), supports player custom BGM overrides
## (.wav/.ogg/.mp3 in user://custom_bgm/ or res://assets/audio/custom/), smooth A/B
## BGM crossfades, indoor/outdoor ambient attenuation, warm marimba/wind-chime
## procedural UI SFX, and ConfigFile settings persistence.

signal audio_state_changed(muted: bool, track_id: String, volume_linear: float)

const CONFIG_PATH: String = "user://audio_settings.cfg"
const AUDIO_DIR: String = "res://assets/audio/"
const CUSTOM_BGM_DIR: String = "user://custom_bgm"
const PROJECT_CUSTOM_BGM_DIR: String = "res://assets/audio/custom"
const CUSTOM_AUDIO_EXTENSIONS: Array[String] = ["wav", "ogg", "mp3"]
const SUPPORTED_UI_CHIMES: Array[String] = [
	"soft_click",
	"door_enter",
	"event_chime",
	"camera_shutter",
	"celebration_chime",
]
const TRACK_FILES: Dictionary = {
	"town_day": "bgm_town_day.wav",
	"room_cozy": "bgm_room_cozy.wav",
	"night_starry": "bgm_night_starry.wav",
	"rainy_cafe": "bgm_rainy_cafe.wav",
}
const AMBIENT_FILES: Dictionary = {
	"rain": "amb_rain_soft.wav",
	"breeze": "amb_breeze_soft.wav",
}
const TRACK_DISPLAY_NAMES: Dictionary = {
	"town_day": "暖阳长街",
	"room_cozy": "阳光小屋",
	"night_starry": "星月深夜",
	"rainy_cafe": "雨日咖啡馆",
}

const DEFAULT_MASTER_VOLUME: float = 0.72
const DEFAULT_BGM_CROSSFADE_SEC: float = 1.8
const DEFAULT_AMBIENT_FADE_SEC: float = 1.4
const SILENT_DB: float = -80.0
const MIN_LINEAR_GAIN: float = 0.0001
const AMBIENT_RAIN_OUTDOOR_GAIN: float = 0.42
const AMBIENT_RAIN_INDOOR_GAIN: float = 0.18
const AMBIENT_BREEZE_OUTDOOR_GAIN: float = 0.24
const UI_CHIME_GAIN: float = 0.22
const UI_CHIME_SAMPLE_RATE: int = 16000

var auto_load_settings: bool = true
var bgm_crossfade_duration: float = DEFAULT_BGM_CROSSFADE_SEC
var ambient_fade_duration: float = DEFAULT_AMBIENT_FADE_SEC

var _config_path: String = CONFIG_PATH
var _muted: bool = false
var _master_volume: float = DEFAULT_MASTER_VOLUME
var _current_track_id: String = ""
var _active_ambient_id: String = ""
var _active_bgm_slot: int = 0
var _players_ready: bool = false

var _bgm_players: Array[AudioStreamPlayer] = []
var _bgm_weights: Array[float] = [0.0, 0.0]
var _bgm_target_weights: Array[float] = [0.0, 0.0]
var _bgm_slot_tracks: Array[String] = ["", ""]

var _ambient_players: Dictionary = {}
var _ambient_weights: Dictionary = {
	"rain": 0.0,
	"breeze": 0.0,
}
var _ambient_target_weights: Dictionary = {
	"rain": 0.0,
	"breeze": 0.0,
}

var _ui_chime_player: AudioStreamPlayer = null
# Keep a small pool of immutable bundled music between the title and
# play. User-provided songs and per-player effects stay instance-local.
static var _bundled_loops: Dictionary = {}
var _stream_cache: Dictionary = {}
var _custom_stream_cache: Dictionary = {}
var _ui_chime_cache: Dictionary = {}


func _ready() -> void:
	_ensure_players()
	if auto_load_settings and FileAccess.file_exists(_config_path):
		load_settings(_config_path)
	else:
		_apply_all_volumes()
		_resume_active_players()


func _process(delta: float) -> void:
	step_fades(delta)


func _exit_tree() -> void:
	stop_all_and_release()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		stop_all_and_release()


func stop_all_and_release() -> void:
	for player: AudioStreamPlayer in _bgm_players:
		if is_instance_valid(player):
			player.stream_paused = false
			player.stop()
			player.stream = null
	for amb_id_var: Variant in _ambient_players.keys():
		var amb_player_var: Variant = _ambient_players.get(amb_id_var, null)
		if amb_player_var is AudioStreamPlayer:
			var amb_player: AudioStreamPlayer = amb_player_var as AudioStreamPlayer
			if is_instance_valid(amb_player):
				amb_player.stream_paused = false
				amb_player.stop()
				amb_player.stream = null
	if _ui_chime_player != null and is_instance_valid(_ui_chime_player):
		_ui_chime_player.stream_paused = false
		_ui_chime_player.stop()
		_ui_chime_player.stream = null
	_stream_cache.clear()
	_custom_stream_cache.clear()
	_ui_chime_cache.clear()


func set_config_path(path: String) -> void:
	if not path.strip_edges().is_empty():
		_config_path = path


func get_config_path() -> String:
	return _config_path


func resolve_bgm_track(is_district_view: bool, hour_float: float, weather_id: String) -> String:
	var normalized_weather: String = weather_id.strip_edges().to_lower()
	if normalized_weather == "rainy":
		return "rainy_cafe"
	var wrapped_hour: float = fposmod(hour_float, 24.0)
	if wrapped_hour >= 19.25 or wrapped_hour < 5.75:
		return "night_starry"
	if is_district_view:
		return "town_day"
	return "room_cozy"


func sync_scene_ambience(
	is_district_view: bool,
	hour_float: float,
	weather_id: String,
	instant: bool = false
) -> void:
	_ensure_players()
	var target_track: String = resolve_bgm_track(is_district_view, hour_float, weather_id)
	var track_changed: bool = target_track != _current_track_id
	_switch_bgm_track(target_track, instant)

	var normalized_weather: String = weather_id.strip_edges().to_lower()
	var wrapped_hour: float = fposmod(hour_float, 24.0)
	var is_night: bool = wrapped_hour >= 19.25 or wrapped_hour < 5.75

	var rain_target: float = 0.0
	var breeze_target: float = 0.0
	if normalized_weather == "rainy":
		rain_target = AMBIENT_RAIN_OUTDOOR_GAIN if is_district_view else AMBIENT_RAIN_INDOOR_GAIN
		_active_ambient_id = "rain"
	elif (normalized_weather == "sunny" or normalized_weather == "sakura") and is_district_view and not is_night:
		breeze_target = AMBIENT_BREEZE_OUTDOOR_GAIN
		_active_ambient_id = "breeze"
	else:
		_active_ambient_id = ""

	_set_ambient_target("rain", rain_target, instant)
	_set_ambient_target("breeze", breeze_target, instant)
	_apply_all_volumes()

	if track_changed:
		audio_state_changed.emit(_muted, _current_track_id, _master_volume)


func set_muted(muted: bool, persist: bool = true) -> void:
	_ensure_players()
	var changed: bool = _muted != muted
	_muted = muted
	_apply_all_volumes()
	if not _muted:
		_resume_active_players()
	if persist:
		save_settings(_config_path)
	if changed:
		audio_state_changed.emit(_muted, _current_track_id, _master_volume)


func toggle_mute() -> bool:
	set_muted(not _muted, true)
	return _muted


func is_muted() -> bool:
	return _muted


func set_master_volume(volume_linear: float, persist: bool = true) -> void:
	_ensure_players()
	var clamped: float = clampf(volume_linear, 0.0, 1.0)
	var changed: bool = not is_equal_approx(_master_volume, clamped)
	_master_volume = clamped
	_apply_all_volumes()
	if not _muted and _master_volume > MIN_LINEAR_GAIN:
		_resume_active_players()
	if persist:
		save_settings(_config_path)
	if changed:
		audio_state_changed.emit(_muted, _current_track_id, _master_volume)


func get_master_volume() -> float:
	return _master_volume


func get_current_track_id() -> String:
	return _current_track_id


func get_current_track_display_name() -> String:
	var label_var: Variant = TRACK_DISPLAY_NAMES.get(_current_track_id, "")
	return str(label_var)


func get_active_ambient_id() -> String:
	return _active_ambient_id


func get_ambient_target_gain(ambient_id: String) -> float:
	var val: Variant = _ambient_target_weights.get(ambient_id, 0.0)
	return float(val)


func get_ambient_current_gain(ambient_id: String) -> float:
	var val: Variant = _ambient_weights.get(ambient_id, 0.0)
	return float(val)


func get_active_bgm_player() -> AudioStreamPlayer:
	_ensure_players()
	return _bgm_players[_active_bgm_slot]


func get_inactive_bgm_player() -> AudioStreamPlayer:
	_ensure_players()
	var other_slot: int = 1 - _active_bgm_slot
	return _bgm_players[other_slot]


func get_ambient_player(ambient_id: String) -> AudioStreamPlayer:
	_ensure_players()
	var player_var: Variant = _ambient_players.get(ambient_id, null)
	if player_var is AudioStreamPlayer:
		return player_var as AudioStreamPlayer
	return null


func play_ui_chime(kind: String = "soft_click") -> void:
	_ensure_players()
	var stream: AudioStreamWAV = get_ui_chime_stream(kind)
	if stream == null:
		return
	if not is_inside_tree() or _muted or _master_volume <= MIN_LINEAR_GAIN:
		return
	if DisplayServer.get_name() == "headless":
		return
	if _ui_chime_player == null:
		return
	_ui_chime_player.stream = stream
	_ui_chime_player.volume_db = _linear_to_safe_db(_master_volume * UI_CHIME_GAIN)
	_ui_chime_player.play()


func get_ui_chime_stream(kind: String = "soft_click") -> AudioStreamWAV:
	var normalized: String = kind.strip_edges().to_lower()
	if not SUPPORTED_UI_CHIMES.has(normalized):
		normalized = "soft_click"
	if _ui_chime_cache.has(normalized):
		var cached_var: Variant = _ui_chime_cache.get(normalized, null)
		if cached_var is AudioStreamWAV:
			return cached_var as AudioStreamWAV
	var generated: AudioStreamWAV = _build_procedural_ui_chime(normalized)
	_ui_chime_cache[normalized] = generated
	return generated


func save_settings(path: String = CONFIG_PATH) -> bool:
	var target_path: String = path if not path.strip_edges().is_empty() else _config_path
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("audio", "muted", _muted)
	cfg.set_value("audio", "master_volume", _master_volume)
	var err: Error = cfg.save(target_path)
	return err == OK


func load_settings(path: String = CONFIG_PATH) -> bool:
	_ensure_players()
	var target_path: String = path if not path.strip_edges().is_empty() else _config_path
	if not FileAccess.file_exists(target_path):
		return false
	var cfg: ConfigFile = ConfigFile.new()
	var err: Error = cfg.load(target_path)
	if err != OK:
		return false
	var loaded_muted_var: Variant = cfg.get_value("audio", "muted", false)
	var loaded_vol_var: Variant = cfg.get_value("audio", "master_volume", DEFAULT_MASTER_VOLUME)
	_muted = bool(loaded_muted_var)
	_master_volume = clampf(float(loaded_vol_var), 0.0, 1.0)
	_apply_all_volumes()
	if not _muted and _master_volume > MIN_LINEAR_GAIN:
		_resume_active_players()
	audio_state_changed.emit(_muted, _current_track_id, _master_volume)
	return true


func get_custom_bgm_dir() -> String:
	return CUSTOM_BGM_DIR


func has_custom_track(track_id: String) -> bool:
	return not _find_custom_track_path(track_id).is_empty()


func load_custom_track_stream(track_id: String) -> AudioStream:
	var custom_path: String = _find_custom_track_path(track_id)
	if custom_path.is_empty():
		return null

	var abs_path: String = _resolve_disk_path(custom_path)
	var exists_on_disk: bool = FileAccess.file_exists(abs_path)
	var load_target: String = abs_path if exists_on_disk else custom_path
	if not exists_on_disk and not FileAccess.file_exists(custom_path):
		return null

	var mtime: int = 0
	var file_size: int = -1
	if exists_on_disk:
		mtime = int(FileAccess.get_modified_time(abs_path))
		var probe: FileAccess = FileAccess.open(abs_path, FileAccess.READ)
		if probe != null:
			file_size = int(probe.get_length())
			probe.close()

	if _custom_stream_cache.has(custom_path):
		var entry_var: Variant = _custom_stream_cache.get(custom_path, null)
		if entry_var is Dictionary:
			var entry_dict: Dictionary = entry_var as Dictionary
			var cached_mtime: int = int(entry_dict.get("mtime", -1))
			var cached_size: int = int(entry_dict.get("size", -2))
			var cached_stream_var: Variant = entry_dict.get("stream", null)
			if cached_mtime == mtime and cached_size == file_size and cached_stream_var is AudioStream:
				return cached_stream_var as AudioStream

	var ext: String = custom_path.get_extension().to_lower()
	var loaded_stream: AudioStream = null
	if ext == "wav":
		var wav_stream: AudioStreamWAV = AudioStreamWAV.load_from_file(load_target)
		if wav_stream != null and not wav_stream.data.is_empty():
			_configure_wav_loop(wav_stream, true)
			loaded_stream = wav_stream
	elif ext == "ogg":
		var ogg_stream: AudioStreamOggVorbis = AudioStreamOggVorbis.load_from_file(load_target)
		if ogg_stream != null and ogg_stream.get_length() > 0.0:
			ogg_stream.loop = true
			ogg_stream.loop_offset = 0.0
			loaded_stream = ogg_stream
	elif ext == "mp3":
		var mp3_stream: AudioStreamMP3 = AudioStreamMP3.load_from_file(load_target)
		if mp3_stream != null and not mp3_stream.data.is_empty() and mp3_stream.get_length() > 0.0:
			mp3_stream.loop = true
			mp3_stream.loop_offset = 0.0
			loaded_stream = mp3_stream

	if loaded_stream == null:
		push_warning("[AudioManager] Failed to decode custom BGM file: %s" % custom_path)
		return null

	_custom_stream_cache[custom_path] = {
		"stream": loaded_stream,
		"mtime": mtime,
		"size": file_size,
	}
	return loaded_stream


func preload_track_stream(track_id: String) -> AudioStreamWAV:
	var file_var: Variant = TRACK_FILES.get(track_id, "")
	var filename: String = str(file_var)
	if filename.is_empty():
		return null
	return load_wav_stream(AUDIO_DIR + filename, true)


func preload_ambient_stream(ambient_id: String) -> AudioStreamWAV:
	var file_var: Variant = AMBIENT_FILES.get(ambient_id, "")
	var filename: String = str(file_var)
	if filename.is_empty():
		return null
	return load_wav_stream(AUDIO_DIR + filename, true)


func load_wav_stream(res_path: String, loop_enabled: bool = true) -> AudioStreamWAV:
	if _stream_cache.has(res_path):
		var cached_var: Variant = _stream_cache.get(res_path, null)
		if cached_var is AudioStreamWAV:
			var cached_wav: AudioStreamWAV = cached_var as AudioStreamWAV
			var is_looping: bool = cached_wav.loop_mode != AudioStreamWAV.LOOP_DISABLED
			if is_looping != loop_enabled:
				_configure_wav_loop(cached_wav, loop_enabled)
			return cached_wav

	var shared := loop_enabled and res_path.begins_with("res://assets/audio/") and DisplayServer.get_name() != "headless"
	if shared and res_path in _bundled_loops:
		_stream_cache[res_path] = _bundled_loops[res_path]
		return _stream_cache[res_path]
	var stream: AudioStreamWAV = null
	var abs_path: String = _resolve_disk_path(res_path)
	var exists_on_disk: bool = FileAccess.file_exists(abs_path)
	var exists_virtual: bool = exists_on_disk or FileAccess.file_exists(res_path)

	# Prioritize direct disk loading to bypass any stale Godot .import cache.
	if exists_on_disk:
		stream = AudioStreamWAV.load_from_file(abs_path)
	elif exists_virtual:
		stream = AudioStreamWAV.load_from_file(res_path)

	if stream != null and stream.data.is_empty():
		stream = null

	# Fallback to ResourceLoader only when direct disk loading is unavailable.
	if stream == null and ResourceLoader.exists(res_path):
		var res_var: Variant = ResourceLoader.load(res_path)
		if res_var is AudioStreamWAV:
			var dup_var: Variant = (res_var as AudioStreamWAV).duplicate()
			if dup_var is AudioStreamWAV:
				stream = dup_var as AudioStreamWAV
			else:
				stream = res_var as AudioStreamWAV
		if stream != null and stream.data.is_empty():
			stream = null

	if stream == null:
		if not exists_virtual:
			push_warning("[AudioManager] WAV file not found: %s" % res_path)
		else:
			push_warning("[AudioManager] Failed to decode WAV file: %s" % res_path)
		return null

	_configure_wav_loop(stream, loop_enabled)
	_stream_cache[res_path] = stream
	if shared:
		if _bundled_loops.size() >= 4:
			_bundled_loops.erase(_bundled_loops.keys()[0])
		_bundled_loops[res_path] = stream
	return stream


func step_fades(delta: float) -> void:
	if not _players_ready or delta <= 0.0:
		return
	var changed: bool = false

	var bgm_rate: float = 1.0 / maxf(bgm_crossfade_duration, 0.05)
	for slot: int in range(2):
		var cur_w: float = _bgm_weights[slot]
		var tgt_w: float = _bgm_target_weights[slot]
		if not is_equal_approx(cur_w, tgt_w):
			_bgm_weights[slot] = move_toward(cur_w, tgt_w, delta * bgm_rate)
			changed = true
		var player: AudioStreamPlayer = _bgm_players[slot]
		if _bgm_weights[slot] <= MIN_LINEAR_GAIN and tgt_w <= MIN_LINEAR_GAIN and (player.playing or player.stream_paused):
			player.volume_db = SILENT_DB
			player.stream_paused = false
			player.stop()

	var amb_rate: float = 1.0 / maxf(ambient_fade_duration, 0.05)
	for amb_id_var: Variant in AMBIENT_FILES.keys():
		var amb_id: String = str(amb_id_var)
		var cur_a: float = float(_ambient_weights.get(amb_id, 0.0))
		var tgt_a: float = float(_ambient_target_weights.get(amb_id, 0.0))
		if not is_equal_approx(cur_a, tgt_a):
			var max_step: float = maxf(AMBIENT_RAIN_OUTDOOR_GAIN, absf(tgt_a - cur_a)) * delta * amb_rate
			var next_a: float = move_toward(cur_a, tgt_a, maxf(max_step, delta * 0.25))
			_ambient_weights[amb_id] = next_a
			changed = true
		var amb_player: AudioStreamPlayer = get_ambient_player(amb_id)
		var now_a: float = float(_ambient_weights.get(amb_id, 0.0))
		if amb_player != null and now_a <= MIN_LINEAR_GAIN and tgt_a <= MIN_LINEAR_GAIN and (amb_player.playing or amb_player.stream_paused):
			amb_player.volume_db = SILENT_DB
			amb_player.stream_paused = false
			amb_player.stop()

	if changed:
		_apply_all_volumes()


func _ensure_players() -> void:
	if _players_ready:
		return
	_players_ready = true

	var bgm_a: AudioStreamPlayer = AudioStreamPlayer.new()
	bgm_a.name = "BGMPlayerA"
	bgm_a.volume_db = SILENT_DB
	add_child(bgm_a)

	var bgm_b: AudioStreamPlayer = AudioStreamPlayer.new()
	bgm_b.name = "BGMPlayerB"
	bgm_b.volume_db = SILENT_DB
	add_child(bgm_b)

	_bgm_players = [bgm_a, bgm_b]

	for amb_id_var: Variant in AMBIENT_FILES.keys():
		var amb_id: String = str(amb_id_var)
		var amb_player: AudioStreamPlayer = AudioStreamPlayer.new()
		amb_player.name = "AmbientPlayer_%s" % amb_id
		amb_player.volume_db = SILENT_DB
		add_child(amb_player)
		_ambient_players[amb_id] = amb_player

	_ui_chime_player = AudioStreamPlayer.new()
	_ui_chime_player.name = "UIChimePlayer"
	_ui_chime_player.volume_db = SILENT_DB
	add_child(_ui_chime_player)


func _switch_bgm_track(target_track: String, instant: bool) -> void:
	if target_track.is_empty():
		return
	var stream: AudioStream = _resolve_bgm_stream(target_track)
	if stream == null:
		return

	# Same track and same resolved stream already active: keep uninterrupted playback!
	if target_track == _current_track_id and _bgm_slot_tracks[_active_bgm_slot] == target_track:
		var active_player: AudioStreamPlayer = _bgm_players[_active_bgm_slot]
		if active_player.stream == null or active_player.stream == stream:
			if active_player.stream == null:
				active_player.stream = stream
			_bgm_target_weights[_active_bgm_slot] = 1.0
			if instant:
				_bgm_weights[_active_bgm_slot] = 1.0
				var other_slot_same: int = 1 - _active_bgm_slot
				_bgm_weights[other_slot_same] = 0.0
				_bgm_target_weights[other_slot_same] = 0.0
				_bgm_players[other_slot_same].stop()
			if is_inside_tree() and not _muted and _master_volume > MIN_LINEAR_GAIN:
				if active_player.stream_paused:
					active_player.stream_paused = false
				if not active_player.playing:
					active_player.play()
			return

	var has_existing: bool = not _current_track_id.is_empty() and not _bgm_slot_tracks[_active_bgm_slot].is_empty()
	var incoming_slot: int = (1 - _active_bgm_slot) if has_existing else 0
	var outgoing_slot: int = 1 - incoming_slot

	var incoming_player: AudioStreamPlayer = _bgm_players[incoming_slot]
	var outgoing_player: AudioStreamPlayer = _bgm_players[outgoing_slot]

	incoming_player.stream_paused = false
	incoming_player.stop()
	incoming_player.stream = stream
	_bgm_slot_tracks[incoming_slot] = target_track
	_active_bgm_slot = incoming_slot
	_current_track_id = target_track

	if instant:
		_bgm_weights[incoming_slot] = 1.0
		_bgm_target_weights[incoming_slot] = 1.0
		_bgm_weights[outgoing_slot] = 0.0
		_bgm_target_weights[outgoing_slot] = 0.0
		outgoing_player.volume_db = SILENT_DB
		outgoing_player.stream_paused = false
		outgoing_player.stop()
	else:
		_bgm_weights[incoming_slot] = 0.0
		_bgm_target_weights[incoming_slot] = 1.0
		_bgm_target_weights[outgoing_slot] = 0.0
		incoming_player.volume_db = SILENT_DB

	if is_inside_tree() and not _muted and _master_volume > MIN_LINEAR_GAIN:
		incoming_player.play(0.0)


func _set_ambient_target(ambient_id: String, target_gain: float, instant: bool) -> void:
	var clamped: float = clampf(target_gain, 0.0, 1.0)
	_ambient_target_weights[ambient_id] = clamped
	var player: AudioStreamPlayer = get_ambient_player(ambient_id)
	if player == null:
		return

	if clamped > MIN_LINEAR_GAIN:
		if player.stream == null:
			var stream: AudioStreamWAV = preload_ambient_stream(ambient_id)
			if stream == null:
				return
			player.stream = stream
		if instant:
			_ambient_weights[ambient_id] = clamped
		if is_inside_tree() and not _muted and _master_volume > MIN_LINEAR_GAIN:
			if player.stream_paused:
				player.stream_paused = false
			if not player.playing:
				player.play(0.0)
	else:
		if instant:
			_ambient_weights[ambient_id] = 0.0
			player.volume_db = SILENT_DB
			player.stream_paused = false
			player.stop()


func _apply_all_volumes() -> void:
	if not _players_ready:
		return

	for slot: int in range(2):
		var player: AudioStreamPlayer = _bgm_players[slot]
		if _muted or _master_volume <= MIN_LINEAR_GAIN:
			player.volume_db = SILENT_DB
			if player.playing:
				player.stream_paused = true
		else:
			var weight: float = clampf(_bgm_weights[slot], 0.0, 1.0)
			# Equal-power fade curve prevents mid-crossfade volume dip
			var curved_gain: float = sin(weight * PI * 0.5)
			player.volume_db = _linear_to_safe_db(_master_volume * curved_gain)

	for amb_id_var: Variant in AMBIENT_FILES.keys():
		var amb_id: String = str(amb_id_var)
		var amb_player: AudioStreamPlayer = get_ambient_player(amb_id)
		if amb_player == null:
			continue
		if _muted or _master_volume <= MIN_LINEAR_GAIN:
			amb_player.volume_db = SILENT_DB
			if amb_player.playing:
				amb_player.stream_paused = true
		else:
			var amb_weight: float = clampf(float(_ambient_weights.get(amb_id, 0.0)), 0.0, 1.0)
			amb_player.volume_db = _linear_to_safe_db(_master_volume * amb_weight)

	if _ui_chime_player != null:
		if _muted or _master_volume <= MIN_LINEAR_GAIN:
			_ui_chime_player.volume_db = SILENT_DB
		else:
			_ui_chime_player.volume_db = _linear_to_safe_db(_master_volume * UI_CHIME_GAIN)


func _resume_active_players() -> void:
	if not is_inside_tree() or _muted or _master_volume <= MIN_LINEAR_GAIN:
		return

	for slot: int in range(2):
		var player: AudioStreamPlayer = _bgm_players[slot]
		var should_play: bool = _bgm_weights[slot] > MIN_LINEAR_GAIN or _bgm_target_weights[slot] > MIN_LINEAR_GAIN
		if should_play and player.stream != null:
			if player.stream_paused:
				player.stream_paused = false
			if not player.playing:
				player.play()

	for amb_id_var: Variant in AMBIENT_FILES.keys():
		var amb_id: String = str(amb_id_var)
		var amb_player: AudioStreamPlayer = get_ambient_player(amb_id)
		if amb_player == null:
			continue
		var cur_a: float = float(_ambient_weights.get(amb_id, 0.0))
		var tgt_a: float = float(_ambient_target_weights.get(amb_id, 0.0))
		if (cur_a > MIN_LINEAR_GAIN or tgt_a > MIN_LINEAR_GAIN) and amb_player.stream != null:
			if amb_player.stream_paused:
				amb_player.stream_paused = false
			if not amb_player.playing:
				amb_player.play()


func _resolve_disk_path(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	return path


func _resolve_bgm_stream(track_id: String) -> AudioStream:
	var custom_stream: AudioStream = load_custom_track_stream(track_id)
	if custom_stream != null:
		return custom_stream
	return preload_track_stream(track_id)


func _find_custom_track_path(track_id: String) -> String:
	var clean_id: String = track_id.strip_edges()
	if clean_id.is_empty() or clean_id.contains("/") or clean_id.contains("\\") or clean_id.contains(".."):
		return ""

	var stems: PackedStringArray = PackedStringArray([clean_id])
	if not clean_id.begins_with("bgm_"):
		stems.append("bgm_" + clean_id)

	var search_dirs: PackedStringArray = PackedStringArray([
		CUSTOM_BGM_DIR,
		PROJECT_CUSTOM_BGM_DIR,
	])
	for dir_path: String in search_dirs:
		var abs_dir: String = _resolve_disk_path(dir_path)
		var dir_exists_disk: bool = DirAccess.dir_exists_absolute(abs_dir)
		for stem: String in stems:
			for ext: String in CUSTOM_AUDIO_EXTENSIONS:
				var filename: String = "%s.%s" % [stem, ext]
				if dir_exists_disk:
					var abs_candidate: String = abs_dir.path_join(filename)
					if FileAccess.file_exists(abs_candidate):
						return dir_path.path_join(filename)
				elif dir_path.begins_with("res://"):
					var res_candidate: String = dir_path.path_join(filename)
					if FileAccess.file_exists(res_candidate):
						return res_candidate

		# Case-insensitive filename fallback on case-sensitive filesystems.
		if dir_exists_disk:
			var dir: DirAccess = DirAccess.open(abs_dir)
			if dir != null:
				var files: PackedStringArray = dir.get_files()
				for stem: String in stems:
					for ext: String in CUSTOM_AUDIO_EXTENSIONS:
						var target_lower: String = ("%s.%s" % [stem, ext]).to_lower()
						for entry: String in files:
							if entry.to_lower() == target_lower:
								return dir_path.path_join(entry)
	return ""


func _configure_wav_loop(stream: AudioStreamWAV, loop_enabled: bool) -> void:
	if not loop_enabled:
		stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
		stream.loop_begin = 0
		stream.loop_end = 0
		return

	var total_frames: int = 0
	if stream.format == AudioStreamWAV.FORMAT_8_BITS or stream.format == AudioStreamWAV.FORMAT_16_BITS:
		var bytes_per_sample: int = 1 if stream.format == AudioStreamWAV.FORMAT_8_BITS else 2
		var channels: int = 2 if stream.stereo else 1
		var bytes_per_frame: int = maxi(1, bytes_per_sample * channels)
		total_frames = int(floor(float(stream.data.size()) / float(bytes_per_frame)))
	else:
		total_frames = maxi(0, int(round(stream.get_length() * float(stream.mix_rate))))

	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = total_frames


func _linear_to_safe_db(linear_gain: float) -> float:
	if linear_gain <= MIN_LINEAR_GAIN:
		return SILENT_DB
	return maxf(SILENT_DB, linear_to_db(linear_gain))


func _build_procedural_ui_chime(kind: String) -> AudioStreamWAV:
	if kind == "camera_shutter":
		return _build_camera_shutter_wav()

	# Warm marimba / wind-chime note tuple: [start_sec, freq_hz, decay_tau_sec, amp, shimmer_amount]
	var notes: Array[Array] = []
	var total_sec: float = 0.105
	var attack_s: float = 0.005
	if kind == "door_enter":
		notes = [
			[0.0, 523.25, 0.100, 0.44, 0.06],
			[0.078, 783.99, 0.145, 0.48, 0.09],
		]
		total_sec = 0.34
		attack_s = 0.0065
	elif kind == "event_chime":
		notes = [
			[0.0, 349.23, 0.160, 0.22, 0.04],
			[0.0, 698.46, 0.105, 0.38, 0.07],
			[0.072, 880.0, 0.115, 0.40, 0.08],
			[0.144, 1046.5, 0.165, 0.38, 0.09],
		]
		total_sec = 0.44
		attack_s = 0.007
	elif kind == "celebration_chime":
		notes = [
			[0.0, 261.63, 0.210, 0.20, 0.03],
			[0.0, 523.25, 0.110, 0.36, 0.06],
			[0.072, 659.25, 0.115, 0.38, 0.07],
			[0.144, 783.99, 0.130, 0.40, 0.08],
			[0.222, 1046.5, 0.195, 0.38, 0.10],
		]
		total_sec = 0.56
		attack_s = 0.007
	else:
		# soft_click: plush wooden marimba tap (gentle G4 body + C5 mallet tone)
		notes = [
			[0.0, 392.0, 0.022, 0.22, 0.0],
			[0.0, 523.25, 0.032, 0.46, 0.0],
		]
		total_sec = 0.105
		attack_s = 0.005

	var total_samples: int = maxi(64, int(round(total_sec * float(UI_CHIME_SAMPLE_RATE))))
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(total_samples * 2)

	var sr_f: float = float(UI_CHIME_SAMPLE_RATE)
	var tail_samples: int = mini(96, int(float(total_samples) * 0.25))
	var lp_alpha: float = 0.72
	var lp_state: float = 0.0

	for i: int in range(total_samples):
		var t: float = float(i) / sr_f
		var raw_val: float = 0.0
		for note_spec: Array in notes:
			var start_s: float = float(note_spec[0])
			if t < start_s:
				continue
			var dt: float = t - start_s
			var freq: float = float(note_spec[1])
			var tau: float = float(note_spec[2])
			var amp: float = float(note_spec[3])
			var shimmer: float = float(note_spec[4])

			var att: float = 1.0 if dt >= attack_s else 0.5 * (1.0 - cos(PI * dt / attack_s))
			var env: float = att * exp(-dt / tau)

			var f2: float = 2.0 * freq
			var f3: float = 3.0 * freq
			var h2_gain: float = 0.24 / (1.0 + pow(f2 / 2600.0, 2.0))
			var h3_gain: float = 0.085 / (1.0 + pow(f3 / 2300.0, 2.0))

			var tone: float = sin(TAU * freq * dt)
			tone += h2_gain * exp(-dt / (tau * 0.42)) * sin(TAU * f2 * dt)
			tone += h3_gain * exp(-dt / (tau * 0.22)) * sin(TAU * f3 * dt)
			if freq >= 420.0:
				tone += 0.065 * exp(-dt / (tau * 0.30)) * sin(TAU * (freq * 0.5) * dt)
			if shimmer > 0.0:
				tone += shimmer * exp(-dt / (tau * 0.85)) * sin(TAU * (freq * 1.0035) * dt + 0.55)

			raw_val += tone * env * amp

		# Gentle single-pole low-pass filter to keep timbre warm and non-piercing
		lp_state += lp_alpha * (raw_val - lp_state)
		var sample_val: float = lp_state

		# Smooth raised-cosine fade-out at end to guarantee zero click
		var rem: int = total_samples - 1 - i
		if rem < tail_samples and tail_samples > 1:
			var fade: float = 0.5 * (1.0 - cos(PI * float(rem) / float(tail_samples)))
			sample_val *= fade

		# Soft saturator prevents harsh clipping while preserving warm headroom
		var soft_limited: float = clampf(tanh(sample_val * 1.05) / 1.05, -0.92, 0.92)
		var sample_i16: int = int(round(soft_limited * 32767.0))
		pcm.encode_s16(i * 2, sample_i16)

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = UI_CHIME_SAMPLE_RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.data = pcm
	return wav


func _build_camera_shutter_wav() -> AudioStreamWAV:
	# Gentle two-blade analog film camera shutter (warm band-limited wood/mechanical snap)
	var total_sec: float = 0.145
	var total_samples: int = maxi(64, int(round(total_sec * float(UI_CHIME_SAMPLE_RATE))))
	var pcm: PackedByteArray = PackedByteArray()
	pcm.resize(total_samples * 2)

	var sr_f: float = float(UI_CHIME_SAMPLE_RATE)
	var tail_samples: int = mini(80, int(float(total_samples) * 0.25))
	var lp_alpha: float = 0.65
	var lp_state: float = 0.0

	for i: int in range(total_samples):
		var t: float = float(i) / sr_f
		var raw_val: float = 0.0

		# First blade open click (t = 0.0)
		var dt1: float = t
		var att1: float = 1.0 if dt1 >= 0.0018 else 0.5 * (1.0 - cos(PI * dt1 / 0.0018))
		var body1: float = att1 * exp(-dt1 / 0.011) * sin(TAU * (175.0 + 70.0 * exp(-dt1 / 0.006)) * dt1)
		var snap1_env: float = att1 * exp(-dt1 / 0.0055)
		var snap1: float = snap1_env * (
			0.45 * sin(TAU * 430.0 * dt1)
			+ 0.32 * sin(TAU * 740.0 * dt1 + 0.7)
			+ 0.18 * sin(TAU * 1190.0 * dt1 + 1.4)
			+ 0.09 * sin(TAU * 1620.0 * dt1 + 2.1)
		)
		raw_val += 0.36 * body1 + 0.42 * snap1

		# Second blade close click (t = 0.048s)
		if t >= 0.048:
			var dt2: float = t - 0.048
			var att2: float = 1.0 if dt2 >= 0.002 else 0.5 * (1.0 - cos(PI * dt2 / 0.002))
			var body2: float = att2 * exp(-dt2 / 0.013) * sin(TAU * (210.0 + 55.0 * exp(-dt2 / 0.007)) * dt2)
			var snap2_env: float = att2 * exp(-dt2 / 0.0065)
			var snap2: float = snap2_env * (
				0.42 * sin(TAU * 520.0 * dt2 + 0.4)
				+ 0.28 * sin(TAU * 890.0 * dt2 + 1.1)
				+ 0.14 * sin(TAU * 1380.0 * dt2 + 1.9)
			)
			raw_val += 0.30 * body2 + 0.34 * snap2

		lp_state += lp_alpha * (raw_val - lp_state)
		var sample_val: float = lp_state

		var rem: int = total_samples - 1 - i
		if rem < tail_samples and tail_samples > 1:
			var fade: float = 0.5 * (1.0 - cos(PI * float(rem) / float(tail_samples)))
			sample_val *= fade

		var soft_limited: float = clampf(tanh(sample_val * 1.05) / 1.05, -0.92, 0.92)
		var sample_i16: int = int(round(soft_limited * 32767.0))
		pcm.encode_s16(i * 2, sample_i16)

	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = UI_CHIME_SAMPLE_RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.data = pcm
	return wav
