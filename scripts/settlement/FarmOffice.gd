extends RefCounted
## A standing assignment fills genuinely empty seats at the two bells.
## Dispatch follows all explicit orders, using the same qualifications, field
## locks, water state, seed prices, real tractor routes and warehouse limits.
const C=preload("res://scripts/settlement/Charter.gd")
const S=preload("res://scripts/settlement/School.gd")
const F=preload("res://scripts/settlement/Fields.gd")
const CHOICES:={"tend":"只补浇","gather":"收获和补浇","rotate":"轮作","seed":"指定种子","calendar":"按种植历"}
const DURATIONS:=[1,3,7,14]
var settings:Dictionary={}
var from_day:=0
var end_day:=0
var records:Array=[]
var last_by_group:Dictionary={}
var last_by_worker:Dictionary={}
var processed:=-1
var plan_version:=0

func running(t) -> bool:
	return t.day>=from_day and t.day<=end_day and not settings.is_empty()

## running() is the simulation guard at a bell. A plan signed after
## 14:00 also needs to be visible and cancellable before its first bell.
func status(t) -> String:
	if settings.is_empty() or end_day<t.day or (end_day==t.day and t.minute>=1080.):return "off"
	return "queued" if t.day<from_day else "active"

func period(t) -> String:
	if status(t)=="queued":return C.date(from_day)+" 起　·　共管 %d 天"%settings.days
	if status(t)=="active":return "共管至 "+C.date(end_day)
	return "共管未开启"

static func unlock_issue(t) -> String:
	if not "3" in t.tasks.milestones:return "完成「谁来接班」后可把连片田交给同学们。"
	return ""

static func accessible(t,g:String) -> bool:
	return g!="loan" and (g!="glass" or t.active("glasshouse")) and not t.farm.members(g).is_empty()

func defaults(t,focus:String) -> Dictionary:
	var groups:Array=t.farm.groups().filter(func(g):return accessible(t,g))
	var group:String=focus if focus in groups else (groups.front() if not groups.is_empty() else "")
	var available:Array=t.staff.roster.filter(func(id):return not t.city.health.is_sick(id))
	var result:={"groups":{},"crew":available,"days":1,"min_cash":50,
		"machine":true,"one_shift":true,"wet_only":true,"leave_room":0,"priority":group}
	if group!="":result.groups[group]={"mode":"gather","crop":t.farm.selected}
	return result

func proposal(t,focus:="garden") -> Dictionary:
	if settings.is_empty():return defaults(t,focus)
	var data:=settings.duplicate(true)
	for key in data.groups.keys():
		if not accessible(t,key):data.groups.erase(key)
	if not data.priority in data.groups:data.priority=""
	return data

func issue(t,data:Dictionary) -> String:
	var lock:=unlock_issue(t)
	if lock!="":return lock
	if t.eligible_teacher()!="":return t.eligible_teacher()
	if not valid(data):return "这份安排不完整，请重新选择。"
	if data.groups.is_empty():return "先选一处要交托的田。"
	if data.crew.is_empty():return "至少邀请一位同学。"
	if data.leave_room>=t.staff_limit():return "出勤名额都预留给了其他岗位。"
	for id in data.crew:
		if not id in t.staff.roster:return "有同学还没到镇上。"
		if t.city.health.is_sick(id):return C.name_of(id)+"正在病假休养，请从共管名单移除。"
	for group:String in data.groups:
		if not accessible(t,group):return F.region_name(group)+"暂时没有可照料的田。"
		var rule:Dictionary=data.groups[group]
		if rule.mode=="calendar" and group not in t.rotation.plans:return F.region_name(group)+"还没有种植历。"
		if rule.mode=="seed" and not t.farm.unlocked(t,rule.crop):return C.name_of(rule.crop)+"尚未解锁。"
	return ""

func sign_on(t,data:Dictionary) -> Dictionary:
	var problem:=issue(t,data)
	if problem!="":return C.fail(problem)
	settings=data.duplicate(true)
	settings.days=int(data.days)
	settings.leave_room=int(data.leave_room)
	settings.min_cash=int(data.min_cash)
	from_day=S.next_slot(t).x
	end_day=from_day+settings.days-1
	plan_version+=1
	return t.done("schedule","共管 %d 处田区，至 %s。已开工的班次照旧。"%[settings.groups.size(),C.date(end_day)])

func suspend(t) -> Dictionary:
	if status(t)=="off":return C.fail("本期已经结束。")
	var waiting:bool=t.day<from_day
	end_day=t.day-1
	plan_version+=1
	return t.done("schedule","已取消下一期共管，没有变动班表。" if waiting else "已停止安排新班次。已经开工的同学照常收工。")

static func fields(t,g:String) -> Dictionary:
	var stats:={"empty":0,"dry":0,"ready":0,"wet":0,"growing":0,"locked":0,"poor":0,"previous":{},"harvest":0,"free":[]}
	for id in t.farm.members(g):
		var p:Dictionary=t.farm.plots[id]
		if t.staff.field_locked(id):stats.locked+=1;continue
		if p.ready:
			stats.ready+=1
			stats.harvest+=int(C.CROPS[p.crop].machine==2)
		elif p.crop=="":
			stats.empty+=1
			stats.free.append(id)
			stats.wet+=int(p.wet)
			stats.poor+=int(p.fertility<=1)
			if p.last!="":stats.previous[p.last]=int(stats.previous.get(p.last,0))+1
		else:
			stats.growing+=1
			if not p.wet and not p.prewater:stats.dry+=1
	return stats

static func rotation(t,group:String,stats:Dictionary,reserve:int) -> String:
	# Favour a legume on depleted ground and avoid repeating a crop family.
	# Score gross produce per growing day with an explicit seed allowance.
	var best:=-999999.
	var chosen:=""
	var quota:=maxi(1,int(stats.empty))
	for crop:String in C.CROPS:
		if t.farm.seed_issue(t,crop,group)!="":continue
		var spec:Dictionary=C.CROPS[crop]
		if spec.seed>0 and t.points-reserve<spec.seed*quota:continue
		var repeated:=float(stats.previous.get(spec.type,0))/quota
		var value:float=(float(spec.price)*spec["yield"]-int(spec.seed))/int(spec.days)
		value-=24.*repeated
		if crop=="bean":value+=42.*float(stats.poor)/quota
		if crop=="wheat" and t.farm.available("wheat")<8:value+=17.
		if crop=="carrot" or crop=="pumpkin":
			if group.begins_with("n") and F.Board.lot_type(int(group.substr(1)))==2:value+=6.
		if value>best:best=value;chosen=crop
	return chosen

## Both the attendance sheet and the real bell respect requests for
## rest. The simulation additionally checks qualifications for each job.
static func barrier(t,id:String,date:int,half:int,one_shift:bool) -> String:
	if not t.staff.strike.is_empty():return "暂停派班"
	if id in t.staff.requests:return "想换班"
	var person:Dictionary=t.staff.pupils[id]
	if t.city.health.is_sick(id):return "病假休养"
	if person.stop:return "休养中"
	if person.warn:return "需要休息"
	if half==0 and t.staff.entry(id,date,1).get("job","rest")!="rest":return "下午已有工作"
	if one_shift and half!=0 and person.last_work>=(date-1)*1440:return "今日已出勤"
	return ""

func _roster(t,free:Array,half:int) -> Array:
	var allowed:=[]
	for id:String in free:
		if id in settings.crew and barrier(t,id,t.day,half,settings.one_shift)=="":allowed.append(id)
	return allowed

func _candidate(t,order:Dictionary,seats:Array,workers:Array) -> Dictionary:
	var top:={}
	var score:=-99999
	var slots:int=t.staff_limit()-int(settings.leave_room)
	var job:String=order.job
	for who:String in seats:
		if not who in workers and workers.size()>=slots:continue
		order.who=who
		if t.staff.qualification(t,who,order,true)!="":continue
		var projection:Dictionary=t.staff.projection(t,who,t.day,order.half,order)
		var estimate:Vector3i=projection.after
		if projection.note!="" or projection.double or estimate.x<18 or estimate.y<=40 or estimate.z>=60:continue
		var skill:String=S.JOBS[job][1]
		var rank:int=t.staff.level(who,skill)
		var size:=18*rank+int(C.student_interest(who)==skill)*11+int(t.steward(order.group)==who)*26
		var recent:=maxi(0,5-(S.time_slot(t.day,order.half)-int(last_by_worker.get(who,-50))))
		size+=floori((estimate.x+estimate.y-estimate.z)*.19)-recent*9
		if not job in S.MACHINES and t.staff.pupils[who].cert and settings.machine:size-=7
		if size>score:
			score=size
			top=order.duplicate()
			top.outlook=[estimate.x,estimate.y,estimate.z]
			top.burden=projection.load
			top.skill_start=rank
			top.second=false
	return top

func _attempt(t,g:String,half:int,job:String,crop:String,seats:Array,workers:Array) -> Dictionary:
	var options:={"job":job,"group":g,"who":"","day":t.day,"half":half,"crop":crop,
		"started":false,"delegated":true,"wet_only":half==1 and settings.wet_only,
		"dry_only":true,"min_cash":int(settings.min_cash)}
	if job in ["sow","plant"] and settings.groups[g].mode=="calendar":options.calendar=true
	var proposal:=_candidate(t,options,seats,workers)
	if proposal.is_empty():
		return C.fail("没有空闲的持证司机" if job in S.MACHINES else "可安全出勤的空班不足")
	var problem:String=t.launch_fields(proposal)
	if problem!="":return C.fail(problem)
	proposal.started=true
	var id:String=proposal.who
	var tag:=S.time_slot(t.day,half)
	t.staff.orders[S.key(id,t.day,half)]=proposal
	last_by_group[g]=tag
	last_by_worker[id]=tag
	if not id in workers:workers.append(id)
	seats.erase(id)
	return {"ok":true,"who":id,"job":job,"plots":proposal.plots.size(),"crop":crop,
		"group":g,"cost":int(proposal.fee)+int(proposal.seed_sum),"outlook":proposal.outlook,
		"fee":int(proposal.fee),"operation":proposal.operation,"done":false}

func _queue(t,half:int) -> Array:
	var candidates:=[]
	for group:String in settings.groups:
		if not accessible(t,group):continue
		var rule:Dictionary=settings.groups[group]
		var status:=fields(t,group)
		for op in ["water","harvest","sow"]:
			var amount:int=status[{"water":"dry","harvest":"ready","sow":"empty"}[op]]
			if amount==0:continue
			if op=="sow" and not rule.mode in ["rotate","seed","calendar"]:continue
			if op=="harvest" and rule.mode=="tend":continue
			if op=="sow" and half==1 and settings.wet_only and status.wet==0:continue
			var urgency:int=({"water":0,"harvest":1,"sow":2})[op]
			# Urgent dry seedlings outrank every sale. Within one task, put
			# the pinned field first and share remaining turns by last visit.
			var priority:=0 if group==settings.priority else 1
			var base:={"group":group,"op":op,"priority":priority,"urgency":urgency,
				"last":int(last_by_group.get(group,-1)),"crop":rule.crop,"rotate":rule.mode=="rotate"}
			if op=="sow" and rule.mode=="calendar":
				var batches:Dictionary=t.rotation.eligible(t,group,half==1 and settings.wet_only)
				for crop:String in batches:
					var item:=base.duplicate()
					item.crop=crop
					item.calendar=true
					item.size=batches[crop].size()
					candidates.append(item)
			else:candidates.append(base)
	candidates.sort_custom(func(x,y):
		if x.urgency!=y.urgency:return x.urgency<y.urgency
		if x.priority!=y.priority:return x.priority<y.priority
		if x.last!=y.last:return x.last<y.last
		if x.group==y.group:
			if x.get("size",0)!=y.get("size",0):return x.get("size",0)>y.get("size",0)
			return x.crop<y.crop
		return x.group.naturalnocasecmp_to(y.group)<0)
	return candidates

func fill(t,half:int,free:Array) -> void:
	if not running(t) or processed>=S.time_slot(t.day,half):return
	processed=S.time_slot(t.day,half)
	var report:={"day":t.day,"half":half,"orders":[],"cost":0,"held":[],"harvest":0,"sow":0,"water":0,"finished":false}
	records.push_front(report)
	if records.size()>14:records.pop_back()
	var seats:=_roster(t,free,half)
	if not t.staff.strike.is_empty():
		report.held.append("长桌会议期间暂停农务共管")
		return
	var crew:Array=t.staff.workers_in(t.day)
	var available:bool=settings.machine and t.tractor and t.active("shed") and t.vehicle_order().is_empty()
	var pool:=_queue(t,half)
	var blocked:={}
	while not pool.is_empty():
		if seats.is_empty():
			report.held.append("没有可用空班，其余田区保留原状。")
			break
		var task:Dictionary=pool.pop_front()
		var g:String=task.group
		var op:String=task.op
		var data:=fields(t,g)
		var count:int=data[{"water":"dry","harvest":"ready","sow":"empty"}[op]]
		if task.get("calendar",false):
			count=t.rotation.eligible(t,g,half==1 and settings.wet_only).get(task.crop,[]).size()
		if count==0:continue
		if op=="sow" and half==1 and settings.wet_only and data.wet==0:continue
		var crop:String=task.crop
		if op=="sow" and task.rotate:crop=rotation(t,g,data,settings.min_cash)
		var selected:={}
		var motor:bool=available and g.begins_with("n") and count>=8 and not g in blocked
		if motor and (op=="sow" or (op=="harvest" and data.harvest>=8)):
			selected=_attempt(t,g,half,"reap" if op=="harvest" else "plant",crop,seats,crew)
			if selected.ok:available=false
			else:blocked[g]=true
		if not selected.get("ok",false):selected=_attempt(t,g,half,op,crop,seats,crew)
		if not selected.ok:
			if report.held.size()<5:report.held.append(F.region_name(g)+" · "+selected.message)
			continue
		report.orders.append(selected)
		report.cost+=selected.cost
		if count>selected.plots:
			var place:=0
			while place<pool.size() and pool[place].urgency==task.urgency:place+=1
			pool.insert(place,task)
	if not report.orders.is_empty():t.notify("农务簿 · %d 位同学接下空班"%report.orders.size())

func record_result(t,order:Dictionary,result:Dictionary) -> void:
	if records.is_empty() or not order.get("delegated",false):return
	var log:Dictionary=records.front()
	if log.day!=t.day or log.half!=order.half:return
	for row:Dictionary in log.orders:
		if row.who!=order.who or row.done:continue
		row.done=true
		row.message=result.message
		row.count=result.get("ids",[]).size()
		log[row.operation]+=row.count
		if not result.ok:
			log.cost-=row.cost
			log.held.append(C.name_of(row.who)+" · "+result.message)
		break

func settle(t,half:int) -> void:
	if records.is_empty():return
	var r:Dictionary=records.front()
	if r.day!=t.day or r.half!=half or r.finished:return
	r.finished=true
	var plots:int=r.water+r.harvest+r.sow
	if plots>0:
		t.ledger.affairs.append("农务簿 · 补浇 %d 畦，收 %d 畦，播 %d 畦"%[r.water,r.harvest,r.sow])
	if half==1 and t.day==end_day:t.notify("本期农务共管已结束，可在农务簿里调整后续安排。")

static func valid(data:Variant) -> bool:
	if not data is Dictionary or not data.get("groups") is Dictionary or not data.get("crew") is Array:return false
	for k in ["days","min_cash","leave_room"]:
		if not (data.get(k) is float or data.get(k) is int) or data[k]<0 or data[k]>100000000 or int(data[k])!=data[k]:return false
	if not int(data.days) in DURATIONS or not data.get("priority") is String:return false
	for k in ["machine","one_shift","wet_only"]:
		if not data.get(k) is bool:return false
	var known:={}
	for who in data.crew:
		if not C.is_student(str(who)) or who in known:return false
		known[who]=true
	for group:String in data.groups:
		if not F.Board.local_group(group) and group!="glass":
			if not group.begins_with("n") or not group.substr(1).is_valid_int():return false
			var i:=int(group.substr(1))
			if i<0 or i>=24 or "n"+str(i)!=group:return false
		var r:Variant=data.groups[group]
		if not r is Dictionary or not r.get("mode") in CHOICES or not r.get("crop") in C.CROPS:return false
	return true

func save() -> Dictionary:
	return {"settings":settings.duplicate(true),"from":from_day,"end":end_day,"processed":processed,
		"groups":last_by_group.duplicate(),"workers":last_by_worker.duplicate(),"version":plan_version,
		"records":records.duplicate(true)}

func restore(data:Dictionary) -> void:
	if not valid(data.get("settings")):return
	settings=data.settings.duplicate(true)
	for k in ["days","leave_room","min_cash"]:settings[k]=int(settings[k])
	last_by_group=C.copy_data(data.get("groups"),{})
	last_by_worker=C.copy_data(data.get("workers"),{})
	from_day=C.clean_int(data.get("from"))
	end_day=C.clean_int(data.get("end"))
	processed=C.clean_int(data.get("processed"),-1)
	plan_version=C.clean_int(data.get("version"))
	records=C.copy_data(data.get("records"),[])
	# JSON loads all numeric entries as floats. Keep handover measurements
	# comparable to fresh integer work records, including an in-progress shift.
	for batch in records:
		if not batch is Dictionary or not batch.get("orders") is Array:continue
		for row in batch.orders:
			if not row is Dictionary or not row.get("outlook") is Array:continue
			for i in row.outlook.size():row.outlook[i]=C.clean_int(row.outlook[i],0,100)
