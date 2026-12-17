extends "res://scripts/AudioManager.gd"
## Shared transport, mute switch and custom track support with the street
## simulator. Mixer trims are separate so a single note never silences a pour.
const C=preload("res://scripts/settlement/Charter.gd")
const REGION:="res://assets/audio/seasons/"
const CONFIG:="user://starhaven_sound.cfg"
const TITLES:={"classroom":"灯下四拍","afterglow":"窗边的余音","tide":"航标以南","chestnut":"栗子熟了","wildflowers":"野花的小径",
	"frost":"霜花落在窗上","lanterns":"沿河点灯","caverns":"地下的回声"}
const SOUNDS:=["echo_do","echo_mi","echo_sol","echo_la","encore","tile_turn","handful","reap","watering","chisel","kiln","carpentry","stamp","journal","crystal","homeward","supper","soil_step"]
const DEFAULT_TRIMS:={"music":.76,"weather":.82,"action":.81,"ui":.76}
const ACTION_GAIN:=.284
var scene_score:=""
var trims:Dictionary=DEFAULT_TRIMS.duplicate()
var effects:Array[AudioStreamPlayer]=[]
var last_at:Dictionary={}
var _mixer_enabled:=false
var preview:=""
var listening:=false
var _backing:=1.
var _memo:=0

func _ready() -> void:
	super()
	for i in 4:
		var player:=AudioStreamPlayer.new()
		player.name="Action"+str(i)
		add_child(player)
		effects.append(player)
	if auto_load_settings and FileAccess.file_exists(CONFIG):read_trims()
	_apply_all_volumes()

func _process(delta:float) -> void:
	super(delta)
	var target:=.118 if listening else 1.
	if not is_equal_approx(_backing,target):
		_backing=move_toward(_backing,target,delta*(3.2 if listening else 1.18))
		_apply_all_volumes()

func stop_all_and_release() -> void:
	for player in effects:
		if is_instance_valid(player):
			player.stop()
			player.stream=null
	super()

static func song(zone:String,hour:float,weather:String,season:int,party:bool,story:Dictionary={}) -> String:
	if story.get("id","")=="outing" and story.get("props",{}).get("who","") in ["hina_dress","kazusa_band"]:return "afterglow"
	if story.get("id","")=="ST10":return "lanterns"
	if not story.is_empty() and story.get("props",{}).get("setting","") in ["parlor","class"]:return "room_cozy"
	if zone in ["club","recital"]:return "classroom"
	if zone=="fairground":return "lanterns"
	if zone=="mine":return "caverns"
	if zone in ["aboard","island","map"] or story.get("id","") in ["ST08","ST09"]:return "tide"
	if zone in ["inside","class","glass"] or story.get("id","") in ["ST06","ST13"]:return "room_cozy"
	if party and hour>=8 and hour<22:return "lanterns"
	if hour>=19.25 or hour<5.75 or weather=="rainy":return ""
	return ["","wildflowers","chestnut","frost"][clampi(season,0,3)]

func select_world(t,area:String,story:Dictionary={},clock:=-1.) -> String:
	_mixer_enabled=t!=null
	listening=area=="recital"
	if not _mixer_enabled:scene_score=""
	else:
		var when:float=t.minute if clock<0 else clock
		scene_score=song(area,when/60.,t.weather,C.season(t.day),not t.tasks.festival.is_empty(),story)
	return scene_score

func resolve_bgm_track(is_district_view:bool,hour_float:float,weather_id:String) -> String:
	if preview in TITLES:return preview
	return scene_score if scene_score!="" else super(is_district_view,hour_float,weather_id)

func preload_track_stream(track_id:String) -> AudioStreamWAV:
	if track_id in TITLES:return load_wav_stream(REGION+track_id+".wav",true)
	return super(track_id)

func get_current_track_display_name() -> String:
	if _current_track_id in TITLES:return TITLES[_current_track_id]
	return super()

func get_ui_chime_stream(kind:String="soft_click") -> AudioStreamWAV:
	if kind in SOUNDS:return load_wav_stream(REGION+kind+".wav",false)
	return super(kind)

func play_ui_chime(kind:String="soft_click") -> void:
	if kind not in SOUNDS:
		super(kind)
		_apply_all_volumes()
		return
	if effects.is_empty() or not is_inside_tree() or _muted or _master_volume*float(trims.action)<=MIN_LINEAR_GAIN or DisplayServer.get_name()=="headless":return
	var at:=Time.get_ticks_msec()
	if at-int(last_at.get(kind,-200))<(32 if kind.begins_with("echo_") else 107):return
	last_at[kind]=at
	var voice:=effects[_memo%effects.size()]
	_memo+=1
	voice.stream=get_ui_chime_stream(kind)
	voice.volume_db=_linear_to_safe_db(_master_volume*ACTION_GAIN*float(trims.action))
	voice.pitch_scale=1.+.039*sin(_memo*1.462) if kind in ["chisel","handful","watering","reap","soil_step"] else 1.
	voice.play()

func _apply_all_volumes() -> void:
	super()
	if not _players_ready:return
	var audible:=not _muted and _master_volume>MIN_LINEAR_GAIN
	if not _mixer_enabled and scene_score=="" and preview=="":
		for player in effects:
			if is_instance_valid(player) and player.playing:player.stop()
		return
	var main:=_master_volume if audible else 0.
	for i in 2:
		var power:=sin(clampf(_bgm_weights[i],0.,1.)*PI*.5)
		_bgm_players[i].volume_db=_linear_to_safe_db(main*power*float(trims.music)*_backing)
	for id:String in _ambient_players:
		_ambient_players[id].volume_db=_linear_to_safe_db(main*float(_ambient_weights.get(id,0.))*float(trims.weather))
	if _ui_chime_player!=null:_ui_chime_player.volume_db=_linear_to_safe_db(main*UI_CHIME_GAIN*float(trims.ui))
	for player in effects:
		if not is_instance_valid(player):continue
		if not audible and player.playing:player.stop()
		player.volume_db=_linear_to_safe_db(main*ACTION_GAIN*float(trims.action))

func set_trim(channel:String,volume:float,store:=true) -> void:
	if channel not in DEFAULT_TRIMS:return
	trims[channel]=clampf(volume,.0,1.)
	_apply_all_volumes()
	if store:save_trims()

func read_trims(path:=CONFIG) -> bool:
	var config:=ConfigFile.new()
	if config.load(path)!=OK:return false
	for category:String in DEFAULT_TRIMS:
		var v=config.get_value("mix",category,DEFAULT_TRIMS[category])
		if v is int or v is float:set_trim(category,float(v),false)
	return true

func save_trims(path:=CONFIG) -> bool:
	var config:=ConfigFile.new()
	for category:String in trims:config.set_value("mix",category,trims[category])
	return config.save(path)==OK
