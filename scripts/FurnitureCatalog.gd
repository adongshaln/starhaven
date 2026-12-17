class_name FurnitureCatalog
extends RefCounted

## Blue Archive & Cozy Diorama Room Furniture Catalog.
## Defines 6 standardized room decoration zones, calibrated GLB specs (positions,
## rotations, colliders, NavMesh-safe interaction points, action anchors, multi-slot
## seating/sleeping/tea-party configs), and 4 one-click theme presets.

const ZONE_IDS: PackedStringArray = [
	"bed",
	"desk",
	"fridge",
	"sofa",
	"decor",
	"feature",
]

const ZONE_LABELS: Dictionary = {
	"bed": "床铺睡眠区",
	"desk": "学习工作区",
	"fridge": "甜点冷饮区",
	"sofa": "阳光沙发区",
	"decor": "后墙书柜位",
	"feature": "特色活动角",
}

const DEFAULT_PRESET_ID: String = "default_schale"

static var _cached_zone_items: Dictionary = {}  # zone_id (String) -> Array[Dictionary]
static var _cached_presets: Array[Dictionary] = []


static func get_zone_ids() -> PackedStringArray:
	return ZONE_IDS


static func get_zone_label(zone_id: String) -> String:
	return String(ZONE_LABELS.get(zone_id, zone_id))


static func get_theme_presets() -> Array[Dictionary]:
	_ensure_initialized()
	var out: Array[Dictionary] = []
	for preset: Dictionary in _cached_presets:
		out.append(preset.duplicate(true))
	return out


static func get_preset_layout(preset_id: String) -> Dictionary:
	_ensure_initialized()
	for preset: Dictionary in _cached_presets:
		if String(preset.get("preset_id", "")) == preset_id:
			var raw_layout: Variant = preset.get("layout", {})
			if raw_layout is Dictionary:
				return (raw_layout as Dictionary).duplicate(true)
	return {}


static func get_zone_options(zone_id: String) -> Array[Dictionary]:
	_ensure_initialized()
	var out: Array[Dictionary] = []
	var raw_list: Variant = _cached_zone_items.get(zone_id, null)
	if raw_list is Array:
		for raw_item: Variant in (raw_list as Array):
			if raw_item is Dictionary:
				out.append(_clone_item_spec(raw_item as Dictionary))
	return out


static func get_item_spec(zone_id: String, item_id: String) -> Dictionary:
	_ensure_initialized()
	var raw_list: Variant = _cached_zone_items.get(zone_id, null)
	if raw_list is Array:
		for raw_item: Variant in (raw_list as Array):
			if raw_item is Dictionary:
				var item: Dictionary = raw_item as Dictionary
				if String(item.get("item_id", "")) == item_id:
					return _clone_item_spec(item)
	return {}


static func _clone_item_spec(src: Dictionary) -> Dictionary:
	var copy: Dictionary = src.duplicate(true)
	var raw_actions: Variant = src.get("actions", PackedStringArray())
	if raw_actions is PackedStringArray:
		copy["actions"] = (raw_actions as PackedStringArray).duplicate()
	var extra_typed: Array[Dictionary] = []
	var raw_extra: Variant = src.get("extra_slots", [])
	if raw_extra is Array:
		for raw_slot: Variant in (raw_extra as Array):
			if raw_slot is Dictionary:
				extra_typed.append((raw_slot as Dictionary).duplicate(true))
	copy["extra_slots"] = extra_typed
	return copy


static func _make_spec(
	p_item_id: String,
	p_zone_id: String,
	p_furniture_id: String,
	p_display_name: String,
	p_glb_path: String,
	p_actions: PackedStringArray,
	p_pos: Vector3,
	p_rot_y: float,
	p_colliders: Array,
	p_interact_local: Vector3,
	p_action_anchor_local: Vector3,
	p_action_facing_yaw_deg: float,
	p_interaction_pose: String,
	p_extra_slots: Array[Dictionary] = [],
	p_model_scale: Vector3 = Vector3.ONE
) -> Dictionary:
	return {
		"item_id": p_item_id,
		"zone_id": p_zone_id,
		"furniture_id": p_furniture_id,
		"display_name": p_display_name,
		"glb_path": p_glb_path,
		"actions": p_actions,
		"pos": p_pos,
		"rot_y": p_rot_y,
		"colliders": p_colliders,
		"interact_local": p_interact_local,
		"action_anchor_local": p_action_anchor_local,
		"action_facing_yaw_deg": p_action_facing_yaw_deg,
		"interaction_pose": p_interaction_pose,
		"extra_slots": p_extra_slots,
		"model_scale": p_model_scale,
	}


static func _make_none_spec(
	p_zone_id: String,
	p_display_name: String = "不摆放（空置）",
	p_description: String = ""
) -> Dictionary:
	var spec: Dictionary = _make_spec(
		"none",
		p_zone_id,
		"",
		p_display_name,
		"",
		PackedStringArray(),
		Vector3.ZERO,
		0.0,
		[],
		Vector3.ZERO,
		Vector3.ZERO,
		0.0,
		"stand",
		[]
	)
	if not p_description.is_empty():
		spec["description"] = p_description
	return spec


static func _make_slot(interact: Vector3, anchor: Vector3, yaw: float,
		target_id: String = "", action: String = "") -> Dictionary:
	var slot: Dictionary = {
		"interact_local": interact,
		"action_anchor_local": anchor,
		"action_facing_yaw_deg": yaw,
	}
	if not target_id.is_empty():
		slot["target_id"] = target_id
		slot["action"] = action
	return slot


static func _make_front_facing_spec(item_id: String, zone_id: String, furniture_id: String,
		display_name: String, model: String, actions: PackedStringArray, pos: Vector3,
		yaw: float, size: Vector3, pose: String, slots: Array[Dictionary],
		colliders: Array = []) -> Dictionary:
	# The exported models are centered on X/Z with their base at Y = 0.
	var boxes: Array = colliders
	if boxes.is_empty():
		boxes = [{"size": size, "offset": Vector3(0.0, size.y * 0.5, 0.0)}]
	var primary: Dictionary = slots[0]
	var extra: Array[Dictionary] = slots.slice(1)
	return _make_spec(item_id, zone_id, furniture_id, display_name,
		"res://assets/library/furniture/" + model + ".glb", actions, pos, yaw, boxes,
		primary["interact_local"], primary["action_anchor_local"], primary["action_facing_yaw_deg"],
		pose, extra)


static func _ensure_initialized() -> void:
	if not _cached_zone_items.is_empty() and not _cached_presets.is_empty():
		return

	_cached_zone_items.clear()
	_cached_presets.clear()

	# =========================================================================
	# Zone 1: "bed" (fixed furniture_id = "Bed_01")
	# =========================================================================
	var bed_items: Array[Dictionary] = [
		_make_spec(
			"bed_default",
			"bed",
			"Bed_01",
			"温暖单人床",
			"res://assets/furniture/bed.glb",
			PackedStringArray(["sleep"]),
			Vector3(-2.68, 0.0, -1.88),
			0.0,
			[
				{"size": Vector3(1.26, 1.00, 2.04), "offset": Vector3(0.0, 0.50, 0.0)},
				{"size": Vector3(0.50, 0.65, 0.48), "offset": Vector3(0.89, 0.325, -0.74)},
			],
			Vector3(1.22, 0.0, 0.15),
			Vector3(-0.04, 0.578, 0.18),
			0.0,
			"sleep_bed",
			[]
		),
		_make_spec(
			"kk_double_bed",
			"bed",
			"Bed_01",
			"原木天空蓝双人床",
			"res://assets/library/furniture/kk_double_bed.glb",
			PackedStringArray(["sleep"]),
			Vector3(-2.60, 0.0, -1.88),
			0.0,
			[
				{"size": Vector3(1.94, 0.66, 1.88), "offset": Vector3(0.0, 0.33, 0.0)},
			],
			Vector3(1.42, 0.0, 0.30),
			Vector3(0.42, 0.46, 0.14),
			0.0,
			"sleep_bed",
			[
				{
					"interact_local": Vector3(0.45, 0.0, 1.42),
					"action_anchor_local": Vector3(-0.42, 0.46, 0.14),
					"action_facing_yaw_deg": 0.0,
				},
			]
		),
		_make_front_facing_spec(
			"ba_hoshino_whale_daybed", "bed", "Bed_01", "星野的鲸鱼软榻",
			"ba_hoshino_whale_daybed", ["sleep", "rest"], Vector3(-2.58, 0.0, -2.05), 0.0,
			Vector3(1.95, 0.8747, 1.1938), "sleep_bed",
			[_make_slot(Vector3(-0.43, 0.0, 1.117), Vector3(-0.22, 0.462, -0.23), 90.0), _make_slot(Vector3(0.43, 0.0, 1.117), Vector3(0.3, 0.462, 0.21), 90.0)]
		),
		_make_front_facing_spec(
			"ba_kisaki_lacquer_bed", "bed", "Bed_01", "妃咲的朱漆罗汉床",
			"ba_kisaki_lacquer_bed", ["sleep", "rest"], Vector3(-2.58, 0.0, -2.05), 0.0,
			Vector3(2.05, 1.8775, 1.3704), "sleep_bed",
			[_make_slot(Vector3(0.0, 0.0, 1.205), Vector3(0.12, 0.458, 0.1), 90.0)]
		),
		_make_front_facing_spec(
			"ba_mika_canopy_bed", "bed", "Bed_01", "未花的星纱四柱床",
			"ba_mika_canopy_bed", ["sleep", "rest"], Vector3(-2.58, 0.0, -2.05), 0.0,
			Vector3(1.92, 1.981, 1.375), "sleep_bed",
			[_make_slot(Vector3(0.0, 0.0, 1.208), Vector3(0.13, 0.46, 0.1), 90.0)]
		),
		_make_none_spec("bed", "无床铺（空置）", "保留空置地面，适合社团室与店铺场景。"),
	]
	_cached_zone_items["bed"] = bed_items

	# =========================================================================
	# Zone 2: "desk" (workstations and checkout counters)
	# =========================================================================
	var desk_items: Array[Dictionary] = [
		_make_spec(
			"desk_default",
			"desk",
			"Desk_01",
			"沙勒学习书桌",
			"res://assets/furniture/desk.glb",
			PackedStringArray(["study", "work"]),
			Vector3(1.15, 0.0, -2.42),
			0.0,
			[
				{"size": Vector3(1.42, 1.15, 1.12), "offset": Vector3(0.0, 0.575, 0.14)},
			],
			Vector3(-0.10, 0.0, 1.32),
			Vector3(-0.10, 0.215, 0.42),
			180.0,
			"sit_desk",
			[]
		),
		_make_spec(
			"ba_schale_whiteboard",
			"desk",
			"Desk_01",
			"夏莱战术白板隔断",
			"res://assets/library/furniture/ba_schale_whiteboard_partition.glb",
			PackedStringArray(["study", "work"]),
			Vector3(1.15, 0.0, -2.48),
			0.0,
			[
				{"size": Vector3(1.36, 1.56, 0.52), "offset": Vector3(0.0, 0.78, 0.0)},
			],
			Vector3(0.0, 0.0, 0.74),
			Vector3(0.0, 0.0, 0.62),
			180.0,
			"stand",
			[]
		),
		_make_front_facing_spec(
			"ba_angel24_checkout", "desk", "Checkout_01", "Angel 24 热食收银台",
			"ba_angel24_checkout", ["shop_checkout"], Vector3(1.15, 0.0, -2.35), 0.0,
			Vector3(1.95, 1.1455, 0.784), "shop_checkout",
			[_make_slot(Vector3(0.36, 0.0, 0.912), Vector3(0.36, 0.0, 0.76), 180.0)]
		),
		_make_front_facing_spec(
			"ba_gamedev_dev_cluster", "desk", "Desk_01", "游戏开发部双人工位",
			"ba_gamedev_dev_cluster", ["study", "play_arcade"], Vector3(1.15, 0.0, -2.35), 0.0,
			Vector3(2.1, 1.377, 0.8308), "sit_desk",
			[_make_slot(Vector3(-0.572, 0.0, 0.935), Vector3(-0.572, 0.45, 0.1804), 180.0), _make_slot(Vector3(0.574, 0.0, 0.935), Vector3(0.574, 0.45, 0.1804), 180.0)]
		),
		_make_front_facing_spec(
			"ba_prefect_command_desk", "desk", "Desk_01", "风纪委员会红木指挥台",
			"ba_prefect_command_desk", ["study"], Vector3(1.15, 0.0, -2.35), 0.0,
			Vector3(2.05, 1.3031, 1.0086), "sit_desk",
			[_make_slot(Vector3(0.0, 0.0, 1.024), Vector3(0.0, 0.46, -0.2877), 0.0)]
		),
		_make_front_facing_spec(
			"ba_aru_boss_desk", "desk", "Desk_01", "便利屋 68 社长大班台",
			"ba_aru_boss_desk", ["study"], Vector3(1.15, 0.0, -2.35), 0.0,
			Vector3(1.8436, 1.4205, 0.9322), "sit_desk",
			[_make_slot(Vector3(-0.24, 0.0, 0.986), Vector3(-0.24, 0.46, -0.253), 0.0)]
		),
		_make_front_facing_spec(
			"ba_yuuka_accounting_station", "desk", "Desk_01", "优香的财务工作台与拉伸角",
			"ba_yuuka_accounting_station", ["study", "stretch_exercise"], Vector3(1.15, 0.0, -2.35), 0.0,
			Vector3(1.9106, 1.295, 0.8606), "sit_desk",
			[
				_make_slot(Vector3(-0.364, 0.0, 0.95), Vector3(-0.364, 0.45, 0.239), 180.0),
				_make_slot(Vector3(0.72, 0.0, 0.95), Vector3(0.705, 0.022, -0.085), 180.0, "Fitness_01", "stretch_exercise"),
			],
			[
				{"size": Vector3(1.410, 1.295, 0.8606), "offset": Vector3(-0.2503, 0.6475, 0.0)},
				{"size": Vector3(0.386, 0.098, 0.178), "offset": Vector3(0.685, 0.049, 0.219)},
				{"size": Vector3(0.461, 0.097, 0.093), "offset": Vector3(0.705, 0.0485, -0.371)},
			]
		),
		_make_none_spec("desk", "无书桌（空置）", "保留空置地面，适合休闲与接待区域。"),
	]
	_cached_zone_items["desk"] = desk_items

	# =========================================================================
	# Zone 3: "fridge" (refrigeration and retail shelving)
	# =========================================================================
	var fridge_items: Array[Dictionary] = [
		_make_spec(
			"fridge_default",
			"fridge",
			"Fridge_01",
			"薄荷甜点冰箱",
			"res://assets/furniture/fridge.glb",
			PackedStringArray(["eat_snack"]),
			Vector3(3.26, 0.0, -0.62),
			-90.0,
			[
				{"size": Vector3(1.58, 1.72, 0.86), "offset": Vector3(0.04, 0.86, 0.02)},
			],
			Vector3(-0.28, 0.0, 1.10),
			Vector3(-0.26, 0.0, 0.78),
			180.0,
			"open_fridge",
			[]
		),
		_make_spec(
			"ba_gelato_counter",
			"fridge",
			"Fridge_01",
			"蔚蓝玻璃甜点展示柜",
			"res://assets/library/furniture/ba_gelato_dessert_counter.glb",
			PackedStringArray(["eat_snack"]),
			Vector3(3.22, 0.0, -0.62),
			-90.0,
			[
				{"size": Vector3(1.70, 1.39, 0.76), "offset": Vector3(0.0, 0.695, 0.0)},
			],
			Vector3(-0.18, 0.0, 0.90),
			Vector3(-0.18, 0.0, 0.78),
			180.0,
			"stand",
			[]
		),
		_make_spec(
			"kk_mint_fridge",
			"fridge",
			"Fridge_01",
			"复古薄荷双门冰箱",
			"res://assets/library/furniture/kk_retro_mint_fridge.glb",
			PackedStringArray(["eat_snack"]),
			Vector3(3.15, 0.0, -0.62),
			-90.0,
			[
				{"size": Vector3(1.12, 1.50, 1.22), "offset": Vector3(0.0, 0.75, 0.0)},
			],
			Vector3(0.0, 0.0, 1.12),
			Vector3(0.0, 0.0, 0.96),
			180.0,
			"stand",
			[],
			Vector3(0.86, 0.92, 0.84)
		),
		_make_front_facing_spec(
			"ba_angel24_gondola", "fridge", "Shelf_01", "Angel 24 便当零食货架",
			"ba_angel24_gondola", ["browse_shelf", "eat_snack"], Vector3(3.2, 0.0, -0.65), -90.0,
			Vector3(1.85, 1.65, 0.68), "browse_shelf",
			[_make_slot(Vector3(-0.45, 0.0, 0.86), Vector3(-0.45, 0.0, 0.68), 180.0), _make_slot(Vector3(0.45, 0.0, 0.86), Vector3(0.45, 0.0, 0.68), 180.0)]
		),
		_make_front_facing_spec(
			"ba_bookshop_bakery_rack", "fridge", "Shelf_01", "烘焙书屋藤篮面包架",
			"ba_bookshop_bakery_rack", ["browse_shelf", "eat_snack"], Vector3(3.2, 0.0, -0.65), -90.0,
			Vector3(1.72, 1.65, 0.6248), "browse_shelf",
			[_make_slot(Vector3(-0.44, 0.0, 0.832), Vector3(-0.44, 0.0, 0.65), 180.0), _make_slot(Vector3(0.44, 0.0, 0.832), Vector3(0.44, 0.0, 0.65), 180.0)]
		),
		_make_none_spec("fridge", "无冷柜（空置）", "保留空置地面，适合书屋等非餐饮区域。"),
	]
	_cached_zone_items["fridge"] = fridge_items

	# =========================================================================
	# Zone 4: "sofa" (two-seat lounging and dining)
	# =========================================================================
	var sofa_items: Array[Dictionary] = [
		_make_spec(
			"sofa_default",
			"sofa",
			"Sofa_01",
			"阳光双人沙发",
			"res://assets/furniture/sofa.glb",
			PackedStringArray(["rest", "play_phone"]),
			Vector3(-3.04, 0.0, 0.84),
			76.0,
			[
				{"size": Vector3(1.66, 0.88, 0.84), "offset": Vector3(0.0, 0.44, 0.0)},
				{"size": Vector3(0.62, 0.48, 0.62), "offset": Vector3(0.28, 0.24, 0.84)},
			],
			Vector3(-0.55, 0.0, 1.16),
			Vector3(-0.32, 0.20, 0.29),
			6.0,
			"sit_sofa",
			[
				{
					"interact_local": Vector3(1.23, 0.0, 0.17),
					"action_anchor_local": Vector3(0.32, 0.20, 0.29),
					"action_facing_yaw_deg": -6.0,
				},
			]
		),
		_make_spec(
			"ba_peroro_sofa",
			"sofa",
			"Sofa_01",
			"佩洛洛主题懒人双人沙发",
			"res://assets/library/furniture/ba_momo_peroro_sofa.glb",
			PackedStringArray(["rest", "play_phone"]),
			Vector3(-2.96, 0.0, 0.86),
			76.0,
			[
				{"size": Vector3(1.78, 0.86, 0.86), "offset": Vector3(0.0, 0.43, 0.0)},
			],
			Vector3(-0.34, 0.0, 0.96),
			Vector3(-0.32, 0.21, 0.31),
			6.0,
			"sit_sofa",
			[
				{
					"interact_local": Vector3(0.36, 0.0, 0.96),
					"action_anchor_local": Vector3(0.34, 0.21, 0.31),
					"action_facing_yaw_deg": -6.0,
				},
			]
		),
		_make_spec(
			"kk_plush_sofa",
			"sofa",
			"Sofa_01",
			"暖黄软垫双人布艺沙发",
			"res://assets/library/furniture/kk_plush_sofa.glb",
			PackedStringArray(["rest", "play_phone"]),
			Vector3(-2.92, 0.0, 0.96),
			76.0,
			[
				{"size": Vector3(1.90, 0.78, 1.00), "offset": Vector3(0.0, 0.39, 0.0)},
			],
			Vector3(-0.36, 0.0, 1.04),
			Vector3(-0.36, 0.18, 0.36),
			6.0,
			"sit_sofa",
			[
				{
					"interact_local": Vector3(0.36, 0.0, 1.04),
					"action_anchor_local": Vector3(0.36, 0.18, 0.36),
					"action_facing_yaw_deg": -6.0,
				},
			]
		),
		_make_front_facing_spec(
			"ba_angel24_window_bar", "sofa", "Sofa_01", "Angel 24 临窗热食吧台",
			"ba_angel24_window_bar", ["rest", "eat_snack", "play_phone"], Vector3(-2.94, 0.0, 0.8), 90.0,
			Vector3(1.8, 1.0512, 0.6284), "sit_sofa",
			[_make_slot(Vector3(-0.416, 0.0, 0.834), Vector3(-0.416, 0.4555, 0.1703), 180.0), _make_slot(Vector3(0.416, 0.0, 0.834), Vector3(0.416, 0.4555, 0.1703), 180.0)]
		),
		_make_front_facing_spec(
			"ba_cafe_bistro_booth", "sofa", "TeaSet_01", "草莓松饼双人藤编雅座",
			"ba_cafe_bistro_booth", ["tea_party", "rest"], Vector3(-2.94, 0.0, 0.8), 90.0,
			Vector3(1.886, 0.9895, 0.9), "tea_party",
			[_make_slot(Vector3(-0.683, 0.0, 0.97), Vector3(-0.683, 0.45, 0.0), 90.0), _make_slot(Vector3(0.683, 0.0, 0.97), Vector3(0.683, 0.45, 0.0), -90.0)]
		),
		_make_none_spec("sofa", "无沙发（空置）", "保留空置地面，扩充中央活动区。"),
	]
	_cached_zone_items["sofa"] = sofa_items

	# =========================================================================
	# Zone 5: "decor" (bookcases and displays)
	# =========================================================================
	var decor_items: Array[Dictionary] = [
		_make_none_spec("decor", "不摆放（空置）"),
		_make_spec(
			"ba_loaded_bookcase",
			"decor",
			"Bookcase_01",
			"满载原木书柜与佩洛洛奖杯",
			"res://assets/library/furniture/ba_loaded_bookcase.glb",
			PackedStringArray(["read_book"]),
			Vector3(-0.62, 0.0, -2.64),
			0.0,
			[
				{"size": Vector3(1.08, 1.68, 0.37), "offset": Vector3(0.0, 0.84, 0.0)},
			],
			Vector3(0.0, 0.0, 0.68),
			Vector3(0.0, 0.0, 0.56),
			180.0,
			"read_book",
			[]
		),
		_make_spec(
			"kk_dresser_cabinet",
			"decor",
			"Bookcase_01",
			"原木双屉书画边柜",
			"res://assets/library/furniture/kk_dresser_cabinet.glb",
			PackedStringArray(["read_book"]),
			Vector3(-0.56, 0.0, -2.66),
			0.0,
			[
				{"size": Vector3(1.18, 1.11, 0.56), "offset": Vector3(0.0, 0.555, 0.0)},
			],
			Vector3(0.0, 0.0, 0.78),
			Vector3(0.0, 0.0, 0.64),
			180.0,
			"read_book",
			[],
			Vector3(0.78, 0.82, 0.76)
		),
		_make_front_facing_spec(
			"ba_bakery_rack_decor", "decor", "Shelf_01", "咖啡馆可颂面包架",
			"ba_bookshop_bakery_rack", ["browse_shelf", "eat_snack"], Vector3(-0.65, 0.0, -2.62), 0.0,
			Vector3(1.72, 1.65, 0.6248), "browse_shelf",
			[_make_slot(Vector3(-0.44, 0.0, 0.832), Vector3(-0.44, 0.0, 0.65), 180.0), _make_slot(Vector3(0.44, 0.0, 0.832), Vector3(0.44, 0.0, 0.65), 180.0)]
		),
		_make_front_facing_spec(
			"ba_bookshop_library_wall", "decor", "Bookcase_01", "烘焙书屋顶天立地文学书墙",
			"ba_bookshop_library_wall", ["read_book"], Vector3(-0.65, 0.0, -2.62), 0.0,
			Vector3(2.15, 2.02, 0.6826), "read_book",
			[_make_slot(Vector3(-0.49, 0.0, 0.861), Vector3(-0.49, 0.0, 0.66), 180.0), _make_slot(Vector3(0.49, 0.0, 0.861), Vector3(0.49, 0.0, 0.66), 180.0)]
		),
		_make_front_facing_spec(
			"ba_prefect_archive_wall", "decor", "Bookcase_01", "风纪委员会档案墙",
			"ba_prefect_archive_wall", ["read_book"], Vector3(-0.65, 0.0, -2.62), 0.0,
			Vector3(1.8784, 1.92, 0.5046), "read_book",
			[_make_slot(Vector3(0.0, 0.0, 0.772), Vector3(0.0, 0.0, 0.59), 180.0)]
		),
		_make_front_facing_spec(
			"ba_kisaki_antique_shelf", "decor", "Bookcase_01", "山海经朱漆博古架",
			"ba_kisaki_antique_shelf", ["read_book"], Vector3(-0.65, 0.0, -2.62), 0.0,
			Vector3(1.431, 1.808, 0.4466), "read_book",
			[_make_slot(Vector3(0.0, 0.0, 0.743), Vector3(0.0, 0.0, 0.57), 180.0)]
		),
		_make_front_facing_spec(
			"ba_mari_chapel_nook", "decor", "Bookcase_01", "玛丽的彩玻赞美诗案",
			"ba_mari_chapel_nook", ["read_book", "rest"], Vector3(-0.65, 0.0, -2.62), 0.0,
			Vector3(1.42, 1.527, 0.761), "read_book",
			[_make_slot(Vector3(0.0, 0.0, 0.901), Vector3(0.0, 0.0, 0.73), 180.0)]
		),
	]
	_cached_zone_items["decor"] = decor_items

	# =========================================================================
	# Zone 6: "feature" (right-front sunlit corner, dynamic furniture_id!)
	# =========================================================================
	var feature_items: Array[Dictionary] = [
		_make_none_spec("feature", "不摆放（空置）"),
		_make_spec(
			"ba_arcade",
			"feature",
			"Arcade_01",
			"千禧年双摇杆发光街机",
			"res://assets/library/furniture/ba_gamedev_arcade_cabinet.glb",
			PackedStringArray(["play_arcade"]),
			Vector3(2.38, 0.0, 1.38),
			-55.0,
			[
				{"size": Vector3(0.78, 1.61, 0.80), "offset": Vector3(0.0, 0.805, 0.0)},
			],
			Vector3(0.0, 0.0, 0.90),
			Vector3(0.0, 0.0, 0.72),
			180.0,
			"play_arcade",
			[]
		),
		_make_spec(
			"ba_tv_console",
			"feature",
			"Arcade_01",
			"原木游戏电视柜与龟背竹",
			"res://assets/library/furniture/ba_cozy_tv_console.glb",
			PackedStringArray(["play_arcade", "rest"]),
			Vector3(2.35, 0.0, 1.35),
			-62.0,
			[
				{"size": Vector3(1.84, 1.13, 0.58), "offset": Vector3(0.0, 0.565, 0.0)},
			],
			Vector3(-0.22, 0.0, 0.92),
			Vector3(-0.22, 0.0, 0.82),
			180.0,
			"play_arcade",
			[]
		),
		_make_spec(
			"ba_coffee_bar",
			"feature",
			"CoffeeBar_01",
			"夏莱意式双头咖啡机吧台",
			"res://assets/library/furniture/ba_espresso_bar_station.glb",
			PackedStringArray(["brew_coffee", "eat_snack"]),
			Vector3(2.24, 0.0, 1.44),
			-48.0,
			[
				{"size": Vector3(1.66, 1.19, 0.74), "offset": Vector3(0.0, 0.595, 0.0)},
			],
			Vector3(-0.20, 0.0, 0.90),
			Vector3(-0.20, 0.0, 0.74),
			180.0,
			"brew_coffee",
			[]
		),
		_make_spec(
			"ba_trinity_tea",
			"feature",
			"TeaSet_01",
			"圣三一雕花圆茶几与三层英式下午茶组",
			"res://assets/library/furniture/ba_trinity_teaparty_set.glb",
			PackedStringArray(["tea_party", "rest"]),
			Vector3(1.88, 0.0, 1.42),
			0.0,
			[
				{"size": Vector3(1.16, 1.18, 1.16), "offset": Vector3(0.0, 0.59, 0.0)},
			],
			Vector3(-1.02, 0.0, 0.0),
			Vector3(-0.84, 0.0, 0.0),
			90.0,
			"tea_party",
			[
				{
					"interact_local": Vector3(1.02, 0.0, 0.0),
					"action_anchor_local": Vector3(0.84, 0.0, 0.0),
					"action_facing_yaw_deg": -90.0,
				},
			]
		),
		_make_spec(
			"kk_bistro_table",
			"feature",
			"TeaSet_01",
			"咖啡厅双人圆桌下午茶座",
			"res://assets/library/furniture/kk_cafe_bistro_table.glb",
			PackedStringArray(["tea_party", "rest"]),
			Vector3(1.84, 0.0, 1.24),
			-10.0,
			[
				{"size": Vector3(1.90, 1.14, 0.96), "offset": Vector3(0.0, 0.57, 0.0)},
			],
			Vector3(-0.68, 0.0, 0.96),
			Vector3(-0.68, 0.0, 0.82),
			155.0,
			"tea_party",
			[
				{
					"interact_local": Vector3(0.68, 0.0, 0.96),
					"action_anchor_local": Vector3(0.68, 0.0, 0.82),
					"action_facing_yaw_deg": -155.0,
				},
			],
			Vector3(0.86, 0.86, 0.86)
		),
		_make_front_facing_spec(
			"ba_bookshop_bistro", "feature", "TeaSet_01", "烘焙书屋双人茶点席",
			"ba_cafe_bistro_booth", ["tea_party", "rest"], Vector3(1.7, 0.0, 1.35), 0.0,
			Vector3(1.886, 0.9895, 0.9), "tea_party",
			[_make_slot(Vector3(-0.683, 0.0, 0.97), Vector3(-0.683, 0.45, 0.0), 90.0), _make_slot(Vector3(0.683, 0.0, 0.97), Vector3(0.683, 0.45, 0.0), -90.0)]
		),
		_make_front_facing_spec(
			"ba_cafe_service_counter", "feature", "CoffeeBar_01", "法式浓缩咖啡与蛋糕主吧台",
			"ba_cafe_service_counter", ["brew_coffee"], Vector3(1.7, 0.0, 1.35), 0.0,
			Vector3(2.25, 1.3135, 0.862), "brew_coffee",
			[_make_slot(Vector3(-0.27, 0.0, 0.951), Vector3(-0.27, 0.0, 0.78), 180.0)]
		),
		_make_front_facing_spec(
			"ba_hina_upright_piano", "feature", "Piano_01", "日奈的立式钢琴",
			"ba_hina_upright_piano", ["play_piano"], Vector3(1.7, 0.0, 1.35), 0.0,
			Vector3(1.48, 1.2422, 0.8736), "play_piano",
			[_make_slot(Vector3(0.0, 0.0, 0.957), Vector3(0.0, 0.44, 0.3122), 180.0)]
		),
		_make_front_facing_spec(
			"ba_kazusa_guitar_corner", "feature", "Guitar_01", "千纱的电贝斯练习角",
			"ba_kazusa_guitar_corner", ["play_guitar"], Vector3(1.7, 0.0, 1.35), 0.0,
			Vector3(1.4744, 1.3453, 0.6935), "play_guitar",
			[_make_slot(Vector3(0.02, 0.0, 0.867), Vector3(0.02, 0.0, 0.67), 180.0)]
		),
		_make_front_facing_spec(
			"ba_midori_art_easel", "feature", "Easel_01", "绿的原木画架",
			"ba_midori_art_easel", ["paint_art"], Vector3(1.7, 0.0, 1.35), 0.0,
			Vector3(1.2906, 1.5486, 0.8024), "paint_art",
			[_make_slot(Vector3(0.0, 0.0, 0.921), Vector3(0.0, 0.0, 0.74), 180.0)]
		),
		_make_front_facing_spec(
			"ba_shiroko_road_bike_rack", "feature", "BikeRack_01", "白子的公路车养护架",
			"ba_shiroko_road_bike_rack", ["tune_bike"], Vector3(1.7, 0.0, 1.35), 0.0,
			Vector3(1.642, 1.431, 0.65), "tune_bike",
			[_make_slot(Vector3(0.0, 0.0, 0.845), Vector3(0.0, 0.0, 0.66), 180.0)]
		),
		_make_front_facing_spec(
			"ba_mika_princess_vanity", "feature", "Vanity_01", "未花的蝴蝶结梳妆台",
			"ba_mika_princess_vanity", ["groom_vanity"], Vector3(1.7, 0.0, 1.35), 0.0,
			Vector3(1.36, 1.5435, 0.7976), "groom_vanity",
			[_make_slot(Vector3(0.0, 0.0, 0.919), Vector3(0.0, 0.44, 0.2047), 180.0)]
		),
		_make_front_facing_spec(
			"ba_kisaki_oriental_tea_pavilion", "feature", "TeaSet_01", "山海经紫檀功夫茶案",
			"ba_kisaki_oriental_tea_pavilion", ["tea_party", "brew_coffee"], Vector3(1.7, 0.0, 1.35), 0.0,
			Vector3(1.8408, 1.622, 1.0752), "tea_party",
			[_make_slot(Vector3(-0.565, 0.0, 1.058), Vector3(-0.565, 0.18, 0.3306), 90.0), _make_slot(Vector3(0.565, 0.0, 1.058), Vector3(0.565, 0.18, 0.3306), -90.0)]
		),
	]
	_cached_zone_items["feature"] = feature_items

	# =========================================================================
	# 4 One-Click Theme Presets
	# =========================================================================
	_cached_presets = [
		{
			"preset_id": "default_schale",
			"display_name": "经典夏莱阳光小屋",
			"subtitle": "经典温暖木质单人床、书桌、薄荷冰箱与双人沙发",
			"layout": {
				"bed": "bed_default",
				"desk": "desk_default",
				"fridge": "fridge_default",
				"sofa": "sofa_default",
				"decor": "none",
				"feature": "none",
			},
		},
		{
			"preset_id": "millennium_gamedev",
			"display_name": "千禧年游戏开发部",
			"subtitle": "双摇杆发光街机、佩洛洛懒人沙发、满载原木书柜与双人床",
			"layout": {
				"bed": "kk_double_bed",
				"desk": "desk_default",
				"fridge": "fridge_default",
				"sofa": "ba_peroro_sofa",
				"decor": "ba_loaded_bookcase",
				"feature": "ba_arcade",
			},
		},
		{
			"preset_id": "trinity_teaparty",
			"display_name": "圣三一午后茶话会",
			"subtitle": "三层英式下午茶圆桌、玻璃甜点展示柜、暖黄布艺沙发与书画边柜",
			"layout": {
				"bed": "kk_double_bed",
				"desk": "desk_default",
				"fridge": "ba_gelato_counter",
				"sofa": "kk_plush_sofa",
				"decor": "kk_dresser_cabinet",
				"feature": "ba_trinity_tea",
			},
		},
		{
			"preset_id": "peroro_cafe",
			"display_name": "佩洛洛特调咖啡屋",
			"subtitle": "夏莱双头意式咖啡吧台、战术白板、甜点柜、佩洛洛沙发与书柜",
			"layout": {
				"bed": "bed_default",
				"desk": "ba_schale_whiteboard",
				"fridge": "ba_gelato_counter",
				"sofa": "ba_peroro_sofa",
				"decor": "ba_loaded_bookcase",
				"feature": "ba_coffee_bar",
			},
		},
	]
