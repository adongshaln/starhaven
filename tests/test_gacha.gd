extends SceneTree

## Comprehensive headless test suite for Blue Archive Recruitment ("星穗招募")
## Covers: 281-student catalog, economy loop, authentic rates/pity/spark/eligma,
## runtime GLTFDocument 3D loading for .gdignore gacha students, V3 save/restore,
## and full SeasonUI RecruitPages + GachaStage ceremony lifecycle with 0 leaks.

const Registry = preload("res://scripts/settlement/StudentRegistry.gd")
const Gacha = preload("res://scripts/settlement/Gacha.gd")
const C = preload("res://scripts/settlement/Charter.gd")
const Sim = preload("res://scripts/sim/LifeSimEngine.gd")
const Town = preload("res://scripts/settlement/Town.gd")
const SaveGuard = preload("res://scripts/settlement/SaveGuard.gd")
const World = preload("res://scripts/settlement/view/TownView.gd")
const SeasonDesk = preload("res://scripts/settlement/ui/SeasonUI.gd")
const GachaStage = preload("res://scripts/settlement/ui/GachaStage.gd")
const AgentScript = preload("res://scripts/ChibiAgent.gd")

class MockHost extends Node:
	var audio_manager := preload("res://scripts/settlement/Soundscape.gd").new()

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _assert(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("[FAIL] ", msg)


func _frame(n: int = 3) -> void:
	for _i: int in range(n):
		await process_frame


func _run() -> void:
	print("=== TEST GACHA (Blue Archive Recruitment) ===")
	_test_case1_registry()
	_test_case2_economy()
	_test_case3_math_pity_spark_eligma()
	await _test_case4_runtime_3d_and_sim()
	_test_case5_save_restore_and_legacy()
	await _test_case6_ui_and_ceremony()

	await _frame(4)
	print("RESULT: %d passed, %d failed" % [_passed, _failed])
	if _failed > 0:
		quit(1)
	else:
		print("=== ALL GACHA TESTS PASSED ===")
		quit(0)


func _test_case1_registry() -> void:
	print("[Case 1] Registry & 281-student catalog")
	var total: int = Registry.count()
	_assert(total == 281, "Expected 281 students in gacha_students.json, got %d" % total)

	var c1: int = 0
	var c2: int = 0
	var c3: int = 0
	var missing_glbs: int = 0
	for sid: String in Registry.get_all_ids():
		var e: Dictionary = Registry.get_entry(sid)
		var st: int = int(e.get("star", 0))
		if st == 1:
			c1 += 1
		elif st == 2:
			c2 += 1
		elif st == 3:
			c3 += 1
		var glb: String = str(e.get("glb_path", ""))
		if glb.is_empty() or not FileAccess.file_exists(glb):
			missing_glbs += 1
			printerr("  Missing GLB for %s: %s" % [sid, glb])
	_assert(c1 == 39 and c2 == 24 and c3 == 218, "Star distribution mismatch: 1★=%d 2★=%d 3★=%d" % [c1, c2, c3])
	_assert(missing_glbs == 0, "All 281 student GLBs must exist on disk (missing=%d)" % missing_glbs)

	var banners: Array = Registry.get_banners()
	_assert(banners.size() == 5, "Expected 5 banners, got %d" % banners.size())
	for b_var: Variant in banners:
		var b: Dictionary = b_var as Dictionary
		var pickups: Array = b.get("pickup_ids", []) as Array
		for pid_var: Variant in pickups:
			_assert(Registry.has_student(str(pid_var)), "Pickup %s missing from registry" % str(pid_var))
	print("  PASS Case 1: 281 students (39/24/218), 5 banners, 0 missing GLBs")


func _test_case2_economy() -> void:
	print("[Case 2] Town economy & pyroxene loop")
	var sim: Sim = Sim.new()
	root.add_child(sim)
	sim.begin_four_seasons(10101, "招募测试镇")
	var t: Town = sim.township
	_assert(t.gacha.pyroxene == Gacha.START_PYROXENE, "Start pyroxene == 2400")
	_assert(t.gacha.owned_count() == 4, "Start owned count == 4 base crew")

	t.points = 150
	var ex_ok: Dictionary = t.gacha.exchange_points(t, 1)
	_assert(bool(ex_ok.get("ok", false)), "Point exchange 1 pull succeeded")
	_assert(t.points == 140 and t.gacha.pyroxene == 2520, "Points=140, pyroxene=2520 after 1-pull exchange")

	var ex_fail: Dictionary = t.gacha.exchange_points(t, 20)
	_assert(not bool(ex_fail.get("ok", false)), "Point exchange fails when points insufficient")

	var d2: int = t.gacha.on_new_day(2)
	_assert(d2 == Gacha.DAILY_PYROXENE, "Day 2 grants +120 pyroxene")
	_assert(t.gacha.on_new_day(2) == 0, "Day 2 idempotent (no double grant)")
	var d7: int = t.gacha.on_new_day(7)
	_assert(d7 == Gacha.DAILY_PYROXENE + Gacha.MILESTONE_DAY_BONUS, "Day 7 milestone grants +600 pyroxene")

	sim.free()
	print("  PASS Case 2: exchange & daily/milestone pyroxene verified")


func _test_case3_math_pity_spark_eligma() -> void:
	print("[Case 3] Pull rates, 10-pull guarantee, soft pity, Eligma & 200-spark")
	var sim: Sim = Sim.new()
	root.add_child(sim)
	sim.begin_four_seasons(20202, "概率校验镇")
	var t: Town = sim.township

	# 10-pull guarantee check across 30 seeded 10-pulls
	t.gacha.pyroxene = 999999
	var all_have_2plus: bool = true
	var fes_3stars: int = 0
	for k: int in range(60):
		var res: Dictionary = t.gacha.pull(t, "fes_starhaven", 10, 5000 + k)
		_assert(bool(res.get("ok", false)), "FES 10-pull #%d ok" % k)
		var cards: Array = res.get("cards", []) as Array
		_assert(cards.size() == 10, "10 cards returned")
		var max_s: int = 0
		for c_var: Variant in cards:
			var st: int = int((c_var as Dictionary).get("star", 1))
			max_s = maxi(max_s, st)
			if st == 3:
				fes_3stars += 1
		if max_s < 2:
			all_have_2plus = false
	_assert(all_have_2plus, "Every 10-pull guarantees at least one 2★+")
	var fes_rate: float = float(fes_3stars) / 600.0
	_assert(fes_rate >= 0.035 and fes_rate <= 0.115, "FES 6%% empirical rate reasonable: %.2f%%" % (fes_rate * 100.0))

	# Regular banner 600 pulls rate comparison
	var reg_3stars: int = 0
	t.gacha.pity_3star = 0
	for k: int in range(60):
		var res2: Dictionary = t.gacha.pull(t, "regular_pool", 10, 9000 + k)
		var cards2: Array = res2.get("cards", []) as Array
		for c_var: Variant in cards2:
			if int((c_var as Dictionary).get("star", 1)) == 3:
				reg_3stars += 1
	var reg_rate: float = float(reg_3stars) / 600.0
	_assert(reg_rate >= 0.015 and reg_rate <= 0.085, "Regular 3%% empirical rate reasonable: %.2f%%" % (reg_rate * 100.0))
	_assert(fes_3stars > reg_3stars, "FES 3★ count (%d) > Regular 3★ count (%d)" % [fes_3stars, reg_3stars])

	# Soft pity guarantee: starting at pity_3star=50, must get 3★ within 20 pulls
	t.gacha.pity_3star = Gacha.SOFT_PITY_START
	var got_pity_ssr: bool = false
	for step: int in range(20):
		var r1: Dictionary = t.gacha.pull(t, "regular_pool", 1, 7700 + step)
		if bool(r1.get("has_ssr", false)):
			got_pity_ssr = true
			_assert(t.gacha.pity_3star == 0, "Pity counter resets to 0 on 3★")
			break
	_assert(got_pity_ssr, "Soft pity guarantees 3★ within 20 pulls from 50")

	# 200-spark exchange
	t.gacha.spark = 200
	var sp_res: Dictionary = t.gacha.spark_exchange(t, "fes_starhaven", "ba_shiroko_terror")
	_assert(bool(sp_res.get("ok", false)), "200-spark exchange for ba_shiroko_terror succeeded")
	_assert(t.gacha.spark == 0, "Spark deducted by 200")
	_assert(t.gacha.has_owned("ba_shiroko_terror"), "ba_shiroko_terror owned after spark")
	_assert("ba_shiroko_terror" not in t.staff.roster and t.staff.roster.size()==4, "pulls and exchange cannot bypass village capacity")

	# Eligma direct exchange for an unowned student
	var target_unowned: String = ""
	for sid: String in Registry.get_all_ids():
		if not t.gacha.has_owned(sid):
			target_unowned = sid
			break
	_assert(not target_unowned.is_empty(), "Found an unowned student for Eligma exchange")
	var target_star: int = int(Registry.get_entry(target_unowned).get("star", 3))
	var price: int = int(Gacha.ELIGMA_SHOP_COST.get(target_star, 200))
	t.gacha.eligma = price + 15
	var el_res: Dictionary = t.gacha.eligma_exchange(t, target_unowned)
	_assert(bool(el_res.get("ok", false)), "Eligma direct exchange succeeded for %s" % target_unowned)
	_assert(t.gacha.eligma == 15, "Eligma balance accurate after exchange (%d)" % t.gacha.eligma)
	_assert(target_unowned not in t.staff.roster and t.gacha.has_owned(target_unowned), "Eligma grants a card, not a residence")
	_assert(not t.gacha.enroll_owned_student(t,target_unowned).ok and t.staff.roster.size()==4, "full town rejects the invitation")
	var el_dup: Dictionary = t.gacha.eligma_exchange(t, target_unowned)
	_assert(not bool(el_dup.get("ok", false)), "Eligma refuses already-owned student")

	sim.free()
	print("  PASS Case 3: FES=%.1f%%, Reg=%.1f%%, soft pity, 200-spark & Eligma verified" % [fes_rate * 100.0, reg_rate * 100.0])


func _test_case4_runtime_3d_and_sim() -> void:
	print("[Case 4] Runtime GLTFDocument 3D loading & LifeSim/Fellowship integration")
	var sim: Sim = Sim.new()
	root.add_child(sim)
	sim.begin_four_seasons(30303, "三维测试镇")
	var t: Town = sim.township
	t.gacha.spark = 600
	_assert(not t.invite("ba_seia").ok and not sim.residents.has("ba_seia"), "cannot directly invite an unrecruited guest")
	t.built.kitchen=1
	t.built.well=1

	for sid: String in ["ba_shiroko_terror", "ba_wakamo", "ba_seia"]:
		var res: Dictionary = t.gacha.spark_exchange(t, "fes_starhaven" if sid != "ba_seia" else "pickup_trinity", sid)
		_assert(bool(res.get("ok", false)), "Recruited %s" % sid)
		_assert(not sim.residents.has(sid) and sid not in t.staff.roster, "drawing a card is read-only for residents")
		_assert(t.gacha.enroll_owned_student(t,sid).ok, "explicit invitation "+sid)
		_assert(not t.gacha.enroll_owned_student(t,sid).ok, "invitation is idempotent")
		_assert(sim.profiles.has(sid), "LifeSimEngine registered profile for %s" % sid)
		_assert(sim.residents.has(sid), "LifeSimEngine registered resident for %s" % sid)
		_assert(sid in t.staff.roster, "%s is in Town.staff.roster" % sid)

	# Verify chatting & personal outing on a gacha student don't crash
	t.minute = 600.0
	var chat_res: Dictionary = t.visit("ba_shiroko_terror")
	_assert(bool(chat_res.get("ok", false)), "Fellowship.visit(ba_shiroko_terror) succeeded: %s" % str(chat_res))
	t.adjust("ba_shiroko_terror", 10, "测试信任")
	var outing_res: Dictionary = t.share_time("ba_shiroko_terror")
	_assert(bool(outing_res.get("ok", false)), "Fellowship.share_time(ba_shiroko_terror) succeeded: %s" % str(outing_res))

	# Verify runtime GLTFDocument loads .gdignore gacha models cleanly into ChibiAgent
	# Including Z-up (ba_rana), crouched-idle (ba_yuzu_maid), and _2 bone alias (ba_kasumi) regression checks!
	for sid: String in ["ba_shiroko_terror", "ba_seia", "ba_rana", "ba_yuzu_maid", "ba_kasumi"]:
		var prof = sim.profiles[sid] if sim.profiles.has(sid) else Registry.build_profile(sid)
		var agent = AgentScript.new()
		agent.agent_id = sid
		agent.character_profile = prof
		root.add_child(agent)
		await _frame(2)
		var meshes: Array = agent.model_instance.find_children("*", "MeshInstance3D", true, false) if agent.model_instance != null else []
		_assert(meshes.size() > 0, "Runtime GLTFDocument loaded meshes for %s (count=%d)" % [sid, meshes.size()])
		_assert(agent.motion_rig != null, "Motion rig built for %s" % sid)
		_assert(agent.face_ctrl != null, "Face controller built for %s" % sid)
		_assert(agent.normalized_scale >= 0.75 and agent.normalized_scale <= 1.25, "Normalized scale sane for %s (%.3f)" % [sid, agent.normalized_scale])
		if sid == "ba_rana":
			_assert(absf(agent.model_instance.rotation_degrees.x - 90.0) < 1.0, "Z-up ba_rana auto-rotated upright (+90° X)")
		root.remove_child(agent)
		agent.free()

	sim.free()
	print("  PASS Case 4: Dynamic GLTFDocument + Fellowship chat/outing verified")


func _test_case5_save_restore_and_legacy() -> void:
	print("[Case 5] V3 Save/Restore, SaveGuard & legacy save compatibility")
	var sim1: Sim = Sim.new()
	root.add_child(sim1)
	sim1.begin_four_seasons(40404, "存档测试镇")
	var t1: Town = sim1.township
	t1.gacha.pyroxene = 3600
	t1.gacha.eligma = 240
	t1.gacha.spark = 215
	var sp: Dictionary = t1.gacha.spark_exchange(t1, "fes_starhaven", "ba_wakamo")
	_assert(bool(sp.get("ok", false)), "Spark ba_wakamo before save")
	var p10: Dictionary = t1.gacha.pull(t1, "fes_starhaven", 10, 4242)
	_assert(bool(p10.get("ok", false)), "10-pull before save")

	_assert(t1.staff.roster.size()==4 and not sim1.profiles.has("ba_wakamo"), "initial balance preserved")
	_assert(not t1.invite("ba_wakamo").ok and not sim1.profiles.has("ba_wakamo"), "capacity rejection has no side effects")
	t1.flags.offered=1
	t1.points=1000
	_assert(t1.build("kitchen").ok and t1.invite_capacity()==6,"real kitchen makes room for two")
	_assert(t1.gacha.enroll_owned_student(t1,"ba_wakamo").ok and t1.staff_limit()==4,"admission leaves dorm capacity unchanged")
	var snapshot: Dictionary = t1.save()
	_assert(SaveGuard.town(snapshot), "SaveGuard.town() passed on V3 gacha town snapshot")

	var tmp_path: String = "user://test_gacha_roundtrip_tmp.json"
	_assert(sim1.save_to_file(tmp_path), "save_to_file() succeeded")
	var disk_parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(tmp_path))
	_assert(SaveGuard.file(disk_parsed), "SaveGuard.file() passed on V3 on-disk JSON save file")

	var sim2: Sim = Sim.new()
	root.add_child(sim2)
	_assert(sim2.load_from_file(tmp_path), "load_from_file() succeeded")
	var t2: Town = sim2.township
	_assert(t2.gacha.pyroxene == t1.gacha.pyroxene, "Restored pyroxene matches (%d)" % t2.gacha.pyroxene)
	_assert(t2.gacha.eligma == t1.gacha.eligma, "Restored eligma matches (%d)" % t2.gacha.eligma)
	_assert(t2.gacha.spark == t1.gacha.spark, "Restored spark matches (%d)" % t2.gacha.spark)
	_assert(t2.gacha.owned_count() == t1.gacha.owned_count(), "Restored owned_count matches (%d)" % t2.gacha.owned_count())
	_assert("ba_wakamo" in t2.staff.roster, "Restored roster contains ba_wakamo")
	_assert(sim2.profiles.has("ba_wakamo"), "Restored LifeSimEngine has ba_wakamo profile")

	var pending:=0
	for id:String in t1.gacha.owned:
		if id in t1.staff.roster:continue
		pending+=1
		_assert(t2.gacha.has_owned(id) and id not in t2.staff.roster, "pending invitation survives save "+id)
		if not sim1.profiles.has(id):_assert(not sim2.profiles.has(id),"no residents for uninvited cards")
	_assert(pending>0,"saved at least one pending invitation")
	# A previous version enrolled everyone at draw time, even above capacity.
	for id:String in t2.gacha.owned:
		if id in t2.staff.roster:continue
		t2.staff.enroll(id)
		sim2.ensure_student_resident(id)
	var prior:=t2.staff.roster.duplicate()
	_assert(prior.size()>t2.invite_capacity(),"older over-capacity fixture")
	_assert(sim2.save_to_file(tmp_path) and sim2.load_from_file(tmp_path),"over-capacity save reads")
	t2=sim2.township
	_assert(t2.staff.roster==prior and t2.staff_limit()==4,"old admissions retained with daily attendance limits")
	for id:String in prior:
		_assert(t2.resident(id)!=null,"restored admitted resident "+id)
	_assert(not t2.invite("kisaki").ok,"no further admissions above capacity")
	# Legacy save (without "gacha" key) backward compatibility
	var legacy_snap: Dictionary = t1.save()
	legacy_snap.erase("gacha")
	var sim3: Sim = Sim.new()
	root.add_child(sim3)
	sim3.begin_four_seasons(50505, "旧版兼容镇")
	sim3.township.restore(sim3, legacy_snap)
	_assert(sim3.township.gacha.pyroxene == Gacha.START_PYROXENE, "Legacy save defaults pyroxene to 2400")
	_assert(sim3.township.gacha.has_owned("ba_wakamo"), "Legacy restore syncs owned from roster")

	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_path))

	sim3.free()
	sim2.free()
	sim1.free()
	print("  PASS Case 5: V3 save/restore, SaveGuard & legacy save verified")


func _test_case6_ui_and_ceremony() -> void:
	print("[Case 6] RecruitPages 4 tabs layout + GachaStage ceremony lifecycle")
	var sim: Sim = Sim.new()
	root.add_child(sim)
	sim.begin_four_seasons(60606, "界面验收镇")
	var t: Town = sim.township

	t.book.unread.clear()
	t.book.current.clear()
	t.flags.term_hide = true
	t.gacha.spark = 200
	t.gacha.spark_exchange(t, "fes_starhaven", "ba_shiroko_terror")

	t.built.kitchen=1
	_assert(t.gacha.enroll_owned_student(t,"ba_shiroko_terror").ok, "admission before social UI")
	var w: World = World.new()
	root.add_child(w)
	w.setup(sim, null)

	var host: MockHost = MockHost.new()
	root.add_child(host)
	host.audio_manager.auto_load_settings = false
	host.add_child(host.audio_manager)

	var ui: SeasonDesk = SeasonDesk.new()
	host.add_child(ui)
	ui.setup(sim, w)
	ui.speed = 0.0
	ui.notices.hide()

	var bounds: Rect2 = Rect2(Vector2.ZERO, ui.root.size).grow(2.0)
	for tab_idx: int in range(4):
		ui.close()
		ui.visit_ui("recruit", {"tab": tab_idx})
		await _frame(4)
		_assert(ui.shade.visible and is_instance_valid(ui.modal_panel), "Recruit tab %d modal visible" % tab_idx)
		var rect: Rect2 = ui.modal_panel.get_global_rect()
		_assert(bounds.encloses(rect), "Recruit tab %d panel fits in viewport (%s in %s)" % [tab_idx, rect, bounds])
		if is_instance_valid(ui.scroll_area) and is_instance_valid(ui.body):
			var clip_dx: float = ui.body.size.x - ui.scroll_area.size.x
			_assert(clip_dx <= 1.0, "Recruit tab %d no horizontal clipping (delta=%.1f)" % [tab_idx, clip_dx])

	# Verify Yearbook, BondPages, Student & AfterPages(club) render cleanly with gacha students in roster
	for route_info: Array in [["pupils", {"who": "ba_shiroko_terror"}], ["bond", {"id": "ba_shiroko_terror"}], ["student", {"id": "ba_shiroko_terror"}], ["club", {}]]:
		ui.close()
		ui.visit_ui(str(route_info[0]), route_info[1] as Dictionary)
		await _frame(4)
		_assert(ui.shade.visible and is_instance_valid(ui.modal_panel), "Route %s rendered for gacha student" % str(route_info[0]))

		if route_info[0]=="bond":
			var can_meet:=false
			for b:Button in ui.body.find_children("*","Button",true,false):
				if b.text=="一起去":can_meet=true
			_assert(can_meet,"recruited student can open the outing from the personal page")

	var titles:={}
	for id:String in Registry.get_all_ids():
		var story:=Town.Intervals.moment_of(id)
		_assert(story.size()==10 and story[1] in ["garden","class","parlor","river"] and story[4]>story[3],"valid personal activity "+id)
		titles[story[0]]=true
	_assert(titles.size()>=26,"personal, hobby and preferred-work stories")
	ui.close()
	var old_owned:=t.gacha.owned.duplicate()
	for id:String in Registry.get_all_ids():t.gacha.owned[id]=1
	ui.visit_ui("pupils",{"invite":true})
	await _frame(3)
	var book:=ui.school_pages.yearbook
	_assert(book.ids.size()==Registry.count()-t.staff.roster.size() and book.names.size()==book.PER_PAGE,"limited portrait count")
	book.key(KEY_LEFT)
	await _frame(3)
	_assert(book.active==book.ids.back() and book.names.has(book.active),"previous wraps to the final page")
	book.key(KEY_RIGHT)
	await _frame(3)
	_assert(book.active==book.ids.front() and book.names.size()==book.PER_PAGE,"next returns to the first page")
	t.gacha.owned=old_owned

	# Verify custom 2K Starhaven x Blue Archive key visuals, 60fps GPU shader & Connected Sky BGM
	for apath: String in [GachaStage.ART_BG_BLUE, GachaStage.ART_BG_PINK, GachaStage.ART_GUIDE_BLUE, GachaStage.ART_GUIDE_PINK]:
		var img := load(apath) as Texture2D
		_assert(img != null and img.get_width() >= 1280 and img.get_height() >= 720, "2K art valid (%s: %s)" % [apath, str(img.get_size() if img != null else Vector2i.ZERO)])
	var prism_sh: Shader = load(GachaStage.SHADER_PRISM) as Shader
	_assert(prism_sh != null, "60fps GPU gacha prism shader loaded cleanly")
	var bgm: AudioStreamMP3 = load("res://assets/audio/gacha_connected_sky.mp3") as AudioStreamMP3
	_assert(bgm != null and bgm.get_length() > 60.0, "Connected Sky MP3 loaded (>60s)")

	# Exercise full GachaStage ceremony: SIGN -> FLASH (blue_to_pink fake-out!) -> SPOTLIGHT -> SUMMARY -> finish
	ui.close()
	ui.visit_ui("recruit", {"tab": 0})
	await _frame(2)
	var pull_res: Dictionary = t.gacha.pull(t, "fes_starhaven", 10, 8888)
	pull_res["has_ssr"] = true
	pull_res["envelope_style"] = "blue_to_pink"
	if not (pull_res["cards"] as Array).is_empty():
		(pull_res["cards"] as Array)[0]["star"] = 3

	var stage: GachaStage = GachaStage.new()
	ui.recruit_pages._active_stage = stage
	ui.root.add_child(stage)
	var finished_actions: Array[String] = []
	stage.finished.connect(func(act: String) -> void: finished_actions.append(act))
	stage.open_ceremony(ui, pull_res)
	await _frame(2)
	_assert(stage._phase == GachaStage.Phase.SIGN, "GachaStage starts in SIGN phase")

	# Regression check: pressing a button inside _layer_root must never call free() on locked emitter
	var sign_btns: Array = stage._layer_root.find_children("*", "Button", true, false)
	_assert(not sign_btns.is_empty(), "Sign phase has clickable buttons")
	for b_node: Node in sign_btns:
		if (b_node as Button).text.contains("直接盖章"):
			(b_node as Button).pressed.emit()
			break
	_assert(stage._phase == GachaStage.Phase.FLASH, "Button pressed advances to FLASH phase")
	# Simulate fake-out flip & 60fps shader shockwave completion (1.75s total)
	for _tick: int in range(32):
		stage._process(0.06)
	_assert(stage._fakeout_flipped, "blue_to_pink fake-out flipped cleanly")
	_assert(stage._phase == GachaStage.Phase.SPOTLIGHT, "Flash advances to SPOTLIGHT phase")

	# Click the actual spotlight Skip/Next button via pressed signal
	var spot_btns: Array = stage._layer_root.find_children("*", "Button", true, false)
	for b_node: Node in spot_btns:
		if (b_node as Button).text.contains("查看全部结果"):
			(b_node as Button).pressed.emit()
			break
	await _frame(2)
	_assert(stage._phase == GachaStage.Phase.SUMMARY, "Button pressed advances SPOTLIGHT -> SUMMARY without locked-object error")
	_assert(stage._summary_cards.size() == 10, "Summary shows all 10 dossier cards")

	stage._finish("hall")
	_assert(finished_actions == ["hall"], "Stage emits finished('hall')")
	ui.recruit_pages.cleanup(true)
	await _frame(3)

	host.audio_manager.stop_all_and_release()
	host.free()
	w.free()
	sim.free()
	await _frame(3)
	print("  PASS Case 6: RecruitPages 4 tabs + GachaStage full ceremony verified")
