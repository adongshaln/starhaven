extends RefCounted
## A perennial is a single living plant, owned by a site ID. Its frame may
## move or be stored. Fruit and age never move onto a replacement site.
const C=preload("res://scripts/settlement/Charter.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const F=preload("res://scripts/settlement/Fields.gd")
const RANGE:=6.
const STAGES:={"scion":"幼苗","young":"幼树","winter":"休眠","leaf":"养树","flower":"花期","green":"青果","ripe":"可采摘"}
const DRIP:={"bronze":1,"wood":1,"cost":20}
var trees:Dictionary={}
var records:Dictionary={}
var last_dawn:=0
var last_dusk:=0
var last_midnight:=0
var rev:=0

static func fresh(crop:String,date:int) -> Dictionary:
	return {"crop":crop,"placed":date,"age":0,"growth":0,"fertile":false,"pollinated":false,
		"ripe":0,"grade":0,"wet":false,"source":"","eligible":false,"drip":0,
		"last":0,"picked":0,"batches":0,"matured":0,"trained":0}

static func region(data:Dictionary) -> String:
	return "garden" if data.zone==B.HOME else "n"+str(B.at_lot(B.bounds(data).get_center()))

static func unlock_issue(t,crop:String) -> String:
	if not crop in C.FRUIT:return "没有这种树苗。"
	if not t.achieved("well"):return "先修好引水井，苗圃就会送来第一批果苗。"
	if crop=="apple" and not t.achieved("barn"):return "先建谷仓，留好秋果的仓位。"
	if crop=="mandarin" and not t.sea.trips:return "第一次出航归来后，海岛苗圃会提供蜜橘。"
	return ""

static func phase(p:Dictionary,date:int) -> String:
	if p.ripe>0:return "ripe"
	var spec:Dictionary=C.FRUIT[p.crop]
	var s:=C.season(date)
	if s==3 and p.crop!="mandarin":return "winter"
	if p.age<spec.nursery:return "scion" if p.age<2 else "young"
	if s!=spec.season:return "leaf"
	return "flower" if p.growth<1 else "green"

static func needs(p:Dictionary,date:int) -> bool:
	return phase(p,date) in ["scion","young","flower","green"]

static func remaining(p:Dictionary,date:int) -> int:
	var data:Dictionary=C.FRUIT[p.crop]
	if p.ripe:return 0
	return maxi(0,int(data.nursery)-int(p.age))+int(data.days)-int(p.growth)

static func orchard_size(t,crop:="") -> int:
	var count:=0
	for id in t.orchard.trees:
		if id not in t.layout.pieces:continue
		if crop=="" or t.orchard.trees[id].crop==crop:count+=1
	return count

func active(t,group:="") -> Array:
	var ids:=[]
	for id:String in trees:
		if id not in t.layout.pieces:continue
		if group!="" and region(t.layout.pieces[id])!=group:continue
		ids.append(id)
	return ids

func groups(t) -> Array:
	var list:=[]
	for id:String in active(t):
		var group:=region(t.layout.pieces[id])
		if not group in list:list.append(group)
	return list

func stats(t,group:="") -> Dictionary:
	var summary:={"count":0,"ripe":0,"fruit":0,"dry":0,"blooms":0,"drip":0,"wet":0,"sleep":0,"active":0}
	for id in active(t,group):
		var p:Dictionary=trees[id]
		summary.count+=1
		if p.drip>0:summary.drip+=1
		if p.ripe>0:
			summary.ripe+=1
			summary.fruit+=p.ripe
		elif needs(p,t.day):
			summary.active+=1
			if phase(p,t.day)=="flower":summary.blooms+=1
			if p.wet:summary.wet+=1
			else:summary.dry+=1
		else:summary.sleep+=1
	return summary

func neighbors(t,id:String,flower_only:=false) -> Array:
	var nearby:=[]
	if id not in trees or id not in t.layout.pieces:return nearby
	var current:Dictionary=t.layout.pieces[id]
	var base:=B.position(current)
	for key:String in trees:
		if key==id or key not in t.layout.pieces:continue
		if trees[key].crop!=trees[id].crop:continue
		var location:Dictionary=t.layout.pieces[key]
		if location.zone!=current.zone or B.position(location).distance_squared_to(base)>RANGE*RANGE+.0001:continue
		if flower_only and phase(trees[key],t.day)!="flower":continue
		nearby.append(key)
	return nearby

func place(t,data:Dictionary) -> Dictionary:
	if t.eligible_teacher()!="":return C.fail(t.eligible_teacher())
	if not data.get("kind") in C.TREES:return C.fail("请选择一株果苗。")
	var crop:String=C.TREES[data.kind]
	var why:=unlock_issue(t,crop)
	if why!="":return C.fail(why)
	var valid:Dictionary=t.preview("",data)
	if not valid.ok:return C.fail(valid.message)
	var price:={"cost":C.FRUIT[crop].cost}
	if t.missing(price)!="":return C.fail(t.missing(price))
	t.pay(price)
	var id:String=t.layout.uid()
	t.investments[id]=price
	t.layout.set_piece(id,data)
	var p:=fresh(crop,t.day)
	if t.weather=="rainy" and t.minute>=360. and t.minute<1080. and needs(p,t.day):
		water(p,"rain")
	trees[id]=p
	rev+=1
	return t.done("decorate","栽下"+C.name_of(data.kind)+"，树龄和收成会跨年保留。",{"target":id})

func remove_tree(id:String,store:bool) -> void:
	if id not in trees:return
	if store:
		var p:Dictionary=trees[id]
		p.wet=false
		p.source=""
		p.eligible=false
	else:trees.erase(id)
	rev+=1

static func water(p:Dictionary,source:String) -> void:
	p.wet=true
	p.source=source

func _usage(t) -> Dictionary:
	var use:={}
	for field:Dictionary in t.farm.plots.values():
		if not field.wet or field.get("watered_by","")!="spray":continue
		var key:String="garden" if field.group==F.GLASS else field.group
		use[key]=int(use.get(key,0))+1
	return use

func morning(t) -> void:
	if last_dawn>=t.day:return
	last_dawn=t.day
	if trees.is_empty():return
	# Annual beds and the greenhouse take their normal share first. On a
	# dry day a root valve never creates a second supply of canal water.
	var use:=_usage(t)
	var queue:=[]
	for id:String in active(t):
		var p:Dictionary=trees[id]
		if p.wet or not needs(p,t.day):continue
		if t.weather=="rainy":
			water(p,"rain")
			t.ledger.tree_rain+=1
		elif p.drip>0 and p.drip<=t.day:queue.append(id)
	queue.sort_custom(func(a,b):
		var wait_a:=remaining(trees[a],t.day)
		var wait_b:=remaining(trees[b],t.day)
		if wait_a!=wait_b:return wait_a<wait_b
		return a.naturalnocasecmp_to(b)<0)
	for id:String in queue:
		var group:=region(t.layout.pieces[id])
		if use.get(group,0)>=t.farm.network_capacity(t,group):continue
		use[group]=int(use.get(group,0))+1
		water(trees[id],"drip")
		t.ledger.drip+=1
	rev+=1

func dusk(t) -> void:
	if last_dusk>=t.day:return
	last_dusk=t.day
	if trees.is_empty():return
	var flowering:=[]
	var missed:=0
	for id:String in active(t):
		var p:Dictionary=trees[id]
		p.eligible=false
		if not needs(p,t.day):continue
		if t.weather=="rainy" and not p.wet:
			water(p,"rain")
			t.ledger.tree_rain+=1
		if not p.wet:missed+=1;continue
		p.eligible=true
		if phase(p,t.day)=="flower":flowering.append(id)
	# Compute the pollination set before advancing any plant in the batch.
	for id:String in flowering:
		var p:Dictionary=trees[id]
		if p.pollinated:continue
		for other:String in neighbors(t,id,true):
			if trees[other].eligible:p.pollinated=true;break
	t.ledger.tree_dry=missed
	if missed:t.issue("果园有 %d 株缺水，今晚暂停生长。"%missed)
	rev+=1

func midnight(t) -> void:
	if last_midnight>=t.day:return
	last_midnight=t.day
	var next:=C.season(t.day+1)
	for id:String in trees:
		var p:Dictionary=trees[id]
		var data:Dictionary=C.FRUIT[p.crop]
		if p.eligible and id in t.layout.pieces and not p.ripe:
			if p.age<data.nursery:
				p.age+=1
				if p.age>=data.nursery:p.matured=t.day+1
			elif C.season(t.day)==data.season:
				p.growth+=1
				if p.growth>=data.days:
					p.ripe=int(data["yield"])+int(p.trained>0)
					p.grade=int(p.fertile)+int(p.pollinated)
		if next!=data.season and not p.ripe:
			p.growth=0
			p.pollinated=false
		p.eligible=false
		p.wet=false
		p.source=""
	if not trees.is_empty():rev+=1

func save() -> Dictionary:
	return {"trees":trees.duplicate(true),"records":records.duplicate(true),
		"dawn":last_dawn,"dusk":last_dusk,"midnight":last_midnight}

func restore(t,data:Dictionary) -> void:
	trees.clear()
	var saved:=C.copy_data(data.get("trees"),{}) as Dictionary
	for sites:Dictionary in [t.layout.pieces,t.layout.stored]:
		for id:String in sites:
			var kind:String=sites[id].kind
			if not kind in C.TREES:continue
			var crop:String=C.TREES[kind]
			var spec:Dictionary=C.FRUIT[crop]
			var p:=fresh(crop,t.day)
			var old:Dictionary=C.copy_data(saved.get(id),{})
			if str(old.get("crop",""))==crop:
				for key:String in p:
					if p[key] is int:p[key]=C.clean_int(old.get(key),p[key])
					if p[key] is bool and old.get(key) is bool:p[key]=old.get(key)
				p.source=str(old.get("source","")).left(64)
				p.age=mini(spec.nursery,p.age)
				p.ripe=mini(spec["yield"]+1,p.ripe)
				p.growth=mini(spec.days if p.ripe else spec.days-1,p.growth)
				p.grade=mini(p.grade,2)
				p.eligible=p.eligible and p.wet and id in t.layout.pieces
			trees[id]=p
	records.clear()
	var history:Dictionary=C.copy_data(data.get("records"),{})
	for crop:String in C.FRUIT:
		if history.get(crop) is Dictionary:
			var log:=record(crop)
			for k in log:log[k]=C.clean_int(history[crop].get(k))
	last_dawn=C.clean_int(data.get("dawn"),0,t.day)
	last_dusk=C.clean_int(data.get("dusk"),0,t.day)
	last_midnight=C.clean_int(data.get("midnight"),0,t.day)
	rev+=1

func record(crop:String) -> Dictionary:
	if not crop in records:records[crop]={"first":0,"total":0,"fine":0,"perfect":0}
	return records[crop]

## Try a strip beside a field or an unpaved patch in town. The suggestion is
## only a cursor position. The planner validates every cell on every change.
func suggest(t,crop:String,preferred:String,near:Vector3,group:="") -> Dictionary:
	if crop not in C.FRUIT:return {}
	var kind:String=C.FRUIT[crop].tree
	var adjacent:=[]
	for id in active(t,group):
		if trees[id].crop!=crop:continue
		var current:Dictionary=t.layout.pieces[id]
		if current.zone!=preferred:continue
		for offset:Vector2i in [Vector2i(5,0),Vector2i(-5,0),Vector2i(0,5),Vector2i(0,-5),Vector2i(6,0),Vector2i(-6,0)]:
			adjacent.append(B.make(kind,current.zone,B.bounds(current).position+offset))
	for site:Dictionary in adjacent:
		if t.preview("",site).ok:return site
	var counts:=[]
	for lot:int in t.layout.clearings:
		var point:=B.world(B.lot_origin(lot)+Vector2i(18,36))
		var distance:=near.distance_squared_to(point)
		counts.append([lot,-1. if group=="n"+str(lot) else distance])
	counts.sort_custom(func(a,b):return a[1]<b[1])
	var zones:=[preferred,B.HOME if preferred==B.NORTH else B.NORTH]
	for zone in zones:
		if zone==B.NORTH:
			for row:Array in counts:
				for y in [35,41]:
					for i in 6:
						var site:=B.make(kind,zone,B.lot_origin(row[0])+Vector2i(4+5*i,y))
						if t.preview("",site).ok:return site
		else:
			var candidates:=[]
			for y in range(B.HOUSE.position.y,B.HOUSE.end.y-4,2):
				for x in range(B.HOUSE.position.x,14,2):
					var cell:=Vector2i(x,y)
					if t.layout.item_at(zone,cell)!="" or t.layout.item_at(zone,cell+Vector2i(2,2))!="":continue
					var score:=near.distance_squared_to(B.world(cell+Vector2i(2,2)))
					candidates.append([score,cell])
			candidates.sort_custom(func(a,b):return a[0]<b[0])
			for row in candidates:
				var site:=B.make(kind,zone,row[1])
				if t.preview("",site).ok:return site
	# In a crowded town the user may want to inspect a site before clearing.
	return B.make(kind,preferred,B.cell(near)-Vector2i(2,2))

static func status(p:Dictionary,day:int) -> String:
	var stage:=phase(p,day)
	var spec:Dictionary=C.FRUIT[p.crop]
	if stage=="ripe":return "可采摘　%s ×%d"%[C.GRADES[p.grade],p.ripe]
	if stage=="winter":return "冬眠中　·　春季恢复"
	if stage=="leaf":return "养树期　·　等待"+C.SEASONS[spec.season]+"季"
	var text:="已浇水" if p.wet else "待浇水"
	if stage in ["scion","young"]:return "%s　%d / %d 天　·　%s"%[STAGES[stage],p.age,spec.nursery,text]
	return "%s　%d / %d 天　·　%s"%[STAGES[stage],p.growth,spec.days,text]

static func next_pick(p:Dictionary,date:int,closed:=false) -> int:
	# Rehearse drip/hand watering every day. This intentionally yields the
	# earliest possible date, not a guarantee for an unstaffed plot.
	if p.ripe:return date
	var data:Dictionary=C.FRUIT[p.crop]
	var age:int=p.age
	var days:int=p.growth
	for d in range(date,date+113):
		if C.season(d)==3 and p.crop!="mandarin":continue
		if d==date and closed and not p.eligible:continue
		if age<data.nursery:age+=1
		elif C.season(d)==data.season:
			days+=1
			if days>=data.days:return d+1
		if C.season(d+1)!=data.season:days=0
	return 0
