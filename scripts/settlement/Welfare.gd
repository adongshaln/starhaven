extends RefCounted

## Human-readable causes come from settled time, not a scheduled assignment.
## Entries and strike snapshots remain independent from the active timetable.
const C=preload("res://scripts/settlement/Charter.gd")
const CLASSES:={"重":"重体力","普":"普通班","轻":"轻负荷","休":"休息","急":"应急"}
const WINDOW:=2880.
const KEEP:=24

static func recent(now:float,mark:float) -> bool:
	# Negative values represent never, including the first two days.
	return mark>=0. and now>=mark and now-mark<=WINDOW

static func under_load(c,id:String) -> bool:
	var p:Dictionary=c.staff.pupils[id]
	var at:float=c.total_time()
	return recent(at,p.last_heavy) or recent(at,p.last_double) or recent(at,p.last_overtime)

static func at_sea(c,id:String) -> bool:
	var sailing:Dictionary=c.sea.trip
	return sailing.get("at_sea",false) and id in sailing.get("crew",[])

static func record(c,id:String,action:String,title:String,before:Vector3i,notes:Dictionary={}) -> Dictionary:
	var p:Dictionary=c.staff.pupils[id]
	var current:Vector3i=c.staff.state_of(c.resident(id))
	var event:={"day":c.day,"minute":roundi(c.minute),"at":roundi(c.total_time()),"key":action,
		"caption":title,"energy":current.x,"mood":current.y,"stress":current.z,
		"de":current.x-before.x,"dm":current.y-before.y,"ds":current.z-before.z}
	event.merge(notes)
	p.diary.append(event)
	if p.diary.size()>KEEP:p.diary.pop_front()
	return event

static func evidence(c,id:String) -> Array:
	var out:=[]
	var p:Dictionary=c.staff.pupils[id]
	var total:float=c.total_time()
	for event:Dictionary in p.diary:
		if recent(total,event.at):out.append(event)
	return out

static func concerns(c,id:String) -> Array:
	var events:=evidence(c,id)
	var result:=[]
	var streak:=[]
	var missed:=[]
	var repeated:={}
	var efforts:=[]
	var heavy:=[]
	var work:={}
	var health=c.city.health
	# These are live health facts, not shift records. Keep them ahead of the
	# older workload evidence so the first suggested next step is actionable.
	if health.is_sick(id):
		result.append({"reason":"正在病假休养，还剩 %d 个出勤日。"%health.sick_days(id),
			"action":"先只排休息班、按时吃饭；等病假归零再安排轻活。",
			"key":"sick","at":c.total_time(),"days":health.sick_days(id)})
	if health.debt_of(id)>=2:
		var sleep_report:Dictionary=health.report(id)
		var cause:String=""
		for row:Variant in sleep_report.get("causes",[]):
			if row is Dictionary and str(row.get("key",""))!="debt":
				cause=str(row.get("key",""))
				break
		var sleep_reason:="昨夜睡眠债到 %d，今晨需要先把睡眠补回来。"%health.debt_of(id)
		if int(sleep_report.get("mood_penalty",0))<0:
			sleep_reason+="心情另减 3，只结算一次。"
		result.append({"reason":sleep_reason,
			"action":"今天先排休息或轻活；今晚换到安静、暖和的正式床位，睡眠债降到 1 以下再排重活。",
			"key":"bad_sleep","at":c.total_time(),"debt":health.debt_of(id),"cause":cause})
	for event:Dictionary in events:
		match event.key:
			"hungry":missed.append(event)
			"overtime":efforts.append(event)
			"shift":
				if event.job=="rest":continue
				work[event.day]=int(work.get(event.day,0))+1
				if event.get("load","")=="重":
					heavy.append(event)
					repeated[event.job]=int(repeated.get(event.job,0))+1
				if event.get("second",false):streak.append(event)
	if not missed.is_empty():
		var last:Dictionary=missed.back()
		result.append({"reason":C.date(last.day)+"收工后没领到晚餐。","action":"在食堂留下餐份，恢复期间由营地供餐。","key":"supper","at":last.at})
	if not streak.is_empty():
		var recent_pair:Dictionary=streak.back()
		result.append({"reason":C.date(recent_pair.day)+"上下午都是重活，下午还要"+c.staff.job_name(recent_pair.job)+"。","action":"重活拆开排，给午后留一个空班。","key":"double","at":recent_pair.at})
	elif not heavy.is_empty():
		var example:Dictionary=heavy.back()
		var name:String=c.staff.job_name(example.job)
		var reason:="最近两天有 %d 班重活，刚做过%s。"%[heavy.size(),name]
		if repeated[example.job]>1:reason="两天里有 %d 班都在%s。"%[repeated[example.job],name]
		result.append({"reason":reason,"action":"换一位有空的同学接力，暂时不排重活。","key":"heavy","at":example.at})
	if not efforts.is_empty():result.append({"reason":"晚饭前又留下帮了一班。","action":"这周留下傍晚的空闲，不再安排轮值。","key":"extra","at":efforts.back().at})
	for d in work:
		if work[d]==2:
			result.append({"reason":C.date(d)+"两班都到岗，没有休息的空档。","action":"先空出一班，等休息后再看状态。","key":"full","at":(int(d)-1)*1440+1080})
			break
	if result.is_empty():
		var r=c.resident(id)
		var title:="心情低到 %d，想安静休息一会儿。"%roundi(r.mood) if r.mood<=40 else "压力到了 %d，想换一项轻松的工作。"%roundi(r.stress)
		result.append({"reason":title,"action":"安排真正的休息，或问问她今天的打算。","key":"quiet","at":c.total_time()})
	return result.slice(0,2)

static func collective(c,people:Array) -> Array:
	var issues:=[]
	var seen:={}
	for who:String in people:
		for row:Dictionary in concerns(c,who):
			if seen.has(row.key):continue
			row.who=who
			seen[row.key]=true
			issues.append(row)
			break
		if issues.size()>=2:break
	return issues

static func needs(c,id:String) -> PackedStringArray:
	var p:Dictionary=c.staff.pupils[id]
	var r=c.resident(id)
	var list:=PackedStringArray()
	var health=c.city.health
	if health.is_sick(id):
		list.append("病假还剩 %d 日，先只排休息班"%health.sick_days(id))
		return list
	var minimum:=1 if c.staff.strike.is_empty() else 2
	if p.pause<minimum:list.append("再休 %d 班"%(minimum-int(p.pause)))
	if r.energy<50:list.append("精力还差 %d"%ceili(50-r.energy))
	if r.mood<45:list.append("心情还差 %d"%ceili(45-r.mood))
	if r.stress>55:list.append("压力需降 %d"%ceili(r.stress-55))
	if at_sea(c,id):list.append("等待到港")
	return list

static func skill_for(order:Dictionary,staff) -> String:
	if order.job in staff.LEARNING.ROLES:return order.target
	if order.job=="seminar" and order.get("target") in C.STATIONS:return preload("res://scripts/settlement/Districts.gd").COURSES[order.target].skill
	if order.job=="fieldwork" and order.get("operation","")=="water":return "水利"
	return staff.JOBS[order.job][1]

static func scale(impact:Vector3i,portion:float) -> Vector3i:
	if portion>=1.:return impact
	return Vector3i((Vector3(impact)*clampf(portion,.0,1.)).round())
