extends CanvasLayer

signal title_requested
signal street_requested
signal checkpoint
signal chime(key: String)

const Valley = preload("res://scripts/sim/ValleyState.gd")
const Sim = preload("res://scripts/sim/LifeSimEngine.gd")
const World = preload("res://scripts/world/ValleyWorld.gd")
const Flow=preload("res://scripts/settlement/ui/Breeze.gd")
const Ink:=Flow.INK
const Pine:=Flow.IRIS
const Cream:=Flow.PAPER
const Linen:=Flow.SOFT
const Ochre:=Flow.CINNAMON
const Amber:=Flow.SUN
const Grey:=Flow.MUTED
const DAYS := ["第一束小麦","一起生火","围桌而坐","水渠通了","镇民的心愿","星穗丰收祭"]
const FEAST := {
	"wheat":"蜂蜜麦饼", "carrot":"胡萝卜炖汤", "tomato":"番茄浓汤", "pumpkin":"南瓜焗饭"
}
var game: Sim
var state: Valley
var world: World
var speed := 1.0
var seed_key := "wheat"
var mode := ""
var root: Control
var normal: Control
var shade: ColorRect
var page: VBoxContainer
var sheet: PanelContainer
var stage_label: Label
var task: Button
var clock: Button
var weather: Button
var fast: Button
var crew: Button
var store: Button
var wish_button: Button
var work_button: Button
var badge: Label
var seed_buttons: Dictionary = {}
var note: Label
var note_time := 0.0
var tip: Label
var _drag := false
var _tap := ""
var _hover := ""
var _ui_sig := ""
var miniatures:=preload("res://scripts/settlement/ui/Miniatures.gd").new()
var small_farm:=preload("res://scripts/ui/ClassicFarm.gd").new()
var _cur_order := ""
var _amount := 1
var _quantity: Label
var _confirm: Button
var _last_ready := 0
var _auto_save := 0.0


func setup(sim: Sim, scene: World) -> void:
	layer = 19
	name = "ValleyHUD"
	game = sim
	state = sim.valley
	seed_key = state.selected_seed
	world = scene
	root = Control.new()
	root.theme = Flow.theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	normal = Control.new()
	normal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(normal)
	normal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(miniatures)
	small_farm.attach(self)
	_overlays()
	state.action.connect(_feedback)
	_last_ready = state.ready_count()
	refresh()
	if not state.started(): _intro()




func _overlays() -> void:
	tip = _text("",14,Ink)
	tip.add_theme_stylebox_override("normal",_style(Cream,12,7))
	normal.add_child(tip)
	tip.hide()
	note = _text("",17,Ink)
	note.add_theme_stylebox_override("normal",_style(Flow.CUSTARD,18,10))
	normal.add_child(note)
	note.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	note.grow_horizontal = Control.GROW_DIRECTION_BOTH
	note.offset_top = 84
	note.hide()
	shade = ColorRect.new()
	root.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.hide()
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sheet = Flow.box(center,Flow.VOID,28,17,0)
	var layer:=Flow.stationery(sheet,Flow.IRIS,Flow.SUN,true,true)
	layer.band_height=70
	page = _column(13)
	sheet.add_child(page)


func _preview(asset: String, px: int) -> TextureRect:
	return miniatures.card(asset,px)

func refresh() -> void:
	var sig := "%d/%d/%d/%s/%s/%s/%d" % [game.current_day, int(game.game_minutes), state.revision, seed_key,game.current_weather,speed,ceili(state.help_in)]
	if sig == _ui_sig: return
	_ui_sig = sig
	small_farm.update()
	var care := "点击空地播种，再点浇水"
	if "well" in state.built: care = "引水井自动浇水"
	elif game.current_weather == "rainy": care = "雨天不用浇水"
	elif state.leader == "hina_dress": care = "日奈负责浇水"
	badge.text = "可收获 %d 块   ·   %s   ·   滚轮缩放，右键拖动" % [state.ready_count(),care]
	if state.ready_count()>_last_ready and mode == "" and note_time<=0: toast("田里有作物成熟了！")
	_last_ready = state.ready_count()


func _change_speed() -> void:
	speed = 3.0 if speed == 1.0 else 1.0
	refresh()


func _weather() -> void:
	game.cycle_weather()
	refresh()
	toast(str(game.get_weather_spec().summary_hint))


func _farm_menu() -> void:
	_open("options","轻松农园",624)
	var info:=Flow.row(Flow.box(page,Flow.MINT,15,12,21),15)
	info.add_child(miniatures.card("ui_basket",91,true))
	var details:=Flow.col(info,7,true)
	Flow.label(details,"第 %d 天　·　%s"%[game.current_day,DAYS[state.chapter()]],21,Flow.TIDE,true)
	Flow.wrap(details,"这里的进度单独保存。想和全班一起经营群岛，可以回到标题开始新学期。",15,Ink)
	Flow.wrap(page,"点选种子后点击田地。空格切换速度，B 建设，F 祭坛，T 劳作，G 值日，H 心愿，L 账本，R 全景。",15,Ink)
	var buttons:=Flow.row(page,10)
	Flow.grow(Flow.button(buttons,"保存并回标题",title_requested.emit,Linen,0,47,16))
	Flow.grow(Flow.button(buttons,"继续耕作",close,Pine,0,47,16))

func _accounts() -> void:
	_open("accounts","镇务账本")
	var today := state.ledger
	var net: int = today.income-today.seed_cost-today.building_cost
	page.add_child(_text("今天净收入   %+d 点" % net,18,Pine))
	page.add_child(_text("祭坛收入   +%d       种子支出   −%d       建筑支出   −%d" % [today.income,today.seed_cost,today.building_cost],16,Ink))
	page.add_child(_text("收成 %d 份    ·    聚餐 %d 次    ·    完成心愿 %d / 2" % [today.harvest,today.meals,state.fulfilled.size()],15,Ochre))
	if not state.last_day.is_empty():
		var prev := state.last_day
		var old_net: int = prev.income-prev.seed_cost-prev.building_cost
		page.add_child(_text("昨日结算   第 %d 天" % prev.day,18,Pine))
		page.add_child(_text("净收入 %+d 点    ·    结余 %d 点    ·    收成 %d 份    ·    幸福度变化 %+d" % [old_net,prev.points,prev.harvest,prev.joy_change],14,Grey))
	_paragraph("幸福度达到 60 后，祭坛单价额外提高 10%。食堂建成后，整天没有聚餐会在次日损失 2 点幸福度，最低降至 32。")
	page.add_child(_button("安排时间",_day_menu,Linen))


func _day_menu() -> void:
	_open("time","安排时间")
	page.add_child(_text("1 倍速下，现实 1 秒经过 1.5 个游戏分钟。",15,Grey))
	page.add_child(_text("跳时会推进作物生长，过夜还会更换祭坛偏好与天气。",15,Grey))
	var row := _row(9)
	page.add_child(row)
	for value in [15,30,60,180]:
		row.add_child(_button("过 %d 分钟" % value,_skip.bind(value),Linen,115))
	page.add_child(_button("休息到明早 06:00",_skip.bind(-1),Pine))
	page.add_child(_button("查看镇务账本",_accounts))


func _skip(minutes: int) -> void:
	close()
	if minutes<0:
		# Jump to the next midnight first, even if the clock is before dawn.
		game.jump_to_hour(0.0)
		game.jump_to_hour(6.0)
	else:
		game.jump_to_hour((game.game_minutes + minutes) / 60.0)
	refresh()
	world.update_layout()
	checkpoint.emit()


func _street() -> void:
	close()
	street_requested.emit()


func _choose(key: String) -> void:
	var req: String = Valley.CROPS[key].unlock
	if req != "" and req not in state.built:
		_builders(req)
		return
	seed_key = key
	state.selected_seed = seed_key
	refresh()
	chime.emit("soft_click")


func _open(which: String, title: String, width := 660) -> void:
	mode = which
	_drag = false
	_tap = ""
	world.hover("")
	tip.hide()
	shade.show()
	normal.visible = false
	shade.color = Flow.DIM
	sheet.custom_minimum_size.x = width
	for child in page.get_children():
		page.remove_child(child)
		child.queue_free()
	var line := _row(12)
	page.add_child(line)
	var art:String={"time":"ui_almanac","accounts":"ui_coin","story":"ui_journal","meal":"ui_supper","altar":"ui_altar","amount":"ui_basket","build":"ui_hammer","work":"ui_glove","crew":"ui_students","wishes":"ui_letter","ending":"ui_emblem","options":"ui_gear"}.get(which,"ui_satchel")
	var slot:=Flow.full(line)
	slot.custom_minimum_size=Vector2(53,40)
	var model:=miniatures.card(art,67,true)
	slot.add_child(model)
	Flow.middle(model,67,67)
	line.add_child(_text(title,22,Flow.CLOUD,true))
	if which != "story":
		line.add_child(_text("小镇点数  %d" % state.points,15,Flow.CLOUD))
		Flow.label_button(line,"×","关闭",close,Flow.PAPER,40,40,24)
	Flow.spacer(page,1,2)
	chime.emit("soft_click")


func close() -> void:
	if not state.started(): return
	mode = ""
	shade.hide()
	normal.show()
	_hover = ""
	refresh()


func _intro() -> void:
	var idx := state.intro
	if state.started():
		close()
		world.overview()
		checkpoint.emit()
		return
	var story: Array = Valley.NARRATIVE[idx]
	_open("story",story[0],715)
	shade.color = Color(Flow.DARK,.13)
	var center := sheet.get_parent() as CenterContainer
	center.offset_top = root.get_viewport_rect().size.y*.53
	page.add_child(_text(story[1],17,Ochre))
	_paragraph(story[2])
	var row := _row(10)
	page.add_child(row)
	row.add_child(_button("跳过序章",_advance_intro.bind(true),Linen,98))
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	row.add_child(_button("开始耕作" if idx==Valley.NARRATIVE.size()-1 else "继续   ›",_advance_intro.bind(false),Pine,146,17))
	var views := [World.HOME,Vector3(-3.21,0,-2.01),World.ALTAR,Vector3(-5.18,0,1.37)]
	world.focus(views[idx], [16.0,12.0,8.0,12.0][idx])
	for aid: String in world.students:
		if Valley.CREW[aid][0] == story[1]:
			world.students[aid].play_oneshot_anim("greet","react")


func _advance_intro(skip: bool) -> void:
	state.intro = Valley.NARRATIVE.size() if skip else state.intro+1
	(sheet.get_parent() as CenterContainer).offset_top = 0
	_intro()


func _follow() -> void:
	match state.chapter():
		0:
			if state.inventory() > 0: _inventory()
			else: world.focus(Vector3(-5.2,0,1.94),11.6)
		1: _builders("kitchen")
		2:
			if state.meals == 0: _inventory(true)
			else: _builders("well")
		3: _builders()
		4:
			if state.joy < 75: _inventory(true)
			else: _builders("hall")
		_: _builders()


func _paragraph(words: String) -> void:
	var label := _text(words,16,Ink)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(sheet.custom_minimum_size.x-53,53)
	page.add_child(label)


func _inventory(meal := false) -> void:
	if meal and "kitchen" not in state.built:
		_builders("kitchen")
		return
	_open("meal" if meal else "altar","露天食堂" if meal else "星穗祭坛")
	var desc := "消耗 2 份同种作物。全员恢复饱腹、减轻压力，幸福度达到 60 后献祭增值 10%。"
	if not meal:
		desc = "今天祭坛偏爱%s，单价提高 25%%。%s" % [Valley.CROPS[state.favorite(game.current_day)].name,
			"幸福度奖励 10% 已生效。" if state.joy >= 60 else "幸福度达到 60 后，所有作物再增值 10%。"]
	_paragraph(desc)
	for key: String in Valley.CROPS:
		var crop: Dictionary = Valley.CROPS[key]
		var row := _row(14)
		page.add_child(row)
		row.add_child(_preview("sample_"+key,62))
		row.add_child(_text("%s    × %d" % [crop.name,state.stock[key]],16,Ink,true))
		if meal:
			row.add_child(_text("%s   ·   幸福度 +%d" % [FEAST[key],mini(100-state.joy,state.meal_gain(key))],14,Ochre))
			var cook := _button("一起吃饭",_cook.bind(key),Pine,108)
			cook.disabled = state.stock[key] < 2
			row.add_child(cook)
		else:
			row.add_child(_text("每份 %d 点" % state.unit_price(key,game.current_day),15,Ochre))
			var give := _button("选数量",_amount_page.bind(key),Linen,89)
			give.disabled = state.stock[key] == 0
			row.add_child(give)
			var all := _button("全献  +%d" % (state.stock[key]*state.unit_price(key,game.current_day)),_offer.bind(key,int(state.stock[key])),Pine,122)
			all.disabled = state.stock[key] == 0
			row.add_child(all)
	page.add_child(_button("前往祭坛" if meal else "留些收成做饭   ›",_inventory.bind(not meal),Linen))
	page.add_child(_text("仓库为空时，点击田地种下免费的小麦。" if not state.inventory() else "献祭会消耗选中的收成。聚餐用的作物可以留在仓库。",13,Grey))


func _amount_page(key: String) -> void:
	_open("amount","选择献祭数量")
	_cur_order = key
	var line := _row(13)
	page.add_child(line)
	line.add_child(_preview("sample_"+key,87))
	line.add_child(_text(Valley.CROPS[key].name,19,Ink,true))
	line.add_child(_button("−",_adjust.bind(-1),Linen,47,20))
	_quantity = _text("",17,Ink)
	line.add_child(_quantity)
	line.add_child(_button("+",_adjust.bind(1),Linen,47,20))
	_amount = 1
	_confirm = _button("",_confirm_offer,Pine)
	page.add_child(_confirm)
	page.add_child(_button("返回仓库",_inventory))
	_adjust(0)


func _adjust(delta: int) -> void:
	_amount = clampi(_amount+delta,1,state.stock[_cur_order])
	_quantity.text = "%d / %d" % [_amount,state.stock[_cur_order]]
	_confirm.text = "放上祭坛，获得 %d 小镇点数" % (_amount * state.unit_price(_cur_order,game.current_day))


func _confirm_offer() -> void:
	_offer(_cur_order,_amount)


func _offer(key: String, count: int) -> void:
	close()
	world.focus(World.ALTAR,10.5)
	_result(state.offer(key,count,game.current_day))


func _cook(key: String) -> void:
	close()
	world.focus(Valley.PLANS.kitchen.pos,11.9)
	_result(state.cook(key,game.current_day))


func _builders(focus := "") -> void:
	_open("build","小镇建设",725)
	page.add_child(_text("建设值 %d / 100    ·    幸福度 %d / 100    ·    %s" % [state.construction(),state.joy,
		"亚子值日，建造省 15% 点数" if state.leader=="ako_dress" else "点击已建成的地点查看实景"],14,Grey))
	var order := Valley.PLANS.keys()
	if focus in order:
		order.erase(focus)
		order.push_front(focus)
	for key: String in order:
		var plan: Dictionary = Valley.PLANS[key]
		var row := _row(13)
		page.add_child(row)
		row.add_child(_preview(key,63))
		var info := _column(5)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(info)
		info.add_child(_text("%s     建设 +%d   ·   幸福 +%d" % [plan.name,plan.value,plan.joy],16,Pine))
		info.add_child(_text(plan.effect,14,Grey))
		if key in state.built:
			row.add_child(_button("查看实景",_locate.bind(key),Linen,157))
		else:
			var requirement := state.blocked(key)
			var col := _column(1)
			row.add_child(col)
			var btn := _button("建造   %d 点" % state.build_cost(key),_build.bind(key),Pine,157)
			btn.disabled = not requirement.is_empty()
			col.add_child(btn)
			if btn.disabled: col.add_child(_text(requirement,12,Ochre))
	page.add_child(_button("打开祭坛兑换点数",_inventory,Linen))


func _locate(key: String) -> void:
	close()
	world.focus(Valley.PLANS[key].pos,12.4)


func _build(key: String) -> void:
	_locate(key)
	_result(state.build(key))


func _work_plan() -> void:
	_open("work","一起劳作")
	var jobs := state.plan_work(seed_key)
	var counts := {3:0,0:0,-1:0}
	for i in jobs: counts[state.stage(i)] += 1
	_paragraph("优先收割，其次浇水，剩下的人手播种当前选中的%s。每人负责一块田，完成后休息 12 个游戏分钟。" % Valley.CROPS[seed_key].name)
	var row := _row(18)
	var harvest := seed_key
	for i in jobs:
		if state.stage(i)==3:
			harvest = state.plots[i].crop
			break
	for item in [["sample_"+harvest,"收割",3],["watering_can","浇水",0],["sample_sprout","播种",-1]]:
		var job := _row(6)
		job.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		job.add_child(_preview(item[0],64))
		job.add_child(_text("%s %d 块" % [item[1],counts[item[2]]],16,Pine,true))
		row.add_child(job)
	page.add_child(row)
	var cost: int = counts[-1]*Valley.CROPS[seed_key].cost
	if jobs.is_empty():
		_paragraph("暂时没有可做的农活。点数不足时，可以选择免费的麦子。")
	else:
		page.add_child(_button("一起出发   ·   花费 %d 点" % cost,_start_work,Pine))


func _start_work() -> void:
	close()
	world.focus(Vector3(-4.96,0,2.01),13.25)
	_result(state.collaborate(seed_key,game.current_weather))


func _wishes() -> void:
	_open("wishes","镇民心愿")
	_paragraph("为同学留一些收成。每个心愿可增加 6 点幸福度和 4 点个人好感。每天零点更新。")
	for slot in 2:
		var ask := state.wish(game.current_day,slot)
		var name_label := game.get_resident(ask[0]).display_name
		var row := _row(10)
		var card := _panel(Linen,15,13)
		page.add_child(card)
		card.add_child(row)
		row.add_child(_preview("sample_"+ask[1],64))
		var lines := _column(5)
		lines.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lines)
		var complete := slot in state.fulfilled
		lines.add_child(_text("%s   ·   %s × %d" % [name_label,Valley.CROPS[ask[1]].name,ask[2]],16,Pine))
		var words := _text(ask[4] if complete else ask[3],14,Grey)
		words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.custom_minimum_size = Vector2(336,46)
		lines.add_child(words)
		var enough: bool = state.stock[ask[1]]>=ask[2]
		var label := "已送达" if complete else ("送给她" if enough else "还差 %d 份" % (ask[2]-state.stock[ask[1]]))
		var give := _button(label,_gift.bind(slot),Pine,98)
		give.disabled = complete or not enough
		row.add_child(give)


func _gift(slot: int) -> void:
	var result := state.fulfill(game.current_day,slot)
	if result.ok:
		_wishes()
	else:
		_result(result)


func _team(first := "") -> void:
	_open("crew","今天谁来值日？",700)
	page.add_child(_text("四名学生轮流带队。一次仅生效一项专长，随时可换。",15,Grey))
	var ids := Valley.CREW.keys()
	if first in ids:
		ids.erase(first)
		ids.push_front(first)
	for id: String in ids:
		var member: Array = Valley.CREW[id]
		var row := _row(13)
		page.add_child(row)
		var info := _column(5)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		info.add_child(_text("%s   /   %s      %s" % [member[0],member[1],member[2]],17,Pine))
		info.add_child(_text(member[3],14,Grey))
		var btn := _button("值日中" if id==state.leader else "请她带队",_leader.bind(id),Pine,112)
		btn.disabled = id==state.leader
		row.add_child(btn)


func _leader(id: String) -> void:
	close()
	_result(state.set_leader(id))


func _result(result: Dictionary) -> void:
	if not result.ok: toast(result.message)


func _feedback(kind: String, data: Dictionary) -> void:
	if kind == "irrigate" or not str(data.get("worker","")).is_empty(): return
	var big := kind in ["build","offer","meal","team","wish"]
	chime.emit("celebration_chime" if big else "soft_click")
	toast(data.message)
	_auto_save = 1.5
	if kind == "build" and data.key == "hall":
		_open("ending","终章    /    星穗丰收祭",690)
		_paragraph("第一声钟响越过麦田，长桌上摆满大家种出的蔬菜。日奈把最后一只碗放在老师面前。")
		_paragraph("“老师，还记得刚醒来的那片空地吗？我不知道回去的路在哪里，但今晚，我们已经有家了。”")
		page.add_child(_text("建设值 100    ·    幸福度 %d    ·    已献上 %d 份收成" % [state.joy,state.total_offered],16,Pine))
		page.add_child(_button("敲响庆典钟声，继续经营",_celebrate,Pine))
	refresh()


func _celebrate() -> void:
	close()
	world.overview()
	chime.emit("celebration_chime")


func toast(message: String) -> void:
	note.text = message
	note.reset_size()
	note.show()
	note_time = 2.55


func tick(delta: float) -> void:
	refresh()
	if _auto_save > 0:
		_auto_save -= delta
		if _auto_save<=0: checkpoint.emit()
	if mode != "": return
	if note_time > 0:
		note_time -= delta
		note.visible = note_time>0
	var direction := Vector2(float(Input.is_key_pressed(KEY_D))-float(Input.is_key_pressed(KEY_A)),
			float(Input.is_key_pressed(KEY_S))-float(Input.is_key_pressed(KEY_W)))
	if direction.length_squared()>0:
		world.pan(direction.normalized()*delta*8.0)
	var vp := get_viewport()
	var mouse := vp.get_mouse_position()
	var hover := "" if _drag or vp.gui_get_hovered_control()!=null else world.pick(mouse)
	if hover != _hover:
		_hover = hover
		world.hover(hover)
	tip.visible = not hover.is_empty()
	if tip.visible:
		tip.text = _hint(hover)
		tip.reset_size()
		tip.position = (mouse + Vector2(16,17)).clamp(Vector2.ZERO,(root.size-tip.size-Vector2(12,12)).max(Vector2.ZERO))


func _hint(pick: String) -> String:
	if pick.begins_with("plot"): return state.field_hint(int(pick.substr(4)),seed_key)
	if pick in Valley.CREW: return Valley.CREW[pick][0] + "   ·   选择值日生"
	if pick == "altar": return "星穗祭坛   ·   献上收成换点数"
	if pick == "bridge": return "过桥前往街区"
	if pick == "kitchen" and pick in state.built: return "露天食堂   ·   一起吃饭"
	if pick in Valley.PLANS:
		return Valley.PLANS[pick].effect if pick in state.built else "建造%s   ·   %d 点" % [Valley.PLANS[pick].name,state.build_cost(pick)]
	return ""


func _click(pick: String) -> void:
	if pick.begins_with("plot"):
		var i := int(pick.substr(4))
		if i>=state.plot_count(): _builders("barn")
		else: _result(state.act_on_field(i,seed_key,game.current_weather))
	elif pick=="bridge": _street()
	elif pick=="altar": _inventory()
	elif pick=="kitchen" and pick in state.built: _inventory(true)
	elif pick in Valley.PLANS: _builders(pick)
	elif pick in Valley.CREW: _team(pick)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if mode=="story":
			if event.keycode in [KEY_ENTER,KEY_SPACE]: _advance_intro(false)
			elif event.keycode==KEY_ESCAPE: _advance_intro(true)
		elif mode != "":
			if event.keycode==KEY_ESCAPE: close()
		else:
			match event.keycode:
				KEY_1, KEY_2, KEY_3, KEY_4: _choose(Valley.CROPS.keys()[event.keycode-KEY_1])
				KEY_ESCAPE: _farm_menu()
				KEY_R: world.overview()
				KEY_B: _builders()
				KEY_H: _wishes()
				KEY_L: _accounts()
				KEY_T:
					if state.help_in<=0: _work_plan()
					else: toast("学生们还需休息 %d 分钟。" % ceili(state.help_in))
				KEY_F: _inventory()
				KEY_G: _team()
				KEY_SPACE: _change_speed()
				_: return
		get_viewport().set_input_as_handled()
	elif mode=="" and event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE: _drag = event.pressed
			MOUSE_BUTTON_WHEEL_DOWN,MOUSE_BUTTON_WHEEL_UP:
				if event.pressed: world.zoom(-1.38 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.38)
			MOUSE_BUTTON_LEFT:
				var pick := world.pick(event.position)
				if event.pressed: _tap = pick
				else:
					if not _tap.is_empty() and pick == _tap: _click(_tap)
					_tap = ""
		get_viewport().set_input_as_handled()
	elif mode=="" and _drag and event is InputEventMouseMotion:
		if event.button_mask & (MOUSE_BUTTON_MASK_RIGHT|MOUSE_BUTTON_MASK_MIDDLE):
			world.pan(-event.relative*Vector2(1,1.34)*world.camera.size/maxf(root.size.y,1))
		else: _drag = false


func _row(gap: int) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation",gap)
	return box


func _column(gap: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation",gap)
	return box


func _text(words: String, px: int, tint: Color, expand := false) -> Label:
	var label := Label.new()
	label.text = words
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size",px)
	if px>=17:label.add_theme_font_override("font",Flow.bold())
	label.add_theme_color_override("font_color",tint)
	if expand: label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _style(color: Color, x: int, y: int) -> StyleBoxFlat:
	return Flow.frame(color,x,y,21,Flow.VOID,3)

func _panel(color: Color, x: int, y: int) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel",_style(color,x,y))
	return card


func _button(title: String, call_me: Callable, bg := Linen, w := 0, font_size := 14) -> Button:
	var btn := Button.new()
	btn.text = title
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.custom_minimum_size = Vector2(w,39)
	btn.pressed.connect(call_me)
	btn.add_theme_font_size_override("font_size",font_size)
	_paint(btn,bg)
	return btn


func _paint(btn: Button, bg: Color) -> void:
	Flow.paint(btn,bg,btn.get_theme_font_size("font_size"))

