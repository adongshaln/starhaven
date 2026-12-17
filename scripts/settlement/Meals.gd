extends RefCounted

## Each pan serves at most four individual diners. Hot dishes, the pantry,
## perishability and reservations for the students' cooking shift survive
## saves. Eating is settled only once, by the 22:00 town bell.
const C=preload("res://scripts/settlement/Charter.gd")
const MENU:={
	"porridge":{"name":"麦香粥","items":{"wheat":2},"bonus":[0,0,0],"rank":0,"art":"wheat_bowl","heat":1,"hint":"摘下的麦子熬成一锅粥。两份小麦就够四人。"},
	"garden":{"name":"田园菜汤","items":{"bean":1,"carrot":1},"bonus":[0,2,0],"rank":0,"art":"green_stew","heat":1,"hint":"把两种蔬菜一同下锅。适合轮作后的第一餐。"},
	"roll":{"name":"青豆烙饼","items":{"wheat":1,"bean":1},"bonus":[0,0,-2],"rank":1,"art":"pea_cake","heat":2,"hint":"慢慢烙出金黄的饼边。干完重活来吃一块。"},
	"soup":{"name":"胡萝卜浓汤","items":{"carrot":3,"flour":1},"bonus":[0,2,-3],"rank":1,"art":"carrot_pot","heat":2,"hint":"先把胡萝卜煮软，最后加磨坊的面粉收浓。"},
	"summer":{"name":"番茄炖玉米","items":{"tomato":2,"corn":1},"bonus":[0,4,-2],"rank":2,"art":"summer_pot","heat":1,"hint":"番茄熬出汁，再放进一整棒金黄的玉米。"},
	"lantern":{"name":"南瓜面包盅","items":{"pumpkin":2,"bread":2},"bonus":[10,3,-2],"rank":2,"art":"pumpkin_dish","heat":3,"hint":"面包盅盖在小南瓜上，烘到表面金黄。"},
	"winter":{"name":"暖炉萝卜锅","items":{"radish":2,"spinach":2,"bread":1},"bonus":[10,2,-4],"rank":3,"art":"winter_hotpot","heat":2,"hint":"白萝卜焖透后，添一把冬日刚摘的菠菜。"},
	"bento":{"name":"河湾便当","items":{"carrot":1,"bean":1,"bread":1},"bonus":[0,0,0],"rank":0,"art":"ship_bento","heat":1,"hint":"完成校园餐会后，可装成耐放的远航便当，抵一日航行口粮。"},
	"jam_roll":{"name":"红樱卷","items":{"cherry_jam":1,"bread":1},"bonus":[8,5,-2],"rank":1,"art":"jam_roll","heat":1,"hint":"把果酱薄薄抹在面包上。慢火煎出金黄的边，卷起来切片。"},
	"peach_bowl":{"name":"蜜桃麦片","items":{"peach_jar":1,"wheat":1},"bonus":[5,4,-5],"rank":1,"art":"peach_bowl","heat":1,"hint":"连同罐子里的果汁熬煮麦片，等起锅时再放上桃瓣。"},
	"apple_stew":{"name":"苹果炖根菜","items":{"apple_ring":1,"carrot":1,"radish":1},"bonus":[10,4,-5],"rank":2,"art":"apple_stew","heat":2,"hint":"让苹果干吸足汤汁，和两样根菜一起炖到软糯。"},
	"citrus_pot":{"name":"橘香暖锅","items":{"citrus_tea":1,"spinach":1,"bean":1},"bonus":[8,4,-6],"rank":2,"art":"citrus_pot","heat":2,"hint":"锅底先熬出橘皮香，再放嫩菠菜和青豆。"}
}
const STORAGE_DAYS:=3
const HEAT_LABEL:=["小火","中火","大火"]
var table:Array=[]
var pantry:Array=[]
var learned:Dictionary={}
var history:Array=[]
var serial:=0
var last_served:=0
var tickets:Dictionary={}

static func dish_name(pan:Dictionary) -> String:
	var id:String=pan.get("id","")
	if id in MENU:return MENU[id].name
	if id=="rich":return "面包配"+C.name_of(pan.crop)
	if id=="aid":return "邻里送汤"
	return C.name_of(pan.get("crop","wheat"))+"热汤"

static func effect(bonus:Array) -> String:
	var labels:=PackedStringArray()
	for i in 3:
		if int(bonus[i])!=0:labels.append(["精力","心情","压力"][i]+" %+d"%bonus[i])
	return "普通晚餐" if labels.is_empty() else "　".join(labels)

static func _bonus(value:Variant) -> Array:
	var result:=[0,0,0]
	if not value is Array or value.size()!=3:return result
	for i in 3:
		if typeof(value[i]) in [TYPE_INT,TYPE_FLOAT] and is_finite(value[i]):
			result[i]=clampi(int(value[i]),[0,0,-7][i],[10,7,0][i])
	return result

func _make(t,id:String,who:String,bonus:Array,crop:="",excellent:=false) -> Dictionary:
	serial+=1
	return {"serial":serial,"id":id,"chef":who,"crop":crop,"day":t.day,"until":t.day+STORAGE_DAYS-1,
			"bonus":bonus.duplicate(),"excellent":excellent}

func synchronize(t) -> void:
	var rich:bool=t.special
	while table.size()<t.pots:table.append(_make(t,"rich" if rich else "plain","",[10,0,0] if rich else [0,0,0],"wheat"))
	if table.size()>t.pots:table.resize(t.pots)
	t.special=table.any(func(v):return int(v.bonus[0])>0)

func _base(t,pan:Dictionary,new_meal:=true) -> void:
	table.append(pan)
	t.pots+=1
	t.fed=t.pots>=t.required_meals()
	if new_meal:t.meals+=1
	if pan.bonus[0]>0:t.special=true
	if new_meal and not t.flags.has("first_meal"):
		t.flags.first_meal=t.day
		t.book.note("ST03",t.day,"再添一双筷子","第一锅热饭端上了桌。星野把最后一只碗往旁边挪了挪，给下一个人留了位置。")

func classic(t,crop:String,n:int,rich:bool) -> void:
	synchronize(t)
	for i in n:
		var pan:=_make(t,"rich" if rich else "plain","",[10,0,0] if rich else [0,0,0],crop)
		_base(t,pan)

func relief(t) -> void:
	synchronize(t)
	while table.size()<t.required_meals():_base(t,_make(t,"aid","",[0,0,0]),false)
	t.fed=true

func limit(t) -> int:
	return (6 if t.active("barn") else 3)+int(t.amenity("bread_safe"))

func reserved(t) -> int:
	var amount:=0
	for order:Dictionary in t.staff.orders.values():
		if order.get("started",false) and order.job=="chef":amount+=int(order.get("batch",0))
	return amount

func availability(t,id:String,who:="") -> String:
	if not id in MENU:return "没有这份食谱。"
	if not t.active("kitchen"):return "先把露天食堂放回镇上。"
	if who!="" and not who in t.staff.roster:return "厨师尚未入镇。"
	var rank:int=t.staff.level(who,"料理") if who!="" else t.staff.best("料理")
	var recipe:Dictionary=MENU[id]
	if id=="bento" and "P02" not in t.tasks.finished:return "完成公共委托「校园餐会」解锁。"
	if id in ["jam_roll","peach_bowl","apple_stew","citrus_pot"] and not t.achieved("fruit_house"):
		return "建好林间果坊后开放。"
	if id=="soup" and not t.achieved("mill"):return "建好磨坊，学会用面粉收汁。"
	if id in ["winter","lantern"] and not t.achieved("oven"):return "建好烘焙炉坊后开放。"
	if rank<recipe.rank:
		return ("本人" if who!="" else "有同学")+"料理达到 %d 级后开放。"%recipe.rank
	return ""

func prepare(t,id:String,dest:String,who:="",n:=1) -> Dictionary:
	var err:=availability(t,id,who)
	if err!="":return C.fail(err)
	if who=="" and t.eligible_teacher()!="":return C.fail(t.eligible_teacher())
	if who=="" and t.staff.orders.values().any(func(o):return o.job=="chef" and o.get("started",false)):return C.fail("值厨同学正在使用灶台。可以先去食堂准备普通餐。")
	if who=="" and (t.minute<360 or t.minute>=1320):return C.fail("小灶每天 6 点到 22 点开放。")
	if id=="bento":dest="boat"
	elif dest=="boat":return C.fail("只有便当可以作航行口粮。")
	if dest not in ["table","store","boat"]:return C.fail("请选择上桌或存放。")
	if dest=="table" and t.pots>=t.required_meals():return C.fail("今晚已备够，可以留到明天。")
	var maximum:=1 if who=="" else 1+floori(t.staff.level(who,"料理")/2.)
	if n<1 or n>maximum:return C.fail("这一班最多做 %d 锅。"%maximum)
	if dest=="table" and n>t.required_meals()-t.pots:return C.fail("超出今晚的份额。")
	if dest=="store" and pantry.size()+reserved(t)+n>limit(t):return C.fail("食物柜装不下，先取餐或等厨师收工。")
	var cost:={}
	for key in MENU[id].items:cost[key]=int(MENU[id].items[key])*n
	var problem:String=t.missing(cost,dest=="table")
	if problem!="":return C.fail(problem+("。备餐柜和便当只用未预留的材料。" if dest!="table" else ""))
	return {"ok":true,"dish":id,"dest":dest,"who":who,"n":n,"cost":cost,"bonus":MENU[id].bonus.duplicate()}

func _finish(t,plan:Dictionary,excellent:bool) -> Dictionary:
	var id:String=plan.dish
	var name:String=MENU[id].name
	var bonus:Array=plan.bonus.duplicate()
	if excellent and id!="bento":
		bonus[1]+=2
		bonus[2]-=1
	var row:Dictionary=learned.get(id,{"count":0,"gold":0,"first":t.day})
	row.count+=plan.n
	row.gold+=plan.n if excellent else 0
	learned[id]=row
	if id=="bento":
		t.items.bento+=int(plan.n)
		return t.done("dish",name+" ×%d 已放入航行补给。"%plan.n,{"id":id,"n":plan.n})
	synchronize(t)
	for i in int(plan.n):
		var pan:=_make(t,id,plan.who,bonus,"",excellent)
		if plan.dest=="table":_base(t,pan)
		else:pantry.append(pan)
	var summary:="已经端上桌" if plan.dest=="table" else "已入食物柜，"+C.date(t.day+2)+"晚餐前可取"
	if excellent:summary+="　·　火候正好"
	return t.done("dish",name+" ×%d "%plan.n+summary,{"id":id,"n":plan.n,"dest":plan.dest,"excellent":excellent})

func cook(t,id:String,dest:="table",excellent:=false) -> Dictionary:
	var plan:=prepare(t,id,dest)
	if not plan.ok:return plan
	var paid:Dictionary=t.pay(plan.cost,plan.dest=="table")
	if paid.is_empty():return C.fail("食材已经用完。")
	return _finish(t,plan,excellent)

func launch(t,order:Dictionary) -> String:
	var id:String=order.get("recipe","porridge")
	var n:=maxi(1,int(order.get("count",1)))
	var plan:=prepare(t,id,"store",order.who,n)
	if not plan.ok:return plan.message
	order.escrow=t.pay(plan.cost)
	if order.escrow.is_empty():return "备餐材料不足。"
	order.batch=n if id!="bento" else 0
	order.menu=plan
	return ""

func finish(t,order:Dictionary) -> Dictionary:
	if not order.get("menu") is Dictionary or not MENU.has(order.menu.get("dish","")):
		if order.get("escrow") is Dictionary:t.refund(order.escrow)
		return C.fail("已退回失效菜单的食材。")
	return _finish(t,order.menu,t.staff.level(order.who,"料理")>=4)

func serve(t,portion:int,automatic:=false) -> Dictionary:
	if not automatic and t.eligible_teacher()!="":return C.fail(t.eligible_teacher())
	if not t.active("kitchen"):return C.fail("请先放回露天食堂。")
	if t.minute>=1320 and not automatic:return C.fail("晚餐已经结束。")
	if t.pots>=t.required_meals():return C.fail("今晚已经备够了。")
	for i in pantry.size():
		var p:Dictionary=pantry[i]
		if int(p.serial)!=portion:continue
		if p.until<t.day:return C.fail("存放时间已到。")
		pantry.remove_at(i)
		synchronize(t)
		_base(t,p)
		return t.done("meal","取出"+dish_name(p)+"，已端上桌。")
	return C.fail("这份菜已经取走。")

func auto_serve(t,needed:int) -> void:
	while t.pots<needed and not pantry.is_empty():
		if not serve(t,int(pantry.front().serial),true).ok:break

func store_night(t) -> void:
	var spoiled:=0
	for p in pantry.duplicate():
		if p.until<=t.day:
			pantry.erase(p)
			spoiled+=1
	if spoiled>0:
		if t.active("compost"):t.items.humus+=spoiled
		t.issue("食物柜有 %d 锅到期"%spoiled+("，送去做堆肥了。" if t.active("compost") else "，已清理。"))

func new_day() -> void:
	table.clear()
	tickets.clear()

func _teammate(a:String,b:String,t) -> bool:
	var pa=t.resident(a)
	var pb=t.resident(b)
	if pa==null or pb==null:return false
	return pa.stress>pb.stress if pa.stress!=pb.stress else pa.energy<pb.energy

func projected(t,id:String) -> Vector3i:
	if t.sea.fed_today(id,t.day) or t.staff.pupils[id].stop:return Vector3i.ZERO
	var list:=table.duplicate()
	if t.staff.auto_feed and t.active("kitchen"):
		list.append_array(pantry.slice(0,maxi(0,t.required_meals()-list.size())))
	if list.is_empty():return Vector3i.ZERO
	for pan:Dictionary in list:
		if _value(pan)>0:
			var names:Array=t.diners().filter(func(key):return not t.staff.pupils[key].stop)
			if not id in names:return Vector3i.ZERO
			names.sort_custom(_teammate.bind(t))
			list.sort_custom(func(a,b):return _value(a)>_value(b))
			var i:=floori(names.find(id)/4.)
			if i>=list.size():return Vector3i.ZERO
			var b:Array=list[i].bonus
			return Vector3i(int(b[0]),int(b[1]),int(b[2]))
	return Vector3i.ZERO

func allocate(t,served:Array) -> void:
	synchronize(t)
	tickets.clear()
	t.ledger.menu=[]
	var names:=served.duplicate()
	# Give richer or more restorative pans to the people most in need.
	names.sort_custom(_teammate.bind(t))
	var sorted:=table.duplicate()
	sorted.sort_custom(func(a,b):return _value(a)>_value(b))
	for p:Dictionary in sorted:
		var guests:=[]
		for i in mini(names.size(),4):
			var id:String=names.pop_front()
			guests.append(id)
			tickets[id]=p
		t.ledger.menu.append({"name":dish_name(p),"who":p.chef,"guests":guests,"bonus":p.bonus.duplicate()})
	if t.ledger.menu.size()>0:
		history.push_front({"day":t.day,"menu":t.ledger.menu.duplicate(true)})
		if history.size()>14:history.pop_back()
	last_served=t.day

static func _value(pan:Dictionary) -> int:
	return int(pan.bonus[0])+int(pan.bonus[1])-int(pan.bonus[2])

func effect_for(who:String) -> Vector3i:
	if not tickets.has(who):return Vector3i.ZERO
	var b:Array=tickets[who].bonus
	return Vector3i(int(b[0]),int(b[1]),int(b[2]))

func save() -> Dictionary:
	return {"table":table.duplicate(true),"pantry":pantry.duplicate(true),"history":history.duplicate(true),
		"learned":learned.duplicate(true),"serial":serial,"settled":last_served,"tickets":tickets.duplicate(true)}

func restore(t,data:Dictionary) -> void:
	serial=C.clean_int(data.get("serial"))
	last_served=C.clean_int(data.get("settled"))
	history=C.copy_data(data.get("history"),[])
	learned=C.copy_data(data.get("learned"),{})
	tickets=C.copy_data(data.get("tickets"),{})
	for k in ["table","pantry"]:
		var array:Array=get(k)
		array.clear()
		for p in C.copy_data(data.get(k),[]):
			if not p is Dictionary or not p.has_all(["id","chef","day","serial","until","crop"]):continue
			if not p.id in MENU and p.id not in ["plain","rich","aid"]:continue
			p.bonus=_bonus(p.get("bonus"))
			for key in ["day","until","serial"]:p[key]=C.clean_int(p[key])
			if k=="pantry" and p.until<t.day:continue
			array.append(p)
			serial=maxi(serial,p.serial)
	synchronize(t)
