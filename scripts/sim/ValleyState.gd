extends RefCounted

## Economic state of the settlement. Time is measured in game minutes so fields
## keep growing across room changes, time presets and saves without wall clocks.
signal action(kind: String, details: Dictionary)
const CROPS := {
	"wheat": {"name":"小麦", "cost":0, "minutes":27, "yield":3, "price":10, "unlock":""},
	"carrot": {"name":"胡萝卜", "cost":4, "minutes":43, "yield":4, "price":14, "unlock":""},
	"tomato": {"name":"番茄", "cost":9, "minutes":62, "yield":5, "price":21, "unlock":"glasshouse"},
	"pumpkin": {"name":"南瓜", "cost":16, "minutes":85, "yield":4, "price":39, "unlock":"barn"},
}
const PLANS := {
	"kitchen": {"name":"露天食堂", "old":"fire", "cost":30, "value":10, "joy":6, "effect":"用 2 份收成做一桌热饭，提升全镇幸福度。", "pos":Vector3(4.68,0,4.05), "anchor":"hoshino"},
	"well": {"name":"引水井", "old":"spring", "cost":75, "value":12, "joy":5, "effect":"接通田间水渠，现有和新播种的田地都会自动灌溉。", "pos":Vector3(-4.15,0,-4.93), "anchor":"hina_dress"},
	"glasshouse": {"name":"暖光温室", "old":"nursery", "cost":120, "value":16, "joy":4, "effect":"培育新种苗，解锁番茄。", "pos":Vector3(3.49,0,-5.07), "anchor":"arisu_maid"},
	"mill": {"name":"山风磨坊", "old":"hay", "cost":160, "value":16, "joy":5, "effect":"磨出细面粉。收获小麦时，每块田多产 2 份。", "pos":Vector3(-8.26,0,-5.30), "anchor":"ako_dress"},
	"barn": {"name":"红瓦谷仓", "old":"lumber", "cost":215, "value":18, "joy":6, "effect":"开垦南边 3 块田，解锁南瓜。", "pos":Vector3(6.96,0,-5.08), "anchor":"hoshino"},
	"hall": {"name":"星穗会堂", "old":"camp", "cost":380, "value":28, "joy":13, "effect":"建成镇民议事厅，敲响第一届丰收祭的钟。", "pos":Vector3(-.43,0,-6.47), "anchor":"ako_dress"},
}
const CREW := {
	"arisu_maid":["爱丽丝","育苗","作物生长加快 40%","老师，爱丽丝会守好每一颗种子！"],
	"hina_dress":["日奈","灌溉","播种 4 分钟后自动浇水","水桶交给我。你去看看镇上的大家吧。"],
	"ako_dress":["亚子","筹建","建筑点数花费减少 15%","我核对过木料了，这批还能再省一点。"],
	"hoshino":["星野","掌勺","每次聚餐额外获得 3 点幸福度","今天有热汤哦。把大家都叫过来吧。"],
}
# Day order is independent of building unlocks. A pending request never
# changes its crop halfway through a day when another project is built.
const WISHES := [
	["yuuka_pajama","wheat",2,"我在核对大家的口粮。能先留两份小麦做明天的面包吗？","早餐有着落了，账本上的这一行也能划掉了。"],
	["shiroko_riding","carrot",2,"巡查河岸的小队想带些耐放的干粮。","嗯，这样就能再走远一点。"],
	["mari_idol","carrot",3,"能给夜里值班的同学熬一锅暖汤吗？","她们端起碗的样子，我会一直记得。"],
	["midori_maid","wheat",3,"想把金色的麦穗编进镇旗里，提醒大家这片土地的第一场丰收。","镇旗可以挂起来了！"],
	["ako_dress","wheat",3,"请预留一些种子，我想把我们的播种方法教给其他人。","登记完成，老师，明天就能再开一堂耕作课。"],
	["hina_uniform","carrot",2,"新来的同学还在搭帐篷。我们给她们送一份晚饭吧。","辛苦了。今天大家都能早点休息。"],
	["noa_pajama","wheat",2,"镇志的第一页，想夹一束这里的小麦。","等我们回到原来的世界，这本镇志也要带上。"],
	["kazusa_band","carrot",3,"排练结束想试做胡萝卜蛋糕，能借我些材料吗？","香味飘出来了，老师也来尝一口吧。"],
	["mika","wheat",3,"我们一起把长桌搬到树下吧，下午茶还差几块松饼。","今天的第一块留给老师！"],
	["hoshino","carrot",2,"午睡醒来，大家都在忙。让我来给大家做点心吧。","嗯哼，刚好一人一份。"],
	["ako_uniform","carrot",2,"新收下的胡萝卜，想先做一批储备菜。","木桶已经封好了，下雨也不用担心了。"],
	["kisaki","wheat",3,"茶叶已经备好，若有麦子做几块茶糕就更好了。","有茶，有糕，还有知己。足矣。"],
	["momoi_maid","carrot",2,"这次的主角是兔子！试玩会也要准备兔子爱吃的东西。","试玩会大成功，连点心也被一扫而空！"],
	["arisu_maid","wheat",3,"老师，勇者要为明天的远征准备面包！","补给完成！新的地图正在等我们。"],
	["aru_dress","wheat",2,"开张前的第一次委托，给工匠们送一篮面包！","大家都说下次还找我们送货。"],
	["hina_dress","carrot",2,"合奏结束后，想请大家来营地喝一碗汤。","她们都留下来了。这样的夜晚真好。"],
]
const NARRATIVE := [
	["序章    /    风停之后", "老师", "一道白光过后，我们连同几条熟悉的街道，一起落进了这片山谷。终端没有信号，夜空也换了星座。"],
	["序章    /    谷地里的麦田", "日奈", "全员都在，老师。我带大家搭好了帐篷。河边有能耕种的土地，还有几丛快熟的麦子。"],
	["序章    /    会发光的石头", "爱丽丝", "刚才一粒麦子掉在镇中心的祭坛上，水晶亮了！上面浮出一行字，写的是「小镇点数」。"],
	["第一章    /    第一束麦穗", "亚子", "祭坛能用点数换建材。老师，先收割金色的麦子，再把收成放上祭坛吧。第一间食堂就靠它了。"],
]
var intro := 0
var points := 0
var joy := 32
var opening_joy := 32
var total_offered := 0
var harvests := 0
var meals := 0
var meal_day := 0
var leader := "arisu_maid"
var stock := {"wheat":0, "carrot":0, "tomato":0, "pumpkin":0}
var plots: Array[Dictionary] = []
var built: Array[String] = []
var revision := 0
var fulfilled: Array[int] = []
var help_in := 0.0
var help_rounds := 0
var selected_seed := "wheat"
var ledger := {"income":0,"seed_cost":0,"building_cost":0,"harvest":0,"meals":0}
var last_day: Dictionary = {}


func _init() -> void:
	for i in 9:
		plots.append({})
	# What the students found after crossing over. The first sacrifice pays
	# for the kitchen even when there is no daily price bonus.
	plots[0] = _plant("wheat", true, 27.0)
	plots[1] = _plant("carrot", true, 18.0)
	plots[2] = _plant("wheat", false, 0.0)


func _plant(key: String, wet: bool, elapsed: float) -> Dictionary:
	return {"crop":key, "wet":wet, "age":elapsed, "dry":0.0}


func started() -> bool:
	return intro >= NARRATIVE.size()


func plot_count() -> int:
	return 9 if "barn" in built else 6


func construction() -> int:
	var total := 0
	for key in built:
		total += int(PLANS[key].value)
	return total


func chapter() -> int:
	if "hall" in built: return 5
	if construction() >= 72: return 4
	if "well" in built and meals > 0: return 3
	if "kitchen" in built: return 2
	if total_offered > 0: return 1
	return 0


func objective() -> String:
	match chapter():
		0:
			if inventory() > 0: return "点击镇心祭坛，献上第一份收成"
			return "点击金色麦田，收割第一束小麦" if ready_count() else "在田里播种，再点一次浇水"
		1: return "用小镇点数建造露天食堂"
		2: return "在食堂用 2 份收成招待大家" if meals == 0 else "修好引水井，让农田自动灌溉"
		3: return "建温室、磨坊和谷仓，建设值达到 72"
		4: return "幸福度达到 75，再建造星穗会堂" if joy < 75 else "建造星穗会堂，举办第一届丰收祭"
		_: return "丰收祭后，继续照料田地和镇民"


func inventory() -> int:
	var n := 0
	for key: String in stock:
		n += int(stock[key])
	return n


func stage(i: int) -> int:
	if i >= plot_count(): return -2
	if plots[i].is_empty(): return -1
	var p := plots[i]
	if not p.wet: return 0
	var fraction := float(p.age) / float(CROPS[p.crop].minutes)
	if fraction >= 1.0: return 3
	return 2 if fraction >= 0.48 else 1


func ready_count() -> int:
	var count := 0
	for i in plot_count():
		if stage(i) == 3: count += 1
	return count


func growth_rate() -> float:
	return 1.40 if leader == "arisu_maid" else 1.0


func field_hint(i: int, seed: String) -> String:
	var p := plots[i]
	match stage(i):
		-2: return "建造红瓦谷仓后可开垦"
		-1: return "播种%s   ·   %s" % [CROPS[seed].name, "免费留种" if seed == "wheat" else "%d 点" % CROPS[seed].cost]
		0: return "%s   ·   点击浇水" % CROPS[p.crop].name
		3: return "收获%s × %d" % [CROPS[p.crop].name, quantity(p.crop)]
		_: return "%s   ·   还需 %d 分钟" % [CROPS[p.crop].name, ceili((CROPS[p.crop].minutes - p.age) / growth_rate())]


func advance(minutes: float, weather: String) -> void:
	if not started() or minutes < 0.0 or not is_finite(minutes):
		return
	help_in = maxf(0.0, help_in-minutes)
	for i in plot_count():
		var p := plots[i]
		var before := stage(i)
		if before < 0 or before == 3:
			continue
		var growing := minutes
		if not p.wet:
			var delay := maxf(0, 4.0 - float(p.dry))
			p.dry += minutes
			if weather == "rainy" or "well" in built:
				p.wet = true
			elif leader == "hina_dress" and p.dry >= 4.0:
				p.wet = true
				growing = maxf(0.0, minutes - delay)
				action.emit("irrigate", {"plot":i})
			else:
				continue
		p.age = minf(CROPS[p.crop].minutes, float(p.age) + growing * growth_rate())
		if stage(i) != before:
			revision += 1


func quantity(key: String) -> int:
	return int(CROPS[key]["yield"]) + (2 if key == "wheat" and "mill" in built else 0)


func act_on_field(i: int, seed: String, weather: String, worker := "") -> Dictionary:
	if not started() or i < 0 or i >= plot_count() or not CROPS.has(seed):
		return _deny("这片草地还没有开垦。")
	var data := plots[i]
	var current := stage(i)
	if current == -1:
		var spec: Dictionary = CROPS[seed]
		if spec.unlock != "" and not spec.unlock in built:
			return _deny("请先建造%s。" % PLANS[spec.unlock].name)
		if points < spec.cost:
			return _deny("点数不足，可以先种免费的麦子。")
		points -= int(spec.cost)
		ledger.seed_cost += int(spec.cost)
		var wet := weather == "rainy" or "well" in built
		plots[i] = _plant(seed, wet, 0.0)
		var note := "水渠已灌溉" if wet else "再点一下浇水"
		if weather == "rainy": note = "雨水已浇透"
		elif leader == "hina_dress" and not wet: note = "日奈会来浇水"
		return _done("sow", "播下%s，%s。" % [spec.name, note], {"plot":i,"crop":seed,"worker":worker})
	if current == 0:
		data.wet = true
		return _done("water", "%s喝饱了水。" % CROPS[data.crop].name, {"plot":i,"worker":worker})
	if current == 3:
		var key: String = data.crop
		var n := quantity(key)
		stock[key] += n
		harvests += 1
		ledger.harvest += n
		plots[i] = {}
		return _done("harvest", "%s入仓 × %d" % [CROPS[key].name,n], {"plot":i,"crop":key,"worker":worker})
	return _deny(field_hint(i,seed))


func plan_work(seed: String) -> Array[int]:
	var targets: Array[int] = []
	if not CROPS.has(seed): return targets
	var budget := points
	var spec: Dictionary = CROPS[seed]
	for priority in [3,0,-1]:
		for i in plot_count():
			if stage(i) != priority: continue
			if priority == -1:
				if budget < spec.cost or (spec.unlock != "" and spec.unlock not in built):
					continue
				budget -= int(spec.cost)
			targets.append(i)
			if targets.size() >= CREW.size(): return targets
	return targets


func collaborate(seed: String, weather: String) -> Dictionary:
	if not started() or help_in > 0.0:
		return _deny("学生们正休息，还需要 %d 分钟。" % ceili(help_in))
	var targets := plan_work(seed)
	if targets.is_empty(): return _deny("暂时没有可做的农活。点数不足时可选免费小麦。")
	# Snapshot the plots before acting. A just harvested plot is never
	# replanted or charged in the same round.
	help_in = 12.0
	help_rounds += 1
	var workers := CREW.keys()
	workers.erase(leader)
	workers.push_front(leader)
	var counts := {"harvest":0,"water":0,"sow":0}
	for n in targets.size():
		var result := act_on_field(targets[n],seed,weather,workers[n])
		if result.ok: counts[result.kind] += 1
	return _done("team","分工完成    收割 %d 块  ·  浇水 %d 块  ·  播种 %d 块" % [counts.harvest,counts.water,counts.sow], {"jobs":targets.size()})


func wish(day: int, slot: int) -> Array:
	return WISHES[((maxi(day,1)-1)*2+slot) % WISHES.size()]


func fulfill(day: int, slot: int) -> Dictionary:
	if not started() or slot not in [0,1] or slot in fulfilled:
		return _deny("这份心愿已经完成。")
	var request := wish(day,slot)
	var key: String = request[1]
	if stock[key]<request[2]: return _deny("收成还不够，先去田里看看吧。")
	stock[key] -= int(request[2])
	fulfilled.append(slot)
	var gain := mini(100-joy,6)
	joy += gain
	return _done("wish","心愿达成    幸福度 +%d" % gain,{"recipient":request[0],"reply":request[4],"crop":key,"slot":slot})


func favorite(day: int) -> String:
	var choices := ["wheat","carrot"]
	if "glasshouse" in built: choices.append("tomato")
	if "barn" in built: choices.append("pumpkin")
	return choices[(day - 1) % choices.size()]


func unit_price(crop: String, day: int) -> int:
	var factor := 1.0
	if crop == favorite(day): factor += 0.25
	if joy >= 60: factor += 0.10
	return roundi(float(CROPS[crop].price) * factor)


func offer(key: String, count: int, day: int) -> Dictionary:
	if not started() or not CROPS.has(key) or count <= 0 or stock[key] < count:
		return _deny("仓库里的收成不够。")
	var earned := count * unit_price(key, day)
	stock[key] -= count
	points += earned
	ledger.income += earned
	total_offered += count
	return _done("offer", "祭坛回应了！小镇点数 +%d" % earned, {"crop":key,"count":count,"earned":earned})


func meal_gain(key: String) -> int:
	return (8 if key in ["tomato","pumpkin"] else 5) + (3 if leader == "hoshino" else 0)


func cook(key: String, day: int) -> Dictionary:
	if not started() or "kitchen" not in built or not CROPS.has(key) or stock[key] < 2:
		return _deny("请先建好食堂，再备齐两份同种作物。")
	stock[key] -= 2
	meals += 1
	ledger.meals += 1
	meal_day = day
	var gain := mini(100 - joy, meal_gain(key))
	joy += gain
	return _done("meal", "大家围坐开饭，幸福度 +%d" % gain, {"crop":key, "gain":gain})


func build_cost(key: String) -> int:
	return ceili(PLANS[key].cost * (0.85 if leader == "ako_dress" else 1.0))


func blocked(key: String) -> String:
	if key in built: return "已建成"
	if key == "hall" and (construction() < 72 or joy < 75):
		return "需要建设值 72、幸福度 75"
	if points < build_cost(key): return "还差 %d 点" % (build_cost(key)-points)
	return ""


func build(key: String) -> Dictionary:
	if not started() or not PLANS.has(key): return _deny("没有这张图纸。")
	var reason := blocked(key)
	if reason != "": return _deny(reason)
	ledger.building_cost += build_cost(key)
	points -= build_cost(key)
	built.append(key)
	var plan: Dictionary = PLANS[key]
	joy = mini(100,joy+int(plan.joy))
	if key == "well": advance(0,"sunny")
	return _done("build", "%s落成！建设值 +%d" % [plan.name,plan.value], {"key":key})


func set_leader(aid: String) -> Dictionary:
	if not started() or not CREW.has(aid) or aid == leader: return _deny("正在值日")
	leader = aid
	return _done("leader", CREW[leader][3], {"id":aid})


func next_day(day: int) -> void:
	if not started(): return
	last_day = ledger.duplicate()
	last_day.day = day - 1
	last_day.wishes = fulfilled.size()
	last_day.points = points
	for category: String in ledger: ledger[category] = 0
	fulfilled.clear()
	if "kitchen" in built and meal_day < day-1:
		joy = maxi(32,joy-2)
	last_day.joy_change = joy - opening_joy
	opening_joy = joy
	revision += 1


func _deny(message: String) -> Dictionary:
	return {"ok":false,"message":message}


func _done(kind: String, message: String, details: Dictionary) -> Dictionary:
	revision += 1
	details.merge({"ok":true,"message":message,"kind":kind,"leader":leader})
	action.emit(kind,details)
	return details


func to_dict() -> Dictionary:
	return {"opening_joy":opening_joy,"ledger":ledger.duplicate(),"last_day":last_day.duplicate(),"seed":selected_seed,
		"intro":intro,"points":points,"joy":joy,"total_offered":total_offered,"harvests":harvests,
		"meals":meals,"meal_day":meal_day,"leader":leader,"stock":stock.duplicate(),"plots":plots.duplicate(true),
		"built":built.duplicate(),"fulfilled":fulfilled.duplicate(),"help_in":help_in,"help_rounds":help_rounds}


func restore(raw: Variant) -> void:
	var values: Dictionary = raw if raw is Dictionary else {}
	var defaults: Dictionary = get_script().new().to_dict()
	for key: String in ["intro","points","joy","total_offered","harvests","meals","meal_day","help_rounds"]:
		var v: Variant = values.get(key)
		set(key, clampi(int(v),0,1000000000) if v is float or v is int else defaults[key])
	joy = clampi(joy,32,100)
	opening_joy = clampi(int(values.get("opening_joy",joy)),32,100)
	intro = mini(intro,NARRATIVE.size())
	help_in = clampf(values.help_in,0,12) if values.get("help_in") is float or values.get("help_in") is int else 0.0
	fulfilled.clear()
	for slot in 2:
		if values.get("fulfilled") is Array and (slot in values.fulfilled or float(slot) in values.fulfilled):
			fulfilled.append(slot)
	leader = values.leader if values.get("leader") is String and CREW.has(values.leader) else "arisu_maid"
	built.clear()
	if values.get("built") is Array:
		for item: Variant in values.built:
			if item is String and PLANS.has(item) and item not in built:
				built.append(item)
	selected_seed = str(values.get("seed","wheat"))
	if not CROPS.has(selected_seed) or (CROPS[selected_seed].unlock != "" and CROPS[selected_seed].unlock not in built):
		selected_seed = "wheat"
	for key: String in ledger:
		var amount: Variant = values.ledger.get(key) if values.get("ledger") is Dictionary else 0
		ledger[key] = maxi(0,int(amount)) if amount is int or amount is float else 0
	last_day.clear()
	if values.get("last_day") is Dictionary and values.last_day.has("day"):
		for key in ledger.keys()+["day","wishes","points","joy_change"]:
			var amount: Variant = values.last_day.get(key)
			last_day[key] = int(amount) if amount is int or amount is float else 0
	for key: String in CROPS:
		var count: Variant = values.stock.get(key) if values.get("stock") is Dictionary else 0
		stock[key] = clampi(int(count),0,10000000) if count is int or count is float else 0
	plots.assign(defaults.plots)
	if values.get("plots") is Array and values.plots.size() == 9:
		for i in 9:
			plots[i] = {}
			var p: Variant = values.plots[i]
			if not p is Dictionary or not p.get("crop") is String or not CROPS.has(p.crop) or i >= plot_count():
				continue
			if not (p.get("age") is float or p.get("age") is int): continue
			plots[i] = _plant(p.crop,p.get("wet") == true,clampf(float(p.age),0,CROPS[p.crop].minutes))
			if p.get("dry") is float or p.get("dry") is int:
				plots[i].dry = maxf(0,p.dry)
	revision += 1
