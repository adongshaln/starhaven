extends RefCounted
## Parse the former plain JSON saves too. Missing optional modules are restored
## by their owners, but a corrupt required record cannot silently reset a town.
const C=preload("res://scripts/settlement/Charter.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const S=preload("res://scripts/settlement/School.gd")
const Rotation=preload("res://scripts/settlement/Rotation.gd")
const Counter=preload("res://scripts/settlement/CounterOrders.gd")
const Classes=preload("res://scripts/settlement/OpenLessons.gd")
const Club=preload("res://scripts/settlement/AfterClass.gd")
const Exchange=preload("res://scripts/settlement/Market.gd")
const Press=preload("res://scripts/settlement/FruitHouse.gd")
const Sea=preload("res://scripts/settlement/Isles.gd")

static func number(v:Variant) -> bool:
	return v is int or v is float and is_finite(v)

static func integer(v:Variant,low:=-2147483648,high:=2147483647) -> bool:
	return number(v) and v>=low and v<=high and int(v)==v

static func counts(bag:Variant) -> bool:
	if not bag is Dictionary:return false
	for val in bag.values():
		if not integer(val,0):return false
	return true

static func rows(list:Variant,keys:Array=[]) -> bool:
	if not list is Array:return false
	for row in list:
		if not row is Dictionary or not row.has_all(keys):return false
	return true

static func file(d:Variant) -> bool:
	if not d is Dictionary or not integer(d.get("current_day"),1) or not number(d.get("game_minutes")):return false
	if d.game_minutes<0 or d.game_minutes>=1440:return false
	if not d.get("registered_spaces",{}) is Dictionary:return false
	for key in ["residents","profiles","rel_graph"]:
		if not d.get(key) is Dictionary:return false
	for id:String in d.residents:
		if id in ["","player"] or not d.residents[id] is Dictionary or not d.profiles.get(id) is Dictionary:return false
		for v in d.profiles[id].values():
			if v is Array and v.size()==4 and v[0] is float:
				for part in v:
					if not number(part):return false
		var actor:Dictionary=d.residents[id]
		if not rows(actor.get("diary_entries",[])):return false
		for entry in actor.get("diary_entries",[]):
			if not number(entry.get("day",1)):return false
	if d.has("seasons"):
		if not integer(d.get("version",3),3,3) or not town(d.seasons):return false
		if d.seasons.get("counter",{}).get("records",[]) and d.seasons.counter.records[0].day>d.current_day:return false
		var courses:Dictionary=d.seasons.get("lessons",{})
		for row in courses.get("projects",{}).values():
			if row.day>d.current_day or row.worked>d.current_day:return false
		for subject in courses.get("diplomas",{}).values():
			for issued in subject.values():
				if issued.signed>d.current_day:return false
		for subject in courses.get("notes",{}).values():
			for when in subject.values():
				if when>d.current_day:return false
		var health:Dictionary=d.seasons.get("city",{}).get("health",{})
		if health.get("morning_day",0)>d.current_day or d.seasons.staff.get("wake_day",0)>d.current_day:return false
		for night in health.get("captured",{}).values():
			if night>d.current_day:return false
		var party:Dictionary=d.seasons.get("club",{})
		if party.get("day",0)>d.current_day or party.get("quiet",0)>d.current_day:return false
		for value in party.get("furniture",{}).values():
			if value>d.current_day:return false
		return true
	return false

static func town(d:Variant) -> bool:
	if not d is Dictionary or not integer(d.get("version"),3,4):return false
	for key in ["layout","farm","staff","sea","tasks","book","items","ledger"]:
		if not d.get(key) is Dictionary:return false
	for key in ["mine","fairs","dining","projects","investments","stored_fields","flags","built","modules","papers"]:
		if not d.get(key,{}) is Dictionary:return false
	for key in ["joy","score","points","harvests","meals","mine_uses"]:
		if not integer(d.get(key,0),0):return false
	if not counts(d.items) or not d.get("name","") is String:return false
	if not d.ledger.get("crops",{}) is Dictionary:return false
	if not rows(d.get("reports",[])) or not rows(d.book.get("records",[])):return false
	if not integer(d.book.get("last_main_day",-1)):return false
	if not preserves_ok(d.get("preserves",{})):return false
	if not market_ok(d.get("market",{})):return false
	if not club_ok(d.get("club",{})):return false
	if not d.get("districts",{}) is Dictionary:return false
	for id:String in d.get("districts",{}):
		if id not in C.STATIONS:return false
		var row:Variant=d.districts[id]
		if not row is Dictionary or not C.is_student(str(row.get("who",""))) or not C.is_student(str(row.get("last",""))):return false
		if not integer(row.get("count"),1) or not integer(row.get("day"),1) or not integer(row.get("latest"),int(row.day)):return false
	if not gacha_ok(d.get("gacha",{})):return false
	if not integer(d.staff.get("wake_day",0),0):return false
	if not layout_ok(d.layout) or not field_ok(d.farm) or not school_ok(d.staff) or not sea_ok(d.sea):return false
	if d.version>=4 and not d.has("city"):return false
	if d.has("city") and not city_ok(d):return false
	if not rotations_ok(d.get("rotation",{}),d.farm.plots,d.get("stored_fields",{})):return false
	if not counter_ok(d.get("counter",{}),d.staff,int(d.sea.seed)):return false
	if not open_lessons_ok(d.get("lessons",{}),d.staff):return false
	if not orchard_ok(d.layout,d.get("orchard",{}),d.staff):return false
	for p in d.get("projects",{}).values():
		if not p is Dictionary or not p.has_all(["kind","work","held","remaining"]):return false
		for k in ["work","held","remaining"]:
			if not integer(p[k],0):return false
		if not p.kind is String:return false
		if p.kind=="lot":
			if not integer(p.get("lot"),0,23) or not integer(p.get("turn",0),0,1):return false
			if not p.get("dense",false) is bool or not p.get("prepare_only",false) is bool:return false
		if p.kind=="building":
			for key in ["old","stored","at"]:
				var place:Variant=p.get(key,{})
				if not place is Dictionary or not place.is_empty() and not piece(place):return false
	var mine:Dictionary=d.get("mine",{})
	if not mine.is_empty():
		if not mine.get("code") in C.MINES or not integer(mine.get("step"),0,3) or not mine.get("detour") is bool:return false
		if not counts(mine.get("ore")) or not mine.get("nodes") is Array:return false
		if mine.detour and int(mine.step)<2:return false
		if mine.nodes.size()!=int(mine.step)+int(mine.detour):return false
		for i in mine.nodes.size():
			if mine.detour and i==2:
				if mine.nodes[i]!="side":return false
			elif mine.nodes[i] not in ["left","right"]:return false
	for key in ["accepted","finished","milestones","festival","relay"]:
		if not d.tasks.get(key,{}) is Dictionary:return false
	for ticket in d.tasks.get("accepted",{}).values():
		if not ticket is Dictionary or not counts(ticket.get("cost",{})):return false
	if d.has("dining"):
		for group in ["pantry","table"]:
			if not rows(d.dining.get(group,[]),["id","chef","day","serial","until","crop"]):return false
	return true

## Outer saves stay at version 3. Inner town v4 adds the settled health
## ledger. No rest, illness or lost work is inferred for a legacy night.
static func _health_ok(value:Variant,roster:Array) -> bool:
	const Care=preload("res://scripts/settlement/SleepCare.gd")
	if not value is Dictionary or not integer(value.get("version"),Care.FORMAT,Care.FORMAT):return false
	if not integer(value.get("morning_day"),0):return false
	for key in ["latest","captured","states"]:
		if not value.get(key) is Dictionary:return false
		for who in value[key]:
			if who not in roster:return false
	for row in value.states.values():
		if not row is Dictionary or not integer(row.get("debt"),0) or not integer(row.get("sick_days"),0,Care.SICK_DAYS_MAX):return false
	for who in value.captured:
		if not integer(value.captured[who],1) or not value.latest.has(who):return false
	for who in value.latest:
		var r:Variant=value.latest[who]
		if not r is Dictionary or not integer(r.get("night"),1) or r.night!=value.captured.get(who):return false
		if not r.get("quality") in Care.QUALITY_ORDER or not integer(r.get("score")) or not r.get("settled") is bool:return false
		for key in Care.REPORT_BOOL_KEYS:
			if key in r and not r[key] is bool:return false
		for key in Care.REPORT_INT_KEYS:
			if key in r and not integer(r[key]):return false
		for key in Care.REPORT_STRING_KEYS:
			if key in r and not r[key] is String:return false
		if not number(r.get("sensitivity",1.0)):return false
		if not rows(r.get("causes"),["key","amount","risk"]):return false
		for cause in r.causes:
			if not cause.key is String or not integer(cause.amount) or not cause.risk is bool:return false
	return true

static func city_ok(d:Dictionary) -> bool:
	var data:Variant=d.city
	if not data is Dictionary:return false
	if (d.version>=4 or "health" in data) and not _health_ok(data.get("health"),d.staff.roster):return false
	for key in ["preferred","visits","last"]:
		if not data.get(key) is Dictionary:return false
	if not integer(data.get("streak"),0,3) or not integer(data.get("founded"),0) or not integer(data.get("evening"),0):return false
	if (data.streak==3)!=(data.founded>0):return false
	if not data.get("order",[]) is Array:return false
	var seen:={}
	for who in data.get("order",[]):
		if who not in d.staff.roster or who in seen:return false
		seen[who]=true
	for who in data.preferred:
		var id:Variant=data.preferred[who]
		if who not in d.staff.roster or not id is String:return false
		var place:Dictionary=d.layout.pieces.get(id,d.layout.get("stored",{}).get(id,{}))
		if place.get("kind","") not in ["cottage","apartments","dorm"]:return false
	for who in data.visits:
		var visit:Variant=data.visits[who]
		if who not in d.staff.roster or not visit is Dictionary or not visit.get("attend") is bool:return false
		if not "seats" in C.BLOCKS.get(visit.get("kind"),{}):return false
	if not data.last.is_empty():
		if not data.last.get("rest") is Dictionary or not data.last.get("issue") is String:return false
		for key in ["day","housed","total","guests"]:
			if not integer(data.last.get(key),0):return false
		for who in data.last.rest:
			if who not in d.staff.roster or not integer(data.last.rest[who],-1,1):return false
	return true

static func club_ok(data:Variant) -> bool:
	if not data is Dictionary:return false
	if data.is_empty():return true
	if not integer(data.get("day"),0) or not integer(data.get("count"),0) or not integer(data.get("quiet",0),0):return false
	for field in ["visits","furniture","best"]:
		if not counts(data.get(field)):return false
		for key in data[field]:
			if field=="best":
				if not key in Club.NIGHTS or not integer(data.best[key],1,3):return false
			elif not C.is_student(str(key)):return false
	if data.count>data.day or (data.count==0)!=(data.day==0) or data.best.size()>data.count:return false
	var visits:=0
	for n in data.visits.values():
		if n>data.count or n<1:return false
		visits+=int(n)
	if visits<data.count*2 or visits>data.count*4:return false
	for made in data.furniture.values():
		if made<1:return false
	if not data.get("displayed") is Dictionary:return false
	for place in data.displayed:
		var member=data.displayed[place]
		if member not in data.furniture or not Club.supports(member,place):return false
	if not rows(data.get("records"),["date","at","event","crew","stars","change","detail","unlocked"]):return false
	if data.records.size()!=mini(Club.KEEP,int(data.count)):return false
	var prev:=int(data.day)+1
	var observed:={}
	var high:={}
	for row in data.records:
		if not integer(row.date,1,prev-1) or not integer(row.at,Club.FIRST,Club.LAST):return false
		if row==data.records.front() and row.date!=data.day:return false
		prev=int(row.date)
		if row.event not in Club.NIGHTS or not integer(row.stars,1,3) or not row.detail is String:return false
		if row.stars>data.best.get(row.event,0):return false
		high[row.event]=maxi(int(high.get(row.event,0)),int(row.stars))
		if not row.crew is Array or row.crew.size()<2 or row.crew.size()>4:return false
		if not row.change is Dictionary or not row.unlocked is Array:return false
		var attended:={}
		for who in row.crew:
			if not C.is_student(str(who)) or who in attended or not row.change.get(who) is Dictionary:return false
			attended[who]=true
			observed[who]=int(observed.get(who,0))+1
			if observed[who]>data.visits.get(who,0):return false
			for field in ["mood","stress","trust"]:
				if not integer(row.change[who].get(field),-100,100):return false
		var unlocked:={}
		for id in row.unlocked:
			if id not in attended or id in unlocked or data.visits.get(id,0)<2:return false
			unlocked[id]=true
		if row.change.size()!=row.crew.size():return false
	# Only complete histories can be fully reconciled. Older visits and high
	# scores still count after the oldest receipt has left the journal.
	if data.count<=Club.KEEP:
		if high.size()!=data.best.size() or observed.size()!=data.visits.size():return false
		for event in high:
			if high[event]!=data.best[event]:return false
		for id in observed:
			if observed[id]!=data.visits[id]:return false
	return true

static func piece(p:Variant) -> bool:
	if not p is Dictionary or not p.has_all(["kind","zone","turn","x","y"]):return false
	if not p.kind in B.Profiles.PROFILES and not p.kind in B.EXTRAS:return false
	if p.has("earth") and (not p.earth is bool or p.kind!="soil"):return false
	if p.has("bank") and (not p.bank is String or not p.bank in B.BANKS or p.kind!="soil" or p.zone!=B.HOME):return false
	if not p.zone in [B.HOME,B.NORTH] or not integer(p.turn,0,3):return false
	if not integer(p.x) or not integer(p.y):return false
	return (B.HOUSE if p.zone==B.HOME else B.PLAIN).encloses(B.bounds(p))

static func layout_ok(board:Dictionary) -> bool:
	var pieces:Variant=board.get("pieces")
	var stored:Variant=board.get("stored",{})
	if not pieces is Dictionary or not stored is Dictionary or not pieces.has("altar"):return false
	for group in [pieces,stored]:
		for id:String in group:
			var p:Variant=group[id]
			if id.is_empty() or not piece(p):return false
			if id=="altar":
				if p.kind!="altar" or p.zone!=B.HOME or p.x!=-3 or p.y!=-4 or p.turn!=0:return false
			elif p.kind=="altar":return false
			if id in pieces and id in stored:return false
	return true

static func field_ok(farm:Dictionary) -> bool:
	if not farm.get("plots") is Dictionary or not farm.get("storage",{}) is Dictionary:return false
	for row in farm.plots.values():
		if not row is Dictionary or not row.get("group") is String or not integer(row.get("index"),0,15):return false
		if not row.get("crop","") is String:return false
		if row.get("crop","")!="" and not row.crop in C.CROPS:return false
	for slot in farm.get("storage",{}).values():
		if not slot is Array or slot.size()!=3:return false
		for n in slot:
			if not integer(n,0):return false
	return rows(farm.get("sprinklers",[]),["group","type","x","y","start"])

static func rotations_ok(data:Variant,plots:Dictionary,stored:Dictionary) -> bool:
	if not data is Dictionary or data.size()>26+B.BANKS.size():return false
	for g in data:
		if not g is String or not Rotation.valid_group(g):return false
		var plan=data[g]
		if not plan is Dictionary or not plan.has_all(["steps","cycle","bridge","made","beds"]):return false
		if not Rotation.valid_steps(plan.steps) or not plan.cycle is bool or not plan.bridge is bool:return false
		if not integer(plan.made,1) or not plan.beds is Dictionary:return false
		for id in plan.beds:
			var row=plan.beds[id]
			if not id is String or not row is Dictionary:return false
			if not integer(row.get("step"),0) or not integer(row.get("planted"),0):return false
			if row.step>plan.steps.size() and not plan.cycle:return false
			var plot=plots.get(id,stored.get(id))
			if not plot is Dictionary or plot.get("group")!=g:return false
			if row.planted:
				var target:=Rotation.target(plan,row)
				if row.planted<plan.made or id not in plots or not target in C.CROPS:return false
				if plot.get("crop")!=target or plot.get("planted")!=row.planted:return false
	return true

static func bill_ok(bill:Variant,roster:Array,seed_value:int) -> bool:
	if not bill is Dictionary or not bill.has_all(["day","half","index","who","goods","lots","amount","extra"]):return false
	if not integer(bill.day,1) or not integer(bill.half,0,1) or not integer(bill.index,0,2) or bill.who not in roster:return false
	if not counts(bill.goods) or not bill.lots is Dictionary or not integer(bill.amount,1):return false
	if not integer(bill.extra,Counter.EXTRA[bill.index],Counter.EXTRA[bill.index]+19):return false
	var goods:=Counter.demand(seed_value,int(bill.day),int(bill.index))
	if not goods or goods.size()!=bill.goods.size():return false
	var crops:=0
	for item in goods:
		if goods[item]!=bill.goods.get(item):return false
		if item in Counter.M.VALUE:continue
		crops+=1
		var lots=bill.lots.get(item)
		if not lots is Array or lots.size()!=3:return false
		for value in lots:
			if not integer(value,0,goods[item]):return false
		if lots[0]+lots[1]+lots[2]!=goods[item]:return false
	if bill.lots.size()!=crops:return false
	return Counter.amount(goods,bill.lots,int(bill.extra))==bill.amount

static func counter_ok(data:Variant,staff:Dictionary,seed_value:int) -> bool:
	if not data is Dictionary:return false
	var last:=0
	if data:
		if not integer(data.get("count"),0) or not integer(data.get("revenue"),0):return false
		if not data.get("records") is Array or data.records.size()!=mini(Counter.KEEP,int(data.count)):return false
		var previous:=2147483648
		var total:=0
		for bill in data.records:
			if not bill_ok(bill,staff.roster,seed_value) or previous<=bill.day:return false
			previous=int(bill.day)
			if not last:last=previous
			total+=int(bill.amount)
		if total>data.revenue or (data.count<=Counter.KEEP and total!=data.revenue):return false
	var dates:={}
	for ticket in staff.get("orders",{}).values():
		if ticket.job!="packing":continue
		if ticket.day<=last or int(ticket.day) in dates or Counter.M.held_on(ticket.day) or ticket.get("repeat",false):return false
		dates[int(ticket.day)]=true
		if not integer(ticket.get("index"),0,2) or ticket.started!=ticket.has("parcel"):return false
		if not ticket.started:continue
		if not bill_ok(ticket.parcel,staff.roster,seed_value):return false
		for key in ["who","day","half","index"]:
			if ticket.get(key)!=ticket.parcel.get(key):return false
	return true

static func lesson_record(row:Variant,topic:String,students:Array,issued:bool) -> bool:
	if not row is Dictionary or not row.has_all(["teacher","pupil","day","half","seed","solved","errors","job","worked","mentored"]):return false
	if row.teacher==row.pupil or row.teacher not in students or row.pupil not in students:return false
	if not integer(row.day,1) or not integer(row.half,0,1) or not integer(row.seed,0):return false
	if not integer(row.solved,0,Classes.QUESTIONS) or not integer(row.errors,0) or not row.mentored is bool:return false
	if not integer(row.worked,0) or not row.job is String:return false
	if row.worked==0:
		if row.job!="":return false
	elif row.worked<=row.day or Classes.practical({"job":row.job})!=topic:return false
	if issued:return row.worked>0 and row.solved==Classes.QUESTIONS and integer(row.get("signed"),int(row.worked))
	return not row.has("signed")

static func open_lessons_ok(registry:Variant,staff:Dictionary) -> bool:
	if not registry is Dictionary:return false
	if registry and not registry.has_all(["projects","diplomas","notes"]):return false
	for code in ["projects","diplomas","notes"]:
		var rows_=registry.get(code,{})
		if not rows_ is Dictionary:return false
		for topic in rows_:
			if topic not in C.SKILLS or not rows_[topic] is Dictionary or rows_[topic].is_empty():return false
	var listed:={}
	var topics:={}
	var roster:Array=staff.roster
	for topic in registry.get("diplomas",{}):
		for id in registry.diplomas[topic]:
			var issued=registry.diplomas[topic][id]
			if not lesson_record(issued,topic,roster,true) or id!=issued.pupil:return false
	for topic in registry.get("notes",{}):
		if not topic in registry.diplomas or not counts(registry.notes[topic]):return false
		for id in registry.notes[topic]:
			if id not in roster or registry.notes[topic][id]<1:return false
	for topic in registry.get("projects",{}):
		var row:Dictionary=registry.projects[topic]
		if not lesson_record(row,topic,roster,false):return false
		if row.pupil in listed or row.pupil in registry.diplomas.get(topic,{}):return false
		listed[row.pupil]=true
		topics[topic]=true
	var orders:Dictionary=staff.get("orders",{})
	var slots:={}
	for key in orders:
		var record:Dictionary=orders[key]
		if record.job not in Classes.ROLES:continue
		if not record.get("peer") in roster or record.peer==record.who or record.get("target") not in C.SKILLS:return false
		if record.get("repeat",false) or record.get("granted",false):return false
		if key!=S.key(record.who,int(record.day),int(record.half)):return false
		var other:Dictionary=orders.get(S.key(record.peer,int(record.day),int(record.half)),{})
		if other.get("peer")!=record.who or other.get("target")!=record.target:return false
		if other.job not in Classes.ROLES or other.job==record.job or record.started!=other.started:return false
		if record.started and (record.burden!="轻" or record.second!=false):return false
		if record.job=="instruct":
			var slot:=S.time_slot(int(record.day),int(record.half))
			if slot in slots or record.target in topics or record.peer in listed:return false
			if record.peer in registry.get("diplomas",{}).get(record.target,{}):return false
			slots[slot]=true
			listed[record.peer]=true
			topics[record.target]=true
	return true

static func school_ok(staff:Dictionary) -> bool:
	if not staff.get("roster") is Array or not staff.get("pupils") is Dictionary or not staff.get("orders",{}) is Dictionary:return false
	var visited:={}
	for id in staff.roster:
		if not C.is_student(str(id)) or not staff.pupils.get(id) is Dictionary or visited.has(id):return false
		visited[id]=true
		var row:Dictionary=staff.pupils[id]
		if not counts(row.get("xp",{})) or not rows(row.get("diary",[])):return false
	if not visited.has_all(C.BASE_CREW):return false
	for o in staff.get("orders",{}).values():
		if not o is Dictionary or not o.has_all(["who","day","half","job","started"]):return false
		if o.who not in visited or o.job not in S.JOBS or not o.started is bool:return false
		if not integer(o.day,1) or not integer(o.half,0,1):return false
		if o.started and not o.has_all(["burden","second"]):return false
		if o.job=="construct" and not o.get("target") is String:return false
		if o.job=="seminar":
			if o.get("target") not in C.STATIONS:return false
			if o.started and (not o.get("escrow") is Dictionary or not counts(o.escrow.get("items",{}))):return false
	return true

static func sea_ok(sea:Dictionary) -> bool:
	if not integer(sea.get("seed"),0) or not sea.get("islands") is Dictionary:return false
	if not sea.get("camps",{}) is Dictionary or not sea.get("trip",{}) is Dictionary:return false
	for key in sea.islands:
		var p:Variant=sea.islands[key]
		if not p is Dictionary or not p.get("id") is String or p.id!=key or not p.get("name") is String:return false
		if not integer(p.get("shape"),0,Sea.TYPES.size()-1) or not integer(p.get("distance"),0,2):return false
		for k in ["index","seed","yield","seen","visits","repaired","cargo"]:
			if not integer(p.get(k)):return false
		for k in ["orientation","width","aspect"]:
			if not number(p.get(k)):return false
		if p.width<=0 or p.aspect<=0 or not p.get("repair") in Sea.REPAIRS or not counts(p.get("warehouse",{})):return false
	var voyage:Dictionary=sea.get("trip",{})
	if not voyage.is_empty():
		if not voyage.has_all(["target","crew","start","end","phase","at_sea","escrow","cargo","used","project","capacity","arrival","return","team"]):return false
		if not voyage.crew is Array or not voyage.team is Array or not voyage.phase in ["waiting","out","island","back"]:return false
		if not counts(voyage.cargo) or not counts(voyage.get("cargo_out",{})):return false
		for k in ["start","end","arrival","return","used","capacity"]:
			if not integer(voyage[k],0):return false
	return true

static func orchard_ok(layout:Dictionary,data:Variant,staff:Dictionary) -> bool:
	if not data is Dictionary or not data.get("trees",{}) is Dictionary:return false
	var trees:Dictionary=data.get("trees",{})
	var available:={}
	for sites:Dictionary in [layout.pieces,layout.get("stored",{})]:
		for id:String in sites:
			var kind:String=sites[id].kind
			if not kind in C.TREES:continue
			var p:Variant=trees.get(id)
			if not p is Dictionary or not p.get("crop") is String or p.crop!=C.TREES[kind]:return false
			var info:Dictionary=C.FRUIT[p.crop]
			if not integer(p.get("age"),0,info.nursery) or not integer(p.get("growth"),0,info.days):return false
			if not integer(p.get("ripe"),0,info["yield"]+1) or not integer(p.get("grade"),0,2):return false
			for key in ["placed","last","picked","drip","matured","trained","batches"]:
				if not integer(p.get(key,0),0):return false
			for key in ["fertile","pollinated","wet","eligible"]:
				if not p.get(key,false) is bool:return false
			if not p.get("source","") is String:return false
			available[id]=true
	if available.size()!=trees.size():return false
	var reserved:={}
	for order:Dictionary in staff.get("orders",{}).values():
		if order.job!="orchard":continue
		if not order.get("group") is String:return false
		if not order.started:continue
		if not order.get("tree_ops") is Dictionary or not order.get("plots") is Array:return false
		if order.plots.size()>6 or order.plots.is_empty() or not integer(order.get("incoming"),0):return false
		var inbound:=0
		for id in order.plots:
			if not id is String or id not in trees or id not in layout.pieces or id in reserved:return false
			if not order.tree_ops.get(id) in ["water","dust","harvest"]:return false
			if order.tree_ops[id]=="harvest":inbound+=int(trees[id].ripe)
			reserved[id]=true
		if order.incoming!=inbound:return false
	return true

static func preserves_ok(data:Variant) -> bool:
	if not data is Dictionary or not counts(data.get("book",{})):return false
	if not rows(data.get("line",[]),["serial","id","n","left","day","auto","payment"]):return false
	if not rows(data.get("reports",[]),["serial","id","n","at","auto"]):return false
	if data.get("line",[]).size()>Press.LIMIT or data.get("reports",[]).size()>32:return false
	var standing:Variant=data.get("tolerance",{})
	if not standing is Dictionary:return false
	if not standing.is_empty():
		if not standing.get("id") is String or not standing.id in Press.BATCHES:return false
		if not integer(standing.get("keep"),0,9) or int(standing.keep)%3!=0 or not standing.get("note","") is String:return false
		if not integer(standing.get("day",0),0) or not standing.get("ok",false) is bool:return false
	var serials:={}
	for row:Dictionary in data.get("reports",[])+data.get("line",[]):
		if not row.id is String or row.id not in Press.BATCHES or not row.auto is bool:return false
		if not integer(row.serial,1) or serials.has(row.serial) or not integer(row.n,2,3):return false
		serials[row.serial]=true
	for row:Dictionary in data.get("reports",[]):
		if not integer(row.at,0):return false
	for row:Dictionary in data.get("line",[]):
		var rule:Dictionary=Press.BATCHES[row.id]
		if not number(row.left) or row.left<=0. or row.left>rule.minutes or not integer(row.day,1):return false
		var receipt:Variant=row.payment
		if not receipt is Dictionary or not integer(receipt.get("cash"),0,0):return false
		if not counts(receipt.get("items")) or receipt.items.size()!=1 or receipt.items.get("wood",0)!=1:return false
		if not counts(receipt.get("reserved")) or receipt.reserved.size()!=1 or not integer(receipt.reserved.get(rule.crop),0,0):return false
		if not receipt.get("crops") is Dictionary or receipt.crops.size()!=1:return false
		var fruit:Variant=receipt.crops.get(rule.crop)
		if not fruit is Array or fruit.size()!=3:return false
		for v in fruit:
			if not integer(v,0,3):return false
		if int(fruit[0]+fruit[1]+fruit[2])!=3:return false
		if row.n!=int(2+int(fruit[1]+2*fruit[2]>=4)):return false
	return true

static func market_ok(data:Variant) -> bool:
	if not data is Dictionary or not data.get("stalls",{}) is Dictionary:return false
	for k in ["date","opening_rep","profit","serial","attended","last_closed","reputation","sold","success"]:
		if not integer(data.get(k,0),0):return false
	if not integer(data.get("last_slot",-1),-1,4):return false
	if not rows(data.get("history",[]),["day","income","sold","sales","left","joy","receipts"]):return false
	if data.get("history",[]).size()>24:return false
	for report:Dictionary in data.get("history",[]):
		for key in ["day","income","sold","sales","left","joy","rep"]:
			if not integer(report.get(key),0):return false
		if not market_tickets(report.receipts):return false
	if not market_tickets(data.get("receipts",[])):return false
	var lots:Dictionary=data.get("stalls",{})
	if lots and (not Exchange.held_on(int(data.get("date",0))) or data.date<=data.get("last_closed",0)):return false
	for index in lots:
		var lot:Variant=lots[index]
		if index not in ["0","1","2","3"] or not lot is Dictionary:return false
		if not lot.get("id") is String or not Exchange.food(lot.id) and lot.id not in Exchange.VALUE:return false
		if not integer(lot.get("tier"),0,2) or not integer(lot.get("grade"),0,2 if Exchange.food(lot.id) else 0):return false
		if not integer(lot.get("n"),1,Exchange.STOCK_MAX):return false
	return true

static func market_tickets(data:Variant) -> bool:
	if not rows(data,["at","code","who","message","day","ok","serial","served"]) or data.size()>5:return false
	var previous:=-1
	for row:Dictionary in data:
		if not integer(row.code,0,4) or row.code<=previous or not integer(row.at) or row.at!=Exchange.BELLS[int(row.code)]:return false
		if not integer(row.day,1) or not integer(row.serial,1) or not row.message is String:return false
		previous=int(row.code)
		if not row.who is String or row.who!="" and not C.is_student(row.who):return false
		if not row.ok is bool or not row.served is bool:return false
		if row.ok:
			if not row.get("id") is String or not Exchange.food(row.id) and row.id not in Exchange.VALUE:return false
			if not integer(row.get("slot"),0,3) or not integer(row.get("n"),1,8):return false
			if not integer(row.get("grade"),0,2) or not integer(row.get("tier"),0,2):return false
			if not row.get("match") is bool or not integer(row.get("amount"),0):return false
	return true

static func gacha_ok(data:Variant) -> bool:
	if not data is Dictionary:return false
	if data.is_empty():return true
	for k in ["pyroxene","eligma","spark","pity_3star","total_pulls"]:
		if not integer(data.get(k,0),0):return false
	if data.has("owned"):
		if not data.owned is Dictionary:return false
		for raw_id in data.owned:
			if not C.is_student(str(raw_id)) or not integer(data.owned[raw_id],1):return false
	if data.has("history") and not data.history is Array:return false
	return true
