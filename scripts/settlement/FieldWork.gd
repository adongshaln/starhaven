extends "res://scripts/settlement/Homestead.gd"

const Drive=preload("res://scripts/settlement/DriveGrid.gd")
var manual_order:Dictionary={}
var manual_result:Dictionary={}
var crew_aftercare:=[]
var exhausted_jobs:=[]
var repaid_days:Dictionary={}

## A moved plot keeps its mailing address. Water follows the actual long
## axis of the beds. Use the same two-cell channel tolerance as perimeter
## fences, but never pour across a wall or a building in the channel.
func _free_channel(a:Dictionary,b:Dictionary,axis:int) -> bool:
	var left:=Board.bounds(a)
	var right:=Board.bounds(b)
	for x in range(left.end[axis],right.position[axis]):
		for y in range(left.position[1-axis],left.end[1-axis]):
			var cell:=Vector2i(x,y) if axis==0 else Vector2i(y,x)
			var other:=layout.item_at(a.zone,cell)
			if other!="" and layout.pieces[other].kind!="tile":return false
	return true

func field_rows(group:String) -> Array:
	var ids:=farm.members(group)
	var rows:=[]
	# Indoor plots and the borrowed bed have no movable land records.
	if group=="glass" or group=="loan":
		var indoor:={}
		for id:String in ids:
			var key:=floori(int(farm.plots[id].index)/2.)
			if not key in indoor:indoor[key]=[]
			indoor[key].append(id)
		return indoor.values()
	var sites:={}
	for id:String in ids:
		if id in layout.pieces:sites[id]=layout.pieces[id]
	var graph:=Cropland.neighbors(sites)
	var previous:={}
	var following:={}
	for id:String in sites:
		var axis:=int(sites[id].turn)%2
		var dir:=Vector2i.RIGHT if axis==0 else Vector2i.DOWN
		var next:String=graph[id].get(dir,"")
		if next=="" or not _free_channel(sites[id],sites[next],axis):continue
		following[id]=next
		previous[next]=id
	for id:String in sites:
		if id in previous:continue
		var line:=[id]
		while line.back() in following:line.append(following[line.back()])
		rows.append(line)
	return rows

func row_items(id:String) -> Array:
	if not id in farm.plots:return []
	for line:Array in field_rows(farm.plots[id].group):
		if id in line:return line
	return []

func water_order(group:String,ids:Array) -> Array:
	var ordered:=[]
	for row:Array in field_rows(group):
		for id:String in row:
			if id in ids:ordered.append(id)
	return ordered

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

func _contiguous(left:String,right:String,positions:Dictionary) -> bool:
	if left not in farm.plots or right not in farm.plots:return false
	var group:String=farm.plots[left].group
	if group!=farm.plots[right].group:return false
	if not positions.has(left):
		var rows:=field_rows(group)
		for i in rows.size():
			for j in rows[i].size():positions[rows[i][j]]=Vector2i(i,j)
	if left not in positions or right not in positions:return false
	var a:Vector2i=positions[left]
	var b:Vector2i=positions[right]
	return a.x==b.x and absi(a.y-b.y)==1

func manual_quote(ids:Array,job:String,crop:="") -> Dictionary:
	if not job in ["water","harvest","sow","fertilize","calendar"]:return C.fail("没有这种操作")
	if crop=="":crop=farm.selected
	var picked:=[]
	var ends:=[]
	var wait:=0
	var cost:=0
	var run:=0
	var positions:={}
	var by_plot:={}
	var varieties:={}
	var err:="未选中可操作的田畦"
	for id:String in ids:
		if id in picked:continue
		var why:=direct_issue(id,job,crop)
		if why!="":err=why;continue
		if job in ["sow","calendar"]:
			var chosen:=rotation.next_seed(self,id) if job=="calendar" else crop
			if cost+C.CROPS[chosen].seed>points:
				err="种子费不足"
				if job=="calendar":continue
				break
			cost+=int(C.CROPS[chosen].seed)
			by_plot[id]=chosen
			varieties[chosen]=int(varieties.get(chosen,0))+1
		if job=="fertilize" and items.humus<=picked.size():break
		if job=="water" and copper_can and not picked.is_empty() and _contiguous(picked.back(),id,positions):run+=1
		else:run=1
		if run%3!=0:wait+=4 if job=="water" and copper_can and ids.size()==1 else 5
		ends.append(wait)
		picked.append(id)
	if picked.is_empty():return C.fail(err)
	if job=="calendar":crop=by_plot[picked.front()]
	return {"ok":true,"ids":picked,"ends":ends,"crop":crop,"job":job,"by_plot":by_plot,"varieties":varieties,"cost":cost,"minutes":wait,"at":minute+wait,"message":""}

## All direct player inputs resolve exactly one selected bed.
func manual_one(id:String,job:String,crop:="") -> Dictionary:
	if id=="" or id not in farm.plots:return C.fail("请先选择一畦田")
	return manual([id],job,crop)

## Internal sequence runner for deterministic campaign replays, not a player control.
func manual(ids:Array,job:String,crop:="") -> Dictionary:
	if engine==null or not manual_order.is_empty():return C.fail("正在作业")
	if crop=="":crop=farm.selected
	var quote:=manual_quote(ids,job,crop)
	if not quote.ok:return quote
	var calendar:=job=="calendar"
	if calendar:job="sow"
	var count:=0
	var result:Dictionary={}
	var total:=0
	var spent:=0
	var reason:=""
	var actual:=[]
	for n in quote.ids.size():
		var id:String=quote.ids[n]
		if calendar:
			crop=quote.by_plot[id]
			if rotation.next_seed(self,id)!=crop:reason="这畦的轮作进度已经更新";continue
		reason=direct_issue(id,job,crop)
		if reason!="":continue
		var duration:=int(quote.ends[n])-(int(quote.ends[n-1]) if n>0 else 0)
		if duration>0:
			if not sea.trip.is_empty() and not sea.trip.at_sea and sea.trip.start==day and minute<=480 and minute+duration>=480 and not sea.trip.delivery:
				reason="已经到了出航时间，请先登船";break
			manual_order={"id":id,"job":job,"seed":crop,"calendar":calendar,"when":total_time()+duration,"duration":duration}
			manual_result={}
			engine.jump_to_hour((minute+duration)/60.0)
			if not manual_order.is_empty():_manual_end()
			spent+=duration
		else:
			manual_order={"id":id,"job":job,"seed":crop,"calendar":calendar,"when":total_time(),"duration":0}
			_manual_end()
		if not manual_result.ok:
			reason=manual_result.message
			continue
		result=manual_result
		count+=1
		total+=int(result.n)
		actual.append(id)
	if count==0:return C.fail(reason if reason!="" else "没有作业")
	var label:String={"water":"浇水","sow":"播种","harvest":"收割","fertilize":"施肥"}[job]
	var message:String=result.message if count==1 else ("%s %d 畦"%[label,count]+("　入仓 ×%d"%total if job=="harvest" else ""))
	return done("manual",message+"　·　%d 分钟"%spent,{"job":job,"ids":actual,"plot":result.plot,"crop":result.crop,"minutes":spent,"n":total,"count":count})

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
