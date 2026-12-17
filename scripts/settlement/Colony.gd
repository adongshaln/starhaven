extends RefCounted

## A surveyed district is independent of the scene. Each concession owns
## its fields, storage, geology and port. No reference back to the world.
const Site=preload("res://scripts/settlement/IslandSite.gd")
const Soil=preload("res://scripts/settlement/SoilLedger.gd")
const Farm=preload("res://scripts/settlement/IslandFarm.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const TRAITS:=[
	"月牙港沿着海湾装卸。本地出发的船，回程另有 4 个货位。",
	"台地土层深。胡萝卜、白萝卜和南瓜的品质提升一级。",
	"泉眼丰沛。建好引水井，每天清晨就能自流灌溉四畦。",
	"风车借长风抽水。风日有井便能灌溉十六畦。",
	"松林靠近仓库。驻点每天能多收两捆木料。",
	"引水井接入温泉后，已解锁的种子四季都能播种。"]
const PACKS:={
	"frames":{"name":"田框材料","items":{"wood":6,"stone":3},"tip":"每两木一石可增建四畦，够做十二畦。"},
	"well":{"name":"打井材料","items":{"wood":4,"stone":4},"tip":"打井可缩短浇水时间，也是自动灌溉的第一步。"},
	"pump":{"name":"岛用泵组","items":{"steel":1,"bronze":2},"tip":"本人水利 2 级的同行学生接管，次晨起自动浇八畦。"},
	"valve":{"name":"分流阀组","items":{"quartz":2,"bronze":2,"steel":2},"tip":"需泵组和同行学生水利 4 级，自动浇十六畦。"},
	"humus":{"name":"田间补肥","items":{"humus":8},"tip":"本地空田施肥，肥力上限为 3。"}}
const DECOR:=["tile","lantern","bench","shrub","fence","tree","arch","sign"]
const PROJECTS:={
	"frames":{"name":"增加四畦","fee":60,"minutes":30,"cost":{"wood":2,"stone":1}},
	"well":{"name":"凿引水井","fee":90,"minutes":30,"cost":{"wood":4,"stone":4}},
	"pump":{"name":"接通泵组","fee":80,"minutes":30,"cost":{"bronze":2,"steel":1}},
	"valve":{"name":"加装分流阀","fee":120,"minutes":25,"cost":{"quartz":2,"bronze":2,"steel":2}}}
var farm:=Farm.new()
var layout:Site=farm.site
var address:=""
var opened:=4
var tier:=0
var start_day:=0
var engineer:=""
var planted:=0
var grown:=0
var previous:={}
var minute:=0.
var weather:=""
var stored_fields:Dictionary={}
var last_wet:=0
var revision:=0

static func bed(i:int) -> String:
	return "coast_"+str(i)

func init(isle:Dictionary,data:Dictionary={}) -> void:
	address=isle.id
	layout.survey(isle)
	opened=clampi(C.clean_int(data.get("opened"),4,16),4,16)
	tier=C.clean_int(data.get("tier"),0,2)
	start_day=C.clean_int(data.get("start"))
	engineer=str(data.get("engineer",""))
	planted=C.clean_int(data.get("planted"))
	grown=C.clean_int(data.get("grown"))
	previous=C.copy_data(data.get("previous"),{})
	last_wet=C.clean_int(data.get("last_wet"),0,16)
	if data.get("layout") is Dictionary:restore_layout(data.layout)
	if data.get("farm") is Dictionary:farm.restore(data.farm)
	for key:String in C.copy_data(data.get("materials"),{}):
		if key in C.ITEMS and C.clean_int(data.materials[key])>0:farm.materials[key]=C.clean_int(data.materials[key])
	# Loading an older save with a deed also grants the original four frames.
	for i in opened:
		var id:=bed(i)
		if id not in layout.pieces and id not in layout.stored:
			var starter:=Site.make("soil",Site.COAST,Site.slot(i))
			if layout.can_place(id,starter).ok:layout.set_piece(id,starter)
			else:layout.stored[id]=starter
		if id in layout.pieces:
			if not id in farm.plots:
				farm.plots[id]=farm.empty("coast",i)
				farm.plots[id].fallow=false
			farm.plots[id].index=i
			farm.plots[id].group="coast"
			farm.plots[id].locked=false
	for id:String in farm.plots.keys():
		if not id in layout.pieces or not id.begins_with("coast_"):farm.plots.erase(id)
	layout.reindex()

func restore_layout(value:Dictionary) -> void:
	var available:Array=["outpost","well"]
	for i in opened:available.append(bed(i))
	for name:String in ["pieces","stored"]:
		var group:Dictionary=C.copy_data(value.get(name),{})
		for id:String in group:
			var entry:Variant=group[id]
			if not entry is Dictionary or not entry.has_all(["kind","turn","x","y"]):continue
			if id not in available and not (id.begins_with("prop") and entry.kind in DECOR):continue
			if id in available and entry.kind!=("soil" if id.begins_with("coast_") else id):continue
			if id=="outpost" and not layout.open_quay:continue
			if not (typeof(entry.x) in [TYPE_INT,TYPE_FLOAT] and typeof(entry.y) in [TYPE_INT,TYPE_FLOAT]):continue
			var shape:=Site.make(entry.kind,Site.COAST,Vector2i(entry.x,entry.y),C.clean_int(entry.turn)%4)
			if name=="pieces":
				if layout.can_place(id,shape,false).ok:layout.set_piece(id,shape)
			else:
				layout.pieces.erase(id)
				layout.stored[id]=shape
				layout.reindex()

func save() -> Dictionary:
	return {"farm":farm.save(),"layout":layout.save(),"materials":farm.materials.duplicate(),
		"opened":opened,"tier":tier,"start":start_day,"engineer":engineer,"planted":planted,
		"grown":grown,"previous":previous.duplicate(true),"last_wet":last_wet}

func port() -> bool:
	return layout.open_quay and "outpost" in layout.pieces

func capacity() -> int:
	return 120 if port() else 24

func stock(isle:Dictionary) -> Dictionary:
	var bag:Dictionary=isle.warehouse.duplicate() if port() else {}
	for crop:String in C.CROPS:
		var n:=farm.quantity(crop)
		if n>0:bag[crop]=n
	return bag

func status() -> Dictionary:
	var active:=0
	var dry:=0
	for p:Dictionary in farm.plots.values():
		if p.crop=="" or p.ready:continue
		active+=1
		if not p.wet and not p.prewater:dry+=1
	return {"plots":farm.plots.size(),"active":active,"dry":dry,"ready":farm.ready_count(),
			"stock":farm.count(),"storage":capacity(),"spray":last_wet}

func present(t) -> String:
	if not t.sea.landed() or t.sea.trip.target!=address:return "请先登上已签地契的岛。"
	if t.minute<360 or t.minute>=1320:return "天色已晚，先回营地休息。"
	return ""

func deadline(t,cost:int) -> String:
	var warning:=present(t)
	if warning!="":return warning
	if cost+t.minute>1320:return "赶不上熄灯，先去营地休息。"
	if cost>=t.sea.minutes_left(t):return "请留出走回栈桥的时间，还剩 %d 分钟。"%t.sea.minutes_left(t)
	return ""

func crew(t,rank:int) -> String:
	if present(t)!="":return ""
	for id in t.sea.trip.crew:
		if t.staff.level(id,"水利")>=rank and not t.staff.pupils[id].stop:return id
	return ""

func unload(t) -> Dictionary:
	if present(t)!="":return C.fail(present(t))
	var pack:String=t.sea.trip.get("pack","")
	if pack not in PACKS:return C.fail("船上没有待卸的建材。")
	for key:String in PACKS[pack].items:
		farm.materials[key]=int(farm.materials.get(key,0))+PACKS[pack].items[key]
	t.sea.trip.pack=""
	t.sea.reconcile_load()
	revision+=1
	return t.done("isle_work",PACKS[pack].name+"已卸到驻点。")

func fields_for(op:String,t,seed:="") -> Array:
	var ids:=[]
	for id:String in farm.members("coast"):
		if op=="water" and (farm.plots[id].crop=="" or farm.plots[id].ready):continue
		if farm.issue(t,id,op,seed)=="":ids.append(id)
	return ids

func labor(t,ids:Array,op:String,seed:="") -> Dictionary:
	if present(t)!="":return C.fail(present(t))
	if op not in ["sow","water","harvest","fertilize"] or ids.is_empty():return C.fail("没有需要这种操作的田畦。")
	var checked:={}
	var incoming:=0
	for id:String in ids:
		if id in checked:return C.fail("一畦只需操作一次。")
		var issue:=farm.issue(t,id,op,seed)
		if issue!="":return C.fail(issue)
		checked[id]=true
		if op=="harvest":
			var crop:String=farm.plots[id].crop
			incoming+=C.CROPS[crop]["yield"]+int(crop=="wheat" and t.has_perk("harvest"))
	var price:int=C.CROPS[seed].seed*ids.size() if op=="sow" else 0
	if price>t.points:return C.fail("种子需要 %d 点，也可以种免费小麦。"%price)
	if op=="fertilize" and farm.materials.get("humus",0)<ids.size():return C.fail("驻点堆肥不足。")
	if incoming>0 and farm.count()+incoming>capacity():return C.fail("收成有 %d 件，田边存放处只剩 %d 位。先把作物装船。"%[incoming,maxi(0,capacity()-farm.count())])
	var per:=3 if op=="water" and "well" in layout.pieces else 5
	var duration:=per*ids.size()
	var time:=deadline(t,duration)
	if time!="":return C.fail(time)
	return {"ok":true,"minutes":duration,"cost":price,"op":op,"ids":ids,"n":incoming,"seed":seed}

func hand(t,ids:Array,op:String,seed:="") -> Dictionary:
	var order:=labor(t,ids,op,seed)
	if not order.ok:return order
	var detail:={}
	for id in ids:
		var item:=farm.apply_job(t,id,op,seed)
		if op=="sow":planted+=1
		if op=="harvest":
			detail[item.crop]=int(detail.get(item.crop,0))+item.n
			grown+=item.n
	var msg:String={"sow":"播下"+C.name_of(seed),"water":"浇水","harvest":"采收","fertilize":"施肥"}[op]
	if not detail.is_empty():msg=C.pretty(detail)+" 已存放在田边"
	else:msg+=" %d 畦"%ids.size()
	revision+=1
	t.engine.jump_to_hour((t.minute+order.minutes)/60.)
	return t.done("isle_work",msg+"　·　%d 分钟"%order.minutes,order)

func upgrade_plan(t,name:String,pos:Dictionary={}) -> Dictionary:
	if name not in PROJECTS:return C.fail("没有这项工程")
	var spec:Dictionary=PROJECTS[name]
	var reason:=deadline(t,spec.minutes)
	if reason!="":return C.fail(reason)
	var who:=""
	var lot:={}
	match name:
		"frames":
			if opened>=16:return C.fail("这块地已经有十六个田框。")
		"well":
			if "well" in layout.pieces or "well" in layout.stored:return C.fail("已经有一口引水井。")
			lot=pos if not pos.is_empty() else Site.make("well",Site.COAST,Site.WATERWELL)
			if lot.get("zone","")!=Site.COAST or lot.get("kind","")!="well":return C.fail("请选择本岛井位")
			var valid:=layout.can_place("well",lot)
			if not valid.ok:return valid
		"pump","valve":
			var rank:=2 if name=="pump" else 4
			if (name=="pump" and tier>=1) or tier==2:return C.fail("这项设备已经接通。")
			if name=="valve" and tier<1:return C.fail("先给井接上泵组。")
			if "well" not in layout.pieces:return C.fail("先把引水井放在含水层上。")
			if not t.achieved("smeltery"):return C.fail("需要先在镇上建成冶炼房。")
			if t.sea.trip.worked:return C.fail("每趟只能安排一项学生工程，下次再来吧。")
			who=crew(t,rank)
			if who=="":return C.fail("这项工程需要同行同学水利达到 %d 级。"%rank)
	if t.points<spec.fee:return C.fail("还差 %d 点。"%(spec.fee-t.points))
	var missing:={}
	for key:String in spec.cost:
		var n:=int(spec.cost[key])-int(farm.materials.get(key,0))
		if n>0:missing[key]=n
	if not missing.is_empty():return C.fail("驻点还缺 "+C.pretty(missing)+"。预约时可以选择带货。")
	return {"ok":true,"who":who,"name":name,"fee":spec.fee,"cost":spec.cost,"lot":lot,"minutes":spec.minutes}

func _enter(t,id:String,data:Dictionary) -> void:
	minute=t.minute
	weather=t.weather
	layout.set_piece(id,data)
	if data.kind=="soil":Soil.enter(self,id,data,{"group":"coast","index":int(id.substr(6))})

func upgrade(t,name:String,pos:Dictionary={}) -> Dictionary:
	var plan:=upgrade_plan(t,name,pos)
	if not plan.ok:return plan
	for key:String in plan.cost:
		farm.materials[key]-=plan.cost[key]
		if farm.materials[key]<=0:farm.materials.erase(key)
	t.pay({"cost":plan.fee})
	var desc:String=PROJECTS[name].name+"已完成"
	match name:
		"frames":
			var unused:=0
			for i in range(opened,opened+4):
				var id:=bed(i)
				var data:=Site.make("soil",Site.COAST,Site.slot(i))
				if layout.can_place(id,data).ok:_enter(t,id,data)
				else:
					layout.stored[id]=data
					unused+=1
			opened+=4
			if unused:desc+="　·　%d 个预定位置有物件，田框已收好。"%unused
		"well":
			_enter(t,"well",plan.lot)
		"pump","valve":
			engineer=plan.who
			tier+=1
			start_day=t.day+1
			t.sea.trip.worked=true
			desc=C.name_of(engineer)+"接好了"+("泵组" if tier==1 else "阀组")+"，次日起自动浇水。"
	revision+=1
	t.engine.jump_to_hour((t.minute+plan.minutes)/60.)
	return t.done("isle_work",desc)

func editable(id:String) -> String:
	if id=="outpost" and not layout.open_quay:return "这是分岛仓预留的工地，请在建设簿立项。"
	if id in farm.plots and farm.plots[id].crop!="":return "收完这一茬再搬动田框。"
	if id not in layout.pieces and id not in layout.stored:return "没有这个物件。"
	return ""

func plan_edit(t,id:String,location:Dictionary) -> Dictionary:
	var error:=present(t)
	if error!="":return C.fail(error)
	var add:=id==""
	var kind:String=location.get("kind","")
	var price:=0
	if add:
		if not kind in DECOR:return C.fail("选择一种装饰。")
		price=C.DECOR[kind]
	else:
		error=editable(id)
		if error!="":return C.fail(error)
		var current:Dictionary=layout.pieces.get(id,layout.stored.get(id,{}))
		if current.kind!=kind:return C.fail("无法替换物件类型。")
	if location.get("zone","")!=Site.COAST:return C.fail("请在本岛范围内选址。")
	var check:=layout.can_place(id if not add else "@",location)
	check.price=price
	if check.ok and price>t.points:
		check.ok=false
		check.message="还差 %d 点"%(price-t.points)
	return check

func edit(t,id:String,pos:Dictionary) -> Dictionary:
	var preview:=plan_edit(t,id,pos)
	if not preview.ok:return preview
	if id=="":id=layout.uid()
	elif id in farm.plots:
		Soil.leave(self,id)
		farm.plots.erase(id)
	if preview.price>0:t.pay({"cost":preview.price})
	_enter(t,id,pos)
	revision+=1
	return t.done("place","已安放"+C.name_of(pos.kind),{"piece":id})

func store(t,id:String) -> Dictionary:
	if present(t)!="":return C.fail(present(t))
	var reason:=editable(id)
	if reason!="":return C.fail(reason)
	if id not in layout.pieces:return C.fail("已经在收纳箱里。")
	if id in farm.plots:
		Soil.leave(self,id)
		farm.plots.erase(id)
		farm.rev+=1
	var data:Dictionary=layout.pieces[id]
	layout.pieces.erase(id)
	layout.stored[id]=data
	layout.reindex()
	revision+=1
	var suffix:=""
	if id=="outpost":suffix="，集货和补给暂停，库存保留。"
	if id=="well":suffix="，自动灌溉暂停，泵组留在井里。"
	return t.done("pack","收好"+C.name_of(data.kind)+suffix)

func spray_limit(on_day:int,forecast:String) -> int:
	if not "well" in layout.pieces:return 0
	var max_n:=0
	if tier>0 and on_day>=start_day:max_n=8*tier
	elif tier==2:max_n=8
	if layout.shore.shape==2:max_n=maxi(max_n,4)
	if layout.shore.shape==3 and forecast=="wind":max_n=16
	return max_n

func sprinkler_plan(on_day:int,forecast:String) -> Array:
	var limit:=spray_limit(on_day,forecast)
	if not limit:return []
	var origin:=Site.position(layout.pieces.well)
	var list:=farm.members("coast")
	var picked:=[]
	var others:=[]
	# Water live crops before empty soil. Closer beds break ties.
	list.sort_custom(func(a,b):return Site.position(layout.pieces[a]).distance_squared_to(origin)<Site.position(layout.pieces[b]).distance_squared_to(origin))
	for id in list:
		var p:Dictionary=farm.plots[id]
		if p.wet:continue
		if p.crop!="" and not p.ready:picked.append(id)
		else:others.append(id)
	picked.append_array(others)
	return picked.slice(0,limit)

func dawn(t) -> void:
	if t.weather=="rainy":farm.wet_by_rain()
	var ids:=sprinkler_plan(t.day,t.weather)
	last_wet=ids.size()
	for id in ids:
		farm.plots[id].wet=true
		farm.plots[id].watered_by="spray"
	farm.rev+=1

func dusk(t) -> void:
	var dry:=farm.close_fields(t)
	previous={"day":t.day,"dry":dry,"spray":last_wet,"weather":t.weather,"ready":farm.ready_count()}
	if dry>0:t.issue(t.sea.islands[address].name+"有 %d 畦缺水，今天暂停生长。"%dry)
