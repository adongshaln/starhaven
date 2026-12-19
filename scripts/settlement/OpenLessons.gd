extends RefCounted

## A lesson occupies two real shifts on the roster. Only when both members
## finish does it become a project. Each student earns a diploma once per
## subject, after reviewing two cases and doing independent work on a later day.
const C=preload("res://scripts/settlement/Charter.gd")
const Cases=preload("res://scripts/settlement/LessonCases.gd")
const ROLES:=["instruct","attend"]
const EXERCISES:={
	"农艺":["播种、收割或照料果园","harvest","sow","care","orchard"],
	"水利":["手浇或安装喷灌","water","spray4","spray8","spray16"],
	"机械":["完成模拟练习或持证机耕","practice","reap","plant"],
	"矿务":["采矿、冶炼或制作铜壶","copper","iron","quartz","smelt_c","smelt_i","can"],
	"营造":["施工、采木或采石","wood","stone","construct"],
	"料理":["磨面、烘焙或值厨","flour","bread","chef"],
	"航务":["随船出航或为分岛补给","sail","shipping"],
	"商贸":["值摊并售出货物，或履行商廊订单","vendor","packing"]
}
const QUESTIONS:=2
var projects:Dictionary={}
var diplomas:Dictionary={}
var notes_read:Dictionary={}

func members(t,skill:String) -> Dictionary:
	for order:Dictionary in t.staff.orders.values():
		if order.job=="instruct" and order.target==skill:
			return {"teacher":order.who,"pupil":order.peer,"day":order.day,"half":order.half,"started":order.started}
	return {}

func earned(skill:String,student:String) -> bool:
	return diplomas.get(skill,{}).has(student)

func graduates() -> int:
	var total:=0
	for rows:Dictionary in diplomas.values():total+=rows.size()
	return total

func mentor_issue(t,skill:String,who:String) -> String:
	if skill not in C.SKILLS:return "请选一门课。"
	if who not in t.staff.roster:return "请选择在镇上的主讲人。"
	if t.staff.level(who,skill)<5:return "本人需要"+skill+" 5 级。"
	if skill=="机械" and not t.staff.pupils[who].cert:return "机械主讲人需持本人的驾驶证。"
	if skill=="航务" and not t.staff.pupils[who].pilot:return "航务主讲人需持本人的领航证。"
	return ""

func pupil_issue(t,skill:String,teacher:String,who:String) -> String:
	if who not in t.staff.roster:return "请选一位学员。"
	if teacher==who:return "请另选一位同学担任学员。"
	if earned(skill,who):return "她已完成这门公开课。"
	if t.staff.level(who,skill)>=5:return "她已经能主讲这一科，换一位学员吧。"
	for topic:String in projects:
		if projects[topic].pupil==who:return "她还有"+topic+"课的实作没有结业。"
	return ""

func availability(t,person:String) -> String:
	if person not in t.staff.roster:return "还没来镇上。"
	if person in t.staff.requests:return "有换班请求，先听听她的想法。"
	if t.city.health.is_sick(person):return "正在病假休养，只排休息班。"
	if t.staff.pupils[person].stop or not t.staff.strike.is_empty():return "请先等大家恢复出勤。"
	return ""

func pair_issue(t,skill:String,teacher:String,pupil:String) -> String:
	if not t.active("hall"):return "请先建好星穗会堂，腾出一间教室。"
	if skill in projects:return "这一科还有未结业的委托。"
	var reason:=mentor_issue(t,skill,teacher)
	if reason!="":return reason
	reason=pupil_issue(t,skill,teacher,pupil)
	if reason!="":return reason
	for who in [teacher,pupil]:
		reason=availability(t,who)
		if reason!="":return C.name_of(who)+" · "+reason
	return ""

func plan(t,skill:String,teacher:String,pupil:String,day:int,half:int,confirm:=false) -> Dictionary:
	var reason:=pair_issue(t,skill,teacher,pupil)
	if reason!="":return C.fail(reason)
	var next:Vector2i=t.staff.next_slot(t)
	if half not in [0,1] or day>t.day+3 or day*2+half<next.x*2+next.y:return C.fail("请选择四天内尚未开始的班次。")
	for row:Dictionary in t.staff.orders.values():
		if row.job not in ROLES:continue
		if row.target==skill:return C.fail("已约好一堂"+skill+"公开课。")
		if row.day==day and row.half==half:return C.fail("这班教室已有课。")
		if row.job=="attend" and row.who==pupil:return C.fail("学员还有别的公开课要上。")
	var workers:Array=t.staff.workers_in(day)
	var reserve:=[]
	var forecasts:=[]
	for i in 2:
		var id:String=teacher if i==0 else pupil
		if id not in workers:workers.append(id)
		if not t.staff.entry(id,day,half).is_empty():return C.fail(C.name_of(id)+"这班已有安排，原班次和约好的休息都会保留。")
		var draft:={"who":id,"job":ROLES[i],"target":skill,"day":day,"half":half,"started":false,"peer":pupil if i==0 else teacher}
		var outlook:Dictionary=t.staff.projection(t,id,day,half,draft)
		if outlook.note!="":return C.fail(C.name_of(id)+" · "+outlook.note)
		if outlook.after.z>=80 or outlook.after.y<=25 or outlook.after.x<5:return C.fail(C.name_of(id)+"可能过劳，另找空班吧。")
		reserve.append(draft)
		forecasts.append(outlook)
	if workers.size()>t.staff_limit():return C.fail("两人同时上课会超出当天出勤上限，请另选一天。")
	if not confirm:return {"ok":true,"message":"","drafts":reserve,"forecasts":forecasts}
	for draft:Dictionary in reserve:t.staff.orders[t.staff.key(draft.who,day,half)]=draft
	return t.done("schedule","%s的%s公开课已写入两人班表。"%[C.name_of(teacher),skill])

# Also used by a rest request or an involuntary break. Do not free an
# unrelated job if the other half has already changed.
func release(t,row:Dictionary) -> void:
	if row.get("job","") not in ROLES or row.get("started",false):return
	for id in [row.who,row.peer]:
		var other:Dictionary=t.staff.entry(id,row.day,row.half)
		if other.get("job","") in ROLES and not other.started and other.target==row.target:
			t.staff.orders.erase(t.staff.key(id,row.day,row.half))

func cancel(t,skill:String) -> Dictionary:
	var record:=members(t,skill)
	if record.is_empty():return C.fail("没有预约这堂课。")
	if record.started:return C.fail("这堂课已开始。")
	release(t,t.staff.entry(record.teacher,record.day,record.half))
	return t.done("schedule","已撤下双方的公开课班次。")

func preflight(t,half:int) -> void:
	var seats:=[]
	for row:Dictionary in t.staff.orders.values():
		if row.day==t.day and row.half==half and row.job in ROLES and not row.started:seats.append(row)
	if seats.is_empty():return
	var issue:="两位同学没能同时到场。"
	if seats.size()==2:
		var a:Dictionary=seats[0] if seats[0].job=="instruct" else seats[1]
		var b:Dictionary=seats[1] if seats[0].job=="instruct" else seats[0]
		if a.job=="instruct" and b.job=="attend" and b.who==a.peer and a.who==b.peer and a.target==b.target:
			issue=pair_issue(t,a.target,a.who,b.who)
			if issue=="" and t.staff.workers_in(t.day).size()>t.staff_limit():issue="今天的出勤人数已经超过上限。"
			for seat:Dictionary in [a,b]:
				if issue!="":break
				issue=t.staff.qualification(t,seat.who,seat,true)
				if issue=="" and t.staff.Care.at_sea(t,seat.who):issue="同学还在海上。"
				if issue!="":issue=C.name_of(seat.who)+" · "+issue
	if issue=="":return
	var reason:="公开课改为休息 · "+issue
	for order:Dictionary in seats:
		t.staff.orders[t.staff.key(order.who,t.day,half)]={"who":order.who,"job":"rest","day":t.day,"half":half,"started":false,"blocked":reason}
	t.issue(reason)

func after_class(t,actions:Array,half:int) -> void:
	for lead:Dictionary in actions:
		if lead.job!="instruct":continue
		var skill:String=lead.target
		var teacher:String=lead.who
		var pupil:String=lead.peer
		if skill in projects or earned(skill,pupil):continue
		for student:Dictionary in actions:
			if student.job!="attend" or student.who!=pupil or student.peer!=teacher or student.target!=skill:continue
			var key:="teacher/"+teacher
			var seat:="pupil/"+pupil
			var extra:bool=not (key in t.affinity_gains or seat in t.affinity_gains)
			if extra:
				t.staff.learn(t,pupil,skill,1,false)
				t.staff.pupils[teacher].mentored+=1
				t.staff.pupils[pupil].study_days+=1
				t.affinity_gains[key]=1
				t.affinity_gains[seat]=1
				t.flags.leader=t.day
			t.partner(teacher,pupil,"同上"+skill+"公开课")
			var seed_value:=posmod(int(t.sea.world_seed)+t.day*13+C.SKILLS.find(skill)*41+t.staff.roster.find(pupil)*19+half,2147483647)
			projects[skill]={"teacher":teacher,"pupil":pupil,"day":t.day,"half":half,"seed":seed_value,
				"solved":0,"errors":0,"job":"","worked":0,"mentored":extra}
			var line:=C.name_of(teacher)+"讲完了"+skill+"课，"+C.name_of(pupil)+"带回两道课题。"
			t.ledger.affairs.append(line+("带教经验 +1。" if extra else ""))
			t.remember(pupil,line)
			t.notify(line)
			break

static func practical(order:Dictionary) -> String:
	var job:String=order.get("job","")
	if job=="fieldwork":job=order.get("operation","")
	for topic:String in EXERCISES:
		if EXERCISES[topic].find(job,1)>=1:return topic
	return ""

func credit_work(t,order:Dictionary) -> void:
	var skill:=practical(order)
	if skill=="":return
	var id:String=order.who
	if order.job=="vendor" and t.market.profit<=order.get("sales_at_start",0):return
	var project:Dictionary=projects.get(skill,{})
	if project.get("pupil","")==id and t.day>project.day and project.worked==0:
		project.worked=t.day
		project.job=order.get("operation",order.job) if order.job=="fieldwork" else order.job
		var text:=C.name_of(id)+"完成"+skill+"独立实作。"+("可以结业了。" if project.solved==QUESTIONS else "还要复盘课堂题。")
		t.ledger.affairs.append(text)
		t.notify(text)
	# The first successful novice shift after a lesson is archived may draw
	# on that handout once per person. Never grant a license or a work order.
	if skill not in diplomas or earned(skill,id) or int(order.get("skill_start",5))>=2:return
	if id in notes_read.get(skill,{}):return
	if skill not in notes_read:notes_read[skill]={}
	notes_read[skill][id]=t.day
	t.staff.learn(t,id,skill,1,false)
	var line:=C.name_of(id)+"照着公开课笔记练习，"+skill+"经验 +1。"
	t.remember(id,line)
	t.ledger.affairs.append(line)

func question(skill:String) -> Dictionary:
	if skill not in projects or projects[skill].solved>=QUESTIONS:return {}
	var project:Dictionary=projects[skill]
	return Cases.study(skill,int(project.seed),int(project.solved))

func answer(t,skill:String,number:int,choice:int) -> Dictionary:
	if t.eligible_teacher()!="":return C.fail(t.eligible_teacher())
	var q:=question(skill)
	if q.is_empty() or number!=projects[skill].solved:return C.fail("这道题已经处理过了。")
	if choice<0 or choice>=q.choices.size():return C.fail("请选择一项做法。")
	var right:bool=choice==q.right
	var p:Dictionary=projects[skill]
	if right:p.solved+=1
	else:p.errors+=1
	return t.done("case_review",q.why,{"right":right,"topic":q.topic,"choice":q.choices[choice],"number":number})

func completion_issue(t,skill:String) -> String:
	if skill not in projects:return "请先完成这门公开课。"
	var project:Dictionary=projects[skill]
	if project.solved<QUESTIONS:return "课堂复盘 %d / %d。"%[project.solved,QUESTIONS]
	if not project.worked:return C.name_of(project.pupil)+"要在听课次日或以后完成实作。"
	if t.eligible_teacher()!="":return t.eligible_teacher()
	return ""

func sign(t,skill:String) -> Dictionary:
	var err:=completion_issue(t,skill)
	if err!="":return C.fail(err)
	var project:Dictionary=projects[skill]
	var who:String=project.pupil
	var mentor:String=project.teacher
	if earned(skill,who):return C.fail("已经记过这一科的结业。")
	var first:=not skill in diplomas
	if first:diplomas[skill]={}
	var copy:=project.duplicate()
	copy.signed=t.day
	diplomas[skill][who]=copy
	projects.erase(skill)
	t.staff.learn(t,who,skill,2,false)
	t.partner(mentor,who,"整理"+skill+"课的结业笔记")
	t.adjust(who,2,skill+"公开课结业")
	t.adjust(mentor,1,"把"+skill+"教给了同学")
	var description:String=C.name_of(who)+"完成了"+C.name_of(mentor)+"的"+skill+"委托，实作是"+t.staff.job_name(project.job)+"。"
	var text:=C.name_of(who)+" · "+skill+"结业，经验 +2。"
	if first:
		text+="教案入柜，新手初次实作可获额外经验。"
		t.book.note("open/"+skill,t.day,skill+"课 · "+Cases.TITLES[skill],description)
		if diplomas.size()==C.SKILLS.size() and not t.book.has("open/all"):
			t.joy=mini(100,t.joy+3)
			t.book.note("open/all",t.day,"满满一柜教案","会堂里，八门公开课的笔记终于排成了一整行。")
			text+="八科集齐，幸福 +3。"
	t.ledger.affairs.append(description)
	return t.done("diploma",text,{"first":first,"subject":skill,"record":copy.duplicate()})

func save() -> Dictionary:
	return {"projects":projects.duplicate(true),"diplomas":diplomas.duplicate(true),"notes":notes_read.duplicate(true)}

func restore(data:Dictionary) -> void:
	projects=data.get("projects",{}).duplicate(true)
	diplomas=data.get("diplomas",{}).duplicate(true)
	notes_read=data.get("notes",{}).duplicate(true)
	var all:=projects.values()
	for topic:Dictionary in diplomas.values():all.append_array(topic.values())
	for record:Dictionary in all:
		for key in ["day","half","seed","solved","errors","worked","signed"]:
			if record.has(key):record[key]=int(record[key])
	for topic:Dictionary in notes_read.values():
		for who in topic:topic[who]=int(topic[who])
