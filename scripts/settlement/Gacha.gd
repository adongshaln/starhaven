extends RefCounted

## Blue Archive Recruitment ("星穗招募") Engine for Starhaven.
## Authentic rates (3% standard / 6% FES, 10-pull 2★+ guarantee, 200-spark pity,
## soft pity after 50 pulls, duplicate Eligma -> direct exchange, and Arona blue/pink
## + blue-to-pink fake-out envelope presentation).

const C = preload("res://scripts/settlement/Charter.gd")
const Registry = preload("res://scripts/settlement/StudentRegistry.gd")

const START_PYROXENE: int = 2400
const COST_SINGLE: int = 120
const COST_TEN: int = 1200
const EXCHANGE_POINTS_PER_PULL: int = 10
const SPARK_THRESHOLD: int = 200
const SOFT_PITY_START: int = 50
const SOFT_PITY_STEP: float = 0.05
const DAILY_PYROXENE: int = 120
const MILESTONE_DAY_BONUS: int = 480
const MAX_HISTORY: int = 80
const ELIGMA_BY_STAR: Dictionary = {1: 1, 2: 10, 3: 50}
const ELIGMA_SHOP_COST: Dictionary = {1: 30, 2: 80, 3: 200}

var pyroxene: int = START_PYROXENE
var eligma: int = 0
var spark: int = 0
var pity_3star: int = 0
var total_pulls: int = 0
var last_daily_day: int = 1
var owned: Dictionary = {}   # id -> copies count (>= 1)
var history: Array = []      # recent pull entries (most recent first)
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()
	for id: String in C.BASE_CREW:
		owned[id] = 1


func sync_with_roster(roster: Array) -> void:
	for raw_id: Variant in roster:
		var id: String = str(raw_id)
		if not id.is_empty() and not owned.has(id):
			owned[id] = 1


func owned_count() -> int:
	return owned.size()


func total_catalog_count() -> int:
	return Registry.count()


func has_owned(id: String) -> bool:
	return owned.has(id)


func copies_of(id: String) -> int:
	return int(owned.get(id, 0))


func recruited_extra_count() -> int:
	var extra: int = 0
	for id_var: Variant in owned.keys():
		var id: String = str(id_var)
		if id not in C.STUDENTS:
			extra += 1
	return extra


func grant_pyroxene(amount: int, _reason: String = "") -> int:
	if amount <= 0:
		return 0
	pyroxene = mini(999999, pyroxene + amount)
	return amount


func on_new_day(day: int) -> int:
	if day <= last_daily_day:
		return 0
	last_daily_day = day
	var bonus: int = DAILY_PYROXENE
	if day % 7 == 0:
		bonus += MILESTONE_DAY_BONUS
	return grant_pyroxene(bonus, "每日签到")


func exchange_points(town, pulls_count: int) -> Dictionary:
	var pulls: int = clampi(pulls_count, 1, 100)
	var cost_pts: int = pulls * EXCHANGE_POINTS_PER_PULL
	if town.points < cost_pts:
		return C.fail("小镇点数不足（需要 %d 点，当前 %d 点）" % [cost_pts, town.points])
	var gain_pyro: int = pulls * COST_SINGLE
	town.points -= cost_pts
	pyroxene = mini(999999, pyroxene + gain_pyro)
	town.pulse("recruit")
	town.notify("兑换成功 · 获得 %d 青辉石" % gain_pyro)
	return {
		"ok": true,
		"message": "消耗 %d 点，获得 %d 青辉石" % [cost_pts, gain_pyro],
		"spent_points": cost_pts,
		"gained_pyroxene": gain_pyro,
	}


func get_banner_pools(banner_id: String) -> Dictionary:
	var banner: Dictionary = Registry.get_banner(banner_id)
	var include_fes: bool = bool(banner.get("include_fes", false))
	var include_limited: bool = bool(banner.get("include_limited", false))
	var pool1: Array[String] = []
	var pool2: Array[String] = []
	var pool3: Array[String] = []
	var pickups: Array[String] = []
	var raw_pickups: Variant = banner.get("pickup_ids", [])
	if raw_pickups is Array:
		for p: Variant in raw_pickups:
			var pid: String = str(p)
			if Registry.has_student(pid):
				pickups.append(pid)

	for sid: String in Registry.get_all_ids():
		var e: Dictionary = Registry.get_entry(sid)
		var star: int = int(e.get("star", 3))
		var ptype: String = str(e.get("pool_type", "regular"))
		if star == 1:
			pool1.append(sid)
		elif star == 2:
			pool2.append(sid)
		else:
			var allowed: bool = (ptype == "regular" or ptype == "event")
			if include_limited and ptype == "limited":
				allowed = true
			if include_fes and ptype == "fes":
				allowed = true
			if pickups.has(sid):
				allowed = true
			if allowed:
				pool3.append(sid)
	return {
		"banner": banner,
		"pool1": pool1,
		"pool2": pool2,
		"pool3": pool3,
		"pickups": pickups,
	}


func pull(town, banner_id: String, count: int, seed_override: int = -1) -> Dictionary:
	if count != 1 and count != 10:
		return C.fail("仅支持单抽或十连招募")
	var cost: int = COST_SINGLE if count == 1 else COST_TEN
	if pyroxene < cost:
		return C.fail("青辉石不足（需要 %d，当前 %d），可用小镇点数兑换" % [cost, pyroxene])

	var pools: Dictionary = get_banner_pools(banner_id)
	var banner: Dictionary = pools["banner"]
	var pool1: Array[String] = pools["pool1"]
	var pool2: Array[String] = pools["pool2"]
	var pool3: Array[String] = pools["pool3"]
	var pickups: Array[String] = pools["pickups"]
	if pool3.is_empty():
		return C.fail("当前卡池为空")

	var rng: RandomNumberGenerator = _rng
	if seed_override >= 0:
		rng = RandomNumberGenerator.new()
		rng.seed = seed_override

	sync_with_roster(town.staff.roster)
	pyroxene -= cost

	var base_r3: float = float(banner.get("rate_3", 0.030))
	var base_r2: float = float(banner.get("rate_2", 0.185))
	var rate_pickup: float = float(banner.get("rate_pickup", 0.0))
	var pickup_ratio: float = clampf(rate_pickup / maxf(base_r3, 0.001), 0.0, 0.75) if not pickups.is_empty() else 0.0

	var cards: Array[Dictionary] = []
	var has_ssr: bool = false
	var any_2plus: bool = false
	var new_count: int = 0
	var total_eligma_gained: int = 0

	for slot: int in range(count):
		var is_tenth_guarantee: bool = (count == 10 and slot == 9 and not any_2plus)
		var eff_r3: float = base_r3
		if pity_3star >= SOFT_PITY_START:
			eff_r3 = minf(1.0, base_r3 + float(pity_3star - SOFT_PITY_START + 1) * SOFT_PITY_STEP)

		var roll: float = rng.randf()
		var star: int = 1
		if roll < eff_r3:
			star = 3
		elif is_tenth_guarantee or roll < eff_r3 + base_r2:
			star = 2
		else:
			star = 1

		if star >= 2:
			any_2plus = true

		var chosen_id: String = ""
		var is_pickup: bool = false
		if star == 3:
			has_ssr = true
			pity_3star = 0
			if not pickups.is_empty() and rng.randf() < pickup_ratio:
				chosen_id = pickups[rng.randi_range(0, pickups.size() - 1)]
				is_pickup = true
			else:
				chosen_id = pool3[rng.randi_range(0, pool3.size() - 1)]
				is_pickup = pickups.has(chosen_id)
		elif star == 2 and not pool2.is_empty():
			pity_3star += 1
			chosen_id = pool2[rng.randi_range(0, pool2.size() - 1)]
		elif not pool1.is_empty():
			pity_3star += 1
			chosen_id = pool1[rng.randi_range(0, pool1.size() - 1)]
		else:
			pity_3star += 1
			chosen_id = pool3[rng.randi_range(0, pool3.size() - 1)]

		spark += 1
		total_pulls += 1

		var outcome: Dictionary = _grant_student(town, chosen_id, star, is_pickup, str(banner.get("title", "")))
		if bool(outcome.get("is_new", false)):
			new_count += 1
		total_eligma_gained += int(outcome.get("eligma_gain", 0))
		cards.append(outcome)

	var envelope_style: String = "blue"
	if has_ssr:
		envelope_style = "blue_to_pink" if rng.randf() < 0.16 else "pink"

	town.pulse("recruit")

	return {
		"ok": true,
		"banner_id": str(banner.get("id", banner_id)),
		"banner_title": str(banner.get("title", "")),
		"count": count,
		"cost": cost,
		"has_ssr": has_ssr,
		"envelope_style": envelope_style,
		"new_count": new_count,
		"eligma_gained": total_eligma_gained,
		"pyroxene_left": pyroxene,
		"spark": spark,
		"cards": cards,
	}


func spark_exchange(town, banner_id: String, target_id: String) -> Dictionary:
	if spark < SPARK_THRESHOLD:
		return C.fail("招募点数不足（需要 %d，当前 %d）" % [SPARK_THRESHOLD, spark])
	var banner: Dictionary = Registry.get_banner(banner_id)
	var raw_pickups: Variant = banner.get("pickup_ids", [])
	var pickups: Array = raw_pickups as Array if raw_pickups is Array else []
	if not Registry.has_student(target_id):
		return C.fail("无效的学生编号")
	if not pickups.is_empty() and not pickups.has(target_id):
		return C.fail("请选择当期 UP 角色进行井兑换")
	spark -= SPARK_THRESHOLD
	var entry: Dictionary = Registry.get_entry(target_id)
	var outcome: Dictionary = _grant_student(town, target_id, int(entry.get("star", 3)), true, "200 井指名招募")
	town.pulse("recruit")
	town.notify("招募点数兑换成功 · 收到 %s 的回信" % str(outcome.get("name", target_id)))
	return {
		"ok": true,
		"card": outcome,
		"spark": spark,
		"message": "已用 200 招募点数兑换 %s" % str(outcome.get("name", target_id)),
	}


func eligma_exchange(town, target_id: String) -> Dictionary:
	if not Registry.has_student(target_id):
		return C.fail("找不到该学生档案")
	if has_owned(target_id):
		return C.fail("已经拥有这位同学啦")
	var entry: Dictionary = Registry.get_entry(target_id)
	var star: int = clampi(int(entry.get("star", 3)), 1, 3)
	var price: int = int(ELIGMA_SHOP_COST.get(star, 200))
	if eligma < price:
		return C.fail("神名文字不足（需要 %d，当前 %d）" % [price, eligma])
	eligma -= price
	var outcome: Dictionary = _grant_student(town, target_id, star, false, "神名文字兑换")
	town.pulse("recruit")
	town.notify("神名兑换成功 · 收到 %s 的回信" % str(outcome.get("name", target_id)))
	return {
		"ok": true,
		"card": outcome,
		"eligma_left": eligma,
		"message": "消耗 %d 神名文字，已收录 %s" % [price, str(outcome.get("name", target_id))],
	}


func enroll_owned_student(town, id: String) -> Dictionary:
	if not has_owned(id):
		return C.fail("还没有收到这位同学的回信")
	return town.invite(id)

func _grant_student(town, id: String, star: int, is_pickup: bool, source_label: String) -> Dictionary:
	var entry: Dictionary = Registry.get_entry(id)
	var is_new: bool = not owned.has(id)
	var eligma_gain: int = 0
	# A card is an invitation opportunity, never a housing reservation.
	if is_new:
		owned[id] = 1
	else:
		owned[id] = int(owned[id]) + 1
		eligma_gain = int(ELIGMA_BY_STAR.get(star, 1))
		eligma += eligma_gain
		if id in town.staff.roster:
			var xp_bonus: int = 1 if star == 1 else (2 if star == 2 else 4)
			town.staff.learn(town, id, C.student_interest(id), xp_bonus, false)

	var card: Dictionary = {
		"id": id,
		"name": str(entry.get("name", C.name_of(id))),
		"full_name": str(entry.get("full_name", C.name_of(id))),
		"star": star,
		"school": str(entry.get("school", "")),
		"club": str(entry.get("club", "")),
		"accent": str(entry.get("accent", "#6B86C4")),
		"skill": C.student_interest(id),
		"dream": C.student_dream(id),
		"quote": str(entry.get("quote", "老师，请多指教！")),
		"intro": str(entry.get("intro", "")),
		"glb_path": str(entry.get("glb_path", "")),
		"is_new": is_new,
		"is_pickup": is_pickup,
		"eligma_gain": eligma_gain,
		"in_town": id in town.staff.roster,
		"copies": int(owned.get(id, 1)),
	}

	history.push_front({
		"day": town.day,
		"id": id,
		"name": card["name"],
		"star": star,
		"is_new": is_new,
		"banner": source_label,
	})
	while history.size() > MAX_HISTORY:
		history.pop_back()
	return card


func save() -> Dictionary:
	return {
		"pyroxene": pyroxene,
		"eligma": eligma,
		"spark": spark,
		"pity_3star": pity_3star,
		"total_pulls": total_pulls,
		"last_daily_day": last_daily_day,
		"owned": owned.duplicate(true),
		"history": history.duplicate(true),
	}


func restore(town, data: Dictionary) -> void:
	pyroxene = C.clean_int(data.get("pyroxene", START_PYROXENE), START_PYROXENE)
	eligma = C.clean_int(data.get("eligma", 0), 0)
	spark = C.clean_int(data.get("spark", 0), 0)
	pity_3star = C.clean_int(data.get("pity_3star", 0), 0)
	total_pulls = C.clean_int(data.get("total_pulls", 0), 0)
	last_daily_day = C.clean_int(data.get("last_daily_day", town.day), town.day)
	owned.clear()
	for id: String in C.BASE_CREW:
		owned[id] = 1
	var saved_owned: Variant = data.get("owned", {})
	if saved_owned is Dictionary:
		for raw_k: Variant in (saved_owned as Dictionary).keys():
			var k: String = str(raw_k)
			if C.is_student(k):
				owned[k] = maxi(1, C.clean_int((saved_owned as Dictionary)[raw_k], 1))
	sync_with_roster(town.staff.roster)
	history.clear()
	var saved_hist: Variant = data.get("history", [])
	if saved_hist is Array:
		for item: Variant in saved_hist:
			if item is Dictionary:
				history.append((item as Dictionary).duplicate(true))
				if history.size() >= MAX_HISTORY:
					break
	# Legacy towns may already have more residents than current capacity.
	# Preserve those students and their jobs without registering the album.
	if town.engine != null:
		for id: String in town.staff.roster:
			if town.resident(id) == null:
				town.engine.ensure_student_resident(id)
