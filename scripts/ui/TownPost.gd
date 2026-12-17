extends Control

## A local post office. Reading and puzzles pause the world so that a date
## change or a moving recipient cannot invalidate a choice under the cursor.
signal street_requested
signal visit_requested(job: String)
signal delivery_requested(job: String)
signal project_requested(key: String)
signal sound_requested(kind: String)

const Life = preload("res://scripts/world/StreetLife.gd")
const Book = preload("res://scripts/sim/TownJournal.gd")
const Game = preload("res://scripts/sim/TownChallenge.gd")
const Places = preload("res://scripts/world/WorldCatalog.gd")
const Sim = preload("res://scripts/sim/LifeSimEngine.gd")
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const Models=preload("res://scripts/settlement/ui/Miniatures.gd")
const Ink:=U.INK
const Muted:=U.MUTED
const Teal:=U.TIDE
const Paper:=U.PAPER
const Pale:=U.SOFT
const Coral:=U.DANGER
const JOB_ART:={"griddle":"pancake","pairs":"ui_journal","signal":"club_console"}
const PAIRS:=["ui_sakura","ui_coin","ui_altar","ui_can","ui_music","ui_sunny"]
var studio:Models
var cakes:=[]
var faced:=[]
var office_button: Button
var shade: ColorRect
var panel: PanelContainer
var page: VBoxContainer
var book: Book
var game: Game
var sim: Sim
var _letter_id := 0
var _last_state := ""
var _card_wait := 0.0
var _message: Label
var _score: Label
var _meter: Control
var _tiles: Array[Button] = []
var _frozen := false


func setup(engine: Sim,library:Models=null) -> void:
	studio=library
	if studio==null:
		studio=Models.new()
		add_child(studio)
	theme=U.theme()
	name = "TownPost"
	sim = engine
	book = sim.journal
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	office_button = _button("", open_board, Teal, 0, 15)
	office_button.name = "PostOffice"
	office_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	office_button.grow_vertical = Control.GROW_DIRECTION_BEGIN
	office_button.offset_left = 16
	office_button.offset_bottom = -16
	office_button.offset_top = -60
	office_button.offset_right = 209
	office_button.tooltip_text = "查看居民来信，完成委托，用邮票改造街区（J）"
	add_child(office_button)
	var letter:=studio.card("ui_letter",65,true)
	office_button.add_child(letter)
	U.place(letter,.0,.5,-3,-33,65,65)
	office_button.offset_right=230
	office_button.offset_top=-69
	for state in ["normal","pressed","hover","disabled"]:
		office_button.get_theme_stylebox(state).content_margin_left=57
	shade = ColorRect.new()
	shade.name = "PostOfficeBackdrop"
	shade.color=U.DIM
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(shade)
	shade.hide()
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel=U.box(center,U.VOID,29,15,0)
	panel.custom_minimum_size.x=736
	var page_cover:=U.stationery(panel,U.TIDE,U.SUN,true,true)
	page_cover.band_height=72
	page=_column(13)
	panel.add_child(page)
	refresh()


func refresh() -> void:
	var count := book.delivered.size()
	var pending := book.parcels.size()
	var signature := "%d.%d.%d.%d" % [count, pending, book.stamps, book.day]
	if signature == _last_state:
		return
	_last_state = signature
	if pending > 0:
		office_button.text = "待送达   %d 件   ›" % pending
	elif count == Book.JOBS.size():
		office_button.text = "领取新委托   ›"
	else:
		office_button.text = "小镇委托    %d / 3  ›" % count


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey or not event.pressed or event.echo:
		return
	if shade.visible:
		if event.keycode in [KEY_ESCAPE, KEY_J]:
			close()
		elif event.keycode == KEY_SPACE and game != null and game.job == "griddle":
			_flip()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_J and not event.is_command_or_control_pressed() and not event.alt_pressed \
			and not (get_viewport().gui_get_focus_owner() is LineEdit) and not office_button.disabled:
		get_viewport().set_input_as_handled()
		open_board()


func _process(delta: float) -> void:
	if game == null:
		return
	if game.job == "griddle":
		game.advance(delta)
		_meter.queue_redraw()
	elif _card_wait > 0:
		_card_wait -= delta
		if _card_wait <= 0:
			game.revealed.clear()
			_show_cards()


func _exit_tree() -> void:
	if _frozen and is_inside_tree():
		get_tree().paused = false


func close() -> void:
	game = null
	_card_wait = 0
	_tiles.clear()
	shade.hide()
	if _frozen:
		get_tree().paused = false
		_frozen = false
	refresh()


func _sheet(title: String, back := false) -> void:
	if not shade.visible:
		_frozen = not get_tree().paused
		get_tree().paused = true
		shade.show()
		sound_requested.emit("soft_click")
	game = null
	_card_wait = 0.0
	_tiles.clear()
	cakes.clear()
	faced.clear()
	for child in page.get_children():
		page.remove_child(child)
		child.queue_free()
	var head:=_row(11)
	head.custom_minimum_size.y=43
	if back:head.add_child(_button("返回",open_board))
	var mark:=U.full(head)
	mark.custom_minimum_size.x=49
	var mail:=studio.card("ui_letter",59,true)
	mark.add_child(mail)
	U.middle(mail,59,59)
	head.add_child(_label(title,22,U.CLOUD,true))
	head.add_child(_label("邮票  %d"%book.stamps,16,U.SUN))
	U.label_button(head,"×","关闭",close,U.PAPER,39,39,25)
	page.add_child(head)
	U.spacer(page,0,2)

func open_board() -> void:
	_sheet("小镇邮局")
	var bar := _row(10)
	page.add_child(bar)
	bar.add_child(_label("第 %d 天    /    第 %d 批    ·    已送达 %d / 3" % [book.day, book.batch + 1, book.delivered.size()], 14, Muted, true))
	bar.add_child(_button("寄明信片", _address_book))
	bar.add_child(_button("寻猫   %d / 3" % book.cats.size(), _cat_page))
	bar.add_child(_button("街区改造    %d / 3   ›" % book.built.size(), show_projects, Teal, 158))
	for job: String in Book.JOBS:
		var spec: Dictionary = Book.JOBS[job]
		var tint: Color = spec.color
		var letter := book.letter(job)
		var resident := sim.get_resident(letter[0])
		var card := _card(tint.lerp(Color.WHITE, 0.94), tint.lerp(Color.WHITE, 0.78), 15, 13)
		page.add_child(card)
		var row := _row(14)
		card.add_child(row)
		row.add_child(studio.card(JOB_ART[job],78,true))
		var info := _column(5)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var person := resident.display_name if resident != null else "居民"
		info.add_child(_label("%s   ·   %s" % [person, spec.name], 16, Ink))
		var msg := _label(letter[1], 14, Muted)
		msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		msg.custom_minimum_size = Vector2(366, 42)
		info.add_child(msg)
		var action := _column(6)
		action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(action)
		if job in book.delivered:
			action.add_child(_label("✓   已送达", 15, Teal, false, true))
			action.custom_minimum_size.x = 136
		elif job in book.parcels:
			action.add_child(_label("等你送达", 13, tint, false, true))
			action.add_child(_button("查看包裹  ›", _ready_page.bind(job), tint, 136))
		else:
			action.add_child(_label(spec.place, 13, tint, false, true))
			action.add_child(_button(spec.verb + "  ›", _depart.bind(job), tint, 136))
	var footer := _row(8)
	page.add_child(footer)
	footer.add_child(_label("每件送达得 2 枚邮票，完美完成再得 1 枚。已打包的物品可跨天送达。", 13, Muted, true))
	if book.delivered.size() == 3:
		footer.add_child(_button("再接一批  ›", _more, Teal))


func _address_book() -> void:
	_sheet("选择收件人", true)
	page.add_child(_label("每张明信片花费 1 枚邮票，每人每天可收一张。选中名字后查看近况。", 14, Muted))
	var grid := _grid(4, 8)
	for aid: String in sim.residents:
		var resident := sim.get_resident(aid)
		var button := _button(resident.display_name, _write_card.bind(aid), Pale if aid not in book.mail else Teal, 144, 13)
		button.custom_minimum_size.y = 57
		grid.add_child(button)
	page.add_child(_label("深色按钮表示今天已经收到回信。", 13, Teal, false, true))


func _write_card(aid: String) -> void:
	var resident := sim.get_resident(aid)
	if resident == null:
		return
	_sheet(resident.display_name, true)
	var stats := "心情 %d   ·   社交 %d   ·   压力 %d" % [resident.mood, resident.social, resident.stress]
	page.add_child(_label(stats, 16, Ink))
	if aid in book.mail:
		var card: Array = Book.POSTCARDS[book.mail[aid]]
		var reply := _card(Color("#fff1d7"), Color("#edcf98"), 21, 22)
		var line := _column(12)
		reply.add_child(line)
		line.add_child(_label("「%s」   ·   今日回信" % card[0], 16, Coral))
		line.add_child(_label(card[2], 16, Ink))
		page.add_child(reply)
	else:
		page.add_child(_label("按近况挑选，最贴心的问候能额外增加好感。" if book.stamps > 0 else "完成委托或找到街角的猫，就能获得邮票。", 14, Muted))
		for key: String in Book.POSTCARDS:
			var card: Array = Book.POSTCARDS[key]
			var envelope := _card(Color("#fff5e3"), Color("#eddbbc"), 18, 16)
			var row := _row(14)
			var note := _column(6)
			note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			note.add_child(_label("「%s」   ·   %s" % [card[0], card[3]], 15, Coral))
			note.add_child(_label(card[1], 14, Ink))
			row.add_child(note)
			var send := _button("寄出  ·  1 枚", _send.bind(aid, key), Teal, 112)
			send.disabled = book.stamps < 1
			row.add_child(send)
			envelope.add_child(row)
			page.add_child(envelope)
	page.add_child(_button("其他收件人", _address_book))


func _send(aid: String, key: String) -> void:
	if sim.send_postcard(aid, key):
		sound_requested.emit("event_chime")
		_write_card(aid)


func _cat_page() -> void:
	_sheet("街角寻猫", true)
	page.add_child(_label("三只猫每天会换地方。回到街区，点击找到的小猫，每只奖励 1 枚邮票。", 15, Muted))
	for i in 3:
		var card := _card(Color("#fff2dc"), Color("#edd9b4"), 20, 18)
		var row := _row(18)
		card.add_child(row)
		row.add_child(_label(Life.CatNames[i], 19, Coral))
		row.add_child(_label(Life.Hints[i][(book.day - 1) % 3], 16, Ink, true))
		row.add_child(_label("✓ 已找到" if i in book.cats else "还没找到", 14, Teal))
		page.add_child(card)
	page.add_child(_button("回到街区寻找   →", _return_to_town, Teal))


func _return_to_town() -> void:
	close()
	street_requested.emit()


func _more() -> void:
	book.next_batch()
	open_board()


func show_projects() -> void:
	_sheet("街区改造", true)
	page.add_child(_label("累计送达 %d 件。选择一处建设，完工后会带你去看实景。" % book.lifetime, 15, Muted))
	for key: String in Book.PROJECTS:
		var spec: Dictionary = Book.PROJECTS[key]
		var card:=_card(U.SOFT,U.VOID,15,13)
		page.add_child(card)
		var row:=_row(12)
		card.add_child(row)
		row.add_child(studio.card({"flowers":"ui_sakura","lanterns":"sky_lamp","fair":"counter_2"}[key],73,true))
		var info := _column(6)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var district := str(Places.get_district(spec.district).display_name)
		info.add_child(_label(district + "   /   " + spec.name, 17, Teal))
		info.add_child(_label(spec.description, 14, Muted))
		var built := key in book.built
		var button := _button("前往参观" if built else "用 %d 枚邮票建设" % spec.cost, _project.bind(key), Teal, 155)
		button.disabled = not built and book.stamps < spec.cost
		row.add_child(button)


func _project(key: String) -> void:
	close()
	project_requested.emit(key)


func _depart(job: String) -> void:
	close()
	visit_requested.emit(job)


func _pack(job: String) -> void:
	if book.seal(job, _letter_id, game.perfect):
		sound_requested.emit("celebration_chime")
		_ready_page(job)
	else:
		open_board()


func _ready_page(job: String) -> void:
	var letter := book.letter(job)
	var resident := sim.get_resident(letter[0])
	if resident == null or not book.parcels.has(job):
		open_board()
		return
	_sheet("包裹已备好", true)
	var spec: Dictionary = Book.JOBS[job]
	var receipt := _card(Color("#fff1d7"), Color("#edcf98"), 22, 24)
	page.add_child(receipt)
	var body := _column(13)
	receipt.add_child(body)
	var location := str(Places.get_space(resident.commute_target_space if resident.is_commuting else resident.current_space_id).get("display_name",""))
	var emblem:=studio.card(JOB_ART[job],94,true)
	emblem.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	body.add_child(emblem)
	body.add_child(_label(spec.name,23,spec.color,false,true))
	body.add_child(_label("收件人   " + resident.display_name, 18, Ink, false, true))
	body.add_child(_label(("正在前往   " if resident.is_commuting else "现在位于   ") + location, 15, Muted, false, true))
	var reward: int = book.parcels[job].reward
	body.add_child(_label(("完美完成   ·   " if reward == 3 else "") + "送达后获得 %d 枚邮票" % reward, 15, Coral, false, true))
	page.add_child(_button("去找她送达   →", _deliver.bind(job), Teal, 200, 17))


func _deliver(job: String) -> void:
	close()
	delivery_requested.emit(job)


func play(job: String) -> void:
	if job in book.parcels or job in book.delivered or not Book.JOBS.has(job):
		open_board()
		return
	var spec: Dictionary = Book.JOBS[job]
	_sheet(spec.name, true)
	_letter_id = book.letter_index(job)
	game = Game.new(job, book.day * 143 + book.batch * 211 + job.hash())
	_score = _label("", 15, spec.color, false, true)
	_message = _label("", 14, Muted, false, true)
	match job:
		"griddle":
			_griddle()
		"pairs":
			_pairs()
		"signal":
			_circuit()
	page.add_child(_score)
	page.add_child(_message)


func _griddle() -> void:
	page.add_child(_label("指针进入绿色区域时翻面，烤好三张松饼。", 17, Ink, false, true))
	_meter = Control.new()
	_meter.custom_minimum_size.y = 153
	_meter.draw.connect(_draw_griddle)
	page.add_child(_meter)
	for i in 3:
		var cake:=studio.card("pancake",99,true)
		_meter.add_child(cake)
		U.place(cake,.5,.0,-49.+(i-1)*126.,0,99,99)
		cake.modulate=Color(1.,1.,1.,.37)
		cakes.append(cake)
	page.add_child(_button("翻面     空格", _flip, Coral, 184, 17))
	_score.text = "0 / 3   ·   等待翻面"
	_message.text = "三次都命中可得额外邮票。错过绿区可以等指针回来。"


func _draw_griddle() -> void:
	if game == null or game.job != "griddle":
		return
	var w := _meter.size.x
	var span := w - 54.0
	_meter.draw_rect(Rect2(27, 118, span, 18), U.LINE)
	_meter.draw_rect(Rect2(27 + (game.sweet_spot - game.tolerance) * span, 118, game.tolerance * 2.0 * span, 18), U.TIDE)
	var pointer := 27 + game.cursor * span
	_meter.draw_line(Vector2(pointer, 111), Vector2(pointer, 143), Ink, 5, true)
	_meter.draw_circle(Vector2(pointer, 110), 6, Ink)


func _flip() -> void:
	if game == null or game.job != "griddle":
		return
	var hit:=game.flip()
	for i in mini(cakes.size(),game.progress):cakes[i].modulate=Color.WHITE
	sound_requested.emit("soft_click")
	if game.won:
		_pack("griddle")
		return
	_score.text = "%d / 3   ·   %s" % [game.progress, "金黄出炉！" if hit else "再试一张"]
	if not hit:
		_message.text = "速度放慢了一点。等指针进入绿区再翻面。"


func _pairs() -> void:
	page.add_child(_label("每次翻开两张，找齐六对相同的书签。", 17, Ink, false, true))
	var grid := _grid(4, 9)
	for i in game.cards.size():
		var btn:=_button("",_turn.bind(i),Teal,112,16)
		btn.custom_minimum_size.y=86
		var cover:=studio.card("ui_letter",65,true)
		btn.add_child(cover)
		U.middle(cover,65,65)
		faced.append(cover)
		_tiles.append(btn)
		grid.add_child(btn)
	_show_cards()
	_message.text = "在 10 次配对内完成可多得 1 枚邮票。"


func _turn(i: int) -> void:
	if game == null or _card_wait > 0.0:
		return
	game.turn_card(i)
	sound_requested.emit("soft_click")
	if game.won:
		_pack("pairs")
		return
	if game.revealed.size() == 2:
		_card_wait = 0.82
	_show_cards()


func _show_cards() -> void:
	for i in _tiles.size():
		var done := i in game.matched
		var flipped := i in game.revealed or done
		var btn := _tiles[i]
		var asset:String=PAIRS[game.cards[i]] if flipped else "ui_letter"
		studio.set_icon(faced[i],asset,true)
		btn.accessibility_name=("书签 "+str(game.cards[i]+1)) if flipped else "未翻开的书签"
		btn.disabled=done
		_paint(btn,U.CUSTARD if flipped else U.IRIS)
		if done:btn.add_theme_stylebox_override("disabled",U.frame(U.MINT,12,8,20,U.FOAM))
	_score.text = "已配对 %d / 6     ·     翻牌 %d 次" % [game.progress, game.moves]


func _circuit() -> void:
	page.add_child(_label("点击方块顺时针旋转，让电流从左上流到右下。", 17, Ink, false, true))
	var grid := _grid(4, 3)
	for i in game.tiles.size():
		var btn := _button("", _rotate.bind(i), Pale, 72)
		btn.custom_minimum_size.y = 67
		btn.draw.connect(_wire.bind(btn, i))
		_tiles.append(btn)
		grid.add_child(btn)
	_score.text = "左上接入   →   右下输出"
	_message.text = "亮起的线路已经通电。在 %d 次旋转内完成可多得 1 枚邮票。" % (game.par + 5)


func _wire(btn: Button, i: int) -> void:
	if game == null or game.job != "signal":
		return
	var mid := btn.size * 0.5
	var col := U.TIDE if i in game.connected else U.MUTED
	for k in 4:
		if game.tiles[i] & (1 << k):
			btn.draw_line(mid, mid + Vector2(Game.STEPS[k]) * mid, col, 9, true)
	btn.draw_circle(mid, 8, col)
	btn.draw_circle(mid, 3.8, Paper)
	if i == 0 or i == game.tiles.size() - 1:
		var x := -7.0 if i == 0 else btn.size.x + 7.0
		btn.draw_circle(Vector2(x, mid.y), 11, Color("#f69d32") if i == 0 else Coral)
		btn.draw_circle(Vector2(x, mid.y), 5, Color.WHITE)


func _rotate(i: int) -> void:
	if game == null:
		return
	game.rotate_tile(i)
	sound_requested.emit("soft_click")
	if game.won:
		_pack("signal")
		return
	_score.text = "已通电 %d 格    ·    旋转 %d 次" % [game.connected.size(), game.moves]
	for tile: Button in _tiles:
		tile.queue_redraw()


func _grid(columns: int, space: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", space)
	grid.add_theme_constant_override("v_separation", space)
	page.add_child(grid)
	return grid


func _label(txt: String, px: int, color: Color, expand := false, center := false) -> Label:
	var label := Label.new()
	label.text = txt
	if px>=16:label.add_theme_font_override("font",U.bold())
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	if expand:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if center:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func _button(txt: String, callback: Callable, color := Pale, width := 0, px := 14) -> Button:
	var btn := Button.new()
	btn.text = txt
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(width, 37)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.add_theme_font_size_override("font_size", px)
	btn.pressed.connect(callback)
	_paint(btn, color)
	return btn


func _paint(btn:Button,bg:Color) -> void:
	U.paint(btn,bg,btn.get_theme_font_size("font_size"))

func _card(bg: Color, edge: Color, x: int, y: int) -> PanelContainer:
	var card := PanelContainer.new()
	var style:=U.frame(bg,x,y,23,edge)
	style.shadow_size = 0
	card.add_theme_stylebox_override("panel", style)
	return card


func _row(gap: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", gap)
	return row


func _column(gap: int) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", gap)
	return column
