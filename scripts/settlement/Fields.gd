extends RefCounted

const Water=preload("res://scripts/settlement/WaterGrid.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Trellis=preload("res://scripts/settlement/Trellis.gd")
const Board=preload("res://scripts/settlement/SiteBoard.gd")
const HOME:="garden"
const GLASS:="glass"
var plots: Dictionary={}
var storage: Dictionary={}
var reserves: Dictionary={}
var sold: Dictionary={}
var soil_history: Dictionary={}
var sprinklers: Array=[]
var gear_revision:=0
var irrigated: Array=[]
var intake:=0
var yesterday: Dictionary={}
var preferred:="wheat"
var bonus_today:=false
var selected:="wheat"
var rev:=0

func _init() -> void:
	for key in C.CROPS.keys()+C.FRUIT.keys():
		storage[key]=[0,0,0]
		reserves[key]=0
	for i in 9:
		plots["plot%d"%i]=empty(HOME,i,i>=6)
	for i in 3:
		var p:Dictionary=plots["plot%d"%i]
		p.crop="carrot" if i==1 else "wheat"
		p.trial=0.0 if i==0 else 30.0
		p.wet=i!=2
		p.ready=i==0
		p.trial_duration=30.0

static func empty(group:String,index:int,closed:=false) -> Dictionary:
	return {"group":group,"index":index,"locked":closed,"crop":"","wet":false,"prewater":false,
		"days":0,"age":0,"ready":false,"trial":-1.0,"trial_duration":30.0,"planted":0,
		"fertility":2,"last":"","quality":0,"second":false,"care":"","watered_by":"","sower":"",
		"fallow":true,"eligible":false,"ground_tag":""}

static func region_name(group:String) -> String:
	if group==HOME:return "河湾菜园"
	if group in Board.BANKS:return Board.BANKS[group][0]
	if group==GLASS:return "暖光温室"
	if group=="coast":return "海边农场"
	if group=="loan":return "借用公田"
	return Board.lot_name(int(group.substr(1)))

func field_name(id:String) -> String:
	if not plots.has(id):return "已移除"
	return "%s · %d 号畦"%[region_name(plots[id].group),int(plots[id].index)+1]

func members(group:String,include_locked:=false) -> Array:
	var list: Array=[]
	for id:String in plots:
		var p:Dictionary=plots[id]
		if p.group==group and (include_locked or not p.locked):list.append(id)
	list.sort_custom(func(a,b):return int(plots[a].index)<int(plots[b].index))
	return list

func groups() -> Array:
	var found:Array=[]
	for p:Dictionary in plots.values():
		if p.locked or p.group in found: continue
		found.append(p.group)
	return found

func unlock(group:String) -> void:
	if group==HOME:
		for id in members(group,true):
			if plots[id].locked:plots[id].fallow=false
			plots[id].locked=false
	elif group==GLASS:
		for i in 4:
			var k:="glass%d"%i
			if not plots.has(k):
				plots[k]=empty(GLASS,i)
				plots[k].fallow=false
	else:
		for i in 16:
			var id:=Board.field_id(int(group.substr(1)),i)
			if not plots.has(id):
				plots[id]=empty(group,i)
				plots[id].fallow=false
	rev+=1

func grade_count(crop:String,q:int) -> int:
	return int(storage[crop][q]) if storage.has(crop) and q in [0,1,2] else 0

func quantity(crop:String) -> int:
	if not storage.has(crop):return 0
	var amounts:Array=storage[crop]
	return int(amounts[0]+amounts[1]+amounts[2])

func count() -> int:
	var total:=0
	for key in storage:total+=quantity(key)
	return total

func available(crop:String) -> int:
	return maxi(0,quantity(crop)-int(reserves.get(crop,0)))

func deposit(crop:String,num:int,q:=0) -> void:
	if num<=0 or not storage.has(crop):return
	storage[crop][clampi(q,0,2)]+=num

func take(crop:String,num:int,allow_reserved:=false,high_first:=false) -> bool:
	if num<=0 or (quantity(crop) if allow_reserved else available(crop))<num:return false
	var left:=num
	for q:int in ([2,1,0] if high_first else [0,1,2]):
		var n:=mini(left,int(storage[crop][q]))
		storage[crop][q]-=n
		left-=n
	if allow_reserved:
		reserves[crop]=maxi(0,int(reserves[crop])-num)
	return true

func unit_price(crop:String,q:int,bulk:bool) -> int:
	var percent:=70 if bulk else 100
	if not bulk and preferred==crop:percent+=25
	if bonus_today:percent+=10
	return roundi(float(C.produce_price(crop))*(percent+20*q)/100.0)

func estimate(crop:String,n:int,q:int) -> int:
	var full:=mini(n,maxi(0,12-int(sold.get(crop,0))))
	return unit_price(crop,q,false)*full+unit_price(crop,q,true)*(n-full)

func quote(crop:String,num:int,high_first:=false) -> Dictionary:
	if num<=0 or num>available(crop):return C.fail("库存不足或已有预留")
	var left:=num
	var payment:=0
	var quota:=maxi(0,12-int(sold.get(crop,0)))
	var take_by_grade:=[0,0,0]
	var lines:=PackedStringArray()
	for q:int in ([2,1,0] if high_first else [0,1,2]):
		var amount:=mini(left,grade_count(crop,q))
		if amount<=0:continue
		take_by_grade[q]=amount
		var first:=mini(quota,amount)
		for tier in 2:
			var n:=first if tier==0 else amount-first
			if n==0:continue
			var unit:=unit_price(crop,q,tier>0)
			payment+=unit*n
			lines.append("%s%s %d×%d"%[C.GRADES[q],"批量" if tier else "",n,unit])
		left-=amount
		quota-=first
	return {"ok":true,"payment":payment,"parts":take_by_grade,"message":"　".join(lines)}

func offer(crop:String,num:int,high_first:=false) -> Dictionary:
	var receipt:=quote(crop,num,high_first)
	if not receipt.ok:return receipt
	for q in 3:storage[crop][q]-=receipt.parts[q]
	sold[crop]=int(sold.get(crop,0))+num
	return receipt

func unlocked(c,id:String) -> bool:
	match id:
		"spinach": return c.day>=8
		"tomato":return c.achieved("glasshouse")
		"pumpkin":return c.achieved("barn")
		"radish":return c.day>=43
		"corn":return c.day>=15
	return id in C.CROPS and c.day>=int(C.CROPS[id].get("first_day",1))

func seed_issue(c,crop:String,group:String) -> String:
	if not C.CROPS.has(crop):return "没有这种种子"
	if not unlocked(c,crop):
		if C.CROPS[crop].has("first_day"):return "从首年%s开放"%C.date(int(C.CROPS[crop].first_day))
		return {"tomato":"先建暖光温室","pumpkin":"先建红瓦谷仓","corn":"夏季获得","spinach":"春 8 日获得","radish":"冬季获得"}.get(crop,"尚未解锁")
	if group=="loan" and c._count_permanent()>0:return "已恢复自有田，借田本茬后归还"
	if group=="loan" and crop!="wheat":return "借田只种免费小麦"
	if C.CROPS[crop].get("trellis",false) and group in [GLASS,"coast"]:
		return "架作物只在河湾与北原露地，便于给田埂留通道"
	if group!=GLASS and C.season(c.day) not in C.CROPS[crop]["in"]:
		return "露天适种%s季，温室可以跨季播种"%seasons(crop)
	return ""

static func seasons(crop:String) -> String:
	var list:=PackedStringArray()
	for idx in C.CROPS[crop]["in"]:list.append(C.SEASONS[idx])
	return "、".join(list)

func stage(id:String) -> int:
	if not plots.has(id):return -2
	var p:Dictionary=plots[id]
	if p.locked:return -2
	if p.crop=="":return -1
	if p.ready:return 3
	if p.trial>=0:
		if not p.wet:return 0
		if p.crop=="carrot" or p.trial<=p.trial_duration*.52:return 2
		return 1
	if int(p.age)>0 and float(p.age)/maxi(1,p.days)>=.48:return 2
	if not p.wet and not p.eligible:return 0
	return 1

func ready_count(group:="") -> int:
	var n:=0
	for p:Dictionary in plots.values():
		if (group=="" or p.group==group) and p.ready:n+=1
	return n

func growth_minutes(c,id:String) -> int:
	if not plots.has(id):return 0
	var p:Dictionary=plots[id]
	if p.ready or p.crop=="":return 0
	if p.trial>=0:return ceili(p.trial)
	var days:=int(p.days-p.age)
	if c.minute>=1080 and not p.eligible: days+=1
	return maxi(1,days*1440-floori(c.minute))

func _present(c,id:String) -> bool:
	return c.layout.pieces.has(id)

func _consume_humus(c,spend:=false) -> bool:
	if c.items.humus<1:return false
	if spend:c.items.humus-=1
	return true

func _return_stalk(c) -> void:
	c.items.stalk=mini(32,int(c.items.stalk)+1)

func _site_name(_id:String) -> String:
	return ""

func _soil_bonus(p:Dictionary,crop:String) -> bool:
	return p.group.begins_with("n") and Board.lot_type(int(p.group.substr(1)))==2 and (crop in ["carrot","pumpkin"] or C.CROPS[crop].get("light_soil",false))

func issue(c,id:String,job:String,seed:String="",auto:=false,prepaid:=false) -> String:
	if not plots.has(id):return "这块田已退耕"
	var p:Dictionary=plots[id]
	if p.locked:return "待开垦 · 谷仓建成后开放"
	if p.group==GLASS and not c.active("glasshouse"):return "温室已收纳，请先放回"
	if p.group!=GLASS and not _present(c,id):return "这块田已收起"
	match job:
		"sow":
			if p.crop!="":return "这块田已经种上了"
			var reason:=seed_issue(c,seed,p.group)
			if reason!="":return reason
			if C.CROPS[seed].get("trellis",false) and not Trellis.can_sow(c.layout,plots,id):
				return "搭架会堵住通路，请给田埂留出一侧"
			if not prepaid and c.points<int(C.CROPS[seed].seed):return "点数不足，小麦免费留种"
		"water":
			if p.prewater or (p.wet and (c.minute<1080 or auto)):return "这一畦已经浇过水了"
			
		"harvest":
			if not p.ready:return "还没有成熟"
			if auto and count()+int(C.CROPS[p.crop]["yield"])+int(p.crop=="wheat" and c.has_perk("harvest"))>c.capacity():return "仓库已满，收成留田"
		"fertilize":
			if p.crop!="":return "收完后再施肥"
			if p.fertility>=3:return "肥力已满"
			if not _consume_humus(c):return "堆肥不足"
		"care":
			if p.crop=="" or p.ready or p.care!="":return "当前不需要护理"
		_:return "没有这个田间操作"
	return ""

func suggested(c,id:String) -> String:
	if not plots.has(id) or plots[id].locked:return "locked"
	var p:Dictionary=plots[id]
	if p.ready:return "harvest"
	if p.crop=="":return "sow"
	if not p.wet and not p.prewater:return "water"
	if c.minute>=1080 and not p.prewater:return "water"
	return "inspect"

func planting(c,p:Dictionary,crop:String) -> Dictionary:
	var spec:Dictionary=C.CROPS[crop]
	var rotate:int=int(p.last!="" and p.last!=spec.type)
	var score:=int(p.fertility==3)+rotate+int(_soil_bonus(p,crop))
	var days:=int(spec.days)
	if c.farm==self and c.active("sun_nursery"):
		score+=rotate
		if days>=3 and p.fertility>=2 and "sun_nursery" in c.districts.rolls:days-=1
	return {"days":days,"quality":0 if p.fertility==0 else mini(2,score)}

func apply_job(c,id:String,job:String,seed:String,worker:="",auto:=false,prepaid:=false) -> Dictionary:
	var reason:=issue(c,id,job,seed,auto,prepaid)
	if reason!="":return C.fail(reason)
	var p:Dictionary=plots[id]
	var crop:String=p.crop if job!="sow" else seed
	var info:={"ok":true,"plot":id,"crop":crop,"kind":job,"worker":worker,"n":1,"message":""}
	match job:
		"sow":
			var spec:Dictionary=C.CROPS[crop]
			if not prepaid:c.points-=int(spec.seed)
			c.ledger.seeds+=int(spec.seed)
			p.crop=crop
			var variety:=planting(c,p,crop)
			p.days=variety.days
			p.age=0
			p.ready=false
			p.trial=-1
			p.planted=c.day
			p.second=false
			p.care=""
			p.sower=worker
			p.fallow=false
			p.eligible=false
			p.quality=variety.quality
			if c.weather=="rainy" and p.group!=GLASS and c.minute<1080:p.wet=true
			info.message="播下%s　·　%s"%[spec.name,"今日已浇" if p.wet else "点田浇水"]
			if p.days<spec.days:info.message+="　·　壮苗提前一天"
		"water":
			if c.minute>=1080 and not auto:p.prewater=true
			else:p.wet=true
			p.watered_by=worker
			info.message="已为明天预浇" if p.prewater else "泥土湿润了"
		"care":
			p.care=worker
			if worker!="" and p.sower==worker and c.staff.level(worker,"农艺")>=3 and p.fertility>0:
				p.quality=mini(2,int(p.quality)+1)
			info.message="已检查这畦幼苗"
		"fertilize":
			_consume_humus(c,true)
			p.fertility+=1
			info.message="肥力 %d / 3"%p.fertility
		"harvest":
			var spec:Dictionary=C.CROPS[crop]
			c.fairs.record_crop(c,id,crop,p,_site_name(id))
			var amount:=int(spec["yield"])
			if crop=="wheat" and c.has_perk("harvest"):amount+=1
			var quality:=int(p.quality)
			deposit(crop,amount,quality)
			info.n=amount
			info.quality=quality
			c.ledger.harvest+=amount
			c.harvests+=1
			c.last_crop=crop
			info.message="%s%s入仓 ×%d"%[C.GRADES[quality] if quality>0 else "",spec.name,amount]
			if count()>c.capacity():info.message+="　·　超量暂存"
			p.ready=false
			p.age=0
			p.eligible=false
			var regrow:=int(spec.get("regrow",0))
			if regrow>0 and not p.second and (p.group==GLASS or C.season(c.day) in spec["in"]):
				p.days=regrow
				p.second=true
				info.message+=("　·　再过两天可二采" if regrow==2 else "　·　再过 %d 天可二采"%regrow)
			else:
				if p.trial<0:
					if spec.type=="legume":p.fertility=mini(3,int(p.fertility)+1)
					else:p.fertility=maxi(0,int(p.fertility)-1-int(p.last==spec.type))
					p.last=spec.type
					_return_stalk(c)
				p.trial=-1
				p.crop=""
				p.quality=0
				p.planted=0
				p.days=0
				p.second=false
				p.fallow=false
	rev+=1
	return info

func advance_trials(minutes:float) -> void:
	for id:String in plots:
		var p:Dictionary=plots[id]
		if p.trial<=0 or p.ready or not p.wet or p.locked:continue
		var prior:=stage(id)
		p.trial=maxf(0.0,p.trial-minutes)
		if p.trial<=.0001:
			p.ready=true
			p.trial=0.0
		if stage(id)!=prior:rev+=1

func connected_limit(c) -> int:
	if not c.active("well"):return 0
	return 1+intake*2+2*int(c.active("river_wheel"))

func beds(c,group:String) -> bool:
	if group==GLASS or Board.local_group(group):return c.active("well")
	if not group in irrigated or not c.active("well"):return false
	return irrigated.find(group)<connected_limit(c)

func network_capacity(c,group:String) -> int:
	if not beds(c,group):return 0
	var base:int=(13 if c.has_perk("warm") else 9) if group==GLASS or Board.local_group(group) else 16
	return base+4*int(c.districts.trained(c,"river_wheel"))

func wet_by_rain() -> void:
	var changed:=false
	for p:Dictionary in plots.values():
		if p.group==GLASS or p.locked or p.wet:continue
		p.wet=true
		p.watered_by="rain"
		changed=true
	if changed:rev+=1

func config(c,group:String) -> Array:
	var list:=[["spray4",0,0],["spray4",2,0],["spray4",0,2],["spray4",2,2]]
	if group==HOME:list=[["spray4",0,0],["spray4",1,0],["spray4",0,1],["spray4",1,1]]
	if group==GLASS:list=[["spray4",0,0]]
	return list

static func covered(unit:Dictionary,index:int) -> bool:
	return Water.covers(unit,index)

func coverage(c,day:int,group:="",exclude_wet:=false) -> Array:
	var distribution:=Water.distribute(c,sprinklers,day,"live" if exclude_wet else "dry")
	if group!="":return distribution.groups.get(group,[])
	return distribution.ids

func water_report(c,day:int) -> Dictionary:
	return Water.distribute(c,sprinklers,day,"forecast")

func morning(c) -> int:
	if c.weather=="rainy":wet_by_rain()
	var ids:=coverage(c,c.day,"",true)
	for id in ids:
		plots[id].wet=true
		plots[id].watered_by="spray"
	rev+=1
	return ids.size()

func close_fields(c) -> int:
	if c.weather=="rainy":wet_by_rain()
	var missed:=0
	for p:Dictionary in plots.values():
		if p.locked or p.crop=="" or p.ready or p.trial>=0:continue
		p.eligible=p.wet and (p.group!=GLASS or c.active("glasshouse"))
		if not p.eligible:missed+=1
	rev+=1
	return missed

func midnight(c) -> void:
	for p:Dictionary in plots.values():
		if p.locked:continue
		if p.eligible and p.crop!="" and p.trial<0 and not p.ready:
			p.age+=1
			p.ready=p.age>=p.days
		if p.crop=="" and p.fallow:
			p.fertility=mini(3,int(p.fertility)+1)
		p.fallow=p.crop==""
		p.eligible=false
		p.wet=p.prewater or (p.trial>0 and p.wet)
		p.prewater=false
		p.watered_by=""
	sold.clear()
	if c.farm==self and c.active("compost"):
		var convert:=int(c.items.stalk)-int(c.items.stalk)%4
		c.items.stalk-=convert
		c.items.humus+=convert
	rev+=1

func new_prices(c) -> void:
	bonus_today=c.joy>=60
	var pool:=[]
	for crop:String in ["wheat","carrot","bean","corn","pumpkin","tomato","spinach","radish"]:
		if not unlocked(c,crop) or not C.season(c.day) in C.CROPS[crop]["in"]:continue
		if C.season(c.day)==0 and crop=="spinach":continue
		pool.append(crop)
	preferred=pool[(c.day-1)%pool.size()]

func save() -> Dictionary:
	return {"plots":plots.duplicate(true),"storage":storage.duplicate(true),"reserves":reserves.duplicate(),
		"sold":sold.duplicate(),"soil":soil_history.duplicate(true),"sprinklers":sprinklers.duplicate(true),
		"irrigated":irrigated.duplicate(),"intake":intake,"preferred":preferred,"bonus":bonus_today,"selected":selected}

func restore(data:Dictionary) -> void:
	if data.get("plots") is Dictionary:
		plots.clear()
		for id:String in data.plots:
			var raw:Variant=data.plots[id]
			if not raw is Dictionary or not raw.get("group") is String:continue
			var p:=empty(raw.group,C.clean_int(raw.get("index"),0,15))
			for key:String in p:
				var v:Variant=raw.get(key)
				if p[key] is int:p[key]=C.clean_int(v,p[key],999999)
				elif p[key] is float and (v is int or v is float) and is_finite(v):p[key]=float(v)
				elif typeof(p[key])==typeof(v):p[key]=v
			if p.crop not in C.CROPS:p.crop="";p.ready=false
			p.fertility=mini(3,p.fertility)
			p.quality=mini(2,p.quality)
			plots[id]=p
	var stock:Dictionary=C.copy_data(data.get("storage"),{})
	var reserve:Dictionary=C.copy_data(data.get("reserves"),{})
	var sales:Dictionary=C.copy_data(data.get("sold"),{})
	sold.clear()
	for key:String in storage:
		for q in 3:
			storage[key][q]=C.clean_int(stock[key][q]) if stock.get(key) is Array and stock[key].size()>q else 0
		reserves[key]=C.clean_int(reserve.get(key),0,quantity(key))
		if sales.has(key):sold[key]=C.clean_int(sales[key])
	soil_history=C.copy_data(data.get("soil"),{})
	sprinklers.clear()
	for unit in C.copy_data(data.get("sprinklers"),[]):
		if unit is Dictionary and unit.has_all(["group","type","x","y","start"]) and unit.type in ["spray4","spray8","spray16"]:
			for field in ["x","y","start"]: unit[field]=C.clean_int(unit[field])
			if not unit.group is String:continue
			var choices:=Water.slots(unit.group,unit.type,unit.get("vertical",false)==true)
			if Vector2i(unit.x,unit.y) not in choices:continue
			unit.on=unit.get("on",true)==true
			for flag in ["priority","stored","vertical"]:unit[flag]=unit.get(flag,false)==true
			sprinklers.append(unit)
	gear_revision+=1
	irrigated=C.copy_data(data.get("irrigated"),[])
	intake=C.clean_int(data.get("intake"))
	preferred=data.preferred if data.get("preferred") in C.CROPS else "wheat"
	selected=data.selected if data.get("selected") in C.CROPS else "wheat"
	bonus_today=data.get("bonus")==true
	rev+=1
