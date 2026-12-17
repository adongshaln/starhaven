extends RefCounted
## Each course occupies a real shift and a physical station. The first class
## per site commissions its advanced service. Service depends on the building
## still being present, while the named first class survives a move or rebuild.
const C=preload("res://scripts/settlement/Charter.gd")
const COURSES:={
	"river_wheel":{"title":"引水入桶","skill":"水利","partner":"well","price":{"cost":20,"wood":1},"goods":{"water":4},
		"basic":"引水井的通水上限增加 2 片。","advance":"每个已通水的供区增加 4 份晨间水量，菜园与温室共用一池。","tip":"雨天多收 2 份储水。可在农田页面给一排田浇水。"},
	"birch_retreat":{"title":"抚育疏林","skill":"营造","partner":"dorm","price":{"cost":60,"stalk":2},"goods":{"wood":10,"humus":2},
		"basic":"每班休息多恢复 5 精力。","advance":"休息时再恢复 2 心情，降低 2 压力。","tip":"照管林下幼苗，收集间伐木与腐叶土。普通班也能补足建材。"},
	"sun_nursery":{"title":"暖床堆肥","skill":"农艺","partner":"glasshouse","price":{"cost":36,"water":1,"stalk":4},"goods":{"humus":12},
		"basic":"本岛有肥力的田畦轮作时，品质额外升一档。","advance":"本岛肥力至少 2 的田畦新种三、四日作物时，首熟少等一天。","tip":"肥力、轮作和天数都在播种时确定。番茄二采仍需两天。"},
	"engine_yard":{"title":"双炉配件","skill":"机械","partner":"shed","price":{"cost":60,"iron":6,"copper":6,"coal":2},"goods":{"steel":2,"bronze":2},
		"basic":"每班机收、机播的作业费降低 8 点。","advance":"每班共节省 12 点，不改变种子费、驾驶证或车道要求。","tip":"实习者需要本人驾驶证，镇里需有拖拉机和冶炼房。整备库有独立的配件炉。"},
	"reed_basin":{"title":"水洗矿砂","skill":"矿务","partner":"mine_station","price":{"cost":48,"water":1,"stone":3},"goods":{"iron":5,"copper":4,"quartz":1,"coal":2},
		"basic":"雨天早晨多存 3 份水。","advance":"每天早晨额外净出 1 份储水，雨天合计 4 份。","tip":"从矿车站取回尾砂，在沉淀池中淘洗。无需占用老师下矿的机会。"},
	"signal_house":{"title":"灯语换货","skill":"航务","partner":"observatory","price":{"cost":48,"bread":3,"water":1},"goods":{"stone":10,"coal":4,"iron":4},
		"basic":"与测候台联用，预报和推演可看到 4 天后。","advance":"天气及经营推演延长至 6 天后。手动班表仍可排四天。","tip":"实习者持有领航证，且旧码头可用。向过港船队换取物资，不占用自家船。"},
}
var rolls:Dictionary={}

static func place_of(id:String) -> String:
	var index:=C.STATIONS.find(id)
	return C.ZONES[index][0] if index>=0 else ""

func requirement(t,id:String) -> String:
	if not id in COURSES:return "没有这个实习站"
	if not t.achieved("hall"):return "先让星穗会堂落成"
	var partner:String=COURSES[id].partner
	if not t.achieved(partner):return "先建好"+C.name_of(partner)
	if t.layout.station_lots(id).is_empty():return "先开垦一片"+place_of(id)
	return ""

func trained(t,id:String) -> bool:
	return id in rolls and t.active(id)

func all_done() -> bool:
	return rolls.has_all(C.STATIONS)

func range_days(t) -> int:
	if not t.active("observatory"):return 1
	if not t.active("signal_house"):return 3
	return 6 if "signal_house" in rolls else 4

func rest(t) -> Vector3i:
	if not t.active("birch_retreat"):return Vector3i.ZERO
	return Vector3i(5,2,-2) if "birch_retreat" in rolls else Vector3i(5,0,0)

func savings(t) -> int:
	if not t.active("engine_yard"):return 0
	return 12 if "engine_yard" in rolls else 8

func dawn(t) -> void:
	if not t.active("reed_basin"):return
	var n:=int(t.weather=="rainy")*3+int("reed_basin" in rolls)
	if n>0:
		t.items.water+=n
		t.ledger.affairs.append("芦湾净水园 · 储水 +%d"%n)

func check_job(t,who:String,id:String) -> String:
	if not id in COURSES or not t.active(id):return "这座实习站尚未开放"
	var course:Dictionary=COURSES[id]
	if not t.active(course.partner):return "请先启用"+C.name_of(course.partner)
	if t.staff.level(who,course.skill)<2:return "本人%s需达到 2 级"%course.skill
	var learner:Dictionary=t.staff.pupils[who]
	if id=="engine_yard":
		if not learner.cert:return "本人未取得驾驶证"
		if not t.tractor or not t.active("smeltery"):return "需要已购拖拉机和冶炼房"
	if id=="signal_house":
		if not learner.pilot:return "本人未取得领航证"
		if not t.active("pier"):return "需要启用旧码头"
	return ""

static func relies_on(id:String,other:String) -> bool:
	if not id in COURSES:return false
	if other==id or other==COURSES[id].partner:return true
	return (id=="signal_house" and other=="pier") or (id=="engine_yard" and other=="smeltery")

static func harvest(id:String,weather:String) -> Dictionary:
	if not id in COURSES:return {}
	var goods:Dictionary=COURSES[id].goods.duplicate()
	if id=="river_wheel" and weather=="rainy":goods.water+=2
	return goods

func launch(t,order:Dictionary) -> String:
	var id:String=order.target
	var reason:=check_job(t,order.who,id)
	if reason!="":return reason
	var price:Dictionary=COURSES[id].price
	var shortage:String=t.missing(price)
	if shortage!="":return shortage
	for other:Dictionary in t.staff.orders.values():
		if other.get("started",false) and other.job=="seminar" and other.target==id and other.who!=order.who:
			return "本班已有同学在这座站点实习"
	order.escrow=t.pay(price)
	return ""

func finish(t,order:Dictionary) -> Dictionary:
	var id:String=order.target
	if not id in COURSES or not order.has("escrow"):return C.fail("缺少实习登记")
	if not t.active(id):
		t.refund(order.escrow)
		return C.fail("实习站已停用，本班费用退回")
	var first:=id not in rolls
	var who:String=order.who
	var name_:String=C.name_of(who)
	var course:Dictionary=COURSES[id]
	var goods:=harvest(id,t.weather)
	t.grant(goods)
	var line:String=course.title+" · "+C.pretty(goods)
	if first:
		rolls[id]={"day":t.day,"who":who,"count":0,"last":who,"latest":t.day}
		t.adjust(who,2,"完成北原首班实习")
		t.joy=mini(100,t.joy+1)
		t.book.note("district/"+id,t.day,C.name_of(id)+" · "+course.title,
			name_+"参加了这里的第一次实习。"+course.advance)
		t.notify("%s负责的%s已开通进阶服务"%[name_,C.name_of(id)])
		line+=" · 进阶服务开通"
		if all_done():
			t.book.note("district/all",t.day,"通往北原的六条路","六站都留下了同学们的名字。建设簿里添了一张六站纪念路标图纸。")
			t.notify("北原六站全部开课，获得六站纪念路标图纸。")
	rolls[id].count+=1
	rolls[id].last=who
	rolls[id].latest=t.day
	t.ledger.affairs.append(name_+" · "+line)
	return t.done("seminar",line,{"who":who,"target":id,"first":first,"goods":goods})

func save() -> Dictionary:
	return rolls.duplicate(true)

func restore(data:Dictionary) -> void:
	rolls.clear()
	for id in C.STATIONS:
		var row:Dictionary=C.copy_data(data.get(id),{})
		if not C.is_student(str(row.get("who",""))):continue
		var initial:=maxi(1,C.clean_int(row.get("day"),1))
		rolls[id]={"day":initial,"who":row.who,"count":maxi(1,C.clean_int(row.get("count"),1)),
			"last":row.last if C.is_student(str(row.get("last",""))) else row.who,"latest":maxi(initial,C.clean_int(row.get("latest"),initial))}
