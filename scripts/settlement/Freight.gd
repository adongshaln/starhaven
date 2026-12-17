extends RefCounted

## The return manifest counts each unit once. Grade rows are metadata for
## those units, not additional stock. Reserved outbound kits take space until
## physically unloaded. Cancelling the crossing restores the exact receipt.
const C=preload("res://scripts/settlement/Charter.gd")
const Colony=preload("res://scripts/settlement/Colony.gd")
var islands:Dictionary={}
var camps:Dictionary={}
var trip:Dictionary={}
var service:=preload("res://scripts/settlement/RouteBook.gd").new()
# Older V3 saves, scripts and scenarios can still use the first route.
var route:Dictionary:
	get:return service.primary()
	set(value):service.legacy(value)
var fittings:Dictionary={}

func district(id:String) -> Colony:
	if not id in islands or not islands[id].deed:return null
	if id not in camps:
		var camp:=Colony.new()
		camp.init(islands[id])
		camps[id]=camp
	camps[id].layout.open_quay=islands[id].outpost
	return camps[id]

func depot(id:String) -> bool:
	var camp:=district(id)
	return camp!=null and camp.port()

func docks_on(id:String) -> void:
	if not id in islands:return
	islands[id].outpost=true
	district(id)

func warehouses_saved() -> Dictionary:
	var saved:={}
	for id in camps:saved[id]=camps[id].save()
	return saved

func restore_districts(data:Dictionary) -> void:
	camps.clear()
	var raw:Dictionary=C.copy_data(data.get("camps"),{})
	for id:String in islands:
		if not islands[id].deed:continue
		var camp:=Colony.new()
		camp.init(islands[id],C.copy_data(raw.get(id),{}))
		camps[id]=camp

static func total(bag:Dictionary) -> int:
	var count:=0
	for amount in bag.values():count+=maxi(0,int(amount))
	return count

static func bundle(ticket:Dictionary) -> Dictionary:
	return Colony.PACKS.get(ticket.get("pack",""),{}).get("items",{})

static func outbound(ticket:Dictionary) -> int:
	return total(ticket.cargo_out)+total(bundle(ticket))

func remaining() -> int:
	if trip.is_empty():return 0
	return maxi(0,int(trip.capacity)-total(trip.cargo)-outbound(trip))

func reconcile_load() -> void:
	if not trip.is_empty():trip.used=total(trip.cargo)+outbound(trip)

func load_items(id:String,amount:int) -> int:
	if not id in C.ITEMS and not id in C.CROPS:return 0
	var accepted:=mini(remaining(),maxi(amount,0))
	if accepted<=0:return 0
	trip.cargo[id]=int(trip.cargo.get(id,0))+accepted
	reconcile_load()
	return accepted

func inbound() -> int:
	var n:=0
	for key in trip.get("cargo",{}):
		if key in C.CROPS:n+=int(trip.cargo[key])
	return n

func free_bins(c) -> int:
	var room:int=c.capacity()-c.farm.count()-inbound()
	for order:Dictionary in c.staff.orders.values():
		if order.get("started",false):room-=int(order.get("incoming",0))
	return maxi(0,room)

func _embark(farm,item:String,n:int) -> int:
	var amount:=load_items(item,mini(farm.quantity(item),n))
	if amount<=0:return 0
	if not trip.has("grades"):trip.grades={}
	if not trip.grades.has(item):trip.grades[item]=[0,0,0]
	var left:=amount
	for i in [2,1,0]:
		var take:=mini(left,farm.grade_count(item,i))
		farm.storage[item][i]-=take
		trip.grades[item][i]+=take
		left-=take
	return amount

func deliver(c) -> void:
	var loose:Dictionary=trip.cargo.duplicate()
	for item:String in trip.get("grades",{}):
		if not item in C.CROPS or not item in loose:continue
		var grades:Variant=trip.grades[item]
		if not grades is Array or grades.size()!=3:continue
		for i in 3:
			var by:=mini(C.clean_int(grades[i]),int(loose[item]))
			c.farm.deposit(item,by,i)
			loose[item]-=by
	c.grant(loose)
	c.grant(bundle(trip))
	c.grant(trip.cargo_out)

func shippable(c,id:String) -> Dictionary:
	var local:=district(id)
	if local==null:return {}
	var ready:=local.stock(islands[id])
	var available:=free_bins(c)
	for key in ready.keys():
		if not key in C.CROPS:continue
		ready[key]=mini(ready[key],available)
		available-=ready[key]
		if ready[key]==0:ready.erase(key)
	return ready

func transfer_stock(c,code:="",count:=0,automatic:=false) -> Dictionary:
	if not trip.get("at_sea",false) or trip.phase!="island":return C.fail("请等船靠岸")
	var site:=district(trip.target)
	if site==null or (automatic and not site.port()):return C.fail("分岛仓尚未启用。")
	if remaining()<=0:return C.fail("船舱已满")
	var dest:Dictionary=islands[trip.target]
	var loaded:={}
	var keys:Array=[code] if code!="" else site.stock(dest).keys()
	if code=="" and (not automatic or trip.get("priority","crops")=="crops"):
		keys.sort_custom(func(a,b):return a in C.CROPS and not b in C.CROPS)
	var count_left:=count if count>0 else remaining()
	for item:String in keys:
		if count_left<=0 or remaining()<=0:break
		var taken:=0
		if item in C.CROPS:
			taken=_embark(site.farm,item,mini(free_bins(c),count_left))
		elif site.port() and item in dest.warehouse:
			taken=load_items(item,mini(int(dest.warehouse[item]),count_left))
			dest.warehouse[item]-=taken
			if dest.warehouse[item]<=0:dest.warehouse.erase(item)
		if taken<=0:continue
		loaded[item]=taken
		count_left-=taken
	if loaded.is_empty():
		if free_bins(c)==0 and site.farm.count()>0:return C.fail("本岛粮仓已满，收成先留在这里。")
		return C.fail("没有可以装船的物资")
	site.revision+=1
	var msg:="已装船　"+C.pretty(loaded)
	if automatic:return {"ok":true,"message":msg,"cargo":loaded}
	return c.done("gather",msg,{"cargo":loaded})

func ship_limit(id:String) -> int:
	var extra:=4 if id in islands and islands[id].deed and islands[id].shape==0 else 0
	return 24+extra+(6 if "locker" in fittings else 0)

func freight_limit(t,id:String) -> int:
	return ship_limit(id)+4*int(t.amenity("quay_crane"))+4*int("regions" in t.tasks.council.stamps)

func delivery_rations(t) -> int:
	return 1 if t.amenity("island_light") else 2

func schedule(c,id:String,student:String,threshold:=1,priority:="crops",period:=2) -> Dictionary:
	return service.schedule(c,id,student,threshold,priority,period)

func local_dawn(c) -> void:
	for dest:Dictionary in islands.values():
		if not dest.deed:continue
		var site:=district(dest.id)
		site.dawn(c)
		if not site.port():continue
		var store:Dictionary=dest.warehouse
		var target:String=dest.stock
		var amount:=int(dest["yield"])*(2 if dest.get("local",false) else 1)
		if dest.shape==4:amount+=2
		if "outpost" in c.tasks.council.stamps:amount+=1
		store[target]=mini(120,int(store.get(target,0))+amount)

func local_dusk(c) -> void:
	for camp:Colony in camps.values():camp.dusk(c)

func local_midnight(c) -> void:
	for camp:Colony in camps.values():camp.farm.midnight(c)
