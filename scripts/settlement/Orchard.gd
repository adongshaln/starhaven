extends "res://scripts/settlement/Grove.gd"
## The orchard uses the existing teacher clock and real farm crew. Reserve
## actual bins when a shift starts. Only the confirmed work earns experience.
const MINUTES:={"water":7,"harvest":10,"dust":9,"manure":6,"prune":15,"drip":18}
const ACTIONS:={"water":"浇树","harvest":"摘果","dust":"手工授粉","manure":"追肥","prune":"整枝","drip":"装根滴管"}

func issue(t,id:String,task:String,finishing:=false) -> String:
	if not id in trees or not id in t.layout.pieces:return "这株树不在园里。"
	if task not in MINUTES:return "没有这项园艺工作。"
	if t.staff.field_locked(id):return "同学正在照料这株树，等她收工再操作。"
	var p:Dictionary=trees[id]
	var s:=phase(p,t.day)
	match task:
		"harvest":
			if not p.ripe:return "果子还没熟。"
			if t.sea.free_bins(t)<p.ripe:return "仓位不足，这批果子会保留在树上。"
		"water":
			if p.wet:return "今天已经浇过了。"
			if not needs(p,t.day):return "休眠、养树或成熟期间无需再浇水。"
		"dust":
			if s!="flower":return "要等到花期才能授粉。"
			if p.pollinated:return "这一批果实已经授过粉。"
		"manure":
			if s not in ["flower","green"]:return "开花和青果期间可以追肥。"
			if p.fertile:return "这一批已经施过肥。"
			if t.items.humus<1:return "缺一份堆肥。"
		"prune":
			if p.age<C.FRUIT[p.crop].nursery:return "幼树还需要养根。"
			if s not in ["leaf","winter"]:return "长成后趁养树期或冬眠时整枝。"
			if p.trained>0:return "树冠已经修好，每批果实多一份。"
		"drip":
			if p.drip>0:return "根滴管已安装。"
			if not t.active("well"):return "请先放回引水井。"
			if t.staff.best("水利")<2:return "先让一位同学学到水利 2 级。"
			if not t.farm.beds(t,region(t.layout.pieces[id])):return "这片果园还未接通支渠。"
			if t.missing(DRIP)!="":return t.missing(DRIP)
	if not finishing:
		if t.eligible_teacher()!="":return t.eligible_teacher()
		var end:float=t.minute+minutes(t,task)
		if end>(1320. if task in ["harvest","drip","prune"] else 1080.):
			return "请在 22 时前完成。" if task in ["harvest","drip","prune"] else "请在 18 时前照料，明天也可以继续。"
		if not t.sea.trip.is_empty() and t.sea.trip.start==t.day and not t.sea.trip.delivery and t.minute<=480. and end>=480.:
			return "快到出航时间了，请先登船。"
	return ""

static func minutes(t,task:String) -> int:
	if task=="water" and t.copper_can:return 4
	return int(MINUTES.get(task,0))

func manual(t,id:String,task:String) -> Dictionary:
	if t.engine==null or not t.manual_order.is_empty():return C.fail("老师正在作业。")
	var why:=issue(t,id,task)
	if why!="":return C.fail(why)
	var duration:=minutes(t,task)
	t.manual_order={"id":id,"job":"orchard","op":task,"when":t.total_time()+duration,"duration":duration}
	t.manual_result={}
	t.engine.jump_to_hour((t.minute+duration)/60.)
	if not t.manual_order.is_empty():t._manual_end()
	if not t.manual_result.ok:return t.manual_result
	var result:Dictionary=t.manual_result
	return t.done("manual",result.message+"　·　%d 分钟"%duration,{"job":task,"ids":[id],"minutes":duration,"crop":result.crop,"n":result.n,"tree":true})

func tend(t,id:String,task:String,worker:="") -> Dictionary:
	var reason:=issue(t,id,task,true)
	if reason!="":return C.fail(reason)
	var p:Dictionary=trees[id]
	var count:=0
	var label:String=ACTIONS[task]+"完成"
	match task:
		"water":
			water(p,"hand" if worker=="" else worker)
			t.ledger.tree_water+=1
			label="给"+C.name_of(p.crop)+"树浇好了水。"
		"dust":
			p.pollinated=true
			label="花粉已经落在花心，这批果实的品质升一级。"
		"prune":
			p.trained=t.day
			label="树冠修整好了，此后每批能多收一份。"
		"drip":
			t.pay(DRIP)
			p.drip=t.day+1
			label="根滴管明早启用，优先保证田畦和温室供水。"
		"manure":
			t.pay({"humus":1})
			p.fertile=true
			label="施下一份堆肥，这批果实的品质升一级。"
		"harvest":
			count=p.ripe
			t.farm.deposit(p.crop,count,p.grade)
			var r:=record(p.crop)
			if r.total==0:
				r.first=t.day
				t.book.note("orchard/"+p.crop,t.day,"第一篮"+C.name_of(p.crop),"第一次在镇上的果园里收下了 %d 份%s%s。"%[count,C.GRADES[p.grade],C.name_of(p.crop)])
			r.total+=count
			if p.grade>0:r.fine+=count
			if p.grade==2:r.perfect+=count
			label="摘下%s%s ×%d"%[C.GRADES[p.grade],C.name_of(p.crop),count]
			t.ledger.fruit+=count
			t.ledger.harvest+=count
			t.ledger.crops[p.crop]=int(t.ledger.crops.get(p.crop,0))+count
			t.harvests+=count
			if t.sea.away():t.sea.trip.harvest+=count
			p.picked+=count
			p.batches+=1
			p.last=t.day
			p.growth=0
			p.ripe=0
			p.grade=0
			p.pollinated=false
			p.fertile=false
			p.eligible=false
			if t.weather=="rainy" and t.minute>=360. and t.minute<1080. and needs(p,t.day):water(p,"rain")
	rev+=1
	return {"ok":true,"message":label,"n":count,"crop":p.crop}

func plan(t,order:Dictionary,now:=true) -> Dictionary:
	var group:String=order.get("group","")
	var actor:String=order.get("who","")
	var limit:=4+int(t.staff.level(actor,"农艺")>=2)+int(t.staff.level(actor,"农艺")>=4)
	var room:int=t.sea.free_bins(t)
	var slots:=0
	var targets:=[]
	var jobs:={}
	var reason:="这里暂时没有可采摘、要补水或要授粉的果树。"
	var people:=active(t,group)
	for op in ["harvest","water","dust"]:
		for id in people:
			if targets.size()>=limit:break
			if id in targets or (now and id==t.manual_order.get("id","")):continue
			if issue(t,id,op,true)!="":
				if op=="harvest" and trees[id].ripe and trees[id].ripe>room:reason="预留仓位不够，先腾出粮仓。"
				continue
			if op=="harvest":
				if slots+trees[id].ripe>room:continue
				slots+=trees[id].ripe
			if op=="dust" and not neighbors(t,id,true).is_empty():continue
			jobs[id]=op
			targets.append(id)
	if targets.is_empty():return C.fail(reason)
	return {"ok":true,"message":"","plots":targets,"tree_ops":jobs,"incoming":slots,"limit":limit}

func launch(t,order:Dictionary) -> String:
	var work:=plan(t,order)
	if not work.ok:return work.message
	for key in ["plots","tree_ops","incoming"]:order[key]=work[key]
	return ""

func finish(t,order:Dictionary) -> Dictionary:
	var ids:=[]
	var total:=0
	var wet:=0
	var pollen:=0
	for id:String in order.get("plots",[]):
		var op:String=order.get("tree_ops",{}).get(id,"")
		if op not in ["harvest","water","dust"]:continue
		var result:=tend(t,id,op,order.who)
		if not result.ok:continue
		if op=="water" and t.staff.level(order.who,"农艺")>=2 and phase(trees[id],t.day)=="flower" and not trees[id].pollinated:
			trees[id].pollinated=true
			pollen+=1
		ids.append(id)
		total+=int(result.n)
		wet+=int(op=="water")
		pollen+=int(op=="dust")
	if ids.is_empty():return C.fail("没有需要照料的果树，改为休息。")
	var summary:="果园　采果 %d 份，浇树 %d 株，授粉 %d 株"%[total,wet,pollen]
	t.ledger.affairs.append(C.name_of(order.who)+"　"+summary)
	t.pulse("orchard_work",{"ids":ids,"tree_ops":order.tree_ops})
	return {"ok":true,"ids":ids,"n":total,"message":summary}
