extends RefCounted

## Per-zone environmental metrics, diminishing returns, caching and preview
## diffing. Pure calculation via evaluate() works without a Town instance;
## instance methods cache open-land denominators, per-zone base indices and
## frozen snapshots without scanning North's 24 lots or running navigation.
const C = preload("res://scripts/settlement/Charter.gd")
const B = preload("res://scripts/settlement/SiteBoard.gd")
const Rules = preload("res://scripts/settlement/ZoneRules.gd")

const HOME_WATER_COLUMNS := 7 # x in [17, 23]
const NORTH_SOUTH_Y := 101
const NORTH_LOT_W := 36
const NORTH_LOT_H := 49
const NORTH_LOT_AREA := NORTH_LOT_W * NORTH_LOT_H

var upgrade_revision: int = 0
var cache_hits: int = 0
var cache_misses: int = 0
var index_hits: int = 0
var index_misses: int = 0
var open_land_hits: int = 0
var open_land_misses: int = 0

var _snap_keys: Dictionary = {}
var _snap_cache: Dictionary = {}
var _index_keys: Dictionary = {}
var _index_cache: Dictionary = {}
var _open_land_cache: Dictionary = {}
var _farm_rev: int = -1
var _farm_board_id: int = -1
var _excluded_soil: Dictionary = {}
var _excluded_soil_sig: Array[String] = []

func clear() -> void:
	_snap_keys.clear()
	_snap_cache.clear()
	_index_keys.clear()
	_index_cache.clear()
	_open_land_cache.clear()
	_farm_rev = -1
	_farm_board_id = -1
	_excluded_soil.clear()
	_excluded_soil_sig.clear()
	reset_metrics()

func invalidate() -> void:
	_snap_keys.clear()
	_snap_cache.clear()
	_index_keys.clear()
	_index_cache.clear()

func bump_upgrade_revision() -> void:
	upgrade_revision += 1

func reset_metrics() -> void:
	cache_hits = 0
	cache_misses = 0
	index_hits = 0
	index_misses = 0
	open_land_hits = 0
	open_land_misses = 0

static func _natural_less(a: String, b: String) -> bool:
	var cmp := a.naturalnocasecmp_to(b)
	return cmp < 0 if cmp != 0 else a < b

static func _clearings_key(board: B, board_zone: String) -> Array[int]:
	var out: Array[int] = []
	if board_zone != B.NORTH or board == null:
		return out
	var seen: Dictionary = {}
	for raw in board.clearings:
		var lot := int(raw)
		if lot >= 0 and lot < 24 and not seen.has(lot):
			seen[lot] = true
			out.append(lot)
	out.sort()
	return out

static func _is_open_land_cell(board: B, board_zone: String, cell: Vector2i) -> bool:
	if board == null:
		return true
	return board.open_zone(board_zone, cell) and board.geology(board_zone, cell) != "水域"

static func compute_open_land(board: B, board_zone: String) -> int:
	if board == null:
		return 0
	if board.get_script() == B:
		if board_zone == B.HOME:
			return maxi(0, B.HOUSE.size.x - HOME_WATER_COLUMNS) * B.HOUSE.size.y
		if board_zone == B.NORTH:
			var south_rows := maxi(0, B.PLAIN.end.y - NORTH_SOUTH_Y)
			var south_area := B.PLAIN.size.x * south_rows
			var lots := _clearings_key(board, B.NORTH)
			return south_area + lots.size() * NORTH_LOT_AREA
		return 0
	var area: Rect2i = board.district(board_zone)
	var total := 0
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var p := Vector2i(x, y)
			if board.open_zone(board_zone, p) and board.geology(board_zone, p) != "水域":
				total += 1
	return total

func open_land_count(board: B, board_zone: String) -> int:
	if board == null:
		return 0
	var lots := _clearings_key(board, board_zone)
	var key := [board.get_instance_id(), board_zone, lots]
	if _open_land_cache.has(key):
		open_land_hits += 1
		return int(_open_land_cache[key])
	open_land_misses += 1
	var count := compute_open_land(board, board_zone)
	_open_land_cache[key] = count
	return count

static func _is_qualifying_soil(id: String, site: Dictionary, target_zone: String, include_soil: bool, excluded_soil_ids: Dictionary) -> bool:
	if not include_soil:
		return false
	if target_zone not in Rules.RESIDENTIAL_ZONES:
		return false
	if id == "loan" or site.get("kind", "") != "soil":
		return false
	if excluded_soil_ids.has(id):
		return false
	return true

static func _add_site_cells(target: Dictionary, site: Dictionary, board: B, board_zone: String) -> void:
	var box := B.bounds(site)
	for x in range(box.position.x, box.end.x):
		for y in range(box.position.y, box.end.y):
			var p := Vector2i(x, y)
			if _is_open_land_cell(board, board_zone, p):
				target[p] = true

static func _accum_site_cells(counts: Dictionary, site: Dictionary, board: B, board_zone: String, delta: int) -> void:
	var box := B.bounds(site)
	for x in range(box.position.x, box.end.x):
		for y in range(box.position.y, box.end.y):
			var p := Vector2i(x, y)
			if _is_open_land_cell(board, board_zone, p):
				counts[p] = int(counts.get(p, 0)) + delta

static func _score_groups(
	zone: String,
	building_groups: Dictionary,
	decor_groups: Dictionary,
	camp_residents: int,
	open_land_cells: int,
	paved_cells: int,
	soil_cells: int
) -> Dictionary:
	var sources: Array = []
	var bldg_happy := 0
	var bldg_comfort := 0
	var raw_noise := 0
	var raw_pollution := 0
	var bldg_green := 0
	var housing_count := 0
	var industry_count := 0
	var has_warm_building := false

	var ordered_bldg_kinds: Array[String] = []
	for kind: String in Rules.BUILDING_ORDER:
		if building_groups.has(kind):
			ordered_bldg_kinds.append(kind)
	var extra_bldg_kinds: Array[String] = []
	for kind: String in building_groups:
		if kind not in ordered_bldg_kinds:
			extra_bldg_kinds.append(kind)
	extra_bldg_kinds.sort()
	ordered_bldg_kinds.append_array(extra_bldg_kinds)

	for kind: String in ordered_bldg_kinds:
		var ids: Array = building_groups[kind]
		ids.sort_custom(_natural_less)
		var spec: Dictionary = Rules.building(kind)
		var tags: Array = spec.tags
		var is_housing := "housing" in tags
		var is_industry := "industry" in tags
		var is_warm := "warm_light" in tags
		var base_happy := int(spec.happy)
		var base_comfort := int(spec.comfort)
		var base_noise := int(spec.noise)
		var base_pollution := int(spec.pollution)
		var base_green := int(spec.green)
		if is_housing:
			housing_count += ids.size()
		if is_industry:
			industry_count += ids.size()
		if is_warm and not ids.is_empty():
			has_warm_building = true
		for i in ids.size():
			var h := Rules.diminish_positive(base_happy, i)
			var c := Rules.diminish_positive(base_comfort, i)
			var g := Rules.diminish_positive(base_green, i)
			bldg_happy += h
			bldg_comfort += c
			raw_noise += base_noise
			raw_pollution += base_pollution
			bldg_green += g
			sources.append({
				"id": str(ids[i]),
				"kind": kind,
				"happy": h,
				"comfort": c,
				"noise": base_noise,
				"pollution": base_pollution,
				"green": g,
			})

	var raw_decor_happy := 0
	var raw_decor_comfort := 0
	var decor_green := 0
	var lantern_count := 0

	for kind: String in Rules.DECOR_ORDER:
		if not decor_groups.has(kind):
			continue
		var ids: Array = decor_groups[kind]
		ids.sort_custom(_natural_less)
		var spec: Dictionary = Rules.decor(kind)
		var dh := int(spec.happy)
		var dc := int(spec.comfort)
		var dg := int(spec.green)
		if kind == "lantern":
			lantern_count += ids.size()
		for id_val in ids:
			raw_decor_happy += dh
			raw_decor_comfort += dc
			decor_green += dg
			sources.append({
				"id": str(id_val),
				"kind": kind,
				"happy": dh,
				"comfort": dc,
				"noise": 0,
				"pollution": 0,
				"green": dg,
			})

	var decor_happiness := mini(Rules.DECOR_HAPPINESS_CAP, raw_decor_happy)
	var decor_comfort := mini(Rules.DECOR_COMFORT_CAP, raw_decor_comfort)
	if decor_happiness < raw_decor_happy or decor_comfort < raw_decor_comfort:
		sources.append({
			"id": "",
			"kind": "decor_cap",
			"happy": decor_happiness - raw_decor_happy,
			"comfort": decor_comfort - raw_decor_comfort,
			"noise": 0,
			"pollution": 0,
			"green": 0,
		})

	var road := Rules.road_bonus(paved_cells, open_land_cells)
	if road > 0:
		sources.append({
			"id": "",
			"kind": "road_bonus",
			"happy": 0,
			"comfort": road,
			"noise": 0,
			"pollution": 0,
			"green": 0,
		})

	var greenery_power := bldg_green + decor_green
	var net_pollution := maxi(0, raw_pollution - greenery_power)
	var comfort := bldg_comfort + decor_comfort + road - raw_noise - net_pollution
	var happiness := bldg_happy + decor_happiness - Rules.pollution_happiness_penalty(net_pollution)
	var ratio := Rules.farm_ratio(soil_cells, open_land_cells)
	var warm := has_warm_building or lantern_count >= Rules.WARM_LANTERN_MIN
	var archetype := Rules.classify(
		housing_count,
		camp_residents,
		industry_count,
		happiness,
		comfort,
		raw_noise,
		greenery_power,
		net_pollution,
		soil_cells,
		open_land_cells
	)

	return {
		"zone": zone,
		"happiness": happiness,
		"comfort": comfort,
		"raw_noise": raw_noise,
		"raw_pollution": raw_pollution,
		"greenery_power": greenery_power,
		"net_pollution": net_pollution,
		"decor_comfort": decor_comfort,
		"decor_happiness": decor_happiness,
		"road_bonus": road,
		"farm_ratio": ratio,
		"housing_count": housing_count,
		"industry_count": industry_count,
		"warm": warm,
		"archetype": archetype,
		"sources": sources,
	}

## Pure calculation entry point for standalone fixtures and unit verification.
## Accepts placed pieces, in-progress projects, camp residency, open-land
## denominator and optional explicit paved/soil cell counts.
static func evaluate(
	zone: String,
	pieces: Dictionary,
	projects: Dictionary = {},
	camp_residents: int = 0,
	open_land_cells: int = 0,
	paved_cells: int = -1,
	soil_cells: int = -1,
	excluded_soil_ids: Dictionary = {},
	board: B = null,
	board_zone: String = "",
	include_soil: bool = true,
	_season: int = 0
) -> Dictionary:
	var target_zone := board_zone if board_zone != "" else zone
	var building_groups: Dictionary = {}
	var decor_groups: Dictionary = {}
	var count_paved := paved_cells < 0
	var count_soil := soil_cells < 0
	var paved_set: Dictionary = {}
	var soil_set: Dictionary = {}

	for id: String in pieces:
		if id in projects:
			continue
		var site: Variant = pieces[id]
		if not site is Dictionary or site.is_empty():
			continue
		if str(site.get("zone", "")) != target_zone:
			continue
		var kind := str(site.get("kind", ""))
		if Rules.is_enabled_building(kind):
			if not building_groups.has(kind):
				building_groups[kind] = []
			building_groups[kind].append(id)
		elif Rules.DECORS.has(kind):
			if not decor_groups.has(kind):
				decor_groups[kind] = []
			decor_groups[kind].append(id)
		if count_paved and Rules.is_paving(kind):
			_add_site_cells(paved_set, site, board, target_zone)
		if count_soil and _is_qualifying_soil(id, site, target_zone, include_soil, excluded_soil_ids):
			_add_site_cells(soil_set, site, board, target_zone)

	var resolved_paved := paved_set.size() if count_paved else maxi(0, paved_cells)
	var resolved_soil := soil_set.size() if count_soil else maxi(0, soil_cells)
	return _score_groups(zone, building_groups, decor_groups, camp_residents, open_land_cells, resolved_paved, resolved_soil)

static func _freeze(snap: Dictionary) -> Dictionary:
	var src: Array = snap.sources
	for row: Dictionary in src:
		row.make_read_only()
	src.make_read_only()
	snap.make_read_only()
	return snap

static func _empty_snapshot(zone: String) -> Dictionary:
	return _score_groups(zone, {}, {}, 0, 0, 0, 0)

func _sync_excluded_soil(t) -> void:
	var board_id: int = t.layout.get_instance_id()
	if _farm_rev == t.farm.rev and _farm_board_id == board_id:
		return
	_farm_rev = t.farm.rev
	_farm_board_id = board_id
	_excluded_soil.clear()
	_excluded_soil_sig.clear()
	for id: String in t.farm.plots:
		var p: Dictionary = t.farm.plots[id]
		var group := str(p.get("group", ""))
		if p.get("locked", false) or group in ["glass", "loan", "coast"]:
			_excluded_soil[id] = true
	for id: String in t.stored_fields:
		var p: Dictionary = t.stored_fields[id]
		var group := str(p.get("group", ""))
		if p.get("locked", false) or group in ["glass", "loan", "coast"]:
			_excluded_soil[id] = true
	for id: String in _excluded_soil:
		_excluded_soil_sig.append(id)
	_excluded_soil_sig.sort()

func _resolve_board(t, zone: String) -> Dictionary:
	if zone in Rules.RESIDENTIAL_ZONES:
		return {"board": t.layout, "board_zone": zone, "projects": t.projects, "include_soil": true, "is_main": true}
	if t.sea != null and t.sea.camps.has(zone):
		var camp = t.sea.camps[zone]
		if camp != null and camp.layout != null:
			return {"board": camp.layout, "board_zone": B.COAST, "projects": {}, "include_soil": false, "is_main": false}
	return {"board": null, "board_zone": zone, "projects": {}, "include_soil": false, "is_main": false}

func _get_index(cache_zone: String, board: B, board_zone: String, projects: Dictionary, proj_ids: Array[String], include_soil: bool, excluded_soil_ids: Dictionary, excluded_sig: Array[String]) -> Dictionary:
	var lots := _clearings_key(board, board_zone)
	var key := [board.get_instance_id(), board.revision, lots, proj_ids, include_soil, excluded_sig]
	if _index_keys.get(cache_zone, []) == key and _index_cache.has(cache_zone):
		index_hits += 1
		return _index_cache[cache_zone]
	index_misses += 1
	var open_land := open_land_count(board, board_zone)
	var scoring_pieces: Dictionary = {}
	var soil_id_set: Dictionary = {}
	var paved_id_set: Dictionary = {}
	var soil_counts: Dictionary = {}
	var paved_counts: Dictionary = {}

	for id: String in board.pieces:
		if id in projects:
			continue
		var site: Dictionary = board.pieces[id]
		if site.zone != board_zone:
			continue
		var kind: String = site.kind
		if Rules.is_scoring_kind(kind):
			scoring_pieces[id] = site
		elif Rules.is_paving(kind):
			paved_id_set[id] = true
			_accum_site_cells(paved_counts, site, board, board_zone, 1)
		elif _is_qualifying_soil(id, site, board_zone, include_soil, excluded_soil_ids):
			soil_id_set[id] = true
			_accum_site_cells(soil_counts, site, board, board_zone, 1)

	var idx := {
		"open_land": open_land,
		"paved_count": paved_counts.size(),
		"soil_count": soil_counts.size(),
		"scoring_pieces": scoring_pieces,
		"soil_id_set": soil_id_set,
		"paved_id_set": paved_id_set,
		"soil_counts": soil_counts,
		"paved_counts": paved_counts,
	}
	_index_keys[cache_zone] = key.duplicate(true)
	_index_cache[cache_zone] = idx
	return idx

func snapshot(t, zone: String, camp_residents: int, housing_ver: int, proj_ids: Array[String], external_upgrade_rev: int = 0) -> Dictionary:
	var target := _resolve_board(t, zone)
	var board: B = target.board
	if board == null:
		return _empty_snapshot(zone)
	var board_zone: String = target.board_zone
	var projects: Dictionary = target.projects
	var include_soil: bool = target.include_soil
	var excluded_soil: Dictionary = {}
	var excluded_sig: Array[String] = []
	var eff_proj_ids: Array[String] = proj_ids if target.is_main else ([] as Array[String])
	var eff_camp := camp_residents if target.is_main else 0
	var eff_housing_ver := housing_ver if target.is_main else 0
	if target.is_main:
		_sync_excluded_soil(t)
		excluded_soil = _excluded_soil
		excluded_sig = _excluded_soil_sig

	var lots := _clearings_key(board, board_zone)
	var season := C.season(t.day)
	var up_rev := upgrade_revision + external_upgrade_rev
	var key := [
		board.get_instance_id(),
		board.revision,
		lots,
		eff_proj_ids,
		season,
		up_rev,
		eff_housing_ver,
		eff_camp,
		excluded_sig,
	]
	if _snap_keys.get(zone, []) == key and _snap_cache.has(zone):
		cache_hits += 1
		return _snap_cache[zone].duplicate(true)

	cache_misses += 1
	var idx := _get_index(zone, board, board_zone, projects, eff_proj_ids, include_soil, excluded_soil, excluded_sig)
	var building_groups: Dictionary = {}
	var decor_groups: Dictionary = {}
	var scoring: Dictionary = idx.scoring_pieces
	for id: String in scoring:
		var kind: String = scoring[id].kind
		if Rules.is_enabled_building(kind):
			if not building_groups.has(kind):
				building_groups[kind] = []
			building_groups[kind].append(id)
		elif Rules.DECORS.has(kind):
			if not decor_groups.has(kind):
				decor_groups[kind] = []
			decor_groups[kind].append(id)

	var result := _score_groups(
		zone,
		building_groups,
		decor_groups,
		eff_camp,
		int(idx.open_land),
		int(idx.paved_count),
		int(idx.soil_count)
	)
	_snap_keys[zone] = key.duplicate(true)
	_snap_cache[zone] = _freeze(result)
	return _snap_cache[zone].duplicate(true)

static func _normalize_changes(changes: Dictionary, existing_pieces: Dictionary) -> Dictionary:
	if not changes.has(""):
		return changes
	var normalized: Dictionary = {}
	var seq := 0
	for raw_id in changes:
		var id := str(raw_id)
		if id == "":
			var temp := "__preview__"
			while existing_pieces.has(temp) or changes.has(temp) or normalized.has(temp):
				seq += 1
				temp = "__preview_%d__" % seq
			id = temp
		normalized[id] = changes[raw_id]
	return normalized

func preview(t, zone: String, changes: Dictionary, removed: Array, camp_residents: int, proj_ids: Array[String]) -> Dictionary:
	var target := _resolve_board(t, zone)
	var board: B = target.board
	var board_zone: String = target.board_zone
	var include_soil: bool = target.include_soil
	if board == null:
		var norm_only := _normalize_changes(changes, {})
		return evaluate(zone, norm_only, {}, 0, 0, -1, -1, {}, null, zone, false, C.season(t.day))

	var projects: Dictionary = target.projects
	var excluded_soil: Dictionary = {}
	var excluded_sig: Array[String] = []
	var eff_proj_ids: Array[String] = proj_ids if target.is_main else ([] as Array[String])
	var eff_camp := camp_residents if target.is_main else 0
	if target.is_main:
		_sync_excluded_soil(t)
		excluded_soil = _excluded_soil
		excluded_sig = _excluded_soil_sig

	var idx := _get_index(zone, board, board_zone, projects, eff_proj_ids, include_soil, excluded_soil, excluded_sig)
	var norm_changes := _normalize_changes(changes, board.pieces)
	var removed_set: Dictionary = {}
	for raw_id in removed:
		removed_set[str(raw_id)] = true

	# Compute O(touched cells) deltas for paving and soil without rescanning all beds/tiles.
	var eff_paved := int(idx.paved_count)
	var eff_soil := int(idx.soil_count)
	var paved_delta: Dictionary = {}
	var soil_delta: Dictionary = {}
	var paved_id_set: Dictionary = idx.paved_id_set
	var soil_id_set: Dictionary = idx.soil_id_set
	var subtracted: Dictionary = {}

	for id: String in removed_set:
		subtracted[id] = true
		if paved_id_set.has(id):
			_accum_site_cells(paved_delta, board.pieces[id], board, board_zone, -1)
		if soil_id_set.has(id):
			_accum_site_cells(soil_delta, board.pieces[id], board, board_zone, -1)

	for id: String in norm_changes:
		if not subtracted.has(id):
			subtracted[id] = true
			if paved_id_set.has(id):
				_accum_site_cells(paved_delta, board.pieces[id], board, board_zone, -1)
			if soil_id_set.has(id):
				_accum_site_cells(soil_delta, board.pieces[id], board, board_zone, -1)
		var next_site: Variant = norm_changes[id]
		if not next_site is Dictionary or next_site.is_empty():
			continue
		if str(next_site.get("zone", "")) != board_zone:
			continue
		var next_kind := str(next_site.get("kind", ""))
		if Rules.is_paving(next_kind):
			_accum_site_cells(paved_delta, next_site, board, board_zone, 1)
		elif _is_qualifying_soil(id, next_site, board_zone, include_soil, excluded_soil):
			_accum_site_cells(soil_delta, next_site, board, board_zone, 1)

	if not paved_delta.is_empty():
		var base_paved: Dictionary = idx.paved_counts
		for p: Vector2i in paved_delta:
			var before_c := int(base_paved.get(p, 0))
			var after_c := before_c + int(paved_delta[p])
			if before_c == 0 and after_c > 0:
				eff_paved += 1
			elif before_c > 0 and after_c <= 0:
				eff_paved -= 1

	if not soil_delta.is_empty():
		var base_soil: Dictionary = idx.soil_counts
		for p: Vector2i in soil_delta:
			var before_c := int(base_soil.get(p, 0))
			var after_c := before_c + int(soil_delta[p])
			if before_c == 0 and after_c > 0:
				eff_soil += 1
			elif before_c > 0 and after_c <= 0:
				eff_soil -= 1

	var building_groups: Dictionary = {}
	var decor_groups: Dictionary = {}
	var scoring: Dictionary = idx.scoring_pieces
	for id: String in scoring:
		if removed_set.has(id) or norm_changes.has(id):
			continue
		var kind: String = scoring[id].kind
		if Rules.is_enabled_building(kind):
			if not building_groups.has(kind):
				building_groups[kind] = []
			building_groups[kind].append(id)
		elif Rules.DECORS.has(kind):
			if not decor_groups.has(kind):
				decor_groups[kind] = []
			decor_groups[kind].append(id)

	for id: String in norm_changes:
		var next_site: Variant = norm_changes[id]
		if not next_site is Dictionary or next_site.is_empty():
			continue
		if str(next_site.get("zone", "")) != board_zone:
			continue
		var kind := str(next_site.get("kind", ""))
		if Rules.is_enabled_building(kind):
			if not building_groups.has(kind):
				building_groups[kind] = []
			building_groups[kind].append(id)
		elif Rules.DECORS.has(kind):
			if not decor_groups.has(kind):
				decor_groups[kind] = []
			decor_groups[kind].append(id)

	return _score_groups(zone, building_groups, decor_groups, eff_camp, int(idx.open_land), eff_paved, eff_soil)
