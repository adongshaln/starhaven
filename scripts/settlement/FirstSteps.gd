extends RefCounted

## The first-week notebook is computed from the town, not a persisted step
## counter. Player actions, a different crop, losing a frame, skipping the
## first bell and returning to an older save all get an actionable next step.
const C=preload("res://scripts/settlement/Charter.gd")
const School=preload("res://scripts/settlement/School.gd")
const OPENING:=[["arisu_maid","wood",0],["ako_dress","wood",0],["hoshino","stone",0],["hina_dress","water",1]]

## One contextual card alongside the existing five farm milestones. The
## destination and cost depend on today's inventory and real construction.
static func week_tip(t) -> Dictionary:
	if not t.guided or not t.book.Week.during_week(t) or t.eligible_teacher()!="":return {}
	var labels:Dictionary=t.book.Week.UI
	if t.day==7 and t.book.has("week/seven"):
		return _step(labels.week_title,labels.week_end,"history","",{"tab":0},"ui_journal")
	if not t.active("kitchen"):
		if t.flags.has("offered") and t.points<30 and not t.achieved("kitchen") and _market(t,0).is_empty():
			return _step(labels.week_title,labels.low_offer,"field","",{},"sample_wheat")
		return {}
	if t.meals==0:
		return _step(labels.week_title,labels.save_meal,"kitchen","",{},"kitchen")
	var plan:Dictionary=t.city.plan(t)
	if plan.housed<plan.total:
		if plan.beds>plan.housed:
			return _step(labels.week_title,labels.home_assign,"city","",{"tab":2},"cottage")
		for id:String in t.projects:
			if t.layout.pieces.get(id,{}).get("kind","") in ["dorm","apartments","cottage"]:
				var job:=_jobs(t,id)
				if job.action=="staff":job.text=labels.home_wait
				else:
					job.action="staff"
					job.args={}
				return job
		var line:String=labels.home_more if plan.housed else labels.home_start
		if t.points<C.BLOCKS.cottage.cost or t.items.wood<C.BLOCKS.cottage.wood or t.items.stone<C.BLOCKS.cottage.stone:line=labels.home_cost
		return _step(labels.week_title,line,"city","",{"tab":1,"kind":"cottage","zone":"home"},"cottage")
	if not t.achieved("well") and not t.projects.has("well"):
		return _step(labels.week_title,labels.well_tip,"build","",{"focus":"well"},"well")
	if t.day==7:
		return _step(labels.week_title,labels.week_end,"history","",{"tab":4},"ui_journal")
	return _step(labels.week_title,labels.rest_tip,"staff","",{},"ui_register")

static func milestones(t) -> Array:
	return [
		["从麦田带回第一份粮","点金色麦穗，或把光标移到田上看下一步。",t.harvests>0,"sample_wheat","field"],
		["让祭坛亮起来","选一份收成献上，点数能用来建设和买种。",t.flags.has("offered"),"heartstone","altar"],
		["大家都有一碗汤","改建篝火，再用两份同种收成备好第一锅饭。",t.meals>0,"kitchen","kitchen"],
		["给河湾引水","备好 90 点、4 木料。建井需一位同学施工一班。",t.achieved("well"),"well","build"],
		["在北原开第一块田","可直接开出十六畦，或先整地再自己圈田。仓库和人手紧张时先种一行。",not t.layout.clearings.is_empty(),"surveying","north"]]

static func completed(t) -> int:
	var count:=0
	for entry:Array in milestones(t):
		if entry[2]:count+=1
	return count

static func recommended(t) -> Array:
	var draft:=[]
	if t.day!=1 or t.minute>=840 or not t.staff.strike.is_empty() or t.flags.has("legacy"):return draft
	var slot:=School.next_slot(t)
	var has_wood:bool=t.items.wood>=4
	var plan:=OPENING.duplicate(true)
	if slot.y==1 and slot.x==1:
		plan=[["ako_dress","wood",1],["hoshino","stone",1],["hina_dress","water",1]]
	for o in t.staff.orders.values():
		if o.day==1 and o.job=="wood":has_wood=true
	for row:Array in plan:
		var who:String=row[0]
		var job:String=row[1]
		var half:int=row[2]
		if slot.y==1 and job=="wood" and has_wood:continue
		if not t.staff.entry(who,1,half).is_empty():continue
		if job=="water":
			if t.farm.members("garden").is_empty():continue
			if t.staff.orders.values().any(func(v):return v.day==1 and v.job=="water" and v.get("group","garden")=="garden"):continue
		var opts:={"job":job,"group":"garden","who":who,"day":1,"half":half,"started":false}
		var result:Dictionary=t.staff.review(t,who,1,half,opts,false)
		if not result.ok:continue
		var projection:Dictionary=t.staff.projection(t,who,1,half,result.order)
		if projection.note!="" or projection.after.z>=60 or projection.after.y<=40:continue
		draft.append(result.order)
	return draft

static func _step(name:String,text:String,action:String,spot:="",args:Dictionary={},icon:="duty_book") -> Dictionary:
	return {"title":name,"text":text,"action":action,"spot":spot,"args":args,"icon":icon}

static func _field_step(t,ids:Array,operation:String,seed:="wheat") -> Dictionary:
	var first:String=ids[0]
	var p:Dictionary=t.farm.plots[first]
	var name:=C.name_of(p.crop) if not p.crop.is_empty() else C.name_of(seed)
	var title:=""
	var note:=""
	var art:String="sample_"+(p.crop if p.crop!="" else seed)
	match operation:
		"harvest":
			title="收一畦"+name
			note="点金色麦穗收粮。首班可先安排。" if not t.flags.has("offered") else "收成可以留作晚餐，也能去祭坛换点数。"
		"water":
			title="试种田在等水" if p.trial>0 else "给这一畦浇水"
			note="浅色土还干着。点幼苗浇水，试种麦半小时后成熟。" if p.trial>0 else "18 点前让土壤湿润。错过只会晚熟，作物还在。"
			art="watering_can"
		"sow":
			title="补种明天的小麦"
			note="小麦可以免费留种。播下后再浇水，明早会有收成。"
	if operation=="harvest" and not t.flags.has("offered") and name=="小麦":title="麦子熟了"
	return _step(title,note,"field_action",first,{"id":first,"job":operation,"seed":seed},art)

static func _market(t,keep:int,avoid_carrot:=false,minimum:=0) -> Dictionary:
	var order:=C.CROPS.keys()
	order.erase(t.farm.preferred)
	order.push_front(t.farm.preferred)
	var best:={}
	for id:String in order:
		var n:int=t.farm.available(id)
		if n<=0:continue
		if keep>0 and t.meal_crop(keep)==id:n=mini(n,t.farm.quantity(id)-keep)
		if avoid_carrot and id=="carrot":n=mini(n,t.farm.quantity(id)-2)
		if n<=0:continue
		var price:Dictionary=t.farm.quote(id,n)
		if not price.ok:continue
		if price.payment<=best.get("reward",0):continue
		best={"id":id,"n":n,"reward":price.payment}
		if minimum>0 and price.payment>=minimum:break
	if best.is_empty():return {}
	var title:="第一次献祭" if not t.flags.has("offered") else "给祭坛送%s"%C.name_of(best.id)
	var note:="献上 %d 份%s，换 %d 点。"%[best.n,C.name_of(best.id),best.reward]
	if keep>0:note+="留下晚饭用的粮。"
	elif not t.flags.has("offered"):note+="食堂需要 30 点。"
	return _step(title,note,"sale","altar",{"crop":best.id,"n":best.n},"heartstone")

static func _visit_later(t,reason:="") -> Dictionary:
	if t.minute<360:return _step("等到清晨","6 点同学们会起床，可以安排上午班。","bell","",{"at":360})
	if t.minute<1080 and (not t.achieved("kitchen") or t.fed):
		for o:Dictionary in t.staff.orders.values():
			if o.day!=t.day or o.job=="rest":continue
			var at:int=720 if t.minute<720 else 1080
			return _step("等到 "+C.clock(at)+" 收工",reason if reason!="" else "已有同学接班。可以去做别的，也可直接跳到收工。","bell","",{"at":at})
	return _step("休息到清晨",reason if reason!="" else "湿润的田地在午夜生长，明早可以继续耕种。","rest","",{},"camp")

static func _jobs(t,target:String) -> Dictionary:
	var work:Dictionary=t.projects[target]
	var name:String=work.name
	if t.staff.orders.values().any(func(o):return o.job=="construct" and o.target==target):
		var to:int=720 if t.minute<720 else (1080 if t.minute<1080 else 360)
		if t.minute>=1080:return _visit_later(t,"工程已排上班，明天开工。")
		return _step("等"+name+"完工","同学已接下施工。可以先照料农田，或等到 "+C.clock(to)+"。","bell",target,{"at":to},"foundation")
	return _step("给工程派人","%s还需 %d 人班。选一个空班安排施工。"%[name,work.remaining],"staff",target,{"job":"construct","target":target},"foundation")

static func available(t) -> bool:
	return (not t.flags.has("legacy") and not "2" in t.tasks.milestones and not t.sea.away() and
		t.mine.is_empty() and t.staff.strike.is_empty() and t.papers.is_empty())

static func advice(t) -> Dictionary:
	if not available(t):return {}
	if t.minute<360:return _visit_later(t)
	var wet:=[]
	var ripe:=[]
	var dry:=[]
	var empty:=[]
	var holding:=false
	var waits:=0
	var group:=""
	for id:String in t.farm.plots:
		var p:Dictionary=t.farm.plots[id]
		if p.locked or (p.group!="glass" and not id in t.layout.pieces):continue
		if t.staff.field_locked(id):
			holding=true
			continue
		if p.group=="glass" and not t.active("glasshouse"):continue
		if group=="":group=p.group
		if p.ready:ripe.append(id)
		elif p.crop=="" and p.group==group:empty.append(id)
		elif p.crop!="":
			if p.trial>0:
				if p.wet:waits+=1
				else:wet.append(id)
			elif not p.wet:dry.append(id)
	var got:bool=t.flags.has("offered")
	var kitchen:bool=t.achieved("kitchen")
	var has_meal:bool=t.pots>=t.required_meals() or t.minute>=1320
	if t._count_permanent()==0 and "loan" not in t.farm.plots:
		return _step("重新找块地","田框都收起了。可放回旧田框、另选空地，或借公田免费种麦。","reopen","altar",{},"soil")
	if not got:
		var offer:=_market(t,0)
		if not offer.is_empty():return offer
		if not ripe.is_empty():return _field_step(t,[ripe[0]],"harvest")
	if not kitchen and got and t.points>=30:
		return _step("篝火旁的空地","花 30 点建食堂。可直接选用原址，饭菜需要两份同种收成。","build_at","kitchen",{"id":"kitchen"},"kitchen")
	if not wet.is_empty() and t.minute<1080:return _field_step(t,wet,"water")
	if not ripe.is_empty() and (not kitchen or not has_meal or t.day==1):
		var a:String=t.farm.plots[ripe[0]].group
		return _field_step(t,ripe.filter(func(id):return t.farm.plots[id].group==a),"harvest")
	var required:int=maxi(0,t.required_meals()-t.pots)*2 if kitchen and t.minute<1320 else 0
	if kitchen and not has_meal and t.meal_crop(required)!="":
		var food:String="carrot" if t.farm.quantity("carrot")>=required+2 else t.meal_crop(required)
		return _step("第一桌饭" if not t.meals else "给今天留饭","用 %d 份%s备餐。22 点开饭，吃饱能恢复心情。"%[required,C.name_of(food)],"kitchen","kitchen",{"guide":food},"kitchen")
	if waits>0:
		var at:int=t.next_bell()
		return _step("等到 "+C.clock(at),"试种田长得快。左上角可跳到下一时段，普通作物按天生长。","bell","",{"at":at},"sprout")
	if "W01" not in t.tasks.finished and kitchen and t.farm.quantity("carrot")>=2:
		if "W01" in t.tasks.accepted:return _step("爱丽丝的配菜","把两份胡萝卜交给爱丽丝。","request","arisu_maid",{"code":"W01"},"sample_carrot")
		if t.tasks.choices(t).any(func(o):return o.code=="W01"):
			return _step("爱丽丝的配菜","给爱丽丝留两份胡萝卜，完成心愿可以提高幸福和信任。","tasks","arisu_maid",{"tab":1},"sample_carrot")
	if not dry.is_empty() and t.minute<1080:
		var group_id:String=t.farm.plots[dry[0]].group
		var local:=dry.filter(func(id):return t.farm.plots[id].group==group_id)
		var delegated:=[]
		for o:Dictionary in t.staff.orders.values():
			if o.day!=t.day or o.started or o.job!="water" or o.get("group","garden")!=group_id:continue
			var horizon:=720 if o.half==0 else 1080
			var available:Dictionary=t.field_plan(o,true)
			if not available.ok:continue
			for id in available.plots:
				if id in local and not id in delegated:delegated.append(id)
			if delegated.size()==local.size():
				return _step("等到 "+C.clock(horizon)+" 收工","%s已排了浇水班，预计能照料剩下的 %d 畦。到收工后复查。"%[C.name_of(o.who),local.size()],"bell",o.who,{"at":horizon},"watering_can")
		return _field_step(t,local.filter(func(id):return id not in delegated),"water")
	if not ripe.is_empty():return _field_step(t,ripe,"harvest")
	var target:="kitchen" if not kitchen else ("well" if not t.achieved("well") else "north")
	var cost:Dictionary=C.cost(C.PROJECTS[target]) if target!="north" else t.lot_cost()
	if target=="north":
		for name:String in t.projects:
			if name.begins_with("field:"):return _jobs(t,name)
	if target in t.projects:return _jobs(t,target)
	if t.missing(cost)=="":
		if target=="north":return _step("出发去北原","在河湾 A1 选连片大田能开出十六畦。也可以先整地，空出来自己规划。","north","",{},"surveying")
		return _step("引水到菜园","点数和木料都够了。立项后还要安排一人班施工。","build_at","well",{"id":"well"},"well")
	if t.points<cost.cost:
		var sale:=_market(t,required if t.meal_crop(required)!="" else 0,false,cost.cost-t.points)
		if not sale.is_empty():return sale
	if not empty.is_empty() and t.minute<1035:return _field_step(t,empty,"sow")
	var lack:=""
	for key in ["wood","stone"]:
		if int(t.items[key])>=int(cost.get(key,0)):continue
		if t.staff.orders.values().any(func(o):return o.job==key):continue
		lack=key
		break
	if lack!="" and t.minute<840:
		return _step("备好"+C.name_of(lack),"还缺 %d 份%s，选一个空班安排同学。"%[int(cost[lack])-int(t.items[lack]),C.name_of(lack)],"staff","",{"job":lack},"wood_bundle" if lack=="wood" else "rock")
	if t.farm.count()>0 and t.points<cost.cost and C.CROPS.keys().all(func(id):return t.farm.available(id)==0):
		return _step("仓里有预留","祭坛会保留已预订的作物。可在仓库调整预留数量。","altar","altar",{},"cargo")
	if holding:return _visit_later(t,"有同学在田里工作。到收工时检查收成和用水。")
	if not has_meal and kitchen and not t.staff.workers_in(t.day).is_empty() and t.minute<1320:
		if t.joy<30:return _step("今晚邻里送汤","公告栏里有一份免费汤饭，今天可以领一次。","tasks","kitchen",{"tab":1},"kitchen")
		return _visit_later(t,"今晚还缺粮。留意收工时的收成，也可以先休息，明早补种。")
	return _visit_later(t)
