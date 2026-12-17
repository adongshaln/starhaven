extends "res://scripts/settlement/Fellowship.gd"

## The life simulator owns elapsed time. This class only settles crossed
## calendar boundaries, identically on a rendered frame, time skip or sleep.
const VERSION:=3
const BELLS:=[360,480,540,600,660,720,840,880,900,920,960,1000,1020,1040,1080,1200,1320]
const NUMBERS:=["points","joy","score","harvests","meals","pots","mine_uses"]
const SWITCHES:=["first_bell","tractor","copper_can","fed","special","pause_at_dawn","guided","manual_save","ambient_talk","signs"]
const DATA:=["items","flags","built","projects","modules","investments","ledger","affinity_gains",
	"papers","mine","seen_ore","stored_fields","repaid_days"]
const LISTS:=["reports","notes","pending_retire","crew_aftercare"]

func new_game(sim,world_seed:int,town_name:="星穗镇") -> void:
	engine=sim
	day=sim.current_day
	minute=sim.game_minutes
	sea.generate(world_seed)
	sea.set_tides(day)
	star_name=town_name.strip_edges().left(12)
	if star_name=="":star_name="星穗镇"
	weather=forecast(day)
	book.opening(day)
	ledger=fresh_page()
	farm.new_prices(self)
	if minute>=360 and weather=="rainy":farm.wet_by_rain()
	gacha.last_daily_day=day
	gacha.sync_with_roster(staff.roster)
	tasks.check(self)

func audio_weather() -> String:
	return "cloudy" if weather in ["wind","snow"] else weather

func next_bell() -> int:
	if not mine.is_empty():return int(minute)
	var at:=1800
	for b in [360,480,720,840,1080,1320]:
		if minute<float(b)-.00001:at=b;break
	if market.date==day and market.held_on(day) and (not market.stalls.is_empty() or market.planned_clerk(self)!=""):
		var i:=market.next(self)
		if i>=0:at=mini(at,market.BELLS[i])
	if preserves.line and active("fruit_house"):
		at=mini(at,ceili(minute+float(preserves.line[0].left)))
	for plot:Dictionary in farm.plots.values():
		if plot.wet and plot.trial>0:at=mini(at,ceili(minute+plot.trial))
	if sea.away():
		if day==sea.trip.start and minute<sea.trip.arrival:at=mini(at,int(sea.trip.arrival))
		if day==sea.trip.end and minute<sea.trip["return"]:at=mini(at,int(sea.trip["return"]))
	return at

func skip_to(at:int) -> Dictionary:
	if not mine.is_empty():return C.fail("先把矿车开回去")
	if at<0 or not engine:return C.fail("时间无效")
	engine.jump_to_hour(float(at%1440)/60.0)
	return done("clock",C.date(day)+"　"+C.clock(minute))

func start_day() -> void:
	if first_bell:return
	first_bell=true
	sea.depart(self)
	staff.start(self,0)
	tasks.check(self)

func pass_time(end_minute:float) -> void:
	if end_minute<=minute:return
	if not first_bell and minute>=480.0 and minute<720.0:start_day()
	var before:=minute
	for at:int in BELLS:
		if at<=before or float(at)>end_minute+.000001:continue
		if at in [880,920,1000,1040] and (market.date!=day or not market.held_on(day)):continue
		_advance_step(float(at))
		match at:
			360:
				staff.wake(self)
				districts.dawn(self)
				var daily_pyro:int=gacha.on_new_day(day)
				if daily_pyro>0:ledger.affairs.append("晨间招募福利 · 青辉石 +%d"%daily_pyro)
				var prewet:=_wet()
				if weather=="rainy":
					farm.wet_by_rain()
					if amenity("rain_barrel"):
						items.water+=2
						ledger.affairs.append("檐下雨桶收集了 2 份储水。")
				ledger.rain=_wet()-prewet
				ledger.spray=farm.morning(self)
				orchard.morning(self)
				if ledger.spray>0:
					if not flags.has("spray"):
						book.note("ST12",day,"清晨的四畦","第一轮喷灌浇透了 %d 畦。有人在班表旁边用铅笔添了两个小字，休息。"%ledger.spray)
					flags.spray=day
				sea.dawn(self)
				preserves.dawn(self)
				if weather=="rainy" and 4 in layout.clearings.map(func(i):return Board.lot_type(i)):
					items.water+=1
				pulse("dawn",{"spray":ledger.spray,"rain":ledger.rain})
			480:start_day()
			720:staff.finish(self,0)
			840:staff.start(self,1)
			1080:
				staff.finish(self,1)
				market.close(self)
				ledger.missed=farm.close_fields(self)
				orchard.dusk(self)
				sea.local_dusk(self)
				if ledger.missed>0:issue("%d 畦错过今天的水，生长推迟一天"%ledger.missed)
				pulse("dusk",{"dry":ledger.missed})
			1200:city.evening(self)
			1320:
				supper()
				city.night(self)
				tasks.evening(self)
				pulse("dinner",ledger)
		market.visit(self,at)
		sea.tick(self,at)
		if not sea.away() and not crew_aftercare.is_empty():
			for id in crew_aftercare.duplicate():
				if remove(id).ok:crew_aftercare.erase(id)
		tasks.check(self)
	_advance_step(end_minute)
	if end_minute>=1440.0:_close_day()

func _advance_step(end:float) -> void:
	if end<=minute:return
	preserves.advance(self,end-minute)
	farm.advance_trials(end-minute)
	minute=end
	if not manual_order.is_empty() and total_time()+.000001>=manual_order.when:_manual_end()

func _wet() -> int:
	var wet:=0
	for p:Dictionary in farm.plots.values():
		if p.wet and not p.locked:wet+=1
	return wet

func _close_day() -> void:
	rotation.before_midnight(self)
	farm.midnight(self)
	orchard.midnight(self)
	sea.local_midnight(self)
	dining.store_night(self)
	ledger.end=points
	ledger.joy=joy
	ledger.weather=weather
	ledger.ready=farm.ready_count()
	reports.push_front(ledger.duplicate(true))
	if reports.size()>56:reports.pop_back()

func new_day(d:int) -> void:
	day=d
	minute=0.0
	first_bell=false
	weather=forecast(day)
	fed=false
	special=false
	pots=0
	dining.new_day()
	affinity_gains.clear()
	mine_uses=0
	ledger=fresh_page()
	farm.new_prices(self)
	tasks.check(self)
	fairs.week(self)
	sea.set_tides(day)
	if C.season(day)!=C.season(day-1):
		notify(C.SEASONS[C.season(day)]+"季来了。已种下的作物可以继续照料。")
	pulse("day",{"day":day})

func report_warning(id:String) -> void:
	var q:Dictionary=School.Care.concerns(self,id).front()
	book.note("warning/"+id,day,"听一听"+C.name_of(id),q.reason+q.action)

func report_strike(ids:Array) -> void:
	var messages:=PackedStringArray()
	for id:String in ids:messages.append(C.name_of(id))
	var why:=PackedStringArray()
	for q:Dictionary in staff.strike.get("concerns",[]):why.append(q.reason)
	book.note("meeting/"+str(staff.strike_serial),day,"长桌会议","、".join(messages)+"希望暂停工作。"+"".join(why))

func team_results(actions:Array,half:int) -> void:
	tasks.paths.finish(self,actions,half)
	lessons.after_class(self,actions,half)
	for order:Dictionary in actions:
		tasks.news.credit(self,"shift",order.who,str(half),order.job)
		if sea.away() and not order.who in sea.trip.team:sea.trip.team.append(order.who)
		var tag:="first/"+str(order.who)
		if not affinity_gains.has(tag):
			adjust(order.who,1,"完成了一起商量好的任务")
			affinity_gains[tag]=1
		if order.job in lessons.ROLES:continue
		_credit_practice(order)
		lessons.credit_work(self,order)
		var own_skill:=School.Care.skill_for(order,staff)
		var mentor_key:="teacher/"+str(order.who)
		for other:Dictionary in actions:
			if other.who==order.who or other.job in lessons.ROLES:continue
			if order.job==other.job and order.get("target","")==other.get("target","") and order.get("group","")==other.get("group",""):partner(order.who,other.who)
			var mentee_key:="pupil/"+str(other.who)
			if own_skill!=School.Care.skill_for(other,staff):continue
			if affinity_gains.has(mentee_key) or affinity_gains.has(mentor_key):continue
			if int(order.get("skill_start",staff.level(order.who,own_skill)))<4 or int(other.get("skill_start",staff.level(other.who,own_skill)))>=4:continue
			if order.job=="tutor":continue
			if order.job in School.MACHINES and not staff.pupils[order.who].cert:continue
			staff.learn(self,other.who,own_skill,1,false)
			staff.pupils[order.who].mentored+=1
			staff.pupils[other.who].study_days+=1
			affinity_gains[mentee_key]=1
			affinity_gains[mentor_key]=1
			flags.leader=day
			var guidance:="%s带着%s练习%s，学员额外经验 +1"%[C.name_of(order.who),C.name_of(other.who),own_skill]
			ledger.affairs.append(guidance)
			remember(other.who,guidance)
	if not actions.is_empty():
		gacha.grant_pyroxene(30,"收工奖励")
		var msg:="上午收工" if half==0 else "下午收工"
		notify(msg+" · %d 人完成工作"%actions.size())
	tasks.check(self)

func save() -> Dictionary:
	var data:={"version":VERSION,"name":star_name,"weather":weather,"last_crop":last_crop,
		"layout":layout.save(),"farm":farm.save(),"staff":staff.save(),"sea":sea.save(),"office":office.save(),"orchard":orchard.save(),"preserves":preserves.save(),"market":market.save(),"districts":districts.save(),
		"city":city.save(),"club":club.save(),"lessons":lessons.save(),"counter":counter.save(),"rotation":rotation.save(),
		"tasks":tasks.save(),"book":book.save(),"fairs":fairs.save(),"dining":dining.save(),"gacha":gacha.save()}
	for key in NUMBERS+SWITCHES:data[key]=get(key)
	for key in DATA+LISTS:data[key]=get(key).duplicate(true)
	return data

static func valid(data:Variant) -> bool:
	return preload("res://scripts/settlement/SaveGuard.gd").town(data)

func restore(sim,data:Dictionary) -> void:
	engine=sim
	day=sim.current_day
	minute=sim.game_minutes
	star_name=str(data.get("name","星穗镇")).left(12)
	last_crop=str(data.get("last_crop",""))
	for key in NUMBERS:set(key,C.clean_int(data.get(key),get(key)))
	for key in SWITCHES:
		if data.get(key) is bool:set(key,data[key])
	for key in DATA+LISTS:set(key,C.copy_data(data.get(key),get(key)))
	var defaults:=fresh_page()
	for key in defaults:
		if defaults[key] is int:ledger[key]=C.clean_int(ledger.get(key),defaults[key])
		elif typeof(ledger.get(key))!=typeof(defaults[key]):ledger[key]=defaults[key]
	for crop:String in ledger.crops:ledger.crops[crop]=C.clean_int(ledger.crops[crop])
	# One grant for pre-farmyard saves only. Empty bags stay empty on reload.
	if not items.has("loam"):items.loam=C.START_LOAM
	for key:String in C.ITEMS:items[key]=C.clean_int(items.get(key))
	layout.restore(data.layout)
	farm.restore(data.farm)
	orchard.restore(self,C.copy_data(data.get("orchard"),{}))
	preserves.restore(C.copy_data(data.get("preserves"),{}))
	market.restore(C.copy_data(data.get("market"),{}))
	districts.restore(C.copy_data(data.get("districts"),{}))
	club.restore(C.copy_data(data.get("club"),{}))
	staff.restore(data.staff)
	city.restore(data.get("city",{}))
	gacha.restore(self,C.copy_data(data.get("gacha"),{}))
	lessons.restore(C.copy_data(data.get("lessons"),{}))
	counter.restore(C.copy_data(data.get("counter"),{}))
	for ticket:Dictionary in staff.orders.values():
		if ticket.job=="packing":
			ticket.index=int(ticket.index)
			if ticket.started:counter.normalize(ticket.parcel)
	rotation.restore(C.copy_data(data.get("rotation"),{}))
	office.restore(C.copy_data(data.get("office"),{}))
	sea.restore(data.sea)
	sea.set_tides(day)
	tasks.restore(data.tasks)
	if not data.tasks.has("council"):
		for journey in sea.records:
			if journey is Dictionary and journey.get("delivery",false) and not journey.get("cargo",{}).is_empty() and journey.get("isle") in sea.islands:
				tasks.council.automated[journey.isle]=journey.day
	fairs.restore(C.copy_data(data.get("fairs"),{}))
	dining.restore(self,C.copy_data(data.get("dining"),{}))
	book.restore(data.book)
	weather=data.weather if data.get("weather","") in C.WEATHER else forecast(day)
	joy=mini(100,joy)
	score=mini(100,score)
	if not mine.is_empty():
		if not mine.has_all(["code","step","ore","nodes","detour"]):mine={}
		else:
			mine.step=C.clean_int(mine.step,0,3)
			if mine.get("route","") not in EXCURSIONS:mine.route="main"
	for key in projects.keys():
		var p:Dictionary=projects[key]
		if not p.has_all(["kind","work","held","remaining"]):projects.erase(key);continue
		# JSON numbers are floats. Normalize nested undo locations too,
		# before they can be placed back by canceling a project.
		if p.kind=="building":
			for loc in ["old","stored","at"]:
				var data_at:Dictionary=C.copy_data(p.get(loc),{})
				p[loc]={}
				if data_at.has_all(["x","y","turn","zone","kind"]):
					p[loc]=Board.make(data_at.kind,data_at.zone,Vector2i(data_at.x,data_at.y),int(data_at.turn))
		p.held=0
	for k:String in staff.orders.keys():
		var order:Dictionary=staff.orders[k]
		if order.day<day or (order.job=="sail" and sea.trip.is_empty()):
			staff.orders.erase(k)
			continue
		if order.job=="construct" and order.started and order.target in projects:projects[order.target].held+=1
	tasks.check(self)
	tasks.council.reconcile(self)
