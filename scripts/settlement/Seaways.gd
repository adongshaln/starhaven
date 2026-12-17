extends "res://scripts/settlement/Freight.gd"

## Reproducible seasonal landfalls use a separate stream. They never displace
## the permanent islands in the atlas and never gate a required permit.
const TIDE_NAMES:=[["雨燕浅滩","春潮沙洲"],["琉璃沙嘴","星波浅濑"],["晚枫砂堤","潮汐小岬"],["薄冰沙洲","雪间浅滩"]]
const TIDE_LOOT:=[["humus","water"],["stone","flour"],["wood","bronze"],["quartz","steel"]]
const HULLS:={"locker":{"name":"双层货格","cost":160,"seaglass":3,"wood":4,"effect":"往返和补给船的额定载货量都增加 6 件。"},
	"glass":{"name":"观潮镜","cost":120,"seaglass":4,"bronze":1,"effect":"勘察每处营地小径都能节省 10 分钟。"}}
var shoals:Dictionary={}
var tide_cycle:=-1
var world_seed:=1
var records:Array=[]

func location(id:String) -> Dictionary:
	return islands.get(id,shoals.get(id,{}))

func port_name(record:Dictionary) -> String:
	return record.get("name",location(record.get("isle","")).get("name","过去的潮滩"))

func island_for_project() -> String:
	for i in range(records.size()-1,-1,-1):
		var code:String=records[i].isle
		if code in islands:return code
	for id:String in islands:
		if islands[id].seen>0:return id
	return ""

func set_tides(day:int) -> void:
	var cycle:=floori((day-1)/14.)
	if cycle==tide_cycle and shoals.size()==2:return
	tide_cycle=cycle
	var rng:=RandomNumberGenerator.new()
	rng.seed=world_seed*9959+cycle*3011+100103
	var next:={}
	var start:=rng.randi_range(0,5)
	for i in 2:
		var id:="tide_%d_%d"%[cycle,i]
		var form:=posmod(start+i*rng.randi_range(1,5),6)
		next[id]={"id":id,"name":TIDE_NAMES[cycle%4][i],"shape":form,"index":i,"distance":0,
			"seasonal":true,"until":(cycle+1)*14,"seed":rng.randi()&0x7fffffff,"orientation":rng.randf_range(-.62,.62),
			"width":rng.randf_range(.896,1.186),"aspect":rng.randf_range(.773,1.17),"stock":TIDE_LOOT[cycle%4][i],
			"yield":(7 if i==0 else 4) if cycle%4!=3 else 2,"seen":0,"visits":0,"repaired":0,"repair":"tide",
			"outpost":false,"warehouse":{},"cargo":0,"deed":false}
	shoals=next

func ship_gear(t,id:String) -> Dictionary:
	if not id in HULLS:return C.fail("没有该图纸")
	if t.eligible_teacher()!="":return C.fail(t.eligible_teacher())
	if not t.active("pier"):return C.fail("需要码头")
	if id in fittings:return C.fail("已完成改装")
	if not trip.is_empty():return C.fail("已有船期，返港后再改装")
	var spec:Dictionary=HULLS[id]
	var cost:=C.cost(spec)
	if t.missing(cost)!="":return C.fail(t.missing(cost))
	t.pay(cost)
	fittings[id]=t.day
	return t.done("vessel",spec.name+"已经装船")

func minutes_left(c) -> int:
	if trip.is_empty() or trip.phase!="island":return 0
	return maxi(0,(int(trip.end)-c.day)*1440+int(trip["return"])-ceili(c.minute))

func cargo_save(data:Dictionary) -> void:
	data.shoals=shoals.duplicate(true)
	data.tide_cycle=tide_cycle
	data.camps=warehouses_saved()
	data.fittings=fittings.duplicate()

func cargo_restore(data:Dictionary) -> void:
	fittings=C.copy_data(data.get("fittings"),{})
	var before:Dictionary=C.copy_data(data.get("shoals"),{})
	var when:=C.clean_int(data.get("tide_cycle"),0)
	tide_cycle=-1
	set_tides(when*14+1)
	for key in shoals:
		if before.get(key) is Dictionary and before[key].has_all(shoals[key].keys()):shoals[key]=before[key]

func ensure_map(dest:Dictionary) -> void:
	if dest.is_empty():return
	if not dest.get("survey") is Dictionary or not dest.survey.get("nodes") is Array:
		dest.survey=preload("res://scripts/settlement/TrailMap.gd").new().generate(dest)

func survey_offer(c,index:int) -> Dictionary:
	if not trip.get("at_sea",false) or trip.get("delivery",false) or trip.phase!="island":return C.fail("请先登岛")
	var island:=location(trip.target)
	var list:Array=island.get("survey",{}).get("nodes",[])
	if index<0 or index>=list.size():return C.fail("找不到这条小径")
	var route:Dictionary=list[index]
	var wait:int=int(route.last)+7-c.day
	if route.last>0 and wait>0:return C.fail("采过的物资还需要 %d 天恢复"%wait)
	var minutes:=maxi(15,int(route.minutes)-10*int(fittings.has("glass")))
	if c.minute<360 or c.minute+minutes>1320:return C.fail("请在清晨到晚上 22:00 之间勘察。可以在营地等待天亮。")
	if minutes_left(c)<=minutes:return C.fail("返航前仅余 %d 分钟，请留足回码头的时间。"%minutes_left(c))
	if c.staff.pupils[trip.crew[0]].stop:return C.fail("同行同学需要休养，先返回码头。")
	if remaining()<int(route.n):return C.fail("还缺 %d 个船舱空位"%(int(route.n)-remaining()))
	return {"ok":true,"minutes":minutes,"item":route.item,"n":int(route.n),"key":index,
		"message":"往返 %d 分钟　·　%s ×%d"%[minutes,C.name_of(route.item),route.n]}

func survey(c,index:int) -> Dictionary:
	var plan:=survey_offer(c,index)
	if not plan.ok:return plan
	var island:=location(trip.target)
	var node:Dictionary=island.survey.nodes[index]
	var collected:=load_items(plan.item,plan.n)
	if collected!=plan.n:return C.fail("船舱余量发生变化")
	node.last=c.day
	node.visits+=1
	if not trip.has("walks"):trip.walks=[]
	trip.walks.append(node.name)
	if node.visits==1:
		c.book.note("landfall/"+island.id+"/"+str(index),c.day,island.name+" · "+node.name,node.text)
	c.engine.jump_to_hour((c.minute+plan.minutes)/60.)
	return c.done("survey",plan.message+"，已装船。",{"index":index,"isle":island.id,"granted":collected})
