extends "res://scripts/settlement/Homestead.gd"

const Drive=preload("res://scripts/settlement/DriveGrid.gd")
var manual_order:Dictionary={}
var manual_result:Dictionary={}
var crew_aftercare:=[]
var exhausted_jobs:=[]
var repaid_days:Dictionary={}

func smart_for(id:String) -> String:
	var suggested:=farm.suggested(self,id)
	if suggested=="sow" and farm.plots[id].group in rotation.plans:
		return "calendar" if rotation.next_seed(self,id)!="" else "inspect"
	return suggested

func direct_issue(id:String,job:String,crop:String) -> String:
	if eligible_teacher()!="":return eligible_teacher()
	if staff.field_locked(id):return "这畦已由同学接手，收工再来看看"
	if job=="calendar":
		crop=rotation.next_seed(self,id)
		if crop=="":return "这畦目前没有播种安排"
		job="sow"
	return farm.issue(self,id,job,crop)

## The teacher commits to just one bed. The bell can ring during the
## action, so _manual_end validates reservations and the rotation again.
func manual_quote(ids:Array,job:String,crop:="") -> Dictionary:
	if ids.size()!=1 or not ids[0] is String or ids[0] not in farm.plots:return C.fail("请只选一畦田")
	if job not in ["water","harvest","sow","fertilize","calendar"]:return C.fail("没有这种操作")
	var id:String=ids[0]
	if crop=="":crop=farm.selected
	var issue:=direct_issue(id,job,crop)
	if issue!="":return C.fail(issue)
	if job=="calendar":crop=rotation.next_seed(self,id)
	var duration:=4 if job=="water" and copper_can else 5
	var cost:=int(C.CROPS[crop].seed) if job in ["sow","calendar"] else 0
	return {"ok":true,"ids":[id],"job":job,"crop":crop,"cost":cost,"minutes":duration,"at":minute+duration,"message":""}

func manual(ids:Array,job:String,crop:="") -> Dictionary:
	if ids.size()!=1 or not ids[0] is String:return C.fail("老师一次只能照料一畦田")
	return manual_one(ids[0],job,crop)

func manual_one(id:String,job:String,crop:="") -> Dictionary:
	if engine==null or not manual_order.is_empty():return C.fail("正在作业")
	var quote:=manual_quote([id],job,crop)
	if not quote.ok:return quote
	if not sea.trip.is_empty() and not sea.trip.at_sea and sea.trip.start==day and minute<=480 and quote.at>=480 and not sea.trip.delivery:
		return C.fail("已经到了出航时间，请先登船")
	var calendar:=job=="calendar"
	if calendar:job="sow"
	manual_order={"id":id,"job":job,"seed":quote.crop,"calendar":calendar,"when":total_time()+quote.minutes,"duration":quote.minutes}
	manual_result={}
	engine.jump_to_hour(quote.at/60.0)
	if not manual_order.is_empty():_manual_end()
	var result:=manual_result
	if not result.ok:return result
	return done("manual",result.message+"　·　%d 分钟"%quote.minutes,{"job":job,"ids":[id],"plot":id,"crop":result.crop,"minutes":quote.minutes,"n":result.n,"count":1})

func _manual_end() -> void:
	if manual_order.is_empty():return
	var o:Dictionary=manual_order
	manual_order={}
	ledger.teacher+=int(o.duration)
	if o.job=="orchard":
		manual_result=orchard.tend(self,o.id,o.op)
		return
	if o.get("calendar",false) and rotation.next_seed(self,o.id)!=o.seed:
		manual_result=C.fail("轮作进度已经更新，这畦留到下次处理。")
		return
	var reason:=direct_issue(o.id,o.job,o.seed)
	if reason!="":manual_result=C.fail(reason);return
	manual_result=farm.apply_job(self,o.id,o.job,o.seed)
	if manual_result.ok:_after_plot(manual_result)

func _after_plot(info:Dictionary) -> void:
	rotation.worked(self,info)
	var who:String=info.worker
	var id:String=info.plot
	var job:String=info.kind
	if job=="harvest":
		tasks.news.credit(self,"harvest",who,id)
		if info.crop=="wheat":flags.wheat=day
		ledger.crops[info.crop]=int(ledger.crops.get(info.crop,0))+int(info.n)
		if sea.away():sea.trip.harvest+=int(info.n)
		if who!="":
			flags.worker_harvest=day
			tasks.early_harvests[id]={"day":day,"who":who}
		else:tasks.early_harvests.erase(id)
		if id in pending_retire and farm.plots[id].crop=="":
			if sea.away():crew_aftercare.append(id)
			else:remove(id)
		if id=="loan":reconcile_loan()
	if job=="water":
		if who=="":ledger.hand+=1
		else:ledger.student+=1
	if who!="" and job=="sow":
		flags.worker_sow=day
		if id in tasks.early_harvests:
			var last:Dictionary=tasks.early_harvests[id]
			if last.who!=who and day-last.day<=1:tasks.relay[id]=true
			tasks.early_harvests.erase(id)
	if job in ["care","water"] and "W02" in tasks.accepted and tasks.accepted.W02.who==who:tasks.accepted.W02.earned+=1
	tasks.check(self)

func machine_limit(group:String) -> int:
	return 8 if group.begins_with("n") and Board.lot_type(int(group.substr(1)))==2 else 16

func road_plan(group:String,board:Board=null) -> Dictionary:
	if not group.begins_with("n"):return C.fail("农机只能进入北原的田区。")
	return Drive.new().plan(layout if board==null else board,farm.members(group),machine_limit(group))

func field_plan(order:Dictionary,working:=true) -> Dictionary:
	var who:String=order.who
	var job:String=order.job
	var seed:String=order.get("crop",farm.selected)
	var group:String=order.get("group","garden")
	var action:String={"reap":"harvest","plant":"sow"}.get(job,job)
	var spending:=maxi(0,points-int(order.get("min_cash",0)))
	var machine:bool=job in School.MACHINES
	var plots:=farm.members(group)
	if machine and not group.begins_with("n"):return C.fail("机耕只接北原的连片田")
	if machine and job=="plant" and (seed not in C.CROPS or C.CROPS[seed].machine<1):return C.fail("这种作物无法机播")
	if job=="fieldwork":
		for op in ["harvest","water","sow"]:
			for id in plots:
				if working and staff.field_locked(id):continue
				if op=="water" and farm.plots[id].crop=="":continue
				if farm.issue(self,id,op,seed,true)=="":action=op;break
			if action!="fieldwork":break
	if action=="sow" and farm.seed_issue(self,seed,group)!="":return C.fail(farm.seed_issue(self,seed,group))
	var skill:="水利" if action=="water" else "农艺"
	var rank:=staff.level(who,skill)
	var maximum:=4+2*floori(rank/2.0)
	if group!="" and staff.pupils.get(who,{}).get("district","")==group and affinity(who)>=60:maximum+=2
	var fee:=0
	if machine:
		maximum=machine_limit(group)
		fee=(20 if staff.level(who,"机械")>=4 else 24)-districts.savings(self)
	if not machine and int(order.get("count",0))>0:maximum=mini(maximum,order.count)
	var picked:=[]
	var price:=int(C.CROPS[seed].seed) if action=="sow" else 0
	var room:=capacity()-farm.count()-sea.inbound()
	for active_order:Dictionary in staff.orders.values():
		if working and active_order.get("started",false):room-=int(active_order.get("incoming",0))
	var incoming:=0
	var track:={}
	var weights:={}
	var reason:="没有合适的目标田"
	var fallback:=[]
	for id in plots:
		if working and staff.field_locked(id):continue
		if action=="sow" and order.get("calendar",false) and rotation.next_seed(self,id)!=seed:continue
		var err:=farm.issue(self,id,action,seed,true)
		if err!="":
			reason=err
			continue
		var p:Dictionary=farm.plots[id]
		if action=="water" and (p.crop=="" or p.ready):
			if order.get("repeat",false) or order.get("dry_only",false):continue
			fallback.append(id)
			continue
		if action=="harvest":
			if machine and C.CROPS[p.crop].machine<2:reason="有不适合机收的作物";continue
			var yield_amount:=int(C.CROPS[p.crop]["yield"])+int(p.crop=="wheat" and has_perk("harvest"))
			if machine:weights[id]=yield_amount
			else:
				if incoming+yield_amount>room:reason="仓库余量不足";continue
				incoming+=yield_amount
		if action=="sow" and order.get("wet_only",false) and not p.wet and not (weather=="rainy" and p.group!="glass"):continue
		if machine and action=="sow":weights[id]=price
		if not machine and fee+price*(picked.size()+1)>spending:reason="作业费或种子费不足";break
		picked.append(id)
		if picked.size()>=maximum and not machine:break
	if action=="water" and picked.size()<maximum:picked.append_array(fallback.slice(0,maximum-picked.size()))
	if machine:
		if picked.size()<8:return C.fail("需要至少八畦连片的适用田。"+reason)
		if spending<fee:return C.fail("还差 %d 点作业费。"%(fee-spending))
		var budget:=room if job=="reap" else spending-fee
		var route:=Drive.new().plan(layout,picked,maximum,weights,budget)
		if not route.ok:return route
		picked=route.plots
		track=route.drive
		incoming=route.taken if job=="reap" else 0
	if picked.is_empty():return C.fail(reason)
	return {"ok":true,"drive":track,"plots":picked,"operation":action,"seed":seed,"fee":fee,"seed_sum":price*picked.size(),"incoming":incoming,"message":""}

func launch_fields(order:Dictionary) -> String:
	var plan:=field_plan(order)
	if not plan.ok:return plan.message
	for k in ["plots","operation","seed","fee","seed_sum","incoming"]:order[k]=plan[k]
	if not plan.drive.is_empty():order.drive=plan.drive
	points-=int(order.seed_sum)
	if order.fee>0:pay({"cost":order.fee})
	return ""

func finish_fields(order:Dictionary) -> Dictionary:
	var list:Array=order.plots
	var op:String=order.operation
	var successful:=[]
	var amount:=0
	var consumed:=0
	for id in list:
		var info:=farm.apply_job(self,id,op,order.seed,order.who,true,true)
		if not info.ok:continue
		if successful.is_empty():order.first_crop=info.crop
		successful.append(id)
		if op=="sow":consumed+=int(C.CROPS[order.seed].seed)
		_after_plot(info)
		amount+=info.n
	points+=int(order.seed_sum)-consumed
	if successful.is_empty():
		points+=int(order.fee)
		ledger.refund+=int(order.fee)
		return C.fail("田况有变，已返还费用")
	if order.job in School.MACHINES:
		if not flags.has("driver"):
			book.note("driver",day,"第一班机耕",C.name_of(order.who)+"独立完成了 "+str(successful.size())+" 畦作业。")
		flags.driver=order.who
		tasks.paths.record_drive(self,order,successful.size(),amount)
	var report:="%s %d 畦"%[School.job_name(order.job),successful.size()]
	if op=="harvest":report+="，入仓 ×%d"%amount
	return done("field_work",report,{"ids":successful,"worker":order.who,"job":op,"n":amount})
