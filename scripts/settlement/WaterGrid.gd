extends RefCounted
## Physical takeoffs are anchored to the parcel. Removing one of the served
## beds never teleports the machine to the centre of those that remain.
const Soil=preload("res://scripts/settlement/SoilLedger.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const GARDEN:="garden"
const GLASS:="glass"
const TYPES:=["spray4","spray8","spray16"]
const RANK:={"spray4":2,"spray8":3,"spray16":4}

static func slots(group:String,job:String,vertical:bool) -> Array:
	if group==GLASS:return [Vector2i.ZERO] if job=="spray4" else []
	if group==GARDEN and job!="spray4":return []
	if not B.local_group(group) and not group.begins_with("n"):return []
	if job=="spray8":return [Vector2i.ZERO,Vector2i(2,0) if vertical else Vector2i(0,2)]
	if job=="spray16":return [Vector2i.ZERO]
	var d:=1 if group==GARDEN else 2
	return [Vector2i.ZERO,Vector2i(d,0),Vector2i(0,d),Vector2i(d,d)]

static func width(group:String) -> int:
	return 3 if group==GARDEN else (2 if group==GLASS else 4)

static func rect(u:Dictionary) -> Rect2i:
	var dims:=Vector2i(2,2)
	if u.type=="spray16":dims=Vector2i(4,4)
	elif u.type=="spray8":dims=Vector2i(2,4) if u.get("vertical",false) else Vector2i(4,2)
	return Rect2i(Vector2i(u.x,u.y),dims)

static func unit(group:String,kind:String,where:Vector2i,vertical:bool,start:int) -> Dictionary:
	return {"group":group,"type":kind,"x":where.x,"y":where.y,"start":start,"on":true,"stored":false,
		"vertical":vertical if kind=="spray8" else false,"priority":false}

static func center(u:Dictionary) -> Vector3:
	if u.group==GLASS:return Vector3.ZERO
	var box:=rect(u)
	var origin:=Soil.slot_center(u.group,0)
	var delta:=Vector2(box.position)+Vector2(box.size-Vector2i.ONE)*.5
	var distance:=3. if B.local_group(u.group) else 3.5
	return origin+Vector3(delta.x,0,delta.y)*distance

static func covers(u:Dictionary,index:int) -> bool:
	var columns:=width(u.group)
	return rect(u).has_point(Vector2i(index%columns,floori(index/float(columns))))

static func serves(b:B,u:Dictionary,field:Dictionary,id:String) -> bool:
	if u.get("stored",false) or u.group!=field.group or field.locked:return false
	if u.group==GLASS:return covers(u,field.index)
	if not b.pieces.has(id):return false
	return reaches(u,b.pieces[id])

static func reaches(u:Dictionary,frame:Dictionary) -> bool:
	if frame.kind!="soil" or Soil.region(frame)!=u.group:return false
	var delta:=B.position(frame)-center(u)
	var step:=3. if B.local_group(u.group) else 3.5
	var half:=Vector2(rect(u).size)*step*.5
	# The frame must fit, not just its centre. A little slack on the earthen rim.
	var size:=Vector2(B.bounds(frame).size)*.25
	# A four-strip natural plot can centre its even width on either
	# neighbouring half-cell of a nozzle. Raised edges have less tolerance.
	var rim:=.251 if frame.get("earth",false) else .18
	return absf(delta.x)+size.x<=half.x+rim and absf(delta.z)+size.y<=half.y+rim

static func inlet_issue(b:B,u:Dictionary) -> String:
	if u.group==GLASS:return "" if b.pieces.has("glasshouse") and b.pieces.glasshouse.kind=="glasshouse" else "温室已收纳"
	var zone:=B.HOME if B.local_group(u.group) else B.NORTH
	var p:=B.cell(center(u))
	if not b.open_zone(zone,p):return "接口还没有开垦"
	var other:=b.item_at(zone,p)
	if other!="" and b.pieces[other].kind!="tile":
		var site:Dictionary=b.pieces[other]
		if not (site.kind=="soil" and site.get("earth",false) and Soil.region(site)==u.group):
			return "接口已被"+C.name_of(site.kind)+"占用"
	for row:Array in b.access(zone).yards.values():
		if p in row:return "接口挡住门前空地"
	return ""

## Compare the actual projected edge of every new bed to the four
## ordinary takeoffs. No source, equipment, priority or water is promised.
static func trial_sprayers(b:B,placement:Dictionary) -> Dictionary:
	var result:={"usable":false,"sites":[],"ports":[],"covered":[],"blocked":0}
	if not placement.get("survey_ok",false) or not placement.get("bed",{}).get("ok",false):return result
	var group:String=placement.bed.group
	var beds:Array=placement.sites.values() if placement.has("sites") else [placement.site]
	result.sites=beds
	result.usable=true
	for slot:Vector2i in slots(group,"spray4",false):
		var nozzle:=unit(group,"spray4",slot,false,0)
		var tap:=center(nozzle)
		var blocked:=inlet_issue(b,nozzle)!=""
		var brings:=[]
		for i in beds.size():
			var site:Dictionary=beds[i]
			if B.bounds(site).has_point(B.cell(tap)) and not site.get("earth",false):blocked=true
			if reaches(nozzle,site):brings.append(i)
		if brings.is_empty():continue
		if blocked:
			result.blocked+=1
			continue
		for i in brings:
			if i not in result.covered:result.covered.append(i)
		result.ports.append(tap)
	return result

static func physical_key(u:Dictionary) -> String:
	return u.group+"/"+str(rect(u).get_center())

static func issue(t,u:Dictionary) -> String:
	if u.get("stored",false):return "设备已收纳"
	if not u.get("on",true):return "阀门已关闭"
	if not t.active("well"):return "引水井未运行"
	if u.group==GLASS and not t.active("glasshouse"):return "温室未运行"
	if not t.farm.beds(t,u.group):return "支渠未通水"
	return inlet_issue(t.layout,u)

static func reserved(t,data:Dictionary) -> String:
	if data.kind=="tile":return ""
	var devices:Array=t.farm.sprinklers.duplicate()
	for order:Dictionary in t.staff.orders.values():
		if order.get("started",false) and order.job in TYPES:devices.append_array(order.get("units",[]))
	if devices.is_empty():return ""
	var box:=B.bounds(data)
	var landing:Array=B.apron(data) if B.has_door(data.kind) else []
	for u:Dictionary in devices:
		if u.get("stored",false) or u.group==GLASS:continue
		if data.zone!=(B.HOME if B.local_group(u.group) else B.NORTH):continue
		var tap:=B.cell(center(u))
		if data.kind=="soil" and data.get("earth",false) and Soil.region(data)==u.group:continue
		if box.has_point(tap) or tap in landing:return "这里有"+C.name_of(u.type)+"接口，请先移装或收纳。"
	return ""

## Read-only projection of Fields.close_fields / midnight. A trial can
## finish before the day closes or stay wet through the following morning.
## Future jobs and changes to the irrigation layout are never assumed.
static func dawn(t,p:Dictionary,date:int) -> Dictionary:
	var today:=int(t.day)
	var next:=date==today+1
	var outdoor:bool=p.group!=GLASS
	var water:=""
	var minutes:=1440.-float(t.minute)
	var growth:=0
	var ripe:bool=p.ready
	if date==today and p.wet:water="已浇"
	elif next and p.prewater:water="预浇"
	elif next and p.wet and p.trial>minutes+.0001:water="留水"
	elif outdoor and t.forecast(date)=="rainy":water="晨雨"
	if p.crop!="" and not ripe:
		if p.trial>=0:
			ripe=p.wet and p.trial<=minutes+360.+.0001 if date>today else p.wet and p.trial<=maxf(0.,360.-float(t.minute))+.0001
		elif date>today:
			var will_grow:bool=p.eligible if t.minute>=1080. else ((p.wet or (outdoor and t.weather=="rainy")) and (outdoor or t.active("glasshouse")))
			growth=int(will_grow)
			ripe=int(p.age)+growth>=int(p.days)
	return {"water":water,"ripe":ripe,"growth":growth,"needs":water=="" and not ripe and p.crop!="" and not p.locked}

static func _key(field:String,plot:Dictionary,boost:bool,projection:Dictionary) -> Array:
	var left:=int(plot.days)-int(plot.age)-int(projection.get("growth",0))
	if projection.get("ripe",plot.ready):left=1200
	elif plot.crop=="":left=1800
	return [0 if boost else 1,left,field]

static func _by_need(a:Array,b:Array) -> bool:
	if a[0]!=b[0]:return a[0]<b[0]
	if a[1]!=b[1]:return a[1]<b[1]
	return a[2]<b[2]

## The dry design, the next morning forecast, and a real morning all share one
## allocator. Filter by requested group *after* assigning the common well.
static func distribute(t,units:Array,date:int,mode:="dry") -> Dictionary:
	var farm=t.farm
	var next:={}
	var links:={}
	var ranks:={}
	var counts:={}
	var owner:={}
	var ready:={}
	var causes:={}
	var occupied:={}
	var available:={}
	var assigned:=[]
	var wet:=[]
	var skipped:=[]
	var overlap:=[]
	var load_by_group:={}
	var by_group:={}
	for index in units.size():
		var u:Dictionary=units[index]
		if u.get("stored",false):continue
		var group:String=u.group
		if not by_group.has(group):by_group[group]=farm.members(group)
		var problem:=issue(t,u)
		if problem=="":problem="尚未到启用日" if date<int(u.start) else ""
		if problem!="":
			causes[index]=problem
			continue
		var pool:=GARDEN if group==GLASS or B.local_group(group) else group
		var boosts:bool=u.get("priority",false)
		available[pool]=farm.network_capacity(t,group)
		for id:String in by_group[group]:
			var p:Dictionary=farm.plots[id]
			if not serves(t.layout,u,p,id):continue
			if not id in links:
				links[id]=pool
				owner[id]=index
				counts[id]=0
				if mode=="forecast":next[id]=dawn(t,p,date)
				ranks[id]=_key(id,p,boosts,next.get(id,{}))
			elif boosts and ranks[id][0]!=0:
				ranks[id][0]=0
				owner[id]=index
			counts[id]+=1
			if counts[id]==2:overlap.append(id)
	for id:String in links:
		var p:Dictionary=farm.plots[id]
		if (mode=="live" and p.wet) or (mode=="forecast" and next[id].water!=""):
			wet.append(id)
		else:
			ready[id]=ranks[id]
	var queue:=ready.values()
	queue.sort_custom(_by_need)
	for entry:Array in queue:
		var id:String=entry[2]
		var pool:String=links[id]
		if int(occupied.get(pool,0))>=int(available[pool]):
			skipped.append(id)
			continue
		assigned.append(id)
		occupied[pool]=int(occupied.get(pool,0))+1
		var g:String=farm.plots[id].group
		if not g in load_by_group:load_by_group[g]=[]
		load_by_group[g].append(id)
	return {"ids":assigned,"groups":load_by_group,"linked":links.keys(),"usage":occupied,"available":available,
		"overlap":overlap,"wet":wet,"quota":skipped,"reason":causes,"origin":owner}

static func handle_replacements(original:Array,consumed:Array,stowed:Array,added:Array) -> Array:
	var next:=[]
	var used:={}
	var keep:={}
	for u:Dictionary in consumed:used[physical_key(u)]=u.type
	for u:Dictionary in stowed:keep[physical_key(u)]=u.type
	for row:Dictionary in original:
		if row.get("stored",false):
			next.append(row)
			continue
		var key:=physical_key(row)
		if used.get(key,"")==row.type:continue
		if keep.get(key,"")==row.type:
			var carry:=row.duplicate()
			carry.stored=true
			carry.on=false
			next.append(carry)
		else:next.append(row)
	next.append_array(added)
	return next

static func difference(t,original:Array,simulated:Array,group:String,date:int) -> Dictionary:
	var before:=distribute(t,original,date,"dry")
	var after:=distribute(t,simulated,date,"dry")
	var actual:=distribute(t,simulated,date,"forecast")
	var prior:=distribute(t,original,date,"forecast")
	var gain:=[]
	var lost:=[]
	var by_hand:=[]
	var saved:=[]
	var amount:=0
	var manual_before:=0
	for id in after.ids:
		if id not in before.ids:gain.append(id)
	for id in before.ids:
		if id not in after.ids:lost.append(id)
	var rain:bool=t.forecast(date)=="rainy" and group!=GLASS
	for id in t.farm.members(group):
		var p:Dictionary=t.farm.plots[id]
		if not dawn(t,p,date).needs:continue
		amount+=1
		if id not in prior.ids:manual_before+=1
		if id not in actual.ids:by_hand.append(id)
		if id not in prior.ids and id in actual.ids:saved.append(id)
	return {"dry":after,"actual":actual,"affected":gain,"lost":lost,"by_hand":by_hand,"free":saved,"rain":rain,
		"need":amount,"shifts":maxi(0,ceili(float(manual_before)/4.)-ceili(float(by_hand.size())/4.))}
