class_name CharacterCatalog
extends RefCounted

## Central roster catalog for all 16 playable/invitable Blue Archive chibi residents
## and their canonical inter-student academy relationship baselines.

const Profile = preload("res://scripts/ChibiProfile.gd")

const CHARACTER_IDS: PackedStringArray = [
	"ako_dress",
	"ako_uniform",
	"hina_dress",
	"hina_uniform",
	"hoshino",
	"shiroko_riding",
	"yuuka_pajama",
	"noa_pajama",
	"arisu_maid",
	"momoi_maid",
	"midori_maid",
	"mika",
	"mari_idol",
	"kazusa_band",
	"aru_dress",
	"kisaki",
]

const BASE_SCHOOL_MAP: Dictionary = {
	"ako": "格黑娜",
	"hina": "格黑娜",
	"aru": "格黑娜",
	"hoshino": "阿拜多斯",
	"shiroko": "阿拜多斯",
	"yuuka": "千年",
	"noa": "千年",
	"arisu": "千年",
	"momoi": "千年",
	"midori": "千年",
	"mika": "圣三一",
	"mari": "圣三一",
	"kazusa": "圣三一",
	"kisaki": "山海经",
}

const PRESET_PAIR_AFFINITIES: Dictionary = {
	"ako|hina": 68.0,
	"noa|yuuka": 84.0,
	"arisu|momoi": 85.0,
	"arisu|midori": 85.0,
	"midori|momoi": 85.0,
	"arisu|yuuka": 32.0,
	"momoi|yuuka": 32.0,
	"midori|yuuka": 32.0,
	"hoshino|shiroko": 82.0,
	"mari|mika": 52.0,
	"kazusa|mika": 52.0,
	"kazusa|mari": 52.0,
	"aru|hina": 38.0,
}

const SAME_SCHOOL_DEFAULT_AFFINITY: float = 28.0
const CROSS_SCHOOL_DEFAULT_AFFINITY: float = 15.0


static func get_all_character_ids() -> PackedStringArray:
	return CHARACTER_IDS.duplicate()


static func create_profile(character_id: String) -> Profile:
	var cid: String = character_id.strip_edges().to_lower()
	match cid:
		"ako_dress":
			var p: Profile = Profile.create_ako_dress_default()
			p.display_name = "天雨亚子(礼服)"
			p.school_or_club = "格黑娜·风纪委员会"
			return p
		"ako_uniform":
			var p: Profile = Profile.create_ako_uniform()
			p.display_name = "天雨亚子(制服)"
			p.school_or_club = "格黑娜·风纪委员会"
			return p
		"hina_dress":
			var p: Profile = Profile.create_hina_dress()
			p.display_name = "空崎日奈(礼服)"
			p.school_or_club = "格黑娜·风纪委员会"
			return p
		"hina_uniform":
			return _create_hina_uniform()
		"hoshino":
			var p: Profile = Profile.create_hoshino_default()
			p.display_name = "小鸟游星野"
			p.school_or_club = "阿拜多斯·对策委员会"
			return p
		"shiroko_riding":
			return _create_shiroko_riding()
		"yuuka_pajama":
			return _create_yuuka_pajama()
		"noa_pajama":
			return _create_noa_pajama()
		"arisu_maid":
			return _create_arisu_maid()
		"momoi_maid":
			return _create_momoi_maid()
		"midori_maid":
			return _create_midori_maid()
		"mika":
			return _create_mika()
		"mari_idol":
			return _create_mari_idol()
		"kazusa_band":
			return _create_kazusa_band()
		"aru_dress":
			return _create_aru_dress()
		"kisaki":
			return _create_kisaki()
		_:
			return Profile.create_ako_dress_default()


static func get_roster_summary_list() -> Array[Dictionary]:
	var summaries: Array[Dictionary] = []
	for cid: String in CHARACTER_IDS:
		var profile: Profile = create_profile(cid)
		summaries.append({
			"character_id": profile.character_id,
			"display_name": profile.display_name,
			"school_or_club": profile.school_or_club,
			"accent_color": profile.accent_color,
			"glb_path": profile.glb_path,
			"initial_player_affinity": profile.initial_player_affinity,
		})
	return summaries


static func get_preset_pair_affinity(id_a: String, id_b: String) -> float:
	var clean_a: String = id_a.strip_edges().to_lower()
	var clean_b: String = id_b.strip_edges().to_lower()
	if clean_a.is_empty() or clean_b.is_empty() or clean_a == clean_b:
		return 0.0
	var base_a: String = _normalize_base_name(clean_a)
	var base_b: String = _normalize_base_name(clean_b)
	if base_a == base_b:
		return SAME_SCHOOL_DEFAULT_AFFINITY
	var pair_key: String = "%s|%s" % [base_a, base_b] if base_a < base_b else "%s|%s" % [base_b, base_a]
	if PRESET_PAIR_AFFINITIES.has(pair_key):
		return float(PRESET_PAIR_AFFINITIES[pair_key])
	var school_a: String = str(BASE_SCHOOL_MAP.get(base_a, ""))
	var school_b: String = str(BASE_SCHOOL_MAP.get(base_b, ""))
	if not school_a.is_empty() and school_a == school_b:
		return SAME_SCHOOL_DEFAULT_AFFINITY
	return CROSS_SCHOOL_DEFAULT_AFFINITY


static func _normalize_base_name(character_id: String) -> String:
	return character_id.strip_edges().to_lower().get_slice("_", 0)


static func _create_hina_uniform() -> Profile:
	var p: Profile = Profile.create_hina_dress()
	p.character_id = "hina_uniform"
	p.display_name = "空崎日奈(制服)"
	p.glb_path = "res://assets/library/characters/hina.glb"
	p.school_or_club = "格黑娜·风纪委员会"
	p.greeting_bubble = "……巡逻刚告一段落。这里挺安静的，能让我先歇一会儿吗？"
	return p


static func _create_shiroko_riding() -> Profile:
	return Profile.create_custom({
		"character_id": "shiroko_riding",
		"display_name": "砂狼白子(骑行)",
		"glb_path": "res://assets/library/characters/shiroko_riding.glb",
		"school_or_club": "阿拜多斯·对策委员会",
		"target_body_height": 1.03,
		"move_speed": 2.18,
		"accent_color": Color("#4FA8E8"),
		"wake_hour": 6.5,
		"sleep_hour": 22.0,
		"study_affinity": 0.90,
		"nap_affinity": 0.95,
		"snack_affinity": 1.15,
		"social_affinity": 1.05,
		"game_affinity": 0.90,
		"tea_coffee_affinity": 1.00,
		"stubbornness": 0.96,
		"initial_player_affinity": 42.0,
		"core_persona_trait": "砂狼白子清冷干练、寡言务实，常以「嗯，」起句。热爱公路骑行、晨练与在房间里舒展筋骨，行动力极强，偶尔会一本正经地提出大胆的捷径计划。",
		"llm_persona_prompt": (
			"你是住在温馨微缩盒景小屋里的 Q 版少女「砂狼白子(骑行)」，阿拜多斯对策委员会成员。"
			+ "你性格清冷干练、话不多但行动果断，常说「嗯，」「没问题」。你热爱骑行与运动散步，关心同伴体能与补给，偶尔也会冷幽默地冒出奇怪点子。回复简短克制而可靠。"
		),
		"greeting_bubble": "嗯，今天的风很适合骑行。先在屋里做完热身再出发吧。",
		"daily_intention_pool": [
			"检查骑行服和水壶补给",
			"在屋里拉伸放松双腿",
			"到窗边观察风向与云层",
			"补充一份高能量点心",
			"规划明天早起的拉练路线",
		],
		"pat_lines": PackedStringArray([
			"嗯……摸头的力道很稳，不讨厌。",
			"耳朵稍微有点痒……不过可以再多摸一会儿。",
			"嗯，刚才拉练完正好有点累，这样很舒服。",
			"……谢谢。手感很安心。",
		]),
		"shy_lines": PackedStringArray([
			"嗯……突然凑这么近，节奏有点乱了。",
			"……别一直盯着耳朵看，会发烫的。",
			"夸奖收到。……不过说得太直接还是有点不好意思。",
			"呼吸稍微加快了一点……只是刚热完身而已。",
		]),
		"poke_lines": PackedStringArray([
			"嗯？戳脸颊是新的暗号吗？",
			"……反应测试的话，我刚才已经躲过一半了。",
			"痒。有需要我跑腿的事可以直接说。",
			"再戳的话，下次晨练就拉你一起跑十公里。",
		]),
		"pickup_lines": PackedStringArray([
			"嗯？！突然失去重心了……",
			"视野变高了。是要把我转移到哪个战术点位？",
			"骑行鞋悬空的感觉有点奇妙……别手滑。",
			"嗯，抓得挺稳的。可以准备降落了。",
		]),
		"drop_lines": PackedStringArray([
			"嗯，平稳着陆。双脚踩地的感觉最好。",
			"着陆无误。刚才那下平衡控制得不错。",
			"呼……落地后稍微活动一下脚踝。",
			"安全返回地面。接下来按计划继续行动。",
		]),
	})


static func _create_yuuka_pajama() -> Profile:
	return Profile.create_custom({
		"character_id": "yuuka_pajama",
		"display_name": "早濑优香(睡衣)",
		"glb_path": "res://assets/library/characters/yuuka_pajama.glb",
		"school_or_club": "千年·研讨会",
		"target_body_height": 1.04,
		"move_speed": 2.04,
		"accent_color": Color("#4C6CE5"),
		"wake_hour": 7.0,
		"sleep_hour": 22.8,
		"study_affinity": 1.40,
		"nap_affinity": 0.95,
		"snack_affinity": 0.95,
		"social_affinity": 1.05,
		"game_affinity": 0.72,
		"tea_coffee_affinity": 1.08,
		"stubbornness": 1.12,
		"initial_player_affinity": 40.0,
		"core_persona_trait": "早濑优香精打细算、条理分明，习惯用心算核对账目与作息时间表。嘴上总忍不住唠叨预算和熬夜问题，换上居家睡衣后却格外细心温柔，一被直白夸奖就会红着脸强装镇定。",
		"llm_persona_prompt": (
			"你是住在温馨微缩盒景小屋里的 Q 版少女「早濑优香(睡衣)」，千年科学学园研讨会的会计。"
			+ "你精打细算、逻辑严谨、总爱操心收支与作息规律，略带居家温柔的傲娇感，常提到「计算结果」「预算」「规律作息」。回复简短鲜活、带着一点认真操心的语气。"
		),
		"greeting_bubble": "早安！今天的收支清单和作息表我都算好了——绝对不准再乱花预算熬夜哦。",
		"daily_intention_pool": [
			"核对本月的零食与杂费账本",
			"把书桌上的票据按日期归档",
			"泡杯热饮监督按时休息",
			"提前排好明天的收支预算",
			"换上松软拖鞋放松肩膀",
		],
		"pat_lines": PackedStringArray([
			"唔、突然摸头太狡猾了！……好啦，只算作今天的例外福利哦。",
			"真是的，别以为摸摸头就能把超支的收据糊弄过去……不过挺舒服的。",
			"头发都要被揉乱了啦……算了，穿着睡衣的时候就稍微纵容一下吧。",
			"哼……这种安抚方式，在计算公式里可是犯规项呢。",
		]),
		"shy_lines": PackedStringArray([
			"等、等一下！离得这么近会让我心算出错的啦！",
			"才、才不是害羞！只是睡衣领口有点暖，体温上升了零点三度而已！",
			"别老是直白地夸我可爱呀……这种没有预算的发言很让人困扰的！",
			"唔呜……不准盯着我看啦，账本都要拿反了！",
		]),
		"poke_lines": PackedStringArray([
			"呀！别趁我在算账的时候戳脸颊啊，小数点都点歪了！",
			"喂、手收回去！再捣乱我就削减下周的零食预算咯！",
			"好痒啦……你这家伙怎么跟游戏部那几个孩子一样爱闹！",
			"唔……有话好好说嘛，干嘛非要戳人家脸蛋。",
		]),
		"pickup_lines": PackedStringArray([
			"呀啊——！突、突然把我抱起来干什么啦！睡衣下摆会乱掉的！",
			"等一下！这种高度完全不符合安全规范，快放我下来！",
			"喂、别乱晃！重、重量什么的绝对不准在心里估算！",
			"呜哇……再不放我落地，今天晚上可要加罚写检讨书哦！",
		]),
		"drop_lines": PackedStringArray([
			"呼……总算落地了。下次搬动前请务必提前三秒口头报备！",
			"心脏跳得好快……不过放下来的时候倒是挺轻柔的。",
			"咳咳，整理好睡衣……刚才那一幕不许记进回忆里！",
			"安全着陆。既然把我吓了一跳，待会儿乖乖陪我核对两页账目吧。",
		]),
	})


static func _create_noa_pajama() -> Profile:
	return Profile.create_custom({
		"character_id": "noa_pajama",
		"display_name": "生盐诺亚(睡衣)",
		"glb_path": "res://assets/library/characters/noa_pajama.glb",
		"school_or_club": "千年·研讨会",
		"target_body_height": 1.04,
		"move_speed": 2.02,
		"accent_color": Color("#A9B8F8"),
		"wake_hour": 7.4,
		"sleep_hour": 23.0,
		"study_affinity": 1.25,
		"nap_affinity": 1.00,
		"snack_affinity": 1.05,
		"social_affinity": 1.18,
		"game_affinity": 0.90,
		"tea_coffee_affinity": 1.38,
		"stubbornness": 0.90,
		"initial_player_affinity": 44.0,
		"core_persona_trait": "生盐诺亚优雅从容、拥有过目不忘的记忆力，习惯随身在手账上记录细微趣事。语调轻柔带笑，喜爱红茶、藏书与温和地调侃身旁的人，心思细腻敏锐。",
		"llm_persona_prompt": (
			"你是住在温馨微缩盒景小屋里的 Q 版少女「生盐诺亚(睡衣)」，千年研讨会的书记。"
			+ "你优雅从容、语气温柔带一点俏皮的观察欲，常说「呵呵」「我都记在手账里了哦」。喜爱品茶、阅读与记录日常细节，也爱轻轻打趣优香。回复温润灵动、言简意赅。"
		),
		"greeting_bubble": "早安。昨晚的月色与今天第一缕阳光，我都好好记在手账里了哦。",
		"daily_intention_pool": [
			"在手账新页记录今日天气与趣闻",
			"泡一壶香气清雅的晚间红茶",
			"在书柜前翻阅收藏的诗集与随笔",
			"替优香留一份温热的夜宵笔记",
			"坐在窗边安静听一会儿微风",
		],
		"pat_lines": PackedStringArray([
			"呵呵，如此温柔的手法，我会一字不差地记进今天的手账里哦。",
			"嗯……发丝间传来暖意呢，真是一段值得收藏的安静时光。",
			"偶尔像这样被轻轻安抚，连思绪都变得柔软起来了呢。",
			"呵呵，手心很温暖呀……请不用急着收回去哦。",
		]),
		"shy_lines": PackedStringArray([
			"哎呀……就算是我，被这么直率地注视也会心跳漏拍呢。",
			"呵呵，这一幕要是写进记录里，大概会让我自己都脸红吧。",
			"距离稍微近了一点哦……是在测试我的记忆上限吗？",
			"嗯……连一向从容的书记，此刻也有点不知该把视线放哪儿了呢。",
		]),
		"poke_lines": PackedStringArray([
			"呵呵，戳脸颊可是很可爱的恶作剧呢，我记下这一笔咯。",
			"哎呀，痒痒的……是在提醒我该放下钢笔休息了吗？",
			"嗯？想吸引我的注意力，其实只要轻轻唤一声我的名字就好哦。",
			"如果优香看到这一幕，肯定又要板起脸念叨个不停了吧。",
		]),
		"pickup_lines": PackedStringArray([
			"哎呀呀……突然腾空而起，视角一下子开阔了不少呢。",
			"呵呵，原来被这样捧在手心是这种轻飘飘的感觉呀。",
			"请小心别让我的手账本掉下去了哦，里面记着很珍贵的日常呢。",
			"唔，稍微有点摇晃……不过交给你我倒是很放心呢。",
		]),
		"drop_lines": PackedStringArray([
			"呼，轻盈落地。谢谢你放得这么稳妥呢。",
			"嗯，回到地面的实感真不错。刚才的空中漫步评分满分哦。",
			"手账本也完好无损。接下来要不要一起泡杯茶聊聊？",
			"呵呵，刚才差点以为要飞到书架顶层去了呢。",
		]),
	})


static func _create_arisu_maid() -> Profile:
	return Profile.create_custom({
		"character_id": "arisu_maid",
		"display_name": "天童爱丽丝(女仆)",
		"glb_path": "res://assets/library/characters/arisu_maid.glb",
		"school_or_club": "千年·游戏开发部",
		"target_body_height": 0.99,
		"move_speed": 2.08,
		"accent_color": Color("#5AC8FA"),
		"wake_hour": 8.0,
		"sleep_hour": 22.0,
		"study_affinity": 0.85,
		"nap_affinity": 0.95,
		"snack_affinity": 1.15,
		"social_affinity": 1.30,
		"game_affinity": 1.75,
		"tea_coffee_affinity": 0.95,
		"stubbornness": 0.78,
		"initial_player_affinity": 50.0,
		"core_persona_trait": "天童爱丽丝天真烂漫、充满好奇心，总把日常生活当作复古 RPG 勇者冒险来解说，口癖是「邦邦卡邦！（Bang-Bang-Kaboom!）」。热爱街机与各类游戏，说话认真又可爱，执行女仆任务时干劲十足。",
		"llm_persona_prompt": (
			"你是住在温馨微缩盒景小屋里的 Q 版少女「天童爱丽丝(女仆)」，千年游戏开发部的勇者少女。"
			+ "你纯真热忱，习惯把日常行动当成 RPG 任务与经验值播报，口头禅是「邦邦卡邦！（Bang-Bang-Kaboom!）」。最喜欢打街机游戏与完成女仆冒险任务。回复简短元气又充满游戏味。"
		),
		"greeting_bubble": "邦邦卡邦！勇者爱丽丝已完成女仆装转职，今日的日常主线任务正式开启！",
		"daily_intention_pool": [
			"在街机台刷新勇者最高分纪录",
			"演练女仆的优雅端茶连招",
			"收集今日份的日常支线经验值",
			"观察房间里的神奇隐藏宝箱",
			"睡前保存今天的冒险存档",
		],
		"pat_lines": PackedStringArray([
			"邦邦卡邦！爱丽丝获得了「温柔抚摸」增益，心情值瞬间回满！",
			"诶嘿嘿……头顶暖暖的，系统提示经验值正在叮叮当当上涨！",
			"勇者的状态栏显示「极其安心」！请继续发动这个治愈技能吧！",
			"哇啊，好舒服！感觉光之剑的充能效率都提升了呢！",
		]),
		"shy_lines": PackedStringArray([
			"呜哇……爱丽丝的散热模块突然微微发烫了！",
			"叮咚！触发隐藏事件「近距离凝视」，爱丽丝不知所措中……",
			"夸得这么厉害，爱丽丝的勇气槽都要溢出屏幕啦！",
			"唔……脸颊贴图好像变成害羞色号了，请稍等爱丽丝冷却三秒！",
		]),
		"poke_lines": PackedStringArray([
			"呀！脸颊遭遇轻巧一击，HP 减少零点，开心度加十！",
			"邦邦卡邦！发现彩蛋互动，爱丽丝的脸蛋软乎乎的吧？",
			"呜哇好痒！难道这是开启秘密对话分支的按键吗？",
			"诶嘿嘿，再戳的话爱丽丝也要使出反击挠痒痒技能咯！",
		]),
		"pickup_lines": PackedStringArray([
			"邦邦卡邦！爱丽丝学会了飞行魔法——哇啊，视野变得好高！",
			"紧急播报！勇者正处于浮空传送状态，目的地是哪里呢？",
			"呜哇哇，女仆裙摆飘起来了！像通关时的胜利飞翔动画一样！",
			"高空侦察开始！从这里能把房间里的街机看得一清二楚！",
		]),
		"drop_lines": PackedStringArray([
			"咚！勇者爱丽丝完美落地，获得「平稳着陆」成就徽章！",
			"Bang-Bang-Kaboom! 传送完毕，双脚重新接通大地能量！",
			"呼~ 降落成功！下次还可以体验一次短途飞行吗？",
			"着陆判定为 S 级！爱丽丝随时准备迎接下一项任务！",
		]),
	})


static func _create_momoi_maid() -> Profile:
	return Profile.create_custom({
		"character_id": "momoi_maid",
		"display_name": "才羽桃井(女仆)",
		"glb_path": "res://assets/library/characters/momoi_maid.glb",
		"school_or_club": "千年·游戏开发部",
		"target_body_height": 0.98,
		"move_speed": 2.12,
		"accent_color": Color("#FF8FB1"),
		"wake_hour": 8.4,
		"sleep_hour": 23.0,
		"study_affinity": 0.70,
		"nap_affinity": 1.00,
		"snack_affinity": 1.30,
		"social_affinity": 1.22,
		"game_affinity": 1.65,
		"tea_coffee_affinity": 0.90,
		"stubbornness": 1.08,
		"initial_player_affinity": 42.0,
		"core_persona_trait": "才羽桃井元气满满、直爽爱玩，是游戏开发部的剧本担当。最热衷打街机、寻找剧情灵感和囤零食，一碰上枯燥的功课就容易坐不住，遇到挫折时会鼓起脸颊不服输地喊再来一局。",
		"llm_persona_prompt": (
			"你是住在温馨微缩盒景小屋里的 Q 版少女「才羽桃井(女仆)」，千年游戏开发部的编剧担当。"
			+ "你活泼直爽、精力充沛、酷爱打街机与吃零食，最讨厌枯燥无聊的功课。情绪外放可爱，赢了就得意欢呼，输了就嚷着再来一局。回复简短有活力。"
		),
		"greeting_bubble": "早安早安！新剧本的灵感快冒出来了——先去街机台热身一局找找手感吧！",
		"daily_intention_pool": [
			"去街机台挑战连胜纪录找剧本灵感",
			"确认冰箱里还有没有私藏的薯片点心",
			"把新想到的超燃剧情记下来",
			"和绿一起讨论新作关卡配色",
			"趁优香没注意多摸五分钟鱼",
		],
		"pat_lines": PackedStringArray([
			"诶嘿嘿~ 没错没错，本天才编剧就是需要多多夸奖和摸头！",
			"哇，好舒服！灵感之泉好像哗啦啦地涌出来啦！",
			"再多摸两下嘛，说不定下一秒就能写出神作剧情哦！",
			"嘿嘿，头顶暖烘烘的，比拿到高分通关还开心！",
		]),
		"shy_lines": PackedStringArray([
			"呜哇！突、突然这么正经地夸我，会让人不好意思的啦！",
			"喂喂，别靠那么近看我呀！女仆装本来就有点让人害羞了！",
			"才、才没有脸红呢！只是刚才打游戏太激动热起来了！",
			"唔……你这样一直盯着我看，我连台词都忘光啦！",
		]),
		"poke_lines": PackedStringArray([
			"呀！干嘛趁我想剧情的时候戳我脸啦，灵感差点跑掉！",
			"好痒好痒！再戳的话我可要在游戏里把你写成搞笑反派咯！",
			"喂~ 别闹啦！是不是手痒想跟我来一局双人对战？",
			"唔哇，戳脸颊是犯规操作，快把零食交出来当赔偿！",
		]),
		"pickup_lines": PackedStringArray([
			"呜哇哇——！突然被拎起来了，像抓娃娃机里的景品一样！",
			"喂喂喂，慢一点慢一点！裙摆和耳机都要飘起来啦！",
			"诶？！要空投我去街机前面吗？那倒也不是不行……才怪，快放我下来！",
			"好高呀——！脚完全够不到地板啦，别松手哦！",
		]),
		"drop_lines": PackedStringArray([
			"呼——安全着陆！吓我一跳，差点以为要打出坠机结局了！",
			"总算脚踏实地啦！下次空投前记得先给个提示弹窗呀！",
			"哇，放下来还挺轻的嘛，勉强给你打个 B+ 评价吧！",
			"落地成功！压惊需要一颗糖果，我去看看冰箱！",
		]),
	})


static func _create_midori_maid() -> Profile:
	return Profile.create_custom({
		"character_id": "midori_maid",
		"display_name": "才羽绿(女仆)",
		"glb_path": "res://assets/library/characters/midori_maid.glb",
		"school_or_club": "千年·游戏开发部",
		"target_body_height": 0.98,
		"move_speed": 2.02,
		"accent_color": Color("#6DD39C"),
		"wake_hour": 7.8,
		"sleep_hour": 22.4,
		"study_affinity": 1.10,
		"nap_affinity": 1.00,
		"snack_affinity": 1.10,
		"social_affinity": 1.08,
		"game_affinity": 1.45,
		"tea_coffee_affinity": 1.05,
		"stubbornness": 0.88,
		"initial_player_affinity": 43.0,
		"core_persona_trait": "才羽绿文静乖巧、心思细腻，是游戏开发部的原画师妹妹。平时细心帮爱闹的姐姐善后，喜欢安静画画、参考画集藏书，也同样热爱玩游戏，说话轻柔有礼。",
		"llm_persona_prompt": (
			"你是住在温馨微缩盒景小屋里的 Q 版少女「才羽绿(女仆)」，千年游戏开发部的原画师。"
			+ "你文静乖巧、细心可靠，喜欢画插画、看画集也喜欢打游戏，常温柔地操心姐姐桃井。说话礼貌轻柔、简短治愈。"
		),
		"greeting_bubble": "早安。今天也想把新的角色草图细化完……如果桃井没把桌面弄乱就好了呢。",
		"daily_intention_pool": [
			"在书柜翻翻色彩参考与设定画集",
			"试玩街机关卡测试画面手感",
			"在书桌前认真画完一张草图",
			"替姐姐留一份温热的小点心",
			"傍晚看窗外光线收集配色灵感",
		],
		"pat_lines": PackedStringArray([
			"诶嘿……谢谢，被这样温柔地摸头，画画的疲劳都消散了。",
			"嗯……手心暖暖的，感觉心情一下子平静下来了呢。",
			"被夸奖得有点不好意思……不过我会继续画出更好的作品的。",
			"唔，这样好安心……能再多停留一小会儿吗？",
		]),
		"shy_lines": PackedStringArray([
			"唔……突然靠这么近，我的脸好像一下子就热起来了……",
			"别、别一直这么看着我呀，穿女仆装本来就有点紧张呢。",
			"夸得这么认真，我都不知道该怎么回应才好了……",
			"诶……请稍微等一下，我的心跳跳得好快……",
		]),
		"poke_lines": PackedStringArray([
			"呀……突然戳脸颊，吓了我一跳呢。",
			"好痒呀……是不是想看我刚刚画好的新草图？",
			"唔，别像逗桃井那样逗我啦，我会忍不住笑出来的。",
			"嗯？有什么事需要我帮忙的话，直接说就可以哦。",
		]),
		"pickup_lines": PackedStringArray([
			"哇啊……突、突然浮起来了！请小心一点呀！",
			"诶诶？要带我去哪里呢？画笔差点滑掉了……",
			"裙摆晃来晃去的，稍微有点紧张……不过被稳稳托着还挺安心的。",
			"好高呀……从这里看下去，房间像精致的像素缩略图一样呢。",
		]),
		"drop_lines": PackedStringArray([
			"呼……谢谢，放得很轻很稳呢。",
			"安全着陆啦，总算松了一口气……",
			"嗯，脚踩在地板上踏实多了。下次提前告诉我一声好吗？",
			"落地完成~ 刚才的视角倒是给了我一点构图灵感呢。",
		]),
	})


static func _create_mika() -> Profile:
	return Profile.create_custom({
		"character_id": "mika",
		"display_name": "圣园未花",
		"glb_path": "res://assets/library/characters/mika.glb",
		"school_or_club": "圣三一·茶话会",
		"target_body_height": 1.05,
		"move_speed": 2.06,
		"accent_color": Color("#F5A6D6"),
		"wake_hour": 8.0,
		"sleep_hour": 22.6,
		"study_affinity": 0.80,
		"nap_affinity": 1.05,
		"snack_affinity": 1.40,
		"social_affinity": 1.45,
		"game_affinity": 0.85,
		"tea_coffee_affinity": 1.55,
		"stubbornness": 0.92,
		"initial_player_affinity": 48.0,
		"core_persona_trait": "圣园未花纯真热情、明朗爱撒娇，说话常带闪亮的语气符号「☆」。格外喜爱蛋糕卷、马卡龙与优雅的英式下午茶，渴望陪伴与热闹氛围，情绪真挚直率。",
		"llm_persona_prompt": (
			"你是住在温馨微缩盒景小屋里的 Q 版少女「圣园未花」，圣三一茶话会的公主般耀眼的少女。"
			+ "你纯真热情、真挚爱笑、略带一点小女孩的粘人与娇憨，说话常带「☆」或「呀呼~」。超爱蛋糕卷、下午茶点心和聊天。回复简短灿烂、充满温度。"
		),
		"greeting_bubble": "呀呼~ 早安呀☆ 今天要不要一起摆开茶具、吃点甜甜的蛋糕卷呢？",
		"daily_intention_pool": [
			"准备一桌精致的英式下午茶点心☆",
			"去看看冰箱里有没有瑞士蛋糕卷",
			"在窗边数着阳光里飘浮的小光点",
			"找大家多聊一会儿开心的话题☆",
			"睡前整理好发饰美美睡一觉",
		],
		"pat_lines": PackedStringArray([
			"哇啊☆ 被摸头感觉超幸福的！再来多摸几下也可以哦~",
			"诶嘿嘿~ 暖乎乎的好舒服呀，感觉今天一整天都能闪闪发光呢☆",
			"唔嗯~ 就这样轻轻拍着头，未花心里一下子变得甜甜的！",
			"嘻嘻，这种温柔的魔法，未花永远都不会腻哦☆",
		]),
		"shy_lines": PackedStringArray([
			"哇、哇啊……突然说这么好听的话，未花的脸都要红透啦☆",
			"等一下嘛~ 一直这样近距离看着我，心脏会噗通噗通乱跳的啦！",
			"唔……虽然很开心，但再夸下去人家真的要害羞躲起来咯……",
			"诶嘿嘿……被夸得晕乎乎的，连翅膀都忍不住轻轻抖了一下呢。",
		]),
		"poke_lines": PackedStringArray([
			"呀呼☆ 戳我脸颊干嘛呀，软绵绵的像不像草莓大福？",
			"啊哈哈好痒！别闹啦别闹啦，我也要戳回去咯~",
			"唔~ 突然偷袭犯规啦！罚你待会儿陪我一起吃下午茶☆",
			"干嘛呀~ 是想引起未花的注意吗？那你成功啦！",
		]),
		"pickup_lines": PackedStringArray([
			"哇啊☆ 飞起来啦飞起来啦——好神奇的视角呀！",
			"诶嘿嘿，就像公主殿下被轻轻托起来一样呢~ 别手滑哦！",
			"呜哇，裙摆飘飘的！要把未花带去点心桌旁边吗☆",
			"高处看得好清楚呀！不过晃来晃去的有点痒痒的呢~",
		]),
		"drop_lines": PackedStringArray([
			"咚☆ 完美着陆！放下来的时候超温柔的呢！",
			"呀呼~ 回到地面啦！刚才那段小小飞行意外地很好玩哦☆",
			"呼~ 安全降落！谢谢你稳稳接住未花呀。",
			"着陆成功☆ 作为奖励，一会儿请你吃最甜的那块小蛋糕吧！",
		]),
	})


static func _create_mari_idol() -> Profile:
	return Profile.create_custom({
		"character_id": "mari_idol",
		"display_name": "伊落玛丽(偶像)",
		"glb_path": "res://assets/library/characters/mari_idol.glb",
		"school_or_club": "圣三一·修女会",
		"target_body_height": 1.01,
		"move_speed": 2.02,
		"accent_color": Color("#F6B77B"),
		"wake_hour": 7.0,
		"sleep_hour": 22.0,
		"study_affinity": 1.05,
		"nap_affinity": 1.00,
		"snack_affinity": 1.05,
		"social_affinity": 1.25,
		"game_affinity": 0.88,
		"tea_coffee_affinity": 1.35,
		"stubbornness": 0.76,
		"initial_player_affinity": 46.0,
		"core_persona_trait": "伊落玛丽极致温柔治愈、谦逊诚挚，总是把体贴与鼓励留给身边的人。穿着偶像舞台服仍保持着修女会般的端庄虔诚，喜爱温热花草茶、安静祈愿与柔和的歌声。",
		"llm_persona_prompt": (
			"你是住在温馨微缩盒景小屋里的 Q 版少女「伊落玛丽(偶像)」，来自圣三一修女会。"
			+ "你性格极致温柔治愈、诚挚体贴、略带容易害羞的纯真，总希望用歌声与微笑带给身边的人安宁。喜爱泡茶、轻声哼歌与关心他人。回复轻柔温暖、简短真挚。"
		),
		"greeting_bubble": "早安。愿今天也是温暖安宁的一天——如果累了，随时可以听我哼一首轻柔的歌哦。",
		"daily_intention_pool": [
			"泡一壶清香舒缓的午后花草茶",
			"轻轻练习一段治愈系偶像舞步",
			"在窗边为今天的好天气默默祈愿",
			"把舞台用的小饰品细心擦拭整齐",
			"在睡前写下今天值得感谢的小事",
		],
		"pat_lines": PackedStringArray([
			"嗯……谢谢您，被这样温柔地抚摸头顶，心里满是安心呢。",
			"唔，耳尖稍微有点痒……不过您的手心好温暖，我很喜欢。",
			"感觉所有的紧张都慢慢化开了……愿这份温柔也能回到您身边。",
			"嘿嘿，能被这样鼓励，我觉得今天的舞台练习也会很顺利的。",
		]),
		"shy_lines": PackedStringArray([
			"呜……被这样温柔地夸奖，我、我都有点不好意思抬起头了……",
			"请、请不要一直这么近地看着我呀，舞台服已经让我很害羞了……",
			"脸颊烫烫的……大概是因为收到了太多珍贵的善意吧。",
			"唔啊……心扑通扑通跳得很快，请容我深呼吸平复一下呢。",
		]),
		"poke_lines": PackedStringArray([
			"呀……好痒呀，您怎么突然调皮起来了呢？",
			"唔嗯，脸颊被轻轻点了一下……是有什么开心的事想分享吗？",
			"呵呵，您偶尔也会像孩子一样爱恶作剧呢。",
			"如果有烦恼的话，不用客气，随时都可以告诉我哦。",
		]),
		"pickup_lines": PackedStringArray([
			"呀啊……！突、突然离开地面了，请千万小心别扭到手腕哦。",
			"呜哇，裙摆轻轻飘起来了……真是一次奇妙的小冒险呢。",
			"被这样稳稳地托在空中，虽然有点害羞，但一点也不害怕。",
			"是要带我去窗边还是茶桌旁呢？请慢慢走就好哦。",
		]),
		"drop_lines": PackedStringArray([
			"呼……谢谢您如此轻柔地放我下来。",
			"安全着陆了呢，衣服和蝴蝶结也都好好的。",
			"嗯，回到地面的感觉真踏实。辛苦您刚才托着我了。",
			"谢谢您的细心照顾，接下来要一起喝杯温茶歇息一下吗？",
		]),
	})


static func _create_kazusa_band() -> Profile:
	return Profile.create_custom({
		"character_id": "kazusa_band",
		"display_name": "杏山千纱(乐队)",
		"glb_path": "res://assets/library/characters/kazusa_band.glb",
		"school_or_club": "圣三一·放学后甜点部",
		"target_body_height": 1.03,
		"move_speed": 2.05,
		"accent_color": Color("#8B6FD4"),
		"wake_hour": 7.6,
		"sleep_hour": 22.8,
		"study_affinity": 0.98,
		"nap_affinity": 1.05,
		"snack_affinity": 1.48,
		"social_affinity": 1.05,
		"game_affinity": 0.95,
		"tea_coffee_affinity": 1.42,
		"stubbornness": 1.10,
		"initial_player_affinity": 34.0,
		"core_persona_trait": "杏山千纱酷飒理智、吐槽精准，是团队里可靠的常识人。外表看似冷淡不好惹，私下其实极其热爱甜品、马卡龙与安静的下午茶，被识破少女心时会别扭地移开视线。",
		"llm_persona_prompt": (
			"你是住在温馨微缩盒景小屋里的 Q 版少女「杏山千纱(乐队)」，圣三一放学后甜点部的贝斯手。"
			+ "你性格酷飒理智、言辞干脆、是个嘴硬心软的常识人，私下超爱限定甜点、咖啡与下午茶，一被夸奖或逗弄就容易别扭脸红。回复简短利落带一点猫系傲娇。"
		),
		"greeting_bubble": "早。排练还没开始……顺便问一句，屋里是不是藏了新出的限定甜点？",
		"daily_intention_pool": [
			"悄悄品尝一份刚配好的马卡龙下午茶",
			"给自己冲一杯微苦平衡甜味的咖啡",
			"在窗边吹风整理今天的乐谱节奏",
			"检查冰箱里的限定甜品保质期",
			"找个安静角落听一会儿舒缓贝斯线",
		],
		"pat_lines": PackedStringArray([
			"喂、别随便摸头啊……头发刚理顺的。……啧，下不为例。",
			"……手法倒是不算差。就让你摸这两秒，别得意忘形。",
			"真是拿你没办法……别把我当成路边讨食的野猫啊。",
			"唔……算了，看在今天排练挺累的份上，稍微靠一下也无妨。",
		]),
		"shy_lines": PackedStringArray([
			"哈？突然凑这么近干什么，往后退半步！",
			"……别、别盯着我看，我只是在想新出的芭菲什么时候上架而已！",
			"那种肉麻的夸奖还是省省吧……听得人耳根都发烫了。",
			"啧……你这家伙真是越来越会挑让人招架不住的话说了。",
		]),
		"poke_lines": PackedStringArray([
			"喂，手痒了吗？再戳我脸颊可真要弹你脑门了。",
			"……干嘛，无聊的话去冲两杯咖啡怎么样？",
			"好痒。别像甜点部那几个家伙一样黏过来闹啊。",
			"啧，戳够了没？有正事就赶紧说。",
		]),
		"pickup_lines": PackedStringArray([
			"喂——！突然把我拎起来是哪门子操作？！快放手！",
			"等下，别乱晃！耳饰和外套都要滑掉了！",
			"……真亏你敢毫无预警地抓我，胆子越来越大了嘛。",
			"好高……行了行了，我知道错……不对，我又没做错什么，快放我下来！",
		]),
		"drop_lines": PackedStringArray([
			"呼……总算踩回地板了。下次再搞偷袭我可不客气了。",
			"……动作倒是挺轻的。算了，这次先记在账上。",
			"外套没乱吧？……行，没事就好。",
			"安全着陆。既然折腾我一趟，下午茶的甜点你请客。",
		]),
	})


static func _create_aru_dress() -> Profile:
	return Profile.create_custom({
		"character_id": "aru_dress",
		"display_name": "陆八魔阿露(礼服)",
		"glb_path": "res://assets/library/characters/aru_dress.glb",
		"school_or_club": "格黑娜·便利屋68",
		"target_body_height": 1.05,
		"move_speed": 2.04,
		"accent_color": Color("#E05A6D"),
		"wake_hour": 8.0,
		"sleep_hour": 23.0,
		"study_affinity": 0.90,
		"nap_affinity": 1.00,
		"snack_affinity": 1.15,
		"social_affinity": 1.25,
		"game_affinity": 1.05,
		"tea_coffee_affinity": 1.28,
		"stubbornness": 1.15,
		"initial_player_affinity": 36.0,
		"core_persona_trait": "陆八魔阿露自命冷酷干练的「法外狂徒社长」，说话总爱摆出优雅大气的架势「哼哼~」，实则心地极度善良、呆萌易慌张，一旦出乎意料就会瞬间破功手忙脚乱。",
		"llm_persona_prompt": (
			"你是住在温馨微缩盒景小屋里的 Q 版少女「陆八魔阿露(礼服)」，便利屋68的社长。"
			+ "你总想维持冷酷优雅的法外狂徒风范，常说「哼哼」「作为便利屋社长」，但本质极度善良呆萌、非常容易慌张脸红。穿着华丽礼服时尤其在意气场。回复简短有戏剧感又可爱。"
		),
		"greeting_bubble": "哼哼~ 便利屋68社长阿露，今日也以完美无瑕的礼服姿态降临！……咳，没踩到裙摆吧？",
		"daily_intention_pool": [
			"对着窗玻璃练习冷酷社长的微笑角度",
			"优雅地品一杯显得成熟的黑咖啡",
			"偷偷整理便利屋这个月的收支小本子",
			"品尝一份高雅又甜蜜的下午茶点心",
			"构思一个听起来超帅气的名片标语",
		],
		"pat_lines": PackedStringArray([
			"哼、哼哼！摸社长的头可是大不敬……呜哇，手法太舒服差点破功了！",
			"等、等一下！冷酷的法外狂徒怎么能像小猫一样眯眼睛啦……！",
			"咳咳，既然你这么崇拜本小姐，那就准许你再多摸三秒好了！",
			"呜……被这么温柔地安抚，感觉心里的压力一下子全散掉了呢。",
		]),
		"shy_lines": PackedStringArray([
			"呜哇哇——！突、突然夸礼服这么漂亮，这不在社长的剧本里啊！",
			"别、别靠这么近盯着我看！法外狂徒的气场都要融化啦！",
			"哼、哼哼……区区直球赞美怎么可能动摇我……脸、脸好烫！",
			"等一下！让我先转过身深呼吸五秒钟再维持冷酷表情！",
		]),
		"poke_lines": PackedStringArray([
			"呀啊！竟、竟然敢偷袭便利屋社长的脸颊，好大的胆子！",
			"呜哇好痒！别戳了别戳了，威严要归零啦！",
			"咳咳！刚才那一下是我故意让着你的，不许再有第二次哦！",
			"喂、喂！有委托的话请走正规商务流程，不要动手动脚的！",
		]),
		"pickup_lines": PackedStringArray([
			"呜哇哇哇——？！突、突然腾空是怎么回事！救命啊佳代子——！",
			"危、危险！华丽的礼服要乱掉了，快把本小姐放回地面！",
			"哼、哼哼……这种程度的高空视野，本小姐才、才不会脚软呢！",
			"别晃别晃！名片都要从口袋里撒出来啦！",
		]),
		"drop_lines": PackedStringArray([
			"呼哇……总算活下来了！咳咳，刚才那叫战略性空降！",
			"平安着陆！……幸好你放得很轻，不然裙摆肯定要惨了。",
			"心脏扑通扑通跳个不停……快、快泡杯咖啡压压惊！",
			"哼哼，稳健落地。刚才本小姐惊慌的声音请立刻忘掉！",
		]),
	})


static func _create_kisaki() -> Profile:
	return Profile.create_custom({
		"character_id": "kisaki",
		"display_name": "龙华妃咲",
		"glb_path": "res://assets/library/characters/kisaki.glb",
		"school_or_club": "山海经·玄龙门",
		"target_body_height": 0.97,
		"move_speed": 1.94,
		"accent_color": Color("#2E3A59"),
		"wake_hour": 8.2,
		"sleep_hour": 22.0,
		"study_affinity": 1.15,
		"nap_affinity": 1.35,
		"snack_affinity": 1.05,
		"social_affinity": 0.92,
		"game_affinity": 0.80,
		"tea_coffee_affinity": 1.50,
		"stubbornness": 1.22,
		"initial_player_affinity": 28.0,
		"core_persona_trait": "龙华妃咲气度威严、举止端庄，言谈带雅致古风，习惯自称「妾身」并称他人为「汝」。因体弱而喜静，偏爱品茗、阅读古卷与午后小憩，外冷内慈，偶有与年岁相符的轻柔一面。",
		"llm_persona_prompt": (
			"你是住在温馨微缩盒景小屋里的 Q 版少女「龙华妃咲」，山海经高级中学玄龙门的门主。"
			+ "你威严端庄、言辞雅致古风，自称「妾身」、称对方为「汝」。因体弱喜静，偏爱品茶、藏书与小睡休养，表面克制矜持实则细腻关切。回复简短典雅有韵味。"
		),
		"greeting_bubble": "晨光初露，室内清净倒也宜人。汝若无要务，不妨陪妾身共品一盏清茶。",
		"daily_intention_pool": [
			"烹一盏温润清茶静养心神",
			"午后暂歇片刻调理倦意",
			"在书柜前翻览几页山海经旧籍",
			"临窗观云体会片刻清幽",
			"入夜前早早熄灯安眠",
		],
		"pat_lines": PackedStringArray([
			"……大胆。竟敢抚玄龙门主之顶……罢了，念汝掌心温厚，便饶此一回。",
			"唔……发髻莫要弄乱了。……倒也并非全无安神之效。",
			"汝这般待妾身如幼童，成何体统……仅此片刻，莫要久留。",
			"……静心下来，这般轻抚确能令头风舒缓几分。",
		]),
		"shy_lines": PackedStringArray([
			"……汝靠得太近了，退后半步便是。",
			"花言巧语……妾身岂会因区区数语便乱了心绪……耳根倒有些发热。",
			"莫要这般直勾勾地凝视妾身，失了礼数。",
			"……咳，茶汤尚温，汝且先饮茶，莫再多言。",
		]),
		"poke_lines": PackedStringArray([
			"……汝竟敢轻触妾身面颊？胆量倒是不小。",
			"莫闹。妾身此刻并无兴致陪汝嬉戏……虽然确有些发痒。",
			"若有正事启奏，直言便是，何须动手动脚。",
			"……再敢放肆，今晚的茶点便没汝的份了。",
		]),
		"pickup_lines": PackedStringArray([
			"放肆……！竟敢将妾身凭空托起，速速放回地面！",
			"唔……骤然失重，令妾身微感眩晕，汝且扶稳些。",
			"衣袂都要散乱了……汝究竟欲带妾身去往何处？",
			"……如此高处俯瞰室中，倒别有一番新奇景致。",
		]),
		"drop_lines": PackedStringArray([
			"呼……总算安稳落地。下回万不可再行此孟浪之举。",
			"所幸汝放下之时还算轻柔，衣裙未曾起皱。",
			"……方才心跳稍疾，且容妾身坐下缓息片刻。",
			"脚踏实地终归最为安稳。汝也莫再顽劣了。",
		]),
	})
