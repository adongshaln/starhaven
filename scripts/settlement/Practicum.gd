extends RefCounted
## The two permanent student projects share the actual roster, clock and
## relation graph. Completion comes from successful shifts, never bookings.
const C=preload("res://scripts/settlement/Charter.gd")
const S=preload("res://scripts/settlement/School.gd")
const PAIRS:={
	"timber":["河堤备料","wood","stone","各备一份建材，供工程组修屋和铺路。"],
	"nursery":["苗圃接力","sow","water","同一田区一人播种，一人给已有苗床浇水。需两组可作业的田。"],
	"garden":["田边笔记","care","water","同一田区护理和浇水，各要有可照管的幼苗。"],
	"smelting":["矿车到炉边","copper","smelt_c","一人去浅矿，一人用仓里现有的铜矿和煤开炉。"],
	"bakery":["清早的面包房","flour","bread","同时开磨和点炉。开班前仓里要有麦子和面粉。"],
	"forge":["深层矿班","iron","smelt_i","一人采铁，一人用已有的炉料炼钢。"],
	"kitchen":["后厨的两张桌","chef","flour","一人煮麦粥，一人磨粉。要备够两人份的原料。"],
	"harbour":["码头实习","chart","pilot","已达到航务 2 级的同学实习，另一人学习航务。"],
	"training":["农机带教","tutor","lesson","指导员和新同学一起上课，额外获得 1 点机械经验。"]
}
var drivers:Dictionary={}
var instructor:=""
var duets:Dictionary={}
var visits:Dictionary={}

static func key(a:String,b:String) -> String:
	return a+"/"+b if a<b else b+"/"+a

static func points(t,a:String,b:String) -> int:
	return floori(t.engine.rel_graph.get_affinity(a,b))

func register(t,id:String) -> void:
	if not drivers.has(id):
		drivers[id]={"applied":t.day,"attempts":0,"passed":0,"result":0,"first":{},"turns":0,"rows":0,"guided":0,"last":0}

func grade(t,id:String,passed:bool,score:int) -> void:
	register(t,id)
	var row:Dictionary=drivers[id]
	row.attempts+=1
	row.result=score
	if passed and row.passed==0:row.passed=t.day

func record_drive(t,order:Dictionary,rows:int,amount:int) -> void:
	var id:String=order.who
	if rows<=0 or not order.job in S.MACHINES or not t.staff.pupils[id].cert:return
	register(t,id)
	var row:Dictionary=drivers[id]
	row.turns+=1
	row.rows+=rows
	if not row.first.is_empty():return
	row.first={"day":t.day,"half":order.half,"group":order.group,"job":order.job,"rows":rows,
		"crop":order.get("first_crop",order.get("seed","wheat")),"amount":amount,"season":C.season(t.day),"weather":t.weather}
	if row.passed==0:row.passed=t.day
	var caption:="%s第一次独立驾驶，完成了 %d 畦%s。现在可以提名她担任农机指导员，也可以去学园留影。"%[C.name_of(id),rows,S.job_name(order.job)]
	t.book.note("S01/"+id,t.day,C.name_of(id)+" · 驾驶实习",caption)
	t.ledger.affairs.append(caption)
	t.notify("实习完成 · "+C.name_of(id)+"可以带农机课了")

func qualified(t,id:String) -> bool:
	return id in t.staff.roster and t.staff.pupils[id].cert and not drivers.get(id,{}).get("first",{}).is_empty()

func appoint(t,id:String) -> Dictionary:
	if t.eligible_teacher()!="":return C.fail(t.eligible_teacher())
	if id!="" and not qualified(t,id):return C.fail("取得本人的驾驶证并独立完成一次机耕后，才能担任指导员。")
	if id==instructor:return C.fail("当前已经是这份安排")
	if instructor!="":
		for order:Dictionary in t.staff.orders.values():
			if order.who==instructor and order.job=="tutor":return C.fail("指导员还有带教班，请等她下课或先调整班表。")
	instructor=id
	return t.done("academy",C.name_of(id)+"接过了农机课的点名册。" if id!="" else "指导员已经卸任。")

func can_teach(t,id:String,order:Dictionary) -> String:
	if instructor!=id or not qualified(t,id):return "请先提名已独立机耕过的同学负责带教。"
	if not t.active("shed"):return "先建好农机棚"
	var pupil:String=order.get("pupil","")
	if pupil==id or pupil not in t.staff.roster or t.staff.pupils[pupil].cert:return "选择一位尚未持证的学员。"
	if int(drivers[id].last)==int(order.day):return "指导员一天只带一班。"
	for other in t.staff.orders.values():
		if other.job=="tutor" and other.who==id and other.day==order.day and other.half!=order.half:return "当天已排过带教课。"
	return ""

func break_issue(t,a:String,b:String) -> String:
	if a==b or a not in t.staff.roster or b not in t.staff.roster:return "选两位在册的同学"
	if t.minute>=1260:return "已经到休息时间，明天再约吧。"
	for id in [a,b]:
		var problem:String=t._free_interval(id,20)
		if problem!="":return C.name_of(id)+" · "+problem
		if t.staff.pupils[id].stop or not t.staff.strike.is_empty():return "等大家休息好了再来。"
		if visits.get(id,0)==t.day:return C.name_of(id)+"今天已经参加过茶歇了。"
	return ""

func take_break(t,a:String,b:String) -> Dictionary:
	var err:=break_issue(t,a,b)
	if err!="":return C.fail(err)
	t.engine.jump_to_hour((t.minute+20.)/60.)
	var before:=points(t,a,b)
	t.engine.rel_graph.adjust_affinity(a,b,3.0+2.*int(t.amenity("tea_corner")),"同桌茶歇",t.day)
	for id in [a,b]:
		visits[id]=t.day
		t.tasks.news.credit(t,"break",id)
		var r=t.resident(id)
		var state:=S.state_of(r)
		r.mood=minf(100.,r.mood+2.)
		r.stress=maxf(0.,r.stress-2.)
		S.Care.record(t,id,"break","同桌茶歇",state)
		t.remember(id,"和"+C.name_of(b if id==a else a)+"一起歇了二十分钟。")
	return t.done("break","搭档关系 +%d　·　一起歇了二十分钟"%(points(t,a,b)-before))

func _duet(a:String,b:String) -> Dictionary:
	var tag:=key(a,b)
	if not duets.has(tag):
		duets[tag]={"a":a,"b":b,"first":0,"last":0,"times":0,"pairs":{},"unlocked":0,"kinds":{}}
	return duets[tag]

static func match_kind(a:Dictionary,b:Dictionary) -> String:
	for code:String in PAIRS:
		var plan:Array=PAIRS[code]
		if not ((a.job==plan[1] and b.job==plan[2]) or (a.job==plan[2] and b.job==plan[1])):continue
		if code in ["nursery","garden"] and a.get("group","")!=b.get("group",""):continue
		if code=="training":
			var guide:Dictionary=a if a.job=="tutor" else b
			if guide.get("pupil","")!=(b.who if a.job=="tutor" else a.who):continue
		return code
	return ""

func _record(t,a:Dictionary,b:Dictionary,code:String,half:int) -> void:
	var record:=_duet(a.who,b.who)
	var names:=C.name_of(a.who)+"和"+C.name_of(b.who)
	var tag:=key(a.who,b.who)
	if record.first==0:record.first=t.day
	record.times+=1
	if record.last!=t.day:
		t.partner(a.who,b.who)
		t.engine.rel_graph.adjust_affinity(a.who,b.who,2.,PAIRS[code][0],t.day)
		record.last=t.day
	record.kinds[code]=t.day
	if code=="training":
		var teacher:Dictionary=a if a.job=="tutor" else b
		_credit(t,teacher)
	if points(t,a.who,b.who)<60 or record.pairs.has(code):return
	record.pairs[code]={"day":t.day,"half":half,"a":a.who,"b":b.who,"first":a.job,"second":b.job}
	if record.unlocked>0 or record.pairs.size()<2:return
	record.unlocked=t.day
	var receipt:=names+"完成两种不同的合作，今后可以把两人的合班直接填进空班表。"
	t.book.note("S02/"+tag,t.day,"搭档 · "+names,receipt)
	t.ledger.affairs.append(receipt)
	t.notify("搭档排班开放 · "+names)

func _credit(t,teacher:Dictionary) -> void:
	var id:String=teacher.who
	var pupil:String=teacher.pupil
	var row:Dictionary=drivers[id]
	if row.last==t.day or t.affinity_gains.has("teacher/"+id) or t.affinity_gains.has("pupil/"+pupil):return
	row.guided+=1
	row.last=t.day
	t.staff.learn(t,pupil,"机械",1,false)
	t.staff.pupils[id].mentored+=1
	t.staff.pupils[pupil].study_days+=1
	t.affinity_gains["teacher/"+id]=1
	t.affinity_gains["pupil/"+pupil]=1
	var caption:=C.name_of(id)+"带"+C.name_of(pupil)+"看懂了农机课的田块图，机械经验额外 +1。"
	t.ledger.affairs.append(caption)
	t.remember(pupil,caption)

func finish(t,actions:Array,half:int) -> void:
	# A person can only be half of one collaboration at a time. Reserved
	# duos take precedence. The same successful job cannot be paired twice.
	var used:={}
	for explicit in [true,false]:
		for a:Dictionary in actions:
			if a.who in used:continue
			var friend:String=a.get("peer","")
			if explicit and friend=="":continue
			for b:Dictionary in actions:
				if a==b or b.who in used:continue
				if explicit and (friend!=b.who or b.get("peer","")!=a.who):continue
				if not explicit and (friend!="" or b.get("peer","")!=""):continue
				var code:=match_kind(a,b)
				if code=="":continue
				if explicit and not code==a.get("pair_kind",""):continue
				_record(t,a,b,code,half)
				used[a.who]=true
				used[b.who]=true
				break

func unlocked(a:String,b:String) -> bool:
	return int(duets.get(key(a,b),{}).get("unlocked",0))>0

func plan(t,a:String,b:String,kind:String,day:int,half:int,group:="garden",commit:=false) -> Dictionary:
	if a==b or not a in t.staff.roster or not b in t.staff.roster:return C.fail("请选择两位在册同学。")
	if not kind in PAIRS:return C.fail("还没有这份合班方案")
	if kind!="training" and not unlocked(a,b):return C.fail("搭档关系达到 60 后，完成两种不同配合就能同时排班。")
	if not t.staff.entry(a,day,half).is_empty() or not t.staff.entry(b,day,half).is_empty():
		return C.fail("需要两人同一时段都没有安排，已经答应的休息也会保留。")
	var occupied:Array=t.staff.workers_in(day)
	for id in [a,b]:
		if id not in occupied:occupied.append(id)
		if id in t.staff.requests:return C.fail(C.name_of(id)+"有一条换班请求，请先听听她的想法。")
	if occupied.size()>t.staff_limit():return C.fail("当天出勤人数已满，先扩建宿舍。")
	var drafts:=[]
	for i in 2:
		var who:String=[a,b][i]
		var job:String=PAIRS[kind][1+i]
		var opts:={"job":job}
		if job in S.FARM_JOBS:opts.group=group;opts.crop=t.farm.selected
		if job=="tutor":opts.pupil=b
		if job=="chef":opts.recipe="porridge"
		if job in ["smelt_c","smelt_i","flour","bread","chef"]:opts.count=1
		var review:Dictionary=t.staff.review(t,who,day,half,opts,false)
		if not review.ok:return C.fail(C.name_of(who)+" · "+review.message)
		var o:Dictionary=review.order
		var prediction:Dictionary=t.staff.projection(t,who,day,half,o)
		if prediction.note!="" or prediction.after.z>=80 or prediction.after.y<=25 or prediction.after.x<5:
			return C.fail(C.name_of(who)+" · "+(prediction.note if prediction.note!="" else "这班太累了，暂时留空。"))
		o.peer=b if i==0 else a
		o.pair_kind=kind
		drafts.append(o)
	if not commit:return {"ok":true,"drafts":drafts,"message":""}
	for draft:Dictionary in drafts:t.staff.orders[S.key(draft.who,day,half)]=draft
	return t.done("schedule",S.slot_name(day,half)+" · "+PAIRS[kind][0]+"，已排入两人班表。")

func save() -> Dictionary:
	return {"drivers":drivers.duplicate(true),"instructor":instructor,"duets":duets.duplicate(true),"visits":visits.duplicate()}

func restore(data:Dictionary) -> void:
	drivers.clear()
	duets.clear()
	instructor=str(data.get("instructor",""))
	visits=C.copy_data(data.get("visits"),{})
	var loaded:Dictionary=C.copy_data(data.get("drivers"),{})
	for id in loaded:
		var value:Variant=loaded[id]
		if not C.is_student(str(id)) or not value is Dictionary or not value.get("first") is Dictionary:continue
		if not value.has_all(["applied","attempts","passed","result","turns","rows","guided","last"]):continue
		drivers[id]=value
	if not instructor in drivers:instructor=""
	var pairs:Dictionary=C.copy_data(data.get("duets"),{})
	for tag in pairs:
		var pair:Variant=pairs[tag]
		if not pair is Dictionary or not pair.has_all(["a","b","first","last","times","pairs","kinds","unlocked"]):continue
		if C.is_student(str(pair.a)) and C.is_student(str(pair.b)) and tag==key(pair.a,pair.b):duets[tag]=pair
