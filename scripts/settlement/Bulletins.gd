extends RefCounted
## Notices are stamped when issued. Prices, recipients and deadlines do not
## change while browsing, recruiting new pupils, or reloading the day.
const C=preload("res://scripts/settlement/Charter.gd")
const S=preload("res://scripts/settlement/School.gd")
const STUDENTS:={
	"arisu_maid":["冒险口粮","把两份收成包好，当作去河湾探险的补给。","纸袋上多了一枚写着出发时间的小旗。"],
	"hina_dress":["窗边的小碟","把新鲜菜留在食堂，给晚归的人另盛一小碟。","食堂的窗还亮着。今天有人记得给最后一位留座。"],
	"ako_dress":["手账里的小票","库房缺一张附着实物的入库样单。","小票贴在手账的里侧，旁边是今天的收成数。"],
	"hoshino":["午后空位","给树下的午餐篮添两样点心。","树影移到了篮子边。餐布已经叠好了。"],
	"shiroko_riding":["沿岸补给点","沿河的长跑路线需要一份方便携带的补给。","空袋子随着新路线的草图一起交了回来。"],
	"yuuka_pajama":["两种记法","给教室备两份收成，让大家练习核对物资。","最后一行也对上了。算盘旁摆着两只一样重的小碗。"],
	"noa_pajama":["谷物档案","请把一份收成送去做样本，另一份留下观察。","样本夹上有日期、颜色和新添的一条小注释。"],
	"momoi_maid":["通关点心","放学后试做的游戏需要一份真的通关奖励。","奖品已经领走。第二关的格子画在了袋子背面。"],
	"midori_maid":["水彩课","给画室送两件可以摆进静物里的收成。","晾干的画纸上留着阳光落在果皮上的颜色。"],
	"mika":["小份下午茶","给下午的茶桌试做两份小食。","两只茶托都空了，桌上还留着几粒碎屑。"],
	"mari_idol":["长椅边的篮子","给今晚值班的人准备一个小篮子。","篮子带回来时，提手上缠了一小段花绳。"],
	"kazusa_band":["排练间歇","排练室里需要一份大家能分着吃的点心。","休息时多出来的两分钟，恰好够大家合完最后一段。"],
	"aru_dress":["第一次试送","请把试送用的货品装进纸盒，留下收据。","手写收据上，收件人一栏签了很漂亮的字。"],
	"kisaki":["茶汤旁的两味","为茶室准备两份当季食材，试试新搭配。","一张写着水温和用量的纸条夹进了茶盒。"]
}
const ACTIONS:={
	"wood":["修好旧木框","木框散了一角，想学着选一根直木。","新木条已经削平，窗格可以顺利开合了。"],
	"stone":["池边踏石","在泉边选几块不硌脚的平石。","现在捧着水壶，也能踩着石面走过去。"],
	"harvest":["数一数果实","自己收一次成熟作物，记下这一茬的产量。","小本子上留下了第一次认真核对过的数字。"],
	"water":["一壶水的路","试着从水源走一趟，把水送到一畦苗床。","田边的泥土变暗了。下次可以把水壶带到更远的地方。"],
	"lesson":["画一条车道","整理机耕课笔记，试着用另一种颜色标出车道。","图上的虚线终于从机棚连到了田头。"],
	"pilot":["认一认潮线","到码头学一次航务课，分清靠泊时的旗号。","回来的时候，潮水已经压住第一排石头了。"],
	"copper":["铜矿样本","亲自从矿脉带回第一手样本，留一行调查笔记。","随身的小盒里多了一粒红褐色的矿晶。"],
	"flour":["风里的面香","去磨坊值半天班，比较新麦磨出的面粉。","磨坊的窗台上摆着刚称好的一小袋面粉。"],
	"hydro":["从井口到渠口","上一班基础水利课，把最先要浇的几畦标出来。","小旗插在了供水最晚到达的那一端。"],
	"chat":["课间十五分钟","想找个空档，和老师单独说会儿话。","谈话的最后，我们约好了下次见面的时间。"],
	"break":["给同桌留一杯","和另一位空闲的同学一起歇一歇。","两个杯子并排晾在食堂的窗沿上。"],
	"free":["给自己留一格","想有半天空闲。让她在镇上完整休息一班。","今天有一格真正的空白。下次也许可以带本书。"]
}
## Each program issues a new plan on the first and eighth day of a season.
## The first visit to a new season can use any previously earned plans.
const PROGRAMS:={
	"guest_board":["会合的地方","在主路旁立起一块能换告示的留言板。",{"wood":6,"stone":2,"wheat":6},"shift",["wood","stone"],2,"同学完成两班采木或采石","同时追踪的个人心愿增至三份。"],
	"tea_corner":["树荫下的两只杯子","在树下留一张遮阳茶桌，邀请不同同学试坐。",{"wood":6,"stone":2,"wheat":4},"chat",[],2,"分别和两位同学谈心","茶歇额外增加 2 点搭档关系。"],
	"rain_barrel":["屋檐下的水","补一段接雨槽，把落下的雨水装桶留到晴天。",{"stone":6,"wood":4},"shift",["stone","hydro"],2,"完成两班采石或水利研习","每个雨天清晨额外收集 2 份储水。"],
	"quay_crane":["小吊架试运","练习把货袋从岸边吊到船舷外。",{"wood":8,"stone":4,"wheat":6},"shift",["wood","pilot","chart"],2,"完成两班采木或航务工作","预约的新航次和补给船可多装 4 件。"],
	"grain_scale":["分仓过秤","腾出过秤的位置，给谷仓分一小块周转地。",{"stone":4,"wood":4,"wheat":9},"harvest",[],3,"收获三畦任意作物","本岛作物仓容增加 48 份。"],
	"bread_safe":["明早也有面包","在食堂外头做一座防潮的存粮柜。",{"wood":8,"stone":2,"wheat":9},"meal",[],2,"连续或分开两天备好晚餐","食堂可以多存放一份料理。"],
	"firefly_lamp":["晚归的灯","给收工时最黑的那段路点上一盏灯。",{"wood":6,"stone":6},"shift",["stone","copper","iron"],3,"完成三班采石或采矿","晚餐后吃饱的同学额外恢复 1 点心情。"],
	"study_desk":["一张公用书桌","把田间的发现装订成册，放在谁都能翻阅的地方。",{"wood":8,"stone":4,"wheat":4},"chat",[],3,"分别和三位同学谈心","个人研修结业时多获得 1 点学科经验。"]
}
var issued:=-1
var week:=-1
var daily:Array=[]
var public_note:Dictionary={}
var previous:Array=[]
var known:Dictionary={}
var signed:=0
var signing_day:=0

static func monday(day:int) -> int:
	return floori((day-1)/7.)*7+1

static func due(day:int,duration:int,minute:float) -> int:
	return day+duration-1+int(minute>=1080.)

static func _blank(code:String,spec:Array,id:String,days:int,cost:Dictionary,wish:bool) -> Dictionary:
	return {"code":code,"title":spec[0],"text":spec[1],"who":id,"days":days,"cost":cost.duplicate(),
		"until":0,"isle":"","wish":wish,"receipt":spec[2],"earned":0,"paid":{},"receipts":[],
		"need":0,"activity":"","stamp":{},"job":"","goal":"","started":0,"serial":0}

func _picker(t,slot:int) -> String:
	var candidates:=[]
	for id:String in t.staff.roster:
		if t.staff.pupils[id].stop or id in t.staff.requests:continue
		if t.sea.fed_today(id,t.day):continue
		if t.resident(id)==null:continue
		if daily.any(func(record):return record.who==id):continue
		if t.tasks.accepted.values().any(func(record):return record.wish and record.who==id):continue
		candidates.append(id)
	if candidates.is_empty():return ""
	return candidates[posmod(t.day*5+t.sea.world_seed+slot,candidates.size())]

static func _supply(t,crop:String,required:int) -> Dictionary:
	var held:int=t.farm.available(crop)
	if held>=required:return {"eta":0,"source":"仓内有 %d 份可用"%held}
	var room:int=t.capacity()-t.farm.count()
	var yield_count:int=C.CROPS[crop]["yield"]
	if room<yield_count:return {}
	var estimate:=0
	var clear:=0
	var seed:int=C.CROPS[crop].seed
	for id:String in t.farm.plots:
		var p:Dictionary=t.farm.plots[id]
		if p.locked or t.staff.field_locked(id):continue
		if p.group=="glass":
			if not t.active("glasshouse"):continue
		elif not id in t.layout.pieces:continue
		if p.crop==crop:
			held+=yield_count
			estimate=maxi(estimate,ceili(t.farm.growth_minutes(t,id)/1440.))
			if held>=required:return {"eta":estimate,"source":"田里已有，照料后约 %d 天可收齐"%estimate if estimate else "已有成熟作物可以收取"}
		elif p.crop=="" and t.farm.seed_issue(t,crop,p.group)=="" and (p.group!="glass" or t.active("glasshouse")):
			clear+=1
	var count:=ceili(float(required-held)/yield_count)
	if clear<count or count*seed>t.points:return {}
	return {"eta":int(C.CROPS[crop].days),"source":"播种 %d 畦，种子共 %d 点，每天记得浇水。"%[count,count*seed]}

func _order(t,id:String) -> Dictionary:
	var list:=[]
	for crop:String in C.CROPS:
		if previous.size()>=2 and previous[0]==crop and previous[1]==crop:continue
		var spec:=_supply(t,crop,2)
		if spec.is_empty():continue
		if crop!="wheat" and previous.has(crop) and list.size()>1:continue
		var row:=_blank("D"+str(t.day*2),STUDENTS[id],id,maxi(3,spec.eta+2),{crop:2},true)
		row.source=spec.source
		row.product=crop
		list.append(row)
	if list.is_empty():return {}
	return list[posmod(t.day+t.sea.world_seed,list.size())]

func _activity(t,id:String,number:int,exclude:="") -> Dictionary:
	var choices:=["free","chat","break"]
	if t.farm.ready_count()>0 and t.capacity()-t.farm.count()>=5:choices.append("harvest")
	var has_dry:=false
	for p:Dictionary in t.farm.plots.values():
		if not p.locked and p.crop!="" and not p.ready and not p.wet:has_dry=true;break
	if has_dry and t.weather!="rainy":choices.append("water")
	for job in ["wood","stone","lesson","pilot","copper","flour","hydro"]:
		if job=="flour" and t.farm.available("wheat")<3:continue
		if job=="copper" and t.mine_issue(job)!="":continue
		var order:={"who":id,"job":job,"day":t.day,"half":1,"started":false}
		if t.staff.qualification(t,id,order)=="":choices.append(job)
	choices.erase(exclude)
	var selected:String=choices[posmod(t.day*3+t.sea.world_seed+number,choices.size())]
	var row:=_blank("D"+str(t.day*2+number),ACTIONS[selected],id,4,{},true)
	row.need=1
	row.goal=ACTIONS[selected][1]
	row.activity=selected if selected in ["free","chat","break"] else "shift"
	if row.activity=="shift":row.job=selected
	return row

func publish(t) -> void:
	if signing_day!=t.day:signing_day=t.day;signed=0
	if t.minute<360:return
	if issued!=t.day and t.day>=2 and t.meals>0:
		issued=t.day
		daily.clear()
		var commodity:=""
		for slot in 2:
			var id:=_picker(t,slot)
			if id=="":break
			var row:=_order(t,id) if slot==0 else {}
			if row.is_empty():row=_activity(t,id,slot,daily[0].get("job","") if daily else "")
			else:commodity=row.product
			daily.append(row)
		previous.push_front(commodity)
		if previous.size()>2:previous.pop_back()
	if week!=monday(t.day) and ("P01" in t.tasks.finished or t.achieved("hall")):
		week=monday(t.day)
		var start:=floori((week-1)/7.)
		var pool:=PROGRAMS.keys()
		var kind:String=pool[start%pool.size()]
		for offset in pool.size():
			var candidate:String=pool[(start+offset)%pool.size()]
			if not known.has(candidate) and not t.tasks.accepted.values().any(func(row):return row.get("plan","")==candidate):
				kind=candidate
				break
		var request:Array=PROGRAMS[kind]
		public_note=_blank("Q"+str(week),[request[0],request[1],"图纸已收入建设簿。"+request[6]],"",7,request[2],false)
		public_note.plan=kind
		public_note.activity=request[3]
		public_note.jobs=request[4].duplicate()
		public_note.need=request[5]
		public_note.goal=request[6]
		public_note.receipt="大家把图纸夹进了建设簿。"+request[7]

func current(t) -> Array:
	var available:=[]
	if issued==t.day:
		for row in daily:
			if row.who in t.staff.roster and not t.staff.pupils[row.who].stop:available.append(row)
	if week==monday(t.day) and not public_note.is_empty():available.append(public_note)
	return available

func offer(t,code:String,serial:int) -> Dictionary:
	for source:Dictionary in current(t):
		if source.code!=code:continue
		var row:=source.duplicate(true)
		row.started=t.day
		row.at=ceili(t.total_time())
		if t.first_bell and t.minute==480.:row.at+=1
		row.until=due(t.day,row.days,t.minute)
		row.serial=serial
		return row
	return {}

func save() -> Dictionary:
	return {"issued":issued,"week":week,"daily":daily.duplicate(true),"public_note":public_note.duplicate(true),
		"previous":previous.duplicate(),"known":known.duplicate(),"signed":signed,"signing_day":signing_day}

func restore(data:Dictionary) -> void:
	issued=maxi(-1,int(data.get("issued",-1)))
	week=maxi(-1,int(data.get("week",-1)))
	signing_day=C.clean_int(data.get("signing_day"))
	signed=C.clean_int(data.get("signed"))
	daily=C.copy_data(data.get("daily"),[])
	public_note=C.copy_data(data.get("public_note"),{})
	previous=C.copy_data(data.get("previous"),[])
	known=C.copy_data(data.get("known"),{})

func credit(t,event:String,who:String,token:="",job:="") -> void:
	for card:Dictionary in t.tasks.accepted.values():
		if card.get("activity","")!=event or card.earned>=card.get("need",0):continue
		if card.who!="" and card.who!=who:continue
		if event in ["free","shift"]:
			if (t.day-1)*1440+int(token)*360+480<int(card.get("at",0)):continue
			if event=="shift" and card.job!="" and card.job!=job:continue
			if card.has("jobs") and job not in card.jobs:continue
		var serial:=str(t.day)+"/"+who+"/"+token
		if event=="chat":serial=who
		if serial in card.stamp:continue
		card.stamp[serial]=true
		card.earned+=1
		if card.earned>=card.need:
			if t.minute>=1320. and card.until>0 and card.until<=t.day:
				card.until=t.day+1
				t.notify("「"+card.title+"」刚完成，留到明天签收。")
			else:t.notify("「"+card.title+"」的活动已达成，可以查看交付。")

func achieved(t,row:Dictionary) -> void:
	if not row.has("plan"):return
	var kind:String=row.plan
	if kind not in PROGRAMS:return
	var first:=not known.has(kind)
	if first:
		known[kind]=t.day
		t.book.note("workshop/"+kind,t.day,"建设图纸 · "+C.name_of(kind),PROGRAMS[kind][7]+" 可在建设簿的田园装饰中选址。")
	else:
		t.items.humus+=3
		t.items.water+=2
		row.receipt="本周的活动做完了。原图纸仍可使用，多余的材料换成了 3 份堆肥和 2 份储水。"
