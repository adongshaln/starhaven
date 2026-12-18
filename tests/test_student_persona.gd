extends SceneTree

## Standalone headless verification suite for P (StudentPersona + TownMessages + persona.json).
## Covers: lazy loading, all 281 StudentRegistry records, 14 core overrides, same-base outfit
## inheritance, Charter aliases, unknown students/tags, non-participation, 3-day rolling window
## boundaries, simultaneous like+dislike conflict precedence, single-multiplier & gourmet hungry
## math, TownMessages deduplication / 25% reproducible RNG-isolated sampling / 28-entry ring
## buffer / W text fallback / save-restore recomputation, and roster/gacha immutability.

const Registry = preload("res://scripts/settlement/StudentRegistry.gd")
const Persona = preload("res://scripts/settlement/StudentPersona.gd")
const Messages = preload("res://scripts/settlement/TownMessages.gd")
const C = preload("res://scripts/settlement/Charter.gd")
const Sim = preload("res://scripts/sim/LifeSimEngine.gd")
const Town = preload("res://scripts/settlement/Town.gd")

const SLOT: String = "user://qa_student_persona.json"
const VALID_TAGS: Array[String] = [
	"sweet_tooth", "quiet_bookworm", "outdoor_active",
	"gamer_indoor", "gourmet", "craft_maker",
]
const VALID_DISLIKES: Array[String] = [
	"no_sweet_streak", "high_noise_home", "frequent_heavy_work",
	"indoor_streak", "heavy_farm_streak", "early_overtime",
	"missed_meal", "idle_streak",
]

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("[FAIL] ", msg)


func _cleanup_slot() -> void:
	for ext: String in ["", ".previous", ".writing"]:
		var path: String = SLOT + ext
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _run() -> void:
	print("=== TEST STUDENT PERSONA & TOWN MESSAGES ===")
	_test_case1_lazy_load_and_readonly_isolation()
	_test_case2_all_281_and_14_core_overrides()
	_test_case3_variants_aliases_and_offline_fallbacks()
	_test_case4_six_personas_and_exact_math()
	_test_case5_rolling_window_and_conflict_rules()
	_test_case6_town_messages_and_save_recompute()

	_cleanup_slot()
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	if _failed > 0:
		print("FAIL student_persona %d/%d" % [_passed, _passed + _failed])
		quit(1)
	else:
		print("PASS student_persona %d/%d" % [_passed, _passed + _failed])
		quit(0)


func _test_case1_lazy_load_and_readonly_isolation() -> void:
	print("[Case 1] Lazy loading, cache anti-pollution, and roster/gacha immutability")
	Persona.reset_cache()
	_check(not Persona.is_loaded(), "StudentPersona is not loaded before first use")

	var p0: Dictionary = Persona.profile("kazusa_band")
	_check(Persona.is_loaded(), "StudentPersona loads lazily on first profile() call")
	_check(Array(p0.likes) == ["sweet_tooth"], "kazusa_band likes sweet_tooth")

	# Mutating caller copy must not pollute internal cache.
	(p0.likes as Array).append("hacked_tag")
	p0["noise_sensitivity"] = 99.0
	(p0.reasons as Array).clear()
	var p1: Dictionary = Persona.profile("kazusa_band")
	_check(Array(p1.likes) == ["sweet_tooth"], "cache likes immutable against caller edits")
	_check(is_equal_approx(float(p1.noise_sensitivity), 1.0), "cache sensitivity immutable")
	_check(not (p1.reasons as Array).is_empty(), "cache reasons immutable")

	# Previewing all 281 profiles + feedback must not create residents or touch gacha/roster/save.
	var sim: Sim = Sim.new()
	root.add_child(sim)
	sim.begin_four_seasons(23001, "偏好只读镇")
	var t: Town = sim.township
	var roster_before: Array = t.staff.roster.duplicate()
	var residents_before: Array = sim.residents.keys()
	var profiles_before: Array = sim.profiles.keys()
	var gacha_before: Dictionary = t.gacha.save()
	var town_save_before: Dictionary = t.save()
	var weather_before: Array[String] = []
	for d: int in range(1, 15):
		weather_before.append(t.forecast(d))

	for sid: String in Registry.get_all_ids():
		var pr: Dictionary = Persona.profile(sid)
		_check(pr.has_all(["likes", "dislikes", "noise_sensitivity", "reasons"]), "profile shape for " + sid)
		var _fb: Dictionary = Persona.feedback(sid, {
			"kind": "leisure",
			"tags": ["sweet"],
			"job": "",
			"day": 1,
			"context": {"building": "bakery", "mood": 5, "relief": 4},
		})

	_check(t.staff.roster == roster_before, "evaluating 281 students never alters roster")
	_check(sim.residents.keys() == residents_before, "evaluating 281 students never spawns residents")
	_check(sim.profiles.keys() == profiles_before, "evaluating 281 students never creates ChibiProfiles")
	_check(t.gacha.save() == gacha_before, "evaluating 281 students never alters gacha state")
	_check(t.save() == town_save_before, "evaluating 281 students never alters town save")
	var weather_after: Array[String] = []
	for d: int in range(1, 15):
		weather_after.append(t.forecast(d))
	_check(weather_after == weather_before, "evaluating 281 students never perturbs weather")
	sim.free()


func _test_case2_all_281_and_14_core_overrides() -> void:
	print("[Case 2] All 281 students, 14 core overrides, club aliases, and sensitivity precedence")
	var ids: PackedStringArray = Registry.get_all_ids()
	_check(ids.size() == 281, "Registry exposes all 281 students (got %d)" % ids.size())

	var core_ids: Array[String] = []
	var by_base: Dictionary = {}
	var tag_counts: Dictionary = {}
	var neutral_count: int = 0

	for sid: String in ids:
		var entry: Dictionary = Registry.get_entry(sid)
		var prof: Dictionary = Persona.profile(sid)
		_check(bool(prof.get("known", false)), "known student: " + sid)
		_check(str(prof.get("id", "")) == sid, "profile preserves exact id: " + sid)
		_check(str(prof.get("base", "")) == str(entry.get("base", "")), "preserves base: " + sid)
		_check(str(prof.get("variant", "")) == str(entry.get("variant", "")), "preserves variant: " + sid)
		_check(prof.likes is Array and prof.dislikes is Array and prof.reasons is Array, "typed fields: " + sid)
		_check(not (prof.reasons as Array).is_empty(), "explainable reasons non-empty: " + sid)
		var sens: float = float(prof.noise_sensitivity)
		_check(is_finite(sens) and sens >= 0.5 and sens <= 1.5, "sensitivity in [0.5, 1.5] for %s (%.2f)" % [sid, sens])
		for t_var: Variant in (prof.likes as Array):
			var t_str: String = str(t_var)
			_check(t_str in VALID_TAGS, "valid like tag %s on %s" % [t_str, sid])
			tag_counts[t_str] = int(tag_counts.get(t_str, 0)) + 1
		for d_var: Variant in (prof.dislikes as Array):
			_check(str(d_var) in VALID_DISLIKES, "valid dislike %s on %s" % [str(d_var), sid])
		if (prof.likes as Array).is_empty():
			neutral_count += 1
		if bool(entry.get("is_core", false)):
			core_ids.append(sid)
		var base_name: String = str(entry.get("base", ""))
		if not by_base.has(base_name):
			by_base[base_name] = []
		(by_base[base_name] as Array).append(prof)

	_check(core_ids.size() == 14, "Found all 14 is_core students (got %d)" % core_ids.size())
	_check(by_base.size() == 152, "Found all 152 unique bases (got %d)" % by_base.size())
	for tag: String in VALID_TAGS:
		_check(int(tag_counts.get(tag, 0)) >= 10, "Tag %s covers multiple students (%d)" % [tag, int(tag_counts.get(tag, 0))])
	_check(neutral_count > 0 and neutral_count < 281, "Conservative neutral fallback count sane (%d)" % neutral_count)

	# Verify all 14 core overrides exist, have evidence, and match expected sensitivity/tags.
	var expected_core: Dictionary = {
		"arisu_maid": {"likes": ["gamer_indoor"], "sens": 1.0},
		"midori_maid": {"likes": ["gamer_indoor", "quiet_bookworm"], "sens": 1.2},
		"momoi_maid": {"likes": ["gamer_indoor"], "sens": 1.0},
		"noa_pajama": {"likes": ["quiet_bookworm"], "sens": 1.5},
		"yuuka_pajama": {"likes": ["quiet_bookworm"], "sens": 1.5},
		"kisaki": {"likes": ["quiet_bookworm"], "sens": 1.5},
		"kazusa_band": {"likes": ["sweet_tooth"], "sens": 1.0},
		"mari_idol": {"likes": ["quiet_bookworm"], "sens": 1.5},
		"mika": {"likes": ["sweet_tooth"], "sens": 1.0},
		"ako_dress": {"likes": ["quiet_bookworm"], "sens": 1.5},
		"aru_dress": {"likes": ["sweet_tooth"], "sens": 1.0},
		"hina_dress": {"likes": ["quiet_bookworm"], "sens": 1.5},
		"hoshino": {"likes": ["sweet_tooth", "outdoor_active"], "sens": 1.0},
		"shiroko_riding": {"likes": ["outdoor_active"], "sens": 0.8},
	}
	for cid: String in core_ids:
		_check(Persona.has_override(cid), "Core override exists for " + cid)
		var cp: Dictionary = Persona.profile(cid)
		var exp: Dictionary = expected_core[cid]
		_check(cp.likes == exp.likes, "Core %s likes=%s expected %s" % [cid, str(cp.likes), str(exp.likes)])
		_check(is_equal_approx(float(cp.noise_sensitivity), float(exp.sens)), "Core %s sensitivity=%.2f expected %.2f" % [cid, float(cp.noise_sensitivity), float(exp.sens)])
		_check(str(cp.message_id) == cid, "Core %s message_id matches id" % cid)
		var has_override_reason: bool = false
		for r_var: Variant in (cp.reasons as Array):
			var r: Dictionary = r_var as Dictionary
			if str(r.get("layer", "")) == "override" and not str(r.get("detail", "")).is_empty():
				has_override_reason = true
		_check(has_override_reason, "Core %s has explainable override evidence" % cid)

	# Sensitivity priority: explicit override -> club primary tag -> neutral 1.0.
	# yuuka_pajama explicit 1.5 overrides skill=机械; hoshino explicit 1.0 overrides 对策委员会 0.8.
	_check(is_equal_approx(Persona.noise_sensitivity("ba_hare"), 0.5), "ba_hare club 真理社(craft_maker 0.5) beats gamer_indoor hobby")
	_check(is_equal_approx(Persona.noise_sensitivity("ba_hanako"), 1.5), "ba_hanako club 补习部(quiet_bookworm 1.5) beats outdoor_active hobby")
	_check(is_equal_approx(Persona.noise_sensitivity("ba_natsu"), 1.0), "ba_natsu club 甜点部(sweet_tooth 1.0) beats quiet_bookworm hobby")
	_check(is_equal_approx(Persona.noise_sensitivity("ba_sumire"), 0.8), "ba_sumire club 健身部(outdoor_active) -> 0.8")
	_check(is_equal_approx(Persona.noise_sensitivity("ba_fuuka"), 1.0), "ba_fuuka club 供餐部(gourmet) -> 1.0")
	_check(is_equal_approx(Persona.noise_sensitivity("ba_utaha"), 0.5), "ba_utaha club 工程部(craft_maker) -> 0.5")
	_check(is_equal_approx(Persona.noise_sensitivity("ba_kotone"), 1.0), "ba_kotone multi-hobby without mapped club -> neutral 1.0")
	_check(is_equal_approx(Persona.noise_sensitivity("ba_renge"), 1.0), "ba_renge multi-hobby without mapped club -> neutral 1.0")
	_check(is_equal_approx(Persona.noise_sensitivity("ba_kurumi"), 1.0), "ba_kurumi neutral fallback -> 1.0")

	# Every base group across all 152 bases must share consistent likes/dislikes/sensitivity.
	for base_key_var: Variant in by_base:
		var base_key: String = str(base_key_var)
		var grp: Array = by_base[base_key] as Array
		if grp.size() <= 1:
			continue
		var first: Dictionary = grp[0] as Dictionary
		for i: int in range(1, grp.size()):
			var other: Dictionary = grp[i] as Dictionary
			_check(other.likes == first.likes, "Same base %s consistent likes (%s vs %s)" % [base_key, str(first.id), str(other.id)])
			_check(other.dislikes == first.dislikes, "Same base %s consistent dislikes (%s vs %s)" % [base_key, str(first.id), str(other.id)])
			_check(is_equal_approx(float(other.noise_sensitivity), float(first.noise_sensitivity)), "Same base %s consistent sensitivity (%s vs %s)" % [base_key, str(first.id), str(other.id)])


func _test_case3_variants_aliases_and_offline_fallbacks() -> void:
	print("[Case 3] Outfit variants, Charter aliases, unknown IDs, and synthetic offline profiles")
	# Core outfit variants inherit core preferences while keeping distinct id/variant.
	var variant_pairs: Array = [
		["arisu_maid", "ba_arisu"],
		["arisu_maid", "ba_arisu_battle"],
		["hina_dress", "ba_hina"],
		["hina_dress", "ba_hina_swimsuit"],
		["ako_dress", "ba_ako"],
		["hoshino", "ba_hoshino_swimsuit"],
		["shiroko_riding", "ba_shiroko"],
		["shiroko_riding", "ba_shiroko_swimsuit"],
		["yuuka_pajama", "ba_yuuka"],
		["yuuka_pajama", "ba_yuuka_sportswear"],
		["kazusa_band", "ba_kazusa"],
		["aru_dress", "ba_aru"],
		["aru_dress", "ba_aru_new_year"],
		["mika", "ba_mika_swimsuit"],
		["kisaki", "ba_kisaki_swimsuit"],
		["mari_idol", "ba_mari"],
		["mari_idol", "ba_mari_sportswear"],
		["noa_pajama", "ba_noa"],
		["midori_maid", "ba_midori"],
		["momoi_maid", "ba_momoi"],
	]
	for pair: Array in variant_pairs:
		var core_p: Dictionary = Persona.profile(str(pair[0]))
		var var_p: Dictionary = Persona.profile(str(pair[1]))
		_check(var_p.id == str(pair[1]) and var_p.base == core_p.base, "Variant keeps id & base: " + str(pair[1]))
		_check(var_p.likes == core_p.likes and var_p.dislikes == core_p.dislikes, "Variant inherits likes/dislikes: " + str(pair[1]))
		_check(is_equal_approx(float(var_p.noise_sensitivity), float(core_p.noise_sensitivity)), "Variant inherits sensitivity: " + str(pair[1]))
		_check(var_p.message_id == core_p.message_id, "Variant inherits message_id: " + str(pair[1]))

	# Charter aliases (ako_uniform, hina_uniform) resolve cleanly without creating new identities.
	for alias_pair: Array in [["ako_uniform", "ako_dress"], ["hina_uniform", "hina_dress"]]:
		var ap: Dictionary = Persona.profile(str(alias_pair[0]))
		var cp: Dictionary = Persona.profile(str(alias_pair[1]))
		_check(ap.resolved_id == str(alias_pair[1]), "Alias %s resolves to %s" % [alias_pair[0], alias_pair[1]])
		_check(ap.likes == cp.likes and is_equal_approx(float(ap.noise_sensitivity), float(cp.noise_sensitivity)), "Alias matches target: " + str(alias_pair[0]))

	# Display-name differences (阿露 / 桃井 / 杏山千纱) never fabricate characters when queried by name.
	for bad_name: String in ["阿露", "桃井", "杏山千纱", "unknown_student_404", ""]:
		var up: Dictionary = Persona.profile(bad_name)
		_check(not bool(up.known), "Non-ID %s returns known=false" % bad_name)
		_check((up.likes as Array).is_empty() and (up.dislikes as Array).is_empty(), "Unknown %s has empty likes/dislikes" % bad_name)
		_check(is_equal_approx(float(up.noise_sensitivity), 1.0), "Unknown %s sensitivity=1.0" % bad_name)

	# Conservative ambiguous base policies: Toki & Shun unify to neutral commonality.
	for sid: String in ["ba_toki", "ba_toki_bunny_girl", "ba_toki_battle", "ba_shun", "ba_shun_swimsuit_1", "ba_shun_kid"]:
		var bp: Dictionary = Persona.profile(sid)
		_check((bp.likes as Array).is_empty() and is_equal_approx(float(bp.noise_sensitivity), 1.0), "Conservative base policy neutral for " + sid)
		_check(str(bp.confidence) == "ambiguous", "Base policy flags ambiguous confidence for " + sid)

	# Shiroko*Terror keeps separate base and resolves via hobby to outdoor_active.
	var terror_p: Dictionary = Persona.profile("ba_shiroko_terror")
	_check(terror_p.base == "Shiroko＊Terror" and Array(terror_p.likes) == ["outdoor_active"], "ba_shiroko_terror separate base + outdoor_active")

	# Offline fallback for newly added entries (club aliases, empty club/hobby, multi-tag).
	var synth_alias: Dictionary = Persona.profile_for_entry({
		"id": "ba_future_sweet", "base": "FutureSweet", "club": "放学后甜点部", "hobby": "无",
	})
	_check(synth_alias.club_canonical == "甜点部" and Array(synth_alias.likes) == ["sweet_tooth"], "Club alias 放学后甜点部 -> 甜点部")

	var synth_lib: Dictionary = Persona.profile_for_entry({
		"id": "ba_future_lib", "base": "FutureLib", "club": "图书委员会", "hobby": "",
	})
	_check(synth_lib.club_canonical == "图书管理部" and is_equal_approx(float(synth_lib.noise_sensitivity), 1.5), "Club alias 图书委员会 -> 图书管理部 (1.5)")

	var synth_train: Dictionary = Persona.profile_for_entry({
		"id": "ba_future_train", "base": "FutureTrain", "club": "训练部", "hobby": "",
	})
	_check(synth_train.club_canonical == "健身部" and is_equal_approx(float(synth_train.noise_sensitivity), 0.8), "Club alias 训练部 -> 健身部 (0.8)")

	var synth_supply: Dictionary = Persona.profile_for_entry({
		"id": "ba_future_supply", "base": "FutureSupply", "club": "供给部", "hobby": "",
	})
	_check(synth_supply.club_canonical == "供餐部" and Array(synth_supply.likes) == ["gourmet"], "Club alias 供给部 -> 供餐部")

	var synth_veritas: Dictionary = Persona.profile_for_entry({
		"id": "ba_future_veritas", "base": "FutureVeritas", "club": "真理部", "hobby": "",
	})
	_check(synth_veritas.club_canonical == "真理社" and is_equal_approx(float(synth_veritas.noise_sensitivity), 0.5), "Club alias 真理部 -> 真理社 (0.5)")

	var synth_empty: Dictionary = Persona.profile_for_entry({
		"id": "ba_future_empty", "base": "FutureEmpty", "club": "", "hobby": "",
	})
	_check((synth_empty.likes as Array).is_empty() and is_equal_approx(float(synth_empty.noise_sensitivity), 1.0), "Empty club + empty hobby -> neutral 1.0")


func _test_case4_six_personas_and_exact_math() -> void:
	print("[Case 4] Six persona archetypes, rounding math, work-loss non-scaling, gourmet hungry, unknown tags, non-participation")
	# 1. sweet_tooth: bakery & cafe -> positive mood/relief * 1.5 rounded to nearest int.
	var fb_sweet: Dictionary = Persona.feedback("kazusa_band", {
		"kind": "leisure", "tags": ["sweet", "leisure"], "job": "", "day": 5,
		"context": {"building": "bakery", "mood": 5, "relief": 4},
	})
	_check(fb_sweet.reaction == "like" and fb_sweet.mood == 8 and fb_sweet.relief == 6 and fb_sweet.stress == -6, "sweet_tooth bakery 5/4 -> 8/6/-6")
	_check(fb_sweet.delta_mood == 3 and fb_sweet.delta_relief == 2 and fb_sweet.delta_stress == -2, "sweet_tooth bakery deltas +3/+2/-2")
	_check(fb_sweet.message_key == "student.kazusa_band.like", "core student message key for kazusa_band")

	var fb_sweet_noncore: Dictionary = Persona.feedback("ba_airi", {
		"kind": "leisure", "tags": ["sweet"], "job": "", "day": 5,
		"context": {"building": "cafe", "mood": 5, "relief": 4},
	})
	_check(fb_sweet_noncore.reaction == "like" and fb_sweet_noncore.message_key == "persona.sweet_tooth.like.leisure", "non-core sweet_tooth message key")
	_check(fb_sweet_noncore.params == {"building": "甜点咖啡馆"}, "leisure like params carry building display name")

	# 2. quiet_bookworm: bookshop & birch_retreat like; high_noise dislike.
	var fb_book: Dictionary = Persona.feedback("ba_ui", {
		"kind": "leisure", "tags": ["bookish"], "job": "", "day": 5,
		"context": {"building": "bookshop", "mood": 4, "relief": 3},
	})
	_check(fb_book.reaction == "like" and fb_book.mood == 6 and fb_book.relief == 5 and fb_book.stress == -5, "quiet_bookworm bookshop 4/3 -> 6/5/-5 (roundi(4.5)=5)")

	var fb_birch: Dictionary = Persona.feedback("hina_dress", {
		"kind": "work", "tags": [], "job": "rest", "day": 5,
		"context": {"building": "birch_retreat", "mood": 8, "stress": -12},
	})
	_check(fb_birch.reaction == "like" and fb_birch.mood == 12 and fb_birch.relief == 18 and fb_birch.stress == -18, "quiet_bookworm birch_retreat rest scales positive mood/relief")

	var fb_noise: Dictionary = Persona.feedback("ba_ui", {
		"kind": "leisure", "tags": [], "job": "", "day": 5,
		"context": {"building": "commons_park", "mood": 2, "relief": 5, "zone_raw_noise": 6},
	})
	_check(fb_noise.reaction == "dislike" and fb_noise.stress == -3 and fb_noise.delta_stress == 2, "quiet_bookworm high noise adds +2 stress")
	_check(fb_noise.action == "persona.btn_housing" and fb_noise.message_key == "persona.quiet_bookworm.dislike.leisure", "high noise dislike key & housing action")

	# 3. outdoor_active: commons_park, light farm, sail; heavy water NOT liked.
	var fb_park: Dictionary = Persona.feedback("shiroko_riding", {
		"kind": "leisure", "tags": ["leisure", "greenery"], "job": "", "day": 5,
		"context": {"building": "commons_park", "mood": 2, "relief": 5},
	})
	_check(fb_park.reaction == "like" and fb_park.mood == 3 and fb_park.relief == 8 and fb_park.stress == -8, "outdoor_active park 2/5 -> 3/8/-8")

	var fb_light_farm: Dictionary = Persona.feedback("ba_sumire", {
		"kind": "work", "tags": [], "job": "harvest", "day": 5,
		"context": {"load": "普", "mood": -2, "stress": 5},
	})
	_check(fb_light_farm.reaction == "like" and fb_light_farm.mood == -2 and fb_light_farm.stress == 5, "outdoor_active light farm liked without scaling work loss")

	var fb_heavy_water: Dictionary = Persona.feedback("ba_sumire", {
		"kind": "work", "tags": [], "job": "water", "day": 5,
		"context": {"load": "重", "mood": -6, "stress": 10},
	})
	_check(fb_heavy_water.reaction == "neutral", "outdoor_active does not treat heavy water as light farm")

	var fb_sail: Dictionary = Persona.feedback("shiroko_riding", {
		"kind": "work", "tags": ["sea"], "job": "sail", "day": 5,
		"context": {"load": "普", "mood": 2, "stress": 4},
	})
	_check(fb_sail.reaction == "like" and fb_sail.mood == 3 and fb_sail.stress == 4, "outdoor_active sail scales positive mood only, not work stress")

	# 4. gamer_indoor: clubroom minigame & cafe liked; early_overtime disliked.
	var fb_game: Dictionary = Persona.feedback("arisu_maid", {
		"kind": "outing", "tags": ["club"], "job": "", "day": 5,
		"context": {"activity": "signal", "mood": 4, "relief": 3},
	})
	_check(fb_game.reaction == "like" and fb_game.mood == 6 and fb_game.relief == 5, "gamer_indoor club minigame 4/3 -> 6/5")

	var fb_ot: Dictionary = Persona.feedback("ba_yuzu", {
		"kind": "work", "tags": ["early_overtime"], "job": "harvest", "day": 5,
		"context": {"mood": -5, "stress": 10, "early_overtime": true},
	})
	_check(fb_ot.reaction == "dislike" and fb_ot.stress == 12 and fb_ot.action == "persona.btn_staff", "gamer_indoor early overtime -> dislike +2 stress")

	# 5. gourmet: quality meal, bakery, market_hall liked; plain meal neutral; hungry negative mood abs * 1.5!
	var fb_qmeal: Dictionary = Persona.feedback("ba_haruna", {
		"kind": "supper", "tags": [], "job": "", "day": 5,
		"context": {"quality_meal": true, "mood": 8, "stress": -9},
	})
	_check(fb_qmeal.reaction == "like" and fb_qmeal.mood == 12 and fb_qmeal.relief == 14 and fb_qmeal.stress == -14, "gourmet quality supper 8/-9 -> 12/14/-14")
	_check(fb_qmeal.message_key == "persona.gourmet.like.supper", "gourmet like supper key")

	var fb_plain_meal: Dictionary = Persona.feedback("ba_haruna", {
		"kind": "supper", "tags": [], "job": "", "day": 5,
		"context": {"quality_meal": false, "hungry": false, "mood": 4, "stress": -4},
	})
	_check(fb_plain_meal.reaction == "neutral" and fb_plain_meal.mood == 4 and fb_plain_meal.stress == -4, "gourmet plain supper is neutral")
	_check(fb_plain_meal.message_key == "persona.gourmet.neutral.supper", "gourmet neutral supper key")

	var fb_hungry: Dictionary = Persona.feedback("ba_haruna", {
		"kind": "supper", "tags": ["hungry"], "job": "", "day": 5,
		"context": {"hungry": true, "mood": -8, "stress": 6},
	})
	_check(fb_hungry.reaction == "dislike" and fb_hungry.mood == -12 and fb_hungry.stress == 8, "gourmet hungry -8/6 -> -12/8 (neg mood abs *1.5 + stress +2)")
	_check(fb_hungry.delta_mood == -4 and fb_hungry.delta_stress == 2, "gourmet hungry deltas -4/+2")
	_check(fb_hungry.message_key == "persona.gourmet.dislike.supper" and fb_hungry.action == "persona.btn_venue", "gourmet hungry key & venue action")

	var fb_hungry_odd: Dictionary = Persona.feedback("ba_fuuka", {
		"kind": "supper", "tags": ["hungry"], "job": "", "day": 5,
		"context": {"hungry": true, "mood": -5, "stress": 6},
	})
	_check(fb_hungry_odd.mood == -8 and fb_hungry_odd.stress == 8, "gourmet odd hungry mood -5 -> -roundi(7.5) = -8")

	var fb_hungry_nongourmet: Dictionary = Persona.feedback("kazusa_band", {
		"kind": "supper", "tags": ["hungry"], "job": "", "day": 5,
		"context": {"hungry": true, "mood": -8, "stress": 6},
	})
	_check(fb_hungry_nongourmet.reaction == "neutral" and fb_hungry_nongourmet.mood == -8 and fb_hungry_nongourmet.stress == 6, "non-gourmet hungry keeps base -8/6")

	var fb_market: Dictionary = Persona.feedback("ba_fuuka", {
		"kind": "work", "tags": ["market"], "job": "vendor", "day": 5,
		"context": {"building": "market_hall", "mood": 2, "stress": 5},
	})
	_check(fb_market.reaction == "like" and fb_market.mood == 3 and fb_market.stress == 5, "gourmet market_hall/vendor liked without scaling work stress")

	# 6. craft_maker: machine/smelt/research liked, work loss untouched.
	var fb_craft_loss: Dictionary = Persona.feedback("ba_utaha", {
		"kind": "work", "tags": ["smelt"], "job": "smelt_c", "day": 5,
		"context": {"load": "普", "mood": -2, "stress": 5},
	})
	_check(fb_craft_loss.reaction == "like" and fb_craft_loss.mood == -2 and fb_craft_loss.stress == 5, "craft_maker smelt liked; work loss (-2/+5) never multiplied")

	var fb_craft_light: Dictionary = Persona.feedback("ba_utaha", {
		"kind": "work", "tags": ["machine"], "job": "lesson", "day": 5,
		"context": {"load": "轻", "mood": 1, "stress": 2},
	})
	_check(fb_craft_light.reaction == "like" and fb_craft_light.mood == 2 and fb_craft_light.stress == 2, "craft_maker light lesson positive mood 1->2, work stress stays 2")

	# Unknown tags & unknown student never crash and stay neutral.
	var fb_unk_tag: Dictionary = Persona.feedback("kazusa_band", {
		"kind": "outing", "tags": ["mystery_unknown_tag", "space_opera"], "job": "", "day": 5,
		"context": {"mood": 3, "relief": 2},
	})
	_check(fb_unk_tag.reaction == "neutral" and fb_unk_tag.mood == 3 and fb_unk_tag.relief == 2, "unknown event tags stay neutral")

	var fb_unk_stu: Dictionary = Persona.feedback("unknown_guest_999", {
		"kind": "leisure", "tags": ["sweet"], "job": "", "day": 5,
		"context": {"building": "bakery", "mood": 5, "relief": 4},
	})
	_check(fb_unk_stu.reaction == "neutral" and fb_unk_stu.mood == 5 and fb_unk_stu.relief == 4, "unknown student stays neutral")
	_check(fb_unk_stu.reason_key == "neutral.unknown_student" and fb_unk_stu.message_key == "persona.reaction.neutral", "unknown student fallback keys")

	# Non-participation / preview / cancelled never triggers like or dislike.
	for guard_ctx: Dictionary in [
		{"building": "bakery", "mood": 5, "relief": 4, "participated": false},
		{"building": "bakery", "mood": 5, "relief": 4, "attend": false},
		{"building": "bakery", "mood": 5, "relief": 4, "preview": true},
		{"building": "bakery", "mood": 5, "relief": 4, "cancelled": true},
		{"building": "bakery", "mood": 5, "relief": 4, "completed": false},
	]:
		var fb_np: Dictionary = Persona.feedback("kazusa_band", {
			"kind": "leisure", "tags": ["sweet"], "job": "", "day": 5, "context": guard_ctx,
		})
		_check(fb_np.reaction == "neutral" and not bool(fb_np.participated) and fb_np.delta_mood == 0 and fb_np.delta_stress == 0, "non-participation guard blocks feedback: " + str(guard_ctx))


func _test_case5_rolling_window_and_conflict_rules() -> void:
	print("[Case 5] 3-day rolling window, simultaneous like+dislike conflict, single multiplier & single +2 stress")
	# Insufficient history (< 3 complete days): NO penalty even if 2 days match!
	var hist_2_days: Array = [
		{"day": 1, "sweet_leisure": false, "heavy_work": true, "heavy_farm": true, "indoor_only": true, "idle": true},
		{"day": 2, "sweet_leisure": false, "heavy_work": true, "heavy_farm": true, "indoor_only": true, "idle": true},
	]
	_check(Persona.feedback("kazusa_band", {"kind": "work", "day": 3, "context": {"mood": -2, "stress": 5, "history": hist_2_days}}).reaction == "neutral", "2-day history insufficient for sweet_tooth dislike")
	_check(Persona.feedback("hina_dress", {"kind": "work", "day": 3, "context": {"mood": -6, "stress": 10, "history": hist_2_days}}).reaction == "neutral", "2-day history insufficient for quiet_bookworm heavy dislike")
	_check(Persona.feedback("shiroko_riding", {"kind": "work", "day": 3, "context": {"mood": -2, "stress": 5, "history": hist_2_days}}).reaction == "neutral", "2-day history insufficient for outdoor_active indoor dislike")
	_check(Persona.feedback("arisu_maid", {"kind": "work", "day": 3, "context": {"mood": -6, "stress": 10, "history": hist_2_days}}).reaction == "neutral", "2-day history insufficient for gamer_indoor heavy_farm dislike")
	_check(Persona.feedback("ba_utaha", {"kind": "work", "job": "rest", "day": 3, "context": {"mood": 6, "stress": -10, "history": hist_2_days}}).reaction == "neutral", "2-day history insufficient for craft_maker idle dislike")

	# Incomplete 3rd day (complete: false) still counts as only 2 complete days -> no penalty.
	var hist_incomplete: Array = [
		{"day": 1, "sweet_leisure": false},
		{"day": 2, "sweet_leisure": false},
		{"day": 3, "sweet_leisure": false, "complete": false},
	]
	_check(Persona.feedback("kazusa_band", {"kind": "work", "day": 3, "context": {"history": hist_incomplete}}).reaction == "neutral", "incomplete 3rd day does not trigger windowed dislike")

	# 3 complete days with only 1 bad day -> NO penalty.
	var hist_1_of_3: Array = [
		{"day": 1, "sweet_leisure": true, "heavy_work": false, "heavy_farm": false, "indoor_only": false, "idle": false},
		{"day": 2, "sweet_leisure": true, "heavy_work": false, "heavy_farm": false, "indoor_only": false, "idle": false},
		{"day": 3, "sweet_leisure": false, "heavy_work": true, "heavy_farm": true, "indoor_only": true, "idle": true},
	]
	_check(Persona.feedback("kazusa_band", {"kind": "work", "day": 4, "context": {"history": hist_1_of_3}}).reaction == "neutral", "1/3 dry days does not trigger sweet_tooth dislike")

	# 3 complete days with 2 bad days -> TRIGGERS all windowed dislikes!
	var hist_2_of_3: Array = [
		{"day": 1, "sweet_leisure": true, "heavy_work": false, "heavy_farm": false, "indoor_only": false, "idle": false},
		{"day": 2, "sweet_leisure": false, "heavy_work": true, "heavy_farm": true, "indoor_only": true, "idle": true},
		{"day": 3, "sweet_leisure": false, "heavy_work": true, "heavy_farm": true, "indoor_only": true, "idle": true},
	]
	var d_sweet: Dictionary = Persona.feedback("kazusa_band", {"kind": "work", "day": 4, "context": {"mood": -2, "stress": 5, "history": hist_2_of_3}})
	_check(d_sweet.reaction == "dislike" and d_sweet.stress == 7 and d_sweet.reason_key == "dislike.no_sweet_streak", "2/3 dry days triggers sweet_tooth dislike")

	var d_quiet: Dictionary = Persona.feedback("hina_dress", {"kind": "work", "job": "wood", "day": 4, "context": {"load": "重", "mood": -6, "stress": 10, "history": hist_2_of_3}})
	_check(d_quiet.reaction == "dislike" and d_quiet.stress == 12 and d_quiet.reason_key == "dislike.frequent_heavy_work", "2/3 heavy days triggers quiet_bookworm dislike")

	var d_outdoor: Dictionary = Persona.feedback("shiroko_riding", {"kind": "work", "job": "flour", "day": 4, "context": {"mood": -2, "stress": 5, "history": hist_2_of_3}})
	_check(d_outdoor.reaction == "dislike" and d_outdoor.stress == 7 and d_outdoor.reason_key == "dislike.indoor_streak", "2/3 indoor days triggers outdoor_active dislike")

	var d_gamer: Dictionary = Persona.feedback("arisu_maid", {"kind": "work", "job": "water", "day": 4, "context": {"load": "重", "mood": -6, "stress": 10, "history": hist_2_of_3}})
	_check(d_gamer.reaction == "dislike" and d_gamer.stress == 12 and d_gamer.reason_key == "dislike.heavy_farm_streak", "2/3 heavy_farm days triggers gamer_indoor dislike")

	var d_craft: Dictionary = Persona.feedback("ba_utaha", {"kind": "work", "job": "rest", "day": 4, "context": {"mood": 6, "stress": -10, "history": hist_2_of_3}})
	_check(d_craft.reaction == "dislike" and d_craft.stress == -8 and d_craft.reason_key == "dislike.idle_streak", "2/3 idle days triggers craft_maker dislike")

	# Configurable window override (4 days, min 3): 2/4 does not trigger, 3/4 triggers.
	var hist_2_of_4: Array = hist_2_of_3 + [{"day": 0, "sweet_leisure": true}]
	_check(Persona.feedback("kazusa_band", {"kind": "work", "day": 4, "context": {"history": hist_2_of_4, "window": {"days": 4, "min_days": 3}}}).reaction == "neutral", "custom window 2/4 does not trigger")

	# Simultaneous like + dislike: explicit dislike beats like!
	var conflict_multi: Dictionary = Persona.feedback("ba_hanako", {
		"kind": "leisure", "tags": ["greenery"], "job": "", "day": 5,
		"context": {"building": "commons_park", "mood": 2, "relief": 5, "zone_raw_noise": 7},
	})
	_check(conflict_multi.reaction == "dislike" and conflict_multi.mood == 2 and conflict_multi.stress == -3, "ba_hanako park(like) + high_noise(dislike) -> dislike wins, no 1.5x boost")

	var conflict_core: Dictionary = Persona.feedback("hina_dress", {
		"kind": "leisure", "tags": ["bookish"], "job": "", "day": 5,
		"context": {"building": "bookshop", "mood": 4, "relief": 3, "zone_raw_noise": 8},
	})
	_check(conflict_core.reaction == "dislike" and conflict_core.mood == 4 and conflict_core.stress == -1, "hina_dress bookshop(like) + high_noise(dislike) -> dislike wins")

	# Multiple simultaneous dislikes still add +2 stress ONCE (never +4).
	var double_dislike: Dictionary = Persona.feedback("hina_dress", {
		"kind": "work", "job": "wood", "day": 5,
		"context": {"load": "重", "mood": -6, "stress": 10, "zone_raw_noise": 8, "history": hist_2_of_3},
	})
	_check(double_dislike.reaction == "dislike" and double_dislike.stress == 12 and double_dislike.delta_stress == 2, "multiple simultaneous dislikes add +2 stress only once")

	# Single-multiplier check: double-tag match on bakery (sweet_tooth + gourmet via bakery+cafe) & already_sweet_scaled guard.
	var bakery_repeat_tags: Dictionary = Persona.feedback("kazusa_band", {
		"kind": "leisure", "tags": ["sweet", "bakery", "cafe", "dessert", "sweet_tooth"], "job": "", "day": 5,
		"context": {"building": "bakery", "mood": 5, "relief": 4},
	})
	_check(bakery_repeat_tags.mood == 8 and bakery_repeat_tags.relief == 6 and bakery_repeat_tags.multiplier_applied, "repeated sweet/bakery tags multiply 1.5x exactly once")

	var bakery_pre_scaled: Dictionary = Persona.feedback("kazusa_band", {
		"kind": "leisure", "tags": ["sweet", "bakery"], "job": "", "day": 5,
		"context": {"building": "bakery", "mood": 8, "relief": 6, "already_sweet_scaled": true},
	})
	_check(bakery_pre_scaled.mood == 8 and bakery_pre_scaled.relief == 6 and not bakery_pre_scaled.multiplier_applied, "already_sweet_scaled prevents double bakery multiplier")

	# Personal override beats club default: hoshino overrides 对策委员会 indoor_streak and likes cafe.
	var hoshino_cafe: Dictionary = Persona.feedback("hoshino", {
		"kind": "leisure", "tags": ["sweet"], "job": "", "day": 4,
		"context": {"building": "cafe", "mood": 5, "relief": 4, "history": hist_2_of_3},
	})
	_check(hoshino_cafe.reaction == "like" and hoshino_cafe.message_key == "student.hoshino.like" and hoshino_cafe.mood == 8, "hoshino personal override beats 对策委员会 indoor_streak at cafe")

	# No-park / low-greenery 3-day window triggers outdoor_active dislike with venue action on leisure.
	var hist_no_park: Array = [
		{"day": 1, "zone_has_park": false, "zone_greenery": 1},
		{"day": 2, "zone_has_park": false, "zone_greenery": 0},
		{"day": 3, "zone_has_park": true, "zone_greenery": 5},
	]
	var shiroko_no_park: Dictionary = Persona.feedback("shiroko_riding", {
		"kind": "leisure", "tags": [], "job": "", "day": 4,
		"context": {"building": "bookshop", "mood": 4, "relief": 3, "history": hist_no_park},
	})
	_check(shiroko_no_park.reaction == "dislike" and shiroko_no_park.reason_key == "dislike.indoor_streak" and shiroko_no_park.action == "persona.btn_venue", "no-park low-greenery 2/3 window triggers outdoor_active dislike")

	# Purity check: feedback() never mutates caller's event dictionary or nested arrays.
	var pure_event: Dictionary = {
		"kind": "leisure", "tags": ["sweet", "unknown_tag"], "job": "", "day": 5,
		"context": {"building": "bakery", "mood": 5, "relief": 4, "history": hist_2_of_3.duplicate(true)},
	}
	var pure_copy: Dictionary = pure_event.duplicate(true)
	var _pure_fb: Dictionary = Persona.feedback("kazusa_band", pure_event)
	_check(pure_event == pure_copy, "feedback() is strictly pure and never mutates input event")

	# All 14 core IDs emit their exact W student.<id>.like and student.<id>.dislike keys.
	var core_like_events: Dictionary = {
		"arisu_maid": {"kind": "outing", "context": {"activity": "signal", "mood": 4, "relief": 3}},
		"midori_maid": {"kind": "leisure", "context": {"building": "bookshop", "mood": 4, "relief": 3}},
		"momoi_maid": {"kind": "leisure", "context": {"building": "cafe", "mood": 5, "relief": 4}},
		"noa_pajama": {"kind": "leisure", "context": {"building": "bookshop", "mood": 4, "relief": 3}},
		"yuuka_pajama": {"kind": "leisure", "context": {"building": "bookshop", "mood": 4, "relief": 3}},
		"kisaki": {"kind": "leisure", "context": {"building": "bookshop", "mood": 4, "relief": 3}},
		"kazusa_band": {"kind": "leisure", "context": {"building": "bakery", "mood": 5, "relief": 4}},
		"mari_idol": {"kind": "leisure", "context": {"building": "bookshop", "mood": 4, "relief": 3}},
		"mika": {"kind": "leisure", "context": {"building": "bakery", "mood": 5, "relief": 4}},
		"ako_dress": {"kind": "leisure", "context": {"building": "bookshop", "mood": 4, "relief": 3}},
		"aru_dress": {"kind": "leisure", "context": {"building": "cafe", "mood": 5, "relief": 4}},
		"hina_dress": {"kind": "leisure", "context": {"building": "bookshop", "mood": 4, "relief": 3}},
		"hoshino": {"kind": "leisure", "context": {"building": "commons_park", "mood": 2, "relief": 5}},
		"shiroko_riding": {"kind": "leisure", "context": {"building": "commons_park", "mood": 2, "relief": 5}},
	}
	var core_dislike_events: Dictionary = {
		"arisu_maid": {"kind": "work", "job": "water", "context": {"load": "重", "mood": -6, "stress": 10, "history": hist_2_of_3}},
		"midori_maid": {"kind": "leisure", "context": {"building": "commons_park", "zone_raw_noise": 7}},
		"momoi_maid": {"kind": "work", "job": "water", "context": {"load": "重", "mood": -6, "stress": 10, "history": hist_2_of_3}},
		"noa_pajama": {"kind": "leisure", "context": {"building": "commons_park", "zone_raw_noise": 7}},
		"yuuka_pajama": {"kind": "leisure", "context": {"building": "commons_park", "zone_raw_noise": 7}},
		"kisaki": {"kind": "leisure", "context": {"building": "commons_park", "zone_raw_noise": 7}},
		"kazusa_band": {"kind": "work", "job": "harvest", "context": {"mood": -2, "stress": 5, "history": hist_2_of_3}},
		"mari_idol": {"kind": "leisure", "context": {"building": "commons_park", "zone_raw_noise": 7}},
		"mika": {"kind": "work", "job": "harvest", "context": {"mood": -2, "stress": 5, "history": hist_2_of_3}},
		"ako_dress": {"kind": "leisure", "context": {"building": "commons_park", "zone_raw_noise": 7}},
		"aru_dress": {"kind": "work", "job": "wood", "context": {"load": "重", "mood": -6, "stress": 10, "history": hist_2_of_3}},
		"hina_dress": {"kind": "leisure", "context": {"building": "commons_park", "zone_raw_noise": 7}},
		"hoshino": {"kind": "work", "job": "wood", "context": {"load": "重", "mood": -6, "stress": 10, "history": hist_2_of_3}},
		"shiroko_riding": {"kind": "work", "job": "flour", "context": {"mood": -2, "stress": 5, "history": hist_2_of_3}},
	}
	for cid: String in core_like_events:
		var lf: Dictionary = Persona.feedback(cid, core_like_events[cid] as Dictionary)
		var df: Dictionary = Persona.feedback(cid, core_dislike_events[cid] as Dictionary)
		_check(lf.reaction == "like" and lf.message_key == "student.%s.like" % cid, "Core %s emits student.%s.like" % [cid, cid])
		_check(df.reaction == "dislike" and df.message_key == "student.%s.dislike" % cid and not str(df.action).is_empty(), "Core %s emits student.%s.dislike + action" % [cid, cid])


func _test_case6_town_messages_and_save_recompute() -> void:
	print("[Case 6] TownMessages dedup, 25% reproducible sampling, 28 ring buffer, W fallback, and save/load recompute")
	var msg: Messages = Messages.new(42, 0.25)

	# Event IDs distinguish same-day morning work, afternoon work, 20:00 leisure, outing, 22:00 supper.
	var eid_am: String = Messages.make_event_id(5, "work", "ba_utaha", "0", "smelt_c")
	var eid_pm: String = Messages.make_event_id(5, "work", "ba_utaha", "1", "reap")
	var eid_leis: String = Messages.make_event_id(5, "leisure", "ba_utaha", "2000", "cafe")
	var eid_out: String = Messages.make_event_id(5, "outing", "ba_utaha", "club", "signal")
	var eid_sup: String = Messages.make_event_id(5, "supper", "ba_utaha", "2200", "plain")
	var unique_eids: Dictionary = {eid_am: true, eid_pm: true, eid_leis: true, eid_out: true, eid_sup: true}
	_check(unique_eids.size() == 5, "make_event_id separates same-day shifts & activities")

	# Non-participated event is never recorded.
	var np_fb: Dictionary = Persona.feedback("kazusa_band", {
		"kind": "leisure", "day": 5, "context": {"building": "bakery", "mood": 5, "relief": 4, "participated": false},
	})
	var np_res: Dictionary = msg.record(eid_leis, "kazusa_band", 5, np_fb)
	_check(not bool(np_res.recorded) and msg.count() == 0 and not msg.has_event(eid_leis), "non-participated event never written or marked seen")

	# Dislike records with all required U fields and deduplicates same event_id.
	var dis_fb: Dictionary = Persona.feedback("ba_haruna", {
		"kind": "supper", "tags": ["hungry"], "day": 5, "context": {"hungry": true, "mood": -8, "stress": 6},
	})
	var r1: Dictionary = msg.record(eid_sup, "ba_haruna", 5, dis_fb)
	_check(bool(r1.recorded) and msg.count() == 1, "dislike recorded cleanly")
	var r1_dup: Dictionary = msg.record(eid_sup, "ba_haruna", 5, dis_fb)
	_check(not bool(r1_dup.recorded) and bool(r1_dup.get("duplicate", false)) and msg.count() == 1, "same event_id deduplicated")

	var rows: Array = msg.recent()
	_check(rows.size() == 1, "recent() returns 1 entry")
	var row0: Dictionary = rows[0] as Dictionary
	for req_k: String in ["day", "who", "reaction", "message_key", "params", "reason_key", "action"]:
		_check(row0.has(req_k), "recent() row exposes U field: " + req_k)
	_check(row0.day == 5 and row0.who == "ba_haruna" and row0.reaction == "dislike", "recent() row facts accurate")
	_check(row0.message_key == "persona.gourmet.dislike.supper" and row0.action == "persona.btn_venue", "recent() row W key & action")

	# W catalog rendering vs missing-copy functional label fallback.
	var w_mock: Dictionary = {
		"persona.gourmet.dislike.supper": {
			"text": "{student}昨夜22:00缺餐导致心情明显下降，请在食堂留足锅数并检查余粮。",
			"params": ["student"],
			"surface": "diary",
		},
		"persona.sweet_tooth.like.leisure": {
			"text": "在{building}吃到甜甜的点心真开心。",
			"params": ["building"],
			"surface": "board",
		},
	}
	var rendered_w: String = Messages.format_entry(row0, w_mock)
	_check(rendered_w.contains("晴奈") and rendered_w.contains("缺餐") and not rendered_w.contains("{student}"), "W catalog substitutes {student}: " + rendered_w)

	var fallback_txt: String = Messages.resolve_text("persona.missing.key", {}, {}, row0)
	_check(not fallback_txt.is_empty() and fallback_txt.contains("美食派") and fallback_txt.contains("偏好冲突"), "Missing copy falls back to functional label: " + fallback_txt)

	# Reproducible 25% positive sampling independent of global RNG stream.
	seed(987654)
	var rng_ref: Array[int] = [randi(), randi(), randi(), randi()]
	seed(987654)
	var hits_a: int = 0
	var hits_b: int = 0
	for i: int in range(1000):
		var teid: String = Messages.make_event_id(1 + floori(float(i) / 10.0), "leisure", "ba_airi", "2000", "bakery_%d" % i)
		var a: bool = Messages.should_post_positive(teid, 0.25, 42)
		var b: bool = Messages.should_post_positive(teid, 0.25, 42)
		if a:
			hits_a += 1
		if b:
			hits_b += 1
		if i < 20:
			_check(a == b, "deterministic positive roll for " + teid)
	var rng_after: Array[int] = [randi(), randi(), randi(), randi()]
	_check(rng_after == rng_ref, "positive sampling never touches Godot global RNG stream")
	_check(hits_a == hits_b, "positive sampling 100%% reproducible (%d == %d)" % [hits_a, hits_b])
	_check(hits_a >= 200 and hits_a <= 300, "25%% positive rate sane over 1000 events: %d/1000" % hits_a)

	# 28-entry ring buffer eviction & newest-first order.
	var ring: Messages = Messages.new(7, 1.0)
	for i: int in range(1, 41):
		var eid: String = Messages.make_event_id(i, "leisure", "ba_airi", "2000", "bakery")
		var fb: Dictionary = Persona.feedback("ba_airi", {
			"kind": "leisure", "tags": ["sweet"], "day": i,
			"context": {"building": "bakery", "mood": 5, "relief": 4},
		})
		var rr: Dictionary = ring.record(eid, "ba_airi", i, fb)
		_check(bool(rr.recorded), "ring insert #%d recorded" % i)
	_check(ring.count() == Messages.KEEP, "ring caps at 28 entries (got %d)" % ring.count())
	var rec28: Array = ring.recent()
	_check((rec28.front() as Dictionary).day == 40 and (rec28.back() as Dictionary).day == 13, "ring keeps newest 28 days (40..13)")
	var rendered_leis: String = Messages.format_entry(rec28.front() as Dictionary, w_mock)
	_check(rendered_leis == "在奶油蛋糕店吃到甜甜的点心真开心。", "building ID derives Chinese name cleanly: " + rendered_leis)

	# Save / valid / restore roundtrip + post-restore dedup & recomputation.
	var saved: Dictionary = ring.save()
	_check(Messages.valid(saved), "TownMessages.valid() passes on real save payload")
	_check(Messages.valid({}), "TownMessages.valid() accepts empty legacy dict")
	_check(not Messages.valid("bad"), "TownMessages.valid() rejects non-dict")
	_check(not Messages.valid({"version": 99, "entries": []}), "TownMessages.valid() rejects unknown version")
	_check(not Messages.valid({"version": 1, "entries": [{"event_id": "x", "who": "a", "day": 0, "reaction": "like", "message_key": "k", "reason_key": "r", "action": ""}]}), "TownMessages.valid() rejects day < 1")
	_check(not Messages.valid({"version": 1, "entries": [{"event_id": "x", "who": "a", "day": 1, "reaction": "bogus", "message_key": "k", "reason_key": "r", "action": ""}]}), "TownMessages.valid() rejects invalid reaction")
	var json_text: String = JSON.stringify(saved)
	_check(not json_text.contains("奶油蛋糕店") and not json_text.contains("爱理"), "save payload stores IDs/keys only, never localized prose or display names")
	var parsed: Variant = JSON.parse_string(json_text)
	_check(parsed is Dictionary and Messages.valid(parsed), "JSON roundtrip stays SaveGuard-valid")

	var restored: Messages = Messages.new()
	restored.restore(parsed as Dictionary)
	_check(restored.recent() == ring.recent(), "restored recent() matches pre-save recent() exactly")
	var dup_after_restore: Dictionary = restored.record(Messages.make_event_id(40, "leisure", "ba_airi", "2000", "bakery"), "ba_airi", 40, Persona.feedback("ba_airi", {"kind": "leisure", "day": 40, "context": {"building": "bakery", "mood": 5, "relief": 4}}))
	_check(not bool(dup_after_restore.recorded) and bool(dup_after_restore.get("duplicate", false)), "dedup survives JSON save/restore")

	# Town save/load roundtrip (isolated SLOT) -> persona & feedback recompute identically, roster/gacha unchanged.
	var sim1: Sim = Sim.new()
	root.add_child(sim1)
	sim1.begin_four_seasons(23099, "读档复算镇")
	var t1: Town = sim1.township
	var pre_profiles: Dictionary = {}
	var pre_feedbacks: Dictionary = {}
	for who: String in t1.staff.roster:
		pre_profiles[who] = Persona.profile(who)
		pre_feedbacks[who] = Persona.feedback(who, {
			"kind": "leisure", "tags": ["sweet"], "day": t1.day,
			"context": {"building": "bakery", "mood": 5, "relief": 4},
		})
	var roster1: Array = t1.staff.roster.duplicate()
	var gacha1: Dictionary = t1.gacha.save()
	_check(sim1.save_to_file(SLOT), "save_to_file on isolated SLOT")
	sim1.free()

	Persona.reset_cache()
	var sim2: Sim = Sim.new()
	root.add_child(sim2)
	_check(sim2.load_from_file(SLOT), "load_from_file on isolated SLOT")
	var t2: Town = sim2.township
	_check(t2.staff.roster == roster1, "loaded town preserves roster")
	_check(t2.gacha.save() == gacha1, "loaded town preserves gacha state")
	for who: String in t2.staff.roster:
		_check(Persona.profile(who) == pre_profiles[who], "profile recomputes identically after load: " + who)
		var fb2: Dictionary = Persona.feedback(who, {
			"kind": "leisure", "tags": ["sweet"], "day": t2.day,
			"context": {"building": "bakery", "mood": 5, "relief": 4},
		})
		_check(fb2 == pre_feedbacks[who], "feedback recomputes identically after load: " + who)
	sim2.free()
