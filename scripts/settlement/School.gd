extends RefCounted

const Care=preload("res://scripts/settlement/Welfare.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const LEARNING:=preload("res://scripts/settlement/OpenLessons.gd")
const Sleep=preload("res://scripts/settlement/SleepCare.gd")
const JOBS:={
	"instruct":["公开课主讲","","轻"],"attend":["公开课学员","","轻"],
	"rest":["自由休息","","休"],"harvest":["收割","农艺","普"],"sow":["播种","农艺","普"],
	"water":["浇水","水利","普"],"care":["护理","农艺","普"],"fieldwork":["照管农田","农艺","普"],
	"packing":["商廊装箱","商贸","普"],"vendor":["集市值摊","商贸","普"],"seminar":["北原实习","","普"],
	"orchard":["照料果园","农艺","普"],
	"wood":["采木","营造","重"],"stone":["采石","营造","重"],"construct":["施工","营造","普"],
	"copper":["采铜","矿务","重"],"iron":["采铁","矿务","重"],"quartz":["晶洞采集","矿务","重"],
	"can":["铜长嘴壶","矿务","普"],"hydro":["水利研习","水利","轻"],
	"smelt_c":["冶炼铜","矿务","普"],"smelt_i":["冶炼铁","矿务","普"],
	"spray4":["装喷头","水利","普"],"spray8":["带状喷灌","水利","普"],"spray16":["分区阀组","水利","普"],
	"lesson":["机械基础","机械","轻"],"practice":["模拟练习","机械","轻"],
	"tutor":["农机带教","机械","轻"],"exam":["排程考试","机械","轻"],"coach":["老师辅导","机械","轻"],
	"reap":["机收","机械","普"],"plant":["机播","机械","普"],"flour":["磨面","料理","普"],
	"bread":["烘焙","料理","普"],"chef":["食堂值厨","料理","普"],"sail":["随船出海","航务","普"],"shipping":["岛间补给","航务","普"],
	"pilot":["领航课程","航务","轻"],"chart":["领航实习","航务","轻"],
}
const FARM_JOBS:=["water","sow","harvest","care","fieldwork","reap","plant"]
const MACHINES:=["reap","plant"]
const TRAINING:=["tutor","lesson","practice","exam","coach","pilot","chart"]
const IMPACT:={"轻":[-12,1,2],"普":[-20,-2,5],"重":[-25,-6,10],"休":[25,6,-10],
	"夜":[50,2,-6],"餐":[0,4,-4],"饿":[0,-8,6],"急":[-15,-5,10]}
const EXAM:=[
	{"topic":"作物适配","q":"四片田都已成熟。今天拖拉机能在哪一片机收？",
		"answers":["16 畦连片小麦","8 畦连片番茄","4 畦胡萝卜和 4 畦南瓜"],"correct":0,
		"why":"机收需要同一块地中至少 8 畦相连的兼容作物。小麦可以机收。"},
	{"topic":"收工时间","q":"想让新播的麦子今天就长一天，怎样安排？",
		"answers":["傍晚 18 点后再浇水","上午预浇，下午班 18 点播完","等明天清晨的喷头"],"correct":1,
		"why":"18 点先完成下午班，再检查当天是否有水。晚间浇水算明天的。"},
	{"topic":"设备占用","q":"镇上有两位持证同学，只有一辆拖拉机。怎样排班？",
		"answers":["两人各开半辆，同时开工","请没拿证的老师开第二班","上午一人机收，下午另一人机播"],"correct":2,
		"why":"一辆车每班只能接一张单，两位持证人可以轮换。"}
]
var roster:Array=[]
var pupils:Dictionary={}
var orders:Dictionary={}
var work_log:Array=[]
var drivers:Array=[]
var strike:Dictionary={}
var settled:Dictionary={}
var requests:Array=[]
var roster_limit:=4
var rotations:Dictionary={}
var strike_serial:=0
var settlements:Array=[]
var agreements:=0
var rest_count:=0
var auto_feed:=false
var wake_day:=0

func _init() -> void:
	for id:String in C.BASE_CREW:enroll(id)

func enroll(id:String) -> bool:
	if not C.is_student(id) or id in roster:return false
	roster.append(id)
	pupils[id]={"xp":{},"hydro":0,"pending":false,"halt_day":0,"practice":false,"cert":false,"pilot":false,"failed":0,"mistake":"",
		"hist":[],"diary":[],"outings":[],"talks":0,"outing":0,"study":{},"graduated":{},"district":"","last_work":-200,"last_heavy":-200,"last_double":-200,"last_missed":-200,
		"stop":false,"pause":0,"observe":0,"warn":false,"worked":0,"helped":0,
		"prior":"","last_rest":-5,"last_overtime":-8,"skill_interest":0,"friends":{},"mentored":0,"study_days":0,"prior_share":1.,"extra_day":-99}
	return true

static func job_name(job:String) -> String:
	return JOBS[job][0] if JOBS.has(job) else "待命"

static func time_slot(day:int,half:int) -> int:
	return day*2+half

static func slot_name(d:int,half:int) -> String:
	return "%s %s"%[C.date(d),"上午" if half==0 else "下午"]

static func key(id:String,day:int,half:int) -> String:
	return str(time_slot(day,half))+"/"+id

static func next_slot(c) -> Vector2i:
	if c.minute < 480 or (c.minute<=480 and not c.first_bell):return Vector2i(c.day,0)
	if c.minute<840:return Vector2i(c.day,1)
	return Vector2i(c.day+1,0)

func entry(id:String,day:int,half:int) -> Dictionary:
	return orders.get(key(id,day,half),{})

func active_job(id:String) -> Dictionary:
	for order:Dictionary in orders.values():
		if order.who==id and order.get("started",false):return order
	return {}

func is_busy(id:String) -> bool:
	return not active_job(id).is_empty()

func field_locked(id:String) -> bool:
	for order:Dictionary in orders.values():
		if order.get("started",false) and id in order.get("plots",[]):return true
	return false

func workers_in(day:int) -> Array:
	var members:=[]
	for order:Dictionary in orders.values():
		if order.day==day and order.job!="rest" and not order.who in members:members.append(order.who)
	for line:Dictionary in work_log:
		if line.day==day and line.job!="rest" and not line.who in members:members.append(line.who)
	return members

func xp(id:String,skill:String) -> int:
	return int(pupils.get(id,{}).get("xp",{}).get(skill,0))

func level(id:String,skill:String) -> int:
	var points:=xp(id,skill)
	for l in range(5,-1,-1):
		if points>=C.THRESHOLDS[l]:return l
	return 0

func best(skill:String) -> int:
	var value:=0
	for id:String in roster:value=maxi(value,level(id,skill))
	return value

func learn(c,id:String,skill:String,amount:=1,completed_shift:=true) -> void:
	if not pupils.has(id) or skill not in C.SKILLS:return
	var p:Dictionary=pupils[id]
	var before:=level(id,skill)
	if completed_shift and C.student_interest(id)==skill:
		p.skill_interest+=1
		if p.skill_interest%4==0:amount+=1
	p.xp[skill]=mini(9999,xp(id,skill)+amount)
	if level(id,skill)>before:c.notify("%s的%s升到 %d 级"%[C.name_of(id),skill,level(id,skill)])

func load_for(c,order:Dictionary) -> String:
	var job:String=order.get("job","rest")
	if job=="orchard" and not c.farm.beds(c,order.get("group","garden")):
		if order.get("tree_ops",{}).values().has("water") or not order.get("started",false) and not order.has("tree_ops"):return "重"
	if (job=="water" or (job=="fieldwork" and order.get("operation","")=="water")) and not c.farm.beds(c,order.get("group","garden")):return "重"
	return JOBS[job][2]

static func impact(kind:String,second:=false) -> Vector3i:
	var a:Array=IMPACT[kind]
	return Vector3i(a[0],a[1]-int(second)*4,a[2]+int(second)*6)

static func state_of(resident) -> Vector3i:
	return Vector3i(roundi(resident.energy),roundi(resident.mood),roundi(resident.stress))

static func _bound(v:Vector3i) -> Vector3i:
	return v.clamp(Vector3i.ZERO,Vector3i(100,100,100))

static func _change(resident,delta:Vector3i) -> void:
	resident.energy+=delta.x
	resident.mood+=delta.y
	resident.stress+=delta.z

func projection(c,id:String,day:int,half:int,proposal:Dictionary={}) -> Dictionary:
	var vals:=state_of(c.resident(id))
	var student:Dictionary=pupils[id]
	var previous:String=student.prior
	var assume:=[]
	var before:=vals
	var active_today:bool=student.last_work>=(c.day-1)*1440
	var prior_ok:bool=student.prior_share>=.5
	var strikes:int=student.observe
	var health=c.city.health
	var debt:int=health.debt_of(id)
	var sick_left:int=health.sick_days(id)
	var morning_settled:bool=health.morning_settled(c.day)
	var heavy_pair:=false
	for d in range(c.day,day+1):
		if d>c.day or c.minute<360:
			var night:=d-1
			var missed_night:=false
			var report:Dictionary={}
			var pending_report:=false
			if d>c.day and (d>c.day+1 or c.minute<1320):
				var actual:bool=night==c.day
				var meal:bool=(actual and c.pots>=c.required_meals()) or c.sea.fed_today(id,night) or not active_today or student.stop
				if not meal and auto_feed and c.active("kitchen"):
					var remaining:=maxi(0,c.required_meals()-c.pots-(c.dining.pantry.size() if actual else 0))
					meal=remaining==0 or c.meal_crop(2*remaining)!=""
					if meal and "按当前余粮自动做饭" not in assume:assume.append("按当前余粮自动做饭")
				if not meal and "未落实的晚餐按缺餐预估" not in assume:assume.append("未落实的晚餐按缺餐预估")
				if meal and actual and active_today:vals=_bound(vals+c.dining.projected(c,id)+Vector3i(0,int(c.amenity("firefly_lamp")),0))
				vals=_bound(vals+impact("餐" if meal else "饿"))
				missed_night=not meal
			if d>c.day:
				var raw:Dictionary=health.report(id)
				if int(raw.get("night",0))==night and not bool(raw.get("settled",false)):
					report=raw
					pending_report=true
				else:
					report=health.preview(c,id,night,{"missed_meal":missed_night})
					pending_report=not report.is_empty()
					for phrase:Variant in report.get("assumptions",[]):
						if phrase is String and not str(phrase) in assume:assume.append(str(phrase))
			elif c.minute<360 and not morning_settled:
				var raw_current:Dictionary=health.report(id)
				if int(raw_current.get("night",0))==night and not bool(raw_current.get("settled",false)):
					report=raw_current
					pending_report=true
			var sleep_delta:=Vector3i.ZERO
			if pending_report and not report.is_empty():
				var quality:=str(report.get("quality",""))
				if quality in Sleep.QUALITY_ORDER:
					var predicted:=bool(report.get("predicted",false))
					if sick_left>0:
						sick_left-=1
						debt=maxi(0,debt-2)
					else:
						debt=Sleep.debt_after(debt,quality)
						var threshold:=Sleep.threshold_for(missed_night,heavy_pair) if predicted else int(report.get("sick_threshold",4))
						if debt>=threshold:
							# The 22:00 report's infirmary flag is a frozen fact,
							# including a legitimate false. Never re-read today's
							# layout here: after 22:00 a clinic can be stored or
							# restored, but that must not rewrite what happened.
							# A preview already sets this flag false on purpose.
							var infirmary:=bool(report.get("infirmary",false))
							var roll:=Sleep.roll_for(c.sea.world_seed,id,night)
							if not infirmary or roll<.5:sick_left=Sleep.sick_days_for(infirmary)
					var penalty:=Sleep.mood_penalty_for(debt)
					sleep_delta=Sleep.recovery_for_quality(quality)+Vector3i(0,penalty,0)
					if predicted and "infirmary_not_assumed" not in assume:assume.append("infirmary_not_assumed")
			elif d==c.day and c.minute<360:
				sleep_delta=health.recovery_delta(c,id,night)
			vals=_bound(vals+impact("夜")+sleep_delta)
			previous=""
			active_today=false
			prior_ok=true
			heavy_pair=false
		for h in 2:
			if d==c.day and ((h==0 and c.minute>=720) or (h==1 and c.minute>=1080)):continue
			var order:=entry(id,d,h)
			if d==day and h==half and not proposal.is_empty():order=proposal
			var kind:String=order.get("burden",load_for(c,order))
			before=vals
			var second:=kind=="重" and previous=="重" and h==1 and prior_ok
			var note:=""
			if kind!="休" and not order.get("started",false):
				if sick_left>0:note="病假休养"
				elif student.stop or not strike.is_empty():note="暂停工作"
				elif strikes>0 and kind=="重":note="复工观察，先接轻活或普通班"
				elif vals.x<25 or vals.x+impact(kind).x<5:note="预计精力不足"
				elif vals.z>=80 or vals.y<=25:note="预计需要休养"
				elif c.affinity(id)<-20:note="先和她聊聊"
				if note!="":kind="休";second=false
			vals=_bound(vals+impact(kind,second)+(c.districts.rest(c) if kind=="休" else Vector3i.ZERO))
			if d==day and h==half:
				return {"before":before,"after":vals,"note":note,"load":kind,"double":second,"assume":assume}
			if kind!="休":active_today=true
			if h==1 and second:heavy_pair=true
			previous=kind
			prior_ok=true
			strikes=maxi(0,strikes-1)
	return {"before":before,"after":vals,"note":"","load":"休","double":false,"assume":assume}

func forecast(c,id:String,day:int,half:int,proposal:Dictionary={}) -> Vector3i:
	return projection(c,id,day,half,proposal).after

func qualification(c,id:String,order:Dictionary,now:=false) -> String:
	var job:String=order.get("job","")
	if not id in pupils or not job in JOBS:return "没有这项安排"
	if job=="rest":return ""
	if c.city.health.is_sick(id):return C.name_of(id)+"正在病假休养，只排休息班"
	if job in LEARNING.ROLES:
		if not now:return "请从公开课选择主讲人和学员，一起安排班次。"
		if order.get("target","") not in C.SKILLS or order.get("peer","") not in roster:return "两人的课堂信息不完整。"
	if order.get("repeat",false) and not "3" in c.tasks.milestones:return "完成接班任务后可以重复排班"
	var p:Dictionary=pupils[id]
	if not strike.is_empty() and job!="sail":return "学生们正在等一次长桌会议"
	if p.stop:return C.name_of(id)+"正在休整"
	if job in MACHINES:
		if not p.cert:return "本人未取得驾驶证"
		if not c.tractor or not c.active("shed"):return "需要农机棚和拖拉机"
	if job=="tutor":
		var reason:String=c.tasks.paths.can_teach(c,id,order)
		if reason!="":return reason
	if job in ["lesson","practice","exam","coach"]:
		if not c.active("shed"):return "先建好农机棚"
		if p.cert:return "这位同学已持证"
		if job=="practice" and level(id,"机械")<1:return "先完成两班机械基础课"
		if job=="practice" and p.practice:return "已完成模拟练习，可以报名实考"
		if job in ["exam","coach"] and not p.practice:return "先完成模拟练习"
		if p.get("pending",false):return "有一张考卷等待批阅"
	if job in ["pilot","chart","shipping"] and not c.active("pier"):return "先修复旧码头"
	if job=="chart" and level(id,"航务")<2:return "需要航务 2 级"
	if job=="shipping":return "请在码头设置补给线"
	if job=="chart" and p.pilot:return "本人已有领航证"
	if job=="hydro" and int(p.get("hydro",0))>=2:return "基础两课已上完，接下来练习手浇"
	if job=="can" and c.copper_can:return "已经做好铜长嘴壶"
	if job in ["can","smelt_c","smelt_i","spray4","spray8","spray16"] and not c.active("smeltery"):return "需要冶炼房"
	if job=="flour" and not c.active("mill"):return "先建山风磨坊"
	if job=="bread" and not c.active("oven"):return "先建烘焙炉坊"
	if job=="chef":
		var id_recipe:String=order.get("recipe","porridge")
		var food_issue:String=c.dining.availability(c,id_recipe,id)
		if food_issue!="":return food_issue
		if int(order.get("count",1))>1+floori(level(id,"料理")/2.):return "本人的料理等级还不够一次备这么多锅。"
	if job in C.MINES:
		var mine_issue:String=c.mine_issue(job)
		if not mine_issue.is_empty():return mine_issue
		if job=="quartz" and level(id,"矿务")<2:return "本人需要矿务 2 级"
	if job.begins_with("spray"):
		var rank:int={"spray4":2,"spray8":3,"spray16":4}[job]
		if level(id,"水利")<rank:return "本人水利需达到 %d 级"%rank
		if rank>=3 and best("机械")<rank-1:return "镇上需有人达到机械 %d 级"%(rank-1)
		if rank==4 and c.sea.trips==0:return "需要完成首航"
	if job in MACHINES+["sow","water","care","fieldwork","harvest","spray4","spray8","spray16"]:
		if not order.get("group","") in c.farm.groups():return "没有可照料的目标田"
	if job=="seminar":
		if not order.get("target") in C.STATIONS:return "请选择北原实习站"
		if order.get("repeat",false):return "实习按单班登记，不进行每日重复。"
		var reason:String=c.districts.check_job(c,id,order.target)
		if reason!="":return reason
	if job=="packing":
		var reason:String=c.counter.issue(c,order)
		if reason!="":return reason
	if job=="vendor":
		var issue:String=c.market.ready(c,order.get("day",c.day),order.get("half",1))
		if issue!="":return issue
	if job=="orchard":
		if not order.get("group") is String or order.group=="" or c.orchard.active(c,order.group).is_empty():
			return "请选择有果树的田区。"
	if job=="construct" and not order.get("target","") in c.projects:return "先在建设簿立项"
	if job=="sail" and (c.sea.trip.is_empty() or id not in c.sea.trip.crew):return "请从码头报名"
	if now:
		var r=c.resident(id)
		var load_kind:=load_for(c,order)
		if r==null:return "学生未到场"
		if r.energy<25 or r.energy+impact(load_kind).x<5:return "精力不足，先歇一班"
		if r.mood<=25 or r.stress>=80:return "心情不好，想暂时休养"
		if c.affinity(id)<-20:return "想先谈一谈，再决定要不要去"
		if p.observe>0 and load_kind=="重":return "复工期间暂不接重活"
		if order.get("repeat",false):
			var repeat_heavy:bool=order.half==1 and load_kind=="重" and p.prior=="重"
			var forecast_state:=state_of(r)+impact(load_kind,repeat_heavy)
			if forecast_state.z>=80 or forecast_state.y<=25:return "已撤下可能过劳的重复班"
	return ""

func review(c,id:String,day:int,half:int,options:Dictionary,replace:=true) -> Dictionary:
	if half not in [0,1] or day<c.day or day>c.day+3:return C.fail("只能预排四天以内的工作")
	var next:=next_slot(c)
	if time_slot(day,half)<time_slot(next.x,next.y):return C.fail("本班已开始，请选择下一个空班")
	if not id in roster:return C.fail("请先邀请这位同学")
	var existing:=entry(id,day,half)
	if existing.get("started",false) or existing.get("job","")=="sail":return C.fail("该班次已被锁定")
	if existing.get("job","") in LEARNING.ROLES and options.get("job","")!="rest":
		return C.fail("这班是两人公开课，请先去公开课撤课。")
	if existing.get("granted",false):return C.fail("已同意她休班，请保留这个空档。")
	if not replace and not existing.is_empty():return C.fail("同一时段已经有安排")
	var order:={"who":id,"job":str(options.get("job","rest")),"day":day,"half":half,"started":false}
	for prop:String in ["group","target","crop","count","index","vertical","repeat","recipe","pupil"]:
		if options.has(prop):order[prop]=options[prop]
	var problem:=qualification(c,id,order)
	if problem!="":return C.fail(problem)
	var job:String=order.job
	if job!="rest" and not id in workers_in(day) and workers_in(day).size()>=c.staff_limit():return C.fail("当天出勤人数已满，先扩建宿舍")
	for a:Dictionary in orders.values():
		if a.day!=day or a.half!=half or a.who==id:continue
		if job.begins_with("spray") and str(a.job).begins_with("spray") and a.get("group","")==order.get("group",""):return C.fail("同一田区已有安装班，请换个时段。")
		if job in MACHINES and a.job in MACHINES:return C.fail("这辆拖拉机已安排给"+C.name_of(a.who))
		if job in ["can","smelt_c","smelt_i"] and a.job in ["can","smelt_c","smelt_i"]:return C.fail("本班冶炼炉已占用")
		if job=="seminar" and a.job=="seminar" and a.get("target")==order.target:return C.fail("该班已有同学在这座站点实习")
		if job=="vendor" and a.job=="vendor":return C.fail("下午已经有人值摊。")
		if job=="chef" and a.job=="chef":return C.fail("本班灶台已有同学值厨")
		if job in ["flour","bread"] and a.job==job:return C.fail("本班的加工间已占用")
	return {"ok":true,"order":order,"message":""}

func assign(c,id:String,day:int,half:int,options:Dictionary,replace:=true) -> Dictionary:
	var result:=review(c,id,day,half,options,replace)
	if not result.ok:return result
	var order:Dictionary=result.order
	var old:=entry(id,day,half)
	if old.get("job","") in LEARNING.ROLES:c.lessons.release(c,old)
	orders[key(id,day,half)]=order
	if order.job in ["exam","coach"]:c.tasks.paths.register(c,id)
	return c.done("schedule","%s  %s · %s"%[C.name_of(id),slot_name(day,half),job_name(order.job)])

func relay(c,id:String,substitute:String,day:int,half:int,confirm:=false) -> Dictionary:
	if id==substitute:return C.fail("请选择另一位同学")
	if c.city.health.is_sick(id):return C.fail(C.name_of(id)+"正在病假休养，不能接替")
	if substitute in roster and c.city.health.is_sick(substitute):return C.fail(C.name_of(substitute)+"正在病假休养，不能接替")
	var original:=entry(id,day,half)
	if original.is_empty() or original.job in ["sail","rest"] or original.started:return C.fail("原班次已锁定或无需接替")
	if original.job in TRAINING+["hydro"]+LEARNING.ROLES:return C.fail("个人课程不能转让，可以改为休息")
	if not substitute in roster:return C.fail("对方还没来镇上")
	if not entry(substitute,day,half).is_empty():return C.fail("对方这一班已有安排")
	var replacement:=original.duplicate()
	replacement["repeat"]=false
	# Remove just this one reservation while testing the replacement, so it
	# never counts against the shared tractor, forge or attendance limit twice.
	var k:=key(id,day,half)
	var saved_orders:=orders
	orders=orders.duplicate()
	orders.erase(k)
	var approved:=review(c,substitute,day,half,replacement,false)
	orders=saved_orders
	if not approved.ok:return approved
	var outlook:=projection(c,substitute,day,half,approved.order)
	if outlook.note!="":return C.fail(outlook.note)
	var next:Vector3i=outlook.after
	if next.y<=25 or next.z>=80:return C.fail("接替后可能停工，请另选一位同学")
	var message:="%s接过%s的%s班。"%[C.name_of(substitute),C.name_of(id),job_name(original.job)]
	if not confirm:return {"ok":true,"message":message,"projection":next}
	var asked:=id in requests
	orders[k]={"who":id,"job":"rest","day":day,"half":half,"started":false,"granted":asked,"cover":substitute}
	approved.order.covering=id
	orders[key(substitute,day,half)]=approved.order
	if asked:requests.erase(id)
	return c.done("schedule",message+"原班留空。")

func start(c,half:int) -> void:
	c.lessons.preflight(c,half)
	var vacancies:=[]
	for id:String in roster:
		if not orders.has(key(id,c.day,half)):vacancies.append(id)
		var entry_key:=key(id,c.day,half)
		var p:Dictionary=pupils[id]
		var order:Dictionary=orders.get(entry_key,{"who":id,"job":"rest","day":c.day,"half":half})
		if order.get("started",false):continue
		var reason:=qualification(c,id,order,true)
		if order.job=="sail" and not c.sea.trip.is_empty() and c.sea.trip.get("at_sea",false):reason=""
		if reason=="" and order.job!="rest":reason=c.launch(order)
		if reason!="":
			c.issue(C.name_of(id)+" · "+job_name(order.job)+"　"+reason)
			order={"who":id,"job":"rest","day":c.day,"half":half,"blocked":reason}
		order.started=true
		order.burden=load_for(c,order)
		order.skill_start=level(id,Care.skill_for(order,self))
		order.second=half==1 and p.prior=="重" and order.burden=="重"
		orders[entry_key]=order
	# If the learner changed plans or could not start, the instructor
	# has no class. Free the shift before any experience or fatigue is earned.
	for id:String in roster:
		var teacher:=entry(id,c.day,half)
		if teacher.get("job")!="tutor":continue
		var student:=entry(teacher.pupil,c.day,half)
		if student.get("job","")=="lesson" and student.get("peer","")==id and teacher.get("peer","")==teacher.pupil:continue
		var message:="学员没有开课，这班留作休息"
		orders[key(id,c.day,half)]={"who":id,"job":"rest","day":c.day,"half":half,"started":true,"burden":"休","second":false,"blocked":message}
		c.issue(C.name_of(id)+" · "+message)
	c.office.fill(c,half,vacancies)
	c.pulse("shift_start",{"half":half})

func _pressure(c,id:String,trigger:bool) -> void:
	var student:Dictionary=pupils[id]
	var person=c.resident(id)
	if person==null:return
	var recent:=Care.under_load(c,id)
	if not student.warn and (person.stress>=60 or person.mood<=40):
		student.warn=true
		c.notify(C.name_of(id)+"想换个班。检查接下来两天的工作量。")
		if id not in requests:requests.append(id)
		c.report_warning(id)
	if person.stress<60 and person.mood>40:
		student.warn=false
		requests.erase(id)
	if trigger and not student.stop and recent and (person.stress>=80 or person.mood<=25):
		student.stop=true
		student.pause=0
		student.halt_day=c.day
		for k:String in orders.keys():
			if not orders.has(k):continue
			var future:Dictionary=orders[k]
			if future.who==id and not future.get("started",false) and future.job not in ["rest","sail"]:
				if future.job in LEARNING.ROLES:c.lessons.release(c,future)
				else:orders.erase(k)
		if not c.sea.trip.is_empty() and not c.sea.trip.at_sea and id in c.sea.trip.crew:
			c.sea.cancel(c)
			c.issue("出航同学需要休养，补给与货物已退回。")
		c.issue(C.name_of(id)+"暂停接班，需要休息与一顿饭。")
		c.remember(id,"我提出了休班请求。想把手上的活儿先放一放。")

func _collective(c) -> void:
	if not strike.is_empty():return
	var stopped:=[]
	var worked:=0
	for id:String in roster:
		if Care.at_sea(c,id):continue
		if Care.recent(c.total_time(),pupils[id].last_work):worked+=1
		if pupils[id].stop:stopped.append(id)
	var threshold:=maxi(2,ceili(worked*.5))
	if stopped.size()<threshold:return
	strike_serial+=1
	strike={"day":c.day,"at":c.total_time(),"people":stopped,"agreed":false,"fed":false,
		"id":strike_serial,"active":worked,"threshold":threshold,"concerns":Care.collective(c,stopped)}
	if not c.sea.trip.is_empty() and not c.sea.trip.at_sea:
		c.sea.cancel(c)
		c.issue("暂停新的航班，船上的补给和货物全数退回。")
	c.joy=maxi(0,c.joy-5)
	c.issue("大家放下了工作。请到长桌边听听诉求。")
	var cancelled:=[]
	for k:String in orders:
		var o:Dictionary=orders[k]
		if not o.get("started",false) and o.job not in ["sail","rest"]:cancelled.append(k)
	for k in cancelled:orders.erase(k)
	strike.cancelled=cancelled.size()
	c.report_strike(stopped)

func negotiate(c,automatic:=false) -> Dictionary:
	if not automatic and c.eligible_teacher()!="":return C.fail("先返航，再到长桌边听取诉求。")
	if strike.is_empty():return C.fail("目前没有集体诉求")
	if strike.agreed:return C.fail("休整方案已经确认")
	strike.agreed=true
	strike.automatic=automatic
	strike.agreed_on=c.total_time()
	agreements+=1
	for id:String in strike.people:
		requests.erase(id)
		c.remember(id,"我们和老师商量好，先歇两班再接力。")
	return c.done("meeting","已留下两班休息和恢复餐。复工后先接轻活。")

func _recover(c) -> void:
	if not strike.is_empty() and c.total_time()-float(strike.at)>=2880.0 and not strike.agreed:
		negotiate(c,true)
		c.notify("同学代表已经安排了休整和临时餐。")
	var all_ready:=true
	var recovered:=[]
	for id:String in roster:
		var p:Dictionary=pupils[id]
		if not p.stop:continue
		if Care.needs(c,id).is_empty():recovered.append(id)
		else:all_ready=false
	if not strike.is_empty():
		if not all_ready or not strike.agreed or not strike.fed:return
		strike.finished=c.total_time()
		settlements.push_front(strike.duplicate(true))
		if settlements.size()>16:settlements.pop_back()
		for work:Dictionary in c.tasks.accepted.values():
			if work.until>0:work.until=maxi(c.day+1,int(work.until))
		strike={}
		c.notify("大家准备好复工了。头两班先不做重活。")
	for id:String in recovered:
		var p:Dictionary=pupils[id]
		p.stop=false
		p.observe=2
		p.pause=0
		requests.erase(id)
		rest_count+=1
		c.notify(C.name_of(id)+"可以重新排班了")

func finish(c,half:int) -> void:
	# The commissioning pupil must not change a simultaneous classmate's
	# recovery based on where the two happen to appear in the roster.
	var retreat:Vector3i=c.districts.rest(c)
	var actions:=[]
	for id:String in roster:
		var name_key:=key(id,c.day,half)
		var order:Dictionary=orders.get(name_key,{})
		if not order.get("started",false):continue
		orders.erase(name_key)
		var p:Dictionary=pupils[id]
		var result:Dictionary=c.complete(order) if order.job!="rest" else {"ok":true,"message":order.get("blocked","自由休息")}
		c.office.record_result(c,order,result)
		var kind:String=order.burden if result.ok else "休"
		var job:String=order.job if result.ok else "rest"
		var person=c.resident(id)
		if person==null:continue
		var before:=state_of(person)
		var portion:=1.
		if result.ok and job in FARM_JOBS:
			portion=clampf(float(result.get("ids",[]).size())/maxi(1,order.plots.size()),.0,1.)
		var doubled:bool=order.second and kind=="重" and portion>=.5 and p.prior_share>=.5
		var effect:=Care.scale(impact(kind),portion)
		if kind=="休":effect+=retreat
		if doubled:effect+=Vector3i(0,-4,6)
		_change(person,effect)
		if p.observe>0:p.observe-=1
		if job!="rest":
			if order.has("covering"):
				result.message="替"+C.name_of(order.covering)+"接班 · "+result.message
				c.partner(id,order.covering)
				c.remember(order.covering,C.name_of(id)+"替我接过了"+job_name(job)+"的工作")
			var skill:=Care.skill_for(order,self)
			learn(c,id,skill)
			p.last_work=c.total_time()
			p.worked+=1
			if half==1 and p.prior not in ["","休"]:p.last_double=c.total_time()
			if kind=="重":p.last_heavy=c.total_time()
			if job!="sail":actions.append(order)
			else:
				c._credit_practice(order)
				c.lessons.credit_work(c,order)
		else:
			if not order.has("blocked") and order.job=="rest" and not p.stop:c.tasks.news.credit(c,"free",id,str(half))
			if p.stop:p.pause+=1
			if order.get("granted",false) and p.last_rest!=c.day:
				p.last_rest=c.day
				c.adjust(id,1,"老师把答应我的空班留了下来")
				result.message="按约定休息了一班"
		var note:=Care.record(c,id,"shift",job_name(job),before,{"half":half,"job":job,"load":kind,"second":doubled,"share":portion})
		var line:={"day":c.day,"half":half,"who":id,"job":job,"kind":kind,"portion":portion,"second":doubled,
			"msg":str(result.message),"mood":note.mood,"stress":note.stress,"energy":note.energy,
			"delta_mood":note.dm,"delta_stress":note.ds,"delta_energy":note.de}
		work_log.append(line)
		if work_log.size()>224:work_log.pop_front()
		p.hist.append(line.duplicate())
		if p.hist.size()>6:p.hist.pop_front()
		p.prior=kind
		p.prior_share=portion
		person.record_event(C.clock(c.minute),str(result.message))
		if not result.ok:c.issue(C.name_of(id)+" · "+result.message)
		_pressure(c,id,job!="rest")
		if job!="rest" and job!="sail" and order.get("repeat",false) and c.day<99999:
			assign(c,id,c.day+1,half,order,false)
	_collective(c)
	_recover(c)
	c.office.settle(c,half)
	c.team_results(actions,half)
	c.pulse("shift_done",{"half":half,"worked":actions.size()})

func supper(c,has_meal:bool,served:Array=[]) -> void:
	for id:String in roster:
		var p:Dictionary=pupils[id]
		var r=c.resident(id)
		if r==null:continue
		var attended:bool=p.last_work>=(c.day-1)*1440
		var at_port:bool=c.sea.fed_today(id,c.day)
		var fed:bool=has_meal or id in served or not attended or p.stop or at_port
		var before:=state_of(r)
		var title:="晚餐" if fed else "出勤后缺餐"
		if at_port:title="随船口粮"
		elif p.stop:title="恢复餐"
		elif not attended:title="生活餐"
		elif id in served and fed and c.dining.tickets.has(id):
			_change(r,c.dining.effect_for(id))
			title=c.dining.dish_name(c.dining.tickets[id])
		_change(r,impact("餐" if fed else "饿"))
		if not fed:p.last_missed=c.total_time()
		if fed:r.hunger+=25
		if fed and id in served and c.amenity("firefly_lamp"):r.mood+=1
		Care.record(c,id,"dinner" if fed else "hungry",title,before)
		_pressure(c,id,not fed)
	_collective(c)
	if not strike.is_empty() and strike.at<c.total_time():strike.fed=true
	_recover(c)

## Release only reservations the sick student has not started. Pair lessons,
## packing orders and a waiting voyage go through their owning cancellation
## helpers so seats, escrow and the other student's paired order move together.
## A started order is evidence of work already under way and is left intact.
func _release_sick_reservations(c) -> Dictionary:
	var sick_ids:Array=[]
	for id:String in roster:
		if c.city.health.is_sick(id):sick_ids.append(id)
	var out:={"canceled":0,"trips":0,"blocked":[]}
	if sick_ids.is_empty():return out
	var trip:Dictionary=c.sea.trip
	if not trip.is_empty() and not trip.get("at_sea",false):
		var affected:=false
		for id:Variant in trip.get("crew",[]):
			if str(id) in sick_ids:affected=true;break
		if affected:
			# Whole-group preflight: sea.cancel() also erases its crew orders.
			# If any seat is already started, keep the complete original group.
			var conflict:=""
			for dt in range(int(trip.get("start",c.day)),int(trip.get("end",c.day))+1):
				for id:Variant in trip.get("crew",[]):
					for h in 2:
						var row:Dictionary=entry(str(id),dt,h)
						if not row.is_empty() and row.get("started",false):
							conflict=str(id)
							break
					if conflict!="":break
				if conflict!="":break
			if conflict=="":
				var result:Dictionary=c.sea.cancel(c)
				if result.get("ok",false):
					out.trips=int(out.trips)+1
					c.issue("病假休养 · 出航预约已撤销，补给与货物已退回。")
				else:
					out.blocked.append(str(result.get("message","航次取消失败")))
			else:
				out.blocked.append("航次仍有已开工班次，保留整组预约")
	var keys:Array=orders.keys()
	for k:Variant in keys:
		if not orders.has(k):continue
		var order:Dictionary=orders[k]
		var who:=str(order.get("who",""))
		if not who in sick_ids:continue
		if order.get("started",false) or str(order.get("job",""))=="rest":continue
		if int(order.get("day",0))<c.day:continue
		var job:=str(order.get("job",""))
		if job=="sail":
			# A live waiting trip was handled atomically above. If a trip is
			# still here it is at sea or conflicted and keeps its own protocol.
			if not c.sea.trip.is_empty():continue
			orders.erase(k)
			out.canceled=int(out.canceled)+1
		elif job in LEARNING.ROLES:
			var peer:=str(order.get("peer",""))
			var other:Dictionary=entry(peer,int(order.day),int(order.half))
			if other.get("started",false):
				out.blocked.append(C.name_of(who)+"的公开课已开工，保留原班")
				continue
			var before:=orders.size()
			c.lessons.release(c,order)
			out.canceled=int(out.canceled)+maxi(0,before-orders.size())
		elif job=="packing":
			var row:Dictionary=c.counter.booking(c,int(order.day))
			if row.is_empty() or str(row.get("who",""))!=who:
				out.blocked.append(C.name_of(who)+"的装箱单已变化，保留原班")
				continue
			var result:Dictionary=c.counter.cancel(c,int(order.day))
			if result.get("ok",false):out.canceled=int(out.canceled)+1
			else:out.blocked.append(str(result.get("message","装箱单取消失败")))
		else:
			# Unstarted field, machine, kitchen and construction seats have not
			# consumed stock or incremented held yet. Removing the seat is the
			# same rollback review() uses; a started one was protected above.
			orders.erase(k)
			out.canceled=int(out.canceled)+1
	return out

func wake(c) -> void:
	# wake_day is the attribute-application receipt. health.morning_day only
	# says the ledger was settled: a 05:59 caller may already have done that
	# while the residents still need this morning's one night-rest vector.
	if wake_day==c.day:return
	wake_day=c.day
	var newly:Array=c.city.health.advance(c)
	for id:String in roster:
		var r=c.resident(id)
		if r==null:continue
		var before:=state_of(r)
		var rest:Vector3i=c.city.recovery(c,id,c.day-1)
		_change(r,impact("夜")+rest)
		Care.record(c,id,"night","安居夜休" if rest.x>0 else "临时借宿" if rest.x<0 else "完整夜休",before)
		pupils[id].prior=""
		pupils[id].prior_share=1.
		_pressure(c,id,false)
	# Check every still-sick student, not only this morning's newly_sick list:
	# after a reload or a direct schedule mutation the cross-day lock must hold.
	_release_sick_reservations(c)
	for id:Variant in newly:
		var who:=str(id)
		var person=c.resident(who)
		if person==null:continue
		Care.record(c,who,"sick","病假休养",state_of(person),{"days":c.city.health.sick_days(who)})
		c.issue(C.name_of(who)+"今晨开始病假，已撤下未开始的排班与预约。")
	_recover(c)

func accept_rest(c,id:String) -> Dictionary:
	if id not in requests:return C.fail("暂时没有换班请求")
	var nx:=next_slot(c)
	var go:=assign(c,id,nx.x,nx.y,{"job":"rest"})
	if not go.ok:return go
	entry(id,nx.x,nx.y).granted=true
	requests.erase(id)
	return go

func save() -> Dictionary:
	return {"roster":roster.duplicate(),"pupils":pupils.duplicate(true),"orders":orders.duplicate(true),
		"log":work_log.duplicate(true),"drivers":drivers.duplicate(),"strike":strike.duplicate(true),
		"requests":requests.duplicate(),"strike_serial":strike_serial,"settlements":settlements.duplicate(true),"agreements":agreements,"rest_count":rest_count,"auto_feed":auto_feed,"wake_day":wake_day}

func restore(data:Dictionary) -> void:
	roster.clear()
	pupils.clear()
	var saved:Dictionary=C.copy_data(data.get("pupils"),{})
	for id in C.BASE_CREW+C.copy_data(data.get("roster"),[]):
		if not id is String or not enroll(id):continue
		var p:Dictionary=pupils[id]
		var row:Dictionary=C.copy_data(saved.get(id),{})
		for k:String in p:
			var v:Variant=row.get(k)
			if (p[k] is int or p[k] is float) and (v is float or v is int):p[k]=int(v)
			elif typeof(v)==typeof(p[k]):p[k]=v
		if row.get("prior_share") is float:p.prior_share=clampf(row.prior_share,0.,1.)
		p.pending=row.get("pending",false)==true
	drivers.clear()
	for id in C.copy_data(data.get("drivers"),[])+roster:
		if id in pupils and pupils[id].cert and id not in drivers:drivers.append(id)
	orders.clear()
	for o in C.copy_data(data.get("orders"),{}).values():
		if not o is Dictionary or not o.has_all(["job","who","day","half","started"]):continue
		if not o.job in JOBS or not o.who in roster:continue
		if o.job=="seminar" and not o.get("target") in C.STATIONS:continue
		o.day=C.clean_int(o.day)
		o.half=C.clean_int(o.half,0,1)
		if o.started and not o.has_all(["burden","second"]):continue
		orders[key(o.who,o.day,o.half)]=o
	work_log=C.copy_data(data.get("log"),[])
	strike=C.copy_data(data.get("strike"),{})
	if not strike.has_all(["day","people","agreed","fed","at"]):strike={}
	requests=C.copy_data(data.get("requests"),[])
	agreements=C.clean_int(data.get("agreements"))
	strike_serial=C.clean_int(data.get("strike_serial"),agreements)
	settlements=C.copy_data(data.get("settlements"),[])
	rest_count=C.clean_int(data.get("rest_count"))
	auto_feed=data.get("auto_feed",false)==true
	wake_day=C.clean_int(data.get("wake_day"),0)

## Count every person-shift once. The site holds work in progress, while
## unstarted reservations live in the timetable. Test an edit without
## altering either source, including when rescheduling the same person.
func construction_plan(c,target:String,candidate:Dictionary={}) -> Dictionary:
	if target not in c.projects:return {}
	var p:Dictionary=c.projects[target]
	var active:=int(p.held)
	var needed:=maxi(0,int(p.remaining)-active)
	var replacing:=key(candidate.who,candidate.day,candidate.half) if candidate.has_all(["who","day","half"]) else ""
	var slots:Array[int]=[]
	for id:String in orders:
		var o:Dictionary=orders[id]
		if id==replacing or o.get("started",false) or o.job!="construct" or o.get("target","")!=target:continue
		slots.append(time_slot(o.day,o.half))
	if replacing!="" and candidate.get("job","")=="construct" and candidate.get("target","")==target:
		slots.append(time_slot(candidate.day,candidate.half))
	slots.sort()
	var eta:=-1
	if needed>0 and needed<=slots.size():eta=slots[needed-1]
	elif active>0 and needed==0:eta=time_slot(c.day,int(c.minute>=840))
	return {"active":active,"pending":slots.size(),"open":maxi(0,needed-slots.size()),"surplus":maxi(0,slots.size()-needed),"eta":eta}

static func construction_status(c,plan:Dictionary) -> String:
	if plan.is_empty():return "请重新选择工程"
	if plan.open>0:return "还需排 %d 人班"%plan.open
	if plan.eta<0:return "排班已足"
	var d:=floori(plan.eta/2.)
	var date:String="今天" if d==c.day else ("明天" if d==c.day+1 else C.SEASONS[C.season(d)]+str((d-1)%14+1)+"日")
	var result:String="预计"+date+(" 12:00" if plan.eta%2==0 else " 18:00")+" 完工"
	if plan.surplus>0:result+="，多排 %d 班"%plan.surplus
	return result

## A suggestion is a transaction. Never displace a player order, count a
## cancelled seat twice, or silently hand a vehicle to a substitute.
func suggest(c,day:int,group:String,task:String,crop:String) -> Array:
	var plan:=[]
	var start_at:=next_slot(c)
	if day<start_at.x or day>c.day+3 or not strike.is_empty():return plan
	var placed:=workers_in(day)
	var simulated:=orders.duplicate(true)
	var rankings:Dictionary={}
	var remaining:Dictionary={}
	for k in c.projects:remaining[k]=construction_plan(c,k).open
	var available_water:=0
	var to_harvest:=0
	var empty:=0
	var future_irrigation:Array=c.farm.water_report(c,day).groups.get(group,[])
	for field in c.farm.members(group):
		var p:Dictionary=c.farm.plots[field]
		if p.ready or (day>c.day and p.age+1>=p.days and p.days>0 and p.wet):to_harvest+=1
		if p.crop=="":empty+=1
		if day==c.day:
			if not p.wet and not p.prewater:available_water+=1
		elif field not in future_irrigation and not p.prewater and (group=="glass" or c.forecast(day)!="rainy"):available_water+=1
	for half in 2:
		if day==start_at.x and half<start_at.y:continue
		var queue:=[]
		match task:
			"gather":queue=["wood","stone","stone","wood"] if half==0 else ["stone","wood"]
			"fields":
				if half==0 and to_harvest>0:queue.append("harvest")
				if half==1:queue.append("sow")
				for i in 4:
					if available_water>0:queue.append("water")
					if to_harvest>0:queue.append("harvest")
					if empty>0:queue.append("sow")
			"works":
				for name in remaining:
					for j in maxi(0,remaining[name]):queue.append("construct")
				queue+=["wood","stone"]
			"water":
				for i in 5:queue.append("water")
			"harvest":
				for i in 5:queue.append("harvest")
			"rest":continue
		for job:String in queue:
			if (job=="water" and available_water<1) or (job=="harvest" and to_harvest<1) or (job=="sow" and empty<1):continue
			var target:=""
			if job=="construct":
				for name in remaining:
					if remaining[name]>0:target=name;break
				if target=="":continue
			if job=="sow" and c.farm.seed_issue(c,crop,group)!="":continue
			var skill:String=JOBS[job][1]
			var selected:={}
			var best_fit:=-999
			for who:String in roster:
				if not entry(who,day,half).is_empty():continue
				if who not in placed and placed.size()>=c.staff_limit():continue
				var order:={"job":job,"who":who,"day":day,"half":half,"started":false,"group":group,"crop":crop,"target":target}
				if qualification(c,who,order)!="":continue
				var preview:=projection(c,who,day,half,order)
				if preview.note!="":continue
				var next:Vector3i=preview.after
				if next.x<16 or next.z>=72 or next.y<=32:continue
				var fit:=level(who,skill)*10+int(C.student_interest(who)==skill)*16-int(rankings.get(who,0))*20+floori(next.y/8.)-floori(next.z/6.)
				if fit>best_fit:
					best_fit=fit
					selected=order
					selected.load=load_for(c,order)
					selected.projection=[next.x,next.y,next.z]
			if selected.is_empty():continue
			var who:String=selected.who
			var ability:=4+floori(level(who,skill)/2.)*2+2*int(c.steward(group)==who)
			match job:
				"construct":remaining[target]-=1
				"water":available_water-=ability
				"harvest":
					if half==0:rankings.ready=int(rankings.get("ready",0))+mini(to_harvest,ability)
					to_harvest-=ability
				"sow":empty-=ability
			if who not in placed:placed.append(who)
			rankings[who]=int(rankings.get(who,0))+1
			orders[key(who,day,half)]=selected
			plan.append(selected)
		if half==0:empty=maxi(0,empty)+int(rankings.get("ready",0))
	orders=simulated
	return plan

func apply_suggestion(c,draft:Array) -> Dictionary:
	if draft.is_empty():return C.fail("没有需要填入的空班")
	var snapshot:=orders.duplicate(true)
	for entry_data:Dictionary in draft:
		var result:=assign(c,entry_data.who,entry_data.day,entry_data.half,entry_data,false)
		if not result.ok:
			orders=snapshot
			return result
	return c.done("suggest","已安排 %d 个空班，保留了原有班表"%draft.size())
