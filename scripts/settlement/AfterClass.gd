extends RefCounted

## Evening recreation lives outside the work roster. Until a visit actually
## finishes there is no booking, reward, time debit or half-written round.
const C=preload("res://scripts/settlement/Charter.gd")
const S=preload("res://scripts/settlement/School.gd")
const FIRST:=1080
const LAST:=1280
const HOST_LEAVES:=1185 # 19:45, in time for the group meal
const MINUTES:=35
const NIGHTS:={
	"pages":["故事配对","阅读角","翻开小书，找齐四对相同的收藏品。","club_book"],
	"blooms":["四季花房","手作角","按花牌把三色花盆排进窗台的三排。","club_basket"],
	"signal":["河湾通水","游戏角","旋转水渠，让每块田都接到井水。","club_junction"],
	"music":["暮色合奏","音乐角","看着节拍灯，跟同学一起敲出一小段曲子。","club_drum"]
}
# Each personal object has a home corner. All items are real GLBs shared
# with the original scenes or purpose-built activity assets.
const LOANS:={
	"arisu_maid":["signal","冒险游戏机","ba_gamedev_arcade_cabinet",120,4],
	"hina_dress":["music","旧式立式钢琴","ba_hina_upright_piano",140,4],
	"ako_dress":["pages","分类档案架","ba_prefect_archive_wall",90,4],
	"hoshino":["blooms","窗边软榻","ba_hoshino_whale_daybed",84,3],
	"shiroko_riding":["signal","公路车架","ba_shiroko_road_bike_rack",98,3],
	"yuuka_pajama":["pages","记账工作台","ba_yuuka_accounting_station",118,4],
	"noa_pajama":["pages","地质手记柜","club_cabinet",94,4],
	"momoi_maid":["signal","游戏创作桌","ba_gamedev_dev_cluster",130,4],
	"midori_maid":["blooms","水彩画架","ba_midori_art_easel",72,2],
	"mika":["blooms","烘焙小架","ba_bookshop_bakery_rack",82,3],
	"mari_idol":["music","唱诗读谱台","ba_mari_chapel_nook",108,3],
	"kazusa_band":["music","吉他音箱组","ba_kazusa_guitar_corner",102,3],
	"aru_dress":["signal","策略桌","ba_aru_boss_desk",88,4],
	"kisaki":["pages","古玩陈列架","ba_kisaki_antique_shelf",137,4]
}
const KEEP:=28
var last_day:=0
var quiet_day:=0
var visits:Dictionary={}
var furniture:Dictionary={}
var displayed:Dictionary={}
var best:Dictionary={}
var records:Array=[]
var count:=0

static func room(t) -> String:
	if t.active("hall"):return "hall"
	if t.layout.pieces.get("hall",{}).get("kind","")=="camp" and "hall" not in t.projects:return "camp"
	if t.active("dorm"):return "dorm"
	return ""

static func preferred_activity(who:String) -> String:
	if who in LOANS:return LOANS[who][0]
	var keys:Array=NIGHTS.keys()
	return str(keys[posmod(who.hash(),keys.size())])

static func supports(who:String,activity:String) -> bool:
	return preferred_activity(who)==activity

func room_issue(t) -> String:
	if t.eligible_teacher()!="":return t.eligible_teacher()
	if room(t)=="":return "先放回双帐营地、会堂或合住宿舍。"
	return ""

func opening(t) -> String:
	var reason:=room_issue(t)
	if reason!="":return reason
	if last_day>=t.day:return "今晚已经聚过了。明天放学后再来吧。"
	if not t.staff.strike.is_empty():return "大家还在等长桌会议，先听听她们的意见。"
	if t.minute<FIRST or t.minute>LAST:return "每天 18:00 至 21:20 可开始，结束后仍能赶上晚饭。"
	return ""

func decline(t,id:String) -> String:
	if id not in t.staff.roster or not C.is_student(id):return "还没来镇上"
	if S.Care.at_sea(t,id):return "仍在船上"
	if t.staff.is_busy(id) and t.staff.active_job(id).get("job","")!="rest":return "还没收工"
	var person=t.resident(id)
	if person==null:return "今天不在"
	if t.staff.pupils[id].stop or not t.staff.strike.is_empty():return "停工休整"
	if id in t.staff.requests or person.stress>=70 or person.energy<20 or person.mood<=25:return "今晚想休息"
	return ""

func together(t,activity:String,crew:Array) -> String:
	var err:=opening(t)
	if err!="":return err
	if activity not in NIGHTS:return "请选今晚的活动。"
	if crew.size()<2 or crew.size()>4:return "请邀请两至四位同学。"
	var present:={}
	for who in crew:
		if not who is String or not C.is_student(who):return "名单里有没到场的同学。"
		if who in present:return "每位同学只有一个座位。"
		present[who]=true
		var reason:=decline(t,who)
		if reason!="":return C.name_of(who)+" · "+reason
	return ""

func suggestion(t,activity:String) -> Array:
	var order:=[]
	if t.staff.roster.is_empty():return []
	var salt:int=(t.sea.world_seed+t.day*2+NIGHTS.keys().find(activity))%t.staff.roster.size()
	for i in t.staff.roster.size():
		var id:String=t.staff.roster[i]
		if not decline(t,id).is_empty():continue
		var rank:=int(visits.get(id,0))*6-4*int(supports(id,activity))-2*int(id in displayed.values())
		order.append([rank*32+posmod(i+salt,t.staff.roster.size()),id])
	order.sort_custom(func(a,b):return a[0]<b[0])
	var crew:=[]
	for row in order.slice(0,4):crew.append(row[1])
	return crew

func favorite(t) -> String:
	var pick:=posmod(t.sea.world_seed+int((t.day-1)/4)+t.day,4)
	return NIGHTS.keys()[pick]

# An invitation is a read-only hint. Declining the reminder leaves both
# the evening and every student free. No reservation or hidden duty is made.
func invitation(t) -> Dictionary:
	if t.minute<FIRST or t.minute>LAST or quiet_day==t.day or not t.ambient_talk:return {}
	if opening(t)!="":return {}
	var activity:=favorite(t)
	var people:=suggestion(t,activity)
	if people.size()<2:return {}
	var speaker:String=people.front()
	for id:String in people:
		if supports(id,activity):
			speaker=id
			break
	if not supports(speaker,activity):activity=preferred_activity(speaker)
	# The starter camp occupies the upgradable hall slot in the layout.
	var venue:=room(t)
	return {"leader":speaker,"venue":venue,"site":"hall" if venue=="camp" else venue,
		"activity":activity,"crew":people}

func quiet(t) -> Dictionary:
	if invitation(t).is_empty():return C.fail("今晚没有邀请。")
	quiet_day=t.day
	return t.done("club_quiet","已收起今晚的提醒，按 U 仍可去活动室。")

func ready(t,id:String) -> bool:
	return id in LOANS and id in t.staff.roster and (visits.get(id,0)>=2 or t.staff.pupils[id].outing>0)

func costs(id:String) -> Dictionary:
	if id not in LOANS or id in furniture:return {}
	return {"cost":LOANS[id][3],"wood":LOANS[id][4]}

func fit(t,id:String) -> Dictionary:
	var err:=room_issue(t)
	if err!="":return C.fail(err)
	if id not in LOANS or id not in t.staff.roster:return C.fail("这位同学不在名册上。")
	var row:Array=LOANS[id]
	var spot:String=row[0]
	if displayed.get(spot,"")==id:
		displayed.erase(spot)
		return t.done("furniture",row[1]+"已收好，随时可以免费摆回。")
	if id not in furniture:
		if not ready(t,id):return C.fail("一起参加两次放学活动，或完成她的个人邀约。")
		var price:=costs(id)
		var missing:String=t.missing(price)
		if missing!="":return C.fail(missing)
		t.pay(price)
		furniture[id]=t.day
	displayed[spot]=id
	return t.done("furniture","把"+row[1]+"放在了"+NIGHTS[spot][1]+"。",{"target":id})

func settle(t,activity:String,crew:Array,stars:int,detail:String="") -> Dictionary:
	var reason:=together(t,activity,crew)
	if reason!="":return C.fail(reason)
	if stars<1 or stars>3:return C.fail("还没有完成本次活动。")
	var title:String=NIGHTS[activity][0]
	var date:int=t.day
	var at:=roundi(t.minute)
	last_day=date
	count+=1
	t.engine.jump_to_hour((t.minute+MINUTES)/60.)
	var names:=PackedStringArray()
	var change:={}
	var unlocked:=[]
	for i in crew.size():
		var id:String=crew[i]
		names.append(C.name_of(id))
		var r=t.resident(id)
		var before:=S.state_of(r)
		var likes:=int(supports(id,activity))
		var familiar:=int(id in displayed.values())
		r.mood+=3+likes+familiar
		r.stress-=3+familiar
		r.social+=4
		var trust:int=t.adjust(id,1+int(stars==3),"一起参加"+title)
		var log:=S.Care.record(t,id,"club",title,before)
		change[id]={"mood":log.dm,"stress":log.ds,"trust":trust}
		t.staff._pressure(t,id,false)
		var known:=ready(t,id)
		visits[id]=int(visits.get(id,0))+1
		if not known and ready(t,id):unlocked.append(id)
		for j in i:t.partner(crew[j],id,"放学后一起参加"+title)
	var improved:bool=stars>int(best.get(activity,0))
	best[activity]=maxi(stars,int(best.get(activity,0)))
	var receipt:={"date":date,"at":at,"event":activity,"crew":crew.duplicate(),"stars":stars,
		"change":change,"detail":detail.left(64),"unlocked":unlocked}
	records.push_front(receipt)
	if records.size()>KEEP:records.pop_back()
	var line:=title+"　·　"+"、".join(names)
	t.ledger.affairs.append("放学后　"+line)
	if not t.book.has("club/"+activity):
		t.book.note("club/"+activity,date,title,"第一次围桌时，到场的是"+"、".join(names)+"。")
	if best.size()==NIGHTS.size() and not t.book.has("club/all"):
		t.book.note("club/all",date,"放学后的四盏灯","翻过收藏册，摆了花盆，接通水渠，也一起合奏了。四个角落都留下了同学们的名字。")
		t.joy=mini(100,t.joy+2)
	return t.done("club",line,{"record":receipt.duplicate(true),"improved":improved})

func save() -> Dictionary:
	return {"day":last_day,"quiet":quiet_day,"count":count,"visits":visits.duplicate(),"furniture":furniture.duplicate(),
		"displayed":displayed.duplicate(),"best":best.duplicate(),"records":records.duplicate(true)}

func restore(d:Dictionary) -> void:
	last_day=C.clean_int(d.get("day"))
	quiet_day=C.clean_int(d.get("quiet"))
	count=C.clean_int(d.get("count"))
	visits.clear()
	furniture.clear()
	displayed.clear()
	best.clear()
	records.clear()
	for raw_id in d.get("visits",{}):
		var sid:String=str(raw_id)
		if C.is_student(sid):visits[sid]=C.clean_int(d.visits[raw_id])
	for id in LOANS:
		if d.get("furniture",{}).has(id):furniture[id]=C.clean_int(d.furniture[id])
	for activity in NIGHTS:
		var id:String=d.get("displayed",{}).get(activity,"")
		if id in furniture and supports(id,activity):displayed[activity]=id
		if d.get("best",{}).has(activity):best[activity]=C.clean_int(d.best[activity],0,3)
	for raw in d.get("records",[]).slice(0,KEEP):
		var row:Dictionary=raw.duplicate(true)
		for key in ["at","date","stars"]:row[key]=int(row[key])
		for change:Dictionary in row.change.values():
			for k in ["mood","stress","trust"]:change[k]=int(change[k])
		records.append(row)
