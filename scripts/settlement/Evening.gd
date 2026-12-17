extends "res://scripts/settlement/DailyWork.gd"
## A voluntary, loss-making fallback for a missed production window. Never
## considered by automatic scheduling. It cannot mature a crop retroactively.
const AID:={"water":"为明天预浇","flour":"补磨一批面粉","bread":"补烤一炉面包"}

func evening_work(id:String,op:String,group:String,act:=false) -> Dictionary:
	if not id in staff.roster or op not in AID:return C.fail("无效轮值")
	if eligible_teacher()!="":return C.fail(eligible_teacher())
	if minute<1080. or minute>=1260.:return C.fail("晚间轮值只在 18:00 到 21:00 之间接受报名。")
	if ledger.overtime>=2:return C.fail("今天已经有两位同学留下，明天再继续吧。")
	if not staff.strike.is_empty():return C.fail("正在休整，暂停轮值。")
	var p:Dictionary=staff.pupils[id]
	var r=resident(id)
	if p.stop or p.warn or p.observe>0 or r.mood<=40 or r.stress>=60 or r.energy<40:return C.fail("今天想早点歇一歇")
	if p.extra_day>0 and floori((int(p.extra_day)-1)/7.)==floori((day-1)/7.):return C.fail("这周已经参加过轮值")
	if sea.fed_today(id,day):return C.fail("今天参加了出航，先休息")
	if id not in staff.workers_in(day) and staff.workers_in(day).size()>=staff_limit():return C.fail("今天出勤名额已满")
	var impact:=School.impact("急")
	var start:=School.state_of(r)
	var after:=start+impact
	if after.y<=40 or after.z>=60 or affinity(id)<-20:return C.fail("今天想把时间留给自己")
	var issue:=staff.qualification(self,id,{"job":op,"group":group},true)
	if issue!="":return C.fail(issue)
	var proposal:={}
	var message:=""
	var ids:=[]
	if op=="water":
		if not farm.beds(self,group):return C.fail("不接远途提水，只给通水畦预浇")
		if forecast(day+1)=="rainy" and group!="glass":return C.fail("明早有雨，露天田不用轮值")
		var served:=farm.water_report(self,day+1)
		for target in farm.members(group):
			var field:Dictionary=farm.plots[target]
			if target in served.ids or field.prewater or field.crop=="" or field.ready:continue
			if field.eligible and field.age+1>=field.days:continue
			if farm.issue(self,target,op)!="":continue
			ids.append(target)
			if ids.size()>=4:break
		if ids.is_empty():return C.fail("本区没有需要预浇的幼苗")
		message="为明天预浇 %d 畦"%ids.size()
	else:
		proposal=process_plan(op,id,1)
		if not proposal.ok:return proposal
		message=proposal.message
	if not act:return {"ok":true,"message":message,"before":start,"after":after,"ids":ids}
	if op=="water":
		for target:String in ids:
			var result:=farm.apply_job(self,target,"water","",id,false)
			if result.ok:_after_plot(result)
	else:
		pay(proposal.price)
		grant(proposal.output)
	engine.jump_to_hour((minute+60.)/60.)
	School._change(r,impact)
	p.last_overtime=total_time()
	p.last_work=total_time()
	p.extra_day=day
	ledger.overtime+=1
	joy=maxi(0,joy-2)
	var event:=School.Care.record(self,id,"overtime",AID[op],start,{"job":op})
	var line:={"day":day,"half":2,"who":id,"job":op,"kind":"急","msg":message,"mood":event.mood,"energy":event.energy,
		"stress":event.stress,"delta_mood":event.dm,"delta_stress":event.ds,"delta_energy":event.de}
	staff.work_log.append(line)
	if staff.work_log.size()>224:staff.work_log.pop_front()
	p.hist.append(line.duplicate())
	if p.hist.size()>6:p.hist.pop_front()
	staff._pressure(self,id,true)
	staff._collective(self)
	remember(id,"今晚我留下来帮忙，"+message+"。")
	return done("evening",C.name_of(id)+"完成轮值 · "+message+"　幸福 −2")
