extends RefCounted

## Static scoring tables, tags and thresholds for per-zone environment stats.
## Keyed by site.kind. Future building IDs are defined in BUILDINGS, but only
## 0.21-landed (or Charter-registered) entries take effect.
const C = preload("res://scripts/settlement/Charter.gd")
const B = preload("res://scripts/settlement/SiteBoard.gd")

const RESIDENTIAL_ZONES: Array[String] = [B.HOME, B.NORTH]

# Diminishing-return shifts for 1st (100%), 2nd (50%), 3rd+ (25%) positive buildings.
const DIMINISH_SHIFTS: Array[int] = [0, 1, 2]

const DECOR_COMFORT_CAP := 12
const DECOR_HAPPINESS_CAP := 6
const ROAD_BONUS_CAP := 4
const ROAD_STEP_FACTOR := 40 # +1 per 2.5% paved open land

const WARM_LANTERN_MIN := 3

# Mutually exclusive archetype thresholds (mixed -> workshop -> livable -> pastoral -> neutral).
const MIXED_NOISE_MIN := 6
const MIXED_POLLUTION_MIN := 5
const WORKSHOP_INDUSTRY_MIN := 2
const LIVABLE_COMFORT_MIN := 15
const LIVABLE_HAPPINESS_MIN := 15
const LIVABLE_NOISE_MAX := 2
const PASTORAL_FARM_NUMERATOR := 1
const PASTORAL_FARM_DENOMINATOR := 10
const PASTORAL_GREENERY_MIN := 8

# Buildings active in 0.21 (existing 0.20 buildings + 0.21 bakery & flower_shop).
# Future entries (infirmary, bathhouse, plaza_fountain) remain inactive until
# registered in Charter.BLOCKS or Charter.PROJECTS.
const ACTIVE_021 := {
	"cottage": true,
	"apartments": true,
	"dorm": true,
	"commons_park": true,
	"bookshop": true,
	"cafe": true,
	"kitchen": true,
	"well": true,
	"mill": true,
	"smeltery": true,
	"mine_station": true,
	"shed": true,
	"compost": true,
	"market_hall": true,
	"glasshouse": true,
	"bakery": true,
	"flower_shop": true,
}

# Columns: happiness, comfort, raw_noise, raw_pollution, greenery_power, tags, release.
const BUILDINGS := {
	"cottage":        {"happy": 0,  "comfort": 1, "noise": 0, "pollution": 0, "green": 0, "tags": ["housing"], "release": "0.20"},
	"apartments":     {"happy": 0,  "comfort": 1, "noise": 0, "pollution": 0, "green": 0, "tags": ["housing"], "release": "0.20"},
	"dorm":           {"happy": 0,  "comfort": 0, "noise": 0, "pollution": 0, "green": 0, "tags": ["housing"], "release": "0.20"},
	"commons_park":   {"happy": 4,  "comfort": 6, "noise": 0, "pollution": 0, "green": 3, "tags": ["leisure", "greenery"], "release": "0.20"},
	"bookshop":       {"happy": 6,  "comfort": 4, "noise": 0, "pollution": 0, "green": 0, "tags": ["bookish", "leisure"], "release": "0.20"},
	"cafe":           {"happy": 8,  "comfort": 4, "noise": 0, "pollution": 0, "green": 0, "tags": ["sweet", "leisure", "warm_light"], "release": "0.20"},
	"kitchen":        {"happy": 2,  "comfort": 0, "noise": 1, "pollution": 0, "green": 0, "tags": ["dining", "warm_light"], "release": "0.20"},
	"well":           {"happy": 0,  "comfort": 2, "noise": 0, "pollution": 0, "green": 0, "tags": ["care"], "release": "0.20"},
	"mill":           {"happy": 0,  "comfort": 0, "noise": 3, "pollution": 0, "green": 0, "tags": ["industry", "noise"], "release": "0.20"},
	"smeltery":       {"happy": -2, "comfort": 0, "noise": 6, "pollution": 5, "green": 0, "tags": ["industry", "noise", "pollution"], "release": "0.20"},
	"mine_station":   {"happy": -1, "comfort": 0, "noise": 4, "pollution": 3, "green": 0, "tags": ["industry", "noise", "pollution"], "release": "0.20"},
	"shed":           {"happy": 0,  "comfort": 0, "noise": 4, "pollution": 1, "green": 0, "tags": ["industry", "noise", "pollution"], "release": "0.20"},
	"compost":        {"happy": -1, "comfort": 0, "noise": 0, "pollution": 3, "green": 0, "tags": ["industry", "pollution"], "release": "0.20"},
	"market_hall":    {"happy": 4,  "comfort": 1, "noise": 1, "pollution": 0, "green": 0, "tags": ["market", "leisure", "noise"], "release": "0.20"},
	"glasshouse":     {"happy": 2,  "comfort": 3, "noise": 0, "pollution": 0, "green": 4, "tags": ["greenery", "warm_light"], "release": "0.20"},
	"bakery":         {"happy": 9,  "comfort": 3, "noise": 0, "pollution": 0, "green": 0, "tags": ["sweet", "leisure"], "release": "0.21"},
	"flower_shop":    {"happy": 5,  "comfort": 5, "noise": 0, "pollution": 0, "green": 4, "tags": ["greenery", "leisure"], "release": "0.21"},
	"infirmary":      {"happy": 2,  "comfort": 5, "noise": 0, "pollution": 0, "green": 0, "tags": ["care"], "release": "0.22"},
	"bathhouse":      {"happy": 7,  "comfort": 8, "noise": 0, "pollution": 0, "green": 0, "tags": ["bath", "warm_light"], "release": "0.22"},
	"plaza_fountain": {"happy": 10, "comfort": 8, "noise": 0, "pollution": 0, "green": 2, "tags": ["leisure", "greenery"], "release": "0.23"},
}

const BUILDING_ORDER: Array[String] = [
	"cottage", "apartments", "dorm",
	"commons_park", "bookshop", "cafe", "bakery", "flower_shop",
	"kitchen", "well", "glasshouse", "market_hall",
	"infirmary", "bathhouse", "plaza_fountain",
	"mill", "smeltery", "mine_station", "shed", "compost",
]

const DECORS := {
	"tree":    {"happy": 0, "comfort": 2, "green": 2, "tags": ["greenery"]},
	"shrub":   {"happy": 0, "comfort": 1, "green": 1, "tags": ["greenery"]},
	"lantern": {"happy": 1, "comfort": 1, "green": 0, "tags": ["warm_light"]},
	"bench":   {"happy": 0, "comfort": 1, "green": 0, "tags": []},
	"arch":    {"happy": 2, "comfort": 2, "green": 0, "tags": []},
}

const DECOR_ORDER: Array[String] = ["tree", "shrub", "lantern", "bench", "arch"]

static func is_enabled_building(kind: String) -> bool:
	return BUILDINGS.has(kind) and (ACTIVE_021.has(kind) or C.BLOCKS.has(kind) or C.PROJECTS.has(kind))

static func building(kind: String) -> Dictionary:
	return BUILDINGS[kind] if is_enabled_building(kind) else {}

static func building_spec(kind: String) -> Dictionary:
	return BUILDINGS.get(kind, {})

static func decor(kind: String) -> Dictionary:
	return DECORS.get(kind, {})

static func is_scoring_kind(kind: String) -> bool:
	return is_enabled_building(kind) or DECORS.has(kind)

static func is_paving(kind: String) -> bool:
	if kind == "tile":
		return true
	return kind == "boulevard_tile" and (C.DECOR.has("boulevard_tile") or C.BLOCKS.has("boulevard_tile"))

static func tags_of(kind: String) -> Array:
	if is_enabled_building(kind):
		return BUILDINGS[kind].tags
	if DECORS.has(kind):
		return DECORS[kind].tags
	return []

static func has_tag(kind: String, tag: String) -> bool:
	return tag in tags_of(kind)

static func diminish_positive(value: int, index: int) -> int:
	if value <= 0:
		return value
	var shift: int = DIMINISH_SHIFTS[mini(maxi(index, 0), DIMINISH_SHIFTS.size() - 1)]
	return value >> shift

static func road_bonus(paved_cells: int, open_land_cells: int) -> int:
	if open_land_cells <= 0 or paved_cells <= 0:
		return 0
	var scaled := ROAD_STEP_FACTOR * paved_cells
	var bonus := 0
	for tier in range(1, ROAD_BONUS_CAP + 1):
		if scaled >= tier * open_land_cells:
			bonus = tier
		else:
			break
	return bonus

static func pollution_happiness_penalty(net_pollution: int) -> int:
	return (net_pollution + 1) >> 1 if net_pollution > 0 else 0

static func farm_ratio(soil_cells: int, open_land_cells: int) -> float:
	if open_land_cells <= 0 or soil_cells <= 0:
		return 0.0
	return clampf(float(soil_cells) / float(open_land_cells), 0.0, 1.0)

static func classify(
	housing_count: int,
	camp_residents: int,
	industry_count: int,
	happiness: int,
	comfort: int,
	raw_noise: int,
	greenery_power: int,
	net_pollution: int,
	soil_cells: int,
	open_land_cells: int
) -> String:
	if housing_count > 0 and (raw_noise >= MIXED_NOISE_MIN or net_pollution >= MIXED_POLLUTION_MIN):
		return "mixed"
	if housing_count == 0 and camp_residents <= 0 and industry_count >= WORKSHOP_INDUSTRY_MIN:
		return "workshop"
	if housing_count > 0 and comfort >= LIVABLE_COMFORT_MIN and happiness >= LIVABLE_HAPPINESS_MIN and raw_noise <= LIVABLE_NOISE_MAX:
		return "livable"
	if (
		open_land_cells > 0
		and soil_cells * PASTORAL_FARM_DENOMINATOR >= open_land_cells * PASTORAL_FARM_NUMERATOR
		and greenery_power >= PASTORAL_GREENERY_MIN
		and net_pollution == 0
	):
		return "pastoral"
	return "neutral"
