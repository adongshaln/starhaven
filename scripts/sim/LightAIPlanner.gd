class_name LightAIPlanner
extends Node

signal user_response_ready(request_id: int, agent_id: String, result: Dictionary, used_online: bool, note: String)
signal sleep_reflection_ready(request_id: int, agent_id: String, reflected_day: int, result: Dictionary, used_online: bool, note: String)
signal mode_changed(is_online: bool, status_text: String)

const Profile = preload("res://scripts/ChibiProfile.gd")
const Resident = preload("res://scripts/sim/ResidentLifeState.gd")
const Relations = preload("res://scripts/sim/RelationshipGraph.gd")

const CONFIG_PATH: String = "user://llm_config.cfg"
const DEFAULT_BASE_URL: String = "https://api.openai.com/v1"
const DEFAULT_MODEL: String = "gpt-4o-mini"
const DEFAULT_SPACE_WHITELIST: Dictionary = Resident.DEFAULT_SPACE_WHITELIST
const VALID_EMOTIONS: Array[String] = ["happy", "normal", "tired", "angry", "lazy", "shy", "surprised", "panic", "focused", "thinking"]
const NEGOTIATION_OPTIONS: Array[Dictionary] = [
	{"id": "accept_rest", "label": "体贴让她先休息"},
	{"id": "compromise_short", "label": "商量只短做一会儿"},
	{"id": "force_obey", "label": "强硬要求照做"},
]
const ATTITUDES: Dictionary = {
	"close": "自然亲近，可以坦率表达疲惫与不同意见。",
	"friendly": "语气友善，愿意商量并保留自己的节奏。",
	"distant": "客气简短，对请求有选择地回应。",
	"guarded": "语气戒备，明确个人界线，避免带亲昵暗示。",
	"hostile": "保持距离，回应简短克制，避免亲昵称呼。",
}
const VERDICTS: Array[String] = ["accept", "negotiate", "refuse", "ignore_cold", "chat"]
const TIERS: Array[String] = ["close", "friendly", "distant", "guarded", "hostile"]
const REPLY_LINES: Dictionary = {
	"ako": ["我把这件事排进日程。", "给我留一点喘气的时间，行程还可以调。", "这项提议驳回，我按自己的安排来。", "谈话到此为止。", "嗯，我听见了……我有在听啦。"],
	"hina": ["……嗯，我现在可以去。", "先让我把这一口茶喝完，可以吗？", "……这件事目前做不了。", "请让我安静一会儿。", "……我在听，你慢慢说。"],
	"hoshino": ["那就动一动吧，忙完记得留口布丁。", "只做一小会儿怎么样？我的午觉可还欠着呢。", "这事我得回绝啦，我还想把眼睛闭一会儿。", "……让我独自待一会儿吧。", "唔，说慢一点，我正听着呢。"],
	"shiroko": ["嗯，我现在就动身。", "体力还没完全恢复，缩短一点行吗？", "这个方案不合适，我按自己的节奏来。", "我先去吹吹风，别跟着。", "嗯，听到了。继续说。"],
	"yuuka": ["算了下时间，这笔安排还算合理。", "作息预算有点吃紧，稍微减半好不好？", "这个安排完全不合算，驳回。", "今天的账还没对完，别打扰我。", "嗯，我会把重点记下来的。"],
	"noa": ["呵呵，那我就依着这个安排去吧。", "容我先写完这一页记录再动身，如何？", "这一次，请允许我婉拒哦。", "我想安静整理思绪，稍后再谈吧。", "呵呵，每一句话我都记住了哦。"],
	"arisu": ["邦邦卡邦！勇者爱丽丝立刻接下这项任务！", "HP 槽偏低，先缩短任务回合可以吗？", "叮咚！当前支线暂时无法承接！", "爱丽丝进入静默待机模式……", "任务日志已更新！爱丽丝正在倾听！"],
	"momoi": ["好耶！交给我来打出完美通关吧！", "才刚打完一局呢，能不能先喘口气？", "才不要啦！这跟枯燥功课一样无聊！", "哼，我要自己去角落画圈圈了。", "嗯嗯！说吧，我正找新灵感呢！"],
	"midori": ["好的，我会认真一步步做好的。", "手头草图还没收尾，稍微改短些好吗？", "抱歉……这次我想先按自己的步调来。", "请先让我安静画一会儿吧。", "嗯，我在认真听您说呢。"],
	"mika": ["哇☆ 没问题，未花这就开心去办！", "人家稍微有点累了嘛，少做一会儿好不好☆", "唔，这个未花现在不太想去呢。", "……我想一个人静静待一会儿。", "呀呼☆ 你说什么未花都爱听！"],
	"mari": ["好的，我会怀着真诚的心意去做。", "稍微有些乏了，容我歇息片刻再动身好吗？", "实在抱歉，这件事此刻我无法应承。", "请允许我独自安静祈愿一会儿。", "嗯，我在倾听，您请慢慢说。"],
	"kazusa": ["行吧，既然顺路我就去一趟。", "别催那么急，减半时间还能商量。", "免谈，我现在没那个兴致。", "别烦我，让我耳根清净会儿。", "嗯，听着呢。有话直说就好。"],
	"aru": ["哼哼，区区小事对社长而言不在话下！", "咳、行程有点满，商量着调整一下吧！", "作为便利屋社长，此项委托恕不接受！", "本小姐现在需要独自冷静，退下！", "哼哼，尽管说来听听吧。"],
	"kisaki": ["既如此，妾身便依汝所言一试。", "妾身稍感倦意，此事且容缓行如何？", "此事无益，妾身断难从命。", "退下吧，妾身欲独享清净。", "汝且细细道来，妾身听着便是。"],
	"generic": ["好，我现在去。", "能不能把安排稍微改一改？", "这次我想按自己的安排来。", "我想独自待一会儿。", "嗯，我听到了。"],
}
const TIER_LINES: Dictionary = {
	"ako": ["咳，跟你就直说了。", "我们按平常的节奏来。", "我先说清楚。", "请留意分寸。", "请站远一点。"],
	"hina": ["……你可以再坐近一点。", "嗯，你说。", "我听到了。", "……请先站在那里。", "请留一点距离。"],
	"hoshino": ["呜嘿~ 你在就轻松多啦。", "呜嘿~ 咱们慢慢来。", "嗯，知道啦。", "先停在那里，好吗？", "别靠近我。"],
	"shiroko": ["嗯，有你在很稳妥。", "嗯，按步调来。", "明白了。", "保持一点距离。", "请退开。"],
	"yuuka": ["真是拿你没办法呀。", "按合理规划来吧。", "先把前提说清楚。", "请守好分寸。", "请不要靠近我。"],
	"noa": ["呵呵，和你在一起真安心。", "呵呵，听你的意思。", "我明白了。", "请稍微退后一步。", "请留出距离。"],
	"arisu": ["最信赖的队友来啦！", "伙伴，准备出发！", "收到提示信息。", "系统提示：请保持安全距。", "警告：请勿接近。"],
	"momoi": ["嘿嘿，最佳搭档出动！", "好呀，咱们开始吧！", "知道啦知道啦。", "喂，先站远一点！", "别来打扰我。"],
	"midori": ["和您在一起总是很踏实。", "嗯，一起努力吧。", "我记下了。", "请先给我一点空间。", "请离远一些。"],
	"mika": ["嘻嘻，最喜欢黏着你啦☆", "呀呼☆ 今天也一起吧！", "嗯，我知道了。", "……先别靠太近哦。", "请离我远一点。"],
	"mari": ["能陪伴在您身旁真幸福。", "愿今天也顺心如意。", "我明白您的意思。", "请容我保有片刻静谧。", "请保持距离。"],
	"kazusa": ["……也就你说话我肯听。", "行吧，陪你一会儿。", "知道了。", "别靠过来。", "离我远点。"],
	"aru": ["哼哼，不愧是本小姐的头号盟友！", "不错，很有社长风范的提议！", "嗯，本小姐知晓了。", "喂、请保持礼貌距离！", "请立刻退开！"],
	"kisaki": ["难得汝这般合妾身心意。", "汝之言辞尚算妥帖。", "妾身知晓了。", "莫要逾矩，退后半步。", "大胆，速速退远。"],
	"generic": ["跟你说话我挺放松的。", "谢谢你过来。", "我知道了。", "请先给我一点空间。", "请离我远一些。"],
}
const MOOD_NOTES: Dictionary = {
	"ako": "明天把休息也正式记进日程。",
	"hina": "明天想留一首曲子的时间给自己。",
	"hoshino": "呜嘿~ 明天留一点阳光给午觉。",
	"shiroko": "明天晨练前先检查好水壶与路线。",
	"yuuka": "明天也要守好收支与作息的平衡。",
	"noa": "明天继续在手账上写下温柔的片段。",
	"arisu": "邦邦卡邦！明天也要开启新冒险存档！",
	"momoi": "明天一定要在街机台打出新纪录！",
	"midori": "明天想静静画完那张喜欢的插画。",
	"mika": "明天也要和大家一起吃甜甜的下午茶☆",
	"mari": "愿明天也是平静温柔、充满笑意的一天。",
	"kazusa": "明天排练完去尝尝新出的限定甜品吧。",
	"aru": "哼哼，明天也要展现完美无瑕的社长气场！",
	"kisaki": "明日且烹一盏清茶，静观风雅。",
	"generic": "明天也留一点时间给自己。",
}
const CHARACTER_PREFIXES: PackedStringArray = [
	"ako", "hina", "hoshino", "shiroko", "yuuka", "noa", "arisu",
	"momoi", "midori", "mika", "mari", "kazusa", "aru", "kisaki",
]
const ACTION_ACCEPT_LINES: Dictionary = {
	"play_piano": "我去钢琴那边弹一首安静的曲子吧。",
	"play_guitar": "正好手痒了，我去弹一段贝斯热热身。",
	"paint_art": "好呀，我去画架前细细勾几笔新草图。",
	"tune_bike": "嗯，我这就去把公路车的链条和胎压检查一遍。",
	"groom_vanity": "那我去梳妆镜前稍微整理一下仪容吧。",
	"browse_shelf": "好呀，我去货架那边挑点喜欢的面包和零食。",
	"shop_checkout": "没问题，我这就去收银台把选好的东西结账。",
	"stretch_exercise": "正好活动一下筋骨，我去垫子上做组舒展拉伸。",
}
const CHARACTER_ACTION_ACCEPT_LINES: Dictionary = {
	"hina|play_piano": "……嗯，弹一会儿钢琴，心情应该会安静下来。",
	"mari|play_piano": "好的，让我为您弹奏一段温柔舒缓的旋律吧。",
	"kazusa|play_guitar": "行吧，正好该练练贝斯手感，听好了哦。",
	"midori|paint_art": "好的，我去画架前把刚才想到的配色画下来。",
	"momoi|paint_art": "好耶！看我顺手给新作画张超帅的设定草图！",
	"shiroko|tune_bike": "嗯，出发前把公路车保养妥当才稳妥。",
	"hoshino|tune_bike": "呜嘿~ 顺手帮爱车擦擦灰、检查下胎压也不错。",
	"mika|groom_vanity": "哇☆ 未花去镜子前把发饰理得闪闪亮亮的！",
	"aru|groom_vanity": "哼哼，社长的完美气场可离不开镜前整装！",
	"yuuka|stretch_exercise": "合理安排伸展放松，对提高效率很有帮助呢。",
	"ako|groom_vanity": "咳，维持整洁仪态也是风纪委员的基本要求。",
}

var base_url: String = DEFAULT_BASE_URL
var api_key: String = ""
var model_name: String = DEFAULT_MODEL
var _next_request_id: int = 0
var _latest_user_req_by_agent: Dictionary = {}
var _latest_reflection_req_by_agent: Dictionary = {}


func _ready() -> void:
	reload_config()


func reload_config() -> void:
	base_url = DEFAULT_BASE_URL
	api_key = ""
	model_name = DEFAULT_MODEL
	var config: ConfigFile = ConfigFile.new()
	if config.load(CONFIG_PATH) == OK:
		api_key = str(config.get_value("llm", "api_key", "")).strip_edges()
		base_url = _clean_text(config.get_value("llm", "base_url"), DEFAULT_BASE_URL)
		model_name = _clean_text(config.get_value("llm", "model"), DEFAULT_MODEL)
	if api_key.is_empty():
		api_key = OS.get_environment("LLM_API_KEY").strip_edges()
		base_url = _clean_text(OS.get_environment("LLM_BASE_URL"), base_url)
		model_name = _clean_text(OS.get_environment("LLM_MODEL"), model_name)
	mode_changed.emit(is_online_mode(), get_mode_display_text())


func save_user_config(p_url: String, p_key: String, p_model: String) -> void:
	var config: ConfigFile = ConfigFile.new()
	config.set_value("llm", "base_url", _clean_text(p_url, DEFAULT_BASE_URL))
	config.set_value("llm", "api_key", p_key.strip_edges())
	config.set_value("llm", "model", _clean_text(p_model, DEFAULT_MODEL))
	config.save(CONFIG_PATH)
	reload_config()


func clear_user_config() -> void:
	save_user_config(DEFAULT_BASE_URL, "", DEFAULT_MODEL)


func is_online_mode() -> bool:
	return not api_key.is_empty()


func get_mode_display_text() -> String:
	return "LLM 在线模式（%s）" % model_name if is_online_mode() else "离线模拟模式"


func request_user_response(agent_id: String, user_text: String, context: Dictionary, decision: Dictionary, instant_mock: bool = false) -> int:
	_next_request_id += 1
	var request_id: int = _next_request_id
	_latest_user_req_by_agent[agent_id] = request_id
	var request: Dictionary = {
		"id": request_id, "agent_id": agent_id, "context": context.duplicate(true),
		"decision": decision.duplicate(true), "reflected_day": 0, "user_text": user_text,
	}
	_dispatch_request(request, user_text, instant_mock)
	return request_id


func request_sleep_reflection(agent_id: String, reflected_day: int, context: Dictionary, instant_mock: bool = false) -> int:
	_next_request_id += 1
	var request_id: int = _next_request_id
	_latest_reflection_req_by_agent[agent_id] = request_id
	var request: Dictionary = {
		"id": request_id, "agent_id": agent_id, "context": context.duplicate(true), "reflected_day": reflected_day,
	}
	_dispatch_request(request, "", instant_mock)
	return request_id


func invalidate_user_requests(agent_id: String) -> void:
	_latest_user_req_by_agent.erase(agent_id)


func is_latest_user_request(agent_id: String, request_id: int) -> bool:
	return request_id == int(_latest_user_req_by_agent.get(agent_id, -1))


func invalidate_resident_requests(agent_id: String, cancel_http: bool = false) -> void:
	invalidate_user_requests(agent_id)
	_latest_reflection_req_by_agent.erase(agent_id)
	if cancel_http:
		for child: Node in get_children():
			var http: HTTPRequest = child as HTTPRequest
			if http != null and http.get_meta(&"resident_id", "") == agent_id:
				http.cancel_request()
				remove_child(http)
				http.queue_free()


func sanitize_user_response(raw_data: Variant, decision: Dictionary, whitelist: Dictionary = DEFAULT_SPACE_WHITELIST) -> Dictionary:
	var raw: Dictionary = raw_data if raw_data is Dictionary else {}
	var verdict: String = str(decision.get("verdict", "chat"))
	var reply: String = _clean_text(raw.get("reply"), _offline_reply(decision, {}), 48)
	var emotion: String = _clean_text(raw.get("emotion"), "")
	if not VALID_EMOTIONS.has(emotion):
		emotion = _offline_emotion(decision)
	var schedule: Array[Dictionary] = []
	var options: Array[Dictionary] = []
	match verdict:
		"negotiate":
			options = NEGOTIATION_OPTIONS.duplicate(true)
		"accept", "ignore_cold":
			var steps: Variant = raw.get("schedule")
			var limit: int = 4 if verdict == "accept" else 1
			if steps is Array:
				for item: Variant in steps:
					if not item is Dictionary:
						continue
					var action: String = _clean_text(item.get("action"), "")
					var target: String = _clean_text(item.get("target"), "")
					if target.is_empty() and Resident.EXTENDED_ACTION_TARGETS.has(action):
						target = str(Resident.EXTENDED_ACTION_TARGETS[action])
					if verdict == "ignore_cold" and action != "window_gaze" and action != "wander":
						continue
					if Resident.is_allowed_action(action, target, whitelist):
						schedule.append(Resident.make_task(action, target, _duration(item), _clean_text(item.get("bubble"), "", 32),
							"autonomous" if verdict == "ignore_cold" else "user"))
					if schedule.size() == limit:
						break
			if schedule.is_empty() and verdict == "accept":
				var action: String = str(decision.get("suggested_action", ""))
				var target: String = str(decision.get("suggested_target", ""))
				var resolved: Dictionary = Resident.resolve_action_or_fallback(action, target, whitelist)
				if not resolved.is_empty():
					schedule.append(Resident.make_task(str(resolved["action"]), str(resolved["target"]), 10.0, "", "user"))
	return {"verdict": verdict, "reply": reply, "emotion": emotion, "schedule": schedule, "negotiate_options": options}


func sanitize_sleep_reflection(raw_data: Variant, context: Dictionary, whitelist: Dictionary = DEFAULT_SPACE_WHITELIST) -> Dictionary:
	var raw: Dictionary = raw_data if raw_data is Dictionary else {}
	var fallback: Dictionary = _offline_reflection(context)
	var space: String = str(fallback["space"])
	var space_whitelists: Dictionary = context.get("space_whitelists", {})
	var plan: Array[Dictionary] = []
	var occupied_hours: Dictionary = {}
	var supplied_plan: Variant = raw.get("next_day_plan")
	if supplied_plan is Array:
		for item: Variant in supplied_plan:
			if item is Dictionary:
				_append_plan_item(plan, occupied_hours, item, space, whitelist, false, space_whitelists)
			if plan.size() == 5:
				break
	if plan.size() < 3:
		for item: Dictionary in fallback["next_day_plan"]:
			_append_plan_item(plan, occupied_hours, item, space, whitelist, true, space_whitelists)
	for hour: float in [9.0, 13.0, 18.0, 22.0, 23.0]:
		if plan.size() >= 3:
			break
		_append_plan_item(plan, occupied_hours, {"hour": hour}, space, whitelist, true, space_whitelists)
	plan.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["hour"]) < float(b["hour"]))
	return {
		"day_summary": _clean_text(raw.get("day_summary"), fallback["day_summary"], 320),
		"key_memory": _clean_text(raw.get("key_memory"), fallback["key_memory"], 160),
		"tomorrow_mood_note": _clean_text(raw.get("tomorrow_mood_note"), fallback["tomorrow_mood_note"], 96),
		"next_day_plan": plan,
	}


func _dispatch_request(request: Dictionary, user_text: String, instant_mock: bool) -> void:
	if instant_mock or not is_inside_tree():
		_finish_request(request, null, "离线模拟")
	elif not is_online_mode() or not (base_url.begins_with("https://") or base_url.begins_with("http://")):
		_finish_request.call_deferred(request, null, "离线模拟")
	else:
		var http: HTTPRequest = HTTPRequest.new()
		http.timeout = 18.0
		http.set_meta(&"resident_id", request["agent_id"])
		add_child(http)
		http.request_completed.connect(_on_http_completed.bind(http, request), CONNECT_ONE_SHOT)
		var endpoint: String = base_url.rstrip("/")
		if not endpoint.ends_with("/chat/completions"):
			endpoint += "/chat/completions"
		var headers: PackedStringArray = ["Content-Type: application/json", "Authorization: Bearer %s" % api_key]
		var body: String = JSON.stringify({"model": model_name, "messages": _build_messages(request, user_text)})
		# HTTPRequest's POST method value.
		var error: Error = http.request(endpoint, headers, 2, body)
		if error != OK:
			remove_child(http)
			http.queue_free()
			_finish_request.call_deferred(request, null, "在线请求发起失败，已使用离线模拟")


func _on_http_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray,
		http: HTTPRequest, request: Dictionary) -> void:
	remove_child(http)
	http.queue_free()
	var raw: Variant = null
	if result == HTTPRequest.RESULT_SUCCESS and response_code >= 200 and response_code < 300:
		var payload: Variant = _parse_json(body.get_string_from_utf8())
		if payload is Dictionary:
			var choices: Variant = payload.get("choices")
			if choices is Array and not choices.is_empty() and choices[0] is Dictionary:
				var message: Variant = choices[0].get("message")
				if message is Dictionary and message.get("content") is String:
					var content: String = String(message["content"]).strip_edges()
					var first_newline: int = content.find("\n")
					if first_newline >= 0 and content.begins_with("```") and content.ends_with("```"):
						content = content.substr(first_newline + 1, content.length() - first_newline - 4).strip_edges()
					raw = _parse_json(content)
	_finish_request(request, raw, "在线响应" if raw is Dictionary else "在线响应不可用，已使用离线模拟")


func _finish_request(request: Dictionary, raw: Variant, note: String) -> void:
	var id: int = request["id"]
	var agent_id: String = request["agent_id"]
	var context: Dictionary = request["context"]
	if not context.has("profile") and not context.has("character_id"):
		context["character_id"] = agent_id
	var reflected_day: int = request["reflected_day"]
	var whitelist: Dictionary = context.get("whitelist", DEFAULT_SPACE_WHITELIST)
	var used_online: bool = raw is Dictionary
	if reflected_day > 0:
		if id != int(_latest_reflection_req_by_agent.get(agent_id, 0)):
			return
		context["reflected_day"] = reflected_day
		var reflection: Dictionary = sanitize_sleep_reflection(raw, context, whitelist)
		sleep_reflection_ready.emit(id, agent_id, reflected_day, reflection, used_online, note)
	else:
		if not is_latest_user_request(agent_id, id):
			return
		var decision: Dictionary = request["decision"]
		var offline: Dictionary = {"reply": _offline_reply(decision, context, request["user_text"]), "emotion": _offline_emotion(decision)}
		var response: Dictionary = sanitize_user_response(raw if used_online else offline, decision, whitelist)
		if used_online and _clean_text(raw.get("reply"), "").is_empty():
			response["reply"] = offline["reply"]
		user_response_ready.emit(id, agent_id, response, used_online, note)


func _build_messages(request: Dictionary, user_text: String) -> Array[Dictionary]:
	var context: Dictionary = request["context"]
	var profile: Profile = context.get("profile") as Profile
	var default_persona: String = profile.core_persona_trait if profile != null else "说话自然简洁，按自己的节奏生活。"
	var persona: String = _clean_text(context.get("core_persona_trait"), default_persona)
	var decision: Dictionary = request.get("decision", {})
	var tier: String = str(context.get("tier_id", decision.get("tier_id", "distant")))
	var system_prompt: String = "%s\n%s\n仅输出 JSON 对象。以下是家具与动作白名单。\n%s" % [
		persona, ATTITUDES.get(tier, ATTITUDES["distant"]),
		JSON.stringify(context.get("whitelist", DEFAULT_SPACE_WHITELIST)),
	]
	if int(request["reflected_day"]) > 0:
		system_prompt += "\n根据所给归属日的经历写简短手账，输出 day_summary、key_memory、tomorrow_mood_note、next_day_plan。计划含 3 到 5 个时间块，每项含 hour、space、action、target、duration、note。时长使用秒，时间按升序。"
		if context.has("space_whitelists"):
			system_prompt += "\n每项 space 必须来自 space_whitelists，家具与动作必须对应该空间。夜间睡眠安排在 home_space_id。"
	else:
		system_prompt += "\n回复使用角色口吻，最多 48 字。系统判决已固定为 %s。输出 reply、emotion、schedule。表情必须来自 %s。接纳时每步含 action、target、duration、bubble，最多 4 步，每步 6 到 18 秒。冷淡回避仅可散步或看窗。其他判决不排任务。" % [
			decision.get("verdict", "chat"), JSON.stringify(VALID_EMOTIONS),
		]
	var payload: Dictionary = context.duplicate(true)
	payload.erase("profile")
	payload.erase("whitelist")
	payload.erase("core_persona_trait")
	payload["user_text"] = user_text
	payload["reflected_day"] = request["reflected_day"]
	var weather_name: String = _clean_text(context.get("weather_name"), "")
	var event_title: String = _clean_text(context.get("active_event_title"), "")
	var background: PackedStringArray = []
	if not weather_name.is_empty():
		background.append("此刻小镇是%s。" % weather_name)
	if not event_title.is_empty():
		var venue: String = _clean_text(context.get("active_event_venue"), "小镇")
		background.append("%s正在举行「%s」。" % [venue, event_title])
	if not background.is_empty():
		payload["world_background"] = "".join(background)
	if not decision.is_empty():
		payload["requested_action"] = decision.get("suggested_action", "")
		payload["requested_target"] = decision.get("suggested_target", "")
	return [{"role": "system", "content": system_prompt}, {"role": "user", "content": JSON.stringify(payload)}]


static func _offline_reply(decision: Dictionary, context: Dictionary, user_text: String = "") -> String:
	var character: String = _character_kind(context)
	var lines: Array = REPLY_LINES[character]
	var tier_lines: Array = TIER_LINES[character]
	var verdict_index: int = maxi(0, VERDICTS.find(str(decision.get("verdict", "chat"))))
	var tier_index: int = TIERS.find(str(context.get("tier_id", decision.get("tier_id", "distant"))))
	var opening: String = tier_lines[tier_index if tier_index >= 0 else 2]
	var verdict_name: String = VERDICTS[verdict_index]
	if verdict_name == "accept":
		var action_line: String = _offline_action_accept_line(character, decision, context)
		if not action_line.is_empty():
			return (opening + action_line) if opening.length() + action_line.length() <= 48 else action_line
	var reply: String = opening + str(lines[verdict_index])
	if verdict_name != "chat":
		return reply
	var town_line: String = _offline_town_line(context, user_text)
	return (reply if reply.length() + town_line.length() <= 48 else opening) + town_line


static func _offline_action_accept_line(character: String, decision: Dictionary, context: Dictionary) -> String:
	var action: String = str(decision.get("suggested_action", ""))
	if action.is_empty() or not ACTION_ACCEPT_LINES.has(action):
		return ""
	var raw_wl: Variant = context.get("whitelist", null)
	if raw_wl is Dictionary:
		var target: String = str(decision.get("suggested_target", ""))
		var resolved: Dictionary = Resident.resolve_action_or_fallback(action, target, raw_wl as Dictionary)
		if str(resolved.get("action", "")) != action:
			return ""
	var pair_key: String = "%s|%s" % [character, action]
	if CHARACTER_ACTION_ACCEPT_LINES.has(pair_key):
		return str(CHARACTER_ACTION_ACCEPT_LINES[pair_key])
	return str(ACTION_ACCEPT_LINES[action])


static func _offline_town_line(context: Dictionary, user_text: String) -> String:
	var event_title: String = _clean_text(context.get("active_event_title"), "", 22)
	var asks_about_events: bool = user_text.contains("活动") or user_text.contains("集市") or user_text.contains("茶会")
	if asks_about_events and not event_title.is_empty():
		return "「%s」正在办呢。" % event_title
	match str(context.get("weather_id", "")):
		"rainy": return "窗外的细雨还在下。"
		"sakura": return "街上正飘着樱花呢。"
	for keyword: String in ["天气", "下雨", "细雨", "樱花", "晴天", "阴天"]:
		if user_text.contains(keyword):
			var weather_name: String = _clean_text(context.get("weather_name"), "")
			if not weather_name.is_empty():
				return "小镇现在是%s。" % weather_name
	if not event_title.is_empty():
		return "「%s」正在举行。" % event_title
	return "现在镇上没有正在办的活动。" if asks_about_events else ""


static func _offline_emotion(decision: Dictionary) -> String:
	match str(decision.get("verdict", "chat")):
		"accept": return "focused" if decision.get("intent_kind") == "demanding" else "happy"
		"negotiate": return "tired"
		"ignore_cold": return "angry"
		"refuse": return "angry" if decision.get("intent_kind") == "rude" else "normal"
		_: return "happy" if bool(decision.get("is_apology_or_kind", false)) else "normal"


static func _offline_reflection(context: Dictionary) -> Dictionary:
	var profile: Profile = context.get("profile") as Profile
	var space: String = _clean_text(context.get("home_space_id"), profile.home_space_id if profile != null else "room_ako")
	var affinity: float = _number(context.get("affinity"), 0.0)
	var tier: String = Relations.get_tier_cn(affinity)
	var events: Variant = context.get("today_events", [])
	var selected: Array[String] = []
	if events is Array or events is PackedStringArray:
		for event: Variant in events:
			var line: String = _clean_text(event, "", 115)
			if not line.is_empty():
				selected.append(line)
	var memory: String = "今天过得安静。和玩家相处时，我的感受是%s。" % tier
	if not selected.is_empty():
		memory = "记下「%s」。和玩家目前是%s。" % [selected.back(), tier]
	var summary: String = "今天没有记下特别的事。和玩家目前是%s（好感 %+.1f）。" % [tier, affinity]
	if not selected.is_empty():
		var highlights: Array[String] = selected.slice(maxi(0, selected.size() - 2))
		var outing: String = ""
		var attendance: String = ""
		for line: String in selected:
			if line.contains("约了") and line.contains("一起前往"):
				outing = line
			elif line.contains("参加了"):
				attendance = line
		for highlight: String in [attendance, outing]:
			if not highlight.is_empty() and not highlights.has(highlight):
				highlights.push_front(highlight)
		summary = "今天记下了%s。和玩家目前是%s（好感 %+.1f）。" % ["、".join(highlights), tier, affinity]
	var day: int = int(context.get("reflected_day", 1))
	var intentions: PackedStringArray = profile.daily_intention_pool if profile != null else PackedStringArray()
	var next_plan: Array[Dictionary] = Resident.make_daily_plan(
		space, _number(context.get("wake_hour"), profile.wake_hour if profile != null else 7.5),
		_number(context.get("sleep_hour"), profile.sleep_hour if profile != null else 22.5),
		_number(context.get("study_affinity"), profile.study_affinity if profile != null else 1.0),
		_number(context.get("nap_affinity"), profile.nap_affinity if profile != null else 1.0),
		_number(context.get("snack_affinity"), profile.snack_affinity if profile != null else 1.0), intentions, day + 1)
	return {"day_summary": summary, "key_memory": memory, "tomorrow_mood_note": MOOD_NOTES[_character_kind(context)],
		"next_day_plan": next_plan, "space": space}


static func _character_kind(context: Dictionary) -> String:
	var profile: Profile = context.get("profile") as Profile
	var character: String = str(context.get("character_id", profile.character_id if profile != null else "")).strip_edges().to_lower()
	for prefix: String in CHARACTER_PREFIXES:
		if character.begins_with(prefix):
			return prefix
	var display: String = str(context.get("display_name", context.get("character_name", "")))
	if display.contains("亚子"):
		return "ako"
	if display.contains("日奈"):
		return "hina"
	if display.contains("星野"):
		return "hoshino"
	if display.contains("白子"):
		return "shiroko"
	if display.contains("优香"):
		return "yuuka"
	if display.contains("诺亚"):
		return "noa"
	if display.contains("爱丽丝"):
		return "arisu"
	if display.contains("桃井"):
		return "momoi"
	if display.contains("绿"):
		return "midori"
	if display.contains("未花"):
		return "mika"
	if display.contains("玛丽"):
		return "mari"
	if display.contains("千纱"):
		return "kazusa"
	if display.contains("阿露"):
		return "aru"
	if display.contains("妃咲"):
		return "kisaki"
	return "generic"


static func _append_plan_item(plan: Array[Dictionary], occupied_hours: Dictionary, item: Dictionary, space: String,
		whitelist: Dictionary, use_fallback_target: bool = false, space_whitelists: Dictionary = {}) -> void:
	var hour: float = _number(item.get("hour"), -1.0)
	if hour < 0.0 or hour > 23.8 or occupied_hours.has(hour) or plan.size() >= 5:
		return
	var item_space: String = _clean_text(item.get("space"), space, 80)
	var allowed: Dictionary = whitelist
	if not space_whitelists.is_empty():
		if not space_whitelists.has(item_space):
			return
		allowed = space_whitelists[item_space]
	var action: String = _clean_text(item.get("action"), "")
	var target: String = _clean_text(item.get("target"), "")
	if target.is_empty() and Resident.EXTENDED_ACTION_TARGETS.has(action):
		target = str(Resident.EXTENDED_ACTION_TARGETS[action])
	if not Resident.is_allowed_action(action, target, allowed):
		if not use_fallback_target:
			return
		var resolved: Dictionary = Resident.resolve_action_or_fallback(action, target, allowed)
		if not resolved.is_empty():
			action = str(resolved["action"])
			target = str(resolved["target"])
		else:
			target = ""
			for candidate: String in allowed:
				var actions: Variant = allowed[candidate]
				if (actions is Array or actions is PackedStringArray) and not actions.is_empty() and actions[0] is String:
					target = candidate
					action = actions[0]
					break
		if target.is_empty():
			return
	occupied_hours[hour] = true
	plan.append(Resident.make_plan_item(hour, item_space, action,
		target, _duration(item), _clean_text(item.get("note"), "按自己的节奏安排", 80)))


static func _find_target(action: String, whitelist: Dictionary) -> String:
	if not action.is_empty():
		for candidate: String in whitelist:
			if Resident.is_allowed_action(action, candidate, whitelist):
				return candidate
	return ""


static func _duration(item: Dictionary) -> float:
	return clampf(_number(item.get("duration"), 10.0), 6.0, 18.0)


static func _number(raw: Variant, fallback: float) -> float:
	if (raw is float or raw is int) and is_finite(float(raw)):
		return float(raw)
	return fallback


static func _clean_text(raw: Variant, fallback: String, max_length: int = 0) -> String:
	var text: String = raw.strip_edges() if raw is String else ""
	if text.is_empty():
		text = fallback
	return text.left(max_length) if max_length > 0 else text


static func _parse_json(content: String) -> Variant:
	var parser: JSON = JSON.new()
	return parser.data if parser.parse(content) == OK else null
