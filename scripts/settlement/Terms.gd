extends RefCounted
## Six points in the same played career. The packed templates are read-only.
## Saving starts from a separate normal slot and uses the normal archive rules.
const Shelf=preload("res://scripts/settlement/SaveShelf.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const ROOT:="res://assets/campaign/"
const LIST:={
	"club":{"title":"营地的第一晚","label":"灯下河湾","time":[1,1080],"asset":"evening_easel","goal":"完成一次放学聚会",
		"blurb":"第一批麦子已经献给祭坛。食堂备好了晚饭，第一天的工作刚刚结束。",
		"how":"按 U，选两到四位同学。完成一桌后可以按 P 保存合照。21:20 前可开桌，错过了明晚再来。","action":"接受邀请"},
	"machine":{"title":"第一班机收","label":"北原麦浪","time":[9,540],"asset":"tractor","goal":"让爱丽丝收完这班小麦",
		"blurb":"驾驶证已经到手。爱丽丝正在北原收麦，河边还有两位同学在修码头。",
		"how":"跟随爱丽丝观察车道。空格继续，或按 X 到下个时段。12 时收工入仓，下午还有机播班。","action":"跟着爱丽丝"},
	"shore":{"title":"潮水退去时","label":"潮汐港","time":[10,600],"asset":"boat","goal":"完成首次外岛往返",
		"blurb":"小船刚在第一座岛靠岸。日奈随行，镇上的同学已接手今天的农田。",
		"how":"在岸上找修复点，看看还有哪些当地特产可以带走。可以按时返航，留守工作也会正常结算。","action":"查看岸上工作"},
	"market":{"title":"夏日赶集","label":"果香码头","time":[76,840],"asset":"counter_2","goal":"完成一场有成交的集市",
		"blurb":"八株果树已经扎根。四个摊位备好了货，亚子会接待今天的五轮客人。",
		"how":"选摊位看报价和存货。按空格等下一轮客人，18 时退回余货。按 V 也能为下一场备货。","action":"去看摊位"},
	"campus":{"title":"北原六站","label":"六站学园","time":[169,360],"asset":"river_wheel","goal":"再完成一班北原实习",
		"blurb":"六种地貌都有了实习站。宿舍能让六位同学同时出勤，两个位置还空着。",
		"how":"按 N 选择一个站点。例如请日奈去河湾水车坊。选定空班并安排，12 时或 18 时检查实习产物。","action":"查看实习站"},
	"lesson":{"title":"给门口留条路","label":"木工课堂","time":[195,720],"asset":"lesson_build","goal":"给优香签发营造结业",
		"blurb":"爱丽丝刚讲完第一堂营造课。优香带回了两道课题，明天就能独立实作。",
		"how":"在教学委托里完成两道题。请优香明天采木、采石或施工一班，收工后按 I 签发结业。","action":"回到教学委托"}
}

static func file(id:String) -> String:
	return ROOT+id+".town" if id in LIST else ""

static func matches(id:String,data:Dictionary) -> bool:
	if id not in LIST or not data.has("seasons"):return false
	var start:Array=LIST[id].time
	return data.get("current_day",0)==start[0] and data.get("game_minutes",0)==start[1] and data.seasons.sea.seed==838293

static func fork(id:String) -> Dictionary:
	if id not in LIST:return {}
	var path:=file(id)
	if not matches(id,Shelf.Archive.read(path)):return {}
	var result:=Shelf.fork({"load":path,"type":"seasons"},LIST[id].label)
	result.term=id
	return result

static func start(t,id:String) -> void:
	if id in LIST:t.flags.term=id

static func pending(t) -> String:
	var key=t.flags.get("term","")
	return str(key) if key is String and key in LIST and not t.flags.has("term_done") and not t.flags.has("term_hide") else ""

static func achieved(t,id:String) -> bool:
	match id:
		"club":return t.club.count>0
		"machine":return t.flags.has("driver")
		"shore":return t.sea.trips>0
		"market":return t.market.attended>2
		"campus":
			for row in t.districts.rolls.values():
				if row.latest>=LIST.campus.time[0]:return true
		"lesson":return t.lessons.earned("营造","yuuka_pajama")
	return false

static func check(t) -> void:
	var id:=pending(t)
	if id=="" or not achieved(t,id):return
	t.flags.term_done=t.day
	t.book.note("term/"+id,t.day,LIST[id].title,LIST[id].goal+"。这一天记在了镇志里。")
	t.notify("体验目标完成　·　"+LIST[id].title+"。可以继续经营。")

static func hide(t) -> Dictionary:
	if pending(t)=="":return C.fail("已经没有体验目标。")
	t.flags.term_hide=true
	return t.done("term","已收起体验提示，小镇可以继续经营。")
