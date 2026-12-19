extends RefCounted
## Several island contracts may share one real boat. Resolve older due dates
## first. A skipped port can never reserve the boat, the pilot or the cargo.
const C=preload("res://scripts/settlement/Charter.gd")
const INTERVALS:=[2,3,4,7]
var lines:Dictionary={}
var records:Array=[]
var departures:Dictionary={}
var last_day:=0
var first:=""

func intervals(t) -> Array:
	return [1,2,3,4,7] if "service" in t.tasks.council.stamps else INTERVALS

func primary() -> Dictionary:
	return lines.get(first,{})

func legacy(value:Dictionary) -> void:
	lines.clear()
	first=""
	if not value.has_all(["who","isle","next"]):return
	first=str(value.isle)
	lines[first]=value

func schedule(t,id:String,who:String,threshold:int,priority:String,period:int) -> Dictionary:
	if not t.sea.depot(id) or not t.active("hub"):return C.fail("需要分岛仓与本岛集货站")
	if not t.active("pier"):return C.fail("旧码头还没有投入使用。")
	if who not in t.staff.roster or not t.staff.pupils[who].pilot:return C.fail("请选有领航证的同学。")
	if threshold<1 or threshold>t.sea.freight_limit(t,id) or priority not in ["crops","materials"] or period not in intervals(t):
		return C.fail("请核对起运件数、间隔和装船顺序。")
	if id not in lines and not lines.is_empty() and not "7" in t.tasks.milestones:
		return C.fail("完成「第二个家」后，才能同时保留多条航线。")
	var old_day:=int(lines.get(id,{}).get("next",t.day+1))
	var row:={"who":who,"isle":id,"next":maxi(t.day+1,old_day),"minimum":threshold,
		"priority":priority,"period":period,"last":int(lines.get(id,{}).get("last",0))}
	var partner:String=lines.get(id,{}).get("reserve","")
	if partner!="" and partner!=who:row.reserve=partner
	lines[id]=row
	first=id
	return t.done("shipping",t.sea.location(id).name+" · "+C.date(row.next)+" 清晨检查库存。")

func standby(t,id:String,who:String) -> Dictionary:
	if not id in lines:return C.fail("先设定主领航员和补给间隔。")
	var row:Dictionary=lines[id]
	if who==row.who:return C.fail("主领航员和候补需要由不同同学担任。")
	if who=="":
		row.erase("reserve")
		return t.done("shipping","撤下候补，已在途的班次不受影响。")
	if who not in t.staff.roster or not t.staff.pupils[who].pilot:return C.fail("候补也需要领航证。")
	row.reserve=who
	return t.done("shipping",C.name_of(who)+"将为"+t.sea.location(id).name+"候补。主领航员有空就照常值班。")

func stop(t,id:String) -> Dictionary:
	if not id in lines:return C.fail("这条线已经撤下。")
	lines.erase(id)
	if first==id:first=lines.keys().front() if not lines.is_empty() else ""
	return t.done("shipping","撤下后续补给，在途船货照常返港。")

func pending() -> Array:
	var due:=lines.values()
	due.sort_custom(func(a,b):
		if a.next!=b.next:return a.next<b.next
		if a.get("last",0)!=b.get("last",0):return a.get("last",0)<b.get("last",0)
		return a.isle<b.isle)
	return due

func _log(t,row:Dictionary,message:String,successful:bool,actor:="") -> void:
	var receipt:={"day":t.day,"id":row.isle,"who":row.who if actor=="" else actor,"msg":message,"ok":successful}
	records.push_front(receipt)
	if records.size()>72:records.pop_back()
	row.status=message
	row.checked=t.day
	row.ready=successful

func _reason(t,row:Dictionary) -> String:
	var blocked:=_closed(t,row)
	return blocked if blocked!="" else _unavailable(t,row.who)

func _closed(t,row:Dictionary) -> String:
	if not t.sea.depot(row.isle):return "分岛仓暂停集货"
	if not t.active("hub") or not t.active("pier"):return "本岛集货站或码头暂时停用"
	if not t.staff.strike.is_empty():return "停工期间暂停轮航"
	if t.weather=="wind" and t.sea.location(row.isle).distance>0:return "长风，等下一班再出发"
	if row.get("minimum",1)>t.sea.freight_limit(t,row.isle):return "目前舱位少于起运量"
	return ""

func _unavailable(t,id:String) -> String:
	if not id in t.staff.roster or not t.staff.pupils[id].pilot:return "领航证无效"
	if t.city.health.is_sick(id):return "正在病假休养"
	if t.staff.pupils[id].stop or t.staff.pupils[id].warn or id in t.staff.requests:
		return "领航员正在休整或申请换班"
	for h in 2:
		var task:Dictionary=t.staff.entry(id,t.day,h)
		if not task.is_empty():return "已有班表或休息安排"
	var state:Vector3i=t.staff.state_of(t.resident(id))
	var projected:Vector3i=state+2*t.staff.impact("普")
	if projected.x<8 or projected.y<=32 or projected.z>=74:return "连续航行过累，保留休息日"
	return ""

func dispatch(t) -> void:
	if t.day==last_day or lines.is_empty():return
	last_day=t.day
	var incidents:=[]
	for row:Dictionary in pending():
		if row.next>t.day:break
		if not t.sea.trip.is_empty():
			# Keep its original due date so it goes before newer requests.
			_log(t,row,"船已有预约，明晨优先复查",false)
			continue
		var captain:String=row.who
		var issue:=_closed(t,row)
		if issue=="":
			issue=_unavailable(t,captain)
			if issue!="" and row.get("reserve","")!="":
				var spare:=_unavailable(t,row.reserve)
				if spare=="":
					captain=row.reserve
					issue=""
				else:issue+="，候补"+C.name_of(row.reserve)+"也无法接班"
		if issue=="":
			var result:Dictionary=t.sea.book_route(t,row.isle,[captain],t.day,"",true)
			if not result.ok:issue=result.message
		row.next=t.day+int(row.get("period",2))
		if issue!="":
			_log(t,row,issue,false)
			incidents.append(t.sea.location(row.isle).name+" · "+issue)
			continue
		row.last=t.day
		departures[row.isle]=t.day
		var duty:="候补接班" if captain!=row.who else "已登记两班"
		_log(t,row,C.name_of(captain)+duty+"，8 时发船。",true,captain)
	if incidents:
		t.issue("补给线 · "+incidents[0]+(" 等 %d 项，详见轮航记录。"%incidents.size() if incidents.size()>1 else ""))

func save() -> Dictionary:
	return {"lines":lines.duplicate(true),"first":first,"records":records.duplicate(true),
		"departures":departures.duplicate(),"last_day":last_day}

func restore(data:Dictionary,classic:Dictionary,islands:Dictionary) -> void:
	lines.clear()
	records.clear()
	departures.clear()
	first=""
	# The optional route table supersedes the former single-line contract.
	# Validate individual entries so that an old partial table cannot lose
	# a healthy port or claim an unavailable pupil.
	var raw:Dictionary={}
	if data.get("lines") is Dictionary:raw=data.lines
	elif classic.get("isle") is String:raw[classic.isle]=classic
	for id in raw:
		if not id is String or not islands.has(id):continue
		var row:Variant=raw[id]
		if not row is Dictionary or not row.get("isle") is String or row.isle!=id:continue
		if not row.get("who") is String or not C.is_student(row.who):continue
		var interval:=C.clean_int(row.get("period"),2)
		if interval!=1 and interval not in INTERVALS:continue
		var line:={"isle":id,"who":row.who,"next":maxi(1,C.clean_int(row.get("next"),1)),
			"minimum":maxi(1,C.clean_int(row.get("minimum"),1,120)),"period":interval,
			"last":C.clean_int(row.get("last")),"priority":"materials" if str(row.get("priority",""))=="materials" else "crops"}
		if row.get("reserve") is String and row.reserve!=row.who and C.is_student(row.reserve):
			line.reserve=row.reserve
		if row.get("status") is String:
			line.status=row.status.left(160)
			line.checked=maxi(1,C.clean_int(row.get("checked"),1))
			line.ready=row.get("ready") is bool and row.ready
		lines[id]=line
	first=str(data.get("first",""))
	if first not in lines:first="" if lines.is_empty() else lines.keys().front()
	if data.get("records") is Array:
		for rec in data.records:
			if records.size()>=72:break
			if not rec is Dictionary or not rec.get("id") is String or rec.id not in islands:continue
			if not rec.get("who") is String or not C.is_student(rec.who) or not rec.get("msg") is String:continue
			records.append({"id":rec.id,"who":rec.who,"msg":rec.msg.left(160),"day":maxi(1,C.clean_int(rec.get("day"))),"ok":rec.get("ok") is bool and rec.ok})
	if data.get("departures") is Dictionary:
		for key in data.departures:
			if key is String and key in islands:departures[key]=C.clean_int(data.departures[key])
	last_day=C.clean_int(data.get("last_day"))
