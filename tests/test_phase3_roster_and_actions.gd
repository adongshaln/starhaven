extends SceneTree

const Profile = preload("res://scripts/ChibiProfile.gd")
const Catalog = preload("res://scripts/CharacterCatalog.gd")
const Relations = preload("res://scripts/sim/RelationshipGraph.gd")
const Resident = preload("res://scripts/sim/ResidentLifeState.gd")
const Evaluator = preload("res://scripts/sim/ComplianceEvaluator.gd")
const Planner = preload("res://scripts/sim/LightAIPlanner.gd")
const SimEngine = preload("res://scripts/sim/LifeSimEngine.gd")

const PLAYER: String = Relations.PLAYER_ID
const SAVE_PATH: String = "user://test_phase3_roster_actions_roundtrip.json"
const FORBIDDEN_VISIBLE_KEYWORDS: PackedStringArray = [
	"weapon", "cycle", "cutin_chair", "cutin_table", "mahjong", "amp", "bass", "fx_"
]

var _engines: Array[SimEngine] = []
var _test_number: int = 0
var _save_touched: bool = false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var cases: Array[Callable] = [
		_test_01_catalog_integrity,
		_test_02_all_16_agents_3d_rig_face_props,
		_test_03_preset_academy_relationships,
		_test_04_missing_furniture_fallback,
		_test_05_dynamic_ba_whitelist_and_rates,
		_test_06_persona_driven_autonomy_and_night_guard,
		_test_07_hot_remove_furniture_aborts_safely,
		_test_08_off_room_memory_persistence,
		_test_09_new_character_offline_replies,
		_test_10_extended_save_load_roundtrip,
	]
	for idx: int in range(cases.size()):
		_test_number = idx + 1
		var test_fn: Callable = cases[idx]
		var ok: bool = await test_fn.call()
		_free_all_engines()
		if not ok:
			_finish(1)
			return
		print("[PHASE3A %02d/10] PASS %s" % [_test_number, test_fn.get_method()])
	print("[PHASE3A] 10/10 PASS")
	_finish(0)


func _expect(cond: bool, msg: String) -> bool:
	if not cond:
		printerr("[PHASE3A %02d/10] FAIL %s" % [_test_number, msg])
	return cond


func _near(a: float, b: float, eps: float = 0.001) -> bool:
	return absf(a - b) <= eps


func _make_engine() -> SimEngine:
	var eng: SimEngine = SimEngine.new()
	root.add_child(eng)
	_engines.append(eng)
	return eng


func _free_engine(eng: SimEngine) -> void:
	_engines.erase(eng)
	if eng.planner != null and eng.planner.get_parent() == eng:
		eng.remove_child(eng.planner)
		eng.planner.free()
	if eng.get_parent() == root:
		root.remove_child(eng)
	eng.free()


func _free_all_engines() -> void:
	for eng: SimEngine in _engines.duplicate():
		_free_engine(eng)


func _finish(exit_code: int) -> void:
	_free_all_engines()
	if _save_touched and FileAccess.file_exists(SAVE_PATH):
		if DirAccess.remove_absolute(SAVE_PATH) != OK:
			printerr("[PHASE3A] Could not remove temporary save file: %s" % SAVE_PATH)
			exit_code = 1
	quit(exit_code)


func _make_extended_whitelist() -> Dictionary:
	var wl: Dictionary = Resident.DEFAULT_SPACE_WHITELIST.duplicate(true)
	wl["Arcade_01"] = ["play_arcade"]
	wl["CoffeeBar_01"] = ["brew_coffee"]
	wl["TeaSet_01"] = ["tea_party"]
	wl["Bookcase_01"] = ["read_book"]
	return wl


func _test_01_catalog_integrity() -> bool:
	var ids: PackedStringArray = Catalog.get_all_character_ids()
	if not _expect(ids.size() == 16, "Expected 16 characters in CharacterCatalog, got %d" % ids.size()):
		return false
	var summaries: Array[Dictionary] = Catalog.get_roster_summary_list()
	if not _expect(summaries.size() == 16, "Expected 16 roster summaries, got %d" % summaries.size()):
		return false

	var seen_ids: Dictionary = {}
	for i: int in range(ids.size()):
		var cid: String = ids[i]
		if not _expect(not seen_ids.has(cid), "Duplicate character_id in catalog: %s" % cid):
			return false
		seen_ids[cid] = true
		var prof: Profile = Catalog.create_profile(cid)
		if not _expect(prof != null and prof.character_id == cid, "Invalid profile for %s" % cid):
			return false
		if not _expect(not prof.display_name.is_empty() and not prof.school_or_club.is_empty(),
				"Missing display_name or school_or_club for %s" % cid):
			return false
		if not _expect(not prof.core_persona_trait.is_empty() and not prof.llm_persona_prompt.is_empty()
				and not prof.greeting_bubble.is_empty(), "Missing persona/greeting for %s" % cid):
			return false
		if not _expect(prof.daily_intention_pool.size() >= 4, "Need >=4 intentions for %s" % cid):
			return false
		if not _expect(prof.pat_lines.size() >= 3 and prof.shy_lines.size() >= 3 and prof.poke_lines.size() >= 3
				and prof.pickup_lines.size() >= 3 and prof.drop_lines.size() >= 3,
				"Missing exclusive reaction lines for %s" % cid):
			return false
		if not _expect(prof.pat_lines != Profile.GENERIC_PAT_LINES and prof.poke_lines != Profile.GENERIC_POKE_LINES,
				"Character %s must not reuse generic reaction lines" % cid):
			return false
		if not _expect(ResourceLoader.exists(prof.glb_path) and FileAccess.file_exists(prof.glb_path),
				"GLB missing for %s: %s" % [cid, prof.glb_path]):
			return false
		var summary: Dictionary = summaries[i]
		if not _expect(summary.get("character_id") == cid and summary.get("glb_path") == prof.glb_path
				and summary.get("school_or_club") == prof.school_or_club
				and summary.get("accent_color") == prof.accent_color
				and _near(float(summary.get("initial_player_affinity", -999.0)), prof.initial_player_affinity),
				"Summary mismatch for %s" % cid):
			return false
	return true


func _test_02_all_16_agents_3d_rig_face_props() -> bool:
	var container: Node3D = Node3D.new()
	container.name = "Phase3AgentProbeContainer"
	root.add_child(container)
	var ids: PackedStringArray = Catalog.get_all_character_ids()
	for cid: String in ids:
		var prof: Profile = Catalog.create_profile(cid)
		var agent: ChibiAgent = ChibiAgent.new()
		agent.character_profile = prof
		agent.agent_id = cid
		container.add_child(agent)
		await process_frame
		await physics_frame
		await process_frame
		await physics_frame

		var ok_basic: bool = _expect(
			agent.loaded_mesh_count > 0 and agent.motion_rig != null
			and agent.halo_ctrl != null and agent.halo_ctrl.has_halo_mesh
			and agent.face_ctrl != null,
			"%s failed basic 3D rig/halo/face checks (meshes=%d, rig=%s, halo=%s)" % [
				cid, agent.loaded_mesh_count, str(agent.motion_rig != null),
				str(agent.halo_ctrl != null and agent.halo_ctrl.has_halo_mesh),
			]
		)
		if not ok_basic:
			container.remove_child(agent)
			agent.free()
			root.remove_child(container)
			container.free()
			return false

		# Check mouth card exclusivity (15 modern BA models have >=2 Mouth_* cards;
		# legacy chibi.glb Hoshino uses baked mouth texture with mouth_count == 0).
		if cid == "hoshino":
			if not _expect(agent.face_ctrl.mouth_count == 0 and agent.face_ctrl.get_visible_mouth_count() == 0,
					"Legacy hoshino chibi.glb expected mouth_count==0"):
				container.remove_child(agent)
				agent.free()
				root.remove_child(container)
				container.free()
				return false
			agent.set_bubble("呜嘿~ 测试一下说话。", "happy")
			await process_frame
			await process_frame
			if not _expect(agent.face_ctrl.get_visible_mouth_count() == 0,
					"Legacy hoshino visible mouth count should remain 0"):
				container.remove_child(agent)
				agent.free()
				root.remove_child(container)
				container.free()
				return false
		else:
			var idle_vis: int = agent.face_ctrl.get_visible_mouth_count()
			if not _expect(agent.face_ctrl.mouth_count >= 2 and idle_vis == 1,
					"%s expected mouth_count>=2 and idle visible==1, got count=%d vis=%d" % [
						cid, agent.face_ctrl.mouth_count, idle_vis,
					]):
				container.remove_child(agent)
				agent.free()
				root.remove_child(container)
				container.free()
				return false
			agent.set_bubble("你好呀，今天也要元气满满地一起度过！", "happy")
			await process_frame
			await process_frame
			var speak_vis: int = agent.face_ctrl.get_visible_mouth_count()
			if not _expect(agent.face_ctrl.is_speaking and speak_vis == 1,
					"%s speaking lip-sync failed: is_speaking=%s vis=%d" % [
						cid, str(agent.face_ctrl.is_speaking), speak_vis,
					]):
				container.remove_child(agent)
				agent.free()
				root.remove_child(container)
				container.free()
				return false

		# Anti-floating-prop check: no forbidden prop mesh may remain visible
		var bad_visible: Array[String] = []
		var stack: Array[Node] = [agent.model_instance]
		while not stack.is_empty():
			var node: Node = stack.pop_back()
			if node is MeshInstance3D:
				var mi: MeshInstance3D = node as MeshInstance3D
				if mi.visible:
					var low: String = mi.name.to_lower()
					for kw: String in FORBIDDEN_VISIBLE_KEYWORDS:
						if low.contains(kw):
							bad_visible.append(String(mi.name))
							break
			for child: Node in node.get_children():
				stack.append(child)
		if not _expect(bad_visible.is_empty(),
				"%s left forbidden prop meshes visible: %s" % [cid, str(bad_visible)]):
			container.remove_child(agent)
			agent.free()
			root.remove_child(container)
			container.free()
			return false

		container.remove_child(agent)
		agent.free()

	root.remove_child(container)
	container.free()
	return true


func _test_03_preset_academy_relationships() -> bool:
	var eng: SimEngine = _make_engine()
	eng.register_resident("yuuka_pajama", Catalog.create_profile("yuuka_pajama"))
	eng.register_resident("noa_pajama", Catalog.create_profile("noa_pajama"))
	eng.register_resident("arisu_maid", Catalog.create_profile("arisu_maid"))
	eng.register_resident("momoi_maid", Catalog.create_profile("momoi_maid"))

	var g: Relations = eng.rel_graph
	var ok_sim: bool = _expect(
		_near(g.get_affinity("yuuka_pajama", "noa_pajama"), 84.0)
		and _near(g.get_affinity("arisu_maid", "momoi_maid"), 85.0)
		and _near(g.get_affinity("yuuka_pajama", "momoi_maid"), 32.0)
		and _near(g.get_affinity("yuuka_pajama", "arisu_maid"), 32.0)
		and _near(g.get_affinity("noa_pajama", "arisu_maid"), 28.0),
		"Preset pairwise affinities mismatch: yuuka-noa=%.1f arisu-momoi=%.1f yuuka-momoi=%.1f noa-arisu=%.1f" % [
			g.get_affinity("yuuka_pajama", "noa_pajama"),
			g.get_affinity("arisu_maid", "momoi_maid"),
			g.get_affinity("yuuka_pajama", "momoi_maid"),
			g.get_affinity("noa_pajama", "arisu_maid"),
		]
	)
	var ok_catalog: bool = _expect(
		_near(Catalog.get_preset_pair_affinity("ako_uniform", "hina_uniform"), 68.0)
		and _near(Catalog.get_preset_pair_affinity("hoshino", "shiroko_riding"), 82.0)
		and _near(Catalog.get_preset_pair_affinity("mika", "mari_idol"), 52.0)
		and _near(Catalog.get_preset_pair_affinity("mari_idol", "kazusa_band"), 52.0)
		and _near(Catalog.get_preset_pair_affinity("hina_dress", "aru_dress"), 38.0)
		and _near(Catalog.get_preset_pair_affinity("ako_dress", "aru_dress"), 28.0)
		and _near(Catalog.get_preset_pair_affinity("kisaki", "mika"), 15.0),
		"Catalog canonical pair / same-school / cross-school affinity check failed"
	)
	return ok_sim and ok_catalog


func _test_04_missing_furniture_fallback() -> bool:
	var eng: SimEngine = _make_engine()
	var arisu: Resident = eng.register_resident("arisu_maid", Catalog.create_profile("arisu_maid"))
	eng.rel_graph.set_affinity(PLAYER, "arisu_maid", 72.0)
	var decision: Dictionary = eng.submit_user_message("arisu_maid", "去打会儿街机游戏吧", true)
	if not _expect(decision.get("suggested_action") == "play_arcade" and decision.get("verdict") == "accept"
			and arisu.active_task.get("action") == "play_phone" and arisu.active_task.get("target") == "Sofa_01",
			"Missing Arcade_01 must degrade play_arcade -> Sofa_01/play_phone, got %s" % str(arisu.active_task)):
		return false

	# Verify all 4 fallback pairs against DEFAULT_SPACE_WHITELIST
	var fb_coffee: Dictionary = eng.planner.sanitize_user_response({}, {
		"verdict": "accept", "suggested_action": "brew_coffee", "suggested_target": "CoffeeBar_01",
	}, Resident.DEFAULT_SPACE_WHITELIST)
	var fb_tea: Dictionary = eng.planner.sanitize_user_response({}, {
		"verdict": "accept", "suggested_action": "tea_party", "suggested_target": "TeaSet_01",
	}, Resident.DEFAULT_SPACE_WHITELIST)
	var fb_book: Dictionary = eng.planner.sanitize_user_response({}, {
		"verdict": "accept", "suggested_action": "read_book", "suggested_target": "Bookcase_01",
	}, Resident.DEFAULT_SPACE_WHITELIST)
	return _expect(
		fb_coffee["schedule"].size() == 1 and fb_coffee["schedule"][0]["action"] == "eat_snack" and fb_coffee["schedule"][0]["target"] == "Fridge_01"
		and fb_tea["schedule"].size() == 1 and fb_tea["schedule"][0]["action"] == "eat_snack" and fb_tea["schedule"][0]["target"] == "Fridge_01"
		and fb_book["schedule"].size() == 1 and fb_book["schedule"][0]["action"] == "study" and fb_book["schedule"][0]["target"] == "Desk_01",
		"Fallback action map did not degrade coffee/tea/book cleanly"
	)


func _test_05_dynamic_ba_whitelist_and_rates() -> bool:
	var eng: SimEngine = _make_engine()
	eng.set_space_whitelist("room_ako", _make_extended_whitelist())
	var mika: Resident = eng.register_resident("mika", Catalog.create_profile("mika"))
	eng.rel_graph.set_affinity(PLAYER, "mika", 75.0)

	# 1. Message dispatch for all 4 new furniture actions
	var msg_cases: Array[Array] = [
		["去打会儿街机游戏吧", "play_arcade", "Arcade_01"],
		["去冲杯手冲咖啡提神吧", "brew_coffee", "CoffeeBar_01"],
		["一起享用英式下午茶蛋糕卷吧", "tea_party", "TeaSet_01"],
		["去书柜翻翻藏书小说吧", "read_book", "Bookcase_01"],
	]
	for item: Array in msg_cases:
		var dec: Dictionary = eng.submit_user_message("mika", String(item[0]), true)
		if not _expect(dec.get("verdict") == "accept" and mika.active_task.get("action") == item[1]
				and mika.active_task.get("target") == item[2],
				"Message '%s' expected %s@%s, got %s" % [item[0], item[1], item[2], str(mika.active_task)]):
			return false

	# 2. Direct action dispatch + exact 5-need rate checks
	var rate_checks: Array[Array] = [
		["Arcade_01", "play_arcade", -1.1, -0.65, 4.6, -4.2, -0.28],
		["CoffeeBar_01", "brew_coffee", 3.4, 1.5, 2.8, -3.2, -0.28],
		["TeaSet_01", "tea_party", 1.6, 4.8, 4.0, -3.8, -0.28 + 1.2],
		["Bookcase_01", "read_book", -0.8, -0.45, 2.6, -2.8, -0.28],
	]
	for rc: Array in rate_checks:
		mika.energy = 60.0
		mika.hunger = 60.0
		mika.mood = 50.0
		mika.stress = 40.0
		mika.social = 60.0
		var direct: Dictionary = eng.submit_direct_action("mika", String(rc[0]), String(rc[1]))
		if not _expect(direct.get("verdict") == "accept" and mika.active_task.get("target") == rc[0]
				and mika.active_task.get("action") == rc[1],
				"Direct action %s@%s failed" % [rc[1], rc[0]]):
			return false
		eng.step(2.0, 2.0, {}, true)
		if not _expect(
			_near(mika.energy, 60.0 + float(rc[2]) * 2.0)
			and _near(mika.hunger, 60.0 + float(rc[3]) * 2.0)
			and _near(mika.mood, 50.0 + float(rc[4]) * 2.0)
			and _near(mika.stress, 40.0 + float(rc[5]) * 2.0)
			and _near(mika.social, 60.0 + float(rc[6]) * 2.0),
			"Rates mismatch for %s: E=%.2f H=%.2f M=%.2f St=%.2f So=%.2f" % [
				rc[1], mika.energy, mika.hunger, mika.mood, mika.stress, mika.social,
			]
		):
			return false
	return true


func _test_06_persona_driven_autonomy_and_night_guard() -> bool:
	var eng: SimEngine = _make_engine()
	var wl: Dictionary = _make_extended_whitelist()
	eng.set_space_whitelist("room_ako", wl)

	var arisu_prof: Profile = Catalog.create_profile("arisu_maid")
	var mika_prof: Profile = Catalog.create_profile("mika")
	var arisu: Resident = eng.register_resident("arisu_maid", arisu_prof)
	var mika: Resident = eng.register_resident("mika", mika_prof)
	arisu.day_plan = []
	mika.day_plan = []

	var nobody: Array[String] = []
	var arisu_task: Dictionary = arisu.pick_autonomous_task(14.0, arisu_prof, {}, nobody, eng.rel_graph, wl)
	var mika_task: Dictionary = mika.pick_autonomous_task(14.0, mika_prof, {}, nobody, eng.rel_graph, wl)
	if not _expect(arisu_task.get("action") == "play_arcade" and arisu_task.get("target") == "Arcade_01",
			"Arisu should autonomously prefer Arcade_01/play_arcade, got %s" % str(arisu_task)):
		return false
	if not _expect(mika_task.get("action") == "tea_party" and mika_task.get("target") == "TeaSet_01",
			"Mika should autonomously prefer TeaSet_01/tea_party, got %s" % str(mika_task)):
		return false

	# Night protection at 23:30: Arisu must NEVER autonomously pick play_arcade
	arisu.day_plan = [Resident.make_plan_item(23.5, "room_ako", "play_arcade", "Arcade_01", 10.0, "深夜打街机")]
	var full_bed_free_arcade: Dictionary = {
		"Bed_01": {"free_slots": 0, "occupants": ["other"]},
		"Desk_01": {"free_slots": 1, "occupants": []},
		"Fridge_01": {"free_slots": 1, "occupants": []},
		"Sofa_01": {"free_slots": 1, "occupants": []},
		"Window_01": {"free_slots": 1, "occupants": []},
		"Arcade_01": {"free_slots": 1, "occupants": []},
		"TeaSet_01": {"free_slots": 1, "occupants": []},
		"Room": {"free_slots": 10, "occupants": []},
	}
	arisu.energy = 75.0
	var night_tired: Dictionary = arisu.pick_autonomous_task(23.5, arisu_prof, full_bed_free_arcade, nobody, eng.rel_graph, wl)
	arisu.energy = 100.0
	var night_rested: Dictionary = arisu.pick_autonomous_task(23.5, arisu_prof, full_bed_free_arcade, nobody, eng.rel_graph, wl)
	return _expect(
		night_tired.get("action") != "play_arcade" and night_rested.get("action") != "play_arcade",
		"Arisu must never pick play_arcade at 23:30 (tired=%s, rested=%s)" % [str(night_tired), str(night_rested)]
	)


func _test_07_hot_remove_furniture_aborts_safely() -> bool:
	var eng: SimEngine = _make_engine()
	eng.set_space_whitelist("room_ako", _make_extended_whitelist())
	var arisu: Resident = eng.register_resident("arisu_maid", Catalog.create_profile("arisu_maid"))
	eng.rel_graph.set_affinity(PLAYER, "arisu_maid", 75.0)

	var abort_logs: Array[String] = []
	eng.sim_log_emitted.connect(func(tag: String, msg: String, _hex: String) -> void:
		if tag == "task_aborted":
			abort_logs.append(msg)
	)
	eng.submit_direct_action("arisu_maid", "Arcade_01", "play_arcade")
	if not _expect(arisu.task_phase == "interacting" and arisu.active_task.get("target") == "Arcade_01",
			"Arisu should be playing at Arcade_01 before removal"):
		return false

	# Hot-remove Arcade_01 by restoring default whitelist
	eng.set_space_whitelist("room_ako", Resident.DEFAULT_SPACE_WHITELIST)
	return _expect(
		arisu.task_phase == "idle" and arisu.active_task.is_empty()
		and not abort_logs.is_empty() and abort_logs.back().contains("家具布局已更新"),
		"Hot-removing Arcade_01 must safely abort task to idle with layout update log"
	)


func _test_08_off_room_memory_persistence() -> bool:
	var eng: SimEngine = _make_engine()
	var noa: Resident = eng.register_resident("noa_pajama", Catalog.create_profile("noa_pajama"))
	var yuuka: Resident = eng.register_resident("yuuka_pajama", Catalog.create_profile("yuuka_pajama"))
	eng.rel_graph.set_affinity(PLAYER, "noa_pajama", 65.0, "手账纪念", eng.current_day)
	noa.add_diary_entry(1, "和老师一起品了大吉岭红茶。", "明天也要写满新一页手账。")
	noa.add_long_term_memory("记得老师喜欢微甜的红茶")
	noa.record_event("14:20", "整理了研讨会会议记录")
	eng.submit_direct_action("noa_pajama", "Desk_01", "study")

	var saved_e: float = noa.energy
	var saved_h: float = noa.hunger
	var saved_m: float = noa.mood
	var saved_st: float = noa.stress
	var saved_so: float = noa.social

	# Leave room
	eng.set_resident_in_room("noa_pajama", false)
	if not _expect(not noa.in_room and noa.task_phase == "idle" and noa.active_task.is_empty()
			and not eng.get_in_room_resident_ids("room_ako").has("noa_pajama")
			and eng.get_in_room_resident_ids("room_ako") == ["yuuka_pajama"],
			"set_resident_in_room(false) must deactivate resident and free room membership"):
		return false

	# Verify Yuuka can freely take Desk_01 and 120s simulation does NOT drain Noa's needs
	yuuka.energy = 80.0
	eng.submit_direct_action("yuuka_pajama", "Desk_01", "study")
	eng.step(120.0, 120.0, {}, true)
	if not _expect(
		_near(noa.energy, saved_e) and _near(noa.hunger, saved_h) and _near(noa.mood, saved_m)
		and _near(noa.stress, saved_st) and _near(noa.social, saved_so),
		"Off-room resident needs must not decay during 120s step"
	):
		return false

	# Cross midnight while Noa is off-room: on_day_advanced must still rotate her events
	eng.jump_to_hour(0.5)
	if not _expect(eng.current_day == 2 and noa.today_events.is_empty()
			and noa.last_day_events_backup.size() >= 1,
			"Overnight day rollover must still run on_day_advanced for off-room residents"):
		return false

	# Re-enter room: memories, diary, and +65.0 affinity remain 100% intact
	eng.set_resident_in_room("noa_pajama", true)
	return _expect(
		noa.in_room and _near(noa.idle_decision_timer, 3.0)
		and eng.get_in_room_resident_ids("room_ako").has("noa_pajama")
		and _near(eng.rel_graph.get_affinity(PLAYER, "noa_pajama"), 65.0)
		and noa.diary_entries.size() == 1
		and String(noa.diary_entries[0]["summary"]).contains("大吉岭红茶")
		and noa.long_term_memories.has("记得老师喜欢微甜的红茶"),
		"Re-entering room must preserve diary, long-term memory, and affinity intact"
	)


func _test_09_new_character_offline_replies() -> bool:
	var eng: SimEngine = _make_engine()
	var sample_ids: PackedStringArray = ["arisu_maid", "kisaki", "mika"]
	for cid: String in sample_ids:
		eng.register_resident(cid, Catalog.create_profile(cid))

	var spoken: Dictionary = {}
	eng.resident_spoke.connect(func(agent_id: String, text: String, _emo: String, _verdict: String) -> void:
		spoken[agent_id] = text
	)

	var tiers: Array[float] = [80.0, 35.0, 0.0, -40.0, -80.0]
	var per_char_replies: Dictionary = {"arisu_maid": [], "kisaki": [], "mika": []}
	for aff: float in tiers:
		var tier_batch: Array[String] = []
		for cid: String in sample_ids:
			eng.rel_graph.set_affinity(PLAYER, cid, aff)
			spoken.erase(cid)
			eng.submit_user_message(cid, "今天过得怎么样？", true)
			var reply: String = str(spoken.get(cid, "")).strip_edges()
			if not _expect(not reply.is_empty(), "Empty offline reply for %s at affinity %.1f" % [cid, aff]):
				return false
			if not _expect(not tier_batch.has(reply), "Duplicate reply across characters at aff=%.1f: %s" % [aff, reply]):
				return false
			tier_batch.append(reply)
			var arr: Array = per_char_replies[cid]
			if not _expect(not arr.has(reply), "Character %s repeated identical reply across tiers: %s" % [cid, reply]):
				return false
			arr.append(reply)
	return true


func _test_10_extended_save_load_roundtrip() -> bool:
	var eng: SimEngine = _make_engine()
	var custom_wl: Dictionary = _make_extended_whitelist()
	eng.set_space_whitelist("room_ako", custom_wl)

	var noa: Resident = eng.register_resident("noa_pajama", Catalog.create_profile("noa_pajama"))
	var kisaki: Resident = eng.register_resident("kisaki", Catalog.create_profile("kisaki"))
	var arisu: Resident = eng.register_resident("arisu_maid", Catalog.create_profile("arisu_maid"))
	eng.rel_graph.set_affinity(PLAYER, "noa_pajama", 68.5, "手账共读", eng.current_day)
	noa.add_diary_entry(1, "离场前记下的手账。", "下次再见。")
	noa.add_long_term_memory("离场后依旧记得的约定")
	eng.set_resident_in_room("noa_pajama", false)
	eng.submit_direct_action("arisu_maid", "Arcade_01", "play_arcade")

	_save_touched = true
	if not _expect(eng.save_to_file(SAVE_PATH), "Failed to save extended LifeSimEngine state"):
		return false

	var loaded: SimEngine = _make_engine()
	if not _expect(loaded.load_from_file(SAVE_PATH), "Failed to load extended LifeSimEngine save"):
		return false

	var loaded_noa: Resident = loaded.get_resident("noa_pajama")
	var loaded_kisaki: Resident = loaded.get_resident("kisaki")
	var loaded_arisu: Resident = loaded.get_resident("arisu_maid")
	var loaded_arisu_prof: Profile = loaded.profiles.get("arisu_maid") as Profile
	var loaded_kisaki_prof: Profile = loaded.profiles.get("kisaki") as Profile

	return _expect(
		loaded.get_space_whitelist("room_ako") == custom_wl
		and loaded_noa != null and not loaded_noa.in_room
		and loaded_noa.diary_entries.size() == 1
		and loaded_noa.long_term_memories.has("离场后依旧记得的约定")
		and _near(loaded.rel_graph.get_affinity(PLAYER, "noa_pajama"), 68.5)
		and loaded_kisaki != null and loaded_kisaki.in_room
		and loaded_kisaki_prof != null and loaded_kisaki_prof.school_or_club == "山海经·玄龙门"
		and _near(loaded_kisaki_prof.tea_coffee_affinity, 1.50)
		and loaded_arisu != null and loaded_arisu.in_room
		and loaded_arisu.active_task.get("action") == "play_arcade"
		and loaded_arisu.active_task.get("target") == "Arcade_01"
		and loaded_arisu_prof != null and loaded_arisu_prof.school_or_club == "千年·游戏开发部"
		and _near(loaded_arisu_prof.game_affinity, 1.75)
		and loaded.get_in_room_resident_ids("room_ako").size() == 2
		and not loaded.get_in_room_resident_ids("room_ako").has("noa_pajama")
		and kisaki.in_room and arisu.in_room,
		"Extended save/load roundtrip failed to preserve dynamic whitelists, in_room flag, or 16-character profile fields"
	)
