class_name RoomBuilder
extends Node3D

## V4.1 Cutaway Dollhouse Room Builder (6-Keyframe Cinematic Day-Night Lighting & Dynamic Sky)
## - 3-Wall Architectural Miniature Box: Interior 7.6m (X) x 6.0m (Z) x 3.1m (Y) (100% nav/furniture compatible)
## - Slender 0.16m foundation plinth, 0.16m walls, 0.065m front cutaway sill + oak step notch, 0.075m top beam rim
## - Warm sandstone Section Poche (#DDD3C5) with crisp warm-cream reveal trim (#F7F3EC)
## - Real hollow sunlit window cutout on Left Wall with mullions, oak sill, potted plant, curtains, procedural day-night sky
## - Forward+ WorldEnvironment (6-anchor smoothstep cyclic day-night curve, Filmic, SSAO, Softlight Glow)
## - 1024x1024 procedural narrow-plank staggered maple hardwood floor + 4 zone-matched soft mats

const ROOM_W := 7.6
const ROOM_D := 6.0
const HALF_W := ROOM_W * 0.5  # 3.8
const HALF_D := ROOM_D * 0.5  # 3.0
const WALL_H := 3.10
const WALL_T := 0.16
const PLINTH_H := 0.16
const FRONT_SILL_H := 0.065
const TOP_CAP_H := 0.075
const TOP_RIM_INSET := 0.12

const BG_DAY_COLOR := Color("#EAE3D7")
const BG_NIGHT_COLOR := Color("#283454")

# Left wall real hollow window cutout bounds
const WIN_Z_MIN := -0.35
const WIN_Z_MAX := 1.55
const WIN_Y_MIN := 0.98
const WIN_Y_MAX := 2.52

const _FurnitureCatalog = preload("res://scripts/FurnitureCatalog.gd")
const _WorldCatalog = preload("res://scripts/world/WorldCatalog.gd")

const CLASSIC_RESIDENCE: String = "classic_residence"
const SPACE_LAYOUT_ARCHETYPES: Dictionary = {
	"room_ako": CLASSIC_RESIDENCE,
	"apt_red_202": CLASSIC_RESIDENCE,
	"apt_green_202": CLASSIC_RESIDENCE,
	"room_hina": "mirrored_suite",
	"apt_red_201": "mirrored_suite",
	"apt_red_301": "mirrored_suite",
	"apt_green_302": "mirrored_suite",
	"room_abydos": "dorm_lounge",
	"dorm_gamedev": "dorm_lounge",
	"apt_green_201": "dorm_lounge",
	"apt_green_301": "dorm_lounge",
	"club_gamedev": "academy_club",
	"club_prefect": "academy_club",
	"shop_angel24": "commercial_shop",
	"shop_cafe": "commercial_shop",
	"shop_bookshop": "commercial_shop",
	"outdoor_park": "outdoor_courtyard",
}

# Item keys take precedence over zone keys when the model needs different clearance.
const ARCHETYPE_ZONE_TRANSFORMS: Dictionary = {
	"mirrored_suite": {
		"bed": {"pos": Vector3(2.20, 0.0, -1.76), "rot_y": -90.0},
		"desk": {"pos": Vector3(-2.05, 0.0, -2.15), "rot_y": 0.0},
		"fridge": {"pos": Vector3(-0.50, 0.0, -2.35), "rot_y": 0.0},
		"sofa": {"pos": Vector3(1.15, 0.0, 1.19), "rot_y": 180.0},
		"decor": {"pos": Vector3(3.38, 0.0, -0.02), "rot_y": -90.0},
		"feature": {"pos": Vector3(-2.34, 0.0, 1.08), "rot_y": 90.0},
		"ba_trinity_tea": {"pos": Vector3(-2.15, 0.0, 1.08), "rot_y": 0.0},
	},
	"dorm_lounge": {
		"bed": {"pos": Vector3(-2.43, 0.0, -1.98), "rot_y": -90.0},
		"kk_double_bed": {"pos": Vector3(-1.95, 0.0, -1.91), "rot_y": -90.0},
		"desk": {"pos": Vector3(2.35, 0.0, -2.10), "rot_y": 0.0},
		"fridge": {"pos": Vector3(0.02, 0.0, -2.40), "rot_y": 0.0},
		"sofa": {"pos": Vector3(-0.30, 0.0, 1.28), "rot_y": 180.0},
		"decor": {"pos": Vector3(3.35, 0.0, -0.25), "rot_y": -90.0},
		"feature": {"pos": Vector3(-2.40, 0.0, 0.74), "rot_y": 90.0},
		"ba_tv_console": {"pos": Vector3(-0.05, 0.0, -0.40), "rot_y": 0.0},
		"ba_trinity_tea": {"pos": Vector3(-1.86, 0.0, 0.57), "rot_y": 0.0},
	},
	"academy_club": {
		"desk": {"pos": Vector3(-1.02, 0.0, -0.90), "rot_y": 0.0},
		"fridge": {"pos": Vector3(3.21, 0.0, -0.92), "rot_y": -90.0},
		"sofa": {"pos": Vector3(0.60, 0.0, 1.28), "rot_y": 180.0},
		"decor": {"pos": Vector3(-2.31, 0.0, -2.62), "rot_y": 0.0},
		"feature": {"pos": Vector3(1.62, 0.0, -2.32), "rot_y": 0.0},
	},
	"commercial_shop": {
		"desk": {"pos": Vector3(2.08, 0.0, -2.10), "rot_y": 0.0},
		"fridge": {"pos": Vector3(-0.45, 0.0, -2.22), "rot_y": 0.0},
		"sofa": {"pos": Vector3(-2.33, 0.0, 0.95), "rot_y": 90.0},
		"decor": {"pos": Vector3(-2.65, 0.0, -2.48), "rot_y": 0.0},
		"feature": {"pos": Vector3(0.72, 0.0, 0.84), "rot_y": 0.0},
		"kk_bistro_table": {"pos": Vector3(1.16, 0.0, 1.05), "rot_y": 0.0},
	},
}

# Rug center (X, Z) and outer dimensions (width, depth).
const ARCHETYPE_RUG_LAYOUTS: Dictionary = {
	"mirrored_suite": {
		"bed": [Vector2(2.05, -1.43), Vector2(2.36, 2.16)],
		"desk": [Vector2(-2.05, -1.78), Vector2(1.60, 1.42)],
		"fridge": [Vector2(-0.49, -1.99), Vector2(1.45, 1.17)],
		"sofa": [Vector2(1.15, 1.06), Vector2(2.35, 1.84)],
	},
	"dorm_lounge": {
		"bed": [Vector2(-2.40, -1.46), Vector2(2.30, 2.08)],
		"desk": [Vector2(2.35, -1.72), Vector2(1.70, 1.48)],
		"fridge": [Vector2(0.02, -2.00), Vector2(1.75, 1.15)],
		"sofa": [Vector2(-0.30, 1.31), Vector2(2.16, 1.90)],
	},
	"academy_club": {
		"desk": [Vector2(-1.03, -0.62), Vector2(1.65, 1.32)],
		"fridge": [Vector2(2.93, -0.91), Vector2(1.22, 1.79)],
		"sofa": [Vector2(0.60, 1.34), Vector2(2.12, 1.68)],
	},
	"commercial_shop": {
		"desk": [Vector2(2.08, -1.85), Vector2(1.57, 1.23)],
		"fridge": [Vector2(-0.45, -1.92), Vector2(1.88, 1.07)],
		"sofa": [Vector2(-2.06, 0.95), Vector2(1.84, 2.19)],
	},
}

# Per-item placements keep a user's alternate furniture on the archetype defaults.
# Each entry holds (X, yaw in degrees, Z).
const SPACE_ITEM_TRANSFORMS: Dictionary = {
	"room_hina": {
		"desk_default": Vector3(-2.35, 0, -2.27),
		"ba_prefect_archive_wall": Vector3(3.43, -90, -0.18),
		"ba_hina_upright_piano": Vector3(-2.98, 90, 0.55),
	},
	"room_abydos": {
		"ba_hoshino_whale_daybed": Vector3(-2.54, 0, -2.19),
		"ba_shiroko_road_bike_rack": Vector3(-3.10, 90, 0.94),
	},
	"apt_red_201": {
		"ba_yuuka_accounting_station": Vector3(-2.35, 0, -2.37),
		"kk_mint_fridge": Vector3(-0.76, 0, -2.30),
	},
	"apt_red_202": {
		"bed_default": Vector3(-2.90, 0, -1.88),
		"desk_default": Vector3(1.29, 0, -2.42),
		"ba_bookshop_library_wall": Vector3(-0.63, 0, -2.58),
		"kk_bistro_table": Vector3(1.48, -10, 1.18),
	},
	"apt_red_301": {
		"ba_aru_boss_desk": Vector3(-2.15, 0, -2.28),
		"ba_tv_console": Vector3(-2.86, 90, 0.95),
	},
	"apt_green_201": {
		"ba_mika_canopy_bed": Vector3(-2.42, 0, -2.14),
		"ba_mika_princess_vanity": Vector3(-3.02, 90, 0.87),
	},
	"apt_green_202": {
		"ba_mari_chapel_nook": Vector3(-0.56, 0, -2.48),
		"kk_bistro_table": Vector3(1.58, -10, 1.24),
	},
	"apt_green_301": {
		"ba_kazusa_guitar_corner": Vector3(-3.07, 90, 0.87),
	},
	"apt_green_302": {
		"ba_kisaki_lacquer_bed": Vector3(2.16, 0, -2.04),
		"ba_kisaki_antique_shelf": Vector3(3.51, -90, -0.13),
		"ba_kisaki_oriental_tea_pavilion": Vector3(-2.26, 0, -2.22),
	},
	"dorm_gamedev": {
		"ba_gamedev_dev_cluster": Vector3(2.35, 0, -2.26),
		"ba_midori_art_easel": Vector3(-3.00, 90, 0.92),
	},
	"club_gamedev": {
		"ba_gamedev_dev_cluster": Vector3(-0.85, 0, -1.23),
		"ba_loaded_bookcase": Vector3(-1.95, 0, -2.66),
		"ba_arcade": Vector3(1.72, 0, -2.42),
	},
	"club_prefect": {
		"ba_prefect_command_desk": Vector3(-0.40, 0, -1.07),
		"ba_prefect_archive_wall": Vector3(1.35, 0, -2.64),
		"ba_coffee_bar": Vector3(-2.95, 90, -0.78),
	},
	"shop_angel24": {
		"ba_angel24_checkout": Vector3(2.52, 0, -2.30),
		"ba_angel24_gondola": Vector3(-0.05, 0, -1.20),
		"ba_angel24_window_bar": Vector3(-3.10, 90, 0.78),
		"ba_coffee_bar": Vector3(-2.43, 0, -2.37),
	},
	"shop_cafe": {
		"ba_cafe_service_counter": Vector3(0.0, 0, -2.32),
		"ba_gelato_counter": Vector3(2.56, 0, -2.30),
		"ba_bakery_rack_decor": Vector3(-2.56, 0, -2.40),
		"ba_cafe_bistro_booth": Vector3(-1.58, 0, 0.75),
	},
	"shop_bookshop": {
		"ba_bookshop_library_wall": Vector3(0.25, 0, -2.53),
		"ba_bookshop_bakery_rack": Vector3(-2.47, 0, -2.49),
		"kk_plush_sofa": Vector3(-2.93, 90, 0.75),
		"ba_bookshop_bistro": Vector3(1.10, 0, 0.75),
	},
}

const SPACE_RUG_LAYOUTS: Dictionary = {
	"room_hina": {"desk": [Vector2(-2.35, -1.72), Vector2(1.76, 1.50)]},
	"apt_red_201": {
		"desk": [Vector2(-2.38, -1.91), Vector2(2.12, 1.50)],
		"fridge": [Vector2(-0.74, -1.96), Vector2(1.14, 1.17)],
	},
	"apt_red_202": {
		"bed": [Vector2(-2.33, -1.65), Vector2(2.05, 2.15)],
		"desk": [Vector2(1.31, -1.95), Vector2(1.88, 1.50)],
	},
	"apt_green_302": {"bed": [Vector2(1.96, -1.77), Vector2(2.73, 1.90)]},
	"club_gamedev": {"desk": [Vector2(-0.85, -0.92), Vector2(2.32, 1.30)]},
	"club_prefect": {"desk": [Vector2(-0.37, -0.96), Vector2(2.20, 1.47)]},
	"shop_angel24": {
		"desk": [Vector2(2.54, -1.96), Vector2(2.12, 1.23)],
		"fridge": [Vector2(-0.05, -0.98), Vector2(2.00, 1.20)],
		"sofa": [Vector2(-2.97, 0.78), Vector2(1.30, 2.02)],
	},
	"shop_cafe": {
		"fridge": [Vector2(2.56, -1.98), Vector2(1.94, 1.32)],
		"sofa": [Vector2(-1.58, 0.97), Vector2(2.20, 1.57)],
	},
	"shop_bookshop": {
		"fridge": [Vector2(-2.47, -2.12), Vector2(1.94, 1.25)],
		"sofa": [Vector2(-2.60, 0.75), Vector2(1.82, 2.15)],
	},
}

const SPACE_SHELL_STYLES: Dictionary = {
	"classic_home": "",
	"convenience_store": "StoreShellGroup",
	"patisserie_cafe": "CafeShellGroup",
	"artisan_bookshop": "BookshopShellGroup",
	"shanhaijing_oriental": "OrientalShellGroup",
	"academy_club": "AcademyShellGroup",
}

const SPACE_SHELL_OVERRIDES: Dictionary = {
	"shop_angel24": "convenience_store",
	"shop_cafe": "patisserie_cafe",
	"shop_bookshop": "artisan_bookshop",
	"apt_green_302": "shanhaijing_oriental",
	"club_gamedev": "academy_club",
	"club_prefect": "academy_club",
}

const FIXED_SEAT_MESHES: Dictionary = {
	"ba_gamedev_dev_cluster": ["White gaming seat shell", "White gaming seat shell_001"],
	"ba_prefect_command_desk": ["Executive purple-black leather seat"],
	"ba_aru_boss_desk": ["Seat | Aru burgundy leather executive chair"],
	"ba_yuuka_accounting_station": ["Seat | Yuuka office chair"],
	"ba_angel24_window_bar": ["Stool enamel seat shell", "Stool enamel seat shell_001"],
	"ba_hina_upright_piano": ["Seat | Hina bench"],
	"ba_mika_princess_vanity": ["Seat | Mika vanity velvet stool"],
}

const INTERIOR_THEME_PALETTES: Dictionary = {
	"residential_cozy": {
		"floor_type": "wood",
		"wall_upper": Color("#F8F6F2"),
		"wainscot": Color("#EBE1D5"),
		"batten": Color("#E3D6C7"),
		"floor_tint": Color.WHITE,
		"floor_roughness": 0.80,
		"oak": Color("#D4AA7E"),
		"oak_dark": Color("#BA8E64"),
		"curtain": Color("#F2ECE2"),
		"door_leaf": Color("#F2EAE0"),
		"door_panel": Color("#E8DDD0"),
		"rugs": {
			"bed": [Color("#F4D6DC"), Color("#FBECEF")],
			"desk": [Color("#C6DDEE"), Color("#D7E8F4")],
			"fridge": [Color("#F4E4B4"), Color("#FAF0CE")],
			"sofa": [Color("#E7DAC7"), Color("#F2E8D8")],
		},
	},
	"residential_quiet": {
		"floor_type": "wood",
		"wall_upper": Color("#F3F0F8"),
		"wainscot": Color("#DDD6E8"),
		"batten": Color("#CFC6DC"),
		"floor_tint": Color("#C8B8AC"),
		"floor_roughness": 0.82,
		"oak": Color("#9E887B"),
		"oak_dark": Color("#7E6A60"),
		"curtain": Color("#DDD4EC"),
		"door_leaf": Color("#E4DEEE"),
		"door_panel": Color("#D4CCE2"),
		"rugs": {
			"bed": [Color("#D8CEE8"), Color("#EAE4F5")],
			"desk": [Color("#C9D3E6"), Color("#DCE4F2")],
			"fridge": [Color("#DFD7CC"), Color("#EDE7DF")],
			"sofa": [Color("#D6CEDF"), Color("#E6E0ED")],
		},
	},
	"residential_sunny": {
		"floor_type": "wood",
		"wall_upper": Color("#FFF9EE"),
		"wainscot": Color("#EDE0C2"),
		"batten": Color("#E0D0AD"),
		"floor_tint": Color("#FBE9CE"),
		"floor_roughness": 0.78,
		"oak": Color("#DBB37B"),
		"oak_dark": Color("#BD935B"),
		"curtain": Color("#CFE8F7"),
		"door_leaf": Color("#F5EBD6"),
		"door_panel": Color("#E8DABE"),
		"rugs": {
			"bed": [Color("#F5DFB0"), Color("#FBF0D2")],
			"desk": [Color("#BFE0F5"), Color("#D6ECF9")],
			"fridge": [Color("#F3D7A6"), Color("#FAE8C8")],
			"sofa": [Color("#EBDDC2"), Color("#F5EBDA")],
		},
	},
	"residential_crisp": {
		"floor_type": "wood",
		"wall_upper": Color("#F4F8FC"),
		"wainscot": Color("#D5E2EE"),
		"batten": Color("#C2D4E4"),
		"floor_tint": Color("#EAE5DF"),
		"floor_roughness": 0.78,
		"oak": Color("#BFA892"),
		"oak_dark": Color("#9E8974"),
		"curtain": Color("#D2E3F4"),
		"door_leaf": Color("#E6EFF7"),
		"door_panel": Color("#D5E2EE"),
		"rugs": {
			"bed": [Color("#C8DCF0"), Color("#DFECF8")],
			"desk": [Color("#B8D2EC"), Color("#D2E4F5")],
			"fridge": [Color("#D7E4EC"), Color("#E8F0F5")],
			"sofa": [Color("#D4DFE8"), Color("#E5EDF4")],
		},
	},
	"residential_elegant": {
		"floor_type": "wood",
		"wall_upper": Color("#FBF9FD"),
		"wainscot": Color("#DFDFEC"),
		"batten": Color("#CFCFE0"),
		"floor_tint": Color("#E7E2DE"),
		"floor_roughness": 0.79,
		"oak": Color("#C2B1A0"),
		"oak_dark": Color("#A29180"),
		"curtain": Color("#D8E4F2"),
		"door_leaf": Color("#EEEBF5"),
		"door_panel": Color("#DFDCEB"),
		"rugs": {
			"bed": [Color("#DFD9EE"), Color("#EEEAF7")],
			"desk": [Color("#CEDCF0"), Color("#E2EBF8")],
			"fridge": [Color("#E4E2EC"), Color("#F1EFF6")],
			"sofa": [Color("#DBDDE8"), Color("#EAEBF3")],
		},
	},
	"residential_bold": {
		"floor_type": "wood",
		"wall_upper": Color("#FCF4F0"),
		"wainscot": Color("#C99D99"),
		"batten": Color("#B68884"),
		"floor_tint": Color("#C49E8E"),
		"floor_roughness": 0.76,
		"oak": Color("#9C6E60"),
		"oak_dark": Color("#7A5146"),
		"curtain": Color("#D89AA4"),
		"door_leaf": Color("#DFB8B4"),
		"door_panel": Color("#CCA29E"),
		"rugs": {
			"bed": [Color("#DFB0B6"), Color("#F0CED3")],
			"desk": [Color("#CBB4B8"), Color("#DFCDD0")],
			"fridge": [Color("#DFC2B4"), Color("#EED8CE")],
			"sofa": [Color("#D4AEAA"), Color("#E6C9C6")],
		},
	},
	"residential_pastel": {
		"floor_type": "wood",
		"wall_upper": Color("#FFF5F9"),
		"wainscot": Color("#F3D8E4"),
		"batten": Color("#E8C4D4"),
		"floor_tint": Color("#F8EAE6"),
		"floor_roughness": 0.78,
		"oak": Color("#DFB8A6"),
		"oak_dark": Color("#C49A88"),
		"curtain": Color("#F7D6E4"),
		"door_leaf": Color("#F9E4ED"),
		"door_panel": Color("#EFD1DF"),
		"rugs": {
			"bed": [Color("#F6C9DC"), Color("#FCE1EC")],
			"desk": [Color("#D7D8F2"), Color("#EAEAF9")],
			"fridge": [Color("#F7DFCA"), Color("#FBEEDE")],
			"sofa": [Color("#F2D2E0"), Color("#F9E5EE")],
		},
	},
	"residential_ivory": {
		"floor_type": "wood",
		"wall_upper": Color("#FFFDF6"),
		"wainscot": Color("#ECE4D2"),
		"batten": Color("#DFD4BE"),
		"floor_tint": Color("#F2ECE0"),
		"floor_roughness": 0.80,
		"oak": Color("#D1B48C"),
		"oak_dark": Color("#B4966D"),
		"curtain": Color("#F7F1E2"),
		"door_leaf": Color("#F6F0E4"),
		"door_panel": Color("#EAE1D0"),
		"rugs": {
			"bed": [Color("#EFE4CE"), Color("#F8F1E3")],
			"desk": [Color("#D5E3EE"), Color("#E6EFF6")],
			"fridge": [Color("#F2E7CA"), Color("#F9F2DF")],
			"sofa": [Color("#EAE1D2"), Color("#F4EEE3")],
		},
	},
	"residential_cool": {
		"floor_type": "wood",
		"wall_upper": Color("#F2F0F6"),
		"wainscot": Color("#D2CBD9"),
		"batten": Color("#C1B8CB"),
		"floor_tint": Color("#B8B0BC"),
		"floor_roughness": 0.82,
		"oak": Color("#8E808C"),
		"oak_dark": Color("#6F626E"),
		"curtain": Color("#C8BCD6"),
		"door_leaf": Color("#DFDAE6"),
		"door_panel": Color("#CDC6D7"),
		"rugs": {
			"bed": [Color("#CABED6"), Color("#DFD7E8")],
			"desk": [Color("#BEC8D8"), Color("#D5DCE8")],
			"fridge": [Color("#D4CBD0"), Color("#E6E0E3")],
			"sofa": [Color("#C8C2CE"), Color("#DCD8E0")],
		},
	},
	"residential_oriental": {
		"floor_type": "wood",
		"wall_upper": Color("#FAF5E8"),
		"wainscot": Color("#B5C7BE"),
		"batten": Color("#9EB5AA"),
		"floor_tint": Color("#A9876E"),
		"floor_roughness": 0.76,
		"oak": Color("#8D644B"),
		"oak_dark": Color("#6B4935"),
		"curtain": Color("#BDD4C8"),
		"door_leaf": Color("#D5DCD0"),
		"door_panel": Color("#C0CCB9"),
		"rugs": {
			"bed": [Color("#C4D6CC"), Color("#DCE8E1")],
			"desk": [Color("#D2D4C0"), Color("#E4E6D8")],
			"fridge": [Color("#DECDB4"), Color("#EDE1CF")],
			"sofa": [Color("#C8D4C4"), Color("#DEE6DB")],
		},
	},
	"residential_gamedev": {
		"floor_type": "wood",
		"wall_upper": Color("#F2F9FF"),
		"wainscot": Color("#CBE4F0"),
		"batten": Color("#B6D6E6"),
		"floor_tint": Color("#ECEAE2"),
		"floor_roughness": 0.78,
		"oak": Color("#C8B090"),
		"oak_dark": Color("#AA9171"),
		"curtain": Color("#C6E2F8"),
		"door_leaf": Color("#E2F0FA"),
		"door_panel": Color("#CEE3F2"),
		"rugs": {
			"bed": [Color("#C5E4F7"), Color("#DEF1FC")],
			"desk": [Color("#C7E8DE"), Color("#DFF4EE")],
			"fridge": [Color("#F4E4BC"), Color("#FAF0D6")],
			"sofa": [Color("#D4DDF4"), Color("#E7ECFA")],
		},
	},
	"academy_clubroom": {
		"floor_type": "tile",
		"wall_upper": Color("#F2F7FC"),
		"wainscot": Color("#CBDCEB"),
		"batten": Color("#B6CCE0"),
		"floor_tint": Color("#DCE6F0"),
		"floor_roughness": 0.62,
		"oak": Color("#B5BAC4"),
		"oak_dark": Color("#8E96A4"),
		"curtain": Color("#C4DCF2"),
		"door_leaf": Color("#DFE9F3"),
		"door_panel": Color("#CCD9E7"),
		"rugs": {
			"bed": [Color("#C8DCF0"), Color("#DFECF8")],
			"desk": [Color("#B8D6F0"), Color("#D4E7F7")],
			"fridge": [Color("#CFE2EB"), Color("#E4F0F5")],
			"sofa": [Color("#C4D8EE"), Color("#DCEAF7")],
		},
	},
	"academy_prefect": {
		"floor_type": "wood",
		"wall_upper": Color("#F1EFF2"),
		"wainscot": Color("#C7B8C0"),
		"batten": Color("#B3A2AC"),
		"floor_tint": Color("#AE988C"),
		"floor_roughness": 0.78,
		"oak": Color("#8A6D62"),
		"oak_dark": Color("#6B5148"),
		"curtain": Color("#BDB4C4"),
		"door_leaf": Color("#D6CCD2"),
		"door_panel": Color("#C4B7BF"),
		"rugs": {
			"bed": [Color("#CDBEC6"), Color("#E1D6DC")],
			"desk": [Color("#C0BAC8"), Color("#D8D4DF")],
			"fridge": [Color("#D2C5BE"), Color("#E4DBD6")],
			"sofa": [Color("#C7BBC2"), Color("#DDD4D9")],
		},
	},
	"commercial_angel24": {
		"floor_type": "tile",
		"wall_upper": Color("#F7FBFF"),
		"wainscot": Color("#BCE0F5"),
		"batten": Color("#A4D2EE"),
		"floor_tint": Color("#EDF4FA"),
		"floor_roughness": 0.56,
		"oak": Color("#C2D0DC"),
		"oak_dark": Color("#9FB3C4"),
		"curtain": Color("#B5DCF4"),
		"door_leaf": Color("#E2F1FB"),
		"door_panel": Color("#CCE5F6"),
		"rugs": {
			"bed": [Color("#C4E2F6"), Color("#DFF0FB")],
			"desk": [Color("#B9DFF5"), Color("#D6EEFA")],
			"fridge": [Color("#C8E7F2"), Color("#E1F3F9")],
			"sofa": [Color("#CCE4F4"), Color("#E3F1FA")],
		},
	},
	"commercial_cafe": {
		"floor_type": "tile",
		"wall_upper": Color("#FFF7EE"),
		"wainscot": Color("#EBD1C0"),
		"batten": Color("#DEC0AC"),
		"floor_tint": Color("#F2DFCD"),
		"floor_roughness": 0.64,
		"oak": Color("#C99974"),
		"oak_dark": Color("#A97A57"),
		"curtain": Color("#F3D2D8"),
		"door_leaf": Color("#F4E4D8"),
		"door_panel": Color("#E7D1C2"),
		"rugs": {
			"bed": [Color("#F2CED5"), Color("#F9E3E8")],
			"desk": [Color("#EBD5C2"), Color("#F5E7DA")],
			"fridge": [Color("#F5DEC4"), Color("#FAEEDD")],
			"sofa": [Color("#EED6CE"), Color("#F7E8E3")],
		},
	},
	"commercial_bookshop": {
		"floor_type": "wood",
		"wall_upper": Color("#FCF6EA"),
		"wainscot": Color("#DEC6A8"),
		"batten": Color("#CEB291"),
		"floor_tint": Color("#C9AA88"),
		"floor_roughness": 0.80,
		"oak": Color("#B5885E"),
		"oak_dark": Color("#926944"),
		"curtain": Color("#E5CEB2"),
		"door_leaf": Color("#ECE0CE"),
		"door_panel": Color("#DECDB6"),
		"rugs": {
			"bed": [Color("#E6D1B8"), Color("#F2E5D5")],
			"desk": [Color("#D4C9B8"), Color("#E7E0D5")],
			"fridge": [Color("#EBD9BC"), Color("#F5EBD8")],
			"sofa": [Color("#DFCCB4"), Color("#EFE2D2")],
		},
	},
	"outdoor_park": {
		"floor_type": "tile",
		"wall_upper": Color("#ECF6FD"),
		"wainscot": Color("#C5DFC0"),
		"batten": Color("#B0D0AA"),
		"floor_tint": Color("#DFE6D8"),
		"floor_roughness": 0.86,
		"oak": Color("#B89E78"),
		"oak_dark": Color("#967D5A"),
		"curtain": Color("#D0E8D2"),
		"door_leaf": Color("#DCE9D8"),
		"door_panel": Color("#C9DBC4"),
		"rugs": {
			"bed": [Color("#CBE0C6"), Color("#E1EFE0")],
			"desk": [Color("#C4DDEA"), Color("#DCECF4")],
			"fridge": [Color("#E0E4C6"), Color("#EFF2DF")],
			"sofa": [Color("#D2E2CC"), Color("#E6F0E2")],
		},
	},
}

var nav_region: NavigationRegion3D
var _previous_room_iteration: int = -1
var furniture_map: Dictionary = {}  # id -> InteractableFurniture
var current_layout: Dictionary = {}  # zone_id (String) -> item_id (String)
var _active_preset_id: String = _FurnitureCatalog.DEFAULT_PRESET_ID
var _zone_furniture_nodes: Dictionary = {}  # zone_id (String) -> InteractableFurniture
var _zone_furniture_ids: Dictionary = {}  # zone_id (String) -> furniture_id (String)
var _active_interior_theme: String = "residential_cozy"
var _active_space_id: String = "room_ako"
var _active_space_kind: String = "residence"
var _active_archetype: String = CLASSIC_RESIDENCE
var _active_shell_style: String = "classic_home"

var world_env: WorldEnvironment
var _env: Environment
var sun_light: DirectionalLight3D
var ceiling_bounce: OmniLight3D
var right_fill: OmniLight3D
var bedside_lamp_light: OmniLight3D
var desk_lamp_light: OmniLight3D
var desk_in_use: bool = false
var bed_in_use: bool = false

# Dynamic procedural exterior sky panel & practical emissive materials
var sky_panel: MeshInstance3D
var _sky_shader_mat: ShaderMaterial
var _sky_time: float = 0.0
var _weather_id: String = "sunny"
var _last_hour: float = 8.0

var _practical_gains := Vector2.ZERO
var _pendant_glass: Array[StandardMaterial3D] = []
var _bed_lamp_shade_mat: StandardMaterial3D
var _desk_lamp_bulb_mat: StandardMaterial3D
var _monitor_display_mat: StandardMaterial3D

# Real-time back wall clock pivots
var clock_hour_pivot: Node3D
var clock_min_pivot: Node3D

# 6-anchor cyclic day-night keyframes
var _time_keyframes: Array[TimeKeyframe] = []

# Shared reusable architectural materials
var _mat_poche: StandardMaterial3D
var _mat_poche_trim: StandardMaterial3D
var _mat_wall_upper: StandardMaterial3D
var _mat_wainscot: StandardMaterial3D
var _mat_molding_white: StandardMaterial3D
var _mat_oak: StandardMaterial3D
var _mat_oak_dark: StandardMaterial3D
var _mat_brass: StandardMaterial3D

# Cached themeable floor, trim, curtain, door, rug & wall-prop references
var _floor_mat: StandardMaterial3D = null
var _floor_maple_tex: ImageTexture = null
var _floor_tile_tex: ImageTexture = null
var _mat_batten: StandardMaterial3D = null
var _mat_curtain: StandardMaterial3D = null
var _mat_door_leaf: StandardMaterial3D = null
var _mat_door_panel: StandardMaterial3D = null
var _zone_rug_entries: Dictionary = {}
var _bed_wall_props: Array[Node3D] = []
var _desk_wall_props: Array[Node3D] = []
var _residential_wall_props: Array[Node3D] = []
var _legacy_wall_decor: Node3D
var _interior_shell: Node3D
var _archetype_fixture_groups: Dictionary = {}
var _shell_groups: Dictionary = {}
var _home_window_details: Array[Node3D] = []
var _left_wall_details: Array[Node3D] = []
var _home_entrance_details: Array[Node3D] = []
var _zone_slot_targets: Dictionary = {}
var _gamedev_pennant: Node3D
var _prefect_pennant: Node3D
var _store_entrance_sensor: Area3D
var _store_door_panels: Array[Node3D] = []
var _store_door_offset: float = 0.0


class FixedSeatFurniture extends InteractableFurniture:
	var seat_meshes: Array[MeshInstance3D] = []

	func bind_seats(mesh_names: Array) -> void:
		for mesh_name: String in mesh_names:
			var seat: MeshInstance3D = model_root.find_child(mesh_name, true, false) as MeshInstance3D
			seat_meshes.append(seat)
			if seat != null and interaction_pose == "sit_desk":
				_desk_chair_parts.append(seat)

	func get_seat_surface(slot_idx: int) -> MeshInstance3D:
		return seat_meshes[slot_idx] if slot_idx >= 0 and slot_idx < seat_meshes.size() else null

	# The imported chairs are fixed parts of their model, including two independent
	# seats at the game-dev station. Only the classic desk slides a single chair.
	func slide_desk_chair_to(_offset_z: float, _duration: float = 0.32) -> void:
		pass


class TimeKeyframe extends RefCounted:
	var hour: float = 0.0
	var sun_dir: Vector3 = Vector3(0.84, -0.46, 0.16)
	var sun_color: Color = Color.WHITE
	var sun_energy: float = 2.0
	var ambient_color: Color = Color.WHITE
	var ambient_energy: float = 0.45
	var ceiling_color: Color = Color.WHITE
	var ceiling_energy: float = 0.85
	var right_fill_color: Color = Color.WHITE
	var right_fill_energy: float = 0.36
	var bed_lamp_energy: float = 0.08
	var desk_lamp_energy: float = 0.08
	var bed_lamp_color: Color = Color("#FFA74D")
	var desk_lamp_color: Color = Color("#FFC074")
	var lamp_range: float = 3.6
	var lamp_attenuation: float = 1.18
	var bg_color: Color = Color("#EAE3D7")
	var glow_intensity: float = 0.20
	var exposure: float = 1.05
	var night_factor: float = 0.0
	var sky_top: Color = Color("#59A9F5")
	var sky_mid: Color = Color("#AEE0FF")
	var sky_horizon: Color = Color("#FFF5DE")
	var celestial_uv: Vector2 = Vector2(0.70, 0.28)
	var shader_sun_color: Color = Color("#FFF2CC")
	var shader_sun_intensity: float = 1.0
	var shader_moon_intensity: float = 0.0
	var shader_star_intensity: float = 0.0
	var cloud_color: Color = Color.WHITE
	var cloud_alpha: float = 0.44


func _process(delta: float) -> void:
	_sky_time += delta
	if _sky_shader_mat != null:
		_sky_shader_mat.set_shader_parameter("time_sec", _sky_time)
	if _active_shell_style == "convenience_store" and _store_entrance_sensor.is_visible_in_tree():
		var desired_offset: float = 0.46 if _store_entrance_sensor.has_overlapping_bodies() else 0.0
		_store_door_offset = move_toward(_store_door_offset, desired_offset, delta * 1.5)
		_store_door_panels[0].position.x = -0.295 - _store_door_offset
		_store_door_panels[1].position.x = 0.295 + _store_door_offset


func build_room() -> Dictionary:
	name = "DollhouseRoom"
	_init_time_keyframes()
	_init_shared_materials()
	_setup_environment_and_lights()
	_setup_navigation_region()
	_build_plinth_and_floor()
	_interior_shell = Node3D.new()
	_interior_shell.name = "InteriorShell"
	add_child(_interior_shell)
	var first_shell_child: int = get_child_count()
	_build_three_thick_walls()
	var first_window_child: int = get_child_count()
	_build_left_hollow_window_details()
	for child: Node in get_children().slice(first_window_child):
		if child != sky_panel:
			_home_window_details.append(child as Node3D)
	_build_front_cutaway_sill_and_top_frame()
	for child: Node in get_children().slice(first_shell_child):
		# The courtyard shares the right-hand entrance wall with the building.
		if not String(child.name).begins_with("Right"):
			child.reparent(_interior_shell, false)
		if child.name.begins_with("Left"):
			_left_wall_details.append(child as Node3D)
	_build_wall_decorations()
	for child: Node in get_children():
		if child.name.begins_with("Door") or child.name.begins_with("Right"):
			_home_entrance_details.append(child as Node3D)
	_home_entrance_details.append(nav_region.get_node("RightWallCore/RightWallCoreMesh") as Node3D)
	_build_zone_mats()
	_build_archetype_fixtures()
	_build_space_shells()
	_sync_archetype_fixtures()
	_spawn_furniture()
	_cache_practical_emissive_materials()
	update_time_of_day(8.0)
	var bake_info := bake_navigation()
	return bake_info


func _init_shared_materials() -> void:
	_mat_poche = _make_matte_mat(Color("#DDD3C5"), 0.88, 0.0, 0.16)
	_mat_poche_trim = _make_matte_mat(Color("#F7F3EC"), 0.82, 0.0, 0.18)
	_mat_wall_upper = _make_matte_mat(Color("#F8F6F2"), 0.88, 0.0, 0.18)
	_mat_wainscot = _make_matte_mat(Color("#EBE1D5"), 0.84, 0.0, 0.20)
	_mat_molding_white = _make_matte_mat(Color("#FAF8F4"), 0.80, 0.0, 0.22)
	_mat_oak = _make_matte_mat(Color("#D4AA7E"), 0.78, 0.0, 0.24)
	_mat_oak_dark = _make_matte_mat(Color("#BA8E64"), 0.80, 0.0, 0.22)
	_mat_brass = _make_matte_mat(Color("#DFBE7A"), 0.36, 0.65, 0.50)


func _setup_environment_and_lights() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	# Warm airy linen-cream studio backdrop harmonizing with the sunlit diorama room
	_env.background_color = BG_DAY_COLOR

	# Warm interior ambient fill so shadowed corners stay soft & inviting
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.97, 0.93, 0.89, 1.0)
	_env.ambient_light_energy = 0.46

	# Filmic tone mapping for rich warm highlights without white blowout
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_exposure = 1.05
	_env.tonemap_white = 2.18

	# Forward+ SSAO for crisp natural contact shadows in wall corners & under furniture
	_env.ssao_enabled = true
	_env.ssao_radius = 0.55
	_env.ssao_intensity = 1.5
	_env.ssao_power = 1.4
	_env.ssao_detail = 0.5

	# Gentle Softlight glow on warm lamps & sunny window backdrop
	_env.glow_enabled = true
	_env.glow_intensity = 0.22
	_env.glow_bloom = 0.06
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	_env.glow_hdr_threshold = 1.05

	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = _env
	add_child(world_env)

	# Real golden sunlight shining diagonally THROUGH the Left Wall hollow window cutout!
	sun_light = DirectionalLight3D.new()
	sun_light.name = "WindowSunLight"
	sun_light.light_color = Color(1.0, 0.935, 0.82, 1.0)
	sun_light.light_energy = 2.05
	sun_light.shadow_enabled = true
	sun_light.shadow_blur = 2.2
	sun_light.shadow_bias = 0.035
	sun_light.shadow_normal_bias = 1.4
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun_light.directional_shadow_max_distance = 32.0
	# Aim ray direction from upper-left-back through the left cutout window onto sofa, rug, and center-front floor
	# (+Z component ensures zero stray sun leaks through the front open cutaway plane!)
	var sun_dir := Vector3(0.84, -0.46, 0.16).normalized()
	sun_light.basis = Basis.looking_at(sun_dir, Vector3.UP)
	add_child(sun_light)

	# Soft warm interior bounce fill (shadows disabled) so all 3 walls & right-side furniture glow warmly
	ceiling_bounce = OmniLight3D.new()
	ceiling_bounce.name = "InteriorWarmBounce"
	ceiling_bounce.position = Vector3(0.25, 2.72, 0.20)
	ceiling_bounce.light_color = Color(1.0, 0.955, 0.89, 1.0)
	ceiling_bounce.light_energy = 0.85
	ceiling_bounce.omni_range = 12.0
	ceiling_bounce.omni_attenuation = 0.72
	ceiling_bounce.shadow_enabled = false
	add_child(ceiling_bounce)

	# Subtle warm fill on right-front corner (fridge + sideboard + door) for balanced gallery readability
	right_fill = OmniLight3D.new()
	right_fill.name = "RightZoneFill"
	right_fill.position = Vector3(2.10, 2.15, 0.85)
	right_fill.light_color = Color(1.0, 0.96, 0.90, 1.0)
	right_fill.light_energy = 0.36
	right_fill.omni_range = 6.5
	right_fill.omni_attenuation = 1.0
	right_fill.shadow_enabled = false
	add_child(right_fill)

	# Practical Bedside Lamp Light (auto-brightens into cozy warm amber pool in evening/night)
	bedside_lamp_light = OmniLight3D.new()
	bedside_lamp_light.name = "BedsideLampLight"
	bedside_lamp_light.light_color = Color("#FFA74D")
	bedside_lamp_light.light_energy = 0.45
	bedside_lamp_light.omni_range = 3.8
	bedside_lamp_light.omni_attenuation = 1.15
	bedside_lamp_light.shadow_enabled = false
	add_child(bedside_lamp_light)

	# Practical Desk Eye-Care Lamp Light (auto-brightens into warm soft gold pool in evening/night)
	desk_lamp_light = OmniLight3D.new()
	desk_lamp_light.name = "DeskLampLight"
	desk_lamp_light.light_color = Color("#FFC074")
	desk_lamp_light.light_energy = 0.55
	desk_lamp_light.omni_range = 3.8
	desk_lamp_light.omni_attenuation = 1.15
	desk_lamp_light.shadow_enabled = false
	add_child(desk_lamp_light)


func _init_time_keyframes() -> void:
	_time_keyframes.clear()

	# 1. 05:45 — 清晨晨曦 (Peach-Gold Dawn)
	var kf_dawn := TimeKeyframe.new()
	kf_dawn.hour = 5.75
	kf_dawn.sun_dir = Vector3(0.92, -0.26, 0.14)
	kf_dawn.sun_color = Color("#FFB98E")
	kf_dawn.sun_energy = 1.50
	kf_dawn.ambient_color = Color("#D7E2F4")
	kf_dawn.ambient_energy = 0.26
	kf_dawn.ceiling_color = Color("#FFEBD6")
	kf_dawn.ceiling_energy = 0.42
	kf_dawn.right_fill_color = Color("#FFE5CF")
	kf_dawn.right_fill_energy = 0.16
	kf_dawn.bed_lamp_energy = 0.45
	kf_dawn.desk_lamp_energy = 0.35
	kf_dawn.bed_lamp_color = Color("#FFB96C")
	kf_dawn.desk_lamp_color = Color("#FFD18F")
	kf_dawn.lamp_range = 3.8
	kf_dawn.lamp_attenuation = 1.18
	kf_dawn.bg_color = Color("#DFDBD9")
	kf_dawn.glow_intensity = 0.26
	kf_dawn.exposure = 1.02
	kf_dawn.night_factor = 0.28
	kf_dawn.sky_top = Color("#6E78B8")
	kf_dawn.sky_mid = Color("#F29FA3")
	kf_dawn.sky_horizon = Color("#FFD8A0")
	kf_dawn.celestial_uv = Vector2(0.76, 0.62)
	kf_dawn.shader_sun_color = Color("#FFCCA0")
	kf_dawn.shader_sun_intensity = 0.95
	kf_dawn.shader_moon_intensity = 0.05
	kf_dawn.shader_star_intensity = 0.12
	kf_dawn.cloud_color = Color("#FFE5D0")
	kf_dawn.cloud_alpha = 0.48
	_time_keyframes.append(kf_dawn)

	# 2. 09:30 — 明媚上午 (Crisp Sunny Morning)
	var kf_morning := TimeKeyframe.new()
	kf_morning.hour = 9.50
	kf_morning.sun_dir = Vector3(0.84, -0.46, 0.16)
	kf_morning.sun_color = Color("#FFF0D2")
	kf_morning.sun_energy = 2.15
	kf_morning.ambient_color = Color("#F8F0E5")
	kf_morning.ambient_energy = 0.46
	kf_morning.ceiling_color = Color("#FFF4E3")
	kf_morning.ceiling_energy = 0.85
	kf_morning.right_fill_color = Color("#FFF5E6")
	kf_morning.right_fill_energy = 0.36
	kf_morning.bed_lamp_energy = 0.08
	kf_morning.desk_lamp_energy = 0.08
	kf_morning.bed_lamp_color = Color("#FFD190")
	kf_morning.desk_lamp_color = Color("#FFE0AE")
	kf_morning.lamp_range = 3.2
	kf_morning.lamp_attenuation = 1.25
	kf_morning.bg_color = Color("#EAE3D7")
	kf_morning.glow_intensity = 0.20
	kf_morning.exposure = 1.05
	kf_morning.night_factor = 0.0
	kf_morning.sky_top = Color("#59A9F5")
	kf_morning.sky_mid = Color("#AEE0FF")
	kf_morning.sky_horizon = Color("#FFF5DE")
	kf_morning.celestial_uv = Vector2(0.78, 0.28)
	kf_morning.shader_sun_color = Color("#FFF2CC")
	kf_morning.shader_sun_intensity = 1.10
	kf_morning.shader_moon_intensity = 0.0
	kf_morning.shader_star_intensity = 0.0
	kf_morning.cloud_color = Color("#FFFFFF")
	kf_morning.cloud_alpha = 0.44
	_time_keyframes.append(kf_morning)

	# 3. 13:00 — 清亮正午 (Bright Clear Noon)
	var kf_noon := TimeKeyframe.new()
	kf_noon.hour = 13.00
	kf_noon.sun_dir = Vector3(0.66, -0.74, 0.12)
	kf_noon.sun_color = Color("#FFFBF2")
	kf_noon.sun_energy = 2.35
	kf_noon.ambient_color = Color("#F4F7FC")
	kf_noon.ambient_energy = 0.52
	kf_noon.ceiling_color = Color("#FFFDF8")
	kf_noon.ceiling_energy = 0.94
	kf_noon.right_fill_color = Color("#FFFDF8")
	kf_noon.right_fill_energy = 0.42
	kf_noon.bed_lamp_energy = 0.0
	kf_noon.desk_lamp_energy = 0.0
	kf_noon.bed_lamp_color = Color("#FFD9A0")
	kf_noon.desk_lamp_color = Color("#FFE6BC")
	kf_noon.lamp_range = 3.2
	kf_noon.lamp_attenuation = 1.25
	kf_noon.bg_color = Color("#EFECE4")
	kf_noon.glow_intensity = 0.18
	kf_noon.exposure = 1.06
	kf_noon.night_factor = 0.0
	kf_noon.sky_top = Color("#3B93EE")
	kf_noon.sky_mid = Color("#99D8FF")
	kf_noon.sky_horizon = Color("#EFF8FF")
	kf_noon.celestial_uv = Vector2(0.75, 0.18)
	kf_noon.shader_sun_color = Color("#FFFDF0")
	kf_noon.shader_sun_intensity = 1.15
	kf_noon.shader_moon_intensity = 0.0
	kf_noon.shader_star_intensity = 0.0
	kf_noon.cloud_color = Color("#FFFFFF")
	kf_noon.cloud_alpha = 0.36
	_time_keyframes.append(kf_noon)

	# 4. 17:30 — 橘子海落日 (Tangerine Sea Sunset)
	var kf_sunset := TimeKeyframe.new()
	kf_sunset.hour = 17.50
	kf_sunset.sun_dir = Vector3(0.94, -0.21, 0.18)
	kf_sunset.sun_color = Color("#FF7E3B")
	kf_sunset.sun_energy = 2.30
	kf_sunset.ambient_color = Color("#C78272")
	kf_sunset.ambient_energy = 0.25
	kf_sunset.ceiling_color = Color("#FFB17E")
	kf_sunset.ceiling_energy = 0.42
	kf_sunset.right_fill_color = Color("#FFA472")
	kf_sunset.right_fill_energy = 0.18
	kf_sunset.bed_lamp_energy = 1.10
	kf_sunset.desk_lamp_energy = 1.15
	kf_sunset.bed_lamp_color = Color("#FFB05A")
	kf_sunset.desk_lamp_color = Color("#FFC87E")
	kf_sunset.lamp_range = 4.15
	kf_sunset.lamp_attenuation = 1.14
	kf_sunset.bg_color = Color("#DFC8BA")
	kf_sunset.glow_intensity = 0.32
	kf_sunset.exposure = 1.04
	kf_sunset.night_factor = 0.45
	kf_sunset.sky_top = Color("#4A4D8C")
	kf_sunset.sky_mid = Color("#E86B6B")
	kf_sunset.sky_horizon = Color("#FFB14A")
	kf_sunset.celestial_uv = Vector2(0.76, 0.65)
	kf_sunset.shader_sun_color = Color("#FF8C3B")
	kf_sunset.shader_sun_intensity = 1.35
	kf_sunset.shader_moon_intensity = 0.0
	kf_sunset.shader_star_intensity = 0.02
	kf_sunset.cloud_color = Color("#FFC382")
	kf_sunset.cloud_alpha = 0.58
	_time_keyframes.append(kf_sunset)

	# 5. 19:30 — 蓝调暮色 (Blue Hour Twilight)
	var kf_dusk := TimeKeyframe.new()
	kf_dusk.hour = 19.50
	kf_dusk.sun_dir = Vector3(0.82, -0.40, 0.16)
	kf_dusk.sun_color = Color("#688AE0")
	kf_dusk.sun_energy = 0.38
	kf_dusk.ambient_color = Color("#97A4D2")
	kf_dusk.ambient_energy = 0.18
	kf_dusk.ceiling_color = Color("#FFD4AE")
	kf_dusk.ceiling_energy = 0.36
	kf_dusk.right_fill_color = Color("#B5C6FD")
	kf_dusk.right_fill_energy = 0.22
	kf_dusk.bed_lamp_energy = 1.66
	kf_dusk.desk_lamp_energy = 1.37
	kf_dusk.bed_lamp_color = Color("#FFA74D")
	kf_dusk.desk_lamp_color = Color("#FFC074")
	kf_dusk.lamp_range = 4.50
	kf_dusk.lamp_attenuation = 0.68
	kf_dusk.bg_color = Color("#535F89")
	kf_dusk.glow_intensity = 0.38
	kf_dusk.exposure = 1.00
	kf_dusk.night_factor = 0.85
	kf_dusk.sky_top = Color("#1B2654")
	kf_dusk.sky_mid = Color("#31457D")
	kf_dusk.sky_horizon = Color("#7E6B8F")
	kf_dusk.celestial_uv = Vector2(0.79, 0.30)
	kf_dusk.shader_sun_color = Color("#9EB8FF")
	kf_dusk.shader_sun_intensity = 0.08
	kf_dusk.shader_moon_intensity = 0.68
	kf_dusk.shader_star_intensity = 0.60
	kf_dusk.cloud_color = Color("#5E6D9C")
	kf_dusk.cloud_alpha = 0.30
	_time_keyframes.append(kf_dusk)

	# 6. 22:45 — 星月深夜 (Starry Moonlit Night + Cozy Warm Lamps)
	var kf_night := TimeKeyframe.new()
	kf_night.hour = 22.75
	kf_night.sun_dir = Vector3(0.78, -0.46, 0.16)
	kf_night.sun_color = Color("#7DA4F2")
	kf_night.sun_energy = 0.44
	kf_night.ambient_color = Color("#8394C1")
	kf_night.ambient_energy = 0.19
	kf_night.ceiling_color = Color("#F8C99A")
	kf_night.ceiling_energy = 0.32
	kf_night.right_fill_color = Color("#B3C5FF")
	kf_night.right_fill_energy = 0.24
	kf_night.bed_lamp_energy = 1.88
	kf_night.desk_lamp_energy = 1.48
	kf_night.bed_lamp_color = Color("#FFA74D")
	kf_night.desk_lamp_color = Color("#FFC074")
	kf_night.lamp_range = 4.60
	kf_night.lamp_attenuation = 0.64
	kf_night.bg_color = Color("#283454")
	kf_night.glow_intensity = 0.44
	kf_night.exposure = 0.98
	kf_night.night_factor = 1.0
	kf_night.sky_top = Color("#0B1230")
	kf_night.sky_mid = Color("#16244F")
	kf_night.sky_horizon = Color("#283D6E")
	kf_night.celestial_uv = Vector2(0.78, 0.25)
	kf_night.shader_sun_color = Color("#B8D2FF")
	kf_night.shader_sun_intensity = 0.0
	kf_night.shader_moon_intensity = 1.0
	kf_night.shader_star_intensity = 0.95
	kf_night.cloud_color = Color("#364A78")
	kf_night.cloud_alpha = 0.22
	_time_keyframes.append(kf_night)


func set_weather(weather_id: String) -> void:
	var normalized: String = weather_id.strip_edges().to_lower()
	if normalized != "sunny" and normalized != "cloudy" and normalized != "rainy" and normalized != "sakura":
		normalized = "sunny"
	_weather_id = normalized
	update_time_of_day(_last_hour)


func get_weather() -> String:
	return _weather_id


func update_time_of_day(hour_float: float) -> void:
	if _time_keyframes.is_empty():
		_init_time_keyframes()

	var h: float = fposmod(hour_float, 24.0)
	_last_hour = h
	var count: int = _time_keyframes.size()
	var kf_a: TimeKeyframe = _time_keyframes[count - 1]
	var kf_b: TimeKeyframe = _time_keyframes[0]
	var t: float = 0.0

	if h < _time_keyframes[0].hour or h >= _time_keyframes[count - 1].hour:
		# Wrap-around deep night segment (22:45 -> 05:45):
		# Hold starry midnight atmosphere cleanly through ~03:30, then smoothly awaken toward 05:45 dawn
		var span: float = (24.0 - kf_a.hour) + kf_b.hour
		var elapsed: float = (h - kf_a.hour) if h >= kf_a.hour else ((24.0 - kf_a.hour) + h)
		var raw_t: float = clampf(elapsed / maxf(span, 0.001), 0.0, 1.0)
		t = smoothstep(0.68, 1.0, raw_t)
	else:
		for i: int in range(count - 1):
			var cur_kf: TimeKeyframe = _time_keyframes[i]
			var next_kf: TimeKeyframe = _time_keyframes[i + 1]
			if h >= cur_kf.hour and h < next_kf.hour:
				kf_a = cur_kf
				kf_b = next_kf
				var raw_seg: float = clampf((h - cur_kf.hour) / maxf(next_kf.hour - cur_kf.hour, 0.001), 0.0, 1.0)
				t = smoothstep(0.0, 1.0, raw_seg)
				break

	# 1. Environment (backdrop, ambient fill, Filmic exposure, softlight bloom)
	if _env != null:
		var amb_col: Color = kf_a.ambient_color.lerp(kf_b.ambient_color, t)
		var amb_energy: float = lerpf(kf_a.ambient_energy, kf_b.ambient_energy, t)
		var bg_col: Color = kf_a.bg_color.lerp(kf_b.bg_color, t)
		if _weather_id == "cloudy":
			amb_col = amb_col.lerp(Color("#CFD9E8"), 0.18)
			bg_col = bg_col.lerp(Color("#C9D1DC"), 0.20)
		elif _weather_id == "rainy":
			amb_col = amb_col.lerp(Color("#8FA3BE"), 0.34)
			amb_energy *= 0.88
			bg_col = bg_col.lerp(Color("#9AA5B8"), 0.38)
		_env.ambient_light_color = amb_col
		_env.ambient_light_energy = amb_energy
		_env.background_color = bg_col
		_env.glow_intensity = lerpf(kf_a.glow_intensity, kf_b.glow_intensity, t)
		_env.tonemap_exposure = lerpf(kf_a.exposure, kf_b.exposure, t)

	# 2. Directional Window Sun / Moonlight (strictly constrained +X > 0.6 & +Z > 0.10 to enter ONLY through left window)
	if sun_light != null:
		var sun_dir: Vector3 = kf_a.sun_dir.lerp(kf_b.sun_dir, t)
		sun_dir.x = maxf(sun_dir.x, 0.62)
		sun_dir.z = maxf(sun_dir.z, 0.11)
		sun_light.basis = Basis.looking_at(sun_dir.normalized(), Vector3.UP)
		var sun_col: Color = kf_a.sun_color.lerp(kf_b.sun_color, t)
		var sun_en: float = lerpf(kf_a.sun_energy, kf_b.sun_energy, t)
		if _weather_id == "cloudy":
			sun_en *= 0.72
			sun_col = sun_col.lerp(Color("#D6E0EE"), 0.22)
		elif _weather_id == "rainy":
			sun_en *= 0.42
			sun_col = sun_col.lerp(Color("#94AECB"), 0.45)
		elif _weather_id == "sakura":
			sun_col = sun_col.lerp(Color("#FFE8EE"), 0.14)
		sun_light.light_color = sun_col
		sun_light.light_energy = sun_en * 0.86
		sun_light.shadow_opacity = 0.50 if _weather_id == "rainy" else (0.74 if _weather_id == "cloudy" else 0.94)
		sun_light.shadow_blur = 3.4 if _weather_id in ["rainy", "cloudy"] else 1.95

	# 3. Interior Bounce & Right-Zone Fill
	if ceiling_bounce != null:
		ceiling_bounce.light_color = kf_a.ceiling_color.lerp(kf_b.ceiling_color, t)
		var ceil_en: float = lerpf(kf_a.ceiling_energy, kf_b.ceiling_energy, t)
		if _weather_id == "rainy":
			ceil_en *= 0.86
		ceiling_bounce.light_energy = ceil_en

	if right_fill != null:
		right_fill.light_color = kf_a.right_fill_color.lerp(kf_b.right_fill_color, t)
		var fill_en: float = lerpf(kf_a.right_fill_energy, kf_b.right_fill_energy, t)
		if _weather_id == "rainy":
			fill_en *= 0.86
		right_fill.light_energy = fill_en

	# 4. Practical Warm Lamps (Bedside & Desk) — warm amber/gold pools contrasting with cool night moonlight
	var bed_base: float = lerpf(kf_a.bed_lamp_energy, kf_b.bed_lamp_energy, t)
	var desk_base: float = lerpf(kf_a.desk_lamp_energy, kf_b.desk_lamp_energy, t)
	var lamp_range: float = lerpf(kf_a.lamp_range, kf_b.lamp_range, t)
	var lamp_atten: float = lerpf(kf_a.lamp_attenuation, kf_b.lamp_attenuation, t)
	var night_factor: float = lerpf(kf_a.night_factor, kf_b.night_factor, t)

	var rainy_lamp_boost: float = 0.0
	if _weather_id == "rainy":
		rainy_lamp_boost = lerpf(0.85, 0.35, night_factor)
		lamp_range = maxf(lamp_range, 3.85)

	var bed_total: float = bed_base + (0.35 if bed_in_use else 0.0) + rainy_lamp_boost
	var desk_total: float = desk_base + (0.50 if desk_in_use else 0.0) + rainy_lamp_boost

	var store := _active_shell_style == "convenience_store"
	if store:
		# The shop's fluorescent strips stay on during business hours.
		var strip_power := 0.60 + night_factor * 0.83 + rainy_lamp_boost * 0.42
		bed_total = strip_power
		desk_total = strip_power
	if bedside_lamp_light != null:
		bedside_lamp_light.light_color = Color("#daf0ff") if store else kf_a.bed_lamp_color.lerp(kf_b.bed_lamp_color, t)
		bedside_lamp_light.omni_range = lamp_range
		bedside_lamp_light.omni_attenuation = lamp_atten
		bedside_lamp_light.light_energy = bed_total * _practical_gains.x

	if desk_lamp_light != null:
		desk_lamp_light.light_color = Color("#daf0ff") if store else kf_a.desk_lamp_color.lerp(kf_b.desk_lamp_color, t)
		desk_lamp_light.omni_range = lamp_range
		desk_lamp_light.omni_attenuation = lamp_atten
		desk_lamp_light.light_energy = desk_total * _practical_gains.y
	for diffuser: StandardMaterial3D in _pendant_glass:
		diffuser.emission_energy_multiplier = 0.28 + night_factor * 1.7 + rainy_lamp_boost

	# 5. Synchronized Practical Lamp Shade, Bulb & Monitor Self-Emission
	if _bed_lamp_shade_mat != null:
		var bed_glow_norm: float = clampf(bed_total / 2.75, 0.0, 1.15)
		_bed_lamp_shade_mat.emission_enabled = true
		_bed_lamp_shade_mat.emission = Color("#FFF0D2").lerp(Color("#FFBA66"), clampf(bed_glow_norm, 0.0, 1.0))
		_bed_lamp_shade_mat.emission_energy_multiplier = lerpf(0.08, 2.65, bed_glow_norm)

	if _desk_lamp_bulb_mat != null:
		var desk_glow_norm: float = clampf(desk_total / 2.55, 0.0, 1.20)
		_desk_lamp_bulb_mat.emission_enabled = true
		_desk_lamp_bulb_mat.emission = Color("#FFF4D8").lerp(Color("#FFCA7A"), clampf(desk_glow_norm, 0.0, 1.0))
		_desk_lamp_bulb_mat.emission_energy_multiplier = lerpf(0.10, 3.25, desk_glow_norm)

	if _monitor_display_mat != null:
		_monitor_display_mat.emission_enabled = true
		if desk_in_use:
			_monitor_display_mat.emission_energy_multiplier = lerpf(1.35, 1.65, night_factor)
		else:
			_monitor_display_mat.emission = Color("#D2EBFF").lerp(Color("#A8D8FF"), night_factor)
			_monitor_display_mat.emission_energy_multiplier = lerpf(0.28, 0.95, night_factor)

	# 6. Real-Time Wall Clock Hands (clockwise around +Z facing camera => negative rotation.z)
	if clock_hour_pivot != null:
		clock_hour_pivot.rotation.z = -(fposmod(h, 12.0) / 12.0) * TAU
	if clock_min_pivot != null:
		clock_min_pivot.rotation.z = -fposmod(h, 1.0) * TAU

	# 7. Exterior Window Procedural Sky Shader Uniforms
	if _sky_shader_mat != null:
		var cloud_alpha_val: float = lerpf(kf_a.cloud_alpha, kf_b.cloud_alpha, t)
		var overcast_val: float = 0.0
		var rain_val: float = 0.0
		var sakura_val: float = 0.0
		if _weather_id == "cloudy":
			overcast_val = 0.45
			cloud_alpha_val = clampf(cloud_alpha_val + 0.22, 0.0, 0.88)
		elif _weather_id == "rainy":
			overcast_val = 0.85
			rain_val = 1.0
			cloud_alpha_val = clampf(cloud_alpha_val + 0.34, 0.0, 0.92)
		elif _weather_id == "sakura":
			sakura_val = 1.0
		_sky_shader_mat.set_shader_parameter("sky_top_color", kf_a.sky_top.lerp(kf_b.sky_top, t))
		_sky_shader_mat.set_shader_parameter("sky_mid_color", kf_a.sky_mid.lerp(kf_b.sky_mid, t))
		_sky_shader_mat.set_shader_parameter("sky_horizon_color", kf_a.sky_horizon.lerp(kf_b.sky_horizon, t))
		_sky_shader_mat.set_shader_parameter("celestial_dir_uv", kf_a.celestial_uv.lerp(kf_b.celestial_uv, t))
		_sky_shader_mat.set_shader_parameter("sun_color", kf_a.shader_sun_color.lerp(kf_b.shader_sun_color, t))
		_sky_shader_mat.set_shader_parameter("sun_intensity", lerpf(kf_a.shader_sun_intensity, kf_b.shader_sun_intensity, t))
		_sky_shader_mat.set_shader_parameter("moon_intensity", lerpf(kf_a.shader_moon_intensity, kf_b.shader_moon_intensity, t))
		_sky_shader_mat.set_shader_parameter("star_intensity", lerpf(kf_a.shader_star_intensity, kf_b.shader_star_intensity, t))
		_sky_shader_mat.set_shader_parameter("cloud_color", kf_a.cloud_color.lerp(kf_b.cloud_color, t))
		_sky_shader_mat.set_shader_parameter("cloud_alpha", cloud_alpha_val)
		_sky_shader_mat.set_shader_parameter("overcast_factor", overcast_val)
		_sky_shader_mat.set_shader_parameter("rain_intensity", rain_val)
		_sky_shader_mat.set_shader_parameter("sakura_intensity", sakura_val)


func _setup_navigation_region() -> void:
	var nav_map := get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(nav_map, 0.05)
	NavigationServer3D.map_set_cell_height(nav_map, 0.05)

	nav_region = NavigationRegion3D.new()
	nav_region.name = "NavigationRegion3D"

	var nav_mesh := NavigationMesh.new()
	nav_mesh.cell_size = 0.05
	nav_mesh.cell_height = 0.05
	nav_mesh.agent_radius = 0.35
	nav_mesh.agent_height = 1.10
	nav_mesh.agent_max_climb = 0.15
	nav_mesh.agent_max_slope = 30.0
	nav_mesh.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nav_mesh.geometry_collision_mask = 1
	nav_mesh.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	nav_region.navigation_mesh = nav_mesh

	add_child(nav_region)


func _build_plinth_and_floor() -> void:
	var outer_w := ROOM_W + WALL_T * 2.0  # 7.92
	var outer_d := ROOM_D + WALL_T * 2.0  # 6.32

	# Slender architectural foundation plinth strictly below y = -0.025 (thickness 0.14m, bottom y = -0.165, zero coplanar overlap!)
	var plinth_body_h := 0.14
	var plinth_center_y := -0.025 - plinth_body_h * 0.5  # -0.095 -> [-0.165 .. -0.025]
	_add_visual_box(
		"FoundationPlinth",
		Vector3(0.0, plinth_center_y, 0.0),
		Vector3(outer_w, plinth_body_h, outer_d),
		_mat_poche,
		true
	)

	# Narrow warm-cream architectural reveal strip cleanly stacked at y = -0.025 .. -0.002 (below y = +0.002 floor!)
	_add_visual_box(
		"PlinthRevealTrim",
		Vector3(0.0, -0.0135, 0.0),
		Vector3(outer_w - 0.012, 0.023, outer_d - 0.012),
		_mat_poche_trim,
		false
	)

	# Walkable hardwood floor static body + 1024x1024 narrow-plank maple texture (visual top cleanly at y = +0.002)
	var floor_body := StaticBody3D.new()
	floor_body.name = "FloorBody"
	var floor_col := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(ROOM_W, 0.16, ROOM_D)
	floor_col.shape = floor_box
	floor_col.position = Vector3(0.0, -0.08, 0.0)
	floor_body.add_child(floor_col)

	var floor_mi := MeshInstance3D.new()
	floor_mi.name = "MapleFloorMesh"
	var plane := PlaneMesh.new()
	plane.size = Vector2(ROOM_W, ROOM_D)
	floor_mi.mesh = plane
	floor_mi.position = Vector3(0.0, 0.002, 0.0)
	floor_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_floor_maple_tex = _create_maple_plank_texture_1024()
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color.WHITE
	floor_mat.albedo_texture = _floor_maple_tex
	# 14 narrow planks per 2.0m tile => ~0.143m plank width across 7.6m x 6.0m floor
	floor_mat.uv1_scale = Vector3(ROOM_W / 2.0, ROOM_D / 2.0, 1.0)
	floor_mat.roughness = 0.80
	floor_mat.metallic = 0.0
	floor_mat.metallic_specular = 0.24
	floor_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_floor_mat = floor_mat
	floor_mi.material_override = floor_mat
	floor_body.add_child(floor_mi)

	nav_region.add_child(floor_body)


func _build_three_thick_walls() -> void:
	var outer_d := ROOM_D + WALL_T * 2.0  # 6.32

	# --- 1. BACK WALL (x: -3.80 .. +3.80, z: -3.16 .. -3.00) — CLEAN BUTT-JOINT, ZERO CORNER OVERLAP! ---
	_add_nav_wall(
		"BackWallCore",
		Vector3(0.0, WALL_H * 0.5, -HALF_D - WALL_T * 0.5),
		Vector3(ROOM_W, WALL_H, WALL_T),
		_mat_poche
	)
	# Interior warm cream upper plaster (tucked 14mm past side interior skins while staying 2mm inside outer cores -> zero corner seam & zero Z-fighting!)
	_add_visual_box("BackInteriorUpper", Vector3(0.0, 2.025, -HALF_D + 0.008), Vector3(ROOM_W - 0.004, 2.15, 0.016), _mat_wall_upper, true)
	_add_visual_box("BackWainscot", Vector3(0.0, 0.475, -HALF_D + 0.014), Vector3(ROOM_W - 0.048, 0.95, 0.024), _mat_wainscot, true)
	_add_visual_box("BackBaseboard", Vector3(0.0, 0.055, -HALF_D + 0.024), Vector3(ROOM_W - 0.056, 0.11, 0.028), _mat_molding_white, true)
	_add_visual_box("BackChairRail", Vector3(0.0, 0.96, -HALF_D + 0.026), Vector3(ROOM_W - 0.056, 0.052, 0.036), _mat_molding_white, true)

	# --- 2. RIGHT WALL (x: +3.80 .. +3.96, full outer depth z: -3.16 .. +3.16) ---
	_add_nav_wall(
		"RightWallCore",
		Vector3(HALF_W + WALL_T * 0.5, WALL_H * 0.5, 0.0),
		Vector3(WALL_T, WALL_H, outer_d),
		_mat_poche
	)
	_add_visual_box("RightInteriorUpper", Vector3(HALF_W - 0.008, 2.025, 0.0), Vector3(0.016, 2.15, ROOM_D), _mat_wall_upper, true)
	_add_visual_box("RightWainscot", Vector3(HALF_W - 0.014, 0.475, 0.0), Vector3(0.024, 0.95, ROOM_D), _mat_wainscot, true)
	_add_visual_box("RightBaseboard", Vector3(HALF_W - 0.024, 0.055, 0.0), Vector3(0.028, 0.11, ROOM_D), _mat_molding_white, true)
	_add_visual_box("RightChairRail", Vector3(HALF_W - 0.026, 0.96, 0.0), Vector3(0.036, 0.052, ROOM_D), _mat_molding_white, true)

	# --- 3. LEFT WALL (x: -3.96 .. -3.80) BUILT FROM 4 NON-OVERLAPPING SEGMENTS AROUND REAL HOLLOW WINDOW ---
	var lx := -HALF_W - WALL_T * 0.5
	var z_back_outer := -HALF_D - WALL_T  # -3.16
	var z_front_outer := HALF_D + WALL_T  # +3.16

	# Navigation collider along full left wall
	_add_nav_collider_only("LeftWallNavCol", Vector3(lx, WALL_H * 0.5, 0.0), Vector3(WALL_T, WALL_H, outer_d))

	# Segment A: Back pier (z: -3.24 .. WIN_Z_MIN)
	var len_back := WIN_Z_MIN - z_back_outer
	var cz_back := z_back_outer + len_back * 0.5
	_add_visual_box("LeftWallBackPier", Vector3(lx, WALL_H * 0.5, cz_back), Vector3(WALL_T, WALL_H, len_back), _mat_poche, true)
	var in_back_len := WIN_Z_MIN - (-HALF_D)
	var in_back_cz := -HALF_D + in_back_len * 0.5
	_add_visual_box("LeftInUpperBack", Vector3(-HALF_W + 0.008, 2.025, in_back_cz), Vector3(0.016, 2.15, in_back_len), _mat_wall_upper, true)

	# Segment B: Front pier (z: WIN_Z_MAX .. +3.24)
	var len_front := z_front_outer - WIN_Z_MAX
	var cz_front := WIN_Z_MAX + len_front * 0.5
	_add_visual_box("LeftWallFrontPier", Vector3(lx, WALL_H * 0.5, cz_front), Vector3(WALL_T, WALL_H, len_front), _mat_poche, true)
	var in_front_len := HALF_D - WIN_Z_MAX
	var in_front_cz := WIN_Z_MAX + in_front_len * 0.5
	_add_visual_box("LeftInUpperFront", Vector3(-HALF_W + 0.008, 2.025, in_front_cz), Vector3(0.016, 2.15, in_front_len), _mat_wall_upper, true)

	# Segment C: Under-window apron wall (z: WIN_Z_MIN .. WIN_Z_MAX, y: 0 .. WIN_Y_MIN)
	var win_w := WIN_Z_MAX - WIN_Z_MIN
	var win_cz := (WIN_Z_MIN + WIN_Z_MAX) * 0.5
	_add_visual_box("LeftWallUnderWin", Vector3(lx, WIN_Y_MIN * 0.5, win_cz), Vector3(WALL_T, WIN_Y_MIN, win_w), _mat_poche, true)

	# Segment D: Above-window lintel (z: WIN_Z_MIN .. WIN_Z_MAX, y: WIN_Y_MAX .. WALL_H)
	var lintel_h := WALL_H - WIN_Y_MAX
	var lintel_cy := WIN_Y_MAX + lintel_h * 0.5
	_add_visual_box("LeftWallAboveWin", Vector3(lx, lintel_cy, win_cz), Vector3(WALL_T, lintel_h, win_w), _mat_poche, true)
	_add_visual_box("LeftInAboveWin", Vector3(-HALF_W + 0.008, lintel_cy, win_cz), Vector3(0.016, lintel_h, win_w), _mat_wall_upper, true)

	# Continuous Left Wall Wainscoting (y <= 0.95 sits neatly below WIN_Y_MIN = 0.98!)
	_add_visual_box("LeftWainscot", Vector3(-HALF_W + 0.014, 0.475, 0.0), Vector3(0.024, 0.95, ROOM_D), _mat_wainscot, true)
	_add_visual_box("LeftBaseboard", Vector3(-HALF_W + 0.024, 0.055, 0.0), Vector3(0.028, 0.11, ROOM_D), _mat_molding_white, true)
	_add_visual_box("LeftChairRail", Vector3(-HALF_W + 0.026, 0.95, 0.0), Vector3(0.036, 0.048, ROOM_D), _mat_molding_white, true)

	# Invisible SHADOWS_ONLY ceiling baffle tucked cleanly INSIDE TopCap thickness (y=3.105..3.125, strictly below TopCap top y=3.175)
	# and spanning slightly into wall cores so zero steep-noon or low-sunset light leaks over the wall tops!
	var shadow_roof := MeshInstance3D.new()
	shadow_roof.name = "InvisibleShadowCeiling"
	var roof_box := BoxMesh.new()
	roof_box.size = Vector3(ROOM_W + 0.12, 0.02, ROOM_D + 0.10)
	shadow_roof.mesh = roof_box
	shadow_roof.position = Vector3(0.0, WALL_H + 0.015, -0.04)
	shadow_roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	add_child(shadow_roof)

	# Subtle wainscoting vertical panel battens along all 3 walls
	_mat_batten = _make_matte_mat(Color("#E3D6C7"), 0.85, 0.0, 0.18)
	for x_step in range(-3, 4):
		_add_visual_box("BackBatten_%d" % x_step, Vector3(float(x_step) * 0.95, 0.52, -HALF_D + 0.027), Vector3(0.035, 0.80, 0.010), _mat_batten, false)
	for z_step in range(-2, 3):
		_add_visual_box("LeftBatten_%d" % z_step, Vector3(-HALF_W + 0.027, 0.52, float(z_step) * 1.15), Vector3(0.010, 0.80, 0.035), _mat_batten, false)
		_add_visual_box("RightBatten_%d" % z_step, Vector3(HALF_W - 0.027, 0.52, float(z_step) * 1.15), Vector3(0.010, 0.80, 0.035), _mat_batten, false)


func _build_left_hollow_window_details() -> void:
	var win_w := WIN_Z_MAX - WIN_Z_MIN   # 1.90
	var win_h := WIN_Y_MAX - WIN_Y_MIN   # 1.54
	var win_cz := (WIN_Z_MIN + WIN_Z_MAX) * 0.5  # 0.60
	var win_cy := (WIN_Y_MIN + WIN_Y_MAX) * 0.5  # 1.75
	var fx := -HALF_W - WALL_T * 0.45

	# White recessed window jambs & interior casing frame
	_add_visual_box("WinJambTop", Vector3(fx, WIN_Y_MAX - 0.025, win_cz), Vector3(WALL_T + 0.03, 0.055, win_w + 0.08), _mat_molding_white, true)
	_add_visual_box("WinJambBot", Vector3(fx, WIN_Y_MIN + 0.020, win_cz), Vector3(WALL_T + 0.03, 0.045, win_w + 0.08), _mat_molding_white, true)
	_add_visual_box("WinJambBack", Vector3(fx, win_cy, WIN_Z_MIN + 0.025), Vector3(WALL_T + 0.03, win_h, 0.055), _mat_molding_white, true)
	_add_visual_box("WinJambFront", Vector3(fx, win_cy, WIN_Z_MAX - 0.025), Vector3(WALL_T + 0.03, win_h, 0.055), _mat_molding_white, true)

	# White cross mullions (cast real crisp sunlit pane grids onto the hardwood floor!)
	var mx := -HALF_W - WALL_T * 0.48
	_add_visual_box("WinMullionV", Vector3(mx, win_cy, win_cz), Vector3(0.045, win_h - 0.06, 0.042), _mat_molding_white, true)
	_add_visual_box("WinMullionH", Vector3(mx, win_cy + 0.08, win_cz), Vector3(0.045, 0.042, win_w - 0.06), _mat_molding_white, true)

	# Protruding Warm Oak Windowsill + Little Ceramic Potted Plant
	_add_visual_box("WindowOakSill", Vector3(-HALF_W + 0.03, WIN_Y_MIN - 0.01, win_cz), Vector3(0.28, 0.052, win_w + 0.24), _mat_oak, true)

	var plant_x := -HALF_W + 0.04
	var plant_z := WIN_Z_MIN + 0.26
	var pot_mat := _make_matte_mat(Color("#F0E6D8"), 0.72, 0.0, 0.25)
	var soil_mat := _make_matte_mat(Color("#69513E"), 0.92, 0.0, 0.10)
	var leaf_mat := _make_matte_mat(Color("#6EA875"), 0.78, 0.0, 0.22)
	var leaf_lt := _make_matte_mat(Color("#88BD8B"), 0.78, 0.0, 0.22)
	_add_cylinder("SillPot", Vector3(plant_x, WIN_Y_MIN + 0.085, plant_z), 0.068, 0.082, 0.13, pot_mat, true)
	_add_cylinder("SillSoil", Vector3(plant_x, WIN_Y_MIN + 0.145, plant_z), 0.070, 0.070, 0.015, soil_mat, false)
	_add_sphere("SillLeaf0", Vector3(plant_x, WIN_Y_MIN + 0.21, plant_z), Vector3(0.085, 0.095, 0.085), leaf_mat, true)
	_add_sphere("SillLeaf1", Vector3(plant_x + 0.04, WIN_Y_MIN + 0.24, plant_z + 0.05), Vector3(0.065, 0.070, 0.065), leaf_lt, true)
	_add_sphere("SillLeaf2", Vector3(plant_x - 0.02, WIN_Y_MIN + 0.22, plant_z - 0.06), Vector3(0.060, 0.065, 0.060), leaf_lt, true)

	# Brass Curtain Rod + Soft Pleated Cream Linen Curtains (framing edges without blocking sun!)
	var rod_x := -HALF_W + 0.075
	_add_cylinder("CurtainRod", Vector3(rod_x, WIN_Y_MAX + 0.14, win_cz), 0.014, 0.014, win_w + 0.62, _mat_brass, true, Vector3(PI * 0.5, 0.0, 0.0))
	_add_sphere("RodFinialA", Vector3(rod_x, WIN_Y_MAX + 0.14, WIN_Z_MIN - 0.31), Vector3(0.026, 0.026, 0.026), _mat_brass, false)
	_add_sphere("RodFinialB", Vector3(rod_x, WIN_Y_MAX + 0.14, WIN_Z_MAX + 0.31), Vector3(0.026, 0.026, 0.026), _mat_brass, false)

	_mat_curtain = _make_matte_mat(Color("#F2ECE2"), 0.92, 0.0, 0.12)
	var curtain_h := 1.88
	var curtain_cy := WIN_Y_MAX + 0.12 - curtain_h * 0.5
	for i in range(3):
		var z_off := float(i) * 0.075
		_add_cylinder("CurtainL_%d" % i, Vector3(rod_x, curtain_cy, WIN_Z_MIN - 0.22 + z_off), 0.048, 0.042, curtain_h, _mat_curtain, false)
		_add_cylinder("CurtainR_%d" % i, Vector3(rod_x, curtain_cy, WIN_Z_MAX + 0.07 + z_off), 0.048, 0.042, curtain_h, _mat_curtain, false)

	# Real-Time Procedural Day-Night Sky Panel tucked tightly behind the hollow window frame (never protrudes!)
	var sky_mi := MeshInstance3D.new()
	sky_mi.name = "ExteriorSunnySkyPanel"
	var quad := QuadMesh.new()
	quad.size = Vector2(win_w + 0.04, win_h + 0.04)
	sky_mi.mesh = quad
	sky_mi.position = Vector3(-HALF_W - WALL_T - 0.01, win_cy, win_cz)
	sky_mi.rotation_degrees = Vector3(0.0, 90.0, 0.0)
	sky_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_sky_shader_mat = _create_sky_shader_material()
	sky_mi.material_override = _sky_shader_mat
	sky_panel = sky_mi
	add_child(sky_mi)


func _build_front_cutaway_sill_and_top_frame() -> void:
	var outer_w := ROOM_W + WALL_T * 2.0  # 7.92
	var outer_d := ROOM_D + WALL_T * 2.0  # 6.32
	var fz := HALF_D + WALL_T * 0.5       # +3.08

	# Invisible full front guard collider so NavMesh stays cleanly inside the room
	_add_nav_collider_only("FrontCutawayNavGuard", Vector3(0.0, 0.40, fz), Vector3(outer_w, 0.80, WALL_T))

	# Front slender cutaway threshold frame strictly between Left/Right walls (x in -3.80..-0.65 & +0.65..+3.80) -> ZERO overlap!
	var notch_half := 0.65
	var seg_len := HALF_W - notch_half  # 3.15
	_add_visual_box("FrontSillLeft", Vector3(-notch_half - seg_len * 0.5, FRONT_SILL_H * 0.5, fz), Vector3(seg_len, FRONT_SILL_H, WALL_T), _mat_poche, true)
	_add_visual_box("FrontSillRight", Vector3(notch_half + seg_len * 0.5, FRONT_SILL_H * 0.5, fz), Vector3(seg_len, FRONT_SILL_H, WALL_T), _mat_poche, true)
	# Slender recessed warm-oak stepped entryway threshold neatly nested below FRONT_SILL_H (0.065m)
	_add_visual_box("EntryStepBase", Vector3(0.0, 0.014, fz), Vector3(notch_half * 2.0, 0.028, WALL_T), _mat_poche, false)
	_add_visual_box("EntryStepOak", Vector3(0.0, 0.036, fz - 0.006), Vector3(notch_half * 2.0 - 0.04, 0.016, WALL_T - 0.032), _mat_oak, false)

	# Narrow warm-cream interior trim along front sill inner edge & vertical wall cut edges (strictly non-overlapping!)
	_add_visual_box("FrontTrimL", Vector3(-notch_half - seg_len * 0.5, FRONT_SILL_H - 0.009, HALF_D - 0.009), Vector3(seg_len - 0.02, 0.018, 0.018), _mat_poche_trim, false)
	_add_visual_box("FrontTrimR", Vector3(notch_half + seg_len * 0.5, FRONT_SILL_H - 0.009, HALF_D - 0.009), Vector3(seg_len - 0.02, 0.018, 0.018), _mat_poche_trim, false)
	var cut_trim_h := WALL_H - FRONT_SILL_H - 0.024
	var cut_trim_cy := FRONT_SILL_H + 0.006 + cut_trim_h * 0.5
	_add_visual_box("CutEdgeTrimLeft", Vector3(-HALF_W + 0.010, cut_trim_cy, HALF_D + 0.010), Vector3(0.018, cut_trim_h, 0.016), _mat_poche_trim, false)
	_add_visual_box("CutEdgeTrimRight", Vector3(HALF_W - 0.010, cut_trim_cy, HALF_D + 0.010), Vector3(0.018, cut_trim_h, 0.016), _mat_poche_trim, false)

	# Slender Top Cutaway Roof/Ceiling Beam Rim (non-overlapping clean butt-joints at both top corners!)
	var rim_w := WALL_T + TOP_RIM_INSET  # 0.28
	var cap_y := WALL_H + TOP_CAP_H * 0.5
	# Left & Right top cutaway beams span full outer depth
	_add_visual_box("TopCapLeft", Vector3(-HALF_W - WALL_T + rim_w * 0.5, cap_y, 0.0), Vector3(rim_w, TOP_CAP_H, outer_d), _mat_poche, false)
	_add_visual_box("TopCapRight", Vector3(HALF_W + WALL_T - rim_w * 0.5, cap_y, 0.0), Vector3(rim_w, TOP_CAP_H, outer_d), _mat_poche, false)
	# Back top cutaway beam spans strictly BETWEEN Left & Right top beams (zero corner overlap!)
	var back_cap_len := ROOM_W - TOP_RIM_INSET * 2.0  # 7.36
	_add_visual_box("TopCapBack", Vector3(0.0, cap_y, -HALF_D - WALL_T + rim_w * 0.5), Vector3(back_cap_len, TOP_CAP_H, rim_w), _mat_poche, false)

	# Crisp narrow warm-cream inner reveal trim framing the underside of the top cutaway cornice
	var trim_y := WALL_H - 0.011
	_add_visual_box("TopTrimBack", Vector3(0.0, trim_y, -HALF_D + TOP_RIM_INSET - 0.012), Vector3(back_cap_len - 0.04, 0.018, 0.018), _mat_poche_trim, false)
	_add_visual_box("TopTrimLeft", Vector3(-HALF_W + TOP_RIM_INSET - 0.012, trim_y, TOP_RIM_INSET * 0.5), Vector3(0.018, 0.018, ROOM_D - TOP_RIM_INSET), _mat_poche_trim, false)
	_add_visual_box("TopTrimRight", Vector3(HALF_W - TOP_RIM_INSET + 0.012, trim_y, TOP_RIM_INSET * 0.5), Vector3(0.018, 0.018, ROOM_D - TOP_RIM_INSET), _mat_poche_trim, false)


func _build_wall_decorations() -> void:
	_bed_wall_props.clear()
	_desk_wall_props.clear()
	_residential_wall_props.clear()
	_legacy_wall_decor = Node3D.new()
	_legacy_wall_decor.name = "ResidentialWallDecor"
	add_child(_legacy_wall_decor)
	var first_back_prop: int = get_child_count()
	var bz := -HALF_D + 0.02

	# === BACK WALL: Floating Oak Shelves & Pegboard above Desk_01 (x ≈ 1.15) ===
	var dx := 1.15
	# Wooden Pegboard (洞洞板)
	_desk_wall_props.append(_add_visual_box("DeskPegboard", Vector3(dx, 1.48, bz + 0.015), Vector3(1.18, 0.50, 0.026), _mat_oak, true))
	# Little pastel notes & cards pinned on pegboard
	_desk_wall_props.append(_add_visual_box("PegCard1", Vector3(dx - 0.36, 1.54, bz + 0.032), Vector3(0.18, 0.22, 0.008), _make_matte_mat(Color("#FFF6D1")), false))
	_desk_wall_props.append(_add_visual_box("PegCard2", Vector3(dx - 0.12, 1.44, bz + 0.032), Vector3(0.20, 0.16, 0.008), _make_matte_mat(Color("#D4EAFC")), false))
	_desk_wall_props.append(_add_visual_box("PegCard3", Vector3(dx + 0.24, 1.52, bz + 0.032), Vector3(0.22, 0.18, 0.008), _make_matte_mat(Color("#FADCE4")), false))
	_desk_wall_props.append(_add_visual_box("PegMiniShelf", Vector3(dx + 0.36, 1.33, bz + 0.055), Vector3(0.32, 0.022, 0.09), _mat_oak_dark, true))

	# Upper Floating Oak Shelf (y = 2.02) + Pastel Books & Mini Plant
	_add_visual_box("WallShelf1", Vector3(dx, 2.02, bz + 0.10), Vector3(1.36, 0.036, 0.21), _mat_oak, true)
	var book_colors := [Color("#8CC3E8"), Color("#F2B8C2"), Color("#F7DF9C"), Color("#A9DBC7"), Color("#C9BDE8")]
	for i in range(book_colors.size()):
		var bh := 0.20 + float(i % 2) * 0.04
		_add_visual_box("ShelfBook_%d" % i, Vector3(dx - 0.46 + float(i) * 0.056, 2.04 + bh * 0.5, bz + 0.09), Vector3(0.044, bh, 0.14), _make_matte_mat(book_colors[i]), true)
	# Small cream storage box & mini potted plant on shelf
	_add_visual_box("ShelfBox", Vector3(dx + 0.14, 2.11, bz + 0.09), Vector3(0.24, 0.14, 0.15), _mat_molding_white, true)
	_add_cylinder("ShelfPot", Vector3(dx + 0.46, 2.085, bz + 0.09), 0.042, 0.052, 0.09, _make_matte_mat(Color("#E9CFC0")), true)
	_add_sphere("ShelfPlant", Vector3(dx + 0.46, 2.16, bz + 0.09), Vector3(0.065, 0.070, 0.065), _make_matte_mat(Color("#76AD7D")), true)

	# Second Accent Mini Shelf (y = 2.46)
	_add_visual_box("WallShelf2", Vector3(dx + 0.18, 2.46, bz + 0.09), Vector3(0.84, 0.032, 0.18), _mat_oak, true)
	_add_visual_box("ShelfFrameSmall", Vector3(dx + 0.02, 2.61, bz + 0.08), Vector3(0.24, 0.26, 0.025), _mat_oak_dark, true)
	_add_visual_box("ShelfFrameArt", Vector3(dx + 0.02, 2.61, bz + 0.095), Vector3(0.18, 0.20, 0.008), _make_matte_mat(Color("#C5E1F8")), false)

	# === BACK WALL CENTER-LEFT: Round Wall Clock (Real-Time Pivoting Hands) + Cozy Framed Wall Prints ===
	var clk_x := -0.45
	var clk_y := 2.24
	var mat_clock_hand := _make_matte_mat(Color("#4E463F"), 0.85, 0.0, 0.16)
	var mat_clock_tick := _make_matte_mat(Color("#9A8D7F"), 0.82, 0.0, 0.18)
	_add_cylinder("ClockRim", Vector3(clk_x, clk_y, bz + 0.022), 0.21, 0.21, 0.042, _mat_oak, true, Vector3(PI * 0.5, 0.0, 0.0))
	_add_cylinder("ClockDial", Vector3(clk_x, clk_y, bz + 0.040), 0.18, 0.18, 0.012, _mat_molding_white, false, Vector3(PI * 0.5, 0.0, 0.0))
	# Subtle cardinal hour ticks (12, 3, 6, 9) for crisp time readability
	_add_visual_box("ClockTick12", Vector3(clk_x, clk_y + 0.142, bz + 0.047), Vector3(0.012, 0.028, 0.004), mat_clock_tick, false)
	_add_visual_box("ClockTick6", Vector3(clk_x, clk_y - 0.142, bz + 0.047), Vector3(0.012, 0.028, 0.004), mat_clock_tick, false)
	_add_visual_box("ClockTick3", Vector3(clk_x + 0.142, clk_y, bz + 0.047), Vector3(0.028, 0.012, 0.004), mat_clock_tick, false)
	_add_visual_box("ClockTick9", Vector3(clk_x - 0.142, clk_y, bz + 0.047), Vector3(0.028, 0.012, 0.004), mat_clock_tick, false)

	clock_hour_pivot = Node3D.new()
	clock_hour_pivot.name = "ClockHourPivot"
	clock_hour_pivot.position = Vector3(clk_x, clk_y, bz + 0.050)
	add_child(clock_hour_pivot)
	var hand_h := MeshInstance3D.new()
	hand_h.name = "ClockHandH"
	var hand_h_box := BoxMesh.new()
	hand_h_box.size = Vector3(0.014, 0.092, 0.008)
	hand_h.mesh = hand_h_box
	hand_h.position = Vector3(0.0, 0.036, 0.0)
	hand_h.material_override = mat_clock_hand
	hand_h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	clock_hour_pivot.add_child(hand_h)

	clock_min_pivot = Node3D.new()
	clock_min_pivot.name = "ClockMinPivot"
	clock_min_pivot.position = Vector3(clk_x, clk_y, bz + 0.053)
	add_child(clock_min_pivot)
	var hand_m := MeshInstance3D.new()
	hand_m.name = "ClockHandM"
	var hand_m_box := BoxMesh.new()
	hand_m_box.size = Vector3(0.011, 0.132, 0.008)
	hand_m.mesh = hand_m_box
	hand_m.position = Vector3(0.0, 0.053, 0.0)
	hand_m.material_override = mat_clock_hand
	hand_m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	clock_min_pivot.add_child(hand_m)

	_add_sphere("ClockPin", Vector3(clk_x, clk_y, bz + 0.057), Vector3(0.015, 0.015, 0.015), _mat_brass, false)

	# Framed botanical art below clock
	_add_framed_print_back("BackPrintCenter", Vector3(-0.45, 1.50, bz), Vector2(0.56, 0.68), Color("#D8EAF7"), Color("#89B890"))
	# Wide warm horizon print above Bed_01 headboard
	_bed_wall_props.append_array(_add_framed_print_back("BackPrintBed", Vector3(-2.45, 1.88, bz), Vector2(0.96, 0.64), Color("#FCE6CC"), Color("#E8A99A")))
	for prop: Node in get_children().slice(first_back_prop):
		prop.reparent(_legacy_wall_decor, false)

	# === RIGHT WALL: Refined Paneled Interior Door Frame (front-right) & Wall Coat Rack ===
	var rx := HALF_W - 0.02
	var door_z := 1.68
	# Door outer casing & recessed cream wood door leaf
	_add_visual_box("DoorFrameTop", Vector3(rx - 0.02, 2.22, door_z), Vector3(0.075, 0.09, 1.06), _mat_molding_white, true)
	_add_visual_box("DoorFrameL", Vector3(rx - 0.02, 1.11, door_z - 0.49), Vector3(0.075, 2.22, 0.08), _mat_molding_white, true)
	_add_visual_box("DoorFrameR", Vector3(rx - 0.02, 1.11, door_z + 0.49), Vector3(0.075, 2.22, 0.08), _mat_molding_white, true)
	_mat_door_leaf = _make_matte_mat(Color("#F2EAE0"))
	_mat_door_panel = _make_matte_mat(Color("#E8DDD0"))
	_add_visual_box("DoorLeaf", Vector3(rx - 0.005, 1.09, door_z), Vector3(0.036, 2.16, 0.90), _mat_door_leaf, true)
	# Recessed upper & lower door panels
	_add_visual_box("DoorPanelTop", Vector3(rx - 0.024, 1.56, door_z), Vector3(0.016, 0.72, 0.66), _mat_door_panel, false)
	_add_visual_box("DoorPanelBot", Vector3(rx - 0.024, 0.58, door_z), Vector3(0.016, 0.68, 0.66), _mat_door_panel, false)
	# Brushed brass round doorknob
	_add_cylinder("DoorKnobBase", Vector3(rx - 0.035, 1.02, door_z - 0.34), 0.032, 0.032, 0.02, _mat_brass, false, Vector3(0.0, 0.0, PI * 0.5))
	_add_sphere("DoorKnob", Vector3(rx - 0.068, 1.02, door_z - 0.34), Vector3(0.032, 0.032, 0.032), _mat_brass, true)

	# Oak Coat-Hook Bar + Hanging Pastel Tote & Mini Calendar between Fridge and Door (z = 0.68)
	var rack_z := 0.68
	_residential_wall_props.append(_add_visual_box("CoatRackBar", Vector3(rx - 0.015, 1.66, rack_z), Vector3(0.035, 0.09, 0.64), _mat_oak, true))
	for i in range(4):
		var hz := rack_z - 0.22 + float(i) * 0.145
		_residential_wall_props.append(_add_cylinder("HookPeg_%d" % i, Vector3(rx - 0.045, 1.66, hz), 0.010, 0.012, 0.055, _mat_brass, false, Vector3(0.0, 0.0, PI * 0.5)))
	# Cute hanging pastel blue canvas tote bag on hook
	_residential_wall_props.append(_add_visual_box("HangingTote", Vector3(rx - 0.055, 1.34, rack_z - 0.08), Vector3(0.045, 0.32, 0.26), _make_matte_mat(Color("#B8D6EC")), true))
	# Mini wall calendar above hook rack
	_residential_wall_props.append(_add_visual_box("WallCalendar", Vector3(rx - 0.010, 2.08, rack_z + 0.04), Vector3(0.016, 0.34, 0.26), _mat_molding_white, false))
	_residential_wall_props.append(_add_visual_box("WallCalHeader", Vector3(rx - 0.019, 2.20, rack_z + 0.04), Vector3(0.008, 0.08, 0.24), _make_matte_mat(Color("#F0A8B8")), false))
	for prop: Node3D in _residential_wall_props:
		prop.reparent(_legacy_wall_decor, false)


func _add_framed_print_back(node_name: String, pos: Vector3, sz: Vector2, sky_col: Color, hill_col: Color) -> Array[Node3D]:
	var nodes: Array[Node3D] = []
	nodes.append(_add_visual_box(node_name + "Frame", pos + Vector3(0, 0, 0.016), Vector3(sz.x, sz.y, 0.032), _mat_oak, true))
	nodes.append(_add_visual_box(node_name + "Mat", pos + Vector3(0, 0, 0.030), Vector3(sz.x - 0.07, sz.y - 0.07, 0.010), _mat_molding_white, false))
	var art_w := sz.x - 0.16
	var art_h := sz.y - 0.16
	nodes.append(_add_visual_box(node_name + "Sky", pos + Vector3(0, art_h * 0.16, 0.037), Vector3(art_w, art_h * 0.62, 0.008), _make_matte_mat(sky_col), false))
	nodes.append(_add_visual_box(node_name + "Land", pos + Vector3(0, -art_h * 0.28, 0.037), Vector3(art_w, art_h * 0.38, 0.008), _make_matte_mat(hill_col), false))
	return nodes


func _add_archetype_fixture_group(archetype: String, group_name: String) -> Node3D:
	var group: Node3D = Node3D.new()
	group.name = group_name
	nav_region.add_child(group)
	_archetype_fixture_groups[archetype] = group
	return group


func _build_archetype_fixtures() -> void:
	_build_mirrored_divider()
	_build_dorm_bunting()
	_build_club_fixtures()
	var courtyard: Node3D = _add_archetype_fixture_group("outdoor_courtyard", "CourtyardEdgingGroup")
	_add_visual_box("BackStoneCurb", Vector3(-0.08, 0.105, -3.08), Vector3(7.76, 0.21, 0.16), _mat_poche, true, courtyard)
	_add_visual_box("LeftStoneCurb", Vector3(-3.88, 0.105, 0.08), Vector3(0.16, 0.21, 6.16), _mat_poche, true, courtyard)
	_add_visual_box("FrontStoneCurb", Vector3(0.0, 0.035, 3.08), Vector3(7.60, 0.07, 0.16), _mat_poche_trim, true, courtyard)


func _build_mirrored_divider() -> void:
	var group: Node3D = _add_archetype_fixture_group("mirrored_suite", "MirroredDividerGroup")
	group.position = Vector3(0.06, 0.0, -1.18)
	group.rotation_degrees.y = -55.0
	var oak: StandardMaterial3D = _make_matte_mat(Color("#C79C70"), 0.80)
	var rail: StandardMaterial3D = _make_matte_mat(Color("#A87A55"), 0.82)
	for i: int in range(6):
		var z: float = -0.4375 + float(i) * 0.175
		_add_visual_box("OakSlat%d" % i, Vector3(0.0, 1.075, z), Vector3(0.080, 2.15, 0.075), oak, true, group)
	_add_visual_box("OakHeader", Vector3(0.0, 2.1125, 0.0), Vector3(0.095, 0.075, 0.95), rail, true, group)
	_add_visual_box("OakSill", Vector3(0.0, 0.0375, 0.0), Vector3(0.095, 0.075, 0.95), rail, true, group)
	_add_nav_collider_only("DividerObstacle", Vector3(0.0, 1.075, 0.0), Vector3(0.095, 2.15, 0.95), group)


func _build_dorm_bunting() -> void:
	var group: Node3D = _add_archetype_fixture_group("dorm_lounge", "DormBuntingGroup")
	var cord: StandardMaterial3D = _make_matte_mat(Color("#9C876E"))
	var bulb: StandardMaterial3D = _make_matte_mat(Color("#FFE3A9"))
	bulb.emission_enabled = true
	bulb.emission = Color("#FFD591")
	bulb.emission_energy_multiplier = 0.32
	var flags: Array[StandardMaterial3D] = [
		_make_matte_mat(Color("#78B7DC")), _make_matte_mat(Color("#FFF4DD")),
		_make_matte_mat(Color("#DA99AC")), _make_matte_mat(Color("#E8C47A")),
	]
	var last: Vector3 = Vector3(-3.20, 2.76, -2.89)
	for i: int in range(1, 13):
		var x: float = -3.20 + float(i) * (6.40 / 12.0)
		var point: Vector3 = Vector3(x, 2.54 + 0.22 * pow(x / 3.20, 2.0), -2.89)
		var midpoint: Vector3 = last.lerp(point, 0.5)
		var segment: MeshInstance3D = _add_visual_box("Cord%d" % i, midpoint, Vector3(last.distance_to(point) + 0.005, 0.016, 0.016), cord, false, group)
		segment.rotation.z = atan2(point.y - last.y, point.x - last.x)
		_add_fixture_flag("DormFlag%d" % i, midpoint + Vector3(0.0, -0.012, 0.012), Vector2(0.26, 0.23), flags[(i - 1) % flags.size()], group)
		_add_sphere("StringBulb%d" % i, point + Vector3(0.0, -0.023, 0.016), Vector3(0.023, 0.031, 0.022), bulb, false, group)
		last = point

	var photo_ink: Array[StandardMaterial3D] = [flags[0], flags[2], flags[3]]
	for i: int in range(5):
		var pos: Vector3 = Vector3(-1.27 + float(i) * 0.61, 1.95 + float(i % 2) * 0.17, -2.943)
		_add_visual_box("SnapshotFrame%d" % i, pos, Vector3(0.39, 0.35, 0.036), _mat_molding_white, true, group)
		_add_visual_box("SnapshotPrint%d" % i, pos + Vector3(0.0, 0.025, 0.019), Vector3(0.31, 0.24, 0.006), photo_ink[i % photo_ink.size()], false, group)
		_add_visual_box("SnapshotGround%d" % i, pos + Vector3(0.0, -0.061, 0.024), Vector3(0.30, 0.063, 0.005), flags[0], false, group)
		_add_sphere("SnapshotSun%d" % i, pos + Vector3(-0.073 + 0.032 * i, 0.075, 0.025), Vector3(0.032, 0.032, 0.005), _mat_molding_white, false, group)
		_add_visual_box("SnapshotTape%d" % i, pos + Vector3(0.0, 0.174, 0.021), Vector3(0.13, 0.062, 0.008), flags[3], false, group)


func _build_club_fixtures() -> void:
	var group: Node3D = _add_archetype_fixture_group("academy_club", "ClubFixturesGroup")
	var board: Node3D = _add_fixture_board("ClubChalkboard", Vector3(0.01, 1.72, -2.915), Vector2(2.60, 1.15), Color("#294940"), group)
	var chalk: StandardMaterial3D = _make_matte_mat(Color("#D7E7DB"))
	var ochre: StandardMaterial3D = _make_matte_mat(Color("#E3BB7A"))
	var blue: StandardMaterial3D = _make_matte_mat(Color("#5D93B7"), 0.76, 0.10)
	var steel: StandardMaterial3D = _make_matte_mat(Color("#DCE4E8"), 0.76, 0.10)
	var vent: StandardMaterial3D = _make_matte_mat(Color("#375870"))
	_add_visual_box("ChalkTray", Vector3(0.0, -0.53, 0.098), Vector3(2.48, 0.044, 0.16), _mat_oak, true, board)
	_add_visual_box("Eraser", Vector3(0.86, -0.48, 0.113), Vector3(0.22, 0.052, 0.08), ochre, true, board)
	_add_visual_box("ChalkPiece", Vector3(0.53, -0.497, 0.122), Vector3(0.12, 0.018, 0.018), chalk, false, board)
	_add_visual_box("ChalkHeading", Vector3(-0.56, 0.29, 0.042), Vector3(1.02, 0.024, 0.009), chalk, false, board)
	for i: int in range(3):
		var y: float = 0.12 - float(i) * 0.21
		_add_visual_box("ChalkBullet%d" % i, Vector3(-1.03, y, 0.042), Vector3(0.036, 0.036, 0.009), ochre, false, board)
		_add_visual_box("ChalkNote%d" % i, Vector3(-0.56 - 0.07 * i, y, 0.042), Vector3(0.73 - 0.14 * i, 0.015, 0.009), chalk, false, board)
	var diagram: MeshInstance3D = _add_visual_box("ChalkDiagram", Vector3(0.65, -0.02, 0.042), Vector3(0.77, 0.019, 0.009), ochre, false, board)
	diagram.rotation_degrees.z = 24.0
	for i: int in range(3):
		var dot: Vector3 = Vector3(0.30 + 0.35 * i, -0.176 + 0.156 * i, 0.044)
		_add_sphere("ChalkPoint%d" % i, dot, Vector3(0.042, 0.042, 0.008), chalk, false, board)

	var lockers: Node3D = Node3D.new()
	lockers.name = "ClubLockers"
	lockers.position = Vector3(-3.37, 0.0, -2.65)
	group.add_child(lockers)
	_add_visual_box("LockerHousing", Vector3(0.0, 0.95, 0.0), Vector3(0.80, 1.90, 0.55), steel, true, lockers)
	for i: int in range(3):
		var x: float = -0.25 + float(i) * 0.25
		_add_visual_box("LockerDoor%d" % i, Vector3(x, 0.98, 0.286), Vector3(0.228, 1.76, 0.038), blue, true, lockers)
		_add_visual_box("LockerLabel%d" % i, Vector3(x, 1.46, 0.309), Vector3(0.092, 0.047, 0.012), steel, false, lockers)
		_add_visual_box("LockerHandle%d" % i, Vector3(x + 0.065, 1.02, 0.320), Vector3(0.029, 0.105, 0.028), steel, true, lockers)
		for row: int in range(3):
			_add_visual_box("LockerVent%d_%d" % [i, row], Vector3(x, 1.73 - 0.041 * row, 0.309), Vector3(0.130, 0.014, 0.012), vent, false, lockers)
	_add_nav_collider_only("LockerObstacle", Vector3(0.0, 0.95, 0.021), Vector3(0.80, 1.90, 0.592), lockers)

	var pennant_pos: Vector3 = Vector3(2.56, 2.66, -2.904)
	_gamedev_pennant = Node3D.new()
	_gamedev_pennant.name = "GamedevPennant"
	group.add_child(_gamedev_pennant)
	var sky_blue: StandardMaterial3D = _make_matte_mat(Color("#73BAE2"))
	_add_fixture_flag("PixelPennant", pennant_pos, Vector2(0.72, 0.72), sky_blue, _gamedev_pennant)
	_add_visual_box("PennantRod", pennant_pos, Vector3(0.80, 0.035, 0.038), _mat_oak, true, _gamedev_pennant)
	var pixels: Array[String] = ["0110110", "1111111", "1111111", "0111110", "0011100", "0001000"]
	for row: int in range(pixels.size()):
		for col: int in range(pixels[row].length()):
			if pixels[row][col] == "1":
				_add_visual_box("BadgePixel%d_%d" % [row, col], pennant_pos + Vector3((col - 3) * 0.039, -0.09 - row * 0.039, 0.010), Vector3(0.037, 0.037, 0.008), steel, false, _gamedev_pennant)

	_prefect_pennant = Node3D.new()
	_prefect_pennant.name = "PrefectPennant"
	group.add_child(_prefect_pennant)
	var violet: StandardMaterial3D = _make_matte_mat(Color("#3D2B50"))
	var gold: StandardMaterial3D = _make_matte_mat(Color("#CFA65F"), 0.61, 0.33)
	_add_visual_box("VioletCloth", pennant_pos + Vector3(0.0, -0.20, 0.0), Vector3(0.64, 0.40, 0.020), violet, false, _prefect_pennant)
	_add_fixture_flag("VioletPoint", pennant_pos + Vector3(0.0, -0.40, 0.009), Vector2(0.64, 0.24), violet, _prefect_pennant)
	_add_visual_box("PennantRod", pennant_pos, Vector3(0.74, 0.035, 0.038), gold, true, _prefect_pennant)
	_add_visual_box("ShieldCrown", pennant_pos + Vector3(0.0, -0.17, 0.019), Vector3(0.27, 0.16, 0.014), gold, false, _prefect_pennant)
	_add_fixture_flag("ShieldPoint", pennant_pos + Vector3(0.0, -0.25, 0.026), Vector2(0.27, 0.13), gold, _prefect_pennant)
	_add_visual_box("ShieldInsignia", pennant_pos + Vector3(0.0, -0.18, 0.029), Vector3(0.040, 0.115, 0.009), violet, false, _prefect_pennant)


func _build_space_shells() -> void:
	for style: String in SPACE_SHELL_STYLES:
		if style == "classic_home":
			continue
		var group: Node3D = Node3D.new()
		group.name = SPACE_SHELL_STYLES[style]
		if style == "convenience_store":
			nav_region.add_child(group)
		else:
			_interior_shell.add_child(group)
		_shell_groups[style] = group

	var window_center: Vector3 = Vector3(-3.86, 1.75, 0.60)
	var window_size: Vector2 = Vector2(1.90, 1.54)
	var store: Node3D = _shell_groups["convenience_store"]
	var blue: StandardMaterial3D = _make_matte_mat(Color("#187AAE"), 0.46, 0.28)
	var silver: StandardMaterial3D = _make_matte_mat(Color("#BFCDD3"), 0.32, 0.62)
	var store_glass: StandardMaterial3D = _shell_glass(Color("#B8EAFC"))
	var frost: StandardMaterial3D = _shell_emissive(Color("#E3F8FF"), 0.65)
	_build_angel24_glassfront(store, blue, store_glass, frost)

	var store_door: Node3D = _build_shell_entrance(store, silver, 1.26)
	var mint: StandardMaterial3D = _shell_emissive(Color("#52C0AA"), 0.34)
	for side: int in [-1, 1]:
		var panel: Node3D = Node3D.new()
		panel.name = "SlidingDoorLeft" if side < 0 else "SlidingDoorRight"
		panel.position.x = side * 0.295
		store_door.add_child(panel)
		_store_door_panels.append(panel)
		_shell_frame(panel, "SlidingFrame", Vector3(0.0, 1.10, 0.0), Vector2(0.59, 2.14), silver, 0.035)
		_add_visual_box("SafetyGlass", Vector3(0.0, 1.10, 0.0), Vector3(0.56, 2.09, 0.016), store_glass, false, panel)
		_add_visual_box("SafetyStripe", Vector3(0.0, 1.02, 0.021), Vector3(0.55, 0.035, 0.012), mint, false, panel)
	_add_visual_box("SlidingTrack", Vector3(0.0, 2.19, 0.034), Vector3(1.22, 0.11, 0.11), silver, true, store_door)
	_add_visual_box("WelcomeLightbox", Vector3(0.0, 2.49, 0.015), Vector3(1.12, 0.19, 0.070), blue, true, store_door)
	_add_visual_box("WelcomeFace", Vector3(0.0, 2.49, 0.056), Vector3(1.01, 0.132, 0.012), mint, false, store_door)
	_shell_label(store_door, "Welcome24H", "WELCOME · 24H", Vector3(0.0, 2.49, 0.066), 0.00175, Color("#163F54"))
	_store_entrance_sensor = Area3D.new()
	_store_entrance_sensor.name = "EntranceProximity"
	_store_entrance_sensor.position = Vector3(0.0, 0.64, 0.68)
	_store_entrance_sensor.collision_layer = 0
	_store_entrance_sensor.collision_mask = ChibiAgent.RESIDENT_COLLISION_LAYER
	_store_entrance_sensor.monitorable = false
	var sensor_shape: CollisionShape3D = CollisionShape3D.new()
	var sensor_box: BoxShape3D = BoxShape3D.new()
	sensor_box.size = Vector3(1.35, 1.28, 1.30)
	sensor_shape.shape = sensor_box
	_store_entrance_sensor.add_child(sensor_shape)
	store_door.add_child(_store_entrance_sensor)
	for side: int in [-1, 1]:
		var x: float = 1.92 * side
		_add_visual_box("StripHousing%d" % side, Vector3(x, 2.94, -2.70), Vector3(2.55, 0.08, 0.24), silver, true, store)
		_add_visual_box("StripDiffuser%d" % side, Vector3(x, 2.89, -2.70), Vector3(2.45, 0.032, 0.18), frost, false, store)
		var label: String = "01  零食" if side < 0 else "02  饮品"
		_shell_label(store, "AisleNumber%d" % side, label, Vector3(x * 1.37, 2.49, -2.88), 0.0036, Color.WHITE)
	_build_angel24_retail_fixtures(store, blue, silver, mint, frost)

	var cafe: Node3D = _shell_groups["patisserie_cafe"]
	var cream: StandardMaterial3D = _make_matte_mat(Color("#F4E1C3"))
	var cafe_glass: StandardMaterial3D = _shell_glass(Color("#D9ECE7"))
	var biscuit: StandardMaterial3D = _make_matte_mat(Color("#A7775D"))
	var cafe_window: Node3D = _build_shell_window(cafe, window_center, window_size, cream, 3, 0.057, cafe_glass)
	for bay: int in range(3):
		var middle: float = (bay - 1) * 0.60
		var previous: Vector3 = Vector3(middle - 0.28, 0.28, 0.037)
		for step: int in range(1, 9):
			var t: float = float(step) / 8.0
			var point: Vector3 = Vector3(middle + lerpf(-0.28, 0.28, t), 0.28 + 0.23 * sin(t * PI), 0.037)
			_shell_line(cafe_window, "ArchedMuntin%d_%d" % [bay, step], previous, point, 0.034, cream)
			previous = point
	for i: int in range(14):
		var fabric: StandardMaterial3D = biscuit if i % 2 == 0 else cream
		var valance: MeshInstance3D = _add_visual_box("WindowAwning%d" % i, Vector3((i - 6.5) * 0.137, 0.66, 0.12), Vector3(0.137, 0.39, 0.035), fabric, true, cafe_window)
		valance.rotation_degrees.x = 25.0
	var cafe_door: Node3D = _build_shell_entrance(cafe, biscuit, 1.12)
	_build_glazed_shop_door(cafe_door, biscuit, cafe_glass, 2)
	_add_visual_box("OpenPlaque", Vector3(0.0, 1.54, 0.062), Vector3(0.37, 0.163, 0.026), biscuit, true, cafe_door)
	_shell_label(cafe_door, "OpenSign", "OPEN", Vector3(0.0, 1.54, 0.080), 0.0022, Color("#FFF0D8"))
	_build_shell_canopy(cafe, Color("#D98F9F"), Color("#FFF0D8"))
	var menu: Node3D = _add_fixture_board("PatisserieChalkMenu", Vector3(0.0, 1.83, -2.91), Vector2(2.27, 0.91), Color("#333735"), cafe)
	var heading: Label3D = _shell_label(menu, "MenuHeading", "Pâtisserie du Coin", Vector3(0.0, 0.19, 0.049), 0.0040, Color("#F7E5BC"))
	heading.font = SystemFont.new()
	(heading.font as SystemFont).font_names = PackedStringArray(["Chalkboard", "Chalkboard SE"])
	_shell_label(menu, "DessertMenu", "Fraisier      540\nMatcha roulé  460\nCafé crème    380", Vector3(0.0, -0.12, 0.049), 0.0023, Color("#F9EADC"))
	_add_shell_pendant(cafe, "CafePendantLeft", Vector3(-1.98, 3.04, -2.21), biscuit)
	_add_shell_pendant(cafe, "CafePendantRight", Vector3(1.98, 3.04, -2.21), biscuit)

	var bookshop: Node3D = _shell_groups["artisan_bookshop"]
	var walnut: StandardMaterial3D = _make_matte_mat(Color("#624532"))
	_build_shell_window(bookshop, window_center, window_size, walnut, 2, 0.058, cafe_glass)
	var book_door: Node3D = _build_shell_entrance(bookshop, walnut, 1.12)
	_build_glazed_shop_door(book_door, walnut, cafe_glass, 3)
	_build_shell_canopy(bookshop, Color("#936345"), Color("#D6AE80"))
	_add_shell_pendant(bookshop, "BrassPendant", Vector3(-0.82, 3.04, -1.92), _mat_brass)
	var print_board: Node3D = _add_fixture_board("BookshopIllustration", Vector3(2.35, 2.02, -2.93), Vector2(1.01, 0.84), Color("#E7D1A7"), bookshop)
	_add_sphere("PrintSun", Vector3(0.22, 0.15, 0.048), Vector3(0.084, 0.084, 0.004), _make_matte_mat(Color("#B36F54")), false, print_board)
	_add_landscape_layer(print_board, "PrintedHills", 0.054, 0.44, -0.34, PackedFloat32Array([-0.09, 0.02, 0.17, 0.04, -0.09, -0.03]), Color("#657F78"))

	var oriental: Node3D = _shell_groups["shanhaijing_oriental"]
	var lacquer: StandardMaterial3D = _make_matte_mat(Color("#632C2A"), 0.42)
	var cinnabar: StandardMaterial3D = _make_matte_mat(Color("#A34231"), 0.48)
	var lattice: Node3D = _build_shell_window(oriental, window_center, window_size, lacquer, 0, 0.078)
	for row: int in range(3):
		for col: int in range(5):
			var corner: Vector3 = Vector3(-0.89 + col * 0.36, -0.53 + row * 0.46, 0.018)
			var points: Array[Vector3] = [Vector3.ZERO, Vector3(0.29, 0, 0), Vector3(0.29, 0.28, 0), Vector3(0.09, 0.28, 0), Vector3(0.09, 0.08, 0), Vector3(0.21, 0.08, 0), Vector3(0.21, 0.19, 0)]
			for step: int in range(points.size() - 1):
				_shell_line(lattice, "KeyFret%d_%d_%d" % [row, col, step], corner + points[step], corner + points[step + 1], 0.025, lacquer)
	for y: float in [-0.53, -0.07, 0.39, 0.70]:
		_add_visual_box("LatticeRail", Vector3(0.0, y, 0.012), Vector3(1.83, 0.027, 0.040), lacquer, true, lattice)
	var red_door: Node3D = _build_shell_entrance(oriental, lacquer, 1.18)
	_add_visual_box("LacquerDoorLeaf", Vector3(0.0, 1.10, 0.012), Vector3(1.13, 2.18, 0.063), lacquer, true, red_door)
	for side: int in [-1, 1]:
		_shell_frame(red_door, "CarvedLeaf%d" % side, Vector3(side * 0.281, 1.54, 0.054), Vector2(0.45, 0.96), cinnabar, 0.027)
		_shell_frame(red_door, "CarvedSkirt%d" % side, Vector3(side * 0.281, 0.52, 0.054), Vector2(0.45, 0.71), cinnabar, 0.027)
		for stud: int in range(5):
			_add_sphere("BrassStud%d_%d" % [side, stud], Vector3(side * (0.105 + 0.084 * stud), 1.98, 0.083), Vector3(0.016, 0.016, 0.009), _mat_brass, false, red_door)
		for petal: int in range(6):
			var angle: float = petal * TAU / 6.0
			var petal_pos: Vector3 = Vector3(side * 0.281 + cos(angle) * 0.075, 1.54 + sin(angle) * 0.075, 0.052)
			var carving: MeshInstance3D = _add_sphere("CarvedPetal%d_%d" % [side, petal], petal_pos, Vector3(0.053, 0.024, 0.016), cinnabar, false, red_door)
			carving.rotation.z = angle
		_add_cylinder("RingEscutcheon%d" % side, Vector3(side * 0.14, 1.11, 0.063), 0.069, 0.069, 0.024, _mat_brass, false, Vector3(PI * 0.5, 0.0, 0.0), red_door)
		var ring: TorusMesh = TorusMesh.new()
		ring.inner_radius = 0.038
		ring.outer_radius = 0.052
		var pull: MeshInstance3D = MeshInstance3D.new()
		pull.name = "CopperRing%d" % side
		pull.mesh = ring
		pull.material_override = _mat_brass
		pull.rotation.x = PI * 0.5
		pull.position = Vector3(side * 0.14, 1.05, 0.090)
		red_door.add_child(pull)
	_build_oriental_scroll(oriental, lacquer, cinnabar)

	var academy: Node3D = _shell_groups["academy_club"]
	var ivory: StandardMaterial3D = _make_matte_mat(Color("#CFD7D7"), 0.73, 0.12)
	var blinds: Node3D = _build_shell_window(academy, window_center, window_size, ivory, 2, 0.057)
	for i: int in range(9):
		var slat: MeshInstance3D = _add_visual_box("BlindSlat%d" % i, Vector3(0.0, 0.68 - 0.06 * i, 0.035), Vector3(1.75, 0.032, 0.092), ivory, true, blinds)
		slat.rotation_degrees.x = -28.0


func _build_angel24_glassfront(store: Node3D, blue: Material, glass: Material, frost: Material) -> void:
	# Widen the storefront within the existing structural collision boundary.
	var center: Vector3 = Vector3(-3.87, 1.48, 0.59)
	var size: Vector2 = Vector2(2.74, 1.88)
	for span: Vector2 in [Vector2(-3.16, -0.78), Vector2(1.96, 3.16)]:
		var width: float = span.y - span.x
		var z: float = (span.x + span.y) * 0.5
		_add_visual_box("StorefrontPier%d" % int(signf(z)), Vector3(-3.88, 1.55, z), Vector3(0.16, 3.10, width), _mat_wall_upper, true, store)
		_add_visual_box("StorefrontBase%d" % int(signf(z)), Vector3(-3.793, 0.22, z), Vector3(0.03, 0.44, width), blue, true, store)
	_add_visual_box("StorefrontKneeWall", Vector3(-3.88, 0.27, center.z), Vector3(0.16, 0.54, size.x), _mat_wainscot, true, store)
	_add_visual_box("StorefrontHeader", Vector3(-3.88, 2.76, center.z), Vector3(0.16, 0.68, size.x), _mat_wall_upper, true, store)
	var window: Node3D = _build_shell_window(store, center, size, blue, 3, 0.078, glass)
	_add_visual_box("GlazingTransom", Vector3(0.0, -0.19, 0.016), Vector3(2.66, 0.063, 0.071), blue, true, window)
	_add_visual_box("WindowSignBand", Vector3(-3.75, 2.63, center.z), Vector3(0.16, 0.35, 2.86), blue, true, store)
	_add_visual_box("WindowSignDiffuser", Vector3(-3.664, 2.49, center.z), Vector3(0.012, 0.035, 2.73), frost, false, store)
	_shell_label(store, "Angel24Sign", "ANGEL 24", Vector3(-3.662, 2.66, center.z), 0.0052, Color.WHITE, 90.0)
	var sky: MeshInstance3D = MeshInstance3D.new()
	sky.name = "StorefrontStreetView"
	var view: QuadMesh = QuadMesh.new()
	view.size = size + Vector2(0.04, 0.04)
	sky.mesh = view
	sky.material_override = _sky_shader_mat
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sky.position = Vector3(-3.97, center.y, center.z)
	sky.rotation_degrees.y = 90.0
	store.add_child(sky)


func _build_angel24_retail_fixtures(store: Node3D, blue: Material, silver: Material, mint: Material, frost: Material) -> void:
	var inky_blue: StandardMaterial3D = _make_matte_mat(Color("#22547B"), 0.45)
	var enamel: StandardMaterial3D = _make_matte_mat(Color("#E0EEF0"), 0.58)
	var colors: Array[StandardMaterial3D] = [
		_make_matte_mat(Color("#F08062")), _make_matte_mat(Color("#F5C46E")),
		_make_matte_mat(Color("#91C789")), _make_matte_mat(Color("#64B6D0")),
		_make_matte_mat(Color("#BF92C0")), _make_matte_mat(Color("#F6E9CF")),
	]

	# This transom ties the two merchandise bays and cashwrap together.
	_add_visual_box("StoreBrandTransom", Vector3(0.0, 2.49, -2.943), Vector3(7.38, 0.42, 0.10), inky_blue, true, store)
	_add_visual_box("StoreBrandStripe", Vector3(0.0, 2.285, -2.885), Vector3(7.38, 0.042, 0.026), mint, false, store)
	_add_visual_box("StoreBrandPanel", Vector3(0.0, 2.49, -2.866), Vector3(2.25, 0.36, 0.057), blue, true, store)
	var brand: Label3D = _shell_label(store, "BackWallAngel24", "ANGEL 24", Vector3(0.0, 2.49, -2.831), 0.0061, Color("#F3FEFF"))
	var brand_font: SystemFont = SystemFont.new()
	brand_font.font_names = PackedStringArray(["Avenir Next", "Helvetica Neue"])
	brand_font.font_weight = 800
	brand.font = brand_font

	for side: int in [-1, 1]:
		var rack: Node3D = Node3D.new()
		rack.name = "CoffeeSuppliesDisplay" if side < 0 else "CheckoutRetailDisplay"
		rack.position = Vector3(side * 2.55, 1.66, -2.872)
		store.add_child(rack)
		_add_visual_box("DisplayBack", Vector3(0.0, 0.0, -0.063), Vector3(1.95, 0.98, 0.11), enamel, true, rack)
		for row: int in range(3):
			var y: float = -0.45 + row * 0.29
			_add_visual_box("ProductShelf%d" % row, Vector3(0.0, y, 0.015), Vector3(1.92, 0.032, 0.236), silver, true, rack)
			_add_visual_box("PriceRail%d" % row, Vector3(0.0, y, 0.143), Vector3(1.92, 0.040, 0.018), blue, false, rack)
			for col: int in range(9):
				var item_color: Material = colors[(floori(col * 0.5) + row * 2 + int(side > 0)) % colors.size()]
				var height: float = 0.135 + 0.036 * ((col + row) % 3)
				var x: float = -0.82 + col * 0.205
				_add_visual_box("Product%d_%d" % [row, col], Vector3(x, y + 0.02 + height * 0.5, 0.046), Vector3(0.146, height, 0.128), item_color, true, rack)
				_add_visual_box("PackLabel%d_%d" % [row, col], Vector3(x, y + 0.05 + height * 0.43, 0.112), Vector3(0.099, 0.042, 0.006), enamel, false, rack)

	var coolers: Node3D = Node3D.new()
	coolers.name = "ChilledDrinksWall"
	coolers.position = Vector3(3.595, 0.0, -0.63)
	coolers.rotation_degrees.y = -90.0
	store.add_child(coolers)
	_add_visual_box("CoolerHousing", Vector3(0.0, 1.09, -0.06), Vector3(2.08, 2.18, 0.27), silver, true, coolers)
	_add_visual_box("CoolerBack", Vector3(0.0, 1.05, 0.080), Vector3(1.90, 1.94, 0.015), inky_blue, true, coolers)
	_add_visual_box("CoolerHeader", Vector3(0.0, 2.06, 0.123), Vector3(2.02, 0.23, 0.134), blue, true, coolers)
	_add_visual_box("CoolerDiffuser", Vector3(0.0, 1.94, 0.134), Vector3(1.91, 0.028, 0.098), frost, false, coolers)
	_shell_label(coolers, "ColdDrinksSign", "COLD DRINKS", Vector3(0.0, 2.08, 0.195), 0.0034, Color.WHITE)
	_add_visual_box("CoolerKickplate", Vector3(0.0, 0.15, 0.132), Vector3(2.02, 0.30, 0.12), inky_blue, true, coolers)
	for row: int in range(4):
		var y: float = 0.35 + row * 0.377
		_add_visual_box("CoolerShelf%d" % row, Vector3(0.0, y, 0.128), Vector3(1.91, 0.025, 0.104), enamel, true, coolers)
		for col: int in range(12):
			var x: float = (col - 5.5) * 0.150
			var color: Material = colors[(floori(col * 0.5) + row) % colors.size()]
			var height: float = 0.17 + 0.057 * ((row + floori(col / 3.0)) % 2)
			_add_cylinder("Drink%d_%d" % [row, col], Vector3(x, y + height * 0.5 + 0.014, 0.138), 0.048, 0.049, height, color, false, Vector3.ZERO, coolers)
			_add_cylinder("DrinkTop%d_%d" % [row, col], Vector3(x, y + height + 0.019, 0.138), 0.034, 0.043, 0.030, enamel, false, Vector3.ZERO, coolers)
	for side: int in [-1, 1]:
		var frame: Vector3 = Vector3(0.501 * side, 1.112, 0.192)
		_shell_frame(coolers, "RefrigeratorDoor%d" % side, frame, Vector2(1.00, 1.62), silver, 0.040)
		_add_visual_box("RefrigeratorGlass%d" % side, frame, Vector3(0.96, 1.56, 0.012), _shell_glass(Color("#D9EEF4", 0.68)), false, coolers)
		_add_visual_box("RefrigeratorHandle%d" % side, Vector3(0.08 * side, 1.05, 0.24), Vector3(0.024, 0.23, 0.029), silver, true, coolers)
	_add_nav_collider_only("CoolerFixtureObstacle", Vector3(0.0, 1.09, 0.03), Vector3(2.08, 2.18, 0.42), coolers)

	var queue_mark: StandardMaterial3D = _make_matte_mat(Color("#6AB2B5"), 0.90)
	for i: int in range(3):
		var z: float = -0.76 + 0.46 * i
		_add_visual_box("QueueMarker%d" % i, Vector3(2.40, 0.006, z), Vector3(0.55, 0.006, 0.029), queue_mark, false, store)
		var arrow_left: MeshInstance3D = _add_visual_box("QueueArrowLeft%d" % i, Vector3(2.36, 0.008, z + 0.125), Vector3(0.115, 0.006, 0.024), queue_mark, false, store)
		var arrow_right: MeshInstance3D = _add_visual_box("QueueArrowRight%d" % i, Vector3(2.44, 0.008, z + 0.125), Vector3(0.115, 0.006, 0.024), queue_mark, false, store)
		arrow_left.rotation_degrees.y = 38.0
		arrow_right.rotation_degrees.y = -38.0

	var baskets: Node3D = Node3D.new()
	baskets.name = "EntranceBasketStack"
	baskets.position = Vector3(3.47, 0.0, 2.67)
	store.add_child(baskets)
	_add_visual_box("BasketStand", Vector3(0.0, 0.14, 0.0), Vector3(0.36, 0.28, 0.34), silver, true, baskets)
	for row: int in range(5):
		var y: float = 0.32 + row * 0.052
		_add_visual_box("RimBase%d" % row, Vector3(0.0, y, 0.0), Vector3(0.42, 0.034, 0.37), blue, true, baskets)
	for side: int in [-1, 1]:
		_add_visual_box("BasketWall%d" % side, Vector3(side * 0.20, 0.58, 0.0), Vector3(0.022, 0.111, 0.37), blue, true, baskets)
		_add_visual_box("BasketRim%d" % side, Vector3(0.0, 0.633, side * 0.17), Vector3(0.42, 0.024, 0.034), blue, true, baskets)
	_add_nav_collider_only("BasketStackObstacle", Vector3(0.0, 0.324, 0.0), Vector3(0.42, 0.648, 0.37), baskets)


func _shell_glass(tint: Color) -> StandardMaterial3D:
	var material: StandardMaterial3D = _make_matte_mat(Color(tint, tint.a * 0.23), 0.26, 0.14)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


func _shell_emissive(color: Color, energy: float) -> StandardMaterial3D:
	var material: StandardMaterial3D = _make_matte_mat(color, 0.5)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	return material


func _shell_label(parent: Node3D, label_name: String, content: String, pos: Vector3,
		pixel_size: float, color: Color, yaw: float = 0.0) -> Label3D:
	var label: Label3D = Label3D.new()
	label.name = label_name
	label.text = content
	label.font_size = 40
	label.pixel_size = pixel_size
	label.outline_size = 0
	label.modulate = color
	label.position = pos
	label.rotation_degrees.y = yaw
	parent.add_child(label)
	return label


func _shell_frame(parent: Node3D, frame_name: String, center: Vector3, size: Vector2,
		material: Material, trim: float) -> void:
	for side: int in [-1, 1]:
		_add_visual_box(frame_name + "Jamb%d" % side, center + Vector3(side * (size.x - trim) * 0.5, 0.0, 0.0), Vector3(trim, size.y, 0.077), material, true, parent)
		_add_visual_box(frame_name + "Rail%d" % side, center + Vector3(0.0, side * (size.y - trim) * 0.5, 0.0), Vector3(size.x - trim * 2, trim, 0.077), material, true, parent)


func _build_shell_window(parent: Node3D, center: Vector3, size: Vector2, material: Material,
		bays: int, trim: float, glass: Material = null) -> Node3D:
	var window: Node3D = Node3D.new()
	window.name = "WindowFrame"
	window.position = center
	window.rotation_degrees.y = 90.0
	parent.add_child(window)
	_shell_frame(window, "Window", Vector3.ZERO, size, material, trim)
	for i: int in range(1, bays):
		var x: float = size.x * (float(i) / bays - 0.5)
		_add_visual_box("WindowMuntin%d" % i, Vector3(x, 0.0, 0.0), Vector3(0.033, size.y - 2 * trim, 0.065), material, true, window)
	if glass != null:
		_add_visual_box("WindowGlazing", Vector3.ZERO, Vector3(size.x - trim, size.y - trim, 0.016), glass, false, window)
	return window


func _build_shell_entrance(parent: Node3D, material: Material, width: float) -> Node3D:
	# The world transition uses the existing indoor threshold. The wall's nav
	# boundary remains in place while the shopfront has a real visual opening.
	var portal: Node3D = Node3D.new()
	portal.name = "Entrance"
	portal.position = Vector3(3.77, 0.0, 1.68)
	portal.rotation_degrees.y = -90.0
	parent.add_child(portal)
	for span: Vector2 in [Vector2(-3.16, 1.68 - width * 0.5), Vector2(1.68 + width * 0.5, 3.16)]:
		var length: float = span.y - span.x
		var center: float = (span.x + span.y) * 0.5
		_add_visual_box("EntranceWallPier", Vector3(3.88, 1.55, center), Vector3(0.16, 3.10, length), _mat_poche, true, parent)
		_add_visual_box("EntrancePlaster", Vector3(3.792, 2.025, center), Vector3(0.016, 2.15, length), _mat_wall_upper, true, parent)
		_add_visual_box("EntranceWainscot", Vector3(3.786, 0.475, center), Vector3(0.024, 0.95, length), _mat_wainscot, true, parent)
	_add_visual_box("EntranceLintel", Vector3(3.88, 2.65, 1.68), Vector3(0.16, 0.90, width), _mat_wall_upper, true, parent)
	_shell_frame(portal, "Entrance", Vector3(0.0, 1.10, 0.0), Vector2(width + 0.07, 2.23), material, 0.056)
	return portal


func _build_glazed_shop_door(door: Node3D, material: Material, glass: Material, rows: int) -> void:
	_add_visual_box("DoorKickplate", Vector3(0.0, 0.31, 0.016), Vector3(1.04, 0.55, 0.055), material, true, door)
	_add_visual_box("DoorGlazing", Vector3(0.0, 1.38, 0.0), Vector3(1.04, 1.64, 0.019), glass, false, door)
	_add_visual_box("DoorCenterStile", Vector3(0.0, 1.38, 0.0), Vector3(0.048, 1.61, 0.06), material, true, door)
	for row: int in range(rows):
		_add_visual_box("DoorCrossRail%d" % row, Vector3(0.0, 0.59 + (row + 1) * 1.57 / (rows + 1), 0.0), Vector3(1.02, 0.041, 0.054), material, true, door)
	_add_cylinder("BrassPull", Vector3(0.41, 0.98, 0.067), 0.017, 0.017, 0.20, _mat_brass, true, Vector3.ZERO, door)


func _build_shell_canopy(parent: Node3D, stripe: Color, base: Color) -> void:
	var fabric: Array[StandardMaterial3D] = [_make_matte_mat(stripe, 0.93), _make_matte_mat(base, 0.93)]
	for i: int in range(13):
		var x: float = float(i - 6) * 0.275
		var panel: MeshInstance3D = _add_visual_box("CanopyStripe%d" % i, Vector3(x, 2.68, -2.64), Vector3(0.275, 0.044, 0.73), fabric[i % 2], true, parent)
		panel.rotation_degrees.x = 26.0
		_add_visual_box("CanopyValance%d" % i, Vector3(x, 2.467, -2.312), Vector3(0.275, 0.124, 0.033), fabric[i % 2], true, parent)


func _add_shell_pendant(parent: Node3D, pendant_name: String, ceiling: Vector3, shade: Material) -> void:
	var pendant: Node3D = Node3D.new()
	pendant.name = pendant_name
	pendant.position = ceiling
	parent.add_child(pendant)
	_add_cylinder("Canopy", Vector3.ZERO, 0.08, 0.08, 0.04, shade, true, Vector3.ZERO, pendant)
	_add_cylinder("Cable", Vector3(0.0, -0.17, 0.0), 0.012, 0.012, 0.34, _mat_oak_dark, true, Vector3.ZERO, pendant)
	_add_cylinder("TaperedShade", Vector3(0.0, -0.42, 0.0), 0.065, 0.18, 0.17, shade, true, Vector3.ZERO, pendant)
	_add_cylinder("WarmDiffuser", Vector3(0.0, -0.51, 0.0), 0.154, 0.149, 0.027, _shell_emissive(Color("#FFE2AA"), 0.48), false, Vector3.ZERO, pendant)


func _shell_line(parent: Node3D, line_name: String, a: Vector3, b: Vector3, weight: float, mat: Material) -> void:
	var line: MeshInstance3D = _add_visual_box(line_name, (a + b) * 0.5, Vector3(a.distance_to(b) + weight, weight, weight), mat, true, parent)
	line.rotation.z = atan2(b.y - a.y, b.x - a.x)


func _build_oriental_scroll(parent: Node3D, lacquer: Material, cinnabar: Material) -> void:
	for side: int in [-1, 1]:
		var x: float = 1.13 * side
		_add_visual_box("VermilionPillar%d" % side, Vector3(x, 1.49, -2.91), Vector3(0.15, 2.95, 0.15), cinnabar, true, parent)
		_add_visual_box("PillarCapital%d" % side, Vector3(x, 2.83, -2.88), Vector3(0.32, 0.15, 0.18), lacquer, true, parent)
	var scroll: Node3D = Node3D.new()
	scroll.name = "ShanhaijingLandscapeScroll"
	scroll.position = Vector3(0.0, 1.75, -2.89)
	parent.add_child(scroll)
	_add_visual_box("SilkMount", Vector3.ZERO, Vector3(1.15, 1.84, 0.024), _make_matte_mat(Color("#B7A17C")), true, scroll)
	_add_visual_box("RicePaper", Vector3(0.0, 0.02, 0.015), Vector3(0.96, 1.54, 0.008), _make_matte_mat(Color("#EFE0B7")), false, scroll)
	_add_sphere("SunDisc", Vector3(0.24, 0.44, 0.026), Vector3(0.10, 0.10, 0.004), _make_matte_mat(Color("#C88362")), false, scroll)
	_add_landscape_layer(scroll, "DistantPeaks", 0.025, 0.48, -0.74, PackedFloat32Array([0.04, 0.23, 0.18, 0.53, 0.44, 0.21, 0.33, 0.11, 0.22, 0.02]), Color("#8BAAA2"))
	_add_landscape_layer(scroll, "JadeMountains", 0.029, 0.48, -0.74, PackedFloat32Array([0.09, 0.46, 0.27, 0.20, -0.05, -0.14, 0.07, 0.24, 0.09, 0.05]), Color("#547F6D"))
	_add_landscape_layer(scroll, "InkFoothills", 0.033, 0.48, -0.74, PackedFloat32Array([-0.33, -0.13, -0.21, -0.47, -0.58, -0.53, -0.45, -0.24, -0.33, -0.12]), Color("#385D54"))
	_add_visual_box("RedSeal", Vector3(0.35, -0.56, 0.038), Vector3(0.079, 0.092, 0.006), cinnabar, false, scroll)
	for y: float in [-0.89, 0.89]:
		_add_cylinder("ScrollRoller", Vector3(0.0, y, 0.027), 0.035, 0.035, 1.24, lacquer, true, Vector3(0.0, 0.0, PI * 0.5), scroll)


func _add_landscape_layer(parent: Node3D, layer_name: String, depth: float, half_width: float,
		base: float, peaks: PackedFloat32Array, color: Color) -> void:
	var mesh: SurfaceTool = SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(peaks.size() - 1):
		var left: float = lerpf(-half_width, half_width, float(i) / (peaks.size() - 1))
		var right: float = lerpf(-half_width, half_width, float(i + 1) / (peaks.size() - 1))
		var lo: Vector3 = Vector3(left, base, depth)
		var hi: Vector3 = Vector3(right, base, depth)
		var a: Vector3 = Vector3(left, peaks[i], depth)
		var b: Vector3 = Vector3(right, peaks[i + 1], depth)
		for point: Vector3 in [lo, a, b, lo, b, hi]:
			mesh.add_vertex(point)
	mesh.generate_normals()
	var landscape: MeshInstance3D = MeshInstance3D.new()
	landscape.name = layer_name
	landscape.mesh = mesh.commit()
	landscape.material_override = _make_matte_mat(color)
	landscape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(landscape)


func _add_fixture_board(board_name: String, pos: Vector3, size: Vector2, color: Color, parent: Node3D) -> Node3D:
	var board: Node3D = Node3D.new()
	board.name = board_name
	board.position = pos
	parent.add_child(board)
	_add_visual_box("Frame", Vector3.ZERO, Vector3(size.x, size.y, 0.068), _mat_oak_dark, true, board)
	_add_visual_box("Slate", Vector3(0.0, 0.0, 0.032), Vector3(size.x - 0.095, size.y - 0.095, 0.014), _make_matte_mat(color, 0.93), false, board)
	return board


func _add_fixture_flag(flag_name: String, pos: Vector3, size: Vector2, mat: Material, parent: Node3D) -> void:
	var surface: SurfaceTool = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.add_vertex(Vector3(-size.x * 0.5, 0.0, 0.0))
	surface.add_vertex(Vector3(size.x * 0.5, 0.0, 0.0))
	surface.add_vertex(Vector3(0.0, -size.y, 0.0))
	surface.generate_normals()
	var flag: MeshInstance3D = MeshInstance3D.new()
	flag.name = flag_name
	flag.position = pos
	flag.mesh = surface.commit()
	flag.material_override = mat
	parent.add_child(flag)


func _sync_archetype_fixtures() -> void:
	for archetype: String in _archetype_fixture_groups:
		var group: Node3D = _archetype_fixture_groups[archetype]
		var active: bool = archetype == _active_archetype
		if archetype == "mirrored_suite" and _active_shell_style == "shanhaijing_oriental":
			active = false
		group.visible = active
		for node: Node in group.find_children("*", "StaticBody3D", true, false):
			var body: StaticBody3D = node as StaticBody3D
			body.collision_layer = 1 if active else 0

	# Leave the individual slot flags available to the furniture visibility sync.
	if _legacy_wall_decor != null:
		_legacy_wall_decor.visible = _active_archetype == CLASSIC_RESIDENCE and _active_shell_style == "classic_home"
	if _interior_shell != null:
		var enclosed: bool = _active_archetype != "outdoor_courtyard"
		_interior_shell.visible = enclosed
		var back_wall: Node3D = nav_region.get_node("BackWallCore") as Node3D
		back_wall.visible = enclosed
	for style: String in _shell_groups:
		var shell_group: Node3D = _shell_groups[style]
		shell_group.visible = style == _active_shell_style
		for node: Node in shell_group.find_children("*", "StaticBody3D", true, false):
			(node as StaticBody3D).collision_layer = 1 if shell_group.visible else 0
	var home_window: bool = _active_shell_style == "classic_home"
	for detail: Node3D in _home_window_details:
		detail.visible = home_window
	var store_window: bool = _active_shell_style == "convenience_store"
	for detail: Node3D in _left_wall_details:
		detail.visible = not store_window
	sky_panel.visible = not store_window
	var home_door: bool = _active_shell_style in ["classic_home", "academy_club"]
	for detail: Node3D in _home_entrance_details:
		detail.visible = home_door
	_gamedev_pennant.visible = _active_space_id == "club_gamedev"
	_prefect_pennant.visible = _active_space_id == "club_prefect"



func _apply_archetype_rugs() -> void:
	var placements: Dictionary = ARCHETYPE_RUG_LAYOUTS.get(_active_archetype, {}).duplicate()
	placements.merge(SPACE_RUG_LAYOUTS.get(_active_space_id, {}), true)
	for zone_id: String in _zone_rug_entries:
		var entry: Dictionary = _zone_rug_entries[zone_id]
		var pos: Vector3 = entry["classic_position"]
		var rug_scale: Vector3 = entry["classic_scale"]
		if placements.has(zone_id):
			var placement: Array = placements[zone_id]
			var center: Vector2 = placement[0]
			var size: Vector2 = placement[1]
			pos = Vector3(center.x, pos.y, center.y)
			rug_scale = Vector3(size.x, 1.0, size.y)
		var outer: MeshInstance3D = entry["outer"]
		var inner: MeshInstance3D = entry["inner"]
		outer.position = pos
		inner.position = pos + Vector3(0.0, 0.001, 0.0)
		outer.scale = rug_scale
		inner.scale = rug_scale


func _build_zone_mats() -> void:
	_zone_rug_entries.clear()
	# Soft rounded / oval zone-specific woven rugs replacing the old center square mat (no colliders!)
	# 1. Bed_01 Sleep Zone: Soft Sakura-Pink Plush Oval Rug
	_add_zone_rug("BedZoneRug", Vector3(-2.05, 0.005, -1.65), Vector2(2.05, 2.15), Color("#F4D6DC"), Color("#FBECEF"), "bed")
	# 2. Desk_01 Study Zone: Misty-Blue Woven Rounded Mat
	_add_zone_rug("DeskZoneRug", Vector3(1.15, 0.005, -1.95), Vector2(1.88, 1.50), Color("#C6DDEE"), Color("#D7E8F4"), "desk")
	# 3. Fridge_01 Snack Zone: Warm Butter-Cream Kitchen Mat
	_add_zone_rug("FridgeZoneRug", Vector3(2.85, 0.005, -0.60), Vector2(1.18, 1.92), Color("#F4E4B4"), Color("#FAF0CE"), "fridge")
	# 4. Sofa_01 Sunlit Lounge Zone: Warm Oatmeal-Cream Circular Woven Rug
	_add_zone_rug("SofaZoneRug", Vector3(-2.36, 0.005, 0.82), Vector2(2.25, 2.25), Color("#E7DAC7"), Color("#F2E8D8"), "sofa")


func _add_zone_rug(
	rug_name: String,
	pos: Vector3,
	sz: Vector2,
	outer_col: Color,
	inner_col: Color,
	zone_id: String = ""
) -> void:
	var outer := MeshInstance3D.new()
	outer.name = rug_name
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.5
	cyl.height = 0.010
	cyl.radial_segments = 40
	outer.mesh = cyl
	outer.position = pos
	outer.scale = Vector3(sz.x, 1.0, sz.y)
	var outer_mat: StandardMaterial3D = _make_matte_mat(outer_col, 0.94, 0.0, 0.08)
	outer.material_override = outer_mat
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(outer)

	var inner := MeshInstance3D.new()
	inner.name = rug_name + "Inner"
	var cyl2 := CylinderMesh.new()
	cyl2.top_radius = 0.44
	cyl2.bottom_radius = 0.44
	cyl2.height = 0.011
	cyl2.radial_segments = 40
	inner.mesh = cyl2
	inner.position = pos + Vector3(0.0, 0.001, 0.0)
	inner.scale = Vector3(sz.x, 1.0, sz.y)
	var inner_mat: StandardMaterial3D = _make_matte_mat(inner_col, 0.95, 0.0, 0.08)
	inner.material_override = inner_mat
	inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inner)

	if not zone_id.is_empty():
		_zone_rug_entries[zone_id] = {
			"outer": outer,
			"inner": inner,
			"outer_mat": outer_mat,
			"inner_mat": inner_mat,
			"classic_position": pos,
			"classic_scale": outer.scale,
		}


func _spawn_furniture() -> void:
	apply_theme_preset(_FurnitureCatalog.DEFAULT_PRESET_ID, false)


func get_current_layout() -> Dictionary:
	return current_layout.duplicate(true)


func get_active_preset_id() -> String:
	return _active_preset_id


func get_active_interior_theme() -> String:
	return _active_interior_theme


func get_active_space_id() -> String:
	return _active_space_id


func get_active_layout_archetype() -> String:
	return _active_archetype


func get_active_shell_style() -> String:
	return _active_shell_style


func get_archetype_for_space(space_id: String) -> String:
	return String(SPACE_LAYOUT_ARCHETYPES.get(space_id, CLASSIC_RESIDENCE))


func apply_interior_theme(theme_id: String) -> void:
	var resolved_theme: String = theme_id
	if not INTERIOR_THEME_PALETTES.has(resolved_theme):
		push_warning("Unknown interior theme '%s', falling back to 'residential_cozy'" % theme_id)
		resolved_theme = "residential_cozy"

	_active_interior_theme = resolved_theme
	var raw_palette: Variant = INTERIOR_THEME_PALETTES.get(resolved_theme, null)
	if not (raw_palette is Dictionary):
		return
	var palette: Dictionary = raw_palette as Dictionary

	if _mat_wall_upper != null:
		_mat_wall_upper.albedo_color = palette["wall_upper"] as Color
	if _mat_wainscot != null:
		_mat_wainscot.albedo_color = palette["wainscot"] as Color
	if _mat_batten != null:
		_mat_batten.albedo_color = palette["batten"] as Color
	if _mat_oak != null:
		_mat_oak.albedo_color = palette["oak"] as Color
	if _mat_oak_dark != null:
		_mat_oak_dark.albedo_color = palette["oak_dark"] as Color
	if _mat_curtain != null:
		_mat_curtain.albedo_color = palette["curtain"] as Color
	if _mat_door_leaf != null:
		_mat_door_leaf.albedo_color = palette["door_leaf"] as Color
	if _mat_door_panel != null:
		_mat_door_panel.albedo_color = palette["door_panel"] as Color

	if _floor_mat != null:
		var floor_type: String = String(palette.get("floor_type", "wood"))
		if floor_type == "tile":
			if _floor_tile_tex == null:
				_floor_tile_tex = _create_ceramic_tile_texture_512()
			_floor_mat.albedo_texture = _floor_tile_tex
			_floor_mat.uv1_scale = Vector3(ROOM_W / 1.6, ROOM_D / 1.6, 1.0)
		else:
			if _floor_maple_tex == null:
				_floor_maple_tex = _create_maple_plank_texture_1024()
			_floor_mat.albedo_texture = _floor_maple_tex
			_floor_mat.uv1_scale = Vector3(ROOM_W / 2.0, ROOM_D / 2.0, 1.0)
		_floor_mat.albedo_color = palette["floor_tint"] as Color
		_floor_mat.roughness = float(palette.get("floor_roughness", 0.80))

	var raw_rugs: Variant = palette.get("rugs", null)
	if raw_rugs is Dictionary:
		var rugs: Dictionary = raw_rugs as Dictionary
		for zone_id: String in ["bed", "desk", "fridge", "sofa"]:
			var raw_entry: Variant = _zone_rug_entries.get(zone_id, null)
			var raw_pair: Variant = rugs.get(zone_id, null)
			if raw_entry is Dictionary and raw_pair is Array and (raw_pair as Array).size() >= 2:
				var entry: Dictionary = raw_entry as Dictionary
				var pair: Array = raw_pair as Array
				var outer_mat_var: Variant = entry.get("outer_mat", null)
				if outer_mat_var is StandardMaterial3D:
					(outer_mat_var as StandardMaterial3D).albedo_color = pair[0] as Color
				var inner_mat_var: Variant = entry.get("inner_mat", null)
				if inner_mat_var is StandardMaterial3D:
					(inner_mat_var as StandardMaterial3D).albedo_color = pair[1] as Color


func apply_space_profile(space_id: String, layout_override: Dictionary = {}, rebake: bool = true) -> Dictionary:
	var resolved_space_id: String = space_id
	var space: Dictionary = _WorldCatalog.get_space(resolved_space_id)
	if space.is_empty():
		push_warning("Unknown space_id '%s', falling back to 'room_ako'" % space_id)
		resolved_space_id = "room_ako"
		space = _WorldCatalog.get_space(resolved_space_id)

	_active_space_id = resolved_space_id
	_active_space_kind = String(space.get("space_kind", "residence"))
	_active_archetype = get_archetype_for_space(resolved_space_id)
	_active_shell_style = SPACE_SHELL_OVERRIDES.get(resolved_space_id, "classic_home")
	apply_interior_theme(String(space.get("interior_theme", "residential_cozy")))
	_sync_archetype_fixtures()
	_apply_archetype_rugs()

	var merged_layout: Dictionary = {}
	var raw_default: Variant = space.get("default_layout", {})
	if raw_default is Dictionary:
		merged_layout = (raw_default as Dictionary).duplicate(true)
	for zone_id: String in _FurnitureCatalog.ZONE_IDS:
		if layout_override.has(zone_id):
			var candidate_item: String = String(layout_override[zone_id])
			if not _FurnitureCatalog.get_item_spec(zone_id, candidate_item).is_empty():
				merged_layout[zone_id] = candidate_item

	return apply_layout(merged_layout, rebake)


func set_room_active(active: bool) -> void:
	visible = active
	if nav_region != null and is_instance_valid(nav_region):
		nav_region.enabled = active
	var room_lights: Array[Light3D] = [
		sun_light,
		ceiling_bounce,
		right_fill,
		bedside_lamp_light,
		desk_lamp_light,
	]
	for light_node: Light3D in room_lights:
		if light_node != null and is_instance_valid(light_node):
			light_node.visible = active


func _sync_zone_decor_visibility() -> void:
	for zone_id: String in ["bed", "desk", "fridge", "sofa"]:
		var has_item: bool = String(current_layout.get(zone_id, "none")) != "none"
		var raw_entry: Variant = _zone_rug_entries.get(zone_id, null)
		if raw_entry is Dictionary:
			var entry: Dictionary = raw_entry as Dictionary
			var outer_var: Variant = entry.get("outer", null)
			if outer_var is Node3D and is_instance_valid(outer_var):
				(outer_var as Node3D).visible = has_item
			var inner_var: Variant = entry.get("inner", null)
			if inner_var is Node3D and is_instance_valid(inner_var):
				(inner_var as Node3D).visible = has_item

	var home_decor: bool = _active_shell_style == "classic_home" and _active_space_kind != "outdoor"
	var show_bed_props: bool = home_decor and String(current_layout.get("bed", "none")) != "none"
	for prop: Node3D in _bed_wall_props:
		if prop != null and is_instance_valid(prop):
			prop.visible = show_bed_props

	var show_desk_props: bool = home_decor and String(current_layout.get("desk", "none")) != "none"
	for prop: Node3D in _desk_wall_props:
		if prop != null and is_instance_valid(prop):
			prop.visible = show_desk_props

	for prop: Node3D in _residential_wall_props:
		if prop != null and is_instance_valid(prop):
			prop.visible = home_decor


func apply_theme_preset(preset_id: String, rebake: bool = true) -> Dictionary:
	var preset_layout: Dictionary = _FurnitureCatalog.get_preset_layout(preset_id)
	if preset_layout.is_empty():
		push_warning("Unknown furniture theme preset: %s" % preset_id)
		return bake_navigation() if rebake else {}
	var bake_info: Dictionary = apply_layout(preset_layout, rebake)
	_active_preset_id = preset_id
	return bake_info


func apply_layout(layout: Dictionary, rebake: bool = true) -> Dictionary:
	for zone_id: String in _FurnitureCatalog.ZONE_IDS:
		if layout.has(zone_id):
			var target_item: String = String(layout[zone_id])
			set_zone_item(zone_id, target_item, false)
	_active_preset_id = _detect_matching_preset_id()
	if rebake:
		return bake_navigation()
	return {}


func set_zone_item(zone_id: String, item_id: String, rebake: bool = true) -> Dictionary:
	if not _FurnitureCatalog.ZONE_IDS.has(zone_id):
		push_error("Invalid furniture zone_id: %s" % zone_id)
		return {}

	var spec: Dictionary = _FurnitureCatalog.get_item_spec(zone_id, item_id)
	if spec.is_empty():
		push_error("Unknown furniture item_id '%s' for zone '%s'" % [item_id, zone_id])
		return {}

	_remove_zone_furniture(zone_id)
	current_layout[zone_id] = item_id

	if item_id != "none":
		var fid: String = String(spec.get("furniture_id", ""))
		var display_name: String = String(spec.get("display_name", fid))
		var glb_path: String = String(spec.get("glb_path", ""))
		var raw_actions: Variant = spec.get("actions", PackedStringArray())
		var actions: PackedStringArray = (
			raw_actions as PackedStringArray
			if raw_actions is PackedStringArray
			else PackedStringArray()
		)
		var pos: Vector3 = spec.get("pos", Vector3.ZERO) as Vector3
		var rot_y: float = float(spec.get("rot_y", 0.0))
		var placements: Dictionary = ARCHETYPE_ZONE_TRANSFORMS.get(_active_archetype, {})
		var placement: Dictionary = placements.get(item_id, placements.get(zone_id, {}))
		var room_placements: Dictionary = SPACE_ITEM_TRANSFORMS.get(_active_space_id, {})
		if room_placements.has(item_id):
			var room_pose: Vector3 = room_placements[item_id]
			pos = Vector3(room_pose.x, pos.y, room_pose.z)
			rot_y = room_pose.y
		elif not placement.is_empty():
			pos = placement["pos"]
			rot_y = placement["rot_y"]
		var raw_colliders: Variant = spec.get("colliders", [])
		var colliders: Array = raw_colliders as Array if raw_colliders is Array else []
		var interact_local: Vector3 = spec.get("interact_local", Vector3.ZERO) as Vector3
		var anchor_local: Vector3 = spec.get("action_anchor_local", Vector3.ZERO) as Vector3
		var yaw_deg: float = float(spec.get("action_facing_yaw_deg", 0.0))
		var pose: String = String(spec.get("interaction_pose", "stand"))

		var item: InteractableFurniture = FixedSeatFurniture.new() if FIXED_SEAT_MESHES.has(item_id) else InteractableFurniture.new()
		item.position = pos
		item.rotation_degrees = Vector3(0.0, rot_y, 0.0)
		var ok: bool = item.setup(
			fid,
			display_name,
			glb_path,
			actions,
			colliders,
			interact_local,
			anchor_local,
			yaw_deg,
			pose
		)
		if ok:
			if item is FixedSeatFurniture:
				(item as FixedSeatFurniture).bind_seats(FIXED_SEAT_MESHES[item_id])
			var raw_scale: Variant = spec.get("model_scale", Vector3.ONE)
			if raw_scale is Vector3 and item.model_root != null:
				var mscale: Vector3 = raw_scale as Vector3
				if not mscale.is_equal_approx(Vector3.ONE):
					item.model_root.scale = mscale

			if nav_region != null:
				nav_region.add_child(item)
			else:
				add_child(item)

			var shared_slots: Array[Dictionary] = []
			for slot: Dictionary in spec.get("extra_slots", []):
				if slot.has("target_id"):
					_register_slot_target(zone_id, item, slot)
				else:
					shared_slots.append(slot)
			if not shared_slots.is_empty():
				item.configure_extra_slots(shared_slots)

			furniture_map[fid] = item
			_zone_furniture_nodes[zone_id] = item
			_zone_furniture_ids[zone_id] = fid
		else:
			item.free()

	_cache_practical_emissive_materials()
	_sync_zone_decor_visibility()
	_active_preset_id = _detect_matching_preset_id()
	if rebake:
		return bake_navigation()
	return {}


func _register_slot_target(zone_id: String, item: InteractableFurniture, slot: Dictionary) -> void:
	# The yoga mat has an independent occupant and action, sharing the desk GLB.
	var target: InteractableFurniture = InteractableFurniture.new()
	target.furniture_id = slot["target_id"]
	target.name = target.furniture_id
	target.display_name = "瑜伽拉伸区"
	var action: String = slot["action"]
	target.supported_actions = PackedStringArray([action])
	target.interaction_pose = action
	target.position = slot["action_anchor_local"]
	item.supported_actions.remove_at(item.supported_actions.find(action))
	target.interact_point = Marker3D.new()
	target.interact_point.name = "InteractPoint"
	var approach: Vector3 = slot["interact_local"]
	target.interact_point.position = approach - target.position
	target.add_child(target.interact_point)
	target.action_anchor = Marker3D.new()
	target.action_anchor.name = "ActionAnchor"
	target.add_child(target.action_anchor)
	# InteractableFurniture computes action yaw from its local rotation.
	target.action_facing_yaw_deg = float(slot["action_facing_yaw_deg"]) + item.rotation_degrees.y
	target.configure_extra_slots([])
	item.add_child(target)
	furniture_map[target.furniture_id] = target
	_zone_slot_targets[zone_id] = target.furniture_id


func _remove_zone_furniture(zone_id: String) -> void:
	var old_raw: Variant = _zone_furniture_nodes.get(zone_id, null)
	var old_fid: String = String(_zone_furniture_ids.get(zone_id, ""))
	_zone_furniture_nodes.erase(zone_id)
	_zone_furniture_ids.erase(zone_id)
	if _zone_slot_targets.has(zone_id):
		furniture_map.erase(_zone_slot_targets[zone_id])
		_zone_slot_targets.erase(zone_id)

	var old_node: InteractableFurniture = old_raw as InteractableFurniture if old_raw is InteractableFurniture else null
	if not old_fid.is_empty() and furniture_map.has(old_fid):
		var mapped: Variant = furniture_map[old_fid]
		if old_node == null or mapped == old_node:
			furniture_map.erase(old_fid)
			# A custom layout can select the same target in two different zones.
			for other_zone: String in _FurnitureCatalog.ZONE_IDS:
				if _zone_furniture_ids.get(other_zone) == old_fid:
					furniture_map[old_fid] = _zone_furniture_nodes[other_zone]

	if old_node != null and is_instance_valid(old_node):
		var parent_node: Node = old_node.get_parent()
		if parent_node != null:
			parent_node.remove_child(old_node)
		# Synchronous free() ensures removed StaticBody3D colliders are immediately gone before bake_navigation().
		old_node.free()


func _detect_matching_preset_id() -> String:
	var presets: Array[Dictionary] = _FurnitureCatalog.get_theme_presets()
	for preset: Dictionary in presets:
		var raw_layout: Variant = preset.get("layout", {})
		if not (raw_layout is Dictionary):
			continue
		var layout: Dictionary = raw_layout as Dictionary
		var all_match: bool = true
		for zone_id: String in _FurnitureCatalog.ZONE_IDS:
			if String(current_layout.get(zone_id, "none")) != String(layout.get(zone_id, "none")):
				all_match = false
				break
		if all_match:
			return String(preset.get("preset_id", "custom"))
	return "custom"


func build_active_space_whitelist() -> Dictionary:
	var whitelist: Dictionary = {}
	for key: Variant in furniture_map:
		var fid: String = String(key)
		var furn: InteractableFurniture = furniture_map[key] as InteractableFurniture
		if furn == null or not is_instance_valid(furn):
			continue
		var acts: Array = []
		for act: String in furn.supported_actions:
			acts.append(act)
		whitelist[fid] = acts
	whitelist["Window_01"] = ["window_gaze"]
	whitelist["Room"] = ["wander"]
	return whitelist


func _cache_practical_emissive_materials() -> void:
	_bed_lamp_shade_mat = _duplicate_furniture_emissive_mat(get_furniture("Bed_01"), "BedLampShade")
	var desk_furn: InteractableFurniture = get_furniture("Desk_01")
	_desk_lamp_bulb_mat = _duplicate_furniture_emissive_mat(desk_furn, "LampBulb")
	_monitor_display_mat = _duplicate_furniture_emissive_mat(desk_furn, "MonDisplay")
	if bedside_lamp_light == null:
		return
	# Transformed furniture (mirrored rooms, custom layouts) owns the light position.
	# Reuse vacant slots for visible pendants, never leave a light at the old desk.
	_pendant_glass.clear()
	var fixtures: Array[Node] = []
	if _shell_groups.has(_active_shell_style):
		var source := "StripDiffuser*" if _active_shell_style == "convenience_store" else "WarmDiffuser"
		fixtures = _shell_groups[_active_shell_style].find_children(source, "MeshInstance3D", true, false)
	_practical_gains.x = _align_fixture(bedside_lamp_light, get_furniture("Bed_01"), "BedLampShade", fixtures)
	_practical_gains.y = _align_fixture(desk_lamp_light, desk_furn, "LampBulb", fixtures)
	update_time_of_day(_last_hour)


func _align_fixture(light: OmniLight3D, item: InteractableFurniture, part: String, pendants: Array[Node]) -> float:
	var fixture: MeshInstance3D
	var gain := 1.0
	if item != null and item.model_root != null and _active_shell_style != "convenience_store":
		fixture = item.model_root.find_child(part, true, false) as MeshInstance3D
	if fixture == null and not pendants.is_empty():
		fixture = pendants.pop_front() as MeshInstance3D
		_pendant_glass.append(fixture.get_active_material(0) as StandardMaterial3D)
		gain = 0.87
	if fixture == null:
		return 0.0
	var center := fixture.get_aabb().get_center()
	var cursor: Node = fixture
	while cursor != self and cursor != null:
		if cursor is Node3D:
			center = (cursor as Node3D).transform * center
		cursor = cursor.get_parent()
	light.position = center
	return gain


func _duplicate_furniture_emissive_mat(furn: InteractableFurniture, mesh_name: String) -> StandardMaterial3D:
	if furn == null or furn.model_root == null:
		return null
	var target_node: Node = furn.model_root.find_child(mesh_name, true, false)
	if not (target_node is MeshInstance3D):
		return null
	var mi: MeshInstance3D = target_node as MeshInstance3D
	var src_mat: Material = mi.get_active_material(0)
	if not (src_mat is StandardMaterial3D):
		return null
	var dup_mat: StandardMaterial3D = (src_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
	dup_mat.emission_enabled = true
	mi.set_surface_override_material(0, dup_mat)
	return dup_mat


## An interior reuses one region RID across different rooms. An updated
## map can still reference the last floor until the region has caught up.
func navigation_matches_room(map: RID) -> bool:
	if not is_instance_valid(nav_region) or not nav_region.enabled or not map.is_valid():
		return false
	var region := nav_region.get_rid()
	var revision := NavigationServer3D.region_get_iteration_id(region)
	if revision == 0 or revision == _previous_room_iteration:
		return false
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return false
	var probes: Array[Vector3] = [Vector3(0.05, 0, 0.55)]
	for piece: InteractableFurniture in furniture_map.values():
		if not is_instance_valid(piece):
			continue
		for i in piece.get_slot_count():
			probes.append(piece.get_interact_global_position_for_slot(i))
	for probe in probes:
		if NavigationServer3D.map_get_closest_point_owner(map, probe) != region:
			return false
		var current := NavigationServer3D.region_get_closest_point(region, probe)
		var exposed := NavigationServer3D.map_get_closest_point(map, probe)
		if absf(current.distance_to(probe) - exposed.distance_to(probe)) > 0.001:
			return false
	return true


func bake_navigation() -> Dictionary:
	_previous_room_iteration = NavigationServer3D.region_get_iteration_id(nav_region.get_rid())
	nav_region.bake_navigation_mesh(false)
	var nm: NavigationMesh = nav_region.navigation_mesh
	if nm != null and nav_region.is_inside_tree():
		NavigationServer3D.region_set_navigation_mesh(nav_region.get_rid(), nm)
	var vert_count: int = nm.get_vertices().size() if nm != null else 0
	var poly_count: int = nm.get_polygon_count() if nm != null else 0
	return {
		"vertices": vert_count,
		"polygons": poly_count,
	}


func get_furniture(furniture_id: String) -> InteractableFurniture:
	return furniture_map.get(furniture_id, null)


func get_camera_framing_preset() -> Dictionary:
	return {
		"room_id": "ako_room_01",
		"room_name": "亚子的小屋",
		"anchor": Vector3(0.0, 1.24, 0.12),
		"fov": 33.5,
		"yaw_deg": 0.0,
		"pitch_deg": -19.5,
		"distance": 10.65,
		"min_distance": 4.4,
		"max_distance": 10.65,
	}


func clear_all_highlights() -> void:
	for key: Variant in furniture_map:
		var item: InteractableFurniture = furniture_map[key] as InteractableFurniture
		if item != null:
			item.set_targeted(false)


func clear_all_hover_highlights() -> void:
	for key: Variant in furniture_map:
		var item: InteractableFurniture = furniture_map[key] as InteractableFurniture
		if item != null:
			item.set_hovered(false)


func find_furniture_near_world_pos(world_pos: Vector3, max_radius: float = 1.15, require_free_slot: bool = false) -> InteractableFurniture:
	var best_item: InteractableFurniture = null
	var best_dist: float = max_radius
	var query_xz: Vector2 = Vector2(world_pos.x, world_pos.z)

	for key: Variant in furniture_map:
		var item: InteractableFurniture = furniture_map[key] as InteractableFurniture
		if not is_instance_valid(item) or (require_free_slot and (not item.has_free_slot() or item.supported_actions.is_empty())):
			continue
		var center_pos: Vector3 = item.global_position if item.is_inside_tree() else item.position
		var min_dist: float = query_xz.distance_to(Vector2(center_pos.x, center_pos.z))
		var slot_count: int = item.get_slot_count()
		for slot_idx: int in range(slot_count):
			var anchor_pos: Vector3 = item.get_action_anchor_global_position_for_slot(slot_idx)
			var d_anchor: float = query_xz.distance_to(Vector2(anchor_pos.x, anchor_pos.z))
			if d_anchor < min_dist:
				min_dist = d_anchor
		if min_dist <= best_dist:
			best_dist = min_dist
			best_item = item

	return best_item


func clamp_drag_floor_point(point: Vector3, body_radius: float) -> Vector3:
	var local: Vector3 = to_local(point)
	var margin: float = body_radius + 0.07
	local.x = clampf(local.x, -HALF_W + margin, HALF_W - margin)
	local.z = clampf(local.z, -HALF_D + margin, HALF_D - margin)
	local.y = 0.0
	return to_global(local)


func get_window_gaze_slot() -> Dictionary:
	var face_pos: Vector3 = Vector3(-3.9, 1.45, 0.45)
	var yaw_rad: float = deg_to_rad(-90.0)
	var candidates: Array[Vector3] = [
		Vector3(-1.55, 0.0, 0.45),
		Vector3(-1.50, 0.0, 0.55),
		Vector3(-2.15, 0.0, 1.32),
		Vector3(-1.40, 0.0, 0.45),
	]
	var resolved_pos: Vector3 = candidates[0]

	if is_inside_tree():
		var world_3d: World3D = get_world_3d()
		if world_3d != null:
			var nav_map: RID = world_3d.navigation_map
			if nav_map.is_valid() and NavigationServer3D.map_get_iteration_id(nav_map) > 0:
				var best_err: float = INF
				for cand: Vector3 in candidates:
					var snapped: Vector3 = NavigationServer3D.map_get_closest_point(nav_map, cand)
					var err: float = snapped.distance_to(cand)
					if err < 0.35:
						resolved_pos = Vector3(snapped.x, 0.0, snapped.z)
						best_err = err
						break
					if err < best_err:
						best_err = err
						resolved_pos = Vector3(snapped.x, 0.0, snapped.z)

	return {
		"pos": resolved_pos,
		"face_pos": face_pos,
		"yaw_rad": yaw_rad,
	}


func get_random_walkable_point(nav_map: RID) -> Vector3:
	for _i in range(14):
		var candidate := Vector3(randf_range(-1.4, 2.1), 0.0, randf_range(-0.9, 2.0))
		var closest := NavigationServer3D.map_get_closest_point(nav_map, candidate)
		if closest.distance_to(candidate) < 0.45:
			return closest
	return Vector3(0.05, 0.0, 0.65)


# ---------------------------------------------------------------------------
# Geometry & Procedural Texture Helpers
# ---------------------------------------------------------------------------
func _add_nav_wall(wall_name: String, pos: Vector3, sz: Vector3, mat: Material) -> void:
	var sb := StaticBody3D.new()
	sb.name = wall_name
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = sz
	cs.shape = box
	cs.position = pos
	sb.add_child(cs)

	var mi := MeshInstance3D.new()
	mi.name = wall_name + "Mesh"
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	sb.add_child(mi)

	nav_region.add_child(sb)


func _add_nav_collider_only(col_name: String, pos: Vector3, sz: Vector3, parent: Node3D = null) -> void:
	var sb := StaticBody3D.new()
	sb.name = col_name
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = sz
	cs.shape = box
	cs.position = pos
	sb.add_child(cs)
	(parent if parent != null else nav_region).add_child(sb)


func _add_visual_box(box_name: String, pos: Vector3, sz: Vector3, mat: Material, cast_shadow: bool = true, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = box_name
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if cast_shadow
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	(parent if parent != null else self).add_child(mi)
	return mi


func _add_cylinder(
	cyl_name: String,
	pos: Vector3,
	r_bottom: float,
	r_top: float,
	h: float,
	mat: Material,
	cast_shadow: bool = true,
	rot_rad: Vector3 = Vector3.ZERO,
	parent: Node3D = null
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = cyl_name
	var cm := CylinderMesh.new()
	cm.bottom_radius = r_bottom
	cm.top_radius = r_top
	cm.height = h
	cm.radial_segments = 24
	mi.mesh = cm
	mi.position = pos
	mi.rotation = rot_rad
	mi.material_override = mat
	mi.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if cast_shadow
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	(parent if parent != null else self).add_child(mi)
	return mi


func _add_sphere(sph_name: String, pos: Vector3, radii: Vector3, mat: Material, cast_shadow: bool = true, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = sph_name
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 20
	sm.rings = 10
	mi.mesh = sm
	mi.position = pos
	mi.scale = radii
	mi.material_override = mat
	mi.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if cast_shadow
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	(parent if parent != null else self).add_child(mi)
	return mi


func _make_matte_mat(
	color: Color,
	roughness: float = 0.86,
	metallic: float = 0.0,
	spec: float = 0.20
) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	m.metallic_specular = spec
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	m.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	return m


func _create_maple_plank_texture_1024() -> ImageTexture:
	# 1024x1024 crisp staggered narrow-plank light maple floor (~0.143m wide per plank)
	# Warm wood tone range #E7D4BC ~ #DEC7AA with delicate grain and subtle soft seams
	var tex_size := 1024
	var bytes := PackedByteArray()
	bytes.resize(tex_size * tex_size * 4)

	var col_hi := Color("#E7D4BC")
	var col_lo := Color("#DEC7AA")
	var seam_r := int(round(Color("#C9B093").r * 255.0))
	var seam_g := int(round(Color("#C9B093").g * 255.0))
	var seam_b := int(round(Color("#C9B093").b * 255.0))

	var num_rows := 14  # 14 horizontal planks per 2.0m tile (~0.143m plank width)
	var row_h := float(tex_size) / float(num_rows)
	var plank_len := 512

	# Precompute subtle horizontal grain wave per x column for fast inner loop
	var x_wave := PackedFloat32Array()
	x_wave.resize(tex_size)
	for x in range(tex_size):
		x_wave[x] = sin(float(x) * 0.018) * 1.8

	var ptr := 0
	for y in range(tex_size):
		var row_idx := mini(int(float(y) / row_h), num_rows - 1)
		var local_y := float(y) - float(row_idx) * row_h
		var is_h_seam: bool = (local_y < 1.5 or local_y > row_h - 1.0)
		var stagger := (row_idx * 373 + 117) % tex_size
		var y_grain := sin(float(y) * 0.62 + float(row_idx) * 2.1) * 3.2 + sin(float(y) * 1.75) * 1.4

		# Precompute the 2 plank tones on this row
		var h0 := fposmod(sin(float(row_idx * 47)) * 43758.5453, 1.0)
		var h1 := fposmod(sin(float(row_idx * 47 + 131)) * 43758.5453, 1.0)
		var c0 := col_lo.lerp(col_hi, h0)
		var c1 := col_lo.lerp(col_hi, h1)
		var r0 := int(c0.r * 255.0)
		var g0 := int(c0.g * 255.0)
		var b0 := int(c0.b * 255.0)
		var r1 := int(c1.r * 255.0)
		var g1 := int(c1.g * 255.0)
		var b1 := int(c1.b * 255.0)

		if is_h_seam:
			for _x in range(tex_size):
				bytes[ptr] = seam_r
				bytes[ptr + 1] = seam_g
				bytes[ptr + 2] = seam_b
				bytes[ptr + 3] = 255
				ptr += 4
			continue

		for x in range(tex_size):
			var shifted_x := (x + stagger) & 1023
			var local_x := shifted_x & 511
			if local_x < 2:
				bytes[ptr] = seam_r
				bytes[ptr + 1] = seam_g
				bytes[ptr + 2] = seam_b
				bytes[ptr + 3] = 255
				ptr += 4
				continue

			var delta := int(y_grain + x_wave[x])
			if shifted_x < plank_len:
				bytes[ptr] = clampi(r0 + delta, 0, 255)
				bytes[ptr + 1] = clampi(g0 + delta, 0, 255)
				bytes[ptr + 2] = clampi(b0 + delta, 0, 255)
			else:
				bytes[ptr] = clampi(r1 + delta, 0, 255)
				bytes[ptr + 1] = clampi(g1 + delta, 0, 255)
				bytes[ptr + 2] = clampi(b1 + delta, 0, 255)
			bytes[ptr + 3] = 255
			ptr += 4

	var img := Image.create_from_data(tex_size, tex_size, false, Image.FORMAT_RGBA8, bytes)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _create_ceramic_tile_texture_512() -> ImageTexture:
	# 512x512 soft ceramic / courtyard stone square tiles (4x4 tiles per 1.6m repeat => 0.40m tile)
	# Neutral luminous off-white tones designed to be cleanly tinted via StandardMaterial3D.albedo_color
	var tex_size: int = 512
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(tex_size * tex_size * 4)

	var tile_count: int = 4
	var tile_px: int = tex_size / tile_count  # 128
	var grout_r: int = 204
	var grout_g: int = 208
	var grout_b: int = 212

	var ptr: int = 0
	for y: int in range(tex_size):
		var ty: int = y / tile_px
		var ly: int = y % tile_px
		var y_grout: bool = (ly < 2 or ly >= tile_px - 2)
		var y_bevel: bool = (ly == 2 or ly == tile_px - 3)
		for x: int in range(tex_size):
			var tx: int = x / tile_px
			var lx: int = x % tile_px
			var x_grout: bool = (lx < 2 or lx >= tile_px - 2)
			if x_grout or y_grout:
				bytes[ptr] = grout_r
				bytes[ptr + 1] = grout_g
				bytes[ptr + 2] = grout_b
				bytes[ptr + 3] = 255
				ptr += 4
				continue

			var checker: int = (tx + ty) & 1
			var base_v: int = 244 if checker == 0 else 237
			var x_bevel: bool = (lx == 2 or lx == tile_px - 3)
			if x_bevel or y_bevel:
				base_v += 4
			var micro: int = int(sin(float(x) * 0.11 + float(tx) * 1.7) * 1.5 + cos(float(y) * 0.13 + float(ty) * 2.3) * 1.5)
			var v: int = clampi(base_v + micro, 0, 255)
			bytes[ptr] = v
			bytes[ptr + 1] = v
			bytes[ptr + 2] = clampi(v + 2, 0, 255)
			bytes[ptr + 3] = 255
			ptr += 4

	var img: Image = Image.create_from_data(tex_size, tex_size, false, Image.FORMAT_RGBA8, bytes)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _create_sky_shader_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec3 sky_top_color : source_color = vec3(0.35, 0.66, 0.96);
uniform vec3 sky_mid_color : source_color = vec3(0.68, 0.88, 1.0);
uniform vec3 sky_horizon_color : source_color = vec3(1.0, 0.96, 0.87);
uniform vec2 celestial_dir_uv = vec2(0.70, 0.28);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.80);
uniform float sun_intensity = 1.1;
uniform float moon_intensity = 0.0;
uniform float star_intensity = 0.0;
uniform vec3 cloud_color : source_color = vec3(1.0, 1.0, 1.0);
uniform float cloud_alpha = 0.44;
uniform float time_sec = 0.0;
uniform float overcast_factor = 0.0;
uniform float rain_intensity = 0.0;
uniform float sakura_intensity = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float star_layer(vec2 uv, vec2 grid, float t, float threshold, float size_scale) {
	vec2 gv = uv * grid;
	vec2 id = floor(gv);
	vec2 f = fract(gv);
	float h = hash21(id);
	if (h < threshold) {
		return 0.0;
	}
	float hx = hash21(id + vec2(17.3, 9.1));
	float hy = hash21(id + vec2(31.7, 53.2));
	vec2 star_pos = vec2(0.22 + hx * 0.56, 0.22 + hy * 0.56);
	vec2 d = (f - star_pos) * vec2(1.228 * (grid.y / grid.x), 1.0);
	float dist = length(d);
	float r = size_scale * (0.65 + 0.55 * fract(h * 19.7));
	float core = 1.0 - smoothstep(r * 0.12, r, dist);
	float halo = exp(-dist * (10.0 / max(size_scale, 0.01))) * 0.35;
	float twinkle = 0.55 + 0.45 * sin(t * (1.7 + hx * 2.5) + hy * 6.28318);
	return (core + halo) * twinkle;
}

float rain_layer(vec2 uv, vec2 grid, float t, float speed, float slant, float density, float thickness) {
	vec2 p = uv;
	p.x += p.y * slant;
	p.y -= t * speed;
	vec2 gv = p * grid;
	vec2 id = floor(gv);
	vec2 f = fract(gv);
	float h = hash21(id);
	if (h < density) {
		return 0.0;
	}
	float x_off = 0.20 + hash21(id + vec2(11.7, 23.1)) * 0.60;
	float dx = abs(f.x - x_off);
	float streak_x = 1.0 - smoothstep(thickness * 0.25, thickness, dx);
	float y_start = 0.08 + hash21(id + vec2(41.3, 7.9)) * 0.25;
	float y_end = min(0.95, y_start + 0.42 + hash21(id + vec2(5.2, 61.4)) * 0.30);
	float streak_y = smoothstep(y_start, y_start + 0.14, f.y) * (1.0 - smoothstep(y_end - 0.10, y_end, f.y));
	float bright = 0.55 + 0.45 * fract(h * 13.7);
	return streak_x * streak_y * bright;
}

float sakura_layer(vec2 uv, vec2 grid, float t, float fall_speed, float drift_speed, float density, float size_scale) {
	vec2 p = uv;
	p.x -= t * drift_speed + sin(p.y * 5.0 + t * 1.4) * 0.035;
	p.y -= t * fall_speed;
	vec2 gv = p * grid;
	vec2 id = floor(gv);
	vec2 f = fract(gv);
	float h = hash21(id);
	if (h < density) {
		return 0.0;
	}
	float hx = hash21(id + vec2(19.3, 7.1));
	float hy = hash21(id + vec2(37.7, 51.9));
	vec2 center = vec2(0.24 + hx * 0.52, 0.24 + hy * 0.52);
	vec2 d = (f - center) * vec2(1.228 * (grid.y / grid.x), 1.0);
	float ang = t * (1.4 + hx * 2.2) + hy * 6.28318;
	float ca = cos(ang);
	float sa = sin(ang);
	vec2 rd = vec2(ca * d.x - sa * d.y, sa * d.x + ca * d.y);
	float petal_d = length(vec2(rd.x * 1.15, rd.y * 1.85));
	float r = size_scale * (0.72 + 0.48 * fract(h * 17.3));
	return 1.0 - smoothstep(r * 0.55, r, petal_d);
}

void fragment() {
	vec2 uv = UV;
	float y = clamp(uv.y, 0.0, 1.0);
	vec2 aspect = vec2(1.228, 1.0);

	// 1. 3-stop smooth sky gradient (top -> mid -> horizon)
	vec3 sky = mix(sky_top_color, sky_mid_color, smoothstep(0.0, 0.58, y));
	sky = mix(sky, sky_horizon_color, smoothstep(0.42, 1.0, y));

	// 2. Aspect-corrected distance to sun / moon center on the 1.94 x 1.58 window quad
	vec2 d_cel = (uv - celestial_dir_uv) * aspect;
	float dist_cel = length(d_cel);

	// 3. Warm daytime sun / golden sunset halo + low-horizon tangerine melt
	if (sun_intensity > 0.001) {
		float sun_vis = sun_intensity * (1.0 - overcast_factor * 0.72);
		float sun_disc = 1.0 - smoothstep(0.042, 0.088, dist_cel);
		float sun_inner = exp(-dist_cel * 6.2) * 0.65;
		float sun_outer = exp(-dist_cel * 2.0) * 0.38;
		float low_sun = smoothstep(0.35, 0.72, celestial_dir_uv.y);
		float horiz_glow = exp(-abs(y - 0.88) * 5.0) * exp(-abs(uv.x - celestial_dir_uv.x) * 1.4) * low_sun * 0.42;
		sky += sun_color * sun_vis * (sun_disc * 0.95 + sun_inner + sun_outer + horiz_glow);
	}

	// 4. Twinkling two-layer starfield (zero loops)
	if (star_intensity > 0.001) {
		float sky_height_mask = 1.0 - smoothstep(0.14, 0.88, y);
		float moon_clear = smoothstep(0.095, 0.19, dist_cel);
		float s1 = star_layer(uv, vec2(13.0, 10.0), time_sec, 0.66, 0.115);
		float s2 = star_layer(uv + vec2(0.37, 0.19), vec2(23.0, 18.0), time_sec * 1.15, 0.70, 0.090);
		float total_s = s1 * 1.65 + s2 * 1.05;
		vec3 star_col = mix(vec3(0.84, 0.92, 1.0), vec3(1.0, 0.96, 0.86), s1 / max(s1 + s2, 0.001));
		sky += star_col * total_s * sky_height_mask * mix(1.0, moon_clear, moon_intensity) * star_intensity;
	}

	// 5. Luminous silver-ivory moon + cool blue moonlight aureole
	if (moon_intensity > 0.001) {
		float moon_disc = 1.0 - smoothstep(0.056, 0.072, dist_cel);
		float shadow_bite = 1.0 - smoothstep(0.030, 0.075, length(d_cel - vec2(-0.032, -0.018)));
		float lit_disc = moon_disc * (1.0 - shadow_bite * 0.32);
		float moon_inner = exp(-dist_cel * 6.5) * 0.55;
		float moon_outer = exp(-dist_cel * 2.3) * 0.28;
		vec3 moon_core_col = vec3(0.96, 0.98, 1.0);
		vec3 moon_halo_col = vec3(0.55, 0.75, 1.0);
		sky += (moon_core_col * lit_disc * 1.25 + moon_halo_col * (moon_inner + moon_outer)) * moon_intensity;
	}

	// 6. Soft drifting clouds (2-octave analytic value noise, zero loops)
	if (cloud_alpha > 0.001) {
		vec2 c_uv1 = vec2(uv.x * 2.8 + time_sec * 0.016, uv.y * 4.4);
		vec2 c_uv2 = vec2(uv.x * 5.2 - time_sec * 0.009 + 3.1, uv.y * 7.8 + 1.4);
		float n = vnoise(c_uv1) * 0.66 + vnoise(c_uv2) * 0.34;
		float band = smoothstep(0.08, 0.34, y) * (1.0 - smoothstep(0.58, 0.96, y));
		float cloud_mask = smoothstep(0.46, 0.78, n) * band * cloud_alpha;
		vec3 lit_cloud = cloud_color + sun_color * (sun_intensity * (1.0 - overcast_factor * 0.72) * 0.16 * exp(-dist_cel * 2.2));
		sky = mix(sky, lit_cloud, clamp(cloud_mask, 0.0, 0.85));
	}

	// 7. Overcast veil (soft cool-grey attenuation when overcast_factor > 0)
	if (overcast_factor > 0.001) {
		float luma = dot(sky, vec3(0.299, 0.587, 0.114));
		vec3 cool_overcast = mix(vec3(luma), vec3(0.58, 0.65, 0.74) * clamp(luma * 1.15 + 0.18, 0.22, 1.0), 0.65);
		sky = mix(sky, cool_overcast, clamp(overcast_factor * 0.62, 0.0, 0.78));
	}

	// 8. Two-layer slanted rain streaks outside the window
	if (rain_intensity > 0.001) {
		float r_far = rain_layer(uv, vec2(46.0, 9.0), time_sec, 1.85, -0.16, 0.52, 0.11);
		float r_near = rain_layer(uv + vec2(0.31, 0.17), vec2(28.0, 6.0), time_sec, 2.65, -0.18, 0.58, 0.12);
		float rain_mask = clamp((r_far * 0.24 + r_near * 0.42) * rain_intensity, 0.0, 0.72);
		vec3 rain_col = mix(vec3(0.76, 0.86, 0.98), vec3(0.92, 0.96, 1.0), clamp(r_near, 0.0, 1.0));
		sky = mix(sky, rain_col, rain_mask);
	}

	// 9. Two-layer swirling pink-white sakura petals outside the window
	if (sakura_intensity > 0.001) {
		float k_far = sakura_layer(uv, vec2(14.0, 11.0), time_sec, 0.14, 0.10, 0.68, 0.13);
		float k_near = sakura_layer(uv + vec2(0.43, 0.29), vec2(9.0, 7.0), time_sec, 0.21, 0.15, 0.74, 0.17);
		float petal_mask = clamp((k_far * 0.55 + k_near * 0.85) * sakura_intensity, 0.0, 0.90);
		vec3 petal_col = mix(vec3(1.0, 0.80, 0.88), vec3(1.0, 0.94, 0.97), clamp(k_near, 0.0, 1.0));
		sky = mix(sky, petal_col, petal_mask);
	}

	ALBEDO = sky;
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("time_sec", _sky_time)
	mat.set_shader_parameter("overcast_factor", 0.0)
	mat.set_shader_parameter("rain_intensity", 0.0)
	mat.set_shader_parameter("sakura_intensity", 0.0)
	return mat
