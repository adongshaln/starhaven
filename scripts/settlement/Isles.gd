extends "res://scripts/settlement/Seaways.gd"

## Routes are made once, in a separate random stream. Map relief, the landing
## scene and the working survey all read the same saved shoreline parameters.
const Council=preload("res://scripts/settlement/Council.gd")
const GROUPS:=["近海","中海","远海"]
const TYPES:=[
	["月牙港","慢潮回湾","避风的沙滩像一条浅色缎带。","wood"],
	["双子台地","两片高地","白鹭在两片崖台间来回筑巢。","stone"],
	["环礁泉岛","中央淡水湖","潮水退去，石缝里还在涌出清泉。","water"],
	["风车列屿","长风山脊","顺着褪色的风旗，可以找到磨坊的遗迹。","flour"],
	["雾松峡湾","曲折林岸","低矮的雾里，有一条运木的小径。","wood"],
	["黑岩暖谷","温泉盆地","黑石旁的嫩芽，冬天也不会睡去。","quartz"],
]
const REPAIRS:={
	"tide":["潮汐木桩","浅滩","限本季采集，勘探可带回海玻璃。","tide",0],
	"water":["集水器","补水","在本岛用一份储水浇一畦。","water",4],
	"transport":["引航灯","运输","缩短近海航程，船舱多装四件。","cargo",4],
	"materials":["旧滑轨","建材","此后每班采木与采石多一件。","haul",1],
	"harvest":["引种圃","留种","本岛每畦小麦多收一份。","harvest",1],
	"wind":["风轮","磨坊","多风时磨坊再多加工两批。","wind",2],
	"warm":["温水渠","温泉","每日温室额外获得四畦的供水量。","warm",4],
}
const PREFIX:=["岸芷","柚灯","春尾","鹿沼","砂音","石榴","琥珀","稻波","蓝铃","沉星","风见","蒹葭","长梦","雨歇","潮音","初雪","浮光","绵云","拾贝","白夜","小满","晚萤","青箬","庭鹭"]
const SUFFIX:=["湾","屿","泉","岬","浦","谷"]
const ARRIVE:=[600,660,840]
const RETURN:=[960,900,840]
var collected_day:=0
var trips:=0
var progress:Dictionary={}
var permits:Array=[]
var outfitting:=0
var packed:Dictionary={}
var previous:Dictionary={}

static func _mix(list:Array,rng:RandomNumberGenerator) -> void:
	for i in range(list.size()-1,0,-1):
		var j:=rng.randi_range(0,i)
		var temp=list[j]
		list[j]=list[i]
		list[i]=temp

func generate(number:int) -> void:
	world_seed=number
	var rng:=RandomNumberGenerator.new()
	rng.seed=number*31271+8899
	var names:=PREFIX.duplicate()
	_mix(names,rng)
	islands={}
	camps.clear()
	tide_cycle=-1
	set_tides(1)
	for distance in 3:
		var forms:=[0,1,2,3,4,5]
		var repairs:=["water","transport","materials"]
		var more:=["harvest","wind","warm"]
		for array in [forms,repairs,more]:_mix(array,rng)
		repairs.append_array(more)
		for i in 6:
			var index:=distance*6+i
			var id:="isle_%02d"%index
			var shape:int=forms[i]
			var key:String=repairs[i]
			islands[id]={"id":id,"name":names[index]+SUFFIX[shape],"shape":shape,"distance":distance,
				"index":i,"seed":rng.randi()&0x7fffffff,"orientation":rng.randf_range(-.47,.47),
				"width":rng.randf_range(.88,1.22),"aspect":rng.randf_range(.80,1.14),
				"repair":key,"stock":TYPES[shape][3],"yield":4+distance*2,"seen":0,"repaired":0,
				"visits":0,"cargo":0,"outpost":false,"warehouse":{},"deed":false}

func options() -> Array:
	var opened:=[]
	for id:String in islands:
		var target:Dictionary=islands[id]
		if target.distance>outfitting:continue
		if target.index>=3 and not any_repair(target.distance):continue
		opened.append(id)
	return opened

func tide_options() -> Array:
	return shoals.keys() if any_repair(0) else []

func any_repair(distance:int) -> bool:
	for i:Dictionary in islands.values():
		if i.distance==distance and i.repaired>0:return true
	return false

func has_perk(key:String) -> bool:
	return progress.get(key,0)>0

func away() -> bool:
	return trip.get("at_sea",false) and not trip.get("delivery",false)

func landed() -> bool:
	return away() and trip.get("phase","")=="island"

func fed_today(id:String,day:int) -> bool:
	for t:Dictionary in [trip,previous]:
		if t.get("at_sea",false) and id in t.crew and day>=t.start and day<=t.end:return true
	return false

func itinerary(c,target:String,crew:Array,day:int,delivery:=false) -> Dictionary:
	if target not in options() and target not in tide_options():return C.fail("尚未测绘这条海路")
	var dest:=location(target)
	if dest.get("seasonal",false) and day>dest.until:return C.fail("季末后潮滩会被海水淹没，请更换日期。")
	var d:=int(dest.distance)
	if not c.active("pier"):return C.fail("旧码头还未修好")
	if not trip.is_empty():return C.fail("小船已有航次")
	if day<c.staff.next_slot(c).x or day>c.day+2 or (day==c.day and c.staff.next_slot(c).y>0):return C.fail("预约下一次 08:00 出航")
	if not c.staff.strike.is_empty():return C.fail("请先和同学们谈一谈复工")
	if delivery and (not c.active("hub") or not depot(target)):return C.fail("需要分岛仓和本岛集货站")
	var num:=1 if d==0 or delivery else 2
	if crew.size()!=num or (num==2 and crew[0]==crew[1]):return C.fail("航行需要 %d 名不同的学生"%num)
	for id in crew:
		if not id in c.staff.pupils:return C.fail("请先邀请同行学生")
		if c.city.health.is_sick(id):return C.fail(C.name_of(id)+"正在病假休养")
		if c.staff.pupils[id].stop:return C.fail(C.name_of(id)+"正在恢复")
	if (d>0 or delivery) and not c.staff.pupils[crew[0]].pilot:return C.fail("领航员需要航务证")
	var end:=day+int(d==2 and not delivery)
	for dt in range(day,end+1):
		var attendance:Array=c.staff.workers_in(dt)
		for id:String in crew:
			for h in 2:
				var order:Dictionary=c.staff.entry(id,dt,h)
				if order.get("granted",false):return C.fail("已答应"+C.name_of(id)+"休班，不能占用这个空档。")
				if not order.is_empty() and order.job!="rest":return C.fail("%s当天已有%s，先调整班表"%[C.name_of(id),c.staff.job_name(order.job)])
			if not id in attendance:attendance.append(id)
		if attendance.size()>c.staff_limit():return C.fail("当天的出勤人数不足")
	var fee:Dictionary={"bread":2*d}
	if d==0 or delivery:
		fee={"grain":delivery_rations(c) if delivery else 2}
	var capacity:=freight_limit(c,target)
	if not delivery:capacity+=d*12+int(has_perk("cargo"))*4+int(c.staff.level(crew[0],"航务")>=4)*8
	var speed:=int(d==0 and has_perk("cargo"))*60
	return {"ok":true,"target":target,"crew":crew.duplicate(),"start":day,"end":end,"fee":fee,
		"capacity":capacity,"at_sea":false,"phase":"waiting","delivery":delivery,
		"arrival":ARRIVE[d]-speed,"return":RETURN[d]+speed,"cargo":{},"used":0,"harvest":0,
		"gathered":false,"worked":false,"problems":[],"team":[],"cargo_out":{},"project":"","grades":{},"pack":""}

func prepare(c,target:String,crew:Array,day:int,project:="",delivery:=false,pack:="",bento:=false) -> Dictionary:
	var plan:=itinerary(c,target,crew,day,delivery)
	if not plan.ok:return plan
	if project!="":
		if delivery:return C.fail("公共委托请跟老师一同带过去。")
		if target not in islands:return C.fail("潮滩不接受永久工程或定居委托")
		if not Council.transport(project) or not c.tasks.accepted.has(project):return C.fail("请先接受运输委托")
		var assignment:Dictionary=c.tasks.accepted[project]
		if assignment.get("isle","")!="" and assignment.isle!=target:return C.fail("委托目的地不符")
		if Council.deed(project) and islands[target].deed:return C.fail("这座岛已有地契。")
		if Council.deed(project) and islands[target].repaired==0:return C.fail("请选择恢复运转的岛屿")
		plan.project=project
		plan.cargo_out=assignment.cost.duplicate()
	if pack!="":
		if delivery or not pack in Colony.PACKS or not location(target).deed:return C.fail("只有进驻后的载人航次能运送建材。")
		plan.pack=pack
	plan.used=outbound(plan)
	if plan.used>plan.capacity:return C.fail("舱位不足，还缺 %d 件空间。"%(plan.used-plan.capacity))
	var fee:Dictionary=plan.fee.duplicate()
	plan.bento=bento
	if bento:
		if delivery:return C.fail("定期补给线只用普通原粮。")
		fee={"bento":int(plan.end-plan.start)+1}
	elif fee.has("grain"):
		var amount:=int(fee.grain)
		var crop:String=c.meal_crop(amount,not delivery)
		if crop=="":return C.fail("请留 %d 份同种原粮作往返口粮"%amount)
		fee={crop:amount}
	for bag:Dictionary in [plan.cargo_out,bundle(plan)]:
		for k in bag:fee[k]=int(fee.get(k,0))+int(bag[k])
	var problem:String=c.missing(fee,true)
	if problem!="":return C.fail(problem)
	if delivery:
		var service_row:Dictionary=service.lines.get(target,{})
		plan.priority=service_row.get("priority","crops")
		var stock:=total(shippable(c,target))
		if stock==0 and free_bins(c)==0 and district(target).farm.count()>0:return C.fail("本岛粮仓已满，收成保留在驻点。")
		if stock<maxi(1,int(service_row.get("minimum",1))):return C.fail("能发运 %d 件，未达到起运件数，保留物资和班次。"%stock)
	plan.need=fee
	return plan

func book_route(c,target:String,crew:Array,day:int,project:="",delivery:=false,pack:="",bento:=false) -> Dictionary:
	var plan:=prepare(c,target,crew,day,project,delivery,pack,bento)
	if not plan.ok:return plan
	plan.escrow=c.pay(plan.need,not delivery)
	trip=plan
	for dt in range(day,int(plan.end)+1):
		for id in crew:
			for h in 2:
				var key:String=c.staff.key(id,dt,h)
				c.staff.orders[key]={"who":id,"day":dt,"half":h,"job":"sail","started":false}
	return c.done("booked",C.date(day)+" 08:00  出发前往 "+location(target).name)

func cancel(c) -> Dictionary:
	if trip.is_empty() or trip.at_sea:return C.fail("没有可撤销的预约")
	c.refund(trip.escrow)
	for dt in range(int(trip.start),int(trip.end)+1):
		for id:String in trip.crew:
			for h in 2:
				c.staff.orders.erase(c.staff.key(id,dt,h))
	trip={}
	return c.done("cancel_sail","预约已撤销，返还全部补给和货物")

func depart(c) -> void:
	if trip.is_empty() or trip.at_sea or c.day!=trip.start:return
	var issue:=""
	if not c.active("pier") or not c.staff.strike.is_empty():issue="码头暂停出航"
	if trip.delivery and (not c.active("hub") or not depot(trip.target)):issue="集货设施暂停工作"
	if c.weather=="wind" and location(trip.target).distance>0:issue="长风天暂不远航"
	for id:String in trip.crew:
		var reason:String=c.staff.qualification(c,id,{"job":"sail"},true)
		if reason!="":issue=C.name_of(id)+" · "+reason
	if issue!="":
		cancel(c)
		c.issue(issue+"，全额退还补给")
		return
	trip.at_sea=true
	trip.phase="out"
	c.pulse("sail",trip)

func tick(c,bell:int) -> void:
	if trip.is_empty() or not trip.at_sea:return
	var dest:=location(trip.target)
	if c.day==trip.start and bell==trip.arrival and trip.phase=="out":
		trip.phase="island"
		if dest.seen==0:dest.seen=c.day
		dest.visits+=1
		if not trip.delivery:ensure_map(dest)
		if trip.delivery:
			var freight:=transfer_stock(c,"",0,true)
			if not freight.ok:c.issue(freight.message)
		c.notify("已抵达 "+dest.name)
		c.pulse("land",dest)
	if c.day==trip.end and bell==trip["return"] and trip.phase=="island":
		trip.phase="back"
		c.pulse("return",trip)
	if c.day==trip.end and bell==1080:home(c)

func work(c,operation:String) -> Dictionary:
	if not landed():return C.fail("请等船靠岸后行动")
	var dest:=location(trip.target)
	var spec:Array=REPAIRS[dest.repair]
	if operation=="gather":
		if trip.gathered:return C.fail("这次的采集已完成")
		var amount:=load_items(dest.stock,int(dest["yield"]))
		if amount<=0:return C.fail("船舱已满")
		trip.gathered=true
		if dest.get("seasonal",false):load_items("seaglass",1)
		return c.done("gather","已装船　"+C.pretty(trip.cargo))
	if dest.get("seasonal",false):return C.fail("浅滩只开放本季采集和勘察。")
	if trip.worked:return C.fail("同行的同学已经完成一处工程了")
	if operation=="commission":
		if trip.project=="" or trip.cargo_out.is_empty():return C.fail("出航前先在码头装载委托物资")
		var code:String=trip.project
		if not code in c.tasks.accepted:return C.fail("岸上委托已撤回，货物会随船退回。")
		if code=="P03":dest.local=true
		if Council.deed(code):
			dest.deed=true
			var site:=district(dest.id)
			if c.weather=="rainy":site.farm.wet_by_rain()
		trip.cargo_out.clear()
		reconcile_load()
		trip.worked=true
		return c.tasks.finish(c,code)
	if operation!="repair" or dest.repaired>0:return C.fail("这座设施已经修好")
	dest.repaired=c.day
	trip.worked=true
	progress[spec[3]]=int(progress.get(spec[3],0))+1
	if dest.repair=="water":
		load_items("water",4)
	var cat:String=dest.repair
	if cat not in ["water","transport","materials"]:cat=["materials","transport","water"][["harvest","wind","warm"].find(cat)]
	c.book.discovery(c.day,{"who":trip.crew[0],"island":dest.id,"name":dest.name,"category":cat,"benefit":spec[2]})
	return c.done("repair",dest.name+" · "+spec[0]+"修好了。"+spec[2])

func home(c) -> void:
	var dest:=location(trip.target)
	deliver(c)
	c.fairs.record_boat(dest.id,trip.cargo)
	if not trip.cargo.is_empty() and depot(dest.id):
		dest.cargo+=1
		c.tasks.council.landed(c,dest.id,trip.delivery)
	trips+=1
	c.tasks.check(c)
	c.tasks.council.check(c)
	var keeper:String=trip.team[0] if not trip.team.is_empty() else ""
	var blocked:bool=not trip.problems.is_empty()
	var branch:="blocked" if blocked else ("no_shifts" if keeper=="" else "normal_harvest")
	var report:="家里这趟没有排生产班。田和仓库都在。"
	if keeper!="":
		report="、".join(trip.team.map(func(id):return C.name_of(id)))+"留在镇上值班。"
		if trip.harvest>0:report+="收成入仓 %d 份。"%trip.harvest
	if blocked:report+="\n"+str(trip.problems[0])
	if not trip.delivery:
		c.book.homecoming(c.day,{"who":trip.crew[0],"keeper":keeper,"branch":branch,"names":c.names(),
			"supper":c.fed,"report":report,"harvest":trip.harvest>0,"island":dest.id})
	if not trip.get("walks",[]).is_empty():report+="  沿途　"+"、".join(trip.walks)
	var receipt:={"day":c.day,"isle":dest.id,"name":dest.name,"report":report,"cargo":trip.cargo.duplicate(),"grades":trip.get("grades",{}).duplicate(true),"delivery":trip.delivery,"who":trip.crew[0]}
	records.push_front(receipt)
	if records.size()>32:records.pop_back()
	previous=trip
	trip={}
	c.done("homecoming",dest.name+" 归航　"+C.pretty(receipt.cargo),receipt)

func dawn(c) -> void:
	if c.day<=collected_day:return
	collected_day=c.day
	local_dawn(c)
	service.dispatch(c)

func save() -> Dictionary:
	var data:={"seed":world_seed,"collected_day":collected_day,"islands":islands.duplicate(true),"trip":trip.duplicate(true),"trips":trips,
		"progress":progress.duplicate(),"outfitting":outfitting,"route":route.duplicate(),"service":service.save(),
		"previous":previous.duplicate(true),"records":records.duplicate(true)}
	cargo_save(data)
	return data

func restore(data:Dictionary) -> void:
	generate(C.clean_int(data.get("seed"),1,2147483647))
	cargo_restore(data)
	var stored:Dictionary=C.copy_data(data.get("islands"),{})
	for key:String in islands:
		if stored.get(key) is Dictionary and stored[key].has_all(islands[key].keys()):
			islands[key]=stored[key].duplicate(true)
			for attr:String in ["shape","distance","index","seed","yield","seen","visits","repaired","cargo"]:
				islands[key][attr]=int(islands[key][attr])
	restore_districts(data)
	trips=C.clean_int(data.get("trips"))
	collected_day=C.clean_int(data.get("collected_day"))
	outfitting=C.clean_int(data.get("outfitting"),0,2)
	progress=C.copy_data(data.get("progress"),{})
	service.restore(C.copy_data(data.get("service"),{}),C.copy_data(data.get("route"),{}),islands)
	previous=C.copy_data(data.get("previous"),{})
	records=C.copy_data(data.get("records"),[])
	trip=C.copy_data(data.get("trip"),{})
	if location(str(trip.get("target",""))).is_empty() or not trip.has_all(["crew","start","end","phase","at_sea","escrow","cargo","used","project"]):trip={}
	else:
		reconcile_load()
		if landed():ensure_map(location(trip.target))
