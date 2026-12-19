extends RefCounted

## A forward pass runs the real bells, roster, ovens, water grid and harvest
## reservations on a private copy. No saved RNG, journal, linked resident or
## inventory from the live town is shared. The private clock stays off-tree.
const Sim=preload("res://scripts/sim/LifeSimEngine.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Resident=preload("res://scripts/sim/ResidentLifeState.gd")

static func fork(t:Town) -> Sim:
	var clock:=Sim.new()
	clock.game_minutes=t.minute
	clock.current_day=t.day

	clock.rel_graph.from_dict(t.engine.rel_graph.to_dict())
	for who:String in t.staff.roster:
		var person:Resident=t.resident(who)
		if person==null:continue
		var copy:=Resident.new()
		copy.from_dict(person.to_dict())
		clock.residents[who]=copy
	clock.township=Town.new()
	clock.township.restore(clock,t.save())
	return clock

static func _group(t:Town) -> Dictionary:
	var groups:={}
	for id:String in t.farm.plots:
		var p:Dictionary=t.farm.plots[id]
		if p.locked or p.crop=="" or p.ready or p.eligible or p.trial>=0:continue
		if not groups.has(p.group):groups[p.group]=[]
		groups[p.group].append(id)
	return groups

static func _day(t:Town) -> Dictionary:
	var people:={}
	var missed:=[]
	var health=t.city.health
	for id:String in t.staff.roster:
		var numbers:Vector3i=t.staff.state_of(t.resident(id))
		var sleep:Dictionary=health.report(id)
		people[id]={"energy":numbers.x,"mood":numbers.y,"stress":numbers.z,"tired":t.staff.pupils[id].warn,"stop":t.staff.pupils[id].stop,
			"sick":health.is_sick(id),"sick_days":health.sick_days(id),"sleep_debt":health.debt_of(id),
			"quality":str(sleep.get("quality",""))}
	var tasks:=[]
	var trials:=0
	for p:Dictionary in t.farm.plots.values():
		if p.trial>0 and not p.wet and not p.ready:trials+=1
	for order:Dictionary in t.staff.work_log:
		if order.day!=t.day:continue
		if order.job!="rest":tasks.append(order.duplicate(true))
		elif order.get("msg","") not in ["","自由休息","按约定休息了一班"]:missed.append(order.duplicate(true))
	var regions:=_group(t)
	var island_notes:=[]
	for port:String in t.sea.camps:
		var camp=t.sea.district(port)
		island_notes.append({"name":t.sea.islands[port].name,"dry":camp.previous.get("dry",0),"ready":camp.farm.ready_count(),"count":camp.farm.count()})
	var capacity:=t.capacity()
	var chores:=t.office.records.filter(func(log):return log.day==t.day).duplicate(true)
	chores.reverse()
	return {"trees":t.orchard.stats(t),"duties":chores,"weather":t.weather,"day":t.day,"people":people,"missed":missed,"jobs":tasks,"trials":trials,
		"blocked":not t.staff.strike.is_empty(),"ledger":t.ledger.duplicate(true),"ready":t.farm.ready_count(),"capacity":capacity,
		"home":t.farm.count(),"regions":regions,"points":t.points,"happiness":t.joy,"islands":island_notes,"seat":t.staff_limit(),
		"assumptions":["private_forward_copy","same_current_rules_and_orders","known_forecast"]}

static func visible_through(t:Town) -> int:
	return t.day+t.districts.range_days(t)

static func plan(t:Town,from:int,through:int,ticket:Dictionary={},office:Dictionary={}) -> Dictionary:
	if from<t.day or through<from or through>maxi(t.day+4,visible_through(t)):return C.fail("预估范围超出可排班日期。")
	var clock:=fork(t)
	var draft:=clock.township
	var report:={"ok":true,"days":[],"canceled":false,"reason":"","preset":not ticket.is_empty(),
		"assumptions":["private_forward_copy","same_current_rules_and_orders","known_forecast"]}
	if not office.is_empty():
		var commitment:=draft.office.sign_on(draft,office)
		if not commitment.ok:
			clock.free()
			return commitment
	if not ticket.is_empty():
		var booked:=draft.sea.book_route(draft,ticket.target,ticket.crew,ticket.start,ticket.get("project",""),ticket.get("delivery",false),ticket.get("pack",""),ticket.get("bento",false))
		if not booked.ok:
			clock.free()
			return booked
	var trip:Dictionary=draft.sea.trip.duplicate(true)
	while clock.current_day<=through:
		if clock.current_day>=from:
			if clock.game_minutes<1080.:clock.jump_to_hour(18.)
			var snapshot:=_day(draft)
			if clock.game_minutes<1320.:clock.jump_to_hour(22.)
			snapshot.supper=draft.ledger.get("supper","")
			snapshot.hungry=draft.ledger.get("missed_meals",[]).duplicate()
			snapshot.evening_stop=not draft.staff.strike.is_empty()
			snapshot.after_supper=draft.joy
			snapshot.problems=draft.ledger.warnings.duplicate()
			report.days.append(snapshot)
		if clock.current_day>=through:break
		clock.jump_to_hour(0.)
	if not trip.is_empty() and through>=int(trip.end):
		report.canceled=draft.sea.previous.get("start",-1)!=trip.start or draft.sea.previous.get("target","")!=trip.target
		if report.canceled:
			for note:Dictionary in draft.notes:
				if note.msg.contains("退") or note.msg.contains("出航"):
					report.reason=note.msg
					break
	clock.free()
	return report

static func warnings(row:Dictionary) -> Array:
	var messages:=[]
	if row.ledger.get("tree_dry",0)>0:messages.append("果园缺水 %d 株"%row.ledger.tree_dry)
	if row.ledger.missed+row.trials>0:messages.append("缺水 %d 畦"%(row.ledger.missed+row.trials))
	if not row.missed.is_empty():messages.append("%d 班未开工"%row.missed.size())
	if not row.hungry.is_empty():messages.append("缺餐 %d 人"%row.hungry.size())
	if row.evening_stop:messages.append("可能罢工")
	elif row.people.values().any(func(v):return bool(v.get("sick",false))):messages.append("有人正在病假休养")
	elif row.people.values().any(func(v):return v.stop):messages.append("有人需要停工")
	elif row.people.values().any(func(v):return int(v.get("sleep_debt",0))>=2):messages.append("有人睡眠债偏高")
	elif row.people.values().any(func(v):return v.tired):messages.append("有人想换班")
	return messages

static func tandem(t:Town,a:String,b:String,kind:String,day:int,half:int,group:String) -> Dictionary:
	var proposed:=t.tasks.paths.plan(t,a,b,kind,day,half,group)
	if not proposed.ok:return proposed
	var clock:=fork(t)
	var draft:=clock.township
	var booked:=draft.tasks.paths.plan(draft,a,b,kind,day,half,group,true)
	if not booked.ok:
		clock.free()
		return booked
	while clock.current_day<day:clock.jump_to_hour(0)
	clock.jump_to_hour(12. if half==0 else 18.)
	var pending:=[a,b]
	var details:=[]
	var problems:=[]
	for row:Dictionary in draft.staff.work_log:
		if row.day!=day or row.half!=half or not row.who in pending:continue
		pending.erase(row.who)
		if row.job=="rest":problems.append(C.name_of(row.who)+" · "+row.msg)
		var v:=draft.staff.state_of(draft.resident(row.who))
		details.append({"id":row.who,"msg":row.msg,"job":row.job,"mood":v.y,"stress":v.z,"energy":v.x})
	for id in pending:problems.append(C.name_of(id)+"没有出勤")
	clock.free()
	return {"ok":problems.is_empty(),"results":details,"message":"。".join(problems)}

## Simulate the next one to three sailing days without changing an order, a
## student's mood, route sequence or stock in the player's actual town.
static func dispatches(t:Town) -> Array:
	var clock:=fork(t)
	var draft:=clock.township
	var output:=[]
	for day in range(t.day+1,visible_through(t)+1):
		while draft.day<day:clock.jump_to_hour(0.)
		clock.jump_to_hour(6.)
		var checks:=[]
		for entry:Dictionary in draft.sea.service.records:
			if entry.day==day:checks.push_front(entry.duplicate(true))
			else:break
		var trip:Dictionary=draft.sea.trip
		var scheduled:=not trip.is_empty()
		var manual:bool=scheduled and not trip.delivery
		var id:String=trip.get("target","")
		var captain:String=trip.crew[0] if scheduled else ""
		var item:={"day":day,"weather":draft.weather,"checks":checks,"id":id,
			"manual":manual,"who":captain,"start":trip.get("start",0),"cargo":{},
			"planned":scheduled,"away":scheduled and trip.start<=day,"canceled":false,
			"food":trip.get("need",{}).duplicate(true) if scheduled and not manual else {},
			"reserve":scheduled and not manual and draft.sea.service.lines.get(id,{}).get("who",captain)!=captain}
		clock.jump_to_hour(18.)
		if scheduled:
			if draft.sea.records and draft.sea.records[0].day==day and draft.sea.records[0].isle==id:
				item.cargo=draft.sea.records[0].cargo.duplicate()
			elif draft.sea.trip.is_empty():item.canceled=true
		item.problems=draft.ledger.warnings.duplicate()
		item.bins=draft.farm.count()
		item.capacity=draft.capacity()
		output.append(item)
	clock.free()
	return output
