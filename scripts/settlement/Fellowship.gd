extends "res://scripts/settlement/Evening.gd"

const Intervals=preload("res://scripts/settlement/story/Intervals.gd")
const TOPICS:={"hello":"一起聊聊","quiet":"陪她安静坐坐","thanks":"今天辛苦了","last_two":"看看今晚的汤","late":"收起今晚的账本"}

func _free_interval(id:String,length:int) -> String:
	if not id in staff.roster:return "同学还没有来镇上"
	if eligible_teacher()!="":return eligible_teacher()
	if minute<360 or minute+length>=1440:return "已经很晚了，等天亮再见面吧。"
	if School.Care.at_sea(self,id):return "她还在船上"
	if staff.is_busy(id) and staff.active_job(id).job!="rest":return "她在工作，收工后再来吧"
	if minute<480 and minute+length>=480 and not sea.trip.is_empty() and sea.trip.start==day:return "马上要开船了，返航后再见吧"
	for half in 2:
		var bell:=480 if half==0 else 840
		if minute>bell or minute+length<bell:continue
		if staff.entry(id,day,half).get("job","rest")!="rest":return "还有 %d 分钟就要开班了，收工后再见吧。"%maxi(0,bell-floori(minute))
	return ""

func conversation_topics(id:String) -> Array:
	if not id in staff.roster:return []
	if minute>=1320:return ["late"]
	var p:Dictionary=staff.pupils[id]
	if p.warn or p.stop:return ["quiet"]
	var topics:=[]
	if flags.get("simple_soup",0)==day and pots>0:topics.append("last_two")
	if p.last_work>=(day-1)*1440:topics.append("thanks")
	topics.append("hello")
	return topics

func visit_issue(id:String) -> String:
	var err:=_free_interval(id,15)
	if err!="":return err
	if ("visit/"+id) in affinity_gains:return "今天已经谈过心了，明天再见吧。"
	return ""

func visit(id:String,topic:="") -> Dictionary:
	var issue:=visit_issue(id)
	if issue!="":return C.fail(issue)
	var options:=conversation_topics(id)
	if topic=="":topic=options.front()
	if not topic in options:return C.fail("现在不适合谈这个话题")
	var key:="visit/"+id
	affinity_gains[key]=1
	engine.jump_to_hour((minute+15.)/60.)
	var r=resident(id)
	var before:=School.state_of(r)
	r.mood+=4
	r.stress-=3
	r.social+=5
	School.Care.record(self,id,"talk","和老师谈心",before)
	staff._pressure(self,id,false)
	staff.pupils[id].talks+=1
	var n:=adjust(id,2,TOPICS[topic])
	tasks.news.credit(self,"chat",id)
	Intervals.chat(self,id,topic,n)
	return done("visit",C.name_of(id)+"　心情 +%d　信任 +%d"%[roundi(r.mood)-before.y,n],{"scene":"moment/%s/%d"%[id,day]})

func personal_issue(id:String) -> String:
	if not id in staff.roster:return "请先邀请她"
	var p:Dictionary=staff.pupils[id]
	if p.outing>0:return "已经留在镇志里，可以回放"
	if affinity(id)<5:return "信任达到 5 后可以邀约"
	var info:Array=Intervals.moment_of(id)
	if id=="arisu_maid" and harvests<1:return "先收获一畦作物"
	if id=="hina_dress" and pots<1:return "准备好晚餐后，再一起坐坐"
	if info[1] in ["river","garden"] and weather=="rainy":return "今天有雨，等晴一点再去户外"
	if p.stop or not staff.strike.is_empty():return "先听听她的休整请求"
	if minute<info[3] or minute>info[4]:return "%s 到 %s 之间比较合适"%[C.clock(info[3]),C.clock(info[4])]
	return _free_interval(id,30)

func share_time(id:String) -> Dictionary:
	var issue:=personal_issue(id)
	if issue!="":return C.fail(issue)
	var p:Dictionary=staff.pupils[id]
	p.outing=day
	engine.jump_to_hour((minute+30.)/60.)
	var person=resident(id)
	var before:=School.state_of(person)
	person.mood+=7
	person.stress-=5
	person.social+=9
	var label:String=Intervals.moment_of(id)[0]
	School.Care.record(self,id,"outing",label,before)
	staff._pressure(self,id,false)
	var reward:=adjust(id,4,label)
	Intervals.outing(self,id)
	return done("outing",label+"　信任 +%d"%reward,{"scene":"activity/"+id})

func class_issue(id:String) -> String:
	if minute<840 or minute>1050:return "14:00 至 17:30 可以一起去教室"
	if staff.entry(id,day,1).get("job","rest")!="rest":return "请给她留出一个空闲的下午"
	for shift:Dictionary in staff.work_log:
		if shift.who==id and shift.day==day and shift.half==1 and shift.job!="rest":return "今天下午已经上过班了"
	return _free_interval(id,30)

func attend_class(id:String) -> Dictionary:
	if not "W03" in tasks.accepted or tasks.accepted.W03.who!=id:return C.fail("还没有接到这份心愿")
	var err:=class_issue(id)
	if err!="":return C.fail(err)
	engine.jump_to_hour((minute+30.)/60.)
	Intervals.after_school(self,id)
	var outcome:=tasks.finish(self,"W03")
	outcome.scene="ST13"
	return outcome

func mentorship_issue(id:String,skill:String) -> String:
	if id not in staff.roster or not skill in C.SKILLS:return "请先选一门课程"
	if affinity(id)<20:return "信任达到 20 后可以一起定计划"
	var p:Dictionary=staff.pupils[id]
	if p.stop:return "等她休息好再商量"
	if not p.study.is_empty():return "先完成当前计划"
	if skill in p.graduated:return "这一科已经结业"
	if eligible_teacher()!="":return eligible_teacher()
	return ""

func start_study(id:String,skill:String) -> Dictionary:
	var problem:=mentorship_issue(id,skill)
	if problem!="":return C.fail(problem)
	staff.pupils[id].study={"skill":skill,"start":day,"progress":0,"last":0}
	remember(id,"约好用三个不同的工作日完成"+skill+"研修。")
	return done("study",C.name_of(id)+"开始了"+skill+"研修，完成 3 天实作可以结业。")

func stop_study(id:String) -> Dictionary:
	if not id in staff.roster or staff.pupils[id].study.is_empty():return C.fail("没有进行中的研修")
	if eligible_teacher()!="":return C.fail(eligible_teacher())
	staff.pupils[id].study.clear()
	return done("study","已结束研修。已经学到的经验会保留。")

func _credit_practice(order:Dictionary) -> void:
	var id:String=order.who
	var p:Dictionary=staff.pupils[id]
	if p.study.is_empty():return
	var plan:Dictionary=p.study
	if plan.last>=day or School.Care.skill_for(order,staff)!=plan.skill:return
	plan.last=day
	plan.progress+=1
	if plan.progress<3:
		notify("%s · %s研修 %d / 3 天"%[C.name_of(id),plan.skill,plan.progress])
		return
	var skill:String=plan.skill
	p.graduated[skill]=day
	p.study={}
	var bonus:=2+int(amenity("study_desk"))
	staff.learn(self,id,skill,bonus,false)
	adjust(id,2,skill+"研修结业")
	var title:=C.name_of(id)+" · "+skill+"研修结业"
	ledger.affairs.append(title)
	book.note("study/"+id+"/"+skill,day,title,"我们在三天的空格里各盖了一枚小章。"+skill+"经验额外增加了 %d 点，证照仍须参加本人的实考。"%bonus)
	notify(title+"　经验 +%d"%bonus)

func steward(group:String) -> String:
	if group in ["","loan"]:return ""
	for id:String in staff.roster:
		if staff.pupils[id].district==group and affinity(id)>=60:return id
	return ""

func appoint(id:String,group:String) -> Dictionary:
	if not id in staff.roster:return C.fail("不在同学录里")
	if eligible_teacher()!="":return C.fail(eligible_teacher())
	if group=="":
		staff.pupils[id].district=""
		layout.revision+=1
		return done("steward","已卸下负责的田区")
	if group=="loan" or not group in farm.groups():return C.fail("请指定一处正式田区")
	if affinity(id)<60:return C.fail("信任达到 60 才能担任负责人")
	if staff.pupils[id].stop:return C.fail("还在休养中")
	for who in staff.roster:
		if staff.pupils[who].district==group and who!=id:return C.fail(C.name_of(who)+"正在负责这里，请先解除原委任")
	staff.pupils[id].district=group
	layout.revision+=1
	return done("steward",C.name_of(id)+"负责"+Fields.region_name(group)+"，本人手工作业上限增加两畦。")
