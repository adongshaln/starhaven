extends RefCounted

## The story is a record of settled facts. Side stories never enter the
## automatic queue. They can be opened later, including after the first week.
const Text=preload("res://scripts/settlement/story/WeekText.gd")
const UI=Text.UI
const MAIN_ORDER:=["ST01","ST02","ST03","week/camp","week/room","week/rest","week/seven"]
const SIDE_DAYS:={"SIDE_ARISU":1,"SIDE_HINA":2,"SIDE_AKO":3,"SIDE_HOSHINO":4,"SIDE_TEAM":5,"SIDE_FLOWER":6}
const ECHO:={"MEAL":["ST01","hoshino"],"SEVEN":["week/rest","hina_dress"]}

static func channel(record:Dictionary) -> String:
	var key:String=record.key
	if record.id=="week_main" or key in MAIN_ORDER or key in ["ST04","ST05","ST07","ST08","ST09","ST10","ST11","ST12"] or key.begins_with("ST06/"):return "main"
	if key.begins_with("side/") or record.id in ["week_side","moment","outing","ST13","S01","S02"]:return "side"
	return "other"

static func _actor(ids:Array,who:String) -> void:
	if who!="narrator" and who not in ids:ids.append(who)

static func _put(t,key:String,variant:String) -> void:
	var book=t.book
	if book.has(key):return
	var words:Dictionary=Text.SCENES[variant]
	var actors:Array=[]
	var pages:Array=[]
	for line:Array in words.lines:
		_actor(actors,line[0])
		pages.append(book._line(line[0],line[1]))
	var options:Array=[]
	var replies:Array=[]
	for choice:Array in words.choices:
		var id:=variant.to_lower()+"_"+str(options.size())
		options.append({"id":id,"label":choice[0],"memory_tag":"week/"+id})
		_actor(actors,choice[1])
		replies.append(book._line(choice[1],choice[2],"","react"))
	pages.append(book._choice(options,words.prompt,replies))
	_actor(actors,words.end[0])
	pages.append(book._line(words.end[0],words.end[1],"","greet"))
	if variant in ECHO:_actor(actors,ECHO[variant][1])
	var side:=key.begins_with("side/")
	var props:={"week":variant,"title":words.title,"cast":actors,"journal_only":true,"at":int(t.minute),"weather":t.weather}
	if variant in ["ROOM_ALL","ROOM_SOME"]:
		var plan:Dictionary=t.city.plan(t)
		for home:Dictionary in plan.homes.values():
			if not home.people.is_empty() and home.kind in ["dorm","apartments","cottage"]:
				props.residence=home.kind
				break
	# Use the same stable keys that previous saves and milestones know.
	var event_id:=key if key in ["ST02","ST03"] else ("week_side" if side else "week_main")
	book.log_scene(event_id,t.day,pages,words.recap,key,props)

## Resolve a callback on first reading, then save it along with the other
## pages. Opening a replay must not reinterpret the player's earlier answer.
static func prepare(book,record:Dictionary) -> void:
	var code:String=record.props.get("week","")
	if code not in ECHO or record.props.has("echo") or record.completed:return
	var source:Dictionary=book.get_entry(ECHO[code][0])
	var selected:String=source.get("choice","")
	var field:="echoSkip"
	if selected!="":
		for beat:Dictionary in source.pages:
			for i in beat.get("choices",[]).size():
				if i<2 and beat.choices[i].id==selected:field="echo"+str(i)
	record.props.echo=field
	record.pages.push_front(book._line(ECHO[code][1],Text.SCENES[code][field]))

static func offered(t,payment:int) -> void:
	if t.book.has("ST02"):return
	var code:="OFFER_READY" if t.points>=30 else "OFFER_LOW"
	if t.flags.has("term") or t.flags.has("legacy") or not t.book.has("ST01"):
		t.book.note("ST02",t.day,Text.SCENES[code].title,Text.SCENES[code].recap)
	else:_put(t,"ST02",code)
	t.book.get_entry("ST02").props.payment=payment

static func meal(t) -> void:
	if t.flags.has("term") or t.flags.has("legacy") or not t.book.has("ST01"):
		t.book.note("ST03",t.day,Text.SCENES.MEAL.title,Text.SCENES.MEAL.recap)
	else:_put(t,"ST03","MEAL")

static func housing(t) -> void:
	if t.book.has("week/room"):return
	var p:Dictionary=t.city.plan(t)
	if p.housed>0:
		_put(t,"week/room","ROOM_ALL" if p.housed>=p.total else "ROOM_SOME")
	elif t.day>=3 and t.minute>=1080 and p.camp>0:
		_put(t,"week/camp","CAMP")

static func during_week(t) -> bool:
	return t.day<=7 and not t.flags.has("term") and not t.flags.has("legacy") and t.book.has("ST01")

static func settle(t) -> void:
	# A trip or a mining visit can span the evening of day seven.
	if t.flags.has("week_return") and t.eligible_teacher()=="":
		t.flags.erase("week_return")
		_put(t,"week/seven","SEVEN")
	# A sunny week never locks out the one weather-specific story.
	if t.flags.has("week_rain") and t.weather=="rainy" and t.minute>=1080 and t.eligible_teacher()=="":
		_put(t,"side/SIDE_RAIN","SIDE_RAIN")
		t.flags.erase("week_rain")
	if not during_week(t) or t.minute<360:return
	if t.day==7 and t.minute>=1080 and not t.book.has("side/SIDE_RAIN"):t.flags.week_rain=7
	if t.eligible_teacher()!="":
		if t.day==7 and t.minute>=1080 and not t.book.has("week/seven"):
			t.flags.week_return=7
		return
	housing(t)
	if t.day>=3 and (t.active("well") or t.day>=5):
		_put(t,"week/rest","WELL" if t.active("well") else "REST")
	if t.day==7 and t.minute>=1080:
		_put(t,"week/seven","SEVEN")
	for variant:String in SIDE_DAYS:
		if t.day>=SIDE_DAYS[variant] and (variant!="SIDE_ARISU" or t.harvests>0):
			_put(t,"side/"+variant,variant)
	if t.weather=="rainy" and t.minute>=1080:
		_put(t,"side/SIDE_RAIN","SIDE_RAIN")
		t.flags.erase("week_rain")
