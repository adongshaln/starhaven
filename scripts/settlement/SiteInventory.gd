extends RefCounted

## Index the same live or stored objects used by the survey board. A stack
## is a browsing aid only. Each item keeps its own address and investment.
const B=preload("res://scripts/settlement/SiteBoard.gd")
const F=preload("res://scripts/settlement/Fields.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Soil=preload("res://scripts/settlement/SoilLedger.gd")
const TYPES:=["设施","农田","铺装","装饰","果树"]

static func section(id:String,kind:String) -> int:
	if kind in ["soil","meadow"]:return 1
	if kind=="tile":return 2
	if kind in C.TREES:return 4
	if id in ["altar","bridge"] or id in C.PROJECTS or kind in C.STATIONS or kind in C.BLOCKS:return 0
	return 3

static func label(site:Dictionary) -> String:
	if site.get("earth",false):return "露地田畦"
	return C.name_of(site.kind)

static func picture(site:Dictionary) -> String:
	if site.get("earth",false):return "field_dry"
	if site.kind=="tile":return "tile0"
	return site.kind

static func _order(left:Dictionary,right:Dictionary) -> bool:
	if left.zone!=right.zone:return left.zone==B.HOME
	if left.sort!=right.sort:return left.sort<right.sort
	return left.key.naturalnocasecmp_to(right.key)<0

static func catalog(t,storage:bool) -> Dictionary:
	var shelf:Dictionary=t.layout.stored if storage else t.layout.pieces
	var crops:Dictionary=t.stored_fields if storage else t.farm.plots
	var index:={}
	var sections:=[[],[],[],[],[]]
	var counts:=[0,0,0,0,0]
	for id:String in shelf:
		var p:Dictionary=shelf[id]
		var kind:String=p.kind
		var cat:=section(id,kind)
		var district:=""
		var bucket:=kind
		var name:=label(p)
		var zone:String=p.zone
		var heading:="河湾" if zone==B.HOME else "北原"
		var rank:=0
		if cat==0:
			bucket=id
			rank=2 if id=="altar" else 1 if id in C.PROJECTS else 0
		elif cat==1:
			district=crops.get(id,{}).get("group",Soil.region(p))
			if district=="" or district=="n-1":district="loan"
			bucket=district
			name=F.region_name(district)
			if district=="garden":rank=-1
		elif zone==B.NORTH:
			var lot:=B.at_lot(B.bounds(p).get_center())
			if lot>=0:
				bucket+="/"+str(lot)
				heading=B.lot_name(lot)
		var key:="%s/%d/%s"%[zone,cat,bucket]
		if not index.has(key):
			var stack:={"key":key,"zone":zone,"group":district,"name":name,"area":heading,"ids":[],"sort":rank,
				"section":cat,"icon":picture(p),"native":0,"raised":0,"closed":0,"empty":[],"ordered":[],"growing":[]}
			index[key]=stack
			sections[cat].append(stack)
		var item:Dictionary=index[key]
		item.ids.append(id)
		counts[cat]+=1
		if cat==1:
			if kind=="meadow":item.closed+=1
			elif p.get("earth",false):item.native+=1
			else:item.raised+=1
			if item.native:item.icon="ui_cropland"
			elif item.raised:item.icon="soil"
			if storage or id=="loan":continue
			var crop:Dictionary=crops.get(id,{})
			if crop.get("crop","")=="":
				if t.removal_issue(id)=="":item.empty.append(id)
			elif id in t.pending_retire:item.ordered.append(id)
			else:item.growing.append(id)
	for group:Array in sections:
		group.sort_custom(_order)
		for item:Dictionary in group:
			if item.section==1:
				item.ids.sort_custom(func(a,b):
					var x:int=crops.get(a,{}).get("index",0)
					var y:int=crops.get(b,{}).get("index",0)
					return x<y if x!=y else str(a)<str(b))
			elif item.ids.size()>1:
				item.ids.sort_custom(func(a,b):
					var p:Dictionary=shelf[a]
					var q:Dictionary=shelf[b]
					return p.y<q.y if p.y!=q.y else p.x<q.x)
	return {"sections":sections,"counts":counts,"items":index}

static func plan(t,ids:Array,returning:bool) -> Dictionary:
	var shelf:Dictionary=t.layout.stored if returning else t.layout.pieces
	var placements:={}
	var pack:=[]
	var area:=0
	var seen:={}
	if ids.is_empty():return C.fail("这里没有可整理的物件。")
	for id:String in ids:
		if id in seen:return C.fail("同一物件只需选一次。")
		seen[id]=true
		if id=="altar":return C.fail("祭坛是固定的镇心。")
		if id not in shelf:return C.fail("位置发生变化，请重新选择。")
		var site:Dictionary=shelf[id]
		area+=B.bounds(site).get_area()
		if returning:placements[id]=site.duplicate()
		else:pack.append(id)
	var q:Dictionary=t.plan_edit(placements,pack)
	q.moves=placements
	q.pack=pack
	q.meters=area*.25
	return q

static func restore_or_store(t,ids:Array,returning:bool,prior:Dictionary={}) -> Dictionary:
	var q:=plan(t,ids,returning)
	if not q.ok:return C.fail(q.message)
	if prior and (q.original!=prior.get("original") or q.charge!=prior.get("charge") or q.loam!=prior.get("loam")):
		return {"ok":false,"message":"现场有变化，请重新核对。","changed":true}
	return t.renovate(q.moves,q.pack)
