class_name WorldCatalog
extends RefCounted

const Furniture = preload("res://scripts/FurnitureCatalog.gd")

const RESIDENTIAL: String = "district_residential"
const COMMERCIAL: String = "district_commercial"
const ACADEMY: String = "district_academy"
const BUILDING_PATH: String = "res://assets/library/buildings/"
const NEIGHBORHOOD_PATH := "res://assets/library/streets/architecture/"
const DISTRICT_BOUNDS: Rect2 = Rect2(-14.0, -11.0, 28.0, 22.0)
const DISTRICTS: Dictionary = {
	RESIDENTIAL: {"district_id": RESIDENTIAL, "display_name": "暖阳住宅区", "bounds": DISTRICT_BOUNDS},
	COMMERCIAL: {"district_id": COMMERCIAL, "display_name": "基沃托斯商业区", "bounds": DISTRICT_BOUNDS},
	ACADEMY: {"district_id": ACADEMY, "display_name": "学园社团区", "bounds": DISTRICT_BOUNDS},
}

static var _buildings: Dictionary = {}
static var _backdrops: Dictionary = {}
static var _spaces: Dictionary = {}
static var _homes: Dictionary = {}


static func get_all_district_ids() -> PackedStringArray:
	return PackedStringArray(DISTRICTS.keys())


static func get_district(district_id: String) -> Dictionary:
	var district: Dictionary = DISTRICTS.get(district_id, {})
	return district.duplicate(true)


static func get_all_districts() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for district_id: String in DISTRICTS:
		result.append(get_district(district_id))
	return result


static func get_all_space_ids() -> PackedStringArray:
	_ensure_initialized()
	return PackedStringArray(_spaces.keys())


static func get_space(space_id: String) -> Dictionary:
	_ensure_initialized()
	var space: Dictionary = _spaces.get(space_id, {})
	return space.duplicate(true)


static func get_spaces_in_district(district_id: String) -> Array[Dictionary]:
	_ensure_initialized()
	return _get_district_records(_spaces, district_id)


static func get_building(building_id: String) -> Dictionary:
	_ensure_initialized()
	var building: Dictionary = _buildings.get(building_id, _backdrops.get(building_id, {}))
	return building.duplicate(true)


static func get_enterable_buildings(district_id: String) -> Array[Dictionary]:
	_ensure_initialized()
	return _get_district_records(_buildings, district_id)


static func get_backdrop_buildings(district_id: String) -> Array[Dictionary]:
	_ensure_initialized()
	return _get_district_records(_backdrops, district_id)


static func get_home_space_for_character(character_id: String) -> String:
	_ensure_initialized()
	return str(_homes.get(character_id.strip_edges().to_lower(), ""))


static func get_district_for_space(space_id: String) -> String:
	_ensure_initialized()
	var space: Dictionary = _spaces.get(space_id, {})
	return str(space.get("district_id", ""))


static func is_space_open(space_id: String, hour_float: float) -> bool:
	_ensure_initialized()
	if not _spaces.has(space_id) or not is_finite(hour_float):
		return false
	var space: Dictionary = _spaces[space_id]
	var hour: float = fposmod(hour_float, 24.0)
	return hour >= float(space["open_hour"]) and hour < float(space["close_hour"])


static func get_travel_minutes(from_space_id: String, to_space_id: String) -> float:
	var from_district: String = get_district_for_space(from_space_id)
	var to_district: String = get_district_for_space(to_space_id)
	if from_district.is_empty() or to_district.is_empty() or from_space_id == to_space_id:
		return 0.0
	return 6.0 if from_district == to_district else 16.0


static func get_preferred_outing_spaces(character_id: String, hour_float: float) -> Array[String]:
	var preferences: Array[String] = []
	var morning: bool = hour_float < 12.0
	match character_id.strip_edges().to_lower():
		"ako_dress", "ako_uniform", "hina_dress", "hina_uniform":
			preferences.assign(["club_prefect", "shop_cafe"] if morning else ["shop_cafe", "club_prefect"])
		"arisu_maid", "momoi_maid", "midori_maid":
			preferences = ["club_gamedev", "shop_angel24"]
		"yuuka_pajama", "noa_pajama":
			preferences = ["shop_bookshop", "club_gamedev"]
		"hoshino", "shiroko_riding":
			preferences = ["outdoor_park", "shop_angel24"]
		"mika", "kazusa_band", "mari_idol":
			preferences.assign(["outdoor_park", "shop_cafe"] if morning else ["shop_cafe", "outdoor_park"])
		"aru_dress":
			preferences = ["shop_cafe", "shop_angel24"]
		"kisaki":
			preferences = ["shop_cafe", "shop_bookshop"]
	var open_spaces: Array[String] = []
	for space_id: String in preferences:
		if is_space_open(space_id, hour_float):
			open_spaces.append(space_id)
	return open_spaces


static func build_whitelist_for_layout(layout: Dictionary, space_kind: String = "residence") -> Dictionary:
	var whitelist: Dictionary = {}
	for zone: String in Furniture.get_zone_ids():
		var item_id: String = str(layout.get(zone, "none"))
		if item_id == "none":
			continue
		var spec: Dictionary = Furniture.get_item_spec(zone, item_id)
		var furniture_id: String = str(spec.get("furniture_id", ""))
		var actions: PackedStringArray = spec.get("actions", PackedStringArray())
		for slot: Dictionary in spec.get("extra_slots", []):
			if slot.has("target_id"):
				var action: String = slot["action"]
				actions.remove_at(actions.find(action))
				whitelist[slot["target_id"]] = [action]
		if not furniture_id.is_empty() and not actions.is_empty():
			whitelist[furniture_id] = Array(actions)
	whitelist["Window_01"] = ["window_gaze"]
	whitelist["Room"] = ["wander"]
	if space_kind == "outdoor":
		whitelist["Sofa_01"] = ["rest", "play_phone"]
	return whitelist


static func _get_district_records(records: Dictionary, district_id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for record: Dictionary in records.values():
		if record["district_id"] == district_id:
			result.append(record.duplicate(true))
	return result


static func _ensure_initialized() -> void:
	if not _spaces.is_empty():
		return

	_add_building("bldg_villa_ako", RESIDENTIAL, "亚子独栋", "villa", "town_apricot_cottage.glb",
		Vector3(-10.5, 0.0, -4.0), 0.0, Vector3(-10.5, 0.0, -1.3), ["room_ako"], Color("#efb382"))
	_add_building("bldg_villa_hina", RESIDENTIAL, "日奈独栋", "villa", "town_twilight_manor.glb",
		Vector3(-5.0, 0.0, -4.0), 0.0, Vector3(-5.0, 0.0, -1.3), ["room_hina"], Color("#b0a3d5"))
	_add_building("bldg_villa_abydos", RESIDENTIAL, "阿拜多斯独栋", "villa", "town_oasis_terrace.glb",
		Vector3(0.5, 0.0, -4.0), 0.0, Vector3(0.5, 0.0, -1.3), ["room_abydos"], Color("#e9c874"))
	_add_building("bldg_apt_redbrick", RESIDENTIAL, "红砖公寓", "apartment", "town_redbrick.glb",
		Vector3(6.0, 0.0, -4.0), 0.0, Vector3(6.0, 0.0, -1.3), ["apt_red_201", "apt_red_202", "apt_red_301"], Color("#b77361"))
	_add_building("bldg_apt_emerald", RESIDENTIAL, "森绿公寓", "apartment", "town_garden_flats.glb",
		Vector3(11.3, 0.0, -4.0), 0.0, Vector3(11.3, 0.0, -1.3), ["apt_green_201", "apt_green_202", "apt_green_301", "apt_green_302"], Color("#75ac93"))

	_add_building("bldg_shop_angel24", COMMERCIAL, "Angel 24 便利店", "shop", "bldg_angel24_convenience.glb",
		Vector3(-10.2, 0.0, -4.0), 0.0, Vector3(-10.2, 0.0, -1.3), ["shop_angel24"], Color("#79bad2"))
	_add_building("bldg_shop_cafe", COMMERCIAL, "街角甜品咖啡馆", "shop", "bldg_corner_dessert_cafe.glb",
		Vector3(-4.5, 0.0, -4.0), 0.0, Vector3(-4.5, 0.0, -1.5), ["shop_cafe"], Color("#ecaaac"))
	_add_building("bldg_shop_bookshop", COMMERCIAL, "商店街烘焙书屋", "shop", "bldg_bakery_bookshop.glb",
		Vector3(1.0, 0.0, -4.0), 0.0, Vector3(1.0, 0.0, -1.6), ["shop_bookshop"], Color("#cb9a72"))
	_add_building("bldg_plaza_park", COMMERCIAL, "街心公园", "outdoor_plaza", "bldg_park_gazebo_plaza.glb",
		Vector3(8.7, 0.0, -4.0), 0.0, Vector3(8.7, 0.0, -1.5), ["outdoor_park"], Color("#9fbe82"))

	_add_building("bldg_academy_main", ACADEMY, "学园社团楼", "clubhouse", "bldg_academy_clubhouse.glb",
		Vector3(-4.0, 0.0, -4.2), 0.0, Vector3(-4.0, 0.0, -1.3), ["club_gamedev", "club_prefect"], Color("#779cc1"))
	_add_building("bldg_dorm_gamedev", ACADEMY, "游戏部宿舍", "apartment", "town_twin_dorm.glb",
		Vector3(4.0, 0.0, -4.0), 0.0, Vector3(4.0, 0.0, -1.3), ["dorm_gamedev"], Color("#86bcbe"))

	# Positive Z is across the street from the core buildings. The second row stays decorative.
	_add_backdrop("res_townhouse_west", RESIDENTIAL, "kk_two_story_townhouse.glb", -10.5, 4.2, 0.0, Color("#efd0b4"), true)
	_add_backdrop("res_awning", RESIDENTIAL, "kk_corner_awning_shop.glb", -4.0, 4.2, 0.0, Color("#ecd1be"), true)
	_add_backdrop("res_redbrick", RESIDENTIAL, "kk_redbrick_corner_apt.glb", 3.0, 4.2, 0.0, Color("#c89282"), true)
	_add_backdrop("res_townhouse_rear_west", RESIDENTIAL, "kk_two_story_townhouse.glb", -7.0, 9.0, 0.0, Color("#e3d0b8"), false)
	_add_backdrop("res_townhouse_rear_east", RESIDENTIAL, "kk_two_story_townhouse.glb", 8.0, 9.0, 0.0, Color("#dfc9bc"), false)

	_add_backdrop("com_striped_west", COMMERCIAL, "kk_brick_striped_store.glb", -10.5, 4.2, 0.0, Color("#e6bb9e"), true)
	_add_backdrop("com_awning", COMMERCIAL, "kk_corner_awning_shop.glb", -4.0, 4.2, 0.0, Color("#e9c3a3"), true)
	_add_backdrop("com_arcade", COMMERCIAL, "kk_twin_plaza_arcade.glb", 2.5, 4.2, 0.0, Color("#d7bcdf"), true)
	_add_backdrop("com_striped_east", COMMERCIAL, "kk_brick_striped_store.glb", 9.0, 4.2, 0.0, Color("#dfb5a0"), true)
	_add_backdrop("com_townhouse_rear", COMMERCIAL, "kk_two_story_townhouse.glb", -7.0, 9.0, 0.0, Color("#e3cec0"), false)
	_add_backdrop("com_arcade_rear", COMMERCIAL, "kk_twin_plaza_arcade.glb", 6.0, 9.0, 0.0, Color("#cec1dc"), false)

	_add_backdrop("aca_classroom_west", ACADEMY, "kk_redbrick_corner_apt.glb", -9.0, 4.2, 0.0, Color("#d9b9ac"), true)
	_add_backdrop("aca_classroom_east", ACADEMY, "kk_emerald_rooftop_apt.glb", -2.5, 4.2, 0.0, Color("#b2cdc2"), true)
	_add_backdrop("aca_dorm_street", ACADEMY, "kk_two_story_townhouse.glb", 5.0, 4.2, 0.0, Color("#bdcde0"), true)
	_add_backdrop("aca_dorm_rear", ACADEMY, "kk_two_story_townhouse.glb", 8.0, 9.0, 0.0, Color("#cbd5e2"), false)

	_add_residence("room_ako", "bldg_villa_ako", "独栋", "亚子的小屋", "residential_cozy", ["ako_dress", "ako_uniform"],
		["bed_default", "desk_default", "fridge_default", "sofa_default", "none", "none"])
	_add_residence("room_hina", "bldg_villa_hina", "独栋", "日奈的静谧宅邸", "residential_quiet", ["hina_dress", "hina_uniform"],
		["kk_double_bed", "desk_default", "none", "kk_plush_sofa", "ba_prefect_archive_wall", "ba_hina_upright_piano"])
	_add_residence("room_abydos", "bldg_villa_abydos", "独栋", "阿拜多斯阳光小屋", "residential_sunny", ["hoshino", "shiroko_riding"],
		["ba_hoshino_whale_daybed", "desk_default", "fridge_default", "ba_peroro_sofa", "ba_loaded_bookcase", "ba_shiroko_road_bike_rack"])
	_add_residence("apt_red_201", "bldg_apt_redbrick", "201", "红砖公寓 201 室（优香）", "residential_crisp", ["yuuka_pajama"],
		["bed_default", "ba_yuuka_accounting_station", "kk_mint_fridge", "sofa_default", "ba_loaded_bookcase", "ba_coffee_bar"])
	_add_residence("apt_red_202", "bldg_apt_redbrick", "202", "红砖公寓 202 室（诺亚）", "residential_elegant", ["noa_pajama"],
		["bed_default", "desk_default", "kk_mint_fridge", "kk_plush_sofa", "ba_bookshop_library_wall", "kk_bistro_table"])
	_add_residence("apt_red_301", "bldg_apt_redbrick", "301", "红砖公寓 301 室（阿露）", "residential_bold", ["aru_dress"],
		["kk_double_bed", "ba_aru_boss_desk", "none", "kk_plush_sofa", "kk_dresser_cabinet", "ba_tv_console"])
	_add_residence("apt_green_201", "bldg_apt_emerald", "201", "森绿公寓 201 室（未花）", "residential_pastel", ["mika"],
		["ba_mika_canopy_bed", "none", "ba_gelato_counter", "ba_peroro_sofa", "kk_dresser_cabinet", "ba_mika_princess_vanity"])
	_add_residence("apt_green_202", "bldg_apt_emerald", "202", "森绿公寓 202 室（玛丽）", "residential_ivory", ["mari_idol"],
		["bed_default", "none", "kk_mint_fridge", "sofa_default", "ba_mari_chapel_nook", "kk_bistro_table"])
	_add_residence("apt_green_301", "bldg_apt_emerald", "301", "森绿公寓 301 室（千纱）", "residential_cool", ["kazusa_band"],
		["bed_default", "desk_default", "ba_gelato_counter", "kk_plush_sofa", "kk_dresser_cabinet", "ba_kazusa_guitar_corner"])
	_add_residence("apt_green_302", "bldg_apt_emerald", "302", "森绿公寓 302 室（妃咲）", "residential_oriental", ["kisaki"],
		["ba_kisaki_lacquer_bed", "none", "none", "none", "ba_kisaki_antique_shelf", "ba_kisaki_oriental_tea_pavilion"])
	_add_residence("dorm_gamedev", "bldg_dorm_gamedev", "游戏部宿舍", "游戏部合住宿舍", "residential_gamedev", ["arisu_maid", "momoi_maid", "midori_maid"],
		["kk_double_bed", "ba_gamedev_dev_cluster", "fridge_default", "ba_peroro_sofa", "ba_loaded_bookcase", "ba_midori_art_easel"])

	_add_space("club_gamedev", "bldg_academy_main", "游戏部", "千年游戏开发部室", "clubroom", "academy_clubroom", 8.0, 22.0,
		["none", "ba_gamedev_dev_cluster", "fridge_default", "ba_peroro_sofa", "ba_loaded_bookcase", "ba_arcade"])
	_add_space("club_prefect", "bldg_academy_main", "风纪委员会", "格黑娜风纪委员会室", "clubroom", "academy_prefect", 8.0, 22.0,
		["none", "ba_prefect_command_desk", "none", "kk_plush_sofa", "ba_prefect_archive_wall", "ba_coffee_bar"])
	_add_space("shop_angel24", "bldg_shop_angel24", "店面", "Angel 24 便利店", "commercial", "commercial_angel24", 7.0, 23.5,
		["none", "ba_angel24_checkout", "ba_angel24_gondola", "ba_angel24_window_bar", "none", "ba_coffee_bar"])
	_add_space("shop_cafe", "bldg_shop_cafe", "店面", "街角甜品咖啡馆", "commercial", "commercial_cafe", 8.5, 22.0,
		["none", "none", "ba_gelato_counter", "ba_cafe_bistro_booth", "ba_bakery_rack_decor", "ba_cafe_service_counter"])
	_add_space("shop_bookshop", "bldg_shop_bookshop", "店面", "商店街烘焙书屋", "commercial", "commercial_bookshop", 9.0, 21.5,
		["none", "none", "ba_bookshop_bakery_rack", "kk_plush_sofa", "ba_bookshop_library_wall", "ba_bookshop_bistro"])
	_add_space("outdoor_park", "bldg_plaza_park", "广场", "街心公园", "outdoor", "outdoor_park", 6.0, 23.0,
		["none", "none", "none", "none", "none", "none"])


static func _add_building(id: String, district: String, title: String, kind: String, glb: String,
		pos: Vector3, yaw_degrees: float, door: Vector3, units: PackedStringArray, accent: Color) -> void:
	_buildings[id] = {
		"building_id": id, "district_id": district, "display_name": title, "building_type": kind,
		"glb_path": (NEIGHBORHOOD_PATH if glb.begins_with("town_") else BUILDING_PATH) + glb, "pos": pos, "rot_y": yaw_degrees, "scale": Vector3.ONE,
		"door_world_pos": door, "unit_space_ids": units, "accent_color": accent, "enterable": true,
	}


static func _add_backdrop(id: String, district: String, glb: String, x: float, z: float,
		yaw_degrees: float, tint: Color, street_side: bool) -> void:
	_backdrops[id] = {
		"backdrop_id": id, "district_id": district, "glb_path": BUILDING_PATH + glb,
		"pos": Vector3(x, 0.0, z), "rot_y": yaw_degrees, "scale": Vector3(0.8, 0.8, 0.8), "tint_color": tint,
		"enterable": false, "cast_shadow": false, "has_street_collider": street_side,
		"use_multimesh_batch": true, "allow_realtime_light": false,
	}


static func _add_residence(id: String, building: String, label: String, title: String, theme: String,
		owners: PackedStringArray, item_ids: PackedStringArray) -> void:
	_add_space(id, building, label, title, "residence", theme, 0.0, 24.0, item_ids, owners)
	for character_id: String in owners:
		_homes[character_id] = id


static func _add_space(id: String, building: String, label: String, title: String, kind: String,
		theme: String, opens: float, closes: float, item_ids: PackedStringArray, owners: PackedStringArray = []) -> void:
	var layout: Dictionary = {}
	var zones: PackedStringArray = Furniture.get_zone_ids()
	for index: int in zones.size():
		layout[zones[index]] = item_ids[index]
	_spaces[id] = {
		"space_id": id, "district_id": _buildings[building]["district_id"], "building_id": building,
		"unit_label": label, "display_name": title, "space_kind": kind, "interior_theme": theme,
		"owner_char_ids": owners, "open_hour": opens, "close_hour": closes, "default_layout": layout,
		"default_whitelist": build_whitelist_for_layout(layout, kind),
	}
