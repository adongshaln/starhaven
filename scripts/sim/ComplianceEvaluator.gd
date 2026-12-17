class_name ComplianceEvaluator
extends RefCounted

const Profile = preload("res://scripts/ChibiProfile.gd")
const Resident = preload("res://scripts/sim/ResidentLifeState.gd")
const Relations = preload("res://scripts/sim/RelationshipGraph.gd")

const RUDE_WORDS: Array[String] = ["笨蛋", "废物", "滚", "闭嘴", "命令你", "快点干活", "讨厌你", "蠢", "idiot", "shut up", "get lost"]
const NEGATIONS: Array[String] = ["别", "不要", "不用", "不必", "暂停", "停止", "不许", "don't", "do not", "stop", "no more"]
const KIND_WORDS: Array[String] = ["对不起", "抱歉", "辛苦了", "辛苦啦", "谢谢", "真棒", "夸夸", "早安", "晚安", "喜欢你", "sorry", "thank", "thanks"]
const REQUEST_WORDS: Array[String] = ["请", "快去", "去学", "去工作", "去写", "来做", "来写", "赶紧", "马上", "必须", "开始", "能不能", "要不要", "可以去", "一下", "一会儿", "please", "could you", "would you"]
const ACTION_WORDS: Dictionary = {
	"play_piano": ["弹钢琴", "弹琴", "钢琴", "练琴", "piano"],
	"play_guitar": ["弹吉他", "弹贝斯", "练乐队", "吉他", "贝斯", "guitar", "bass"],
	"paint_art": ["画画", "作画", "画架", "插画", "画图", "paint", "draw", "easel"],
	"tune_bike": ["保养车", "公路车", "自行车", "单车", "修车", "bike", "bicycle"],
	"groom_vanity": ["整理头发", "照镜子", "梳妆", "化妆", "打扮", "vanity", "makeup"],
	"browse_shelf": ["逛便利店", "看看商品", "逛货架", "挑零食", "挑面包", "买东西", "面包架", "便利店", "货架", "面包", "browse shelf", "shopping"],
	"shop_checkout": ["结账", "收银", "买单", "付钱", "checkout"],
	"stretch_exercise": ["拉伸", "健身", "瑜伽", "做操", "伸展", "运动", "stretch", "exercise", "yoga"],
	"play_arcade": ["街机", "打游戏", "玩游戏", "电玩", "开黑", "通关", "arcade", "video game"],
	"brew_coffee": ["咖啡", "拿铁", "美式", "浓缩", "手冲", "提神", "coffee", "espresso", "latte"],
	"tea_party": ["下午茶", "茶会", "点心塔", "马卡龙", "蛋糕卷", "芭菲", "tea party"],
	"read_book": ["书柜", "书架", "小说", "画集", "漫画", "藏书", "bookcase", "comic"],
	"study": ["学", "看书", "作业", "复习", "笔记", "study", "homework"],
	"work": ["工作", "打扫", "整理", "加班", "排班", "干活", "work"],
	"sleep": ["睡", "午觉", "补觉", "上床", "sleep", "nap"],
	"eat_snack": ["吃", "零食", "布丁", "甜点", "冰箱", "snack", "eat", "pudding"],
	"play_phone": ["手机", "play phone"],
	"rest": ["休息", "歇", "摸鱼", "沙发", "喝茶", "红茶", "rest", "relax"],
	"window_gaze": ["窗", "风景", "晒太阳", "透气", "window"],
	"wander": ["走走", "散步", "逛逛", "溜达", "walk", "wander"],
}
const AFFINITY_ANCHORS: Array[float] = [-100.0, -60.0, -20.0, 0.0, 20.0, 60.0, 100.0]
const COMPLIANCE_ANCHORS: Array[float] = [0.02, 0.08, 0.24, 0.42, 0.72, 0.88, 0.96]


static func classify_user_intent(user_text: String) -> Dictionary:
	var message: String = user_text.strip_edges().to_lower().replace("’", "'")
	if _has_any(message, RUDE_WORDS):
		return _intent("rude")
	var clauses: PackedStringArray = _clauses(message)
	for clause: String in clauses:
		for negation: String in NEGATIONS:
			var index: int = _find_word(clause, negation)
			if index >= 0 and not _demanding_action(clause.substr(index + negation.length())).is_empty():
				var substitute: String = _find_action(message, [
					"sleep", "tea_party", "brew_coffee", "play_arcade",
					"play_piano", "play_guitar", "groom_vanity", "browse_shelf",
					"eat_snack", "rest",
				])
				return _intent("pleasant", substitute if not substitute.is_empty() else "rest", true)

	var kind: bool = _has_any(message, KIND_WORDS)
	var action_text: String = message
	if kind:
		var requests: PackedStringArray = []
		for clause: String in clauses:
			if not _has_any(clause, KIND_WORDS) or _has_any(clause, REQUEST_WORDS):
				requests.append(clause)
		action_text = " ".join(requests)
	var action: String = _find_action(action_text, ACTION_WORDS.keys())
	return _intent(_action_kind(action), action, kind)


static func evaluate(user_text: String, affinity: float, state: Resident, profile: Profile, rng_jitter: float = 0.0) -> Dictionary:
	return _evaluate_intent(classify_user_intent(user_text), affinity, state, profile, rng_jitter)


static func evaluate_direct_action(action_name: String, target_id: String, affinity: float, state: Resident,
		profile: Profile, rng_jitter: float = 0.0) -> Dictionary:
	var intent: Dictionary = _intent(_action_kind(action_name), action_name)
	intent["suggested_target"] = target_id
	return _evaluate_intent(intent, affinity, state, profile, rng_jitter)


static func _evaluate_intent(intent: Dictionary, affinity: float, state: Resident, profile: Profile, rng_jitter: float) -> Dictionary:
	var kind: String = str(intent["kind"])
	var suggested_action: String = str(intent.get("suggested_action", ""))
	var raw_score: float = _base_compliance(affinity) - (profile.stubbornness - 1.0) * 0.08
	if kind == "pleasant":
		raw_score += 0.04 if affinity < -45.0 else 0.22
	elif kind == "demanding":
		var energy_penalty: float = -0.30 if state.energy < 20.0 else (-0.18 if state.energy < 45.0 else 0.0)
		var stress_penalty: float = -0.20 if state.stress > 70.0 else (-0.10 if state.stress > 55.0 else 0.0)
		var mood_penalty: float = -0.10 if state.mood < 35.0 else 0.0
		raw_score += -0.15 + maxf(energy_penalty + stress_penalty + mood_penalty, -0.45)
		if state.energy < 20.0:
			raw_score = minf(raw_score, 0.54)
	elif (suggested_action == "stretch_exercise" or suggested_action == "tune_bike") and state.energy < 22.0:
		raw_score -= 0.30
		raw_score = minf(raw_score, 0.54)

	var score: float = clampf(raw_score + rng_jitter, 0.0, 1.0)
	var verdict: String = _action_verdict(score, affinity, state.energy)
	var reason: String = ""
	var delta: float = 0.0
	if kind == "chat_only":
		verdict = "chat"
	elif kind == "rude":
		verdict = "ignore_cold" if affinity < -20.0 else "refuse"
		delta = -5.0
		reason = "粗暴言语"
	if kind == "demanding" and (state.energy < 22.0 or state.stress > 75.0):
		delta = -3.5
		reason = "过劳时被要求做事"
	elif bool(intent["is_apology_or_kind"]):
		delta = 3.5 if affinity < 0.0 else 1.5
		reason = "言语关怀"
	elif kind == "pleasant" and (state.energy < 35.0 or state.stress > 65.0) and affinity >= -20.0:
		delta = 1.5
		reason = "体贴的提议"
	if reason.is_empty():
		reason = {"chat": "日常聊天", "accept": "愿意配合", "negotiate": "希望商量",
			"refuse": "拒绝提议", "ignore_cold": "保持距离"}[verdict]
	return {
		"intent_kind": kind, "suggested_action": intent["suggested_action"], "suggested_target": intent["suggested_target"],
		"is_apology_or_kind": intent["is_apology_or_kind"], "affinity": affinity, "tier_id": Relations.get_tier_id(affinity),
		"compliance_score": score, "verdict": verdict, "immediate_affinity_delta": delta, "reason": reason,
	}


static func _action_verdict(score: float, affinity: float, energy: float) -> String:
	if score >= 0.58:
		return "accept"
	if score >= 0.35 or (affinity >= 60.0 and energy >= 10.0):
		return "negotiate"
	if score >= 0.14 or affinity >= -50.0:
		return "refuse"
	return "ignore_cold"


static func _base_compliance(affinity: float) -> float:
	var bounded: float = clampf(affinity, -100.0, 100.0)
	for index: int in range(1, AFFINITY_ANCHORS.size()):
		if bounded <= AFFINITY_ANCHORS[index]:
			var fraction: float = inverse_lerp(AFFINITY_ANCHORS[index - 1], AFFINITY_ANCHORS[index], bounded)
			return lerpf(COMPLIANCE_ANCHORS[index - 1], COMPLIANCE_ANCHORS[index], fraction)
	return COMPLIANCE_ANCHORS[-1]


static func _intent(kind: String, action: String = "", is_kind: bool = false) -> Dictionary:
	return {
		"kind": kind, "suggested_action": action, "suggested_target": Resident.EXTENDED_ACTION_TARGETS.get(action, ""),
		"is_apology_or_kind": is_kind,
	}


static func _action_kind(action: String) -> String:
	match action:
		"study", "work": return "demanding"
		"sleep", "eat_snack", "rest", "play_phone", "play_arcade", "brew_coffee", "tea_party", "play_piano", "play_guitar", "groom_vanity", "browse_shelf": return "pleasant"
		"window_gaze", "wander", "read_book", "paint_art", "tune_bike", "shop_checkout", "stretch_exercise": return "neutral"
		_: return "chat_only"


static func _demanding_action(message: String) -> String:
	return _find_action(message, ["study", "work"])


static func _find_action(message: String, actions: Array) -> String:
	for action: String in actions:
		if _has_any(message, ACTION_WORDS[action]):
			return action
	return ""


static func _clauses(message: String) -> PackedStringArray:
	for separator: String in ["，", "。", "！", "？", "；", "、", "!", "?", ".", ";", "\n"]:
		message = message.replace(separator, ",")
	return message.split(",", false)


static func _has_any(message: String, words: Array) -> bool:
	for word: String in words:
		if _find_word(message, word) >= 0:
			return true
	return false


static func _find_word(message: String, word: String) -> int:
	var index: int = message.find(word)
	if word.unicode_at(0) > 127:
		return index
	while index >= 0:
		var end: int = index + word.length()
		if (index == 0 or not _ascii_letter(message.unicode_at(index - 1))) and (end == message.length() or not _ascii_letter(message.unicode_at(end))):
			return index
		index = message.find(word, end)
	return -1


static func _ascii_letter(code: int) -> bool:
	return code >= 97 and code <= 122
