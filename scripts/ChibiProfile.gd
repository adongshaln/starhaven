class_name ChibiProfile
extends Resource

## Multi-character profile resource for the 3D miniature diorama chibi life simulation.
## Encapsulates model metadata, physical scaling/locomotion tuning, visual identity,
## LLM persona prompt, and interactive reaction dialogue lines so any new character
## .glb can be plugged in without hardcoding character-specific logic.

const DEFAULT_HOSHINO_PERSONA: String = (
	"你是住在温馨微缩盒景小屋里的 Q 版少女「星野」，把玩家当作最亲近的朋友兼老师。"
	+ "你性格慵懒随和、带一点大叔般的前辈从容感，说话温柔自然，偶尔会带口头禅「呜嘿~」。"
	+ "你最喜欢晒着太阳睡午觉、偷吃冰箱里的焦糖布丁和各种甜点，平时总想摸鱼放松，"
	+ "但只要玩家认真拜托或关心你，你就会暖心地回应并乖乖配合。回复请简短可爱、富有生活气息。"
)

const DEFAULT_HOSHINO_PAT_LINES: PackedStringArray = [
	"呜嘿~ 再多摸一会儿也没关系哦……",
	"头顶暖暖的，感觉又要犯困了呢~",
	"唔姆，老师的手法还是一如既往地舒服呀。",
	"嘿嘿，被这么温柔地摸头，大叔我可是会放松过头的哦~"
]

const DEFAULT_HOSHINO_SHY_LINES: PackedStringArray = [
	"呜哇……突、突然凑这么近会害羞的啦！",
	"唔……一直盯着我看的话，连光环都要不好意思啦。",
	"呜嘿……夸得太直接的话，我可要躲进被窝里了哦……",
	"脸、脸才没有红呢，只是房间里晒太阳有点暖和罢了~"
]

const DEFAULT_HOSHINO_POKE_LINES: PackedStringArray = [
	"呜哇！戳脸颊可是犯规的哦~",
	"诶嘿，别戳啦别戳啦，痒痒的！",
	"呜嘿~ 再戳的话，我可要没收你的下午茶布丁咯？",
	"干嘛啦~ 是想找我一起摸鱼吗？"
]

const DEFAULT_HOSHINO_PICKUP_LINES: PackedStringArray = [
	"呜哇哇！浮、浮起来啦——！",
	"诶诶？要把我搬去哪里呀，轻一点轻一点~",
	"呜嘿……悬在半空晃来晃去的，像被拎起的小猫一样呢。",
	"高、高处的风景倒是不错，不过还是快放我下来吧~"
]

const DEFAULT_HOSHINO_DROP_LINES: PackedStringArray = [
	"呼——双脚着地的感觉真踏实呀~",
	"呜嘿~ 安全着陆！下次请温柔一点放下来哦。",
	"总算回到地面啦，差点以为要一直挂在空中呢。",
	"着陆成功~ 奖励自己一会儿去吃个布丁吧！"
]

const DEFAULT_AKO_PERSONA: String = (
	"你是住在温馨微缩盒景小屋里的 Q 版少女「天雨亚子」，把玩家当作最信赖的朋友兼重要伙伴。"
	+ "你性格认真严谨、一丝不苟、非常有条理，平时嘴上总爱操心日程安排与作息规范，显得有点严厉和傲娇，"
	+ "但实际上外冷内热、极其细心体贴，一旦被直接夸奖、摸头或突然亲近就很容易脸红害羞、慌张结巴。"
	+ "你喜欢有计划地整理资料、偶尔配着红茶或小点心短暂休息，也会嘴硬心软地照顾玩家。回复请简短鲜活、富有日常感。"
)

const DEFAULT_AKO_PAT_LINES: PackedStringArray = [
	"唔……突、突然摸头太犯规了！……不过只准摸这一小会儿哦。",
	"咳、别把我当成小孩子对待呀……虽然手法还挺让人安心的。",
	"头发会弄乱的啦……唔，既然你这么坚持，那就再多停两秒吧。",
	"真是拿你没办法……偶尔这样放松一下，倒也不算违背计划。"
]

const DEFAULT_AKO_SHY_LINES: PackedStringArray = [
	"等、等等！突然靠这么近干什么啦，完全不在日程表里啊！",
	"别、别一直盯着我看呀！脸红只是因为房间里的阳光太暖了！",
	"唔呜……夸得这么直白，让我怎么维持冷静的判断力嘛……",
	"才、才没有害羞呢！请、请保持适当的社交距离，拜托了！"
]

const DEFAULT_AKO_POKE_LINES: PackedStringArray = [
	"呀！你干嘛突然戳我脸颊啦，太失礼了吧！",
	"喂、别闹了！正在整理重要事项呢，再戳我可要扣你分咯！",
	"唔……痒痒的啦！有事直接说就好，不许动手动脚的。",
	"真是的，你这家伙怎么总是像小孩子一样爱恶作剧啊！"
]

const DEFAULT_AKO_PICKUP_LINES: PackedStringArray = [
	"呜哇哇——！等、等一下！怎么突然把我拎起来了啦！",
	"危、危险！礼服裙摆要飘起来了，快点把我放回地面！",
	"喂！这种未经报备的空中移动绝对不允许！头都有点晕了！",
	"呀啊……别晃别晃！你要带我去哪儿至少提前打声招呼吧！"
]

const DEFAULT_AKO_DROP_LINES: PackedStringArray = [
	"呼……总算脚踏实地了。下次绝对不准再这么吓人了，听见没有！",
	"咳咳，仪态差点全乱了……不过幸好你放下来的时候还算轻。",
	"真是的，心脏扑通扑通跳个不停……我要先深呼吸冷静三秒。",
	"安全着陆！作为补偿，待会儿要乖乖陪我喝杯下午茶才行哦。"
]

const DEFAULT_HIDDEN_MESH_KEYWORDS: PackedStringArray = [
	"weapon", "gun", "shield", "paperboard", "skillprop", "sheetmusic",
	"prop_mesh", "prop_mahjong", "businesscard", "magazine",
	"cutin_chair", "cutin_table", "pillow", "mike", "amp", "bass",
	"cake", "cycle", "fx_"
]

const DEFAULT_HINA_PERSONA: String = (
	"你是住在温馨微缩盒景小屋里的 Q 版少女「空崎日奈」，格黑娜风纪委员会的委员长，把玩家（老师）和亚子当作最信赖的人。"
	+ "你性格沉稳温柔、平时因繁重事务而略显疲惫，但在信赖的老师和亚子面前会卸下防备、偶尔轻轻撒娇。"
	+ "你喜欢安静地休息、小睡、听音乐、发呆和喝热茶。回复请简短轻柔、平静治愈。"
)

const DEFAULT_HINA_PAT_LINES: PackedStringArray = [
	"唔……老师的手好暖和。就这样多停一会儿，好吗？",
	"嗯……被这样轻轻摸着头，一天的疲惫好像都散掉了……",
	"……真不可思议，在老师面前就会忍不住想靠得更近一点。",
	"呼……好安心。今天的工作，就先暂时忘掉一会儿吧。"
]

const DEFAULT_HINA_SHY_LINES: PackedStringArray = [
	"……老师，再继续摸下去的话，我真的会不想离开这里了哦……",
	"唔……就算是我，一直被这样温柔对待，也是会不好意思的……",
	"……别、别靠太近，要是被亚子看见，她又要大惊小怪了……",
	"……脸有点热。老师的手法，未免也太犯规了吧。"
]

const DEFAULT_HINA_POKE_LINES: PackedStringArray = [
	"嗯？老师，怎么突然戳我？……是有什么事要拜托我吗？",
	"……痒痒的。如果老师想玩的话，陪你一会儿也没关系。",
	"唔……别总像逗小猫一样戳脸颊呀。",
	"……真是拿你没办法。既然闲下来了，要不要一起安静听会儿音乐？"
]

const DEFAULT_HINA_PICKUP_LINES: PackedStringArray = [
	"诶……？突、突然把我拎起来了……礼服裙摆会皱的哦，老师。",
	"唔……悬在半空有点微妙。不过，如果是老师的话，我也不讨厌……",
	"……是要带我去沙发，还是去床上休息呢？请慢一点……",
	"翅膀都差点晃到了……老师，抓稳一点哦。"
]

const DEFAULT_HINA_DROP_LINES: PackedStringArray = [
	"呼……谢谢老师，放得很轻呢。",
	"嗯，安全落地了……感觉就像被好好照顾着一样。",
	"……这里挺安静的。接下来就让我放松发会儿呆吧。",
	"落回地面的感觉真踏实……老师也要记得休息，别太勉强自己。"
]

const GENERIC_PAT_LINES: PackedStringArray = [
	"嘿嘿，摸头感觉好安心呀~",
	"嗯~ 暖烘烘的，很舒服呢。",
	"再多夸夸我也可以哦~"
]

const GENERIC_SHY_LINES: PackedStringArray = [
	"诶……突然这样我会不好意思的啦！",
	"唔……请不要一直这么看着我呀……",
	"脸有点烫烫的呢……"
]

const GENERIC_POKE_LINES: PackedStringArray = [
	"呀！怎么突然戳我呀~",
	"好痒呀，别闹啦~",
	"嗯？是有什么事情想找我吗？"
]

const GENERIC_PICKUP_LINES: PackedStringArray = [
	"哇啊！突然被拎起来啦！",
	"诶诶，要带我去哪里呀？",
	"晃来晃去的，请小心一点哦~"
]

const GENERIC_DROP_LINES: PackedStringArray = [
	"呼~ 安全着陆啦！",
	"终于脚踏实地了呢~",
	"谢谢温柔地放我下来~"
]

@export var character_id: String = "hoshino"
@export var display_name: String = "星野"
@export var glb_path: String = "res://assets/characters/chibi.glb"
@export var target_body_height: float = 1.02
@export var move_speed: float = 2.05
@export var has_halo: bool = true
@export var accent_color: Color = Color("#F3A6C8")
@export var hidden_mesh_keywords: PackedStringArray = DEFAULT_HIDDEN_MESH_KEYWORDS.duplicate()
@export_multiline var llm_persona_prompt: String = DEFAULT_HOSHINO_PERSONA
@export var greeting_bubble: String = "呜嘿~ 早安呀，今天想一起做点什么呢？"

@export var pat_lines: PackedStringArray = DEFAULT_HOSHINO_PAT_LINES.duplicate()
@export var shy_lines: PackedStringArray = DEFAULT_HOSHINO_SHY_LINES.duplicate()
@export var poke_lines: PackedStringArray = DEFAULT_HOSHINO_POKE_LINES.duplicate()
@export var pickup_lines: PackedStringArray = DEFAULT_HOSHINO_PICKUP_LINES.duplicate()
@export var drop_lines: PackedStringArray = DEFAULT_HOSHINO_DROP_LINES.duplicate()

@export var home_space_id: String = "room_ako"
@export var school_or_club: String = "夏莱"
@export var wake_hour: float = 7.5
@export var sleep_hour: float = 22.5
@export var study_affinity: float = 1.0
@export var nap_affinity: float = 1.0
@export var snack_affinity: float = 1.0
@export var social_affinity: float = 1.0
@export var game_affinity: float = 1.0
@export var tea_coffee_affinity: float = 1.0
@export_range(0.7, 1.4) var stubbornness: float = 1.0
@export_range(-100.0, 100.0) var initial_player_affinity: float = 35.0
@export_multiline var core_persona_trait: String = ""
@export var daily_intention_pool: PackedStringArray = PackedStringArray()


static func create_hoshino_default() -> ChibiProfile:
	var profile: ChibiProfile = new()
	profile.character_id = "hoshino"
	profile.display_name = "星野"
	profile.glb_path = "res://assets/characters/chibi.glb"
	profile.target_body_height = 1.02
	profile.move_speed = 2.05
	profile.has_halo = true
	profile.accent_color = Color("#F3A6C8")
	profile.hidden_mesh_keywords = DEFAULT_HIDDEN_MESH_KEYWORDS.duplicate()
	profile.llm_persona_prompt = DEFAULT_HOSHINO_PERSONA
	profile.greeting_bubble = "呜嘿~ 早安呀，今天想一起做点什么呢？"
	profile.pat_lines = DEFAULT_HOSHINO_PAT_LINES.duplicate()
	profile.shy_lines = DEFAULT_HOSHINO_SHY_LINES.duplicate()
	profile.poke_lines = DEFAULT_HOSHINO_POKE_LINES.duplicate()
	profile.pickup_lines = DEFAULT_HOSHINO_PICKUP_LINES.duplicate()
	profile.drop_lines = DEFAULT_HOSHINO_DROP_LINES.duplicate()
	profile.school_or_club = "阿拜多斯·对策委员会"
	profile.wake_hour = 8.5
	profile.sleep_hour = 22.0
	profile.study_affinity = 0.75
	profile.nap_affinity = 1.50
	profile.snack_affinity = 1.35
	profile.social_affinity = 1.15
	profile.game_affinity = 1.00
	profile.tea_coffee_affinity = 1.05
	profile.stubbornness = 0.85
	profile.initial_player_affinity = 45.0
	profile.core_persona_trait = "星野慵懒随和，有前辈的从容，说话常带一句「呜嘿~」。喜欢在阳光里打盹，格外惦记焦糖布丁。"
	profile.daily_intention_pool = ["在太阳底下补个午觉", "留一口焦糖布丁到下午", "找个软靠垫", "散步看看今天的云", "睡前伸个懒腰"]
	return profile


static func create_ako_dress_default() -> ChibiProfile:
	var profile: ChibiProfile = new()
	profile.character_id = "ako_dress"
	profile.display_name = "亚子"
	profile.glb_path = "res://assets/characters/ako_dress.glb"
	profile.target_body_height = 1.04
	profile.move_speed = 2.05
	profile.has_halo = true
	profile.accent_color = Color("#5B8FF9")
	profile.hidden_mesh_keywords = DEFAULT_HIDDEN_MESH_KEYWORDS.duplicate()
	profile.llm_persona_prompt = DEFAULT_AKO_PERSONA
	profile.greeting_bubble = "早安。今天的行程和休息时间我已经替你排好了……咳，别只顾着发呆呀。"
	profile.pat_lines = DEFAULT_AKO_PAT_LINES.duplicate()
	profile.shy_lines = DEFAULT_AKO_SHY_LINES.duplicate()
	profile.poke_lines = DEFAULT_AKO_POKE_LINES.duplicate()
	profile.pickup_lines = DEFAULT_AKO_PICKUP_LINES.duplicate()
	profile.drop_lines = DEFAULT_AKO_DROP_LINES.duplicate()
	profile.school_or_club = "格黑娜·风纪委员会"
	profile.wake_hour = 7.2
	profile.sleep_hour = 22.5
	profile.study_affinity = 1.35
	profile.nap_affinity = 0.85
	profile.snack_affinity = 1.05
	profile.social_affinity = 1.05
	profile.game_affinity = 0.85
	profile.tea_coffee_affinity = 1.25
	profile.stubbornness = 1.18
	profile.initial_player_affinity = 35.0
	profile.core_persona_trait = "天雨亚子认真严谨，喜欢把事情排进日程。说话利落，常把关心藏在叮嘱里，偶尔会因一句直白的夸奖手足无措。"
	profile.daily_intention_pool = ["把便签按优先级排好", "泡一杯不过浓的红茶", "整理一页容易遗漏的笔记", "傍晚留十分钟看窗外", "提前核对明天的安排"]
	return profile


static func create_ako_uniform() -> ChibiProfile:
	var profile: ChibiProfile = create_ako_dress_default()
	profile.character_id = "ako_uniform"
	profile.display_name = "亚子(制服)"
	profile.glb_path = "res://assets/characters/ako.glb"
	profile.hidden_mesh_keywords = DEFAULT_HIDDEN_MESH_KEYWORDS.duplicate()
	return profile


static func create_hina_dress() -> ChibiProfile:
	var profile: ChibiProfile = new()
	profile.character_id = "hina_dress"
	profile.display_name = "日奈"
	profile.glb_path = "res://assets/characters/hina_dress.glb"
	profile.target_body_height = 1.00
	profile.move_speed = 1.98
	profile.has_halo = true
	profile.accent_color = Color("#9B7FD9")
	profile.hidden_mesh_keywords = DEFAULT_HIDDEN_MESH_KEYWORDS.duplicate()
	profile.llm_persona_prompt = DEFAULT_HINA_PERSONA
	profile.greeting_bubble = "……老师，亚子。这里很安静呢……能让我在这里稍微休息一会儿吗？"
	profile.pat_lines = DEFAULT_HINA_PAT_LINES.duplicate()
	profile.shy_lines = DEFAULT_HINA_SHY_LINES.duplicate()
	profile.poke_lines = DEFAULT_HINA_POKE_LINES.duplicate()
	profile.pickup_lines = DEFAULT_HINA_PICKUP_LINES.duplicate()
	profile.drop_lines = DEFAULT_HINA_DROP_LINES.duplicate()
	profile.home_space_id = "room_hina"
	profile.school_or_club = "格黑娜·风纪委员会"
	profile.wake_hour = 8.0
	profile.sleep_hour = 23.2
	profile.study_affinity = 0.90
	profile.nap_affinity = 1.45
	profile.snack_affinity = 1.05
	profile.social_affinity = 0.95
	profile.game_affinity = 0.80
	profile.tea_coffee_affinity = 1.30
	profile.stubbornness = 0.95
	profile.initial_player_affinity = 42.0
	profile.core_persona_trait = "空崎日奈沉稳克制，往往带着一点疲惫。喜欢安静小憩、喝温热的红茶，或把一首轻音乐从头听到尾。"
	profile.daily_intention_pool = ["安静听完一首曲子", "趁红茶还温热时喝完", "午后闭眼小睡一会儿", "把窗边留给安静的晚风", "今晚早点把灯调暗"]
	return profile


static func create_custom(config: Dictionary) -> ChibiProfile:
	var profile: ChibiProfile = new()
	profile.hidden_mesh_keywords = DEFAULT_HIDDEN_MESH_KEYWORDS.duplicate()
	if config.is_empty():
		return create_hoshino_default()

	var raw_id: Variant = config.get("character_id", "")
	var parsed_id: String = String(raw_id).strip_edges()
	if not parsed_id.is_empty():
		profile.character_id = parsed_id

	var is_hoshino: bool = (profile.character_id.to_lower() == "hoshino")

	var raw_name: Variant = config.get("display_name", "")
	var parsed_name: String = String(raw_name).strip_edges()
	if not parsed_name.is_empty():
		profile.display_name = parsed_name
	elif not is_hoshino:
		profile.display_name = profile.character_id

	if config.has("glb_path"):
		var parsed_glb: String = String(config.get("glb_path", profile.glb_path)).strip_edges()
		if not parsed_glb.is_empty():
			profile.glb_path = parsed_glb

	if config.has("target_body_height"):
		var raw_height: Variant = config.get("target_body_height", 1.02)
		profile.target_body_height = clampf(float(raw_height), 0.35, 2.50)

	if config.has("move_speed"):
		var raw_speed: Variant = config.get("move_speed", 2.05)
		profile.move_speed = clampf(float(raw_speed), 0.40, 6.00)

	if config.has("has_halo"):
		var raw_halo: Variant = config.get("has_halo", true)
		profile.has_halo = bool(raw_halo)

	if config.has("accent_color"):
		profile.accent_color = _parse_color(config.get("accent_color", profile.accent_color), profile.accent_color)

	if config.has("hidden_mesh_keywords"):
		var raw_hidden: Variant = config.get("hidden_mesh_keywords", null)
		if raw_hidden is PackedStringArray:
			profile.hidden_mesh_keywords = (raw_hidden as PackedStringArray).duplicate()
		elif raw_hidden is Array:
			var parsed_hidden: PackedStringArray = PackedStringArray()
			for item: Variant in (raw_hidden as Array):
				var kw: String = String(item).strip_edges().to_lower()
				if not kw.is_empty():
					parsed_hidden.append(kw)
			profile.hidden_mesh_keywords = parsed_hidden

	if config.has("llm_persona_prompt"):
		var parsed_persona: String = String(config.get("llm_persona_prompt", "")).strip_edges()
		if not parsed_persona.is_empty():
			profile.llm_persona_prompt = parsed_persona
	elif not is_hoshino:
		profile.llm_persona_prompt = (
			"你是住在温馨微缩盒景小屋里的 Q 版角色「%s」，把玩家当作亲近的朋友。"
			+ "你性格可爱自然、富有生活气息，喜欢在房间里放松、探索与陪伴玩家。回复请简短亲切。"
		) % profile.display_name

	if config.has("greeting_bubble"):
		var parsed_greeting: String = String(config.get("greeting_bubble", "")).strip_edges()
		if not parsed_greeting.is_empty():
			profile.greeting_bubble = parsed_greeting
	elif not is_hoshino:
		profile.greeting_bubble = "早安呀~ 我是%s，今天想一起做点什么呢？" % profile.display_name

	var fallback_pat: PackedStringArray = DEFAULT_HOSHINO_PAT_LINES if is_hoshino else GENERIC_PAT_LINES
	var fallback_shy: PackedStringArray = DEFAULT_HOSHINO_SHY_LINES if is_hoshino else GENERIC_SHY_LINES
	var fallback_poke: PackedStringArray = DEFAULT_HOSHINO_POKE_LINES if is_hoshino else GENERIC_POKE_LINES
	var fallback_pickup: PackedStringArray = DEFAULT_HOSHINO_PICKUP_LINES if is_hoshino else GENERIC_PICKUP_LINES
	var fallback_drop: PackedStringArray = DEFAULT_HOSHINO_DROP_LINES if is_hoshino else GENERIC_DROP_LINES

	profile.pat_lines = _parse_string_array(config.get("pat_lines", null), fallback_pat)
	profile.shy_lines = _parse_string_array(config.get("shy_lines", null), fallback_shy)
	profile.poke_lines = _parse_string_array(config.get("poke_lines", null), fallback_poke)
	profile.pickup_lines = _parse_string_array(config.get("pickup_lines", null), fallback_pickup)
	profile.drop_lines = _parse_string_array(config.get("drop_lines", null), fallback_drop)

	var home: Variant = config.get("home_space_id")
	if home is String and not String(home).strip_edges().is_empty():
		profile.home_space_id = String(home).strip_edges()
	var school: Variant = config.get("school_or_club")
	if school is String and not String(school).strip_edges().is_empty():
		profile.school_or_club = String(school).strip_edges()
	profile.wake_hour = _life_number(config.get("wake_hour"), 7.5, 0.0, 23.8)
	profile.sleep_hour = _life_number(config.get("sleep_hour"), 22.5, 0.0, 23.8)
	profile.study_affinity = _life_number(config.get("study_affinity"), 1.0, 0.0, 3.0)
	profile.nap_affinity = _life_number(config.get("nap_affinity"), 1.0, 0.0, 3.0)
	profile.snack_affinity = _life_number(config.get("snack_affinity"), 1.0, 0.0, 3.0)
	profile.social_affinity = _life_number(config.get("social_affinity"), 1.0, 0.0, 3.0)
	profile.game_affinity = _life_number(config.get("game_affinity"), 1.0, 0.0, 3.0)
	profile.tea_coffee_affinity = _life_number(config.get("tea_coffee_affinity"), 1.0, 0.0, 3.0)
	profile.stubbornness = _life_number(config.get("stubbornness"), 1.0, 0.7, 1.4)
	profile.initial_player_affinity = _life_number(config.get("initial_player_affinity"), 35.0, -100.0, 100.0)
	var persona: Variant = config.get("core_persona_trait")
	if persona is String:
		profile.core_persona_trait = String(persona).strip_edges()
	if profile.core_persona_trait.is_empty():
		profile.core_persona_trait = "「%s」习惯按自己的节奏生活，留意周围的小变化，喜欢在忙碌间隙找一点安静。" % profile.display_name
	profile.daily_intention_pool = _parse_string_array(config.get("daily_intention_pool"), PackedStringArray([
		"把桌面收拾清爽", "找一份想吃的小点心", "到窗边看看天气", "傍晚留一点清静时间",
	]))
	profile.daily_intention_pool = profile.daily_intention_pool.slice(0, 6)

	return profile


static func _life_number(raw_value: Variant, fallback: float, minimum: float, maximum: float) -> float:
	if raw_value is int or raw_value is float or (raw_value is String and String(raw_value).is_valid_float()):
		var value: float = float(raw_value)
		if is_finite(value):
			return clampf(value, minimum, maximum)
	return fallback


static func _parse_color(raw_val: Variant, fallback: Color) -> Color:
	if raw_val is Color:
		return raw_val as Color
	if raw_val is String:
		var s: String = (raw_val as String).strip_edges()
		if not s.is_empty():
			return Color.from_string(s, fallback)
	return fallback


static func _parse_string_array(raw_val: Variant, fallback: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	if raw_val is PackedStringArray:
		var src_packed: PackedStringArray = raw_val as PackedStringArray
		for line: String in src_packed:
			var trimmed: String = line.strip_edges()
			if not trimmed.is_empty():
				out.append(trimmed)
	elif raw_val is Array:
		var src_arr: Array = raw_val as Array
		for item: Variant in src_arr:
			var trimmed: String = String(item).strip_edges()
			if not trimmed.is_empty():
				out.append(trimmed)
	if out.is_empty():
		return fallback.duplicate()
	return out
