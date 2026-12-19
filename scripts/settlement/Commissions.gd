extends RefCounted
const C=preload("res://scripts/settlement/Charter.gd")
const Council=preload("res://scripts/settlement/Council.gd")
const MILESTONES:=[
	["陌生的山谷","读完或略过序章，收一畦小麦。","field"],
	["第一桌饭","把收成放上镇心祭坛，修食堂，再留两份粮做饭。","kitchen"],
	["北路尽头","建引水井，在北原选一块荒地并派人施工。","build"],
	["谁来接班","由同学收割和播种。考取驾照，或两人接力收播同一批四畦。","staff"],
	["离岸的第一天","修复码头，带同伴完成一次近海工程并回家。","sea"],
	["灶热仓满的日子","完成一项公共委托，建好食堂、井、温室、磨坊和谷仓。","tasks"],
	["第一届丰收祭","建设 72、幸福 75，建成星穗会堂。","build"],
	["第二个家","建分岛仓，从那里带回两次货物。","sea"],
	["正式建镇","让全员有家、有去处，食堂和井连续保障三晚。","city"],
]
const OPTIONAL:={
	"hand":["今天谁浇田","老师和同学在同一天都浇过水。"],
	"copper":["第一车矿","从铜矿带回第一车矿石。"],
	"bronze":["第一炉锭","在冶炼房炼出第一批铜锭。"],
	"spray":["清晨的四畦","让喷头在清晨实际浇到田。"],
	"driver":["轮到我了","持证同学完成第一班机耕。"],
	"first_market":["集市开张","在集市完成第一笔交易。"],
	"leader":["一起教一堂课","让 4 级学生同班带教另一名同学。"],
}
const NOTES:={
	"W01":["第一份配菜","给爱丽丝留 2 份胡萝卜。已经用掉了也可以交 2 份小麦。",0,{"carrot":2},"在教室门口，爱丽丝把第一份配菜单郑重收入了冒险日志。"],
	"W02":["一起看新芽","安排提出人在农田护理或手浇四畦。",3,{},"今天学会了分辨新芽上的露水和浇过的水珠。"],
	"W03":["放学后","给提出人安排一个休息的下午，14 点到 18 点一起去教室聊聊。",3,{},"下课的铃声响了。我们说好，偶尔也要有一个空白的下午。"],
	"P01":["修一条去港口的路","备好木料和麦子，送交后再派 1 人班施工。",7,{"wheat":12,"wood":4},"河堤小路一直铺到码头，踩上去稳当，连水声都显得近了。"],
	"P02":["校园餐会","带上四个面包和当季蔬菜，给轮值同学送午餐。",7,{"bread":4},"烤箱边多了一张便当食谱。下次出航可以轻松些了。"],
	"P03":["在岛上留下路标","预约航次时装上木石，靠岸后请同行学生修复岸边。",7,{"wood":6,"stone":4},"小船再也不会认错落脚点。岛仓的集货速度翻倍。"],
	"P04":["第二个家","将面包和木石带往修好设施的岛，交付后可立项分岛仓。",14,{"bread":8,"wood":8,"stone":4},"海对岸也有了我们可以落笔签字的一块地。"],
	"R01":["邻里送汤","大家送来了一锅汤。幸福低于 30 时可以免费领当日餐份。",1,{},"把锅洗干净，我们约好了下次轮到自己。"]
}
var council:=Council.new()
var news:=preload("res://scripts/settlement/Bulletins.gd").new()
var paths:=preload("res://scripts/settlement/Practicum.gd").new()
var accepted:Dictionary={}
var finished:Dictionary={}
var milestones:Dictionary={}
var public_count:=0
var wishes:=0
var serial:=0
var early_harvests:Dictionary={}
var relay:Dictionary={}
var archive:Array=[]
var festival:Dictionary={}
var fairs:Array=[]

func check(c) -> void:
	news.publish(c)
	if c.ledger.hand>0 and c.ledger.student>0:c.flags.hand=c.day
	var outpost:=false
	for isle:Dictionary in c.sea.islands.values():
		if isle.outpost and isle.cargo>=2:outpost=true
	var prologue:Dictionary=c.book.get_entry("ST01")
	var earned:Array=[
		prologue.get("completed",false) and c.flags.has("wheat"),
		c.flags.has("offered") and c.achieved("kitchen") and c.meals>0,
		c.achieved("well") and not c.layout.clearings.is_empty(),
		c.flags.has("worker_harvest") and c.flags.has("worker_sow") and (not c.staff.drivers.is_empty() or relay.size()>=4),
		c.achieved("pier") and c.sea.trips>0 and c.sea.any_repair(0),
		public_count>0 and c.score>=72,
		c.achieved("hall"),outpost and c.achieved("hall"),c.city.founded_day>0
	]
	for i in earned.size():
		if not earned[i] or milestones.has(str(i)):continue
		milestones[str(i)]=c.day
		c.notify("达成 · "+MILESTONES[i][0])
		if i==7:council.check(c)
		if i==7:c.book.note("council",c.day,"再次点亮的航图","会堂开放了联岛议事。前往码头查看各座常驻岛的地契、班次和仓位。")
		if i==3:c.book.note("ST07",c.day,"田埂上的接力","老师不在也有人接过工具。班表可以按天重复，食堂也能自动留粮了。")

func goal(c) -> Array:
	var f:Dictionary=c.flags
	if c.sea.away():return ["船上日记","靠岸后可勘测、施工、带回当地特产。","sea"]
	if not c.staff.strike.is_empty():return ["长桌会议","一起谈复工条件，给大家留下恢复时间。","staff"]
	if not c.papers.is_empty():return ["学园来信","一张排程考卷等老师批阅。","exam"]
	if not f.has("offered"):
		if c.farm.count()>0:return ["第一次献祭","点发光的祭坛，放上刚收获的作物。","altar"]
		if c.farm.ready_count()>0:return ["麦子熟了","点金黄色的麦穗，把收成带回仓库。","field"]
		return ["第一束麦穗","播下免费小麦，18 点前浇水，隔日收割。","field"]
	if not c.achieved("kitchen"):return ["篝火旁的空地","打开建设簿，花 30 点建露天食堂。","build"]
	if not c.meals:return ["留两份做晚餐","水壶浇透试种田，等胡萝卜长好，取两份做饭。","kitchen"]
	if c.minute<1080:
		var dry:=0
		for p:Dictionary in c.farm.plots.values():
			if p.crop!="" and not p.ready and not p.wet:dry+=1
		if dry>0:return ["今天还有 %d 畦缺水"%dry,"18 点前手浇，缺水的田会暂停生长。","field"]
	if not c.achieved("well"):
		if c.projects.has("well"):return ["等一班施工","在班表派一位同学，完成引水井。","staff"]
		if c.points<90:return ["为水井存下 90 点","种小麦，浇水，再去休息。明早会有新的收成。","field"]
		if c.items.wood<4:return ["收集四份木料","请一位同学采木，收工后建引水井。","staff"]
		return ["引水到菜园","在建设簿选择引水井，立项后安排施工。","build"]
	for index in [2,3,8,5,4,6,7]:
		if not milestones.has(str(index)):return MILESTONES[index]
	return council.goal(c)

func choices(c) -> Array:
	var list:=[]
	if c.achieved("kitchen"):list.append("W01")
	if c.meals>0 and c.farm.plots.size()>=4:list.append("W02")
	for id:String in c.staff.roster:
		if c.staff.xp(id,"机械")>=2:list.append("W03");break
	if not c.layout.clearings.is_empty():list.append("P01")
	if c.active("mill") and c.active("oven"):list.append("P02")
	if c.active("pier") and c.sea.trips>0 and c.sea.island_for_project()!="":list.append("P03")
	if c.achieved("hall") and c.active("pier") and not c.sea.progress.is_empty():list.append("P04")
	if c.joy<30 and c.minute<1320 and int(finished.get("R01",0))<c.day:list.append("R01")
	for row:Dictionary in news.current(c):list.append(row.code)
	var result:=[]
	for code:String in list:
		if code in accepted or (code in finished and code!="R01"):continue
		result.append(info(c,code))
	return result

func info(c,code:String) -> Dictionary:
	if accepted.has(code):return accepted[code]
	if code.begins_with("D") or code.begins_with("Q"):return news.offer(c,code,serial+1)
	var person:=""
	var is_wish:=code.begins_with("W")
	var spec:Array=NOTES.get(code,[])
	if code=="W01":person="arisu_maid"
	if code=="W02":person="hina_dress"
	if code=="W03":
		for who:String in c.staff.roster:
			if c.staff.xp(who,"机械")>=2:person=who;break
	if spec.is_empty():return {}
	var price:Dictionary=spec[3].duplicate()
	if code=="P02":price[["carrot","bean","carrot","radish"][C.season(c.day)]]=4
	var island:String=c.sea.island_for_project() if code=="P03" else ""
	return {"code":code,"who":person,"title":spec[0],"text":spec[1],"days":spec[2],"cost":price,
		"until":news.due(c.day,int(spec[2]),c.minute) if spec[2] else 0,"isle":island,"wish":is_wish,"receipt":spec[4],
		"earned":0,"paid":{},"receipts":[],"started":c.day,"serial":serial+1}

func accept(c,code:String) -> Dictionary:
	var target:Dictionary={}
	for info_row:Dictionary in choices(c):
		if info_row.code==code:target=info_row;break
	if target.is_empty():return C.fail("这张委托已不在公告栏")
	return enroll(c,target)

func enroll(c,target:Dictionary) -> Dictionary:
	var code:String=target.code
	if code in accepted or (code in finished and code!="R01"):return C.fail("这项委托已经登记。")
	var taken:=0
	var capacity:=2+int(c.amenity("guest_board"))
	for row:Dictionary in accepted.values():
		if row.wish==target.wish:taken+=1
	if target.wish and news.signed>=2:return C.fail("一天最多接受两份心愿")
	if target.wish and taken>=capacity:return C.fail("最多同时追踪 %d 份心愿"%capacity)
	if target.wish:news.signed+=1
	if code=="R01":
		c.dining.relief(c)
	elif not target.wish and taken>=1+int(c.score>=50):return C.fail("公共工程栏已满，建设 50 开放第二项")
	accepted[code]=target
	serial+=1
	if code=="R01":return finish(c,code)
	return c.done("accept","接下了「"+target.title+"」")

func balance(code:String) -> Dictionary:
	var a:Dictionary=accepted.get(code,{})
	var rem:={}
	for key in a.get("cost",{}):
		var diff:=int(a.cost[key])-int(a.paid.get(key,0))
		if diff>0:rem[key]=diff
	return rem

func contribute(c,code:String,partial:=false,swap:=false) -> Dictionary:
	if not accepted.has(code):return C.fail("请先接受委托")
	if c.eligible_teacher()!="":return C.fail(c.eligible_teacher())
	var a:Dictionary=accepted[code]
	if Council.transport(code):return C.fail("从码头预约航次并装船，靠岸后交付")
	if code=="W02":
		if a.earned<4:return C.fail("请安排%s再照料 %d 畦"%[C.name_of(a.who),4-a.earned])
		return finish(c,code)
	if code=="W03":return c.attend_class(a.who)
	if code in c.projects:return C.fail("物资已交齐，安排施工班即可")
	if swap and code=="W01" and a.paid.is_empty():a.cost={"wheat":2}
	var amount:=balance(code)
	var allow_reserved:=not a.has("activity")
	if not partial and a.earned<a.get("need",0):
		return C.fail("%s　%d / %d"%[a.goal,a.earned,a.need])
	if partial:
		for k in amount:amount[k]=mini(amount[k],c.available(k,allow_reserved))
		if amount.values().all(func(n):return n==0):return C.fail("没有可放进箱子的货物")
	var reason:String=c.missing(amount,allow_reserved)
	if reason!="":return C.fail(reason)
	if not amount.is_empty():a.receipts.append(c.pay(amount,allow_reserved))
	for k in amount:a.paid[k]=int(a.paid.get(k,0))+int(amount[k])
	if not balance(code).is_empty():return c.done("partial","还需 "+C.pretty(balance(code)))
	if a.earned<a.get("need",0):return c.done("partial","物资已齐，接下来要"+a.goal)
	if code=="P01":
		c.projects[code]={"kind":"road","name":a.title,"work":1,"remaining":1,"held":0,"id":code}
		return c.done("commission","材料交齐，请安排 1 人班施工")
	return finish(c,code)

func finish(c,code:String) -> Dictionary:
	if not accepted.has(code):return C.fail("已完成签收")
	var a:Dictionary=accepted[code]
	if Council.transport(code) and (c.sea.trip.get("project","")!=code or not c.sea.trip.get("worked",false) or not c.sea.trip.get("cargo_out",{}).is_empty()):return C.fail("请带着托管物资从指定港口签收。")
	if a.earned<a.get("need",0) or (a.has("activity") and not balance(code).is_empty()):return C.fail("还有交付条件没有完成")
	accepted.erase(code)
	news.achieved(c,a)
	finished[code]=c.day
	var reward:=""
	if a.wish:
		var by:int=c.adjust(a.who,4,a.title)
		wishes+=1
		c.ledger.wishes+=1
		var change:=mini(2,100-int(c.joy)) if c.ledger.wishes<=2 else 0
		c.joy+=change
		reward="%s 信任 +%d · 幸福 +%d"%[C.name_of(a.who),by,change]
	elif code!="R01":
		public_count+=1
		reward="公共委托完成"
	if code=="P01":c.layout.road_link()
	if not code.begins_with("D") and not code.begins_with("Q"):
		c.book.note("task/"+code,c.day,a.title,a.receipt)
	archive.push_front({"title":a.title,"message":a.receipt,"day":c.day,"who":a.who,"serial":a.serial})
	if archive.size()>48:archive.pop_back()
	check(c)
	return c.done("commission",a.title+"　"+reward)

func cancel(c,code:String) -> Dictionary:
	if code not in accepted:return C.fail("无此委托")
	if c.sea.trip.get("project","")==code:return C.fail("这批货已装上船")
	if code in c.projects and c.projects[code].held>0:return C.fail("正在施工")
	c.projects.erase(code)
	var a:Dictionary=accepted[code]
	for receipt in a.receipts:c.refund(receipt)
	accepted.erase(code)
	return c.done("cancel","已退回「"+a.title+"」的托管物资")

func evening(c) -> void:
	for code:String in accepted.keys():
		var a:Dictionary=accepted[code]
		if a.until==0:continue
		if not c.staff.strike.is_empty() or (code in ["P03","P04"] and (c.weather=="wind" or c.sea.trip.get("project","")==code)):
			a.until=maxi(c.day+2,a.until+1)
			continue
		if c.day>=a.until:
			cancel(c,code)
			c.issue("「"+a.title+"」到期，材料已退回")
	if c.day%14==0:c.fairs.close(c)

func celebrate(c,theme:int) -> Dictionary:
	if c.day%14!=0 or c.minute>=1320:return C.fail("每季第 14 天 22 点以前可以布展")
	if not festival.is_empty():return C.fail("今天已经布展了")
	if theme<0 or theme>int(c.joy>=90):return C.fail("幸福 90 解锁特别主题")
	return c.fairs.open(c,theme)

func save() -> Dictionary:
	return {"council":council.save(),"news":news.save(),"practicum":paths.save(),"accepted":accepted.duplicate(true),"finished":finished.duplicate(),"milestones":milestones.duplicate(),
		"public_count":public_count,"wishes":wishes,"serial":serial,"early":early_harvests.duplicate(true),
		"relay":relay.duplicate(),"archive":archive.duplicate(true),"festival":festival.duplicate(true),"fairs":fairs.duplicate(true)}

func restore(data:Dictionary) -> void:
	paths.restore(C.copy_data(data.get("practicum"),{}))
	news.restore(C.copy_data(data.get("news"),{}))
	council.restore(C.copy_data(data.get("council"),{}))
	for prop in ["accepted","finished","milestones","relay","festival"]:set(prop,C.copy_data(data.get(prop),{}))
	early_harvests=C.copy_data(data.get("early"),{})
	for prop in ["serial","wishes","public_count"]:set(prop,C.clean_int(data.get(prop)))
	for prop in ["archive","fairs"]:set(prop,C.copy_data(data.get(prop),[]))
	# A commission may have been accepted before its receipt was revised.
	if accepted.get("P01") is Dictionary and str(accepted.P01.get("receipt","")).begins_with("小路穿过了河堤"):
		accepted.P01.receipt=NOTES.P01[4]
