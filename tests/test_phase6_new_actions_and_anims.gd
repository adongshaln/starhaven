extends SceneTree

const Profile = preload("res://scripts/ChibiProfile.gd")
const Catalog = preload("res://scripts/CharacterCatalog.gd")
const Relations = preload("res://scripts/sim/RelationshipGraph.gd")
const Resident = preload("res://scripts/sim/ResidentLifeState.gd")
const Evaluator = preload("res://scripts/sim/ComplianceEvaluator.gd")
const Planner = preload("res://scripts/sim/LightAIPlanner.gd")
const SimEngine = preload("res://scripts/sim/LifeSimEngine.gd")

const PLAYER: String = Relations.PLAYER_ID
const MAX_FRAME_STEP: float = 0.14

const NEW_ACTIONS_SPEC: Array[Dictionary] = [
	{
		"action": "play_piano",
		"target": "Piano_01",
		"rates": [-0.25, -0.15, 1.75, -1.95],
		"fb_action": "rest",
		"fb_target": "Sofa_01",
		"props": [],
		"seated": true,
		"prompt": "去弹会儿钢琴吧",
	},
	{
		"action": "play_guitar",
		"target": "Guitar_01",
		"rates": [-0.35, -0.18, 1.85, -1.55],
		"fb_action": "play_phone",
		"fb_target": "Sofa_01",
		"props": ["guitar_prop"],
		"seated": false,
		"prompt": "去弹一段电贝斯练乐队吧",
	},
	{
		"action": "paint_art",
		"target": "Easel_01",
		"rates": [-0.22, -0.14, 1.45, -1.15],
		"fb_action": "study",
		"fb_target": "Desk_01",
		"props": ["paintbrush_prop", "palette_prop"],
		"seated": false,
		"prompt": "去画架画张插画",
	},
	{
		"action": "tune_bike",
		"target": "BikeRack_01",
		"rates": [-0.32, -0.20, 1.35, -1.05],
		"fb_action": "wander",
		"fb_target": "Room",
		"props": ["wrench_prop"],
		"seated": false,
		"prompt": "去保养一下公路车吧",
	},
	{
		"action": "groom_vanity",
		"target": "Vanity_01",
		"rates": [-0.10, -0.08, 1.65, -0.95],
		"fb_action": "rest",
		"fb_target": "Sofa_01",
		"props": [],
		"seated": true,
		"prompt": "去梳妆镜前整理头发打扮一下",
	},
	{
		"action": "browse_shelf",
		"target": "Shelf_01",
		"rates": [-0.14, -0.08, 1.05, -0.55],
		"fb_action": "wander",
		"fb_target": "Room",
		"props": ["basket_prop"],
		"seated": false,
		"prompt": "帮我逛逛便利店货架挑点零食",
	},
	{
		"action": "shop_checkout",
		"target": "Checkout_01",
		"rates": [-0.12, -0.06, 0.90, -0.40],
		"fb_action": "wander",
		"fb_target": "Room",
		"props": [],
		"seated": false,
		"prompt": "去收银台结账买单吧",
	},
	{
		"action": "stretch_exercise",
		"target": "Fitness_01",
		"rates": [-0.42, -0.25, 1.25, -1.45],
		"fb_action": "rest",
		"fb_target": "Sofa_01",
		"props": [],
		"seated": false,
		"prompt": "去瑜伽垫拉伸健身一下",
	},
]

const ALL_NEW_PROP_FIELDS: PackedStringArray = [
	"guitar_prop",
	"paintbrush_prop",
	"palette_prop",
	"wrench_prop",
	"basket_prop",
]

var _baseline_nodes: int = 0
var _case_number: int = 0
var _failed_assertions: int = 0
var _spawned_nodes: Array[Node] = []
var _tracked_ids: Array[int] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	seed(6001)
	_baseline_nodes = get_node_count()

	var cases: Array[Callable] = [
		_test_01_sim_core_8_actions_rates_and_fallbacks,
		_test_02_nlu_8_of_8_intent_fatigue_and_planner,
		_test_03_autonomous_preferences_across_spaces,
		_test_04_props_and_8_choreographies_3d_rig,
		_test_05_piano_no_teleport_dismount,
		_test_06_zero_leak_cleanup,
	]

	for test_fn: Callable in cases:
		_case_number += 1
		var before_fail: int = _failed_assertions
		await test_fn.call()
		if before_fail == _failed_assertions:
			print("[PHASE6_G2 %d/6] PASS %s" % [_case_number, test_fn.get_method()])
		else:
			printerr("[PHASE6_G2 %d/6] FAIL %s" % [_case_number, test_fn.get_method()])

	if _failed_assertions == 0:
		print("[PHASE6_G2] 6/6 PASS")
	else:
		printerr("[PHASE6_G2] %d failed assertions" % _failed_assertions)
	_cleanup_spawned()
	quit(0 if _failed_assertions == 0 else 1)


func _expect(cond: bool, msg: String) -> bool:
	if not cond:
		_failed_assertions += 1
		printerr("[PHASE6_G2 %d/6] FAIL %s" % [_case_number, msg])
	return cond


func _near(a: float, b: float, eps: float = 0.001) -> bool:
	return absf(a - b) <= eps


func _track_node(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if not _spawned_nodes.has(node):
		_spawned_nodes.append(node)
	var nid: int = node.get_instance_id()
	if not _tracked_ids.has(nid):
		_tracked_ids.append(nid)


func _collect_descendant_ids(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var nid: int = node.get_instance_id()
	if not _tracked_ids.has(nid):
		_tracked_ids.append(nid)
	for child: Node in node.find_children("*", "", true, false):
		var cid: int = child.get_instance_id()
		if not _tracked_ids.has(cid):
			_tracked_ids.append(cid)


func _free_node_now(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	_collect_descendant_ids(node)
	_spawned_nodes.erase(node)
	if node is SimEngine:
		var eng: SimEngine = node as SimEngine
		if eng.planner != null and is_instance_valid(eng.planner) and eng.planner.get_parent() == eng:
			eng.remove_child(eng.planner)
			eng.planner.free()
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.free()


func _cleanup_spawned() -> void:
	var list: Array[Node] = _spawned_nodes.duplicate()
	list.reverse()
	for node: Node in list:
		_free_node_now(node)
	_spawned_nodes.clear()


func _make_full_phase6_whitelist() -> Dictionary:
	var wl: Dictionary = Resident.DEFAULT_SPACE_WHITELIST.duplicate(true)
	for spec: Dictionary in NEW_ACTIONS_SPEC:
		var tgt: String = str(spec["target"])
		var act: String = str(spec["action"])
		wl[tgt] = [act]
	return wl


func _make_engine() -> SimEngine:
	var eng: SimEngine = SimEngine.new()
	root.add_child(eng)
	eng.planner.api_key = ""
	_track_node(eng)
	return eng


func _make_mock_furniture(furn_id: String, action_name: String, world_pos: Vector3, seated: bool) -> InteractableFurniture:
	var furn: InteractableFurniture = InteractableFurniture.new()
	furn.name = furn_id
	furn.furniture_id = furn_id
	furn.display_name = furn_id
	furn.supported_actions = PackedStringArray([action_name])
	furn.interaction_pose = action_name
	furn.action_facing_yaw_deg = 180.0
	furn.position = world_pos

	var ip: Marker3D = Marker3D.new()
	ip.name = "InteractPoint"
	ip.position = Vector3(0.0, 0.0, 0.62)
	furn.add_child(ip)
	furn.interact_point = ip

	var aa: Marker3D = Marker3D.new()
	aa.name = "ActionAnchor"
	aa.position = Vector3(0.0, 0.34 if seated else 0.0, 0.12 if seated else 0.48)
	furn.add_child(aa)
	furn.action_anchor = aa

	furn.configure_extra_slots([])
	return furn


func _test_01_sim_core_8_actions_rates_and_fallbacks() -> void:
	var eng: SimEngine = _make_engine()
	var full_wl: Dictionary = _make_full_phase6_whitelist()

	# DEFAULT_SPACE_WHITELIST must stay untouched for backward compatibility
	for spec: Dictionary in NEW_ACTIONS_SPEC:
		var act: String = str(spec["action"])
		var tgt: String = str(spec["target"])
		var fb_act: String = str(spec["fb_action"])
		var fb_tgt: String = str(spec["fb_target"])
		var expected_rates: Array = spec["rates"] as Array

		_expect(not Resident.DEFAULT_SPACE_WHITELIST.has(tgt),
			"DEFAULT_SPACE_WHITELIST must not contain new furniture %s" % tgt)
		_expect(Resident.EXTENDED_ACTION_TARGETS.get(act, "") == tgt,
			"EXTENDED_ACTION_TARGETS[%s] expected %s, got %s" % [act, tgt, str(Resident.EXTENDED_ACTION_TARGETS.get(act, ""))])
		_expect(Resident.ACTION_RATES.has(act), "ACTION_RATES must contain %s" % act)
		_expect(Resident.FALLBACK_ACTION_MAP.has(act), "FALLBACK_ACTION_MAP must contain %s" % act)

		# Verify exact 4-need rates table
		var raw_rates: Variant = Resident.ACTION_RATES.get(act, [])
		_expect(raw_rates is Array and (raw_rates as Array).size() == 4, "Rates array size == 4 for %s" % act)
		if raw_rates is Array and (raw_rates as Array).size() == 4:
			var rates_arr: Array = raw_rates as Array
			for idx: int in range(4):
				_expect(_near(float(rates_arr[idx]), float(expected_rates[idx])),
					"Rate[%d] mismatch for %s: expected %.2f got %.2f" % [idx, act, float(expected_rates[idx]), float(rates_arr[idx])])

		# Default whitelist fallback resolution
		var degraded: Dictionary = Resident.resolve_action_or_fallback(act, tgt, Resident.DEFAULT_SPACE_WHITELIST)
		_expect(str(degraded.get("action", "")) == fb_act and str(degraded.get("target", "")) == fb_tgt,
			"Fallback mismatch for %s: expected %s@%s got %s" % [act, fb_act, fb_tgt, str(degraded)])

		var san_degraded: Dictionary = eng.planner.sanitize_user_response({}, {
			"verdict": "accept", "suggested_action": act, "suggested_target": tgt,
		}, Resident.DEFAULT_SPACE_WHITELIST)
		var sched_deg: Array = san_degraded.get("schedule", []) as Array
		_expect(sched_deg.size() == 1 and str(sched_deg[0].get("action", "")) == fb_act and str(sched_deg[0].get("target", "")) == fb_tgt,
			"Planner fallback schedule mismatch for %s: %s" % [act, str(sched_deg)])

		# Extended whitelist exact hit
		var direct: Dictionary = Resident.resolve_action_or_fallback(act, tgt, full_wl)
		_expect(str(direct.get("action", "")) == act and str(direct.get("target", "")) == tgt,
			"Full whitelist must resolve %s@%s directly, got %s" % [act, tgt, str(direct)])

	# Verify runtime step_needs applies exact rates for all 8 actions
	eng.set_space_whitelist("room_ako", full_wl)
	var hina: Resident = eng.register_resident("hina_dress", Catalog.create_profile("hina_dress"))
	eng.rel_graph.set_affinity(PLAYER, "hina_dress", 80.0)
	for spec: Dictionary in NEW_ACTIONS_SPEC:
		var act: String = str(spec["action"])
		var tgt: String = str(spec["target"])
		var rates_arr: Array = spec["rates"] as Array
		hina.energy = 70.0
		hina.hunger = 70.0
		hina.mood = 55.0
		hina.stress = 50.0
		hina.social = 60.0
		var res: Dictionary = eng.submit_direct_action("hina_dress", tgt, act)
		_expect(str(res.get("verdict", "")) == "accept" and str(hina.active_task.get("action", "")) == act
			and str(hina.active_task.get("target", "")) == tgt,
			"Direct action %s@%s should accept and assign" % [act, tgt])
		eng.step(2.0, 2.0, {}, true)
		_expect(
			_near(hina.energy, 70.0 + float(rates_arr[0]) * 2.0)
			and _near(hina.hunger, 70.0 + float(rates_arr[1]) * 2.0)
			and _near(hina.mood, 55.0 + float(rates_arr[2]) * 2.0)
			and _near(hina.stress, 50.0 + float(rates_arr[3]) * 2.0),
			"Runtime step_needs mismatch for %s: E=%.2f H=%.2f M=%.2f St=%.2f" % [
				act, hina.energy, hina.hunger, hina.mood, hina.stress,
			]
		)

	_free_node_now(eng)


func _test_02_nlu_8_of_8_intent_fatigue_and_planner() -> void:
	var eng: SimEngine = _make_engine()
	var full_wl: Dictionary = _make_full_phase6_whitelist()
	eng.set_space_whitelist("room_ako", full_wl)

	var hina_prof: Profile = Catalog.create_profile("hina_dress")
	var hina: Resident = eng.register_resident("hina_dress", hina_prof)
	eng.rel_graph.set_affinity(PLAYER, "hina_dress", 72.0)
	hina.energy = 78.0
	hina.stress = 28.0

	# 8/8 natural language command parsing
	for spec: Dictionary in NEW_ACTIONS_SPEC:
		var act: String = str(spec["action"])
		var tgt: String = str(spec["target"])
		var prompt: String = str(spec["prompt"])
		var decision: Dictionary = Evaluator.evaluate(prompt, 72.0, hina, hina_prof, 0.0)
		_expect(str(decision.get("suggested_action", "")) == act and str(decision.get("suggested_target", "")) == tgt
			and str(decision.get("verdict", "")) == "accept",
			"NLU '%s' expected %s@%s accept, got %s" % [prompt, act, tgt, str(decision)])

	# Extra natural phrasing check: "挑点面包吧" -> browse_shelf @ Shelf_01
	var bread_dec: Dictionary = Evaluator.evaluate("挑点面包吧", 72.0, hina, hina_prof, 0.0)
	_expect(str(bread_dec.get("suggested_action", "")) == "browse_shelf"
		and str(bread_dec.get("suggested_target", "")) == "Shelf_01",
		"NLU '挑点面包吧' must resolve to browse_shelf@Shelf_01, got %s" % str(bread_dec))

	# Fatigue classification: stretch_exercise & tune_bike negotiate when energy < 22,
	# while pleasant leisure actions (play_piano / play_guitar / groom_vanity / browse_shelf) still accept
	hina.energy = 15.0
	for tiring_prompt: Array in [["去瑜伽垫拉伸健身一下", "stretch_exercise"], ["去保养一下公路车吧", "tune_bike"]]:
		var tired_dec: Dictionary = Evaluator.evaluate(String(tiring_prompt[0]), 55.0, hina, hina_prof, 0.0)
		_expect(str(tired_dec.get("suggested_action", "")) == String(tiring_prompt[1])
			and str(tired_dec.get("verdict", "")) == "negotiate",
			"Low energy (<22) %s must negotiate, got %s" % [String(tiring_prompt[1]), str(tired_dec)])
	for pleasant_prompt: Array in [
		["去弹会儿钢琴吧", "play_piano"],
		["去弹一段电贝斯吧", "play_guitar"],
		["去梳妆镜前打扮一下", "groom_vanity"],
		["帮我逛逛便利店货架挑点零食", "browse_shelf"],
	]:
		var pl_dec: Dictionary = Evaluator.evaluate(String(pleasant_prompt[0]), 55.0, hina, hina_prof, 0.0)
		_expect(str(pl_dec.get("intent_kind", "")) == "pleasant" and str(pl_dec.get("verdict", "")) == "accept",
			"Pleasant leisure %s must stay pleasant+accept even at low energy, got %s" % [String(pleasant_prompt[1]), str(pl_dec)])

	# Planner end-to-end offline reply + task dispatch for "去弹会儿钢琴吧" and "挑点面包吧"
	hina.energy = 78.0
	var spoken: Array[String] = []
	eng.resident_spoke.connect(func(_id: String, text: String, _emo: String, _verdict: String) -> void:
		spoken.append(text)
	)
	eng.submit_user_message("hina_dress", "去弹会儿钢琴吧", true)
	_expect(str(hina.active_task.get("action", "")) == "play_piano" and str(hina.active_task.get("target", "")) == "Piano_01"
		and not spoken.is_empty() and spoken.back().contains("钢琴"),
		"Hina offline reply & dispatch for piano failed: task=%s reply=%s" % [str(hina.active_task), str(spoken)])

	eng.submit_user_message("hina_dress", "挑点面包吧", true)
	_expect(str(hina.active_task.get("action", "")) == "browse_shelf" and str(hina.active_task.get("target", "")) == "Shelf_01"
		and spoken.size() >= 2 and (spoken.back().contains("货架") or spoken.back().contains("面包")),
		"Offline reply & dispatch for bakery shelf failed: task=%s reply=%s" % [str(hina.active_task), str(spoken)])

	_free_node_now(eng)


func _test_03_autonomous_preferences_across_spaces() -> void:
	var eng: SimEngine = _make_engine()
	var nobody: Array[String] = []

	# 1) High-stress Hina in room with Piano_01 -> play_piano
	var piano_wl: Dictionary = Resident.DEFAULT_SPACE_WHITELIST.duplicate(true)
	piano_wl["Piano_01"] = ["play_piano"]
	var hina_prof: Profile = Catalog.create_profile("hina_dress")
	var hina: Resident = eng.register_resident("hina_dress", hina_prof)
	hina.day_plan = []
	hina.energy = 76.0
	hina.stress = 75.0
	hina.mood = 52.0
	var hina_task: Dictionary = hina.pick_autonomous_task(14.0, hina_prof, {}, nobody, eng.rel_graph, piano_wl)
	_expect(str(hina_task.get("action", "")) == "play_piano" and str(hina_task.get("target", "")) == "Piano_01",
		"High-stress Hina should autonomously prefer play_piano@Piano_01, got %s" % str(hina_task))

	# 2) Kazusa in room with Guitar_01 -> play_guitar
	var guitar_wl: Dictionary = Resident.DEFAULT_SPACE_WHITELIST.duplicate(true)
	guitar_wl["Guitar_01"] = ["play_guitar"]
	var kazusa_prof: Profile = Catalog.create_profile("kazusa_band")
	var kazusa: Resident = eng.register_resident("kazusa_band", kazusa_prof)
	kazusa.day_plan = []
	kazusa.energy = 78.0
	kazusa.mood = 55.0
	var kazusa_task: Dictionary = kazusa.pick_autonomous_task(14.0, kazusa_prof, {}, nobody, eng.rel_graph, guitar_wl)
	_expect(str(kazusa_task.get("action", "")) == "play_guitar" and str(kazusa_task.get("target", "")) == "Guitar_01",
		"Kazusa should autonomously prefer play_guitar@Guitar_01, got %s" % str(kazusa_task))

	# 3) Midori in room with Easel_01 -> paint_art
	var art_wl: Dictionary = Resident.DEFAULT_SPACE_WHITELIST.duplicate(true)
	art_wl["Easel_01"] = ["paint_art"]
	var midori_prof: Profile = Catalog.create_profile("midori_maid")
	var midori: Resident = eng.register_resident("midori_maid", midori_prof)
	midori.day_plan = []
	var midori_task: Dictionary = midori.pick_autonomous_task(14.0, midori_prof, {}, nobody, eng.rel_graph, art_wl)
	_expect(str(midori_task.get("action", "")) == "paint_art" and str(midori_task.get("target", "")) == "Easel_01",
		"Midori should autonomously prefer paint_art@Easel_01, got %s" % str(midori_task))

	# 4) Shiroko in room with BikeRack_01 -> tune_bike
	var bike_wl: Dictionary = Resident.DEFAULT_SPACE_WHITELIST.duplicate(true)
	bike_wl["BikeRack_01"] = ["tune_bike"]
	var shiroko_prof: Profile = Catalog.create_profile("shiroko_riding")
	var shiroko: Resident = eng.register_resident("shiroko_riding", shiroko_prof)
	shiroko.day_plan = []
	var shiroko_task: Dictionary = shiroko.pick_autonomous_task(14.0, shiroko_prof, {}, nobody, eng.rel_graph, bike_wl)
	_expect(str(shiroko_task.get("action", "")) == "tune_bike" and str(shiroko_task.get("target", "")) == "BikeRack_01",
		"Shiroko should autonomously prefer tune_bike@BikeRack_01, got %s" % str(shiroko_task))

	# 5) Mika in room with Vanity_01 -> groom_vanity
	var vanity_wl: Dictionary = Resident.DEFAULT_SPACE_WHITELIST.duplicate(true)
	vanity_wl["Vanity_01"] = ["groom_vanity"]
	var mika_prof: Profile = Catalog.create_profile("mika")
	var mika: Resident = eng.register_resident("mika", mika_prof)
	mika.day_plan = []
	var mika_task: Dictionary = mika.pick_autonomous_task(14.0, mika_prof, {}, nobody, eng.rel_graph, vanity_wl)
	_expect(str(mika_task.get("action", "")) == "groom_vanity" and str(mika_task.get("target", "")) == "Vanity_01",
		"Mika should autonomously prefer groom_vanity@Vanity_01, got %s" % str(mika_task))

	# 6) Yuuka in room with Fitness_01 -> stretch_exercise
	var fitness_wl: Dictionary = Resident.DEFAULT_SPACE_WHITELIST.duplicate(true)
	fitness_wl["Fitness_01"] = ["stretch_exercise"]
	var yuuka_prof: Profile = Catalog.create_profile("yuuka_pajama")
	var yuuka: Resident = eng.register_resident("yuuka_pajama", yuuka_prof)
	yuuka.day_plan = []
	var yuuka_task: Dictionary = yuuka.pick_autonomous_task(14.0, yuuka_prof, {}, nobody, eng.rel_graph, fitness_wl)
	_expect(str(yuuka_task.get("action", "")) == "stretch_exercise" and str(yuuka_task.get("target", "")) == "Fitness_01",
		"Yuuka should autonomously prefer stretch_exercise@Fitness_01, got %s" % str(yuuka_task))

	# 7) Shop visitor in Angel 24 with Shelf_01 + Checkout_01 -> browse_shelf first, then shop_checkout when shelf full
	var shop_wl: Dictionary = {
		"Shelf_01": ["browse_shelf"],
		"Checkout_01": ["shop_checkout"],
		"Sofa_01": ["rest", "play_phone"],
		"Room": ["wander"],
	}
	var ako_prof: Profile = Catalog.create_profile("ako_dress")
	var ako: Resident = eng.register_resident("ako_dress", ako_prof, "shop_angel24")
	ako.day_plan = []
	var shop_task: Dictionary = ako.pick_autonomous_task(14.0, ako_prof, {}, nobody, eng.rel_graph, shop_wl)
	_expect(str(shop_task.get("action", "")) == "browse_shelf" and str(shop_task.get("target", "")) == "Shelf_01",
		"Shop customer should prefer browse_shelf@Shelf_01, got %s" % str(shop_task))

	var shelf_busy: Dictionary = {
		"Shelf_01": {"free_slots": 0, "occupants": ["other"]},
		"Checkout_01": {"free_slots": 1, "occupants": []},
		"Sofa_01": {"free_slots": 1, "occupants": []},
		"Room": {"free_slots": 4, "occupants": []},
	}
	var checkout_task: Dictionary = ako.pick_autonomous_task(14.0, ako_prof, shelf_busy, nobody, eng.rel_graph, shop_wl)
	_expect(str(checkout_task.get("action", "")) == "shop_checkout" and str(checkout_task.get("target", "")) == "Checkout_01",
		"Shop customer with full shelf should prefer shop_checkout@Checkout_01, got %s" % str(checkout_task))

	_free_node_now(eng)


func _test_04_props_and_8_choreographies_3d_rig() -> void:
	var stage: Node3D = Node3D.new()
	stage.name = "Phase6ChoreographyStage"
	root.add_child(stage)
	_track_node(stage)

	var test_cids: PackedStringArray = PackedStringArray(["hina_dress", "kazusa_band", "midori_maid"])
	var agents: Array[ChibiAgent] = []
	for idx: int in range(test_cids.size()):
		var cid: String = test_cids[idx]
		var agent: ChibiAgent = ChibiAgent.new()
		agent.character_profile = Catalog.create_profile(cid)
		agent.agent_id = cid
		agent.position = Vector3(float(idx) * 2.2, 0.0, 0.62)
		stage.add_child(agent)
		agents.append(agent)

	for _warmup: int in range(4):
		await physics_frame
		await process_frame

	# Verify all 5 new handheld props exist, default hidden, cast_shadow == OFF, 0 Light3D
	for agent: ChibiAgent in agents:
		for prop_field: String in ALL_NEW_PROP_FIELDS:
			var raw_prop: Variant = agent.get(prop_field)
			var prop_node: Node3D = raw_prop as Node3D
			_expect(prop_node != null, "%s missing prop %s" % [agent.agent_id, prop_field])
			if prop_node == null:
				continue
			_expect(not prop_node.visible, "%s prop %s must default hidden" % [agent.agent_id, prop_field])
			var lights: Array[Node] = prop_node.find_children("*", "Light3D", true, false)
			_expect(lights.is_empty(), "%s prop %s must have 0 Light3D nodes" % [agent.agent_id, prop_field])
			var meshes: Array[Node] = prop_node.find_children("*", "MeshInstance3D", true, false)
			_expect(meshes.size() >= 3, "%s prop %s should have >=3 submeshes (got %d)" % [agent.agent_id, prop_field, meshes.size()])
			for m_node: Node in meshes:
				var mi: MeshInstance3D = m_node as MeshInstance3D
				_expect(mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
					"%s prop %s mesh %s must have cast_shadow == OFF" % [agent.agent_id, prop_field, mi.name])

	# Drive all 8 new micro-theaters across our 3 characters
	for s_idx: int in range(NEW_ACTIONS_SPEC.size()):
		var spec: Dictionary = NEW_ACTIONS_SPEC[s_idx]
		var act: String = str(spec["action"])
		var tgt: String = str(spec["target"])
		var seated: bool = bool(spec["seated"])
		var expected_props: Array = spec["props"] as Array

		var agent: ChibiAgent = agents[s_idx % agents.size()]
		var base_x: float = float(s_idx % agents.size()) * 2.2
		var furn: InteractableFurniture = _make_mock_furniture(tgt, act, Vector3(base_x, 0.0, 0.0), seated)
		stage.add_child(furn)

		agent.global_position = Vector3(base_x, 0.0, 0.62)
		var entered: bool = agent.enter_furniture_interaction(furn, act)
		_expect(entered, "%s failed enter_furniture_interaction(%s, %s)" % [agent.agent_id, tgt, act])

		var reached_pose: bool = false
		for _f: int in range(90):
			await physics_frame
			await process_frame
			if agent._interaction_pose_mode == act and not agent.is_transitioning():
				reached_pose = true
				break

		_expect(reached_pose, "%s did not reach pose %s (got %s)" % [agent.agent_id, act, agent._interaction_pose_mode])
		_expect(agent.motion_rig != null and agent.motion_rig.pose_mode == act,
			"%s motion_rig.pose_mode expected %s, got %s" % [
				agent.agent_id, act, agent.motion_rig.pose_mode if agent.motion_rig != null else "null",
			])

		# Run several active animation frames and check finiteness + exact prop visibility
		for _tick: int in range(8):
			await physics_frame
			await process_frame
			_expect(agent.global_position.is_finite(), "%s global_position NaN during %s" % [agent.agent_id, act])
			if agent.motion_rig != null:
				_expect(agent.motion_rig.has_live_hands and agent.motion_rig.live_left_hand_world.is_finite()
					and agent.motion_rig.live_right_hand_world.is_finite(),
					"%s live hand anchors invalid during %s" % [agent.agent_id, act])

		for prop_field: String in ALL_NEW_PROP_FIELDS:
			var prop_node: Node3D = agent.get(prop_field) as Node3D
			var want_vis: bool = expected_props.has(prop_field)
			_expect(prop_node != null and prop_node.visible == want_vis,
				"%s during %s: %s.visible expected %s got %s" % [
					agent.agent_id, act, prop_field, str(want_vis), str(prop_node.visible if prop_node != null else false),
				])
			if want_vis and prop_node != null:
				_expect(prop_node.global_position.is_finite(), "%s %s global_position NaN" % [agent.agent_id, prop_field])

		# Exit cleanly via set_idle() and assert all 5 new props return to hidden
		agent.set_idle()
		var exited: bool = false
		for _ef: int in range(90):
			await physics_frame
			await process_frame
			if not agent.is_exiting_furniture() and not agent.is_transitioning() and not agent.is_engaged_on_furniture():
				exited = true
				break
		_expect(exited, "%s did not exit %s cleanly" % [agent.agent_id, act])
		_expect(agent._interaction_pose_mode == "stand" and agent.motion_rig.pose_mode == "stand",
			"%s pose did not return to stand after %s (got %s)" % [agent.agent_id, act, agent._interaction_pose_mode])
		for prop_field: String in ALL_NEW_PROP_FIELDS:
			var prop_node: Node3D = agent.get(prop_field) as Node3D
			_expect(prop_node != null and not prop_node.visible,
				"%s prop %s remained visible after set_idle() from %s" % [agent.agent_id, prop_field, act])

		stage.remove_child(furn)
		_free_node_now(furn)

	_free_node_now(stage)


func _test_05_piano_no_teleport_dismount() -> void:
	var room: RoomBuilder = RoomBuilder.new()
	root.add_child(room)
	_track_node(room)
	room.build_room()
	for _i: int in range(4):
		await physics_frame

	var piano: InteractableFurniture = _make_mock_furniture("Piano_01", "play_piano", Vector3(-0.35, 0.0, 1.05), true)
	room.add_child(piano)

	var actor: ChibiAgent = ChibiAgent.new()
	actor.character_profile = Catalog.create_profile("hina_dress")
	actor.agent_id = "hina_dress"
	actor.position = piano.get_interact_global_position_for_slot(0)
	actor.walk_pace_scale = 0.44
	actor.choreography_pace_scale = 1.4
	room.add_child(actor)
	await physics_frame

	var entered: bool = actor.enter_furniture_interaction(piano, "play_piano")
	_expect(entered, "Hina must enter seated play_piano on Piano_01")

	var prev_pos: Vector3 = actor.global_position
	var max_step: float = 0.0
	var seated: bool = false
	for _f: int in range(120):
		await physics_frame
		var cur_pos: Vector3 = actor.global_position
		max_step = maxf(max_step, prev_pos.distance_to(cur_pos))
		prev_pos = cur_pos
		if actor._interaction_pose_mode == "play_piano" and not actor.is_transitioning():
			seated = true
			break

	_expect(seated and actor.global_position.y > 0.20,
		"Hina should be seated on elevated piano bench (seated=%s y=%.3f)" % [str(seated), actor.global_position.y])

	# Dismount via set_idle() and sample every single physics frame
	actor.set_idle()
	_expect(actor.is_exiting_furniture(), "set_idle() from play_piano must begin smooth dismount")
	var dismounted: bool = false
	var exit_frames: int = 0
	for _df: int in range(180):
		await physics_frame
		exit_frames += 1
		var cur_pos: Vector3 = actor.global_position
		max_step = maxf(max_step, prev_pos.distance_to(cur_pos))
		prev_pos = cur_pos
		if not actor.is_exiting_furniture() and not actor.is_transitioning() and not actor.is_engaged_on_furniture():
			dismounted = true
			break

	_expect(dismounted and absf(actor.global_position.y) <= 0.04 and piano.has_free_slot(),
		"Piano dismount must land on floor and free slot (dismounted=%s y=%.4f free=%s)" % [
			str(dismounted), actor.global_position.y, str(piano.has_free_slot()),
		])
	_expect(max_step <= MAX_FRAME_STEP,
		"Max single-frame step during piano sit/dismount must be <= %.2fm (got %.4fm)" % [MAX_FRAME_STEP, max_step])

	# Also verify switching directly from seated play_piano to Desk_01/study has zero teleport!
	var desk: InteractableFurniture = room.get_furniture("Desk_01")
	_expect(desk != null, "Default room must have Desk_01")
	if desk != null:
		actor.enter_furniture_interaction(piano, "play_piano")
		for _f2: int in range(120):
			await physics_frame
			var p2: Vector3 = actor.global_position
			max_step = maxf(max_step, prev_pos.distance_to(p2))
			prev_pos = p2
			if actor._interaction_pose_mode == "play_piano" and not actor.is_transitioning():
				break

		var queued: bool = actor.move_to_furniture(desk, "study")
		_expect(queued and actor.is_exiting_furniture(),
			"move_to_furniture(Desk_01) from play_piano must smoothly dismount before walking")
		var walked_floor: bool = false
		for _wf: int in range(240):
			await physics_frame
			var pw: Vector3 = actor.global_position
			max_step = maxf(max_step, prev_pos.distance_to(pw))
			prev_pos = pw
			if actor._is_moving and not actor.is_exiting_furniture() and absf(pw.y) <= 0.04:
				walked_floor = true
				break
		_expect(walked_floor and max_step <= MAX_FRAME_STEP,
			"Switching from play_piano to Desk_01 must smoothly reach floor walk with max_step=%.4fm <= %.2fm" % [
				max_step, MAX_FRAME_STEP,
			])

	print("[PHASE6_G2 5] Piano no-teleport check: max_step=%.4fm exit_frames=%d" % [max_step, exit_frames])
	_free_node_now(room)


func _test_06_zero_leak_cleanup() -> void:
	_cleanup_spawned()
	await process_frame
	await physics_frame

	for nid: int in _tracked_ids:
		_expect(not is_instance_id_valid(nid), "Node instance id=%d leaked after cleanup" % nid)

	_expect(get_node_count() == _baseline_nodes,
		"SceneTree node count must return to baseline (%d == %d)" % [get_node_count(), _baseline_nodes])
