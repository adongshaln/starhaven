extends "res://tests/test_campaign.gd"

const Rules = preload("res://scripts/settlement/ZoneRules.gd")
const Zones = preload("res://scripts/settlement/ZoneStats.gd")
const Edit = preload("res://scripts/settlement/Renovation.gd")
const Terms = preload("res://scripts/settlement/Terms.gd")

const REQUIRED_KEYS := [
	"zone", "happiness", "comfort", "raw_noise", "raw_pollution",
	"greenery_power", "net_pollution", "decor_comfort", "decor_happiness",
	"road_bonus", "farm_ratio", "housing_count", "industry_count",
	"warm", "archetype", "sources"
]

func _make_fixture(counts: Dictionary, zone := B.HOME) -> Dictionary:
	var pieces: Dictionary = {}
	var seq := 1
	var kinds := counts.keys()
	kinds.sort()
	for kind: String in kinds:
		var n := int(counts[kind])
		for _i in n:
			pieces["%s_%d" % [kind, seq]] = B.make(kind, zone, Vector2i(seq * 2, 0))
			seq += 1
	return pieces

func _verify_schema_and_invariants(snap: Dictionary, label: String) -> void:
	for k: String in REQUIRED_KEYS:
		check(snap.has(k), label + " has key " + k)
	check(snap.zone is String, label + " zone String")
	for k: String in ["happiness", "comfort", "raw_noise", "raw_pollution", "greenery_power",
			"net_pollution", "decor_comfort", "decor_happiness", "road_bonus", "housing_count", "industry_count"]:
		check(snap[k] is int, label + " int " + k)
	check(snap.farm_ratio is float and snap.farm_ratio >= 0.0 and snap.farm_ratio <= 1.0, label + " farm_ratio range")
	check(snap.warm is bool, label + " warm bool")
	check(snap.archetype in ["mixed", "workshop", "livable", "pastoral", "neutral"], label + " archetype valid")
	check(snap.sources is Array, label + " sources Array")
	check(snap.decor_comfort >= 0 and snap.decor_comfort <= Rules.DECOR_COMFORT_CAP, label + " decor_comfort cap")
	check(snap.decor_happiness >= 0 and snap.decor_happiness <= Rules.DECOR_HAPPINESS_CAP, label + " decor_happiness cap")
	check(snap.road_bonus >= 0 and snap.road_bonus <= Rules.ROAD_BONUS_CAP, label + " road_bonus cap")
	var sum_h := 0
	var sum_c := 0
	var sum_n := 0
	var sum_p := 0
	var sum_g := 0
	for row: Variant in snap.sources:
		check(row is Dictionary and row.has_all(["id", "kind", "happy", "comfort", "noise", "pollution", "green"]), label + " source row shape")
		check(row.id is String and row.kind is String, label + " source strings")
		for nk: String in ["happy", "comfort", "noise", "pollution", "green"]:
			check(row[nk] is int, label + " source int " + nk)
		sum_h += int(row.happy)
		sum_c += int(row.comfort)
		sum_n += int(row.noise)
		sum_p += int(row.pollution)
		sum_g += int(row.green)
	check(sum_n == snap.raw_noise, label + " source noise sum")
	check(sum_p == snap.raw_pollution, label + " source pollution sum")
	check(sum_g == snap.greenery_power, label + " source green sum")
	check(snap.net_pollution == maxi(0, snap.raw_pollution - snap.greenery_power), label + " net_pollution formula")
	check(snap.comfort == sum_c - snap.raw_noise - snap.net_pollution, label + " comfort invariant")
	check(snap.happiness == sum_h - Rules.pollution_happiness_penalty(snap.net_pollution), label + " happiness invariant")

func csv_fixtures() -> void:
	# All 14 independent fixtures from 04_区域数值样例.csv (self-contained, no runtime CSV read).
	var cases := [
		["纯空地", {}, 0, 100, 0, 0, 0, 0, 0, 0, 0, 0, 0, "neutral"],
		["三座蛋糕店", {"bakery": 3}, 0, 100, 0, 0, 15, 4, 0, 0, 0, 0, 0, "neutral"],
		["两处工业负项不递减", {"smeltery": 2}, 0, 100, 0, 0, -9, -22, 12, 10, 0, 10, 0, "workshop"],
		["绿意清污染但不能降噪", {"smeltery": 1, "commons_park": 1, "tree": 1}, 0, 100, 0, 0, 2, 2, 6, 5, 5, 0, 0, "neutral"],
		["真实开局灯加成", {"lantern": 8}, 0, 100, 0, 0, 6, 8, 0, 0, 0, 0, 0, "neutral"],
		["装饰分别封顶", {"arch": 9, "tree": 2}, 0, 100, 0, 0, 6, 12, 0, 0, 4, 0, 0, "neutral"],
		["两种工坊", {"mill": 1, "shed": 1}, 0, 100, 0, 0, -1, -8, 7, 1, 0, 1, 0, "workshop"],
		["通铺有人", {"mill": 1, "shed": 1}, 0, 100, 1, 0, -1, -8, 7, 1, 0, 1, 0, "neutral"],
		["住宅和工业混杂", {"cottage": 1, "smeltery": 1, "tree": 3}, 0, 100, 0, 0, -2, 1, 6, 5, 6, 0, 0, "mixed"],
		["同区达到宜居门槛", {"cottage": 1, "bakery": 1, "bookshop": 1, "commons_park": 1, "well": 1}, 0, 100, 0, 0, 19, 16, 0, 0, 3, 0, 0, "livable"],
		["开放地为零", {}, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, "neutral"],
		["道路恰好第一档", {}, 1, 40, 0, 0, 0, 1, 0, 0, 0, 0, 1, "neutral"],
		["道路封顶", {}, 21, 100, 0, 0, 0, 4, 0, 0, 0, 0, 4, "neutral"],
		["田园占比边界", {"tree": 4}, 0, 100, 0, 10, 0, 8, 0, 0, 8, 0, 0, "pastoral"],
	]
	for row: Array in cases:
		var name: String = row[0]
		var pieces := _make_fixture(row[1])
		var snap := Zones.evaluate(B.HOME, pieces, {}, int(row[4]), int(row[3]), int(row[2]), int(row[5]))
		_verify_schema_and_invariants(snap, name)
		check(snap.happiness == int(row[6]), "%s happiness=%d expected %d" % [name, snap.happiness, row[6]])
		check(snap.comfort == int(row[7]), "%s comfort=%d expected %d" % [name, snap.comfort, row[7]])
		check(snap.raw_noise == int(row[8]), "%s raw_noise=%d expected %d" % [name, snap.raw_noise, row[8]])
		check(snap.raw_pollution == int(row[9]), "%s raw_pollution=%d expected %d" % [name, snap.raw_pollution, row[9]])
		check(snap.greenery_power == int(row[10]), "%s greenery=%d expected %d" % [name, snap.greenery_power, row[10]])
		check(snap.net_pollution == int(row[11]), "%s net_pollution=%d expected %d" % [name, snap.net_pollution, row[11]])
		check(snap.road_bonus == int(row[12]), "%s road_bonus=%d expected %d" % [name, snap.road_bonus, row[12]])
		check(snap.archetype == str(row[13]), "%s archetype=%s expected %s" % [name, snap.archetype, row[13]])

func pure_rules_and_boundaries() -> void:
	# Natural ID order for diminishing returns (prop2 before prop10 before prop11).
	var bakeries := {
		"prop10": B.make("bakery", B.HOME, Vector2i(0, 0)),
		"prop2": B.make("bakery", B.HOME, Vector2i(10, 0)),
		"prop11": B.make("bakery", B.HOME, Vector2i(20, 0)),
	}
	var bsnap := Zones.evaluate(B.HOME, bakeries, {}, 0, 100, 0, 0)
	check(bsnap.happiness == 15 and bsnap.comfort == 4, "3 bakeries total 15/4")
	check(bsnap.sources.size() == 3, "3 bakery sources")
	check(bsnap.sources[0].id == "prop2" and bsnap.sources[0].happy == 9 and bsnap.sources[0].comfort == 3, "1st bakery natural order")
	check(bsnap.sources[1].id == "prop10" and bsnap.sources[1].happy == 4 and bsnap.sources[1].comfort == 1, "2nd bakery 50% floor")
	check(bsnap.sources[2].id == "prop11" and bsnap.sources[2].happy == 2 and bsnap.sources[2].comfort == 0, "3rd bakery 25% floor")

	# Decor caps & uncapped greenery + separate cap deduction source row.
	var trees := _make_fixture({"tree": 20})
	var tsnap := Zones.evaluate(B.HOME, trees, {}, 0, 100, 0, 0)
	_verify_schema_and_invariants(tsnap, "20 trees")
	check(tsnap.decor_comfort == 12 and tsnap.decor_happiness == 0 and tsnap.greenery_power == 40, "decor comfort capped at 12, green uncapped 40")
	var cap_row: Dictionary = tsnap.sources.back()
	check(cap_row.id == "" and cap_row.kind == "decor_cap" and cap_row.comfort == -28 and cap_row.happy == 0, "decor_cap deduction row")

	# All 5 decor types verified individually.
	var mix_decor := _make_fixture({"tree": 1, "shrub": 1, "lantern": 1, "bench": 1, "arch": 1})
	var dsnap := Zones.evaluate(B.HOME, mix_decor, {}, 0, 100, 0, 0)
	_verify_schema_and_invariants(dsnap, "all 5 decor types")
	check(dsnap.decor_happiness == 3 and dsnap.decor_comfort == 7 and dsnap.greenery_power == 3, "tree+shrub+lantern+bench+arch totals")
	check(not dsnap.warm, "1 lantern is cold")

	# Warm / cold boundaries.
	check(not Zones.evaluate(B.HOME, _make_fixture({"lantern": 2}), {}, 0, 100, 0, 0).warm, "2 lanterns cold")
	check(Zones.evaluate(B.HOME, _make_fixture({"lantern": 3}), {}, 0, 100, 0, 0).warm, "3 lanterns warm")
	for kind: String in ["cafe", "kitchen", "glasshouse"]:
		check(Zones.evaluate(B.HOME, _make_fixture({kind: 1}), {}, 0, 100, 0, 0).warm, kind + " gives warm")
	for cold_kind: String in ["fire", "spring", "nursery", "hay", "lumber", "camp", "hall", "bakery", "flower_shop", "bookshop", "commons_park"]:
		var cs := Zones.evaluate(B.HOME, _make_fixture({cold_kind: 1}), {}, 0, 100, 0, 0)
		check(not cs.warm, cold_kind + " stays cold")
	# Unbuilt camp structures produce zero scores.
	var camp_pieces := {
		"kitchen": B.make("fire", B.HOME, Vector2i(0, 0)),
		"well": B.make("spring", B.HOME, Vector2i(8, 0)),
		"glasshouse": B.make("nursery", B.HOME, Vector2i(16, 0)),
		"mill": B.make("hay", B.HOME, Vector2i(24, 0)),
		"barn": B.make("lumber", B.HOME, Vector2i(0, 8)),
		"hall": B.make("camp", B.HOME, Vector2i(10, 8)),
	}
	var csnap := Zones.evaluate(B.HOME, camp_pieces, {}, 4, 100, 0, 0)
	check(csnap.happiness == 0 and csnap.comfort == 0 and csnap.raw_noise == 0 and csnap.greenery_power == 0 and not csnap.warm and csnap.sources.is_empty(), "old camp pieces yield 0")

	# Future IDs exist in Rules.BUILDINGS table, but only take effect once registered in Charter.
	for future_id: String in ["infirmary", "bathhouse", "plaza_fountain"]:
		var spec := Rules.building_spec(future_id)
		check(not spec.is_empty(), "future spec defined: " + future_id)
		var expected_active := C.BLOCKS.has(future_id) or C.PROJECTS.has(future_id)
		check(Rules.is_enabled_building(future_id) == expected_active, "future gating matches Charter: " + future_id)
		var fsnap := Zones.evaluate(B.HOME, _make_fixture({future_id: 1}), {}, 0, 100, 0, 0)
		if not expected_active:
			check(fsnap.happiness == 0 and fsnap.comfort == 0 and not fsnap.warm and fsnap.sources.is_empty(), "0.21 future ID has no effect: " + future_id)
		else:
			check(fsnap.sources.size() == 1, "registered building has effect: " + future_id)

	# Dorm counts as formal housing; camp does not.
	var dorm_mixed := Zones.evaluate(B.HOME, _make_fixture({"dorm": 1, "smeltery": 2}), {}, 0, 100, 0, 0)
	check(dorm_mixed.housing_count == 1 and dorm_mixed.archetype == "mixed", "dorm is formal housing -> mixed")
	var dorm_livable := Zones.evaluate(B.HOME, _make_fixture({"dorm": 1, "bakery": 1, "bookshop": 1, "commons_park": 1, "well": 1}), {}, 0, 100, 0, 0)
	check(dorm_livable.housing_count == 1 and dorm_livable.comfort == 15 and dorm_livable.happiness == 19 and dorm_livable.archetype == "livable", "dorm livable boundary 15/19")

	# Archetype boundaries and priority order.
	var poll_mixed := Zones.evaluate(B.HOME, _make_fixture({"cottage": 1, "compost": 2}), {}, 0, 100, 0, 0)
	check(poll_mixed.raw_noise == 0 and poll_mixed.net_pollution == 6 and poll_mixed.archetype == "mixed", "net_pollution>=5 triggers mixed")
	var not_mixed := Zones.evaluate(B.HOME, _make_fixture({"cottage": 1, "compost": 2, "tree": 1}), {}, 0, 100, 0, 0)
	check(not_mixed.net_pollution == 4 and not_mixed.archetype == "neutral", "net_pollution=4 stays neutral")
	var noise_blocks_livable := Zones.evaluate(B.HOME, _make_fixture({"cottage": 1, "bakery": 1, "bookshop": 1, "commons_park": 1, "well": 1, "mill": 1, "tree": 2}), {}, 0, 100, 0, 0)
	check(noise_blocks_livable.raw_noise == 3 and noise_blocks_livable.comfort >= 15 and noise_blocks_livable.happiness >= 15 and noise_blocks_livable.archetype == "neutral", "noise=3 blocks livable")
	var pastoral_short_ratio := Zones.evaluate(B.HOME, _make_fixture({"tree": 4}), {}, 0, 100, 0, 9)
	check(pastoral_short_ratio.archetype == "neutral", "9% soil fails pastoral")
	var pastoral_short_green := Zones.evaluate(B.HOME, _make_fixture({"tree": 3, "shrub": 1}), {}, 0, 100, 0, 10)
	check(pastoral_short_green.greenery_power == 7 and pastoral_short_green.archetype == "neutral", "green=7 fails pastoral")
	var pastoral_polluted := Zones.evaluate(B.HOME, _make_fixture({"tree": 4, "smeltery": 1, "compost": 2}), {}, 0, 100, 0, 10)
	check(pastoral_polluted.net_pollution > 0 and pastoral_polluted.archetype == "workshop", "polluted industry without housing is workshop")
	var mixed_beats_livable := Zones.evaluate(B.HOME, _make_fixture({"cottage": 1, "bakery": 1, "bookshop": 1, "commons_park": 1, "flower_shop": 2, "smeltery": 1}), {}, 0, 100, 0, 0)
	check(mixed_beats_livable.happiness >= 15 and mixed_beats_livable.comfort >= 15 and mixed_beats_livable.raw_noise == 6 and mixed_beats_livable.archetype == "mixed", "mixed beats livable")

	# Overlapping soil & tiles deduplicate cleanly; water tiles, meadow, loan, island soil excluded.
	var geom_board := B.new(false)
	var geom_pieces := {
		"t1": B.make("tile", B.HOME, Vector2i(0, 0)),
		"t2": B.make("tile", B.HOME, Vector2i(0, 0)), # duplicate cell
		"t_water": B.make("tile", B.HOME, Vector2i(20, 0)), # water column
		"s1": B.make("soil", B.HOME, Vector2i(0, 0)),
		"s2": B.make("soil", B.HOME, Vector2i(3, 0)), # overlaps 3x5 = 15 cells with s1 -> union = 45
		"m1": B.make("meadow", B.HOME, Vector2i(-20, 0)),
		"loan": B.make("soil", B.HOME, Vector2i(-10, 0)),
	}
	var gsnap := Zones.evaluate(B.HOME, geom_pieces, {}, 0, 100, -1, -1, {}, geom_board, B.HOME, true)
	check(is_equal_approx(gsnap.farm_ratio, 0.45), "soil union deduplicates and excludes meadow/loan: %.4f" % gsnap.farm_ratio)
	check(gsnap.road_bonus == 0, "1 unique land tile / 100 < 2.5%")
	var gsnap_40 := Zones.evaluate(B.HOME, geom_pieces, {}, 0, 40, -1, -1, {}, geom_board, B.HOME, true)
	check(gsnap_40.road_bonus == 1, "1 unique land tile / 40 == 2.5% (water+dup ignored)")

	# Island coast zone excludes soil even if soil exists on coast.
	var island_pieces := {"coast_0": B.make("soil", B.COAST, Vector2i(0, 0)), "t1": B.make("tree", B.COAST, Vector2i(5, 5))}
	var isnap := Zones.evaluate("isle_00", island_pieces, {}, 0, 100, 0, -1, {}, null, B.COAST, false)
	check(is_equal_approx(isnap.farm_ratio, 0.0) and isnap.greenery_power == 2, "island soil excluded from farm_ratio")

func open_land_exactness() -> void:
	var board := B.new(false)
	var home_scan := 0
	for y in range(B.HOUSE.position.y, B.HOUSE.end.y):
		for x in range(B.HOUSE.position.x, B.HOUSE.end.x):
			var p := Vector2i(x, y)
			if board.open_zone(B.HOME, p) and board.geology(B.HOME, p) != "水域":
				home_scan += 1
	check(Zones.compute_open_land(board, B.HOME) == home_scan and home_scan == 2232, "HOME open land exact: %d" % home_scan)

	for clear_list: Array in [[], [0], [0, 1, 7, 13, 23], range(24)]:
		board.clearings = clear_list.duplicate()
		var north_scan := 0
		for y in range(B.PLAIN.position.y, B.PLAIN.end.y):
			for x in range(B.PLAIN.position.x, B.PLAIN.end.x):
				var p := Vector2i(x, y)
				if board.open_zone(B.NORTH, p) and board.geology(B.NORTH, p) != "水域":
					north_scan += 1
		var fast := Zones.compute_open_land(board, B.NORTH)
		check(fast == north_scan, "NORTH open land (%d lots): fast=%d scan=%d" % [clear_list.size(), fast, north_scan])

func live_town_lifecycle_and_cache() -> void:
	start()
	var joy_before := t.joy
	var save_before := t.save()
	t.city.zones.reset_metrics()

	# Starter riverbank snapshot: 8 lanterns (6 happy, 8 comfort, warm=true), 180 tiles (road=3), 6 soil (180/2232).
	var home0 := t.city.zone_snapshot(t, B.HOME)
	_verify_schema_and_invariants(home0, "starter home")
	check(home0.happiness == 6 and home0.comfort == 11 and home0.road_bonus == 3, "starter home 6/11 road 3")
	check(home0.decor_happiness == 6 and home0.decor_comfort == 8 and home0.warm, "starter lanterns active")
	check(is_equal_approx(home0.farm_ratio, 180.0 / 2232.0), "starter 6 soil beds, 3 meadows excluded")
	check(home0.housing_count == 0 and home0.industry_count == 0 and home0.archetype == "neutral", "starter archetype neutral")
	check(t.joy == joy_before and t.save() == save_before, "snapshot does not mutate town or joy")
	check(t.city._routes.is_empty(), "snapshot never triggers pathfinding routes")

	# Cache hit + caller anti-pollution.
	var hits_before := t.city.zones.cache_hits
	var misses_before := t.city.zones.cache_misses
	var home1 := t.city.zone_snapshot(t, B.HOME)
	check(home1 == home0 and t.city.zones.cache_hits == hits_before + 1 and t.city.zones.cache_misses == misses_before, "same-condition cache hit")
	home1["happiness"] = -9999
	home1["archetype"] = "corrupted"
	home1.sources[0]["happy"] = -8888
	home1.sources.clear()
	var home2 := t.city.zone_snapshot(t, B.HOME)
	check(home2 == home0 and home2.happiness == 6 and home2.sources.size() == home0.sources.size(), "caller mutation cannot pollute cache")
	check(t.city.zones.cache_hits == hits_before + 2, "still hits unpolluted cache")

	# Construction exclusion: well in-progress gives 0; completed gives +2 comfort.
	boost()
	build_now("kitchen")
	var after_kitchen := t.city.zone_snapshot(t, B.HOME)
	check(after_kitchen.happiness == 8 and after_kitchen.raw_noise == 1 and after_kitchen.comfort == 10, "kitchen adds +2 happy, +1 noise")
	good(t.build("well"), "start well")
	var during_well := t.city.zone_snapshot(t, B.HOME)
	check(during_well.comfort == after_kitchen.comfort and "well" in t.projects, "well under construction excluded")
	t.projects["well"].remaining = 0
	good(t.complete_project("well"), "finish well")
	var after_well := t.city.zone_snapshot(t, B.HOME)
	check(after_well.comfort == after_kitchen.comfort + 2, "completed well adds +2 comfort")

	# Project A completes while Project B starts (same projects.size() == 1) must refresh.
	var p_a_res := t.build("commons_park", B.make("commons_park", B.HOME, Vector2i(25, -17)))
	good(p_a_res, "start park A")
	var id_a: String = p_a_res.target
	var snap_a_pending := t.city.zone_snapshot(t, B.HOME)
	check(snap_a_pending.greenery_power == 0, "park A pending excluded")
	t.projects[id_a].remaining = 0
	good(t.complete_project(id_a), "finish park A")
	var p_b_res := t.build("bookshop", B.make("bookshop", B.HOME, Vector2i(35, -17)))
	good(p_b_res, "start bookshop B")
	var id_b: String = p_b_res.target
	check(t.projects.size() == 1, "same project count 1")
	var misses_pre_swap := t.city.zones.cache_misses
	var snap_a_done_b_pending := t.city.zone_snapshot(t, B.HOME)
	check(t.city.zones.cache_misses == misses_pre_swap + 1, "cache refreshed after A done + B started")
	check(snap_a_done_b_pending.greenery_power == 3 and snap_a_done_b_pending.happiness == snap_a_pending.happiness + 4, "park A counted, bookshop B excluded")

	# Direct synthetic same-revision, same-project-count swap (proves key tracks IDs, not size).
	var saved_proj_b: Dictionary = t.projects[id_b].duplicate(true)
	var misses_direct := t.city.zones.cache_misses
	t.projects.erase(id_b)
	t.projects[id_a] = saved_proj_b
	check(t.projects.size() == 1, "synthetic same project count 1")
	var snap_swapped := t.city.zone_snapshot(t, B.HOME)
	check(t.city.zones.cache_misses == misses_direct + 1, "same revision & same project count still invalidates on ID change")
	check(snap_swapped.greenery_power == 0 and snap_swapped.happiness == snap_a_pending.happiness + 6, "id_b now counted, id_a excluded")
	# Restore real project state and complete B.
	t.projects.erase(id_a)
	t.projects[id_b] = saved_proj_b
	t.projects[id_b].remaining = 0
	good(t.complete_project(id_b), "finish bookshop B")

	# Decor, paving, reclamation, housing swap, season, upgrade revision all invalidate cache.
	var m := t.city.zones.cache_misses
	var tree_res := t.decorate(B.make("tree", B.HOME, Vector2i(25, -4)))
	good(tree_res, "add tree")
	var s_tree := t.city.zone_snapshot(t, B.HOME)
	check(t.city.zones.cache_misses == m + 1 and s_tree.greenery_power == 5, "decor invalidates")

	m = t.city.zones.cache_misses
	good(t.decorate(B.make("tile", B.HOME, Vector2i(25, 0))), "add tile")
	var _s_tile := t.city.zone_snapshot(t, B.HOME)
	check(t.city.zones.cache_misses == m + 1, "paving invalidates")

	# Reclaiming a north lot invalidates North open_land & farm_ratio.
	var north_before := t.city.zone_snapshot(t, B.NORTH)
	check(is_equal_approx(north_before.farm_ratio, 0.0), "north starts with 0 farm_ratio")
	m = t.city.zones.cache_misses
	lot_now(0)
	var north_after := t.city.zone_snapshot(t, B.NORTH)
	check(t.city.zones.cache_misses == m + 1, "reclaim invalidates north")
	check(is_equal_approx(north_after.farm_ratio, 480.0 / (4752.0 + 1764.0)), "north lot 0 adds 16 soil beds")

	# Housing swap (assign) invalidates cache.
	var c1: String = t.build("cottage", B.make("cottage", B.NORTH, Vector2i(31, 103))).target
	t.projects[c1].remaining = 0
	good(t.complete_project(c1), "cottage 1")
	var c2: String = t.build("cottage", B.make("cottage", B.NORTH, Vector2i(42, 103))).target
	t.projects[c2].remaining = 0
	good(t.complete_project(c2), "cottage 2")
	var _n_pre_assign := t.city.zone_snapshot(t, B.NORTH)
	m = t.city.zones.cache_misses
	good(t.city.assign(t, t.staff.roster[0], c2, t.staff.roster[2]), "swap housing")
	var _n_post_assign := t.city.zone_snapshot(t, B.NORTH)
	check(t.city.zones.cache_misses == m + 1, "housing assign invalidates cache")

	# Season change invalidates cache.
	t.day = 14
	var _spring_snap := t.city.zone_snapshot(t, B.HOME)
	m = t.city.zones.cache_misses
	t.day = 15 # Summer day 1
	var _summer_snap := t.city.zone_snapshot(t, B.HOME)
	check(t.city.zones.cache_misses == m + 1, "season change invalidates cache")

	# Upgrade revision invalidates cache.
	m = t.city.zones.cache_misses
	t.city.zones.bump_upgrade_revision()
	var _up_snap := t.city.zone_snapshot(t, B.HOME)
	check(t.city.zones.cache_misses == m + 1, "upgrade revision invalidates cache")

	# Disabled cafe retains landscape stats while seats == 0.
	build_now("mill")
	var cafe_id: String = t.build("cafe", B.make("cafe", B.NORTH, Vector2i(53, 103))).target
	t.projects[cafe_id].remaining = 0
	good(t.complete_project(cafe_id), "finish cafe")
	var north_with_cafe := t.city.zone_snapshot(t, B.NORTH)
	check(north_with_cafe.warm and north_with_cafe.happiness == 8, "cafe warm +8 happy in north")
	good(t.remove("kitchen", true), "pack kitchen")
	check(t.city.plan(t).venues[cafe_id].capacity == 0, "disabled cafe has 0 seats")
	var north_cafe_disabled := t.city.zone_snapshot(t, B.NORTH)
	check(north_cafe_disabled.warm and north_cafe_disabled.happiness == 8 and north_cafe_disabled.comfort == north_with_cafe.comfort, "disabled cafe retains landscape stats")

	# Camp residency & dorm in live town + cross-zone hall relocation.
	start()
	unlock()
	build_now("smeltery")
	build_now("mill")
	var home_camp_blocked := t.city.zone_snapshot(t, B.HOME)
	check(t.city.plan(t).camp == 4 and home_camp_blocked.industry_count == 2 and home_camp_blocked.archetype == "neutral", "camp residents block workshop in home")
	# Move hall to north: home now has 0 camp residents -> workshop!
	var hall_move_preview_home := t.city.zone_preview(t, B.HOME, {"hall": B.make("hall", B.NORTH, Vector2i(31, 103))})
	check(hall_move_preview_home.archetype == "workshop", "preview moving hall away unlocks home workshop")
	# Or house all 4 students in North apartments -> home camp_residents becomes 0 -> workshop!
	var apt_preview_home := t.city.zone_preview(t, B.HOME, {"__apt__": B.make("apartments", B.NORTH, Vector2i(31, 103))})
	check(apt_preview_home.archetype == "workshop", "preview housing all students in north frees home workshop")
	var apt_id: String = t.build("apartments", B.make("apartments", B.NORTH, Vector2i(31, 103))).target
	t.projects[apt_id].remaining = 0
	good(t.complete_project(apt_id), "build north apartments")
	var home_workshop := t.city.zone_snapshot(t, B.HOME)
	check(t.city.plan(t).camp == 0 and home_workshop.archetype == "workshop", "live home becomes workshop once camp empties")
	# Packing north apartments sends students back to hall in home -> home loses workshop!
	var pack_apt_preview := t.city.zone_preview(t, B.HOME, {}, [apt_id])
	check(pack_apt_preview.archetype == "neutral", "preview packing north apartments refills home camp")
	# Adding dorm in home -> housing_count == 1 -> mixed!
	var dorm_preview := t.city.zone_preview(t, B.HOME, {"dorm": B.make("dorm", B.HOME, Vector2i(34, -5))})
	check(dorm_preview.housing_count == 1 and dorm_preview.archetype == "mixed", "preview dorm in industrial home -> mixed")
	build_now("dorm")
	var home_with_dorm := t.city.zone_snapshot(t, B.HOME)
	check(home_with_dorm.housing_count == 1 and home_with_dorm.archetype == "mixed", "built dorm matches preview")

	# Non-residential views (sea, mine, island ID) do not corrupt home/north or create fake zones.
	var snap_home_ref := t.city.zone_snapshot(t, B.HOME)
	var snap_north_ref := t.city.zone_snapshot(t, B.NORTH)
	var before_isle := t.save()
	var isle_snap := t.city.zone_snapshot(t, "isle_00")
	_verify_schema_and_invariants(isle_snap, "unsettled island")
	check(isle_snap.zone == "isle_00" and isle_snap.archetype == "neutral" and isle_snap.sources.is_empty(), "island ID interface works cleanly")
	check(t.save() == before_isle, "island query does not mutate sea.camps or save")
	t.mine = {"code": "copper", "step": 1, "ore": {}, "nodes": ["left"], "detour": false, "route": "main"}
	check(t.city.zone_snapshot(t, B.HOME) == snap_home_ref and t.city.zone_snapshot(t, B.NORTH) == snap_north_ref, "mine state does not affect zones")
	t.mine = {}

func preview_operations_and_save_roundtrip() -> void:
	start()
	unlock()
	var base_save := t.save()
	var next_id_before := t.layout._next_id

	# 1. New building with temp ID (and empty-string fallback).
	var new_site := B.make("commons_park", B.HOME, Vector2i(25, -17))
	var pv_new := t.city.zone_preview(t, B.HOME, {"__preview__": new_site})
	var pv_empty_id := t.city.zone_preview(t, B.HOME, {"": new_site})
	check(pv_new.happiness == pv_empty_id.happiness and pv_new.comfort == pv_empty_id.comfort and pv_new.greenery_power == 3, "new preview matches across temp IDs")
	check(t.layout._next_id == next_id_before and t.save() == base_save, "new preview never calls uid() or edits town")

	# Build real commons_park and verify live snapshot matches preview.
	var park_id: String = t.build("commons_park", new_site).target
	t.projects[park_id].remaining = 0
	good(t.complete_project(park_id), "real park")
	var live_park := t.city.zone_snapshot(t, B.HOME)
	check(live_park.happiness == pv_new.happiness and live_park.comfort == pv_new.comfort and live_park.greenery_power == pv_new.greenery_power, "live park matches preview")

	# 2. In-place upgrade preview (hay -> mill) vs real build.
	var mill_site := t.layout.candidate("mill")
	var pre_mill_save := t.save()
	var pv_mill := t.city.zone_preview(t, B.HOME, {"mill": mill_site})
	check(pv_mill.raw_noise == live_park.raw_noise + 3 and pv_mill.comfort == live_park.comfort - 3, "in-place upgrade preview hay->mill")
	check(t.save() == pre_mill_save, "upgrade preview preserves save")
	build_now("mill")
	var live_mill := t.city.zone_snapshot(t, B.HOME)
	check(live_mill.raw_noise == pv_mill.raw_noise and live_mill.comfort == pv_mill.comfort, "live mill matches preview")

	# 3. In-place rotation preview.
	var rot_site: Dictionary = t.layout.pieces[park_id].duplicate()
	rot_site.turn = (int(rot_site.turn) + 1) % 4
	var pre_rot_save := t.save()
	var pv_rot := t.city.zone_preview(t, B.HOME, {park_id: rot_site})
	check(pv_rot.happiness == live_mill.happiness and pv_rot.comfort == live_mill.comfort and pv_rot.greenery_power == live_mill.greenery_power, "rotation does not double count")
	check(t.save() == pre_rot_save, "rotation preview preserves save")

	# 4. Cross-zone move preview (park home -> north): check BOTH zones!
	var north_park := B.make("commons_park", B.NORTH, Vector2i(31, 103))
	var pre_move_save := t.save()
	var pv_leave_home := t.city.zone_preview(t, B.HOME, {park_id: north_park})
	var pv_enter_north := t.city.zone_preview(t, B.NORTH, {park_id: north_park})
	check(pv_leave_home.happiness == live_mill.happiness - 4 and pv_leave_home.greenery_power == 0, "cross-zone preview removes from home")
	check(pv_enter_north.happiness == 4 and pv_enter_north.comfort == 6 and pv_enter_north.greenery_power == 3, "cross-zone preview adds to north")
	check(t.save() == pre_move_save, "cross-zone preview preserves save")
	good(t.move(park_id, north_park), "real move home->north")
	check(t.city.zone_snapshot(t, B.HOME).happiness == pv_leave_home.happiness and t.city.zone_snapshot(t, B.HOME).greenery_power == 0, "real home matches leave preview")
	check(t.city.zone_snapshot(t, B.NORTH).happiness == pv_enter_north.happiness and t.city.zone_snapshot(t, B.NORTH).comfort == pv_enter_north.comfort, "real north matches enter preview")

	# 5. Cross-zone swap preview (Renovation.swap between home bookshop and north park).
	var book_id: String = t.build("bookshop", B.make("bookshop", B.HOME, Vector2i(25, -17))).target
	t.projects[book_id].remaining = 0
	good(t.complete_project(book_id), "real bookshop in home")
	var paired := Edit.swap(t.layout, book_id, park_id)
	check(paired.size() == 2, "swap plan has both sites")
	var pre_swap_save := t.save()
	var pv_swap_home := t.city.zone_preview(t, B.HOME, paired)
	var pv_swap_north := t.city.zone_preview(t, B.NORTH, paired)
	check(pv_swap_home.greenery_power == 3 and pv_swap_north.greenery_power == 0, "swap transfers greenery across zones")
	check(pv_swap_north.happiness == 6 and pv_swap_north.comfort == 4, "swap transfers bookshop to north")
	check(t.save() == pre_swap_save, "swap preview preserves save")
	good(t.renovate(paired), "real swap")
	check(t.city.zone_snapshot(t, B.HOME) == pv_swap_home and t.city.zone_snapshot(t, B.NORTH) == pv_swap_north, "real swap matches preview in both zones")

	# 6. Packing preview (removed = [park_id]) vs real remove(store=true).
	var pre_pack_save := t.save()
	var pv_pack := t.city.zone_preview(t, B.HOME, {}, [park_id])
	check(pv_pack.greenery_power == 0 and t.save() == pre_pack_save, "pack preview removes park cleanly")
	var stored_park_site: Dictionary = t.layout.pieces[park_id].duplicate()
	good(t.remove(park_id, true), "real pack park")
	check(t.city.zone_snapshot(t, B.HOME) == pv_pack, "real pack matches preview")

	# 7. Restore-from-storage preview vs real move from storage.
	var pre_restore_save := t.save()
	var pv_restore := t.city.zone_preview(t, B.HOME, {park_id: stored_park_site})
	check(pv_restore.greenery_power == 3 and t.save() == pre_restore_save, "restore preview restores park cleanly")
	good(t.move(park_id, stored_park_site), "real restore park")
	check(t.city.zone_snapshot(t, B.HOME) == pv_restore, "real restore matches preview")

	# 8. Save/load roundtrip: nothing added to save(), snapshots re-derive identically.
	var snap_home_pre := t.city.zone_snapshot(t, B.HOME)
	var snap_north_pre := t.city.zone_snapshot(t, B.NORTH)
	var saved_dict := t.save()
	check(not saved_dict.city.has("zones") and not saved_dict.city.has("zone_stats"), "zone cache/snapshots never enter save()")
	save_load()
	check(t.city.zone_snapshot(t, B.HOME) == snap_home_pre, "home snapshot re-derives identically after load")
	check(t.city.zone_snapshot(t, B.NORTH) == snap_north_pre, "north snapshot re-derives identically after load")

func preview_soil_and_paving_deltas() -> void:
	start()
	unlock()
	var base_home := t.city.zone_snapshot(t, B.HOME)
	var base_north := t.city.zone_snapshot(t, B.NORTH)
	var before_save := t.save()

	# Packing one home soil bed reduces farm_ratio by 30 / 2232.
	var pv_pack_soil := t.city.zone_preview(t, B.HOME, {}, ["plot0"])
	check(is_equal_approx(pv_pack_soil.farm_ratio, 150.0 / 2232.0), "preview packing 1 home soil bed")
	# Moving a home soil bed to north updates both home (-30) and north (+30).
	var moved_soil := B.make("soil", B.NORTH, Vector2i(-104, 57))
	var pv_soil_leave := t.city.zone_preview(t, B.HOME, {"plot0": moved_soil})
	var pv_soil_enter := t.city.zone_preview(t, B.NORTH, {"plot0": moved_soil})
	check(is_equal_approx(pv_soil_leave.farm_ratio, 150.0 / 2232.0), "cross-zone soil move leaves home")
	# Note: (-104, 57) overlaps with n0_0 at (-104, 57), so union must NOT double-count!
	check(is_equal_approx(pv_soil_enter.farm_ratio, base_north.farm_ratio), "overlapping soil preview does not double-count")
	# Placing a non-overlapping soil bed on open cleared north land adds 30 cells.
	var free_north_soil := B.make("soil", B.NORTH, Vector2i(-105, 88))
	var pv_soil_new := t.city.zone_preview(t, B.NORTH, {"__soil__": free_north_soil})
	check(is_equal_approx(pv_soil_new.farm_ratio, (480.0 + 30.0) / (4752.0 + 1764.0)), "non-overlapping north soil adds 30 cells")
	# Loan field ID is always excluded in preview too.
	var pv_loan := t.city.zone_preview(t, B.NORTH, {"loan": B.make("soil", B.NORTH, Vector2i(22, 109))})
	check(is_equal_approx(pv_loan.farm_ratio, base_north.farm_ratio), "loan soil excluded in preview")
	# Meadow is always excluded in preview.
	var pv_meadow := t.city.zone_preview(t, B.NORTH, {"__m__": B.make("meadow", B.NORTH, Vector2i(-105, 88))})
	check(is_equal_approx(pv_meadow.farm_ratio, base_north.farm_ratio), "meadow excluded in preview")

	# Paving preview: adding 44 open-land tiles in home brings 180 -> 224 (>= 10% of 2232 -> road_bonus 4).
	var new_tiles: Dictionary = {}
	var n_added := 0
	for x in range(25, 42):
		for y in range(-17, -12):
			if t.layout._floors[B.HOME].has(Vector2i(x, y)):
				continue
			new_tiles["__t_%d__" % n_added] = B.make("tile", B.HOME, Vector2i(x, y))
			n_added += 1
			if n_added >= 44:
				break
		if n_added >= 44:
			break
	var pv_road4 := t.city.zone_preview(t, B.HOME, new_tiles)
	check(base_home.road_bonus == 3 and pv_road4.road_bonus == 4 and pv_road4.comfort == base_home.comfort + 1, "preview adding 44 tiles reaches road_bonus 4")
	# Adding duplicate tile on existing paved cell or on water does not increase road_bonus.
	var existing_cell: Vector2i = t.layout._floors[B.HOME].keys()[0]
	var pv_dup_water := t.city.zone_preview(t, B.HOME, {
		"__dup__": B.make("tile", B.HOME, existing_cell),
		"__water__": B.make("tile", B.HOME, Vector2i(20, 0)),
	})
	check(pv_dup_water.road_bonus == base_home.road_bonus and pv_dup_water.comfort == base_home.comfort, "duplicate/water tiles ignored in preview")
	# Removing all 180 tiles drops road_bonus to 0.
	var all_tile_ids: Array = t.layout._floors[B.HOME].values()
	var pv_no_road := t.city.zone_preview(t, B.HOME, {}, all_tile_ids)
	check(pv_no_road.road_bonus == 0 and pv_no_road.comfort == base_home.comfort - 3, "preview removing all home tiles drops road_bonus to 0")
	check(t.save() == before_save, "all soil/paving previews leave save untouched")

func legacy_campaign_samples() -> void:
	for id: String in Terms.LIST:
		start()
		var source := Terms.file(id)
		check(sim.load_from_file(source), "load sample " + id)
		t = sim.township
		var before := t.save()
		var h_snap := t.city.zone_snapshot(t, B.HOME)
		var n_snap := t.city.zone_snapshot(t, B.NORTH)
		_verify_schema_and_invariants(h_snap, "sample %s home" % id)
		_verify_schema_and_invariants(n_snap, "sample %s north" % id)
		var pv := t.city.zone_preview(t, B.HOME, {"__p__": B.make("bakery", B.HOME, Vector2i(25, -17))})
		_verify_schema_and_invariants(pv, "sample %s preview" % id)
		check(pv.happiness == h_snap.happiness + 9, "sample %s bakery preview +9 happy" % id)
		check(t.save() == before, "sample %s save unchanged" % id)
		save_load()
		check(t.city.zone_snapshot(t, B.HOME) == h_snap, "sample %s home survives save_load" % id)
		check(t.city.zone_snapshot(t, B.NORTH) == n_snap, "sample %s north survives save_load" % id)
		if id == "campus":
			print("SAMPLE_SNAPSHOT_FOR_C campus.home=", JSON.stringify(h_snap))
			print("SAMPLE_SNAPSHOT_FOR_C campus.north=", JSON.stringify(n_snap))

func _percentile(sorted_vals: Array, p: float) -> float:
	if sorted_vals.is_empty():
		return 0.0
	var idx := clampi(ceili(sorted_vals.size() * p) - 1, 0, sorted_vals.size() - 1)
	return float(sorted_vals[idx])

func timing_smoke_probe() -> void:
	# Non-gating performance probe (reports latency and cache hits without machine-specific thresholds).
	start()
	check(sim.load_from_file(Terms.file("campus")), "load campus for timing")
	t = sim.township
	t.city.zones.reset_metrics()
	var _warm_h := t.city.zone_snapshot(t, B.HOME)
	var _warm_n := t.city.zone_snapshot(t, B.NORTH)
	var n_samples := 200
	var idle_us: Array = []
	for _i in n_samples:
		var t0 := Time.get_ticks_usec()
		var _s := t.city.zone_snapshot(t, B.NORTH)
		idle_us.append(Time.get_ticks_usec() - t0)
	var idle_hits := t.city.zones.cache_hits
	var drag_us: Array = []
	var idx_hits_before := t.city.zones.index_hits
	for i in n_samples:
		var spot := B.make("bakery", B.NORTH, Vector2i(30 + (i % 40), 103 + int(i / 40.0)))
		var t0 := Time.get_ticks_usec()
		var _p := t.city.zone_preview(t, B.NORTH, {"__drag__": spot})
		drag_us.append(Time.get_ticks_usec() - t0)
	var drag_idx_hits := t.city.zones.index_hits - idx_hits_before
	idle_us.sort()
	drag_us.sort()
	check(idle_hits == n_samples, "idle queries 100%% cache hit (%d/%d)" % [idle_hits, n_samples])
	check(drag_idx_hits == n_samples, "drag preview 100%% base-index hit (%d/%d)" % [drag_idx_hits, n_samples])
	check(t.city.zones.open_land_misses <= 2, "open land never rescanned during drag")
	print("BENCH_SUMMARY samples=%d idle_p50=%.1fus idle_p95=%.1fus drag_p50=%.1fus drag_p95=%.1fus idle_hits=%d drag_index_hits=%d" % [
		n_samples, _percentile(idle_us, 0.5), _percentile(idle_us, 0.95),
		_percentile(drag_us, 0.5), _percentile(drag_us, 0.95), idle_hits, drag_idx_hits
	])

func run():
	SLOT = "user://qa_zone_stats.json"
	csv_fixtures()
	pure_rules_and_boundaries()
	open_land_exactness()
	live_town_lifecycle_and_cache()
	preview_operations_and_save_roundtrip()
	preview_soil_and_paving_deltas()
	legacy_campaign_samples()
	timing_smoke_probe()
	if is_instance_valid(sim):
		sim.free()
	for ext: String in ["", ".previous", ".writing"]:
		if FileAccess.file_exists(SLOT + ext):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT + ext))
	print("PASS" if errors == 0 else "FAIL", " zone_stats ", tests - errors, "/", tests)
	quit(errors)
