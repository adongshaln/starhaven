extends RefCounted

## One inventory, calendar and relationship graph, shared with the old town.
const Terms=preload("res://scripts/settlement/Terms.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Board=preload("res://scripts/settlement/SiteBoard.gd")
const Fields=preload("res://scripts/settlement/Fields.gd")
const School=preload("res://scripts/settlement/School.gd")
const Isles=preload("res://scripts/settlement/Isles.gd")
const Stories=preload("res://scripts/settlement/story/Chronicle.gd")
const Commissions=preload("res://scripts/settlement/Commissions.gd")
signal changed(kind:String,info:Dictionary)
signal notice(message:String,warning:bool)

var layout:=Board.new()
var farm:=Fields.new()
var staff:=School.new()
var city:=preload("res://scripts/settlement/CityLife.gd").new()
var lessons:=preload("res://scripts/settlement/OpenLessons.gd").new()
var club:=preload("res://scripts/settlement/AfterClass.gd").new()
var districts:=preload("res://scripts/settlement/Districts.gd").new()
var counter:=preload("res://scripts/settlement/CounterOrders.gd").new()
var market:=preload("res://scripts/settlement/Market.gd").new()
var preserves:=preload("res://scripts/settlement/FruitHouse.gd").new()
var orchard:=preload("res://scripts/settlement/Orchard.gd").new()
var rotation:=preload("res://scripts/settlement/Rotation.gd").new()
var office:=preload("res://scripts/settlement/FarmOffice.gd").new()
var book:=Stories.new()
var sea:=Isles.new()
var tasks:=Commissions.new()
var dining:=preload("res://scripts/settlement/Meals.gd").new()
var fairs:=preload("res://scripts/settlement/Festivals.gd").new()
var gacha:=preload("res://scripts/settlement/Gacha.gd").new()
var engine
var day:=1
var minute:=480.0
var first_bell:=false
var weather:="sunny"
var points:=0
var joy:=32
var score:=0
var items:Dictionary={}
var flags:Dictionary={}
var built:Dictionary={}
var projects:Dictionary={}
var modules:Dictionary={}
var investments:Dictionary={}
var tractor:=false
var copper_can:=false
var harvests:=0
var last_crop:=""
var meals:=0
var fed:=false
var pots:=0
var special:=false
var ledger:Dictionary={}
var reports:Array=[]
var notes:Array=[]
var affinity_gains:Dictionary={}
var papers:Dictionary={}
var mine:Dictionary={}
var mine_uses:=0
var seen_ore:Dictionary={}
var rev:=0
var star_name:="星穗镇"
var pause_at_dawn:=true
var ambient_talk:=true
var signs:=true
var guided:=true
var manual_save:=false

func _init() -> void:
	for k:String in C.ITEMS:items[k]=0
	items.loam=C.START_LOAM
	ledger=fresh_page()

func fresh_page() -> Dictionary:
	return {"day":day,"start":points,"start_joy":joy,"income":0,"market":0,"wholesale":0,"seeds":0,"spent":0,
		"refund":0,"harvest":0,"hand":0,"student":0,"spray":0,"rain":0,"missed":0,"overtime":0,
		"tree_rain":0,"tree_water":0,"tree_dry":0,"drip":0,"fruit":0,"teacher":0,"wishes":0,"supper":"","members":0,"warnings":[],"affairs":[],"crops":{}}

func total_time() -> float:
	return (day-1)*1440.0+minute

func pulse(kind:String,info:Dictionary={}) -> void:
	rev+=1
	match kind:
		"dawn","dusk","built","offered","homecoming","mine_return":
			if day<=7 or flags.has("week_return") or (kind=="dusk" and flags.has("week_rain")):
				Stories.Week.settle(self)
	if flags.has("term"):Terms.check(self)
	changed.emit(kind,info)

func notify(message:String) -> void:
	if message=="":return
	notes.push_front({"day":day,"time":int(minute),"msg":message,"warning":false})
	if notes.size()>96:notes.pop_back()
	notice.emit(message,false)

func issue(message:String) -> void:
	ledger.warnings.append(message)
	if sea.away():sea.trip.problems.append(message)
	notes.push_front({"day":day,"time":int(minute),"msg":message,"warning":true})
	if notes.size()>96:notes.pop_back()
	notice.emit(message,true)

func done(kind:String,message:String,extra:Dictionary={}) -> Dictionary:
	var outcome:Dictionary={"ok":true,"message":message}
	outcome.merge(extra)
	pulse(kind,outcome)
	return outcome

func names() -> Dictionary:
	var all:={}
	for who:String in staff.roster:all[who]=C.name_of(who)
	return all

func resident(id:String):
	return engine.get_resident(id) if engine!=null else null

func affinity(id:String) -> int:
	if engine==null:return 0
	return roundi(engine.rel_graph.get_affinity(engine.PLAYER_ID,id))

func remember(id:String,message:String) -> void:
	var state=resident(id)
	if state!=null:state.record_event(C.clock(minute),message)

func adjust(id:String,by:int,why:String) -> int:
	if engine==null or resident(id)==null:return 0
	var amount:=mini(by,6-int(affinity_gains.get(id,0))) if by>0 else by
	if amount>0:affinity_gains[id]=int(affinity_gains.get(id,0))+amount
	if amount!=0:
		engine._change_player_affinity(id,float(amount),why)
		remember(id,why)
	return amount

func partner(a:String,b:String,why:="一起完成了今天的工作") -> void:
	if a==b or engine==null:return
	var tag:="duet/"+(a+"/"+b if a<b else b+"/"+a)
	if int(affinity_gains.get(tag,0))>0:return
	affinity_gains[tag]=1
	engine.rel_graph.adjust_affinity(a,b,1.0,why,day)
	for pair in [[a,b],[b,a]]:
		var p:Dictionary=staff.pupils[pair[0]]
		p.friends[pair[1]]=int(p.friends.get(pair[1],0))+1
	if engine.rel_graph.get_affinity(a,b)>=60 and not book.has("duet/"+tag):
		var memory:="她们在活动室里把椅子拉近了些。" if why.begins_with("放学后") else "手头的活快做完时，她们总能接过对方的下一件工具。"
		book.note("duet/"+tag,day,"搭档 · "+C.name_of(a)+"和"+C.name_of(b),memory)

func has_perk(code:String) -> bool:
	return sea.has_perk(code)

func active(id:String) -> bool:
	if layout.pieces.get(id,{}).get("kind","") in C.BLOCKS:return id not in projects
	return layout.pieces.has(id) and layout.pieces[id].kind==id and (not id in C.PROJECTS or id in built) and not id in projects

func achieved(id:String) -> bool:
	return id in built

var _amenities:Dictionary={}
var _scanned:=-1
func amenity(kind:String) -> bool:
	if kind=="island_light":
		if "shapes" not in tasks.council.stamps:return false
	elif not tasks.news.known.has(kind):return false
	if layout.revision!=_scanned:
		_amenities.clear()
		for site:Dictionary in layout.pieces.values():
			if site.kind=="island_light" or site.kind in tasks.news.PROGRAMS:_amenities[site.kind]=true
		_scanned=layout.revision
	return _amenities.has(kind)

func capacity() -> int:
	return 120+48*int(amenity("grain_scale"))+(360*(1+int(modules.get("storage",0))) if active("barn") else 0)+(48 if active("hub") else 0)

func staff_limit() -> int:
	return mini(14,4+2*int(city.founded_day>0)+(2*(1+int(modules.get("beds",0))) if active("dorm") else 0))

func eligible_teacher() -> String:
	if sea.away():return "老师正在海上，请等返航后再动手"
	if not mine.is_empty():return "请先从矿道返程"
	return ""

func available(key:String,allow_reserved:=false) -> int:
	if key=="cost":return points
	if key in C.ITEMS:return int(items[key])
	return farm.quantity(key) if allow_reserved else farm.available(key)

func missing(need:Dictionary,allow_reserved:=false) -> String:
	var amounts:={}
	for key:String in need:
		var delta:=int(need[key])-available(key,allow_reserved)
		if delta>0:amounts[key]=delta
	return ("还缺 "+C.pretty(amounts)) if not amounts.is_empty() else ""

## A receipt carries exact quality lots and reservation amounts. Jobs deduct at
## dispatch, so selling goods between bells cannot invalidate a started job.
func pay(need:Dictionary,allow_reserved:=false,high_first:=false) -> Dictionary:
	if missing(need,allow_reserved)!="":return {}
	var receipt:={"cash":0,"items":{},"crops":{},"reserved":{}}
	for key:String in need:
		var amount:=int(need[key])
		if amount<=0:continue
		if key=="cost":
			points-=amount
			ledger.spent+=amount
			receipt.cash=amount
		elif key in C.ITEMS:
			items[key]-=amount
			receipt.items[key]=amount
		elif key in C.CROPS or key in C.FRUIT:
			var before:Array=farm.storage[key].duplicate()
			var reserved:=int(farm.reserves[key])
			farm.take(key,amount,allow_reserved,high_first)
			for q in 3:before[q]-=int(farm.storage[key][q])
			receipt.crops[key]=before
			receipt.reserved[key]=reserved-int(farm.reserves[key])
	return receipt

func refund(receipt:Dictionary) -> void:
	points+=int(receipt.get("cash",0))
	ledger.refund+=int(receipt.get("cash",0))
	grant(receipt.get("items",{}))
	for key in receipt.get("crops",{}):
		for q in 3:farm.deposit(key,receipt.crops[key][q],q)
		farm.reserves[key]+=int(receipt.reserved.get(key,0))

func grant(bag:Dictionary) -> void:
	for key in bag:
		if key in C.ITEMS:items[key]+=maxi(0,int(bag[key]))
		elif key in C.CROPS or key in C.FRUIT:farm.deposit(key,int(bag[key]))

func reserve(crop:String,count:int) -> Dictionary:
	if crop not in C.CROPS and crop not in C.FRUIT:return C.fail("没有这种收成")
	farm.reserves[crop]=clampi(count,0,farm.quantity(crop))
	return done("reserve","预留 %s ×%d"%[C.name_of(crop),farm.reserves[crop]])

func offer(crop:String,n:int,high:=false) -> Dictionary:
	var reason:=eligible_teacher()
	if reason!="":return C.fail(reason)
	var sale:=farm.offer(crop,n,high)
	if not sale.ok:return sale
	points+=sale.payment
	ledger.income+=sale.payment
	if not flags.has("offered"):
		flags.offered=day
		Stories.Week.offered(self,sale.payment)
		notify("山脚露出一条矿道。篝火也可以改成食堂了。")
	return done("offered","%s ×%d　+%d 点"%[C.name_of(crop),n,sale.payment],{"payment":sale.payment,"crop":crop,"n":n,"details":sale.message})

func meal_crop(n:int,allow_reserved:=true) -> String:
	for code in ["wheat","radish","spinach","carrot","bean","tomato","corn","pumpkin"]:
		if available(code,allow_reserved)>=n:return code
	return ""

func diners() -> Array:
	var roster:=[]
	for id in staff.workers_in(day):
		if sea.fed_today(id,day):continue
		if not sea.trip.is_empty() and day>=sea.trip.start and day<=sea.trip.end and id in sea.trip.crew:continue
		roster.append(id)
	return roster

func required_meals() -> int:
	return ceili(maxi(1,diners().size())/4.0)

func supper_after_sale(crop:String,n:int) -> Dictionary:
	var pots_due:=maxi(0,required_meals()-pots) if minute<1320 and achieved("kitchen") else 0
	var remain:=farm.quantity(crop)-clampi(n,0,farm.available(crop))
	var required:=pots_due*2
	var fallback:=""
	var supply:=0
	if pots_due>0:
		for item:String in C.CROPS:
			var have:=remain if item==crop else farm.quantity(item)
			supply=maxi(supply,have)
			if have>=required:fallback=item;break
	if required==0:return {"needed":0,"missing":0,"crop":"","risk":false}
	return {"needed":required,"crop":fallback,"missing":maxi(0,required-supply),"risk":fallback==""}

func cook(crop:String,rich:=false,automatic:=false) -> Dictionary:
	if not automatic and eligible_teacher()!="":return C.fail(eligible_teacher())
	if not achieved("kitchen"):return C.fail("先把篝火建成露天食堂")
	if minute>=1320 and not automatic:return C.fail("今晚已经结过餐，明早再来")
	if rich and (not active("kitchen") or crop=="wheat"):return C.fail("营养餐需要食堂和一份蔬菜")
	var count:=required_meals()-pots
	if count<=0:return C.fail("今日的餐份已经足够")
	if crop=="":crop=meal_crop(2*count)
	if crop not in C.CROPS:return C.fail("每锅需要两份同种收成")
	var price:Dictionary={crop:count*(1 if rich else 2)}
	if rich:price.bread=count
	var problem:=missing(price,true)
	if problem!="":return C.fail(problem)
	if not rich and crop=="wheat" and count==1 and farm.count()==2:flags.simple_soup=day
	pay(price,true)
	dining.classic(self,crop,count,rich)
	return done("meal","已备%s %d 锅 · 22:00 开饭"%["营养餐" if rich else "晚餐",count])

func supper() -> void:
	if dining.last_served==day:return
	var people:=diners()
	var needed:=required_meals()
	if staff.auto_feed and not people.is_empty() and pots<needed and active("kitchen"):
		dining.auto_serve(self,needed)
	if staff.auto_feed and not people.is_empty() and pots<needed and active("kitchen"):
		var outcome:=cook("",false,true)
		if not outcome.ok:issue("食堂 · "+outcome.message)
	var ordinary:=[]
	var relief:=[]
	for id:String in people:
		if staff.pupils[id].stop:relief.append(id)
		else:ordinary.append(id)
	# People who went without a meal most recently are served first.
	ordinary.sort_custom(func(a,b):return staff.pupils[a].last_missed>staff.pupils[b].last_missed)
	var served:=ordinary.slice(0,pots*4)
	var missed:=ordinary.slice(served.size())
	fed=missed.is_empty() and (pots>0 or not people.is_empty())
	ledger.members=people.size()
	ledger.served=served
	ledger.missed_meals=missed
	ledger.relief=relief
	ledger.supper="今晚没有本岛出勤" if people.is_empty() else ("大家吃饱了" if fed else "有 %d 位同学没吃到晚饭"%missed.size())
	if not ordinary.is_empty():
		joy=clampi(joy+(3 if fed else -2),0,100)
		if not fed:issue(ledger.supper)
	if not relief.is_empty():ledger.supper+="　·　恢复餐 %d 份"%relief.size()
	if fed and pots>0:tasks.news.credit(self,"meal","","")
	dining.allocate(self,served)
	staff.supper(self,fed,served)
	notify(ledger.supper)

func invite_capacity() -> int:
	return 4+2*int(achieved("kitchen"))+2*int(achieved("well"))+2*int(not layout.clearings.is_empty())+2*int(tasks.wishes>0)+2*int(achieved("dorm"))

func invitation_issue(id:String) -> String:
	if not C.is_student(id):return "找不到这位同学"
	if id in staff.roster:return "这位同学已经入镇"
	if id not in C.STUDENTS and not gacha.has_owned(id):return "先在招募图鉴中收录这位同学"
	if staff.roster.size()<invite_capacity():return ""
	if not achieved("kitchen"):return "名额已满，建好食堂可增加两个名额"
	if not achieved("well"):return "名额已满，修好引水井可增加两个名额"
	if layout.clearings.is_empty():return "名额已满，开垦北原可增加两个名额"
	if tasks.wishes==0:return "名额已满，完成同学心愿可增加两个名额"
	if not achieved("dorm"):return "名额已满，建成宿舍可增加两个名额"
	return "镇上名额已满，回信将保留在图鉴里"

func invite(id:String) -> Dictionary:
	var problem:=invitation_issue(id)
	if problem!="":return C.fail(problem)
	if resident(id)==null and engine!=null:engine.ensure_student_resident(id)
	if resident(id)==null:return C.fail("这位同学的档案还没有就绪")
	if not staff.enroll(id):return C.fail("未能登记")
	gacha.sync_with_roster(staff.roster)
	adjust(id,1,"收到老师的邀请")
	book.note("enroll/"+id,day,"同学录 · "+C.name_of(id),"今天起，"+C.name_of(id)+"也会来帮忙。她想"+C.student_dream(id)+"。")
	return done("enroll",C.name_of(id)+"加入了镇上的班表")

func forecast(on_day:int) -> String:
	if on_day<=14:
		return ["sunny","cloudy","sakura","sunny","cloudy","sunny","sunny","sakura","sunny","rainy","sunny","wind","cloudy","sunny"][maxi(0,on_day-1)]
	var rng:=RandomNumberGenerator.new()
	rng.seed=sea.world_seed*2381+on_day*7901
	var r:=rng.randf()
	var season:=C.season(on_day)
	if on_day%14==0:return "snow" if season==3 else "sunny"
	if r<.26:return "snow" if season==3 else "rainy"
	if r<.38:return "sakura" if season==0 else "wind"
	if r<.65:return "cloudy"
	return "sunny"

