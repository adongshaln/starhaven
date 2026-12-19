extends RefCounted

## The exhibits are snapshots. A shipment is counted on arrival, a rotation on
## actual harvest. Preparing a stall only holds the free inventory selected for
## that stall. Closing without a fair returns the same grades to the warehouse.
const C=preload("res://scripts/settlement/Charter.gd")
const THEMES:=[["种子的来路","花田校歌"],["三段灯火","银河入水"],["风味长桌","金色宴席"],["一年的作业","星光回廊"]]
const REWARDS:=["rose_lattice","boat_beacon","harvest_cart","frost_globe"]
const STALLS:=[
	[
		["一畦两茬","本季收过一畦轮作作物。先后种不同科的作物，完成第二次收获。",{},"sample_bean"],
		["还给土地","本季收获青豆，选两份留作下一批豆种。",{"bean":2},"sample_bean"],
		["春末的篮子","保留一份麦子、两份胡萝卜和一份春末菠菜。",{"wheat":1,"carrot":2,"spinach":1},"garden_box"]
	],[
		["渡口的第一盏","本季靠港带回至少一件货物，给摆渡处做一只新灯座。",{"wood":2},"sky_lamp"],
		["码头灯列","本季累计带回 6 件货物，用一块铜锭修好旧灯架。",{"bronze":1,"wood":2},"boat_beacon"],
		["外海的回信","本季累计带回 15 件货物，给最远的航标嵌上石英。",{"quartz":1,"wood":3},"navigation_light"]
	],[
		["南瓜面包盅","在烘焙炉坊和同学做一道新菜。留两份南瓜和两个面包。",{"pumpkin":2,"bread":2},"sample_pumpkin"],
		["胡萝卜浓汤","食堂备好胡萝卜和面粉，做一锅热汤。",{"carrot":3,"flour":1},"lunch"],
		["玉米烤盘","由料理 2 级的同学负责菜谱，留三份玉米和两份麦子。",{"corn":3,"wheat":2},"sample_corn"]
	],[
		["我的得意作","邀请一位完成个人研修、带教过同伴或取得 4 级技能的同学展出成果。",{},"pass_stamp"],
		["航标纪念架","已记录外岛修复见闻，找一块石英装饰航标模型。",{"quartz":1},"navigation_light"],
		["留在这一年的信","一位同学的信任达到 80，或已有三位同学和老师一起完成个人活动。",{},"examination"]
	]
]
var deposits:Dictionary={}
var honors:Dictionary={}
var seals:Dictionary={}
var rotations:Dictionary={}
var harvests:Dictionary={}
var cargo:=0
var ports:Dictionary={}
var closing:Dictionary={}

func restore(data:Dictionary) -> void:
	for key in ["deposits","honors","seals","rotations","harvests","ports","closing"]:
		set(key,C.copy_data(data.get(key),{}))
	cargo=C.clean_int(data.get("cargo"))
	for k in deposits.keys():
		if not str(k) in ["0","1","2"] or not deposits[k] is Dictionary or not deposits[k].has_all(["who","receipt","day","story"]):deposits.erase(k)

func save() -> Dictionary:
	return {"deposits":deposits.duplicate(true),"honors":honors.duplicate(),"seals":seals.duplicate(),"rotations":rotations.duplicate(true),
		"harvests":harvests.duplicate(),"cargo":cargo,"ports":ports.duplicate(),"closing":closing.duplicate(true)}

func record_crop(t,id:String,crop:String,p:Dictionary,site:="") -> void:
	if p.trial>=0:return
	harvests[crop]=int(harvests.get(crop,0))+1
	if p.last=="" or p.last==C.CROPS[crop].type or p.second:return
	var area:String=p.group
	if not area in rotations:
		rotations[area]={"day":t.day,"plot":id,"name":t.farm.field_name(id) if site=="" else site,"before":p.last,"crop":crop,"grade":p.quality,"visits":0}
	rotations[area].visits+=1

func record_boat(isle:String,delivered:Dictionary) -> void:
	var n:=0
	for key in delivered:n+=int(delivered[key])
	if n<=0:return
	cargo+=n
	ports[isle]=int(ports.get(isle,0))+n

func _skilled(t,id:String) -> bool:
	var p:Dictionary=t.staff.pupils[id]
	if p.mentored>0 or not p.graduated.is_empty():return true
	for key in C.SKILLS:
		if t.staff.level(id,key)>=4:return true
	return false

func hosts(t,season:int,slot:int) -> Array:
	var result:=[]
	var outings:=0
	for id:String in t.staff.roster:
		if t.staff.pupils[id].outing>0:outings+=1
	for id:String in t.staff.roster:
		var p:Dictionary=t.staff.pupils[id]
		if season==2 and slot==2 and t.staff.level(id,"料理")<2:continue
		if season==3 and slot==0 and not _skilled(t,id):continue
		if season==3 and slot==2 and t.affinity(id)<80 and (outings<3 or p.outing==0):continue
		result.append(id)
	return result

func _proof(t,season:int,slot:int) -> String:
	match season:
		0:
			if slot==0 and rotations.is_empty():return "还没有收获过轮作作物"
			if slot==1 and not "bean" in harvests:return "本季还没有收获青豆"
		1:
			var goal:int=[1,6,15][slot]
			if cargo<goal:return "本季到港 %d / %d 件"%[cargo,goal]
		2:
			if slot==0 and not t.active("oven"):return "需要运营中的烘焙炉坊"
			if slot==1 and not t.active("kitchen"):return "需要运营中的露天食堂"
			if slot==2 and t.staff.best("料理")<2:return "需要一位料理 2 级的同学"
		3:
			if slot==0 and hosts(t,season,slot).is_empty():return "还没有符合条件的个人项目"
			if slot==1 and t.book.leads.is_empty():return "先完成一次外岛修复"
			if slot==2 and hosts(t,season,slot).is_empty():return "还缺同学们的回忆"
	return ""

func _caption(t,season:int,slot:int,id:String,pick:String) -> String:
	if season==0 and slot==0:
		if pick not in rotations:pick=rotations.keys().front()
		var row:Dictionary=rotations[pick]
		return "%s　%s收获%s。这里已经轮作 %d 次。"%[row.name,C.date(row.day),C.name_of(row.crop),row.visits]
	if season==1:return "本季运回 %d 件货物，航线经过 %d 座岛。"%[cargo,ports.size()]
	if season==2:return C.name_of(id)+"准备了「"+STALLS[2][slot][0]+"」。"
	if season==3:
		if slot==1:
			var name:String=t.book.leads.values().front().get("name","第一次修复的外岛")
			return "小小的航标来自"+name+"。"
		if slot==2:
			return C.name_of(id)+"把今年最喜欢的那一刻夹进了相册。"
		var best:=""
		var level:=-1
		for skill:String in C.SKILLS:
			if t.staff.level(id,skill)>level:
				best=skill
				level=t.staff.level(id,skill)
		return C.name_of(id)+"　·　"+best+" %d 级　·　研修 %d 科"%[level,t.staff.pupils[id].graduated.size()]
	return "本季已收获 %d 种作物。"%harvests.size()

func offer(t,slot:int,who:="",pick:="",commit:=false) -> Dictionary:
	if slot<0 or slot>2:return C.fail("没有这处展位")
	if t.eligible_teacher()!="":return C.fail(t.eligible_teacher())
	if (t.day%14==0 and t.minute>=1320) or not t.tasks.festival.is_empty():return C.fail("本季布展已经截止")
	var season:=C.season(t.day)
	var key:=str(slot)
	if key in deposits:return C.fail("这个展位已准备好")
	var why:=_proof(t,season,slot)
	if why!="":return C.fail(why)
	var candidates:=hosts(t,season,slot)
	if candidates.is_empty():return C.fail("暂无合适的同学")
	if who=="":who=candidates[0]
	if who not in candidates:return C.fail("换一位合适的同学吧。")
	if season==0 and slot==0 and pick!="" and not rotations.has(pick):return C.fail("这一片还没有轮作记录。")
	var spec:Array=STALLS[season][slot]
	var price:Dictionary=spec[2]
	var lack:String=t.missing(price)
	if lack!="":return C.fail(lack)
	var message:=_caption(t,season,slot,who,pick)
	var data:={"title":spec[0],"day":t.day,"who":who,"story":message,"cost":price.duplicate(),"pick":pick}
	if not commit:return {"ok":true,"message":message,"data":data}
	data.receipt=t.pay(price)
	deposits[key]=data
	return t.done("exhibit","已留好「"+str(spec[0])+"」所需物资，开幕前可以取回。")

func withdraw(t,slot:int) -> Dictionary:
	if t.eligible_teacher()!="":return C.fail(t.eligible_teacher())
	var k:=str(slot)
	if not deposits.has(k):return C.fail("还没有物资寄存在这里")
	t.refund(deposits[k].receipt)
	deposits.erase(k)
	return t.done("exhibit","展位已腾空，原有品质的物资已退回。")

func preview(t,theme:int) -> Dictionary:
	var season:=C.season(t.day)
	var visitors:=[]
	for id:String in t.staff.roster:
		if not t.staff.pupils[id].stop and not (t.sea.trip.get("at_sea",false) and id in t.sea.trip.crew):visitors.append(id)
	var exhibits:Dictionary=deposits.duplicate(true)
	for row in exhibits.values():row.erase("receipt")
	return {"day":t.day,"season":season,"theme":clampi(theme,0,1),"guests":visitors,"title":C.FESTS[season],
		"exhibits":exhibits,"rotations":rotations.size(),"crops":harvests.duplicate(),"cargo":cargo,"ports":ports.size(),
		"count":t.harvests,"points":t.score,"stamp":exhibits.size()==3,"prize":REWARDS[season] if "0" in exhibits else "",
		"happiness":mini(100-t.joy,exhibits.size()),"missed":false}

func open(t,theme:int) -> Dictionary:
	if t.eligible_teacher()!="":return C.fail(t.eligible_teacher())
	var record:=preview(t,theme)
	var seasonal_prize:String=record.prize
	var prize:=""
	if seasonal_prize!="" and seasonal_prize not in honors:
		honors[seasonal_prize]=t.day
		prize="解锁 "+C.name_of(seasonal_prize)
	if record.stamp:
		seals[str(record.season)]=t.day
		if seals.size()==4 and not "four_winds" in honors:
			honors.four_winds=t.day
			prize+="　四季集齐，解锁四时花钟"
	t.joy+=int(record.happiness)
	record.unlock=prize
	t.tasks.festival=record
	deposits.clear()
	var msg:="%s　有 %d 位同学来过会场，留下 %d 份展品。%s"%[C.date(t.day),record.guests.size(),record.exhibits.size(),prize]
	t.book.note("fair/"+str(t.day),t.day,record.title,msg)
	var text:String=record.title+"开幕了"
	if record.happiness>0:text+="　幸福 +%d"%record.happiness
	if prize!="":text+="　"+prize
	return t.done("festival",text)

func close(t) -> void:
	var record:Dictionary=t.tasks.festival
	if record.is_empty():
		var count:=deposits.size()
		for row in deposits.values():t.refund(row.receipt)
		deposits.clear()
		record=preview(t,0)
		record.missed=true
		record.guests=[]
		record.unlock=""
		var msg:="这次没赶上布展。来年仍可以参加。"
		if count>0:msg+="筹备处把 %d 份展品原样送回了。"%count
		t.book.note("fair/missed/"+str(t.day),t.day,record.title+" · 次日手记",msg)
		t.ledger.affairs.append(msg)
	t.tasks.fairs.push_front(record.duplicate(true))
	if t.tasks.fairs.size()>24:t.tasks.fairs.pop_back()
	t.tasks.festival={}
	closing=record.duplicate(true)

func week(t) -> void:
	if (t.day-1)%14==0:
		harvests.clear()
		rotations.clear()
		cargo=0
		ports.clear()
	if (t.day-1)%14!=7:return
	var total:=0
	for amount in harvests.values():total+=int(amount)
	var when:="本季前七天收了 %d 畦、共 %d 种作物。船队带回了 %d 件物资。"%[total,harvests.size(),cargo]
	t.book.note("week/"+str(t.day),t.day,"半季碰头会",when+"离"+C.FESTS[C.season(t.day)]+"还有一周，已备好 %d 处展位。"%deposits.size())
