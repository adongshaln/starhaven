extends RefCounted
## A second district needs a new deed, a real round trip and a local warehouse.
## The original P04 deed and the eight valley milestones stay unchanged.
const C=preload("res://scripts/settlement/Charter.gd")
const CODE:="deed/"
const STOPS:=[
	["海上的第二盏灯","在两座不同的常驻岛上建成分岛仓。","outpost",2],
	["从两端归来","至少有两条航线实际带回过自动补给。","service",2],
	["三片海域","从近海、中海和远海各一座设仓的岛运回货物。","regions",3],
	["六种风土","从六种地貌的驻点各运回至少一批货。","shapes",6]
]
const REWARDS:={
	"outpost":"分岛仓每日多收 1 件当地特产。",
	"service":"可将单条补给线的检查间隔缩短至每天。",
	"regions":"载人航次与补给船都多 4 个货位。",
	"shapes":"获得群岛灯塔图纸。建好后，每班自动补给只耗 1 份原粮。"
}
var automated:Dictionary={}
var stamps:Dictionary={}

static func transport(code:String) -> bool:
	return code in ["P03","P04"] or code.begins_with(CODE)

static func deed(code:String) -> bool:
	return code=="P04" or code.begins_with(CODE)

static func supplies(depth:int) -> Dictionary:
	return [{"bread":6,"wood":6,"stone":4,"bronze":1},
		{"bread":8,"wood":8,"stone":4,"bronze":2,"steel":1},
		{"bread":10,"wood":8,"stone":6,"bronze":2,"steel":2}][clampi(depth,0,2)].duplicate()

static func issue(t,id:String) -> String:
	if "7" not in t.tasks.milestones:return "先从首座分岛仓完成两次运货，达成「第二个家」。"
	if not t.active("hall"):return "把会堂放回镇上，才能商议新地契。"
	if not t.active("pier"):return "旧码头暂停运营，请先放回。"
	if not id in t.sea.islands:return "季节浅滩不能长期定居。"
	var dest:Dictionary=t.sea.islands[id]
	if dest.deed:return "已经取得这座岛的地契。"
	if not dest.repaired:return "先上岛修复本地设施。"
	if not id in t.sea.options():return "还没有通往这里的海路。"
	if CODE+id in t.tasks.accepted:return "该岛已受理，去码头装船。"
	return ""

static func propose(t,id:String) -> Dictionary:
	var err:=issue(t,id)
	if err!="":return C.fail(err)
	if t.eligible_teacher()!="":return C.fail(t.eligible_teacher())
	var dest:Dictionary=t.sea.islands[id]
	var code:=CODE+id
	var letter:={"code":code,"title":dest.name+"地契","text":"请把建材和食物交到"+dest.name+"。签好地契后，挑选新仓的位置，接通补给线。","who":"",
		"days":0,"until":0,"cost":supplies(dest.distance),"isle":id,"wish":false,
		"receipt":dest.name+"有了第一页地籍。田地、库存、工程和往返班次都记在这座岛的名下。",
		"earned":0,"paid":{},"receipts":[],"started":t.day,"serial":t.tasks.serial+1}
	return t.tasks.enroll(t,letter)

func totals(t) -> Dictionary:
	var sites:=0
	var regions:={}
	var shapes:={}
	for island:Dictionary in t.sea.islands.values():
		if not island.outpost:continue
		sites+=1
		if not island.cargo:continue
		regions[int(island.distance)]=true
		shapes[int(island.shape)]=true
	return {"outpost":sites,"service":automated.size(),"regions":regions.size(),"shapes":shapes.size()}

func landed(t,id:String,automatic:bool) -> void:
	if automatic:automated[id]=t.day
	check(t)

func check(t) -> void:
	if not "7" in t.tasks.milestones:return
	var score:=totals(t)
	for entry in STOPS:
		if entry[2] in stamps or score[entry[2]]<entry[3]:continue
		stamps[entry[2]]=t.day
		t.book.note("board/"+entry[2],t.day,entry[0],entry[1]+"　"+REWARDS[entry[2]])
		t.notify(entry[0]+"　"+REWARDS[entry[2]])

func goal(t) -> Array:
	for entry in STOPS:
		if entry[2] not in stamps:return [entry[0],entry[1],"council"]
	return ["联岛议事","六种风土都已记录。去看看轮航班次和各岛收成。","council"]

func save() -> Dictionary:
	return {"automated":automated.duplicate(),"stamps":stamps.duplicate()}

func restore(data:Dictionary) -> void:
	automated.clear()
	stamps.clear()
	if data.get("automated") is Dictionary:
		for id in data.automated:
			if id is String and id.begins_with("isle_") and C.clean_int(data.automated[id])>0:
				automated[id]=C.clean_int(data.automated[id])
	if data.get("stamps") is Dictionary:
		for key in REWARDS:
			var day:=C.clean_int(data.stamps.get(key))
			if day>0:stamps[key]=day

func reconcile(t) -> void:
	for id in automated.keys():
		if not id in t.sea.islands or not t.sea.islands[id].deed:automated.erase(id)
	check(t)
	if "service" not in stamps:
		for line:Dictionary in t.sea.service.lines.values():
			if line.period==1:line.period=2
