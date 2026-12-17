extends RefCounted

## Blue Archive Recruitment Hall ("星穗招募") modal pages.
## Four tabs inside Breeze's 1004x698 stationery panel:
##   0) 招募卡池   — 5 authentic banners, live 3D Exhibit preview, point->pyroxene exchange, 200-spark, 1/10-pull
##   1) 全员图鉴   — All 281 Cafe-ready students with filters, pagination, live 3D portraits & 3D preview
##   2) 神名兑换   — Direct exchange of unowned students using duplicate Eligma (神名文字)
##   3) 招募记录   — Pull statistics, soft-pity tracker, and recent 80 pull history

const U = preload("res://scripts/settlement/ui/Breeze.gd")
const C = preload("res://scripts/settlement/Charter.gd")
const Registry = preload("res://scripts/settlement/StudentRegistry.gd")
const Stage3D = preload("res://scripts/settlement/ui/Exhibit.gd")
const GachaStage = preload("res://scripts/settlement/ui/GachaStage.gd")
const Gacha = preload("res://scripts/settlement/Gacha.gd")
const BGM_CONNECTED_SKY: String = "res://assets/audio/gacha_connected_sky.mp3"

const CATALOG_PER_PAGE: int = 12
const SHOP_PER_PAGE: int = 10
const COL_PINK_BG: Color = Color("#FFF0F8")
const COL_PINK_BORDER: Color = Color("#FF6CC4")
const COL_PINK_DEEP: Color = Color("#C43D99")

var h
var t
var opts: Dictionary = {}
var _active_stage: GachaStage = null
var _bgm_player: AudioStreamPlayer = null
var _last_banner_id: String = "fes_starhaven"
var _last_pull_count: int = 10


func _get_audio_manager():
	if h == null:
		return null
	var p: Node = h.get_parent()
	if p != null and p.get("audio_manager") != null:
		return p.audio_manager
	return null


func _ensure_bgm() -> void:
	if DisplayServer.get_name() == "headless" or h == null:
		return
	var am = _get_audio_manager()
	if am != null:
		am.gacha_override = true
		if am.has_method("is_muted") and bool(am.is_muted()):
			if _bgm_player != null and is_instance_valid(_bgm_player):
				_bgm_player.stop()
			return
	if _bgm_player != null and is_instance_valid(_bgm_player):
		if not _bgm_player.playing:
			_bgm_player.play()
		return
	var source := load(BGM_CONNECTED_SKY) as AudioStreamMP3
	if source == null:
		return
	var mp3 := source.duplicate() as AudioStreamMP3
	mp3.loop = true
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	player.name = "GachaConnectedSkyBGM"
	player.stream = mp3
	h.add_child(player)
	player.play()
	_bgm_player = player
	_set_bgm_ducked(false)


func _set_bgm_ducked(ducked: bool) -> void:
	if _bgm_player != null and is_instance_valid(_bgm_player):
		var am = _get_audio_manager()
		var level := 1.0
		if am != null:
			level = 0.0 if am.is_muted() else am.get_master_volume() * float(am.trims.music)
		_bgm_player.volume_linear = level * (0.08 if ducked else 0.5)


func stop_bgm(immediate: bool = false) -> void:
	var am = _get_audio_manager()
	if am != null:
		am.gacha_override = false
	if _bgm_player != null and is_instance_valid(_bgm_player):
		var bp: AudioStreamPlayer = _bgm_player
		_bgm_player = null
		bp.stop()
		bp.stream = null
		if bp.get_parent() != null:
			bp.get_parent().remove_child(bp)
		if immediate:
			bp.free()
		else:
			bp.queue_free()


func cleanup(immediate: bool = false) -> void:
	if _active_stage != null and is_instance_valid(_active_stage):
		var st: GachaStage = _active_stage
		_active_stage = null
		st._stop_video()
		if st.get_parent() != null:
			st.get_parent().remove_child(st)
		if immediate:
			st.free()
		else:
			st.queue_free()


func cleanup_all(immediate: bool = false) -> void:
	cleanup(immediate)
	stop_bgm(immediate)


func render(host, args: Dictionary) -> void:
	h = host
	t = host.t
	opts = args
	t.gacha.sync_with_roster(t.staff.roster)
	_ensure_bgm()

	var tab: int = clampi(int(args.get("tab", 0)), 0, 3)
	var cur_banner: String = str(args.get("banner", _last_banner_id))
	if cur_banner.is_empty():
		cur_banner = "fes_starhaven"
	_last_banner_id = cur_banner

	var subtitle: String = "青辉石 %d　·　神名文字 %d ✦　·　已收集 %d / %d" % [
		t.gacha.pyroxene,
		t.gacha.eligma,
		t.gacha.owned_count(),
		t.gacha.total_catalog_count(),
	]
	h.panel_page("星穗招募", subtitle, 1004, 698)
	h.tab("招募卡池", h.visit_ui.bind("recruit", {"tab": 0, "banner": cur_banner}, false), tab == 0)
	h.tab("全员图鉴 (%d/%d)" % [t.gacha.owned_count(), t.gacha.total_catalog_count()], h.visit_ui.bind("recruit", {"tab": 1}, false), tab == 1)
	h.tab("神名兑换 (%d✦)" % t.gacha.eligma, h.visit_ui.bind("recruit", {"tab": 2}, false), tab == 2)
	h.tab("招募记录 (%d抽)" % t.gacha.total_pulls, h.visit_ui.bind("recruit", {"tab": 3}, false), tab == 3)

	match tab:
		0:
			_render_banners(cur_banner)
		1:
			_render_catalog()
		2:
			_render_eligma_shop()
		3:
			_render_history()


# ---------------------------------------------------------------------------
# Tab 0: 招募卡池 (Banners, Exchange, Live 3D UP Preview, 200-Spark, Pull)
# ---------------------------------------------------------------------------

func _render_banners(banner_id: String) -> void:
	var banners: Array = Registry.get_banners()
	var banner: Dictionary = Registry.get_banner(banner_id)
	var active_id: String = str(banner.get("id", banner_id))
	_last_banner_id = active_id

	# Top resource & quick town-point exchange strip
	var bar_card: PanelContainer = U.box(h.body, Color("#EEF5FF"), 14, 9, 18, Color("#BBD6F8"))
	var bar: HBoxContainer = U.row(bar_card, 12)
	U.tag(bar, "青辉石 %d" % t.gacha.pyroxene, U.PAPER, U.IRIS, 14)
	U.tag(bar, "✦ 神名文字 %d" % t.gacha.eligma, U.CUSTARD, U.CINNAMON, 14)

	var spark_col: VBoxContainer = U.col(bar, 2)
	U.label(spark_col, "招募点数 %d / %d" % [t.gacha.spark, Gacha.SPARK_THRESHOLD], 13, U.INK, true)
	U.track(spark_col, mini(t.gacha.spark, Gacha.SPARK_THRESHOLD), Gacha.SPARK_THRESHOLD, COL_PINK_DEEP if t.gacha.spark >= Gacha.SPARK_THRESHOLD else U.IRIS, 120, 6, Color(U.DARK, 0.14))

	U.spacer(bar)
	U.label(bar, "小镇点数 %d" % t.points, 13, U.MUTED, true)
	var ex1: Button = U.button(bar, "10 点换 120", _exchange_pts.bind(1), U.MINT, 118, 34, 13)
	ex1.disabled = t.points < Gacha.EXCHANGE_POINTS_PER_PULL
	ex1.tooltip_text = "用 10 小镇点数兑换 120 青辉石（1 抽）"
	var ex10: Button = U.button(bar, "100 点换 1200", _exchange_pts.bind(10), U.SUN, 132, 34, 13)
	ex10.disabled = t.points < Gacha.EXCHANGE_POINTS_PER_PULL * 10
	ex10.tooltip_text = "用 100 小镇点数兑换 1200 青辉石（10 连）"

	# Main split: Left banner selector + Right live 3D UP showcase
	var split: HBoxContainer = U.row(h.body, 14)
	var left: VBoxContainer = U.col(split, 8)
	left.custom_minimum_size.x = 270.0

	for b_var: Variant in banners:
		if not (b_var is Dictionary):
			continue
		var b: Dictionary = b_var as Dictionary
		var bid: String = str(b.get("id", ""))
		var selected: bool = (bid == active_id)
		var is_fes: bool = bool(b.get("include_fes", false))
		var bg_c: Color = COL_PINK_BG if is_fes else (U.LILAC if selected else U.SOFT)
		var bd_c: Color = (COL_PINK_DEEP if is_fes else U.IRIS) if selected else U.LINE
		var btn: Button = U.hit(left, str(b.get("title", bid)), h.visit_ui.bind("recruit", {"tab": 0, "banner": bid}, false), 268, 76, 18, 0.05)
		var frame_s: StyleBoxFlat = U.frame(bg_c, 0, 0, 18, bd_c)
		if selected:
			frame_s.set_border_width_all(2)
		var bg_panel: Panel = Panel.new()
		bg_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg_panel.add_theme_stylebox_override("panel", frame_s)
		btn.add_child(bg_panel)

		var badge_txt: String = "FES · 3★ 6%" if is_fes else ("当期 UP · 3%" if not (b.get("pickup_ids", []) as Array).is_empty() else "常驻招募 · 3%")
		var badge_bg: Color = COL_PINK_DEEP if is_fes else (U.IRIS if selected else U.TIDE)
		var tag_lbl: Label = U.tag(btn, badge_txt, badge_bg, U.CLOUD, 11)
		tag_lbl.get_parent().mouse_filter = Control.MOUSE_FILTER_IGNORE
		U.place(tag_lbl.get_parent(), 0.0, 0.0, 12.0, 8.0, 108.0, 22.0)

		var title_l: Label = U.label(btn, str(b.get("title", bid)), 16, U.INK, true)
		title_l.clip_text = true
		U.place(title_l, 0.0, 0.0, 12.0, 32.0, 244.0, 24.0)

		var sub_l: Label = U.label(btn, str(b.get("subtitle", "")), 12, U.MUTED)
		sub_l.clip_text = true
		U.place(sub_l, 0.0, 0.0, 12.0, 53.0, 244.0, 20.0)

	# Right showcase panel
	var is_fes_cur: bool = bool(banner.get("include_fes", false))
	var right_card: PanelContainer = U.box(
		split,
		COL_PINK_BG if is_fes_cur else Color("#F6FAFF"),
		16,
		14,
		22,
		COL_PINK_BORDER if is_fes_cur else Color("#BFD8FA")
	)
	U.grow(right_card)
	var right: VBoxContainer = U.col(right_card, 10)

	var head_row: HBoxContainer = U.row(right, 8)
	var b_title: Label = U.label(head_row, str(banner.get("title", "星穗招募")), 21, COL_PINK_DEEP if is_fes_cur else U.IRIS, true, true)
	b_title.add_theme_font_override("font", U.title_font())
	var r3_pct: float = float(banner.get("rate_3", 0.03)) * 100.0
	U.tag(head_row, "3★ %.1f%% · 十连必得 2★+" % r3_pct, COL_PINK_DEEP if is_fes_cur else U.IRIS, U.CLOUD, 13)

	U.wrap(right, str(banner.get("desc", "阿罗娜正在等待老师在招募信封上签字！")), 14, U.MUTED)

	# Pickups list & currently featured 3D model
	var raw_pickups: Variant = banner.get("pickup_ids", [])
	var pickups: Array[String] = []
	if raw_pickups is Array:
		for p_var: Variant in raw_pickups:
			var pid: String = str(p_var)
			if Registry.has_student(pid):
				pickups.append(pid)
	var preview_ids: Array[String] = pickups.duplicate()
	if preview_ids.is_empty():
		for fallback_id: String in ["ba_shiroko_terror", "mika", "hina_dress", "ba_hoshino_armed", "ba_wakamo"]:
			if Registry.has_student(fallback_id):
				preview_ids.append(fallback_id)
	var focus_id: String = str(opts.get("focus", ""))
	if focus_id.is_empty() or not preview_ids.has(focus_id):
		focus_id = preview_ids[0] if not preview_ids.is_empty() else "mika"

	# Featured Student Row: 3D rotatable Exhibit + Profile details
	var feat_row: HBoxContainer = U.row(right, 14)
	var stage_box: PanelContainer = U.box(feat_row, Color(1.0, 1.0, 1.0, 0.82), 6, 6, 20, COL_PINK_BORDER if is_fes_cur else U.LINE)
	var stage: Stage3D = Stage3D.new()
	stage.mount(stage_box, 224, 214)
	if h.land != null and DisplayServer.get_name() != "headless":
		stage.portrait(h.land, focus_id, "happy")

	var info: VBoxContainer = U.col(feat_row, 7, true)
	var entry: Dictionary = Registry.get_entry(focus_id)
	var name_row: HBoxContainer = U.row(info, 8)
	var star_n: int = int(entry.get("star", 3))
	U.label(name_row, str(entry.get("name", C.name_of(focus_id))), 21, U.INK, true)
	U.label(name_row, "★★★" if star_n >= 3 else ("★★" if star_n == 2 else "★"), 16, COL_PINK_DEEP if star_n >= 3 else U.CINNAMON, true)
	if focus_id in t.staff.roster:
		U.tag(name_row, "已入镇", U.MINT, U.TIDE, 12)
	elif t.gacha.has_owned(focus_id):
		U.tag(name_row, "待邀请", U.CUSTARD, U.CINNAMON, 12)
	else:
		U.tag(name_row, "未招募", U.SOFT, U.MUTED, 12)

	var tags_row: HBoxContainer = U.row(info, 6)
	var school_s: String = str(entry.get("school", ""))
	var club_s: String = str(entry.get("club", ""))
	if not school_s.is_empty():
		U.tag(tags_row, "%s · %s" % [school_s, club_s] if not club_s.is_empty() else school_s, U.PAPER, U.IRIS, 12)
	U.tag(tags_row, "擅长 " + C.student_interest(focus_id), U.MINT, U.TIDE, 12)

	U.wrap(info, "「%s」" % str(entry.get("quote", "老师，请多指教！")), 14, U.INK)
	U.wrap(info, "小镇心愿：想%s。" % C.student_dream(focus_id), 13, U.MUTED)

	# Switchable featured student pills
	if preview_ids.size() > 1:
		var chips_lbl: String = "当期 UP 角色（点击切换 3D 预览）：" if not pickups.is_empty() else "卡池精选预览："
		U.label(info, chips_lbl, 12, U.MUTED, true)
		var chips: HFlowContainer = HFlowContainer.new()
		chips.add_theme_constant_override("h_separation", 6)
		chips.add_theme_constant_override("v_separation", 6)
		info.add_child(chips)
		for pid: String in preview_ids:
			var is_sel: bool = (pid == focus_id)
			var chip_col: Color = (COL_PINK_DEEP if is_fes_cur else U.IRIS) if is_sel else U.PAPER
			U.button(chips, Registry.display_name(pid), h.visit_ui.bind("recruit", {"tab": 0, "banner": active_id, "focus": pid}, false), chip_col, 0, 30, 13)

	# Soft pity + 200 Spark row
	var pity_row: HBoxContainer = U.row(right, 10)
	var soft_left: int = maxi(0, Gacha.SOFT_PITY_START - t.gacha.pity_3star)
	var pity_txt: String = (
		"当前已连续 %d 抽未出 3★（软保底已激活，每抽 +5%% 3★ 概率）" % t.gacha.pity_3star
		if soft_left == 0
		else "当前已垫 %d 抽 · 再 %d 抽触发软保底 · 先收录，再邀请入镇" % [t.gacha.pity_3star, soft_left]
	)
	U.label(pity_row, pity_txt, 12, U.MUTED, false, true)
	if not pickups.is_empty():
		var spark_btn: Button = U.button(
			pity_row,
			"✦ 200 井直换 %s" % Registry.display_name(focus_id),
			_do_spark.bind(active_id, focus_id),
			U.SUN,
			175,
			34,
			13
		)
		spark_btn.disabled = t.gacha.spark < Gacha.SPARK_THRESHOLD
		spark_btn.tooltip_text = "消耗 200 招募点数，收录所选学生，再按名额邀请入镇"

	# Footer CTA buttons
	var single_btn: Button = h.footer("单抽招募 (120)", _do_pull.bind(active_id, 1), U.SOFT)
	single_btn.disabled = t.gacha.pyroxene < Gacha.COST_SINGLE
	var ten_btn: Button = h.footer("✦ 十连招募 (1200 · 必得 2★+)", _do_pull.bind(active_id, 10), COL_PINK_DEEP if is_fes_cur else U.IRIS)
	ten_btn.disabled = t.gacha.pyroxene < Gacha.COST_TEN
	h.footer("同学录 (%d人)" % t.staff.roster.size(), h.visit_ui.bind("pupils"), U.MINT, 150)


# ---------------------------------------------------------------------------
# Tab 1: 全员图鉴 (All 281 Cafe-ready Students)
# ---------------------------------------------------------------------------

func _render_catalog() -> void:
	var filter_mode: String = str(opts.get("filter", "all"))
	var page: int = maxi(0, int(opts.get("page", 0)))

	var all_ids: PackedStringArray = Registry.get_all_ids()
	var filtered: Array[String] = []
	for sid: String in all_ids:
		var e: Dictionary = Registry.get_entry(sid)
		var star: int = int(e.get("star", 3))
		var is_owned: bool = t.gacha.has_owned(sid)
		if filter_mode == "waiting" and (not is_owned or sid in t.staff.roster):
			continue
		if filter_mode == "owned" and not is_owned:
			continue
		if filter_mode == "locked" and is_owned:
			continue
		if filter_mode == "s3" and star != 3:
			continue
		if filter_mode == "s2" and star != 2:
			continue
		if filter_mode == "s1" and star != 1:
			continue
		filtered.append(sid)

	var total_pages: int = maxi(1, ceili(float(filtered.size()) / float(CATALOG_PER_PAGE)))
	page = clampi(page, 0, total_pages - 1)
	var start_idx: int = page * CATALOG_PER_PAGE
	var end_idx: int = mini(filtered.size(), start_idx + CATALOG_PER_PAGE)
	var page_ids: Array[String] = filtered.slice(start_idx, end_idx)

	var sel_id: String = str(opts.get("sel", ""))
	if sel_id.is_empty() or not filtered.has(sel_id):
		sel_id = page_ids[0] if not page_ids.is_empty() else (all_ids[0] if not all_ids.is_empty() else "arisu_maid")

	# Filter + Pagination bar
	var top: HBoxContainer = U.row(h.body, 6)
	var filters: Array = [
		["all", "全部 (%d)" % all_ids.size()],
		["waiting", "待邀请 %d" % maxi(0,t.gacha.owned_count()-t.staff.roster.size())],
		["owned", "已收录 %d" % t.gacha.owned_count()],
		["locked", "未收录"],
		["s3", "★★★"],
		["s2", "★★"],
		["s1", "★"],
	]
	for f: Array in filters:
		var fk: String = str(f[0])
		U.button(top, str(f[1]), h.visit_ui.bind("recruit", {"tab": 1, "filter": fk, "page": 0}, false), U.IRIS if filter_mode == fk else U.SOFT, 0, 34, 13)
	U.spacer(top)
	var prev_b: Button = U.button(top, "‹", h.visit_ui.bind("recruit", {"tab": 1, "filter": filter_mode, "page": page - 1}, false), U.SOFT, 36, 34, 16)
	prev_b.disabled = page <= 0
	U.label(top, "%d / %d 页" % [page + 1, total_pages], 14, U.INK, true)
	var next_b: Button = U.button(top, "›", h.visit_ui.bind("recruit", {"tab": 1, "filter": filter_mode, "page": page + 1}, false), U.SOFT, 36, 34, 16)
	next_b.disabled = page >= total_pages - 1

	if filtered.is_empty():
		h.inline_item(h.body, "该筛选下暂无同学", "换一个筛选条件，或者回招募卡池迎接更多同学吧！", "ui_students", U.SOFT, 88)
		h.footer("回招募卡池", h.visit_ui.bind("recruit", {"tab": 0}, false))
		return

	# Split: Left 3D inspector + Right 4x3 student grid
	var split: HBoxContainer = U.row(h.body, 14)
	var left_card: PanelContainer = U.box(split, U.LILAC, 14, 12, 22)
	left_card.custom_minimum_size = Vector2(282.0, 440.0)
	var lcol: VBoxContainer = U.col(left_card, 6)

	var entry: Dictionary = Registry.get_entry(sel_id)
	var star_n: int = int(entry.get("star", 3))
	var head: HBoxContainer = U.row(lcol, 6)
	U.label(head, str(entry.get("name", C.name_of(sel_id))), 20, U.INK, true, true)
	U.label(head, "★★★" if star_n >= 3 else ("★★" if star_n == 2 else "★"), 15, COL_PINK_DEEP if star_n >= 3 else U.CINNAMON, true)

	var stage: Stage3D = Stage3D.new()
	stage.mount(lcol, 250, 200)
	if h.land != null and DisplayServer.get_name() != "headless":
		stage.portrait(h.land, sel_id, "happy" if t.gacha.has_owned(sel_id) else "normal")

	var school_s: String = str(entry.get("school", ""))
	var club_s: String = str(entry.get("club", ""))
	var meta_row: HBoxContainer = U.row(lcol, 6)
	if not school_s.is_empty():
		U.tag(meta_row, school_s, U.PAPER, U.IRIS, 12)
	U.tag(meta_row, C.student_interest(sel_id), U.MINT, U.TIDE, 12)
	if not club_s.is_empty():
		U.label(lcol, "社团 · " + club_s, 13, U.MUTED)
	U.wrap(lcol, "「%s」" % str(entry.get("quote", "老师，请多指教！")), 13, U.INK)

	U.spacer(lcol)
	if sel_id in t.staff.roster:
		U.button(lcol, "查看个人档案", h.visit_ui.bind("student", {"id": sel_id}), U.IRIS, 0, 40, 15)
	elif t.gacha.has_owned(sel_id):
		var issue: String=t.invitation_issue(sel_id)
		if issue!="":U.wrap(lcol,issue,13,U.CINNAMON)
		else:U.wrap(lcol,"入镇后可排班，每天最多 %d 人出勤。"%t.staff_limit(),13,U.TIDE)
		var invite:=U.button(lcol, "邀请入镇　%d / %d 人"%[t.staff.roster.size(),t.invite_capacity()], _enroll_student.bind(sel_id), U.TIDE, 0, 40, 15)
		invite.disabled=issue!=""
	else:
		var price: int = int(Gacha.ELIGMA_SHOP_COST.get(star_n, 200))
		var ex_btn: Button = U.button(lcol, "神名直换 (%d ✦)" % price, _exchange_eligma.bind(sel_id), U.SUN, 0, 40, 14)
		ex_btn.disabled = t.gacha.eligma < price

	# Right 4x3 grid
	var grid: GridContainer = GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 9)
	grid.add_theme_constant_override("v_separation", 9)
	split.add_child(grid)

	for sid: String in page_ids:
		var e: Dictionary = Registry.get_entry(sid)
		var st: int = int(e.get("star", 3))
		var owned: bool = t.gacha.has_owned(sid)
		var is_sel: bool = (sid == sel_id)
		var fill_c: Color = (COL_PINK_BG if st >= 3 else (U.CUSTARD if st == 2 else U.MINT)) if owned else U.SOFT
		var btn: Button = U.hit(grid, str(e.get("name", sid)), h.visit_ui.bind("recruit", {"tab": 1, "filter": filter_mode, "page": page, "sel": sid}, false), 146, 136, 18, 0.05)
		U.grow(btn)
		var frame_s: StyleBoxFlat = U.frame(fill_c, 0, 0, 18, U.IRIS if is_sel else (COL_PINK_BORDER if (owned and st >= 3) else U.LINE))
		if is_sel:
			frame_s.set_border_width_all(2)
		var bg: Panel = Panel.new()
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg.add_theme_stylebox_override("panel", frame_s)
		btn.add_child(bg)

		var pic: TextureRect = h.portraits.portrait(btn, sid, 76)
		pic.modulate = Color(1.0, 1.0, 1.0, 1.0) if owned else Color(0.74, 0.78, 0.86, 0.72)
		U.place(pic, 0.5, 0.0, -38.0, 6.0, 76.0, 76.0)

		var st_lbl: Label = U.label(btn, "★★★" if st >= 3 else ("★★" if st == 2 else "★"), 11, COL_PINK_DEEP if st >= 3 else (U.CINNAMON if st == 2 else U.IRIS), true)
		U.place(st_lbl, 0.0, 0.0, 8.0, 6.0, 56.0, 18.0)

		if owned:
			var own_lbl: Label = U.tag(btn, "已入镇" if sid in t.staff.roster else "待邀请", U.MINT, U.TIDE, 10)
			own_lbl.get_parent().mouse_filter = Control.MOUSE_FILTER_IGNORE
			U.place(own_lbl.get_parent(), 1.0, 0.0, -54.0, 6.0, 48.0, 20.0)

		var nm_lbl: Label = U.centered(btn, str(e.get("name", sid)), 14, U.INK if owned else U.MUTED)
		nm_lbl.clip_text = true
		U.place(nm_lbl, 0.0, 1.0, 6.0, -48.0, 134.0, 24.0)

		var sk_lbl: Label = U.centered(btn, "%s · %s" % [str(e.get("school", "")).left(4), C.student_interest(sid)], 11, U.MUTED)
		sk_lbl.clip_text = true
		U.place(sk_lbl, 0.0, 1.0, 6.0, -25.0, 134.0, 20.0)

	h.footer("回招募卡池", h.visit_ui.bind("recruit", {"tab": 0}, false), U.IRIS)
	h.footer("同学录", h.visit_ui.bind("pupils"), U.MINT)


# ---------------------------------------------------------------------------
# Tab 2: 神名兑换 (Eligma Direct Exchange Shop)
# ---------------------------------------------------------------------------

func _render_eligma_shop() -> void:
	var star_filter: int = int(opts.get("star", 0))
	var page: int = maxi(0, int(opts.get("page", 0)))

	var header_box: PanelContainer = U.box(h.body, U.CUSTARD, 14, 10, 18)
	var hrow: HBoxContainer = U.row(header_box, 10)
	U.tag(hrow, "✦ 当前神名文字：%d" % t.gacha.eligma, U.PAPER, U.CINNAMON, 15)
	U.wrap(hrow, "抽到重复学生会自动转化为神名文字（1★+1 / 2★+10 / 3★+50），可兑换未收录的同学，再邀请入镇。", 14, U.INK)

	var unowned: Array[String] = []
	for sid: String in Registry.get_all_ids():
		if t.gacha.has_owned(sid):
			continue
		var st: int = int(Registry.get_entry(sid).get("star", 3))
		if star_filter > 0 and st != star_filter:
			continue
		unowned.append(sid)

	var total_pages: int = maxi(1, ceili(float(unowned.size()) / float(SHOP_PER_PAGE)))
	page = clampi(page, 0, total_pages - 1)
	var slice_ids: Array[String] = unowned.slice(page * SHOP_PER_PAGE, mini(unowned.size(), (page + 1) * SHOP_PER_PAGE))

	var bar: HBoxContainer = U.row(h.body, 8)
	for tup: Array in [[0, "全部未拥有 (%d)" % unowned.size()], [3, "★★★ (200✦)"], [2, "★★ (80✦)"], [1, "★ (30✦)"]]:
		var sv: int = int(tup[0])
		U.button(bar, str(tup[1]), h.visit_ui.bind("recruit", {"tab": 2, "star": sv, "page": 0}, false), U.IRIS if star_filter == sv else U.SOFT, 0, 34, 13)
	U.spacer(bar)
	var prev_b: Button = U.button(bar, "‹", h.visit_ui.bind("recruit", {"tab": 2, "star": star_filter, "page": page - 1}, false), U.SOFT, 36, 34, 16)
	prev_b.disabled = page <= 0
	U.label(bar, "%d / %d 页" % [page + 1, total_pages], 14, U.INK, true)
	var next_b: Button = U.button(bar, "›", h.visit_ui.bind("recruit", {"tab": 2, "star": star_filter, "page": page + 1}, false), U.SOFT, 36, 34, 16)
	next_b.disabled = page >= total_pages - 1

	if slice_ids.is_empty():
		h.inline_item(h.body, "该星级已全部收集完成！", "恭喜老师，所有对应星级的同学都已来到星穗镇！", "ui_rosette", U.MINT, 88)
	else:
		var grid: GridContainer = GridContainer.new()
		grid.columns = 2
		grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 8)
		h.body.add_child(grid)

		for sid: String in slice_ids:
			var e: Dictionary = Registry.get_entry(sid)
			var st: int = clampi(int(e.get("star", 3)), 1, 3)
			var price: int = int(Gacha.ELIGMA_SHOP_COST.get(st, 200))
			var card: PanelContainer = U.box(grid, COL_PINK_BG if st >= 3 else U.SOFT, 12, 8, 18)
			U.grow(card)
			var row: HBoxContainer = U.row(card, 10)
			h.portraits.add_card(row, sid, 60)
			var desc: VBoxContainer = U.col(row, 2, true)
			var top_l: HBoxContainer = U.row(desc, 6)
			U.label(top_l, str(e.get("name", sid)), 16, U.INK, true)
			U.label(top_l, "★★★" if st >= 3 else ("★★" if st == 2 else "★"), 13, COL_PINK_DEEP if st >= 3 else U.CINNAMON, true)
			U.label(desc, "%s · 擅长 %s" % [str(e.get("school", "")), C.student_interest(sid)], 13, U.MUTED)
			var btn: Button = U.button(row, "兑换 %d✦" % price, _exchange_eligma.bind(sid), U.SUN if t.gacha.eligma >= price else U.SOFT, 96, 38, 14)
			btn.disabled = t.gacha.eligma < price

	h.footer("回招募卡池", h.visit_ui.bind("recruit", {"tab": 0}, false), U.IRIS)


# ---------------------------------------------------------------------------
# Tab 3: 招募记录 (Pull Statistics & Recent 80 Pulls)
# ---------------------------------------------------------------------------

func _render_history() -> void:
	var stats: PanelContainer = U.box(h.body, U.LILAC, 16, 12, 20)
	var srow: HBoxContainer = U.row(stats, 16)
	U.label(srow, "累计招募：%d 抽" % t.gacha.total_pulls, 16, U.INK, true)
	U.label(srow, "已收集：%d / %d" % [t.gacha.owned_count(), t.gacha.total_catalog_count()], 16, U.IRIS, true)
	U.label(srow, "3★ 垫抽：%d / %d" % [t.gacha.pity_3star, Gacha.SOFT_PITY_START], 16, U.TIDE, true)
	U.label(srow, "招募点数：%d / %d" % [t.gacha.spark, Gacha.SPARK_THRESHOLD], 16, COL_PINK_DEEP, true)

	if t.gacha.history.is_empty():
		h.inline_item(h.body, "还没有招募记录", "回到「招募卡池」，在阿罗娜的招募信上签下老师的名字吧！", "ui_letter", U.SOFT, 88)
	else:
		h.section("最近 %d 条招募记录" % t.gacha.history.size())
		for rec_var: Variant in t.gacha.history:
			if not (rec_var is Dictionary):
				continue
			var rec: Dictionary = rec_var as Dictionary
			var st: int = int(rec.get("star", 1))
			var fill_c: Color = COL_PINK_BG if st >= 3 else (U.CUSTARD if st == 2 else U.SOFT)
			var row_box: PanelContainer = U.box(h.body, fill_c, 14, 7, 14)
			var row: HBoxContainer = U.row(row_box, 10)
			U.label(row, "第 %d 天" % int(rec.get("day", 1)), 13, U.MUTED)
			U.label(row, "★★★" if st >= 3 else ("★★" if st == 2 else "★"), 14, COL_PINK_DEEP if st >= 3 else (U.CINNAMON if st == 2 else U.IRIS), true)
			U.label(row, str(rec.get("name", "")), 15, U.INK, true, true)
			if bool(rec.get("is_new", false)):
				U.tag(row, "NEW", U.SUN, U.CINNAMON, 11)
			U.label(row, str(rec.get("banner", "")), 13, U.MUTED)

	h.footer("回招募卡池", h.visit_ui.bind("recruit", {"tab": 0}, false), U.IRIS)


# ---------------------------------------------------------------------------
# Actions
# ---------------------------------------------------------------------------

func _exchange_pts(pulls_count: int) -> void:
	var res: Dictionary = t.gacha.exchange_points(t, pulls_count)
	if h.handle(res, false, true):
		h._save_now()
		h.redraw()


func _do_pull(banner_id: String, count: int) -> void:
	_last_banner_id = banner_id
	_last_pull_count = count
	var res: Dictionary = t.gacha.pull(t, banner_id, count)
	if not bool(res.get("ok", false)):
		h._notice(str(res.get("message", "当前无法招募")), true)
		return
	h._save_now()
	h.refresh()
	_launch_stage(res)


func _do_spark(banner_id: String, target_id: String) -> void:
	var res: Dictionary = t.gacha.spark_exchange(t, banner_id, target_id)
	if h.handle(res, false, true):
		h._save_now()
		h.redraw()


func _exchange_eligma(target_id: String) -> void:
	var res: Dictionary = t.gacha.eligma_exchange(t, target_id)
	if h.handle(res, false, true):
		h._save_now()
		h.redraw()


func _enroll_student(target_id: String) -> void:
	var res: Dictionary = t.gacha.enroll_owned_student(t, target_id)
	if h.handle(res, false, true):
		h._save_now()
		h.visit_ui("student", {"id":target_id})


func _launch_stage(res: Dictionary) -> void:
	cleanup(false)
	var stage: GachaStage = GachaStage.new()
	_active_stage = stage
	h.root.add_child(stage)
	stage.finished.connect(_on_stage_finished)
	stage.video_active_changed.connect(_set_bgm_ducked)
	stage.open_ceremony(h, res)


func _on_stage_finished(action: String) -> void:
	_set_bgm_ducked(false)
	cleanup(false)
	if action == "again":
		_do_pull(_last_banner_id, _last_pull_count)
		return
	if action == "pupils":
		h.visit_ui("recruit",{"tab":1,"filter":"waiting"},false)
		return
	h.redraw(false)
