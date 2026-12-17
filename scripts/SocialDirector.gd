class_name SocialDirector
extends Node

## Lightweight 3D two-resident social micro-theater director.
## Coordinates natural sofa side-by-side chats and floor encounter greetings
## between co-located ChibiAgents driven by LifeSimEngine.

signal social_beat_triggered(id_a: String, id_b: String, kind: String)

const _LifeSimEngine = preload("res://scripts/sim/LifeSimEngine.gd")
const _ResidentState = preload("res://scripts/sim/ResidentLifeState.gd")

const BEAT_COOLDOWN_SEC: float = 38.0
const FLOOR_GREET_MAX_DIST_M: float = 1.75
const MUSIC_LISTEN_MAX_DIST_M: float = 3.0
const SHOP_CHAT_MAX_DIST_M: float = 2.6
const REPLY_DELAY_SEC: float = 1.8
const BEAT_DURATION_SEC: float = 3.6
const SOFA_AFFINITY_GAIN: float = 1.5
const SOFA_SOCIAL_GAIN: float = 6.0
const SOFA_MOOD_GAIN: float = 3.0
const TEA_AFFINITY_GAIN: float = 2.0
const TEA_SOCIAL_GAIN: float = 7.0
const TEA_MOOD_GAIN: float = 4.0
const GREET_AFFINITY_GAIN: float = 1.5
const GREET_SOCIAL_GAIN: float = 5.0
const KNOWN_CHARACTER_TAGS: PackedStringArray = [
	"ako", "hina", "aru", "hoshino", "shiroko",
	"yuuka", "noa", "arisu", "momoi", "midori",
	"mika", "mari", "kazusa", "kisaki",
]
const STREET_FRIEND_NAMES: Dictionary = {
	"ako": {"hina": "委员长"},
	"hina": {"ako": "亚子"},
	"yuuka": {"noa": "诺亚"},
	"noa": {"yuuka": "优香"},
	"hoshino": {"shiroko": "白子"},
	"shiroko": {"hoshino": "星野前辈"},
	"arisu": {"momoi": "桃井", "midori": "小绿"},
	"momoi": {"arisu": "爱丽丝", "midori": "小绿"},
	"midori": {"arisu": "爱丽丝", "momoi": "姐姐"},
	"mika": {"mari": "玛丽", "kazusa": "千纱"},
	"mari": {"mika": "未花同学"},
	"kazusa": {"mika": "未花"},
	"aru": {"kisaki": "妃咲"},
	"kisaki": {"aru": "阿露"},
}
const BUDDY_WALK_REPLIES: Dictionary = {
	"ako": "好的！您慢慢走，我陪着您。",
	"hina": "嗯，今天可以慢慢走。",
	"yuuka": "好，这段时间就留给我们散步吧。",
	"noa": "嗯，这段散步也值得记进笔记里呢。",
	"hoshino": "唔，有你陪着就能慢悠悠地走啦。",
	"shiroko": "嗯。我知道一条安静的路。",
	"arisu": "收到！爱丽丝加入散步小队！",
	"momoi": "走吧走吧！这算是组队任务啦。",
	"midori": "嗯，一起走的话，路再远也不觉得累。",
	"mika": "好呀，跟你一起散步我最喜欢了！",
	"mari": "好呀，这一路一定很愉快。",
	"kazusa": "嗯，路上要是有甜点就更好了。",
	"aru": "当然啦，这次就由我带路！",
	"kisaki": "甚好，且与我缓步同行。",
}

var sim_engine: _LifeSimEngine = null
var room_builder: RoomBuilder = null

var _cooldown_elapsed: float = 0.0
var _active_beat: Dictionary = {}
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	name = "SocialDirector"
	_rng.randomize()


func _exit_tree() -> void:
	_finish_active_beat()


func setup(p_sim_engine: _LifeSimEngine, p_room_builder: RoomBuilder) -> void:
	sim_engine = p_sim_engine
	room_builder = p_room_builder
	_cooldown_elapsed = 0.0
	_finish_active_beat()


func pick_buddy_walk_dialogue(id_a: String, id_b: String, target_space_name: String, weather_id: String, event_title: String = "") -> PackedStringArray:
	var tag_a: String = _character_tag_from_id(id_a)
	var tag_b: String = _character_tag_from_id(id_b)
	var friends: Dictionary = STREET_FRIEND_NAMES.get(tag_a, {})
	var reply: String = str(BUDDY_WALK_REPLIES[tag_b]) if friends.has(tag_b) else "好呀，有你作伴正好呢。"
	var destination: String = target_space_name if not target_space_name.is_empty() else "那边"
	var line: String
	if not event_title.is_empty():
		line = "听说%s的「%s」开始了，一起去看看吧！" % [destination, event_title]
		if weather_id == "rainy":
			reply += "把伞往你那边挪一点。"
		elif weather_id == "sakura":
			reply += "路上还能看看樱花。"
	else:
		match weather_id:
			"rainy":
				line = "小雨挺轻的，撑着伞慢慢走去%s吧。" % destination
			"sakura":
				line = "樱花都飘到路上了，沿着这条路去%s吧！" % destination
			"cloudy":
				line = "云把太阳遮住了，正好凉凉快快走去%s。" % destination
			_:
				line = "阳光刚刚好，一起散步去%s吧！" % destination
	return PackedStringArray([_street_friend_address(tag_a, tag_b) + line, reply])


func pick_street_passing_greeting(id_a: String, id_b: String, weather_id: String) -> PackedStringArray:
	var tag_a: String = _character_tag_from_id(id_a)
	var tag_b: String = _character_tag_from_id(id_b)
	var lines: PackedStringArray
	match weather_id:
		"rainy": lines = PackedStringArray(["小心地滑哦！", "嗯，你也是！"])
		"sakura": lines = PackedStringArray(["樱花开得真好呀！", "对呀，回头见！"])
		"cloudy": lines = PackedStringArray(["今天散步真凉快。", "是呀，回头见！"])
		_: lines = PackedStringArray(["出来散步呀？", "嗯，待会儿见！"])
	lines[0] = _street_friend_address(tag_a, tag_b) + lines[0]
	lines[1] = _street_friend_address(tag_b, tag_a) + lines[1]
	return lines


func _street_friend_address(speaker_tag: String, listener_tag: String) -> String:
	var friends: Dictionary = STREET_FRIEND_NAMES.get(speaker_tag, {})
	return str(friends[listener_tag]) + "，" if friends.has(listener_tag) else ""


func step(real_dt: float, active_agents: Array[ChibiAgent]) -> void:
	if sim_engine == null or not is_finite(real_dt) or real_dt <= 0.0:
		return

	if not _active_beat.is_empty():
		_step_active_beat(real_dt)
		return

	var valid_agents: Array[ChibiAgent] = []
	for ag: ChibiAgent in active_agents:
		if ag != null and is_instance_valid(ag) and ag.is_inside_tree():
			if sim_engine.get_resident(ag.agent_id) != null:
				valid_agents.append(ag)

	if valid_agents.size() < 2:
		return

	_cooldown_elapsed += real_dt
	if _cooldown_elapsed < BEAT_COOLDOWN_SEC:
		return

	for i: int in range(valid_agents.size()):
		for j: int in range(i + 1, valid_agents.size()):
			var ag_a: ChibiAgent = valid_agents[i]
			var ag_b: ChibiAgent = valid_agents[j]
			if _can_tea_chat(ag_a, ag_b, true):
				_start_tea_chat(ag_a, ag_b)
				return
			if _can_sofa_chat(ag_a, ag_b, true):
				_start_sofa_chat(ag_a, ag_b)
				return
			if _try_start_activity_chat(ag_a, ag_b):
				return
			if _can_floor_greet(ag_a, ag_b):
				_start_floor_greet(ag_a, ag_b)
				return


func is_in_social_theater(agent_id: String) -> bool:
	if _active_beat.is_empty() or agent_id.is_empty():
		return false
	return String(_active_beat.get("id_a", "")) == agent_id or String(_active_beat.get("id_b", "")) == agent_id


func cancel_for_agent(agent_id: String) -> void:
	if not is_in_social_theater(agent_id):
		return
	_finish_active_beat()


func trigger_micro_theater_now(agent_a: ChibiAgent, agent_b: ChibiAgent) -> bool:
	if sim_engine == null:
		return false
	if agent_a == null or not is_instance_valid(agent_a):
		return false
	if agent_b == null or not is_instance_valid(agent_b):
		return false
	if agent_a == agent_b or agent_a.agent_id == agent_b.agent_id:
		return false
	if sim_engine.get_resident(agent_a.agent_id) == null or sim_engine.get_resident(agent_b.agent_id) == null:
		return false

	if not _active_beat.is_empty():
		_finish_active_beat()

	if _can_tea_chat(agent_a, agent_b, false):
		_start_tea_chat(agent_a, agent_b)
		return true
	if _can_sofa_chat(agent_a, agent_b, false):
		_start_sofa_chat(agent_a, agent_b)
		return true
	if _try_start_activity_chat(agent_a, agent_b):
		return true
	if _can_floor_greet(agent_a, agent_b):
		_start_floor_greet(agent_a, agent_b)
		return true
	return false


func _can_tea_chat(agent_a: ChibiAgent, agent_b: ChibiAgent, require_quiet: bool) -> bool:
	if agent_a.is_being_held or agent_b.is_being_held:
		return false
	if not agent_a.is_engaged_on_furniture() or not agent_b.is_engaged_on_furniture():
		return false
	if require_quiet and (agent_a._is_transitioning or agent_b._is_transitioning):
		return false
	var state_a: _ResidentState = sim_engine.get_resident(agent_a.agent_id)
	var state_b: _ResidentState = sim_engine.get_resident(agent_b.agent_id)
	if state_a == null or state_b == null or state_a.current_space_id != state_b.current_space_id:
		return false
	var furn_a: InteractableFurniture = agent_a.get_engaged_furniture()
	var furn_b: InteractableFurniture = agent_b.get_engaged_furniture()
	if furn_a == null or furn_b == null:
		return false
	if furn_a.furniture_id != "TeaSet_01" or furn_b.furniture_id != "TeaSet_01":
		return false
	if require_quiet and (_is_agent_speaking(agent_a) or _is_agent_speaking(agent_b)):
		return false
	return true


func _can_sofa_chat(agent_a: ChibiAgent, agent_b: ChibiAgent, require_quiet: bool) -> bool:
	if agent_a.is_being_held or agent_b.is_being_held:
		return false
	if not agent_a.is_engaged_on_furniture() or not agent_b.is_engaged_on_furniture():
		return false
	if require_quiet and (agent_a._is_transitioning or agent_b._is_transitioning):
		return false
	var state_a: _ResidentState = sim_engine.get_resident(agent_a.agent_id)
	var state_b: _ResidentState = sim_engine.get_resident(agent_b.agent_id)
	if state_a == null or state_b == null or state_a.current_space_id != state_b.current_space_id:
		return false
	var furn_a: InteractableFurniture = agent_a.get_engaged_furniture()
	var furn_b: InteractableFurniture = agent_b.get_engaged_furniture()
	if furn_a == null or furn_b == null:
		return false
	if furn_a.furniture_id != "Sofa_01" or furn_b.furniture_id != "Sofa_01":
		return false
	if require_quiet and (_is_agent_speaking(agent_a) or _is_agent_speaking(agent_b)):
		return false
	return true


func _can_floor_greet(agent_a: ChibiAgent, agent_b: ChibiAgent) -> bool:
	if agent_a.is_being_held or agent_b.is_being_held:
		return false
	if agent_a.is_engaged_on_furniture() or agent_b.is_engaged_on_furniture():
		return false
	if agent_a._is_moving or agent_b._is_moving:
		return false
	if agent_a._is_transitioning or agent_b._is_transitioning:
		return false
	if agent_a._floor_landing_active or agent_b._floor_landing_active:
		return false
	if agent_a._interaction_pose_mode == "window_gaze" or agent_b._interaction_pose_mode == "window_gaze":
		return false
	var state_a: _ResidentState = sim_engine.get_resident(agent_a.agent_id)
	var state_b: _ResidentState = sim_engine.get_resident(agent_b.agent_id)
	if state_a == null or state_b == null or state_a.current_space_id != state_b.current_space_id:
		return false
	if state_a.task_phase != "idle" or state_b.task_phase != "idle":
		return false
	if state_a.is_paused or state_b.is_paused:
		return false
	var dx: float = agent_a.global_position.x - agent_b.global_position.x
	var dz: float = agent_a.global_position.z - agent_b.global_position.z
	var horiz_dist: float = sqrt(dx * dx + dz * dz)
	return horiz_dist <= FLOOR_GREET_MAX_DIST_M


func _try_start_activity_chat(agent_a: ChibiAgent, agent_b: ChibiAgent) -> bool:
	for first: ChibiAgent in [agent_a, agent_b]:
		var second: ChibiAgent = agent_b if first == agent_a else agent_a
		if _can_activity_chat(first, second, "music_listen"):
			_start_activity_chat(first, second, "music_listen")
			return true
		if _can_activity_chat(first, second, "shop_browse_chat"):
			_start_activity_chat(first, second, "shop_browse_chat")
			return true
	return false


func _can_activity_chat(agent_a: ChibiAgent, agent_b: ChibiAgent, kind: String, continuing: bool = false) -> bool:
	var st_a: _ResidentState = sim_engine.get_resident(agent_a.agent_id)
	var st_b: _ResidentState = sim_engine.get_resident(agent_b.agent_id)
	if st_a == null or st_b == null or st_a.current_space_id.is_empty() or st_a.current_space_id != st_b.current_space_id:
		return false
	if not _can_take_part_in_activity_chat(agent_a, st_a, continuing):
		return false
	if not _can_take_part_in_activity_chat(agent_b, st_b, continuing and kind == "shop_browse_chat"):
		return false
	if not continuing and (_is_agent_speaking(agent_a) or _is_agent_speaking(agent_b)):
		return false

	var offset: Vector3 = agent_b.global_position - agent_a.global_position
	offset.y = 0.0
	var distance_squared: float = offset.length_squared()
	if kind == "music_listen":
		return (distance_squared <= MUSIC_LISTEN_MAX_DIST_M * MUSIC_LISTEN_MAX_DIST_M
			and _is_idle_on_floor(agent_a, st_a)
			and agent_b.is_engaged_on_furniture() and agent_b._interaction_pose_mode in ["play_piano", "play_guitar"])
	return (distance_squared <= SHOP_CHAT_MAX_DIST_M * SHOP_CHAT_MAX_DIST_M
		and agent_a.is_engaged_on_furniture() and agent_a._interaction_pose_mode in ["browse_shelf", "shop_checkout"]
		and (_is_idle_on_floor(agent_b, st_b)
			or (agent_b.is_engaged_on_furniture() and agent_b._interaction_pose_mode == "browse_shelf")))


func _can_take_part_in_activity_chat(agent: ChibiAgent, state: _ResidentState, owns_social_pause: bool) -> bool:
	return (agent.is_inside_tree() and state.in_room and not state.is_commuting
		and (not state.is_paused or (owns_social_pause and state.pause_reason == "social"))
		and not agent.is_being_held and not agent._is_moving and not agent.is_transitioning())


func _is_idle_on_floor(agent: ChibiAgent, state: _ResidentState) -> bool:
	return (state.task_phase == "idle" and not agent._is_interacting and not agent.is_engaged_on_furniture()
		and absf(agent.global_position.y) <= 0.08)


func _start_activity_chat(agent_a: ChibiAgent, agent_b: ChibiAgent, kind: String) -> void:
	var id_a: String = agent_a.agent_id
	var id_b: String = agent_b.agent_id
	var st_a: _ResidentState = sim_engine.get_resident(id_a)
	var st_b: _ResidentState = sim_engine.get_resident(id_b)
	var listening: bool = kind == "music_listen"
	var line_a: String = "这个刚出炉的草莓可颂超香，要试试看吗？"
	var line_b: String = "哇，我也顺手拿一个吧！"
	var reason: String = "逛店分享推荐"
	if listening:
		var on_bass: bool = agent_b._interaction_pose_mode == "play_guitar"
		line_a = "这段贝斯律动好帅！" if on_bass else "这首钢琴曲真温柔，听着心情都放松了。"
		line_b = "谢啦，下一段是我刚编的节奏。" if on_bass else "谢谢。要是喜欢的话，我再弹一小段。"
		if not on_bass and _character_tag(agent_b) == "hina":
			line_a = "日奈的琴声好温柔，感觉一天的疲惫都消散了……"
		reason = "欣赏现场演奏"
		agent_a._idle_stand_timer = 0.0
		agent_a._has_face_target = false
	elif st_a.current_space_id == "shop_bookshop":
		line_a = "这本新到的插画集有几页特别漂亮，你想翻翻吗？"
		line_b = "好呀，我也想看看里面画了什么！"
	elif agent_a._interaction_pose_mode == "shop_checkout":
		line_a = "这个草莓可颂今天刚到，我拿了一个。要一起结账吗？"

	sim_engine.set_resident_paused(id_a, true, "social")
	if not listening:
		sim_engine.set_resident_paused(id_b, true, "social")

	sim_engine.rel_graph.adjust_affinity(id_a, id_b, 2.0 if listening else 1.5, reason, sim_engine.current_day)
	var clock_str: String = _format_sim_clock()
	st_a.record_event(clock_str, "和%s一起%s" % [st_b.display_name, reason])
	st_b.record_event(clock_str, "和%s一起%s" % [st_a.display_name, reason])
	for state: _ResidentState in [st_a, st_b]:
		state.social += 6.0 if listening else 5.5
		state.mood += 4.5 if listening else 3.0

	_cooldown_elapsed = 0.0
	_active_beat = {
		"kind": kind,
		"agent_a": agent_a,
		"agent_b": agent_b,
		"id_a": id_a,
		"id_b": id_b,
		"elapsed": 0.0,
		"reply_sent": false,
		"line_a": line_a,
		"line_b": line_b,
		"emo_b": "happy",
		"emote_b": "heart" if listening else "note",
		"paused_sim": true,
	}
	agent_a.set_bubble(line_a, "happy")
	if agent_a.emote_fx != null:
		agent_a.emote_fx.show_emote("note" if listening else "twinkle", REPLY_DELAY_SEC)
	social_beat_triggered.emit(id_a, id_b, kind)


func _start_sofa_chat(agent_a: ChibiAgent, agent_b: ChibiAgent) -> void:
	var id_a: String = agent_a.agent_id
	var id_b: String = agent_b.agent_id
	var state_a: _ResidentState = sim_engine.get_resident(id_a)
	var state_b: _ResidentState = sim_engine.get_resident(id_b)
	if state_a == null or state_b == null:
		return

	var affinity: float = sim_engine.rel_graph.get_affinity(id_a, id_b)
	var dialogue: Dictionary = _pick_dialogue("sofa_chat", agent_a, agent_b, affinity)

	var line_a: String = String(dialogue["line_a"])
	var emo_a: String = String(dialogue["emo_a"])
	var emote_a: String = String(dialogue["emote_a"])
	var line_b: String = String(dialogue["line_b"])
	var emo_b: String = String(dialogue["emo_b"])
	var emote_b: String = String(dialogue["emote_b"])

	agent_a.set_bubble(line_a, emo_a)
	if agent_a.emote_fx != null:
		agent_a.emote_fx.show_emote(emote_a, 1.8)

	sim_engine.rel_graph.adjust_affinity(id_a, id_b, SOFA_AFFINITY_GAIN, "沙发共处闲聊", sim_engine.current_day)
	state_a.social += SOFA_SOCIAL_GAIN
	state_a.mood += SOFA_MOOD_GAIN
	state_b.social += SOFA_SOCIAL_GAIN
	state_b.mood += SOFA_MOOD_GAIN

	var clock_str: String = _format_sim_clock()
	state_a.record_event(clock_str, "和%s在沙发上聊了一会儿" % state_b.display_name)
	state_b.record_event(clock_str, "和%s在沙发上聊了一会儿" % state_a.display_name)

	_cooldown_elapsed = 0.0
	_active_beat = {
		"kind": "sofa_chat",
		"agent_a": agent_a,
		"agent_b": agent_b,
		"id_a": id_a,
		"id_b": id_b,
		"elapsed": 0.0,
		"reply_delay": REPLY_DELAY_SEC,
		"duration": BEAT_DURATION_SEC,
		"reply_sent": false,
		"line_b": line_b,
		"emo_b": emo_b,
		"emote_b": emote_b,
		"paused_sim": false,
		"yaw_a": agent_a.rotation.y,
		"yaw_b": agent_b.rotation.y,
	}
	social_beat_triggered.emit(id_a, id_b, "sofa_chat")


func _start_tea_chat(agent_a: ChibiAgent, agent_b: ChibiAgent) -> void:
	var id_a: String = agent_a.agent_id
	var id_b: String = agent_b.agent_id
	var state_a: _ResidentState = sim_engine.get_resident(id_a)
	var state_b: _ResidentState = sim_engine.get_resident(id_b)
	if state_a == null or state_b == null:
		return

	var affinity: float = sim_engine.rel_graph.get_affinity(id_a, id_b)
	var dialogue: Dictionary = _pick_dialogue("tea_chat", agent_a, agent_b, affinity)

	var line_a: String = String(dialogue["line_a"])
	var emo_a: String = String(dialogue["emo_a"])
	var emote_a: String = String(dialogue["emote_a"])
	var line_b: String = String(dialogue["line_b"])
	var emo_b: String = String(dialogue["emo_b"])
	var emote_b: String = String(dialogue["emote_b"])

	agent_a.set_bubble(line_a, emo_a)
	if agent_a.emote_fx != null:
		agent_a.emote_fx.show_emote(emote_a, 1.8)

	sim_engine.rel_graph.adjust_affinity(id_a, id_b, TEA_AFFINITY_GAIN, "下午茶共处闲聊", sim_engine.current_day)
	state_a.social += TEA_SOCIAL_GAIN
	state_a.mood += TEA_MOOD_GAIN
	state_b.social += TEA_SOCIAL_GAIN
	state_b.mood += TEA_MOOD_GAIN

	var clock_str: String = _format_sim_clock()
	state_a.record_event(clock_str, "和%s一起享用了下午茶" % state_b.display_name)
	state_b.record_event(clock_str, "和%s一起享用了下午茶" % state_a.display_name)

	_cooldown_elapsed = 0.0
	_active_beat = {
		"kind": "tea_chat",
		"agent_a": agent_a,
		"agent_b": agent_b,
		"id_a": id_a,
		"id_b": id_b,
		"elapsed": 0.0,
		"reply_delay": REPLY_DELAY_SEC,
		"duration": BEAT_DURATION_SEC,
		"reply_sent": false,
		"line_b": line_b,
		"emo_b": emo_b,
		"emote_b": emote_b,
		"paused_sim": false,
		"yaw_a": agent_a.rotation.y,
		"yaw_b": agent_b.rotation.y,
	}
	social_beat_triggered.emit(id_a, id_b, "tea_chat")


func _start_floor_greet(agent_a: ChibiAgent, agent_b: ChibiAgent) -> void:
	var id_a: String = agent_a.agent_id
	var id_b: String = agent_b.agent_id
	var state_a: _ResidentState = sim_engine.get_resident(id_a)
	var state_b: _ResidentState = sim_engine.get_resident(id_b)
	if state_a == null or state_b == null:
		return

	var affinity: float = sim_engine.rel_graph.get_affinity(id_a, id_b)
	var dialogue: Dictionary = _pick_dialogue("floor_greet", agent_a, agent_b, affinity)

	var line_a: String = String(dialogue["line_a"])
	var emo_a: String = String(dialogue["emo_a"])
	var emote_a: String = String(dialogue["emote_a"])
	var line_b: String = String(dialogue["line_b"])
	var emo_b: String = String(dialogue["emo_b"])
	var emote_b: String = String(dialogue["emote_b"])

	sim_engine.set_resident_paused(id_a, true, "social")
	sim_engine.set_resident_paused(id_b, true, "social")

	var ab: Vector3 = agent_b.global_position - agent_a.global_position
	ab.y = 0.0
	var yaw_a: float = agent_a.rotation.y
	var yaw_b: float = agent_b.rotation.y
	if ab.length_squared() > 0.0004:
		yaw_a = atan2(ab.x, ab.z)
		yaw_b = atan2(-ab.x, -ab.z)
		agent_a.rotation.y = lerp_angle(agent_a.rotation.y, yaw_a, 0.35)
		agent_b.rotation.y = lerp_angle(agent_b.rotation.y, yaw_b, 0.35)

	agent_a._idle_stand_timer = 0.0
	agent_b._idle_stand_timer = 0.0
	agent_a._has_face_target = false
	agent_b._has_face_target = false
	agent_a.play_oneshot_anim("greet", "react", false)
	agent_b.play_oneshot_anim("greet", "react", false)

	agent_a.set_bubble(line_a, emo_a)
	if agent_a.emote_fx != null:
		agent_a.emote_fx.show_emote(emote_a, 1.8)

	sim_engine.rel_graph.adjust_affinity(id_a, id_b, GREET_AFFINITY_GAIN, "房间偶遇寒暄", sim_engine.current_day)
	state_a.social += GREET_SOCIAL_GAIN
	state_b.social += GREET_SOCIAL_GAIN

	var clock_str: String = _format_sim_clock()
	state_a.record_event(clock_str, "在房间里和%s打了招呼" % state_b.display_name)
	state_b.record_event(clock_str, "在房间里和%s打了招呼" % state_a.display_name)

	_cooldown_elapsed = 0.0
	_active_beat = {
		"kind": "floor_greet",
		"agent_a": agent_a,
		"agent_b": agent_b,
		"id_a": id_a,
		"id_b": id_b,
		"elapsed": 0.0,
		"reply_delay": REPLY_DELAY_SEC,
		"duration": BEAT_DURATION_SEC,
		"reply_sent": false,
		"line_b": line_b,
		"emo_b": emo_b,
		"emote_b": emote_b,
		"paused_sim": true,
		"yaw_a": yaw_a,
		"yaw_b": yaw_b,
	}
	social_beat_triggered.emit(id_a, id_b, "floor_greet")


func _step_active_beat(real_dt: float) -> void:
	if not is_instance_valid(_active_beat.get("agent_a")) or not is_instance_valid(_active_beat.get("agent_b")):
		_finish_active_beat()
		return
	var ag_a: ChibiAgent = _active_beat.get("agent_a") as ChibiAgent
	var ag_b: ChibiAgent = _active_beat.get("agent_b") as ChibiAgent
	var kind: String = String(_active_beat.get("kind", ""))

	var st_a: _ResidentState = sim_engine.get_resident(ag_a.agent_id)
	var st_b: _ResidentState = sim_engine.get_resident(ag_b.agent_id)
	if st_a == null or st_b == null:
		_finish_active_beat()
		return
	if ag_a.is_being_held or ag_b.is_being_held:
		_finish_active_beat()
		return
	if kind == "sofa_chat":
		var fa: InteractableFurniture = ag_a.get_engaged_furniture()
		var fb: InteractableFurniture = ag_b.get_engaged_furniture()
		if fa == null or fb == null or fa.furniture_id != "Sofa_01" or fb.furniture_id != "Sofa_01":
			_finish_active_beat()
			return
	elif kind == "tea_chat":
		var fa_tea: InteractableFurniture = ag_a.get_engaged_furniture()
		var fb_tea: InteractableFurniture = ag_b.get_engaged_furniture()
		if fa_tea == null or fb_tea == null or fa_tea.furniture_id != "TeaSet_01" or fb_tea.furniture_id != "TeaSet_01":
			_finish_active_beat()
			return
	elif kind == "floor_greet":
		if st_a.task_phase != "idle" or st_b.task_phase != "idle":
			_finish_active_beat()
			return
		if ag_a._is_moving or ag_b._is_moving or ag_a.is_engaged_on_furniture() or ag_b.is_engaged_on_furniture():
			_finish_active_beat()
			return
		var yaw_a: float = float(_active_beat.get("yaw_a", ag_a.rotation.y))
		var yaw_b: float = float(_active_beat.get("yaw_b", ag_b.rotation.y))
		var turn_w: float = clampf(real_dt * 8.5, 0.0, 1.0)
		ag_a.rotation.y = lerp_angle(ag_a.rotation.y, yaw_a, turn_w)
		ag_b.rotation.y = lerp_angle(ag_b.rotation.y, yaw_b, turn_w)
		ag_a._idle_stand_timer = 0.0
		ag_b._idle_stand_timer = 0.0
	elif kind == "music_listen" or kind == "shop_browse_chat":
		if not _can_activity_chat(ag_a, ag_b, kind, true):
			_finish_active_beat()
			return
		if kind == "music_listen":
			var offset: Vector3 = ag_b.global_position - ag_a.global_position
			offset.y = 0.0
			if offset.length_squared() > 0.0004:
				var yaw: float = atan2(offset.x, offset.z)
				ag_a.rotation.y = lerp_angle(ag_a.rotation.y, yaw, clampf(real_dt * 8.5, 0.0, 1.0))
			ag_a._idle_stand_timer = 0.0

	var elapsed: float = float(_active_beat.get("elapsed", 0.0)) + real_dt
	_active_beat["elapsed"] = elapsed

	var reply_sent: bool = bool(_active_beat.get("reply_sent", false))
	var reply_delay: float = float(_active_beat.get("reply_delay", REPLY_DELAY_SEC))
	if not reply_sent and elapsed >= reply_delay:
		_active_beat["reply_sent"] = true
		var line_b: String = String(_active_beat.get("line_b", ""))
		var emo_b: String = String(_active_beat.get("emo_b", "happy"))
		var emote_b: String = String(_active_beat.get("emote_b", "twinkle"))
		ag_b.set_bubble(line_b, emo_b)
		if ag_b.emote_fx != null:
			ag_b.emote_fx.show_emote(emote_b, 1.8)

	var duration: float = float(_active_beat.get("duration", BEAT_DURATION_SEC))
	if elapsed >= duration:
		_finish_active_beat()


func _finish_active_beat() -> void:
	if _active_beat.is_empty():
		return
	var paused_sim: bool = bool(_active_beat.get("paused_sim", false))
	var id_a: String = String(_active_beat.get("id_a", ""))
	var id_b: String = String(_active_beat.get("id_b", ""))
	var kind: String = String(_active_beat.get("kind", ""))
	var finished: Dictionary = _active_beat
	_active_beat = {}

	if paused_sim and sim_engine != null:
		_release_social_pause(id_a)
		if kind != "music_listen":
			_release_social_pause(id_b)
	if kind == "music_listen" or kind == "shop_browse_chat":
		_clear_activity_bubble(finished.get("agent_a"), str(finished["line_a"]))
		if bool(finished["reply_sent"]):
			_clear_activity_bubble(finished.get("agent_b"), str(finished["line_b"]))


func _clear_activity_bubble(actor: Variant, line: String) -> void:
	if not is_instance_valid(actor):
		return
	var agent: ChibiAgent = actor as ChibiAgent
	if agent.is_inside_tree() and agent.get_bubble_text() == line:
		if agent.face_ctrl != null:
			agent.face_ctrl.stop_speaking()
		agent.set_bubble("")


func _release_social_pause(agent_id: String) -> void:
	if agent_id.is_empty() or sim_engine == null:
		return
	var st: _ResidentState = sim_engine.get_resident(agent_id)
	if st != null and st.is_paused and st.pause_reason == "social":
		sim_engine.set_resident_paused(agent_id, false)


func _is_agent_speaking(agent: ChibiAgent) -> bool:
	return agent != null and is_instance_valid(agent) and agent.face_ctrl != null and agent.face_ctrl.is_speaking


func _format_sim_clock() -> String:
	if sim_engine == null:
		return "08:00"
	var minute: int = clampi(floori(sim_engine.game_minutes), 0, 1439)
	return "%02d:%02d" % [floori(float(minute) / 60.0), minute % 60]


func _character_tag(agent: ChibiAgent) -> String:
	var cid: String = ""
	if agent.character_profile != null:
		cid = agent.character_profile.character_id
	else:
		cid = agent.agent_id
	return _character_tag_from_id(cid)


func _character_tag_from_id(character_id: String) -> String:
	var base: String = character_id.to_lower().strip_edges().get_slice("_", 0)
	if KNOWN_CHARACTER_TAGS.has(base):
		return base
	return "generic"


func _pick_dialogue(kind: String, agent_a: ChibiAgent, agent_b: ChibiAgent, affinity: float) -> Dictionary:
	var tag_a: String = _character_tag(agent_a)
	var tag_b: String = _character_tag(agent_b)
	var warm: bool = affinity >= 50.0
	var neutral: bool = affinity >= 15.0 and not warm

	var candidates: Array[Dictionary] = _pick_pair_specific_dialogues(kind, tag_a, tag_b, warm)
	if candidates.is_empty():
		candidates = _pick_generic_dialogues(kind, warm, neutral)

	var pick_idx: int = _rng.randi_range(0, candidates.size() - 1)
	return candidates[pick_idx]


func _pick_pair_specific_dialogues(kind: String, tag_a: String, tag_b: String, warm: bool) -> Array[Dictionary]:
	# 1. Gehenna Prefect Team: Ako <-> Hina (all original lines preserved + tea_chat)
	if tag_a == "ako" and tag_b == "hina":
		if kind == "sofa_chat":
			if warm:
				return [
					{"line_a": "委员长，红茶还温着，趁现在安心靠一会儿吧。", "emo_a": "happy", "emote_a": "note",
					"line_b": "嗯……有亚子在旁边，总觉得连呼吸都轻松了。", "emo_b": "happy", "emote_b": "heart"},
					{"line_a": "今天的日程已经替您压到最少了，请别再惦记文件啦。", "emo_a": "normal", "emote_a": "twinkle",
					"line_b": "谢谢你，亚子……你也别一直紧绷着，靠过来休息吧。", "emo_b": "happy", "emote_b": "heart"},
				]
			return [
				{"line_a": "委员长，这边的靠垫挺软的，稍微歇歇吧。", "emo_a": "normal", "emote_a": "note",
				"line_b": "嗯，谢谢，这里确实很安静。", "emo_b": "normal", "emote_b": "twinkle"},
			]
		elif kind == "tea_chat":
			return [
				{"line_a": "委员长，这壶伯爵红茶是我按您喜欢的温度现泡的，请趁热尝尝！", "emo_a": "happy", "emote_a": "twinkle",
				"line_b": "嗯……茶香很柔和，亚子也别光顾着倒茶，一起坐下来吃块茶点吧。", "emo_b": "happy", "emote_b": "heart"},
				{"line_a": "难得有完整的下午茶休整时段，风纪委员会的杂务我全都挡在门外了！", "emo_a": "happy", "emote_a": "heart",
				"line_b": "辛苦你了，亚子……和你一起喝茶的时候，确实最让人安心。", "emo_b": "happy", "emote_b": "twinkle"},
			]
		else:
			if warm:
				return [
					{"line_a": "委员长！您脸色看起来精神多了，一会儿要不要吃点甜点？", "emo_a": "happy", "emote_a": "twinkle",
					"line_b": "嗯……只要亚子别太忙前忙后，我陪你一起吃一点吧。", "emo_b": "happy", "emote_b": "heart"},
					{"line_a": "委员长，如果有需要整理的东西交给我来就好！", "emo_a": "happy", "emote_a": "note",
					"line_b": "……今天是休息时间哦，亚子。我们都慢下来一点吧。", "emo_b": "happy", "emote_b": "heart"},
				]
			return [
				{"line_a": "委员长，房间里还习惯吗？", "emo_a": "normal", "emote_a": "note",
				"line_b": "嗯，布置得很整洁，辛苦你了。", "emo_b": "normal", "emote_b": "twinkle"},
			]
	elif tag_a == "hina" and tag_b == "ako":
		if kind == "sofa_chat":
			if warm:
				return [
					{"line_a": "……亚子，下午的阳光照在沙发上好暖和呢。", "emo_a": "happy", "emote_a": "note",
					"line_b": "能看到委员长这么放松，我提前收拾好房间就太值得了！", "emo_b": "happy", "emote_b": "heart"},
					{"line_a": "今天难得不用赶去开会，就这样发会儿呆真好……", "emo_a": "happy", "emote_a": "twinkle",
					"line_b": "是的！需要续茶或拿布丁的话，请随时吩咐我哦！", "emo_b": "happy", "emote_b": "heart"},
				]
			return [
				{"line_a": "……这里的沙发坐着很舒服呢。", "emo_a": "normal", "emote_a": "note",
				"line_b": "委员长喜欢的话，随时可以多坐一会儿。", "emo_b": "normal", "emote_b": "twinkle"},
			]
		elif kind == "tea_chat":
			return [
				{"line_a": "……亚子，这块司康烤得正好，你也尝尝看吧。", "emo_a": "happy", "emote_a": "twinkle",
				"line_b": "欸、委员长亲手递过来的？！那我可要怀着感激细细品尝了！", "emo_b": "happy", "emote_b": "heart"},
			]
		else:
			if warm:
				return [
					{"line_a": "亚子，刚才在忙什么呢？别又偷偷给自己加工作哦。", "emo_a": "normal", "emote_a": "note",
					"line_b": "咳、我只是在核对清单……不过既然委员长这么说，我这就休息！", "emo_b": "happy", "emote_b": "heart"},
				]
			return [
				{"line_a": "……亚子，今天节奏还算轻松吗？", "emo_a": "normal", "emote_a": "note",
				"line_b": "是的，一切都在计划之内。", "emo_b": "normal", "emote_b": "twinkle"},
			]

	# 2. Millennium Seminar: Yuuka <-> Noa
	if tag_a == "yuuka" and tag_b == "noa":
		if kind == "tea_chat":
			return [
				{"line_a": "诺亚，这桌茶点虽然超出了本月杂费预算一点……但香气确实很棒呢。", "emo_a": "happy", "emote_a": "twinkle",
				"line_b": "呵呵，「优香对这份甜点赞不绝口」——已经工整地记进我的手账里了哦。", "emo_b": "happy", "emote_b": "heart"},
			]
		elif kind == "sofa_chat":
			return [
				{"line_a": "诺亚，别光顾着记手账啦，你也该按作息表好好休息十五分钟才对！", "emo_a": "normal", "emote_a": "note",
				"line_b": "呵呵，听到会计大人这么操心，那我就乖乖靠在优香旁边小憩一会儿吧。", "emo_b": "happy", "emote_b": "heart"},
			]
		return [
			{"line_a": "诺亚！今晚绝对不准再陪着熬夜写纪要了，计算结果显示睡眠不足会拉低效率的！", "emo_a": "normal", "emote_a": "exclaim",
			"line_b": "呵呵，嘴上说着计算结果，其实只是担心我累着了吧？我都记下来咯，优香。", "emo_b": "happy", "emote_b": "heart"},
			{"line_a": "真是的，你又在笑眯眯地把我的唠叨写进手账本了吧？快收起来啦！", "emo_a": "shy", "emote_a": "shy",
			"line_b": "哎呀，这么可爱的瞬间如果不及时存档，身为书记可是会失职的呢~", "emo_b": "happy", "emote_b": "twinkle"},
		]
	elif tag_a == "noa" and tag_b == "yuuka":
		if kind == "tea_chat":
			return [
				{"line_a": "优香，我替你挑了一杯微甜的热红茶，核对完账本正好润润嗓子哦。", "emo_a": "happy", "emote_a": "heart",
				"line_b": "唔……每次都被你先一步看穿心思，真是败给你了。谢谢你，诺亚。", "emo_b": "shy", "emote_b": "twinkle"},
			]
		elif kind == "sofa_chat":
			return [
				{"line_a": "呵呵，优香换上睡衣靠在沙发上的样子，比在研讨会开会时柔和多了呢。", "emo_a": "happy", "emote_a": "twinkle",
				"line_b": "等、等一下！这种记录绝对不准留档，明天我要亲自检查你的手账！", "emo_b": "shy", "emote_b": "heart"},
			]
		return [
			{"line_a": "优香，刚才你皱着眉头心算作息表的样子，我已经原原本本记进手账了哦。", "emo_a": "happy", "emote_a": "twinkle",
			"line_b": "喂！我只是在提醒大家按时休息而已，才不是爱唠叨的管家婆啦！", "emo_b": "shy", "emote_b": "heart"},
		]

	# 3. Millennium Game Development Department: Arisu <-> Momoi / Midori & Momoi <-> Midori
	if tag_a == "arisu" and tag_b == "momoi":
		if kind == "tea_chat":
			return [
				{"line_a": "邦邦卡邦！桃井，这份三层茶点简直像满血复活的豪华补给宝箱！", "emo_a": "happy", "emote_a": "twinkle",
				"line_b": "哈哈没错！吃饱喝足后我们再去街机台把隐藏 Boss 一口气刷通关吧！", "emo_b": "happy", "emote_b": "heart"},
			]
		elif kind == "sofa_chat":
			return [
				{"line_a": "桃井，爱丽丝刚刚想到一个超酷的复古像素关卡点子，快听我讲！", "emo_a": "happy", "emote_a": "twinkle",
				"line_b": "噢噢！我也正缺新剧本灵感呢，等会儿一起记进游戏企划书里吧！", "emo_b": "happy", "emote_b": "note"},
			]
		return [
			{"line_a": "邦邦卡邦！桃井，勇者小队集结完毕，随时可以出击新副本啦！", "emo_a": "happy", "emote_a": "twinkle",
			"line_b": "干劲满满嘛爱丽丝！待会儿先去街机台练练手感，今天一定要刷新连胜纪录！", "emo_b": "happy", "emote_b": "heart"},
		]
	elif tag_a == "momoi" and tag_b == "arisu":
		if kind == "tea_chat":
			return [
				{"line_a": "爱丽丝快尝尝这块小饼干！一边喝茶一边聊新作剧情也太享受了吧~", "emo_a": "happy", "emote_a": "heart",
				"line_b": "唔姆！爱丽丝的魔力槽与灵感值同时上限突破了，邦邦卡邦！", "emo_b": "happy", "emote_b": "twinkle"},
			]
		elif kind == "sofa_chat":
			return [
				{"line_a": "爱丽丝，等会儿要不要组队再刷一次那个超难的复古街机隐藏关？", "emo_a": "happy", "emote_a": "note",
				"line_b": "当然愿意！只要和桃井联机协作，任何强敌都能轻松击破！", "emo_b": "happy", "emote_b": "heart"},
			]
		return [
			{"line_a": "爱丽丝！我刚冒出一个超燃的复古 RPG 结局点子，你当主角一定帅呆了！", "emo_a": "happy", "emote_a": "twinkle",
			"line_b": "哇啊！勇者爱丽丝已经准备好迎接新剧情挑战啦，请立刻下达指令！", "emo_b": "happy", "emote_b": "heart"},
		]
	elif tag_a == "arisu" and tag_b == "midori":
		if kind == "tea_chat":
			return [
				{"line_a": "绿，这杯温热红茶配上精致茶点，像极了主城旅馆的治愈剧情呢！", "emo_a": "happy", "emote_a": "twinkle",
				"line_b": "呵呵，爱丽丝喜欢就好。我还把茶桌的柔和配色记进草图参考里了呢。", "emo_b": "happy", "emote_b": "heart"},
			]
		elif kind == "sofa_chat":
			return [
				{"line_a": "绿画的新角色立绘闪闪发光，爱丽丝觉得魅力值绝对满级！", "emo_a": "happy", "emote_a": "twinkle",
				"line_b": "谢谢你爱丽丝……被你这么认真地夸奖，我又有动力细化背景像素啦。", "emo_b": "happy", "emote_b": "heart"},
			]
		return [
			{"line_a": "邦邦卡邦！绿，今天的复古街机配色测试需要勇者爱丽丝试玩吗？", "emo_a": "happy", "emote_a": "twinkle",
			"line_b": "嗯，正好想请你帮忙看看新关卡的手感呢，待会儿一起去试一局吧。", "emo_b": "happy", "emote_b": "heart"},
		]
	elif tag_a == "midori" and tag_b == "arisu":
		if kind == "tea_chat":
			return [
				{"line_a": "爱丽丝，慢点喝茶小心烫口哦，这块草莓茶点也分你一半。", "emo_a": "happy", "emote_a": "heart",
				"line_b": "叮咚！收到来自绿的温柔回复道具，爱丽丝感到无比幸福！", "emo_b": "happy", "emote_b": "twinkle"},
			]
		elif kind == "sofa_chat":
			return [
				{"line_a": "爱丽丝，刚才联机刷副本的时候，你的连招配合真的好默契呢。", "emo_a": "happy", "emote_a": "note",
				"line_b": "嘿嘿！因为绿的支援总是恰到好处，这就是游戏开发部的羁绊之力！", "emo_b": "happy", "emote_b": "heart"},
			]
		return [
			{"line_a": "爱丽丝，我刚画完几张复古街机风格的 Boss 草图，待会儿给你看看吧？", "emo_a": "happy", "emote_a": "note",
			"line_b": "哇啊！爱丽丝最期待绿的新原画了，感觉灵感经验值直线上升！", "emo_b": "happy", "emote_b": "twinkle"},
		]
	elif tag_a == "momoi" and tag_b == "midori":
		if kind == "tea_chat":
			return [
				{"line_a": "绿快看！这桌下午茶的甜点全都是双人份，一边吃一边聊新企划吧！", "emo_a": "happy", "emote_a": "twinkle",
				"line_b": "好呀姐姐，不过可别把点心碎屑掉在画稿上哦~", "emo_b": "happy", "emote_b": "heart"},
			]
		elif kind == "sofa_chat":
			return [
				{"line_a": "绿，我刚才想到一个超复古的街机像素反转桥段，你一定要听！", "emo_a": "happy", "emote_a": "note",
				"line_b": "嗯嗯我在听呢，不过这次姐姐可别又把通关难度调得太离谱了哦。", "emo_b": "happy", "emote_b": "heart"},
			]
		return [
			{"line_a": "绿！等会儿别只顾着画草图啦，陪我去双人联机刷一把新关卡嘛！", "emo_a": "happy", "emote_a": "twinkle",
			"line_b": "真拿姐姐没办法……好啦，画完这一笔我就陪你一起组队去！", "emo_b": "happy", "emote_b": "heart"},
		]
	elif tag_a == "midori" and tag_b == "momoi":
		if kind == "tea_chat":
			return [
				{"line_a": "姐姐，先停下手柄喝口热红茶歇歇吧，我给你留了最甜的那块小蛋糕。", "emo_a": "happy", "emote_a": "heart",
				"line_b": "哇啊不愧是绿！等下通关了我就把最高分纪录冠上我们俩的名字！", "emo_b": "happy", "emote_b": "twinkle"},
			]
		elif kind == "sofa_chat":
			return [
				{"line_a": "姐姐，新作第二关的街机特效草图我已经调好了，一会儿一起确认下吧。", "emo_a": "normal", "emote_a": "note",
				"line_b": "噢噢太棒了！绿的原画配上我的天才剧本，这次肯定稳拿满分评价！", "emo_b": "happy", "emote_b": "twinkle"},
			]
		return [
			{"line_a": "姐姐，你的零食袋是不是又忘收啦？待会儿被优香看见又要挨说咯。", "emo_a": "normal", "emote_a": "sweat",
			"line_b": "呜哇差点忘了！绿快帮我一起藏一下，然后咱们去打两局街机压压惊！", "emo_b": "surprised", "emote_b": "note"},
		]

	# 4. Abydos Countermeasures Committee: Hoshino <-> Shiroko
	if tag_a == "hoshino" and tag_b == "shiroko":
		if kind == "tea_chat":
			return [
				{"line_a": "呜嘿~ 白子刚骑完车回来，快来跟大叔一起喝杯茶吃块点心补补体力呀。", "emo_a": "happy", "emote_a": "heart",
				"line_b": "嗯，糖分和水分都很及时。……前辈今天气色不错。", "emo_b": "happy", "emote_b": "twinkle"},
			]
		elif kind == "sofa_chat":
			return [
				{"line_a": "呜嘿……窗边太阳晒得好暖和，大叔我眼皮都要打架了呢……", "emo_a": "lazy", "emote_a": "note",
				"line_b": "嗯，前辈如果想睡午觉，我帮你在旁边看着时间，不会让你睡过头的。", "emo_b": "happy", "emote_b": "heart"},
			]
		return [
			{"line_a": "呜嘿~ 白子今天晨跑骑行了多少公里呀？大叔我光听着就已经想午睡咯。", "emo_a": "happy", "emote_a": "note",
			"line_b": "嗯，三十公里热身。前辈偶尔也该晒完太阳稍微活动一下筋骨。", "emo_b": "normal", "emote_b": "twinkle"},
		]
	elif tag_a == "shiroko" and tag_b == "hoshino":
		if kind == "tea_chat":
			return [
				{"line_a": "嗯，前辈，红茶泡好了。刚拉练回来，正好一起补充点能量。", "emo_a": "happy", "emote_a": "twinkle",
				"line_b": "呜嘿~ 白子真贴心呀，喝完这杯咱们就在阳光下懒洋洋地歇会儿吧~", "emo_b": "happy", "emote_b": "heart"},
			]
		elif kind == "sofa_chat":
			return [
				{"line_a": "嗯，今天的风很适合骑行……不过和前辈一起在沙发上晒太阳也不错。", "emo_a": "happy", "emote_a": "twinkle",
				"line_b": "呜嘿嘿~ 终于连最勤快的白子也被午后阳光收服啦。", "emo_b": "happy", "emote_b": "heart"},
			]
		return [
			{"line_a": "嗯，前辈，我刚晨跑完回来。要不要一起拉伸一下再吃点心？", "emo_a": "normal", "emote_a": "note",
			"line_b": "呜嘿……拉伸就免啦，大叔我负责替白子把午睡和布丁那份一起享用了哦~", "emo_b": "happy", "emote_b": "heart"},
		]

	# 5. Gehenna Contrast: Hina <-> Aru
	if tag_a == "hina" and tag_b == "aru":
		if kind == "tea_chat":
			return [
				{"line_a": "……阿露，不用那么僵硬地端着茶杯。今天不是风纪巡查，放松喝茶就好。", "emo_a": "normal", "emote_a": "twinkle",
				"line_b": "呜、呜哇——咳咳！哼哼，本、本小姐怎么可能紧张呢，只是在品鉴茶香罢了！", "emo_b": "surprised", "emote_b": "heart"},
			]
		elif kind == "sofa_chat":
			return [
				{"line_a": "……便利屋68最近还算安分呢，难得能在沙发上这样安静地坐一会儿。", "emo_a": "normal", "emote_a": "note",
				"line_b": "哼、哼哼！当然，冷酷社长也是懂得优雅劳逸结合的……（好、好有压迫感！）", "emo_b": "surprised", "emote_b": "sweat"},
			]
		return [
			{"line_a": "……阿露？你的手在抖哦。这里没有通缉令，不用摆出那么紧张的架势。", "emo_a": "normal", "emote_a": "note",
			"line_b": "咿呀——！咳、哼哼！见到风纪委员长保持警觉可是法外狂徒的基本礼仪啦！", "emo_b": "panic", "emote_b": "sweat"},
		]
	elif tag_a == "aru" and tag_b == "hina":
		if kind == "tea_chat":
			return [
				{"line_a": "哼、哼哼！即便与风纪委员长同桌品茶，便利屋社长也绝不会露怯……茶匙别抖啊！", "emo_a": "surprised", "emote_a": "twinkle",
				"line_b": "……嗯，你礼服选得很好看。慢点喝，别被红茶呛到了，阿露。", "emo_b": "happy", "emote_b": "heart"},
			]
		elif kind == "sofa_chat":
			return [
				{"line_a": "咳咳！日奈委员长，既然在休假，本小姐就破例允许你共享这张沙发吧！", "emo_a": "surprised", "emote_a": "sweat",
				"line_b": "……谢谢。难得看你这么认真地维持社长气场，稍微靠着歇会儿吧。", "emo_b": "happy", "emote_b": "twinkle"},
			]
		return [
			{"line_a": "呜哇是风纪委员长——！咳、哼哼！今天我只是优雅地路过，绝对没干坏事哦！", "emo_a": "panic", "emote_a": "exclaim",
			"line_b": "……我知道。你平时其实挺照顾部下的，别太紧绷了，阿露。", "emo_b": "happy", "emote_b": "twinkle"},
		]

	# 6. Trinity Tea & Sweets Trio: Mika <-> Mari / Kazusa, Mari <-> Kazusa
	if tag_a == "mika" and tag_b == "mari":
		if kind == "tea_chat":
			return [
				{"line_a": "呀呼☆ 玛丽，快尝尝这层限定瑞士蛋糕卷，配上大吉岭红茶超治愈的！", "emo_a": "happy", "emote_a": "heart",
				"line_b": "嗯，甜而不腻呢……能和未花一起安静地享茶，心里好温暖呀。", "emo_b": "happy", "emote_b": "twinkle"},
			]
		elif kind == "sofa_chat":
			return [
				{"line_a": "玛丽今天看起来也闪闪发光呢☆ 一会儿要不要一起去摆开下午茶呀？", "emo_a": "happy", "emote_a": "twinkle",
				"line_b": "好呀，能和未花分享点心和悄悄话，是今天最幸福的事呢。", "emo_b": "happy", "emote_b": "heart"},
			]
		return [
			{"line_a": "呀呼~ 玛丽！我带了超松软的限定蛋糕卷，待会儿一定要一起吃哦☆", "emo_a": "happy", "emote_a": "twinkle",
			"line_b": "谢谢未花总是想着我呢，我这就去泡一壶清香的花草茶配着喝吧。", "emo_b": "happy", "emote_b": "heart"},
		]
	elif tag_a == "mari" and tag_b == "mika":
		if kind == "tea_chat":
			return [
				{"line_a": "未花，我刚沏好香气柔和的午后红茶，配着你喜欢的蛋糕卷正好哦。", "emo_a": "happy", "emote_a": "heart",
				"line_b": "哇啊☆ 玛丽泡的茶果然最好喝了，感觉整个人都变得暖融融的呢~", "emo_b": "happy", "emote_b": "twinkle"},
			]
		elif kind == "sofa_chat":
			return [
				{"line_a": "未花，今天在屋里晒着太阳发呆，心情有没有轻松一点呢？", "emo_a": "happy", "emote_a": "note",
				"line_b": "嗯嗯☆ 有玛丽这么温柔地陪在身边，每一分钟都像童话一样开心！", "emo_b": "happy", "emote_b": "heart"},
			]
		return [
			{"line_a": "未花，看你笑得这么灿烂，我也跟着觉得今天会是美好的一天呢。", "emo_a": "happy", "emote_a": "twinkle",
			"line_b": "嘿嘿☆ 那咱们待会儿一起去分享限定甜点和红茶吧，玛丽！", "emo_b": "happy", "emote_b": "heart"},
		]
	elif tag_a == "mika" and tag_b == "kazusa":
		if kind == "tea_chat":
			return [
				{"line_a": "呀呼☆ 千纱千纱，这盘限定马卡龙和蛋糕卷超级绝配，你也快试试嘛！", "emo_a": "happy", "emote_a": "heart",
				"line_b": "……啧，你推荐甜点的眼光倒是挺准的。嗯，配这杯微苦红茶确实刚刚好。", "emo_b": "happy", "emote_b": "twinkle"},
			]
		elif kind == "sofa_chat":
			return [
				{"line_a": "千纱排练完一定累了吧☆ 来靠一会儿，等下我请你吃最甜的限定蛋糕卷~", "emo_a": "happy", "emote_a": "twinkle",
				"line_b": "……那我就不客气了。偶尔像这样安静坐着吃点甜的，确实挺治愈的。", "emo_b": "happy", "emote_b": "heart"},
			]
		return [
			{"line_a": "千纱！听说放学后甜点部又出了新限定蛋糕卷，待会儿一起品鉴好不好☆", "emo_a": "happy", "emote_a": "twinkle",
			"line_b": "哈，消息真灵通啊……行吧，顺便泡壶热红茶一起分享也无妨。", "emo_b": "happy", "emote_b": "note"},
		]
	elif tag_a == "kazusa" and tag_b == "mika":
		if kind == "tea_chat":
			return [
				{"line_a": "喏，未花，这块限定的莓果蛋糕卷留给你了。配着红茶慢慢吃吧。", "emo_a": "happy", "emote_a": "twinkle",
				"line_b": "哇啊☆ 千纱果然嘴硬心软最温柔啦，这顿下午茶满分一百分！", "emo_b": "happy", "emote_b": "heart"},
			]
		elif kind == "sofa_chat":
			return [
				{"line_a": "……屋里这么安静，连我也难得有点想打盹了。未花你倒是精神得很。", "emo_a": "normal", "emote_a": "note",
				"line_b": "因为和千纱一起吃甜点聊聊天，幸福感就会扑通扑通冒出来嘛☆", "emo_b": "happy", "emote_b": "heart"},
			]
		return [
			{"line_a": "喂，未花，刚才路过冰箱看见新放进去的蛋糕卷了，一会儿分着吃吧。", "emo_a": "normal", "emote_a": "note",
			"line_b": "呀呼☆ 最喜欢千纱了！我们顺便泡一壶热乎乎的红茶配着吃吧~", "emo_b": "happy", "emote_b": "heart"},
		]
	elif tag_a == "mari" and tag_b == "kazusa":
		if kind == "tea_chat":
			return [
				{"line_a": "千纱排练辛苦啦，我配了一壶香气清淡的红茶，正好解解马卡龙的甜腻哦。", "emo_a": "happy", "emote_a": "heart",
				"line_b": "谢了玛丽……你泡的茶总是恰到好处，连肩膀都放松下来了。", "emo_b": "happy", "emote_b": "twinkle"},
			]
		return [
			{"line_a": "千纱，排练之余也要多歇歇呢，要不要一起品尝一下刚备好的甜点红茶？", "emo_a": "happy", "emote_a": "twinkle",
			"line_b": "……嗯，承蒙好意了。和玛丽待在一起，确实能让人静下心来。", "emo_b": "happy", "emote_b": "heart"},
		]
	elif tag_a == "kazusa" and tag_b == "mari":
		if kind == "tea_chat":
			return [
				{"line_a": "玛丽，这家限定甜点部的蛋糕卷口碑很好，趁茶还热着快尝一块吧。", "emo_a": "happy", "emote_a": "twinkle",
				"line_b": "谢谢千纱特意带回来分享，软绵绵的奶香配上红茶真的好治愈呢。", "emo_b": "happy", "emote_b": "heart"},
			]
		return [
			{"line_a": "玛丽，舞台练习完别硬撑着，待会儿一起坐下喝杯温茶歇会儿吧。", "emo_a": "normal", "emote_a": "note",
			"line_b": "呵呵，千纱总是这么细心体贴呢，那我们待会儿一起喝茶吧。", "emo_b": "happy", "emote_b": "heart"},
		]

	# 7. Kisaki graceful tea-party lines when sharing TeaSet_01 with anyone
	if kind == "tea_chat" and tag_a == "kisaki":
		return [
			{"line_a": "茶汤清亮、点心雅致，今日能与汝同席品茗，倒是一桩惬意雅事。", "emo_a": "happy", "emote_a": "twinkle",
			"line_b": "能陪妃咲门主一起悠闲喝茶，这里的午后时光也显得格外静谧呢~", "emo_b": "happy", "emote_b": "heart"},
		]
	elif kind == "tea_chat" and tag_b == "kisaki":
		return [
			{"line_a": "这壶热茶香气好柔和呀，配着精致茶点，真想慢慢多坐一会儿~", "emo_a": "happy", "emote_a": "twinkle",
			"line_b": "嗯，确是难得的清幽良辰。汝且宽心慢饮，不必拘礼。", "emo_b": "happy", "emote_b": "heart"},
		]

	return []


func _pick_generic_dialogues(kind: String, warm: bool, neutral: bool) -> Array[Dictionary]:
	if kind == "tea_chat":
		if warm:
			return [
				{"line_a": "刚沏好的热红茶配三层甜点，和你一起分享真是太治愈了~", "emo_a": "happy", "emote_a": "twinkle",
				"line_b": "嗯！茶香甜甜的，感觉整个下午都变得闪闪发光啦。", "emo_b": "happy", "emote_b": "heart"},
				{"line_a": "这块限定小蛋糕留给你哦，趁茶还温着慢慢尝吧~", "emo_a": "happy", "emote_a": "heart",
				"line_b": "谢谢你呀，有你陪着享茶，心情一下子就轻松多了！", "emo_b": "happy", "emote_b": "twinkle"},
			]
		return [
			{"line_a": "下午茶的香气真让人放松呢，你也尝尝这边的点心吧。", "emo_a": "happy", "emote_a": "twinkle",
			"line_b": "嗯，谢谢，味道确实很精致呢。", "emo_b": "happy", "emote_b": "heart"},
		]
	elif kind == "sofa_chat":
		if warm:
			return [
				{"line_a": "难得一起坐在沙发上，喝口热茶慢慢歇会儿吧~", "emo_a": "happy", "emote_a": "note",
				"line_b": "嗯，有你陪着聊聊天，心情一下子就变暖啦。", "emo_b": "happy", "emote_b": "heart"},
			]
		elif neutral:
			return [
				{"line_a": "窗边洒进来的阳光真舒服呢。", "emo_a": "normal", "emote_a": "twinkle",
				"line_b": "是呀，坐在这里休息正好。", "emo_b": "happy", "emote_b": "twinkle"},
			]
		return [
			{"line_a": "稍微借坐这一边休息一下。", "emo_a": "normal", "emote_a": "note",
			"line_b": "嗯，请便。", "emo_b": "normal", "emote_b": "twinkle"},
		]
	else:
		if warm:
			return [
				{"line_a": "呀，正好碰到你！待会儿要不要一起放松一下？", "emo_a": "happy", "emote_a": "twinkle",
				"line_b": "好呀，我也正想找你聊两句呢~", "emo_b": "happy", "emote_b": "heart"},
			]
		elif neutral:
			return [
				{"line_a": "嗨，今天在屋里过得怎么样？", "emo_a": "normal", "emote_a": "note",
				"line_b": "挺惬意的，谢谢关心~", "emo_b": "happy", "emote_b": "twinkle"},
			]
		return [
			{"line_a": "你好，打扰一下。", "emo_a": "normal", "emote_a": "note",
			"line_b": "嗯，没事。", "emo_b": "normal", "emote_b": "twinkle"},
		]
