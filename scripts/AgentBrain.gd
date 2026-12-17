class_name AgentBrain
extends Node

signal thinking_started()
signal plan_ready(plan: Dictionary, used_online: bool, note: String)
signal mode_changed(is_online: bool, status_text: String)

const CONFIG_PATH := "user://llm_config.cfg"
const DEFAULT_BASE_URL := "https://api.openai.com/v1"
const DEFAULT_MODEL := "gpt-4o-mini"
const VALID_EMOTIONS := [
	"happy",
	"normal",
	"tired",
	"angry",
	"lazy",
	"shy",
	"surprised",
	"panic",
	"focused",
]

const FURNITURE_WHITELIST := {
	"Bed_01": ["sleep"],
	"Desk_01": ["study", "work"],
	"Fridge_01": ["eat_snack"],
	"Sofa_01": ["rest", "play_phone"],
	"Window_01": ["window_gaze"],
}

const ACTION_DEFAULT_TARGET := {
	"sleep": "Bed_01",
	"study": "Desk_01",
	"work": "Desk_01",
	"eat_snack": "Fridge_01",
	"rest": "Sofa_01",
	"play_phone": "Sofa_01",
	"window_gaze": "Window_01",
}

var base_url: String = DEFAULT_BASE_URL
var api_key: String = ""
var model_name: String = DEFAULT_MODEL
var config_source: String = "offline"  # "user_cfg" | "env" | "offline"
var is_busy: bool = false

var _http: HTTPRequest
var _pending_context: Dictionary = {}
var _pending_user_text: String = ""


func _ready() -> void:
	name = "AgentBrain"
	_http = HTTPRequest.new()
	_http.name = "LLMHttpRequest"
	_http.timeout = 20.0
	add_child(_http)
	_http.request_completed.connect(_on_http_request_completed)
	reload_config()


func reload_config() -> void:
	base_url = DEFAULT_BASE_URL
	api_key = ""
	model_name = DEFAULT_MODEL
	config_source = "offline"

	# Priority 1: In-game saved config (user://llm_config.cfg)
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(CONFIG_PATH) == OK:
		var saved_key: String = String(cfg.get_value("llm", "api_key", "")).strip_edges()
		var saved_url: String = String(cfg.get_value("llm", "base_url", "")).strip_edges()
		var saved_model: String = String(cfg.get_value("llm", "model", "")).strip_edges()
		if not saved_url.is_empty():
			base_url = saved_url
		if not saved_model.is_empty():
			model_name = saved_model
		if not saved_key.is_empty():
			api_key = saved_key
			config_source = "user_cfg"

	# Priority 2: OS Environment Variables
	if api_key.is_empty():
		var env_key: String = OS.get_environment("LLM_API_KEY").strip_edges()
		var env_url: String = OS.get_environment("LLM_BASE_URL").strip_edges()
		var env_model: String = OS.get_environment("LLM_MODEL").strip_edges()
		if not env_url.is_empty():
			base_url = env_url
		if not env_model.is_empty():
			model_name = env_model
		if not env_key.is_empty():
			api_key = env_key
			config_source = "env"

	mode_changed.emit(is_online_mode(), get_mode_display_text())


func save_user_config(p_url: String, p_key: String, p_model: String) -> void:
	var cfg: ConfigFile = ConfigFile.new()
	var clean_url: String = p_url.strip_edges()
	var clean_key: String = p_key.strip_edges()
	var clean_model: String = p_model.strip_edges()
	cfg.set_value("llm", "base_url", clean_url if not clean_url.is_empty() else DEFAULT_BASE_URL)
	cfg.set_value("llm", "api_key", clean_key)
	cfg.set_value("llm", "model", clean_model if not clean_model.is_empty() else DEFAULT_MODEL)
	cfg.save(CONFIG_PATH)
	reload_config()


func clear_user_config() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("llm", "base_url", DEFAULT_BASE_URL)
	cfg.set_value("llm", "api_key", "")
	cfg.set_value("llm", "model", DEFAULT_MODEL)
	cfg.save(CONFIG_PATH)
	reload_config()


func is_online_mode() -> bool:
	return not api_key.is_empty()


func get_mode_display_text() -> String:
	if is_online_mode():
		return "LLM 在线模式 (%s)" % model_name
	return "离线模拟模式（点击右上角可配 API Key）"


func request_plan(user_text: String, context: Dictionary, instant_mock: bool = false) -> void:
	if is_busy:
		return
	is_busy = true
	_pending_user_text = user_text
	_pending_context = context.duplicate(true)
	thinking_started.emit()

	if not is_online_mode() or instant_mock:
		if instant_mock:
			var mock_plan: Dictionary = _generate_mock_plan(user_text, context)
			is_busy = false
			plan_ready.emit(mock_plan, false, "离线模拟大脑已响应")
		else:
			_run_delayed_mock(user_text, context, "离线模拟大脑已响应")
		return

	var endpoint: String = _build_chat_endpoint(base_url)
	var messages: Array = _build_llm_messages(user_text, context)
	var body_dict: Dictionary = {
		"model": model_name,
		"temperature": 0.7,
		"messages": messages,
	}
	var headers: PackedStringArray = PackedStringArray([
		"Content-Type: application/json",
		"Authorization: Bearer %s" % api_key,
	])
	var json_body: String = JSON.stringify(body_dict)
	var err: Error = _http.request(endpoint, headers, HTTPClient.METHOD_POST, json_body)
	if err != OK:
		_run_delayed_mock(user_text, context, "在线请求发起失败(err=%d)，已自动切换离线模拟大脑" % err)


func _run_delayed_mock(user_text: String, context: Dictionary, note: String) -> void:
	var timer: SceneTreeTimer = get_tree().create_timer(0.55)
	timer.timeout.connect(func() -> void:
		var mock_plan: Dictionary = _generate_mock_plan(user_text, context)
		is_busy = false
		plan_ready.emit(mock_plan, false, note)
	)


func _build_chat_endpoint(raw_url: String) -> String:
	var u: String = raw_url.strip_edges()
	while u.ends_with("/"):
		u = u.left(u.length() - 1)
	if u.ends_with("/chat/completions"):
		return u
	return u + "/chat/completions"


func _build_llm_messages(user_text: String, context: Dictionary) -> Array:
	var persona: String = String(context.get("persona_prompt", "")).strip_edges()
	if persona.is_empty():
		persona = ChibiProfile.DEFAULT_AKO_PERSONA
	var char_name: String = String(context.get("character_name", "亚子")).strip_edges()
	if char_name.is_empty():
		char_name = "亚子"

	var system_prompt: String = """%s
你的角色名字是「%s」。你必须严格输出一个纯 JSON 对象，不要包含任何 Markdown 代码块或额外解释文字。

【房间可用家具与动作白名单（严禁编造白名单之外的 target 或 action）】
- Bed_01: ["sleep"]
- Desk_01: ["study", "work"]
- Fridge_01: ["eat_snack"]
- Sofa_01: ["rest", "play_phone"]
- Window_01: ["window_gaze"]

【性格与日常作息规则】
- 当 mood < 45 或 energy < 35 或 stress > 65 时，你可以嘴上念叨两句注意效率或稍作调整，并在任务中间合理安排 1 个 eat_snack (Fridge_01)、rest (Sofa_01) 或 window_gaze (Window_01) 喘息步骤。
- schedule 数组最多包含 4 个步骤，每个步骤 duration 在 6~18 秒之间，bubble 为 18 字以内的鲜活日常发言。

【严格 JSON 输出格式】
{
  "reply": "回复给玩家的一句话（30字内）",
  "emotion": "happy | normal | tired | angry | lazy | shy | focused",
  "schedule": [
    {"action": "study", "target": "Desk_01", "duration": 10, "bubble": "先把重点资料整理完吧！"}
  ]
}""" % [persona, char_name]

	var mem_lines: String = ""
	var memories: Array = context.get("memories", [])
	if memories.is_empty():
		mem_lines = "（暂无记录）"
	else:
		for m: Variant in memories:
			mem_lines += "- %s\n" % String(m)

	var user_payload: String = """当前游戏时间：%s
当前四维状态（0~100）：
- 精力 Energy: %.0f
- 饱腹 Hunger: %.0f
- 心情 Mood: %.0f
- 压力 Stress: %.0f
最近记忆事件：
%s
玩家刚刚对你说：%s

请严格按照规定 JSON 格式回复：""" % [
		String(context.get("time_str", "08:00")),
		float(context.get("energy", 75.0)),
		float(context.get("hunger", 75.0)),
		float(context.get("mood", 75.0)),
		float(context.get("stress", 25.0)),
		mem_lines.strip_edges(),
		user_text,
	]

	return [
		{"role": "system", "content": system_prompt},
		{"role": "user", "content": user_payload},
	]


func _on_http_request_completed(
	result: int,
	response_code: int,
	_headers: PackedStringArray,
	body: PackedByteArray
) -> void:
	is_busy = false
	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		var fallback: Dictionary = _generate_mock_plan(_pending_user_text, _pending_context)
		plan_ready.emit(
			fallback,
			false,
			"API 请求异常(result=%d, HTTP=%d)，已自动回退离线模拟大脑" % [result, response_code]
		)
		return

	var raw_text: String = body.get_string_from_utf8()
	var parsed_resp: Variant = JSON.parse_string(raw_text)
	if not (parsed_resp is Dictionary):
		var fallback: Dictionary = _generate_mock_plan(_pending_user_text, _pending_context)
		plan_ready.emit(fallback, false, "API 返回非 JSON，已自动回退离线模拟大脑")
		return

	var choices: Array = (parsed_resp as Dictionary).get("choices", [])
	if choices.is_empty() or not (choices[0] is Dictionary):
		var fallback: Dictionary = _generate_mock_plan(_pending_user_text, _pending_context)
		plan_ready.emit(fallback, false, "API 返回缺少 choices，已自动回退离线模拟大脑")
		return

	var msg_dict: Dictionary = choices[0].get("message", {})
	var content: String = String(msg_dict.get("content", "")).strip_edges()
	var plan: Dictionary = _parse_and_sanitize_plan(content)
	if plan.is_empty():
		var fallback: Dictionary = _generate_mock_plan(_pending_user_text, _pending_context)
		plan_ready.emit(fallback, false, "LLM JSON 格式解析失败，已自动回退离线模拟大脑")
		return

	plan_ready.emit(plan, true, "LLM 在线规划完成")


func _parse_and_sanitize_plan(raw_content: String) -> Dictionary:
	var cleaned: String = raw_content.strip_edges()
	if cleaned.begins_with("```"):
		var first_nl: int = cleaned.find("\n")
		if first_nl != -1:
			cleaned = cleaned.substr(first_nl + 1)
		if cleaned.ends_with("```"):
			cleaned = cleaned.left(cleaned.length() - 3)
		cleaned = cleaned.strip_edges()

	var start_idx: int = cleaned.find("{")
	var end_idx: int = cleaned.rfind("}")
	if start_idx == -1 or end_idx <= start_idx:
		return {}

	var json_slice: String = cleaned.substr(start_idx, end_idx - start_idx + 1)
	var data: Variant = JSON.parse_string(json_slice)
	if not (data is Dictionary):
		return {}

	var d: Dictionary = data as Dictionary
	var reply: String = String(d.get("reply", "明白了，这就按计划安排好。")).strip_edges()
	if reply.is_empty():
		reply = "收到，交给我来处理吧。"
	if reply.length() > 42:
		reply = reply.left(42)

	var emotion: String = String(d.get("emotion", "normal")).to_lower().strip_edges()
	if not VALID_EMOTIONS.has(emotion):
		emotion = "normal"

	var raw_schedule: Variant = d.get("schedule", [])
	var clean_schedule: Array[Dictionary] = []
	if raw_schedule is Array:
		for item: Variant in (raw_schedule as Array):
			if not (item is Dictionary):
				continue
			var step: Dictionary = _sanitize_step(item as Dictionary)
			if not step.is_empty():
				clean_schedule.append(step)
			if clean_schedule.size() >= 5:
				break

	return {
		"reply": reply,
		"emotion": emotion,
		"schedule": clean_schedule,
	}


func _sanitize_step(raw_step: Dictionary) -> Dictionary:
	var action: String = String(raw_step.get("action", "")).strip_edges().to_lower()
	var target: String = String(raw_step.get("target", "")).strip_edges()

	# Strict anti-hallucination whitelist validation
	if not ACTION_DEFAULT_TARGET.has(action):
		return {}

	if not FURNITURE_WHITELIST.has(target):
		target = String(ACTION_DEFAULT_TARGET[action])
	else:
		var allowed: Array = FURNITURE_WHITELIST[target]
		if not allowed.has(action):
			target = String(ACTION_DEFAULT_TARGET[action])

	var duration: float = clampf(float(raw_step.get("duration", 10.0)), 5.0, 24.0)
	var bubble: String = String(raw_step.get("bubble", _default_bubble_for_action(action))).strip_edges()
	if bubble.is_empty():
		bubble = _default_bubble_for_action(action)
	if bubble.length() > 24:
		bubble = bubble.left(24)

	return {
		"action": action,
		"target": target,
		"duration": duration,
		"bubble": bubble,
	}


func _default_bubble_for_action(action: String) -> String:
	match action:
		"sleep":
			return "定好闹钟小睡二十分钟恢复效率…"
		"study":
			return "按计划先把重点笔记核对完。"
		"work":
			return "把桌面文件和日程表整理得井井有条~"
		"eat_snack":
			return "咳，偶尔补充点布丁糖分也是必要的！"
		"rest":
			return "端杯温热红茶在沙发上放松片刻~"
		"play_phone":
			return "顺便确认一下日程提醒和消息吧。"
		"window_gaze":
			return "窗外阳光真好，刚好让眼睛休息一下~"
		_:
			return "稍微整理一下思绪~"


func _generate_mock_plan(user_text: String, context: Dictionary) -> Dictionary:
	var text: String = user_text.strip_edges()
	var lower: String = text.to_lower()
	var energy: float = float(context.get("energy", 75.0))
	var hunger: float = float(context.get("hunger", 75.0))
	var mood: float = float(context.get("mood", 75.0))
	var stress: float = float(context.get("stress", 25.0))
	var grumpy: bool = (mood < 45.0 or energy < 35.0 or stress > 65.0)

	var schedule: Array[Dictionary] = []
	var reply: String = ""
	var emotion: String = "normal"

	var asks_study: bool = text.contains("学") or text.contains("看书") or text.contains("作业") or lower.contains("study")
	var asks_work: bool = text.contains("工作") or text.contains("大扫除") or text.contains("打扫") or text.contains("整理") or lower.contains("work")
	var asks_snack: bool = text.contains("吃") or text.contains("零食") or text.contains("布丁") or text.contains("冰箱") or text.contains("饿") or lower.contains("snack")
	var asks_sleep: bool = text.contains("睡") or text.contains("午觉") or text.contains("补觉") or text.contains("床") or lower.contains("sleep")
	var asks_window: bool = text.contains("窗") or text.contains("风景") or text.contains("晒太阳") or text.contains("透气") or lower.contains("window")
	var asks_rest: bool = text.contains("休息") or text.contains("沙发") or text.contains("摸鱼") or text.contains("躺") or text.contains("手机") or text.contains("茶") or lower.contains("rest")

	if asks_study:
		if grumpy:
			reply = "唔……连学两小时强度太高了吧！先补点糖分再集中精神才科学。"
			emotion = "tired" if stress <= 75.0 else "angry"
			schedule.append({"action": "eat_snack", "target": "Fridge_01", "duration": 9.0, "bubble": "先吃口焦糖布丁把脑力补满！"})
			schedule.append({"action": "study", "target": "Desk_01", "duration": 12.0, "bubble": "好了，认真进入专注学习状态！"})
			schedule.append({"action": "rest", "target": "Sofa_01", "duration": 9.0, "bubble": "完成阶段目标，奖励一杯下午茶~"})
		else:
			reply = "放心交给我吧！不过要劳逸结合，中间我会自己安排短休的。"
			emotion = "focused" if energy >= 55.0 else "tired"
			schedule.append({"action": "study", "target": "Desk_01", "duration": 12.0, "bubble": "先专心把第一阶段笔记写完！"})
			if hunger < 55.0:
				schedule.append({"action": "eat_snack", "target": "Fridge_01", "duration": 9.0, "bubble": "中场补充一点焦糖布丁糖分~"})
			else:
				schedule.append({"action": "window_gaze", "target": "Window_01", "duration": 8.0, "bubble": "去窗边远眺放松三分钟护眼~"})
			schedule.append({"action": "study", "target": "Desk_01", "duration": 10.0, "bubble": "收尾复核，绝不漏掉任何细节！"})
	elif asks_work:
		if grumpy:
			reply = "工作量确实有点超标了……我先分步整理，中间得歇一口气哦。"
			emotion = "tired"
			schedule.append({"action": "work", "target": "Desk_01", "duration": 11.0, "bubble": "先把重要文件和清单归类好…"})
			schedule.append({"action": "rest", "target": "Sofa_01", "duration": 9.0, "bubble": "稍微喝口热红茶缓一缓压力~"})
			schedule.append({"action": "work", "target": "Desk_01", "duration": 10.0, "bubble": "嗯，精神回来了，把剩下的收尾！"})
		else:
			reply = "正合我意！让我把桌面和日程全部打理得井井有条吧。"
			emotion = "happy"
			schedule.append({"action": "work", "target": "Desk_01", "duration": 12.0, "bubble": "文件归档、行程核对，效率全开！"})
			schedule.append({"action": "eat_snack", "target": "Fridge_01", "duration": 9.0, "bubble": "完美收工！奖励自己一个冰箱布丁~"})
	elif asks_window:
		reply = "难得你想一起看看风景呢，走吧，去窗边晒会儿太阳放松一下~"
		emotion = "happy"
		schedule.append({"action": "window_gaze", "target": "Window_01", "duration": 10.0, "bubble": "午后的阳光洒在窗台真舒服呀~"})
		schedule.append({"action": "rest", "target": "Sofa_01", "duration": 9.0, "bubble": "顺便在沙发上泡杯热茶吧~"})
	elif asks_snack or asks_rest:
		reply = "咳、既然是你特意批准的休息时间，那我就恭敬不如从命咯~"
		emotion = "happy"
		if asks_snack:
			schedule.append({"action": "eat_snack", "target": "Fridge_01", "duration": 11.0, "bubble": "焦糖布丁入口即化，太幸福啦~"})
		if asks_rest or not asks_snack:
			var sofa_act: String = "play_phone" if (text.contains("手机") or mood < 62.0) else "rest"
			schedule.append({
				"action": sofa_act,
				"target": "Sofa_01",
				"duration": 11.0,
				"bubble": "端着红茶窝在沙发上最惬意了~" if sofa_act == "rest" else "顺手看看消息，偶尔摸会儿鱼吧~"
			})
	elif asks_sleep:
		reply = "嗯，规律补觉才能保持最佳状态。那我先小睡一会儿，别忘了叫我哦~"
		emotion = "lazy"
		schedule.append({"action": "sleep", "target": "Bed_01", "duration": 14.0, "bubble": "拉好被子安心补觉 zzZ"})
	else:
		# Free chat or friendly check-in
		if energy < 35.0:
			reply = "听你说话感觉好安心，不知不觉有点困了……我去小憩一下下。"
			emotion = "tired"
			schedule.append({"action": "sleep", "target": "Bed_01", "duration": 12.0, "bubble": "电量告急，先乖乖补觉恢复状态…"})
		elif hunger < 40.0:
			reply = "聊天很开心，不过肚子先提出抗议了……陪我去冰箱看看点心吧？"
			emotion = "happy"
			schedule.append({"action": "eat_snack", "target": "Fridge_01", "duration": 10.0, "bubble": "看看冰箱里那份焦糖布丁还在不在~"})
		elif grumpy:
			reply = "今天辛苦啦，别总绷着神经，先一起去沙发喝杯茶喘口气吧。"
			emotion = "normal"
			schedule.append({"action": "rest", "target": "Sofa_01", "duration": 10.0, "bubble": "喝口暖茶，把烦恼统统清零~"})
		else:
			reply = "嗯，我都记在心里啦！待会儿先去窗边透透气，再去书桌整理资料~"
			emotion = "happy"
			schedule.append({"action": "window_gaze", "target": "Window_01", "duration": 8.0, "bubble": "看看窗外的好天气调整心情~"})
			schedule.append({"action": "study", "target": "Desk_01", "duration": 10.0, "bubble": "趁状态极佳把今天的笔记补完！"})

	return {
		"reply": reply,
		"emotion": emotion,
		"schedule": schedule,
	}
