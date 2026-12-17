class_name WorldEventCatalog
extends RefCounted

const WEATHER_IDS: PackedStringArray = ["sunny", "cloudy", "rainy", "sakura"]
const WEATHER_SPECS: Dictionary = {
	"sunny": {"display_name": "晴朗微风", "icon": "☀️", "outdoor_penalty": 0.0,
		"mood_bonus_per_min": 0.0, "summary_hint": "阳光明媚，微风正好"},
	"cloudy": {"display_name": "柔云微阴", "icon": "⛅", "outdoor_penalty": 0.15,
		"mood_bonus_per_min": 0.0, "summary_hint": "云层柔和，很适合看书和喝咖啡"},
	"rainy": {"display_name": "细雨绵绵", "icon": "🌧️", "outdoor_penalty": 0.85,
		"mood_bonus_per_min": -0.02, "summary_hint": "窗外下着细雨，室内暖灯格外安心"},
	"sakura": {"display_name": "落樱微风", "icon": "🌸", "outdoor_penalty": -0.30,
		"mood_bonus_per_min": 0.10, "summary_hint": "街区飘满樱花瓣，空气香甜轻快"},
}
const DAILY_WEATHER: PackedStringArray = [
	"sunny", "sakura", "cloudy", "sunny", "rainy", "cloudy",
	"sunny", "sakura", "sunny", "cloudy", "rainy", "sunny",
]
static var _town_events: Array[Dictionary] = [
	{"event_id": "cafe_dessert_fair", "title": "限定草莓松饼特卖",
		"description": "街角甜品咖啡馆端出刚烤好的草莓松饼，配一壶热茶。",
		"icon": "🍰", "venue_space_id": "shop_cafe", "venue_building_id": "bldg_shop_cafe",
		"start_hour": 13.5, "end_hour": 16.5, "weather_filter": PackedStringArray(),
		"preferred_chars": PackedStringArray(["mika", "kazusa_band", "ako_dress", "hina_dress", "aru_dress", "kisaki"]),
		"featured_action": "tea_party", "accent_color": Color("#F39CB2")},
	{"event_id": "park_sakura_picnic", "title": "街心公园落樱茶会",
		"description": "在樱树下铺一张野餐垫，带上茶点慢慢聊。",
		"icon": "🌸", "venue_space_id": "outdoor_park", "venue_building_id": "bldg_plaza_park",
		"start_hour": 10.0, "end_hour": 15.0, "weather_filter": PackedStringArray(["sunny", "sakura"]),
		"preferred_chars": PackedStringArray(["hoshino", "shiroko_riding", "mari_idol", "mika", "noa_pajama"]),
		"featured_action": "rest", "accent_color": Color("#F7A8C4")},
	{"event_id": "gamedev_arcade_cup", "title": "游戏开发部街机友谊赛",
		"description": "游戏开发部开放街机台，轮流挑战当天的最高分。",
		"icon": "🎮", "venue_space_id": "club_gamedev", "venue_building_id": "bldg_academy_main",
		"start_hour": 14.5, "end_hour": 18.0, "weather_filter": PackedStringArray(),
		"preferred_chars": PackedStringArray(["arisu_maid", "momoi_maid", "midori_maid", "yuuka_pajama", "shiroko_riding"]),
		"featured_action": "play_arcade", "accent_color": Color("#5BB8F6")},
	{"event_id": "bookshop_reading_club", "title": "烘焙书屋午后读书会",
		"description": "在面包香里读几页书，也可以带一段喜欢的文字来分享。",
		"icon": "📚", "venue_space_id": "shop_bookshop", "venue_building_id": "bldg_shop_bookshop",
		"start_hour": 10.5, "end_hour": 14.0, "weather_filter": PackedStringArray(),
		"preferred_chars": PackedStringArray(["noa_pajama", "yuuka_pajama", "kisaki", "mari_idol", "hina_dress"]),
		"featured_action": "read_book", "accent_color": Color("#D69E6B")},
	{"event_id": "angel24_rainy_snack", "title": "Angel 24 雨天热饮特惠",
		"description": "Angel 24 备好了热饮和点心，路过时可以进来暖暖手。",
		"icon": "☔", "venue_space_id": "shop_angel24", "venue_building_id": "bldg_shop_angel24",
		"start_hour": 11.0, "end_hour": 17.0, "weather_filter": PackedStringArray(["rainy", "cloudy"]),
		"preferred_chars": PackedStringArray(["aru_dress", "hoshino", "momoi_maid", "midori_maid", "kazusa_band"]),
		"featured_action": "brew_coffee", "accent_color": Color("#64B5E5")},
	{"event_id": "prefect_tea_briefing", "title": "风纪委员会茶歇交流",
		"description": "风纪委员会在例会后留出茶歇时间，聊聊学园近况。",
		"icon": "☕", "venue_space_id": "club_prefect", "venue_building_id": "bldg_academy_main",
		"start_hour": 9.5, "end_hour": 12.5, "weather_filter": PackedStringArray(),
		"preferred_chars": PackedStringArray(["hina_dress", "hina_uniform", "ako_dress", "ako_uniform", "yuuka_pajama", "kisaki"]),
		"featured_action": "brew_coffee", "accent_color": Color("#9F8FD6")},
	{"event_id": "evening_plaza_stroll", "title": "街心公园暮色晚风集市",
		"description": "晚风吹起时，街心公园的小摊陆续点灯。",
		"icon": "✨", "venue_space_id": "outdoor_park", "venue_building_id": "bldg_plaza_park",
		"start_hour": 17.0, "end_hour": 19.5, "weather_filter": PackedStringArray(["sunny", "cloudy", "sakura"]),
		"preferred_chars": PackedStringArray(["mari_idol", "mika", "hoshino", "shiroko_riding", "aru_dress"]),
		"featured_action": "rest", "accent_color": Color("#F5B86E")},
]


static func get_all_weather_ids() -> PackedStringArray:
	return WEATHER_IDS.duplicate()


static func is_valid_weather(weather_id: String) -> bool:
	return WEATHER_IDS.has(weather_id)


static func get_weather_spec(weather_id: String) -> Dictionary:
	var spec: Dictionary = WEATHER_SPECS.get(weather_id, WEATHER_SPECS["sunny"])
	return spec.duplicate(true)


static func get_next_weather_cycle(current_weather: String) -> String:
	return WEATHER_IDS[(WEATHER_IDS.find(current_weather) + 1) % WEATHER_IDS.size()]


static func pick_daily_weather(day_number: int) -> String:
	return DAILY_WEATHER[(maxi(1, day_number) - 1) % DAILY_WEATHER.size()]


static func get_all_events() -> Array[Dictionary]:
	return _town_events.duplicate(true)


static func get_event(event_id: String) -> Dictionary:
	for event: Dictionary in _town_events:
		if event["event_id"] == event_id:
			return event.duplicate(true)
	return {}


static func plan_daily_events(day_number: int, weather_id: String) -> Array[Dictionary]:
	var weather: String = weather_id if is_valid_weather(weather_id) else "sunny"
	var morning: Array[Dictionary] = []
	var afternoon: Array[Dictionary] = []
	for event: Dictionary in _town_events:
		var filter: PackedStringArray = event["weather_filter"]
		if filter.is_empty() or filter.has(weather):
			if float(event["start_hour"]) < 12.0:
				morning.append(event)
			else:
				afternoon.append(event)
	morning.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["start_hour"] < b["start_hour"])
	var pairs: Array[Array] = []
	for early: Dictionary in morning:
		for late: Dictionary in afternoon:
			if early["end_hour"] > late["start_hour"]:
				continue
			if weather == "rainy" and early["event_id"] != "bookshop_reading_club" and late["event_id"] != "cafe_dessert_fair":
				continue
			pairs.append([early, late])
	var day_index: int = maxi(1, day_number) - 1
	# Offset the event rotation across the first and second halves of each weather cycle.
	var rotation_offset: int = floori(day_index / (DAILY_WEATHER.size() / 2.0))
	var index: int = posmod(day_index + rotation_offset + WEATHER_IDS.find(weather), pairs.size())
	var chosen: Array[Dictionary] = []
	chosen.assign(pairs[index].duplicate(true))
	return chosen
