extends RefCounted

## A continuous field is a placement plan, not a second farming simulation.
## Each strip remains an ordinary plot with an address, soil, irrigation and
## work orders. Only bare-ground plots get the earth flag. Frames never do.
const C=preload("res://scripts/settlement/Charter.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const Soil=preload("res://scripts/settlement/SoilLedger.gd")
const Edit=preload("res://scripts/settlement/Renovation.gd")
const LIMIT:=4
const EARTH:="earth"
const MIXED:="mixed"
const FRAMES:="frames"

static func draft(zone:String,at:Vector2i,cols:=2,rows:=2,turn:=0) -> Dictionary:
	var site:=B.make("cropland",zone,at,turn)
	site.cols=cols
	site.rows=rows
	return site

## Both endpoints include their half-metre cell. The fixed corner stays
## under the initial press in all four drag directions, even after rotating.
static func enclose(zone:String,anchor:Vector2i,tip:Vector2i,turn:int) -> Dictionary:
	var unit:=B.shape("soil",turn)
	var travel:=(tip-anchor).abs()+Vector2i.ONE
	var across:=clampi(ceili(travel.x/float(unit.x)),1,LIMIT)
	var down:=clampi(ceili(travel.y/float(unit.y)),1,LIMIT)
	var where:=anchor
	if tip.x<anchor.x:where.x+=1-across*unit.x
	if tip.y<anchor.y:where.y+=1-down*unit.y
	return draft(zone,where,down if turn%2 else across,across if turn%2 else down,turn)

## Align the 4 × 4 field with the existing northern manifold, allowing
## either orientation. Access and coverage use physical cells in both modes.
static func north_origin(lot:int,turn:int) -> Vector2i:
	return B.lot_origin(lot)+Vector2i(18,18)-B.shape("soil",turn)*2

static func north_site(lot:int,i:int,turn:int,dense:bool) -> Dictionary:
	var at:=B.field_loc(lot,i)
	if dense:
		at=north_origin(lot,turn)+Vector2i(i%4,floori(i/4.))*B.shape("soil",turn)
	var site:=B.make("soil",B.NORTH,at,turn)
	site.earth=true
	return site

static func invoice(total:int,frames:int) -> Dictionary:
	var price:={}
	var native:=total-frames
	if native>0:price.wood=ceili(native/4.)
	if frames>0:price.loam=frames*C.FRAME_LOAM
	return price

## A mixed layout needs the live board. No count or price supplied by a
## caller is trusted. An edge touching one road cell requires a whole frame.
static func survey_layers(b:B,data:Dictionary) -> Dictionary:
	var specs:=split(data)
	var mode:String=data.get("method",EARTH)
	var frames:=0
	var pattern:=""
	for site:Dictionary in specs:
		var frame:=mode==FRAMES or (mode==MIXED and not b.bare(site))
		if frame:
			site.erase("earth")
			frames+=1
		pattern+="F" if frame else "E"
	return {"specs":specs,"frames":frames,"native":specs.size()-frames,"pattern":pattern,"price":invoice(specs.size(),frames)}

static func cost(data:Dictionary,b:B=null) -> Dictionary:
	if data.kind=="soil":return invoice(1,1)
	if data.get("method","")==MIXED:
		assert(b!=null,"Mixed plots require the board")
		return survey_layers(b,data).price
	var n:=clampi(int(data.get("cols",2)),1,LIMIT)*clampi(int(data.get("rows",2)),1,LIMIT)
	return invoice(n,n if data.get("method",EARTH)==FRAMES else 0)

static func valid(d:Dictionary) -> bool:
	if not d.has_all(["x","y","zone","turn","kind","rows","cols"]) or d.kind!="cropland" or d.zone not in [B.HOME,B.NORTH]:return false
	if d.get("method",EARTH) not in [EARTH,MIXED,FRAMES]:return false
	for flag in ["reuse","order_fill"]:
		if d.has(flag) and not d[flag] is bool:return false
	for key in ["x","y","turn","rows","cols"]:
		if typeof(d[key])!=TYPE_INT:return false
	return d.turn in [0,1,2,3] and d.cols>=1 and d.rows>=1 and d.cols<=LIMIT and d.rows<=LIMIT

static func split(data:Dictionary) -> Array:
	if not valid(data):return []
	var lots:=[]
	var block:=B.bounds(data)
	var dim:=B.shape("soil",data.turn)
	for y in range(block.position.y,block.end.y,dim.y):
		for x in range(block.position.x,block.end.x,dim.x):
			var bed:=B.make("soil",data.zone,Vector2i(x,y),data.turn)
			bed.earth=true
			lots.append(bed)
	return lots

static func stored_frames(t) -> Array:
	var ids:=[]
	for id:String in t.layout.stored:
		var piece:Dictionary=t.layout.stored[id]
		if piece.kind=="soil" and not piece.get("earth",false) and t.removal_issue(id)=="":ids.append(id)
	ids.sort()
	return ids

## Returned frames were paid for when made. New frames use complete
## bags only. Buying a shortfall is opt-in and settled with construction.
static func supplies(t,data:Dictionary,frames:int) -> Dictionary:
	var stock:=stored_frames(t) if frames>0 else []
	var count:=mini(stock.size(),frames) if data.get("reuse",false) else 0
	var needed:=(frames-count)*C.FRAME_LOAM
	var missing:=maxi(0,needed-int(t.items.loam))
	var packs:=ceili(float(missing)/C.FRAME_LOAM)
	var purchased:=packs if data.get("order_fill",false) else 0
	return {"available":stock.size(),"used":stock.slice(0,count),"need":needed,"short":packs,
		"packs":purchased,"cash":purchased*C.SOIL_PRICE,"loam":needed-purchased*C.FRAME_LOAM}

static func quote(t,data:Dictionary,check_routes:=true) -> Dictionary:
	if not valid(data):return C.fail("田区尺寸应为 1 至 4 行、1 至 4 列。")
	var area:=B.bounds(data)
	var layer:=survey_layers(t.layout,data)
	var specs:Array=layer.specs
	var supply:=supplies(t,data,layer.frames)
	var budget:Dictionary=layer.price.duplicate()
	if supply.loam>0:budget.loam=supply.loam
	else:budget.erase("loam")
	if supply.cash>0:budget.cost=supply.cash
	var region:=B.home_district(area.get_center()) if data.zone==B.HOME else Soil.region(data)
	if region in B.BANKS:
		for site:Dictionary in specs:site.bank=region
	var q:={"ok":false,"message":"","fee":0,"price":budget,"box":area,"count":area.get_area(),
		"bad":{},"repair":{},"grade":3,"rise":0,"step":0,"network":{},"version":t.layout.revision,
		"supply":supply,"frame_issue":0,"frames":layer.frames,"native":layer.native,"pattern":layer.pattern,"loam":budget.get("loam",0),
		"group":region,"plots":{},"sites":{},"total":specs.size(),"bed":{}}
	var error:=""
	if data.zone==B.NORTH:
		var lot:=B.at_lot(area.get_center())
		if lot<0 or B.at_lot(area.position)!=lot or B.at_lot(area.end-Vector2i.ONE)!=lot:error="整片大田须落在同一个已开垦田区。"
	var free:={}
	var board:=Edit._new_board(t.layout)
	board.reindex()
	var unused:Array=supply.used.duplicate()
	for site:Dictionary in specs:
		var item:String
		if not site.get("earth",false) and not unused.is_empty():
			item=unused.pop_front()
			board.stored.erase(item)
		else:item=board.uid()
		var hit:=board.can_place(item,site,false)
		if site.get("earth",false) and not hit.bad.is_empty():
			for reason:String in hit.bad.values():
				if reason.contains("需预制田框"):
					q.frame_issue+=1
					break
		q.bad.merge(hit.bad)
		q.grade=mini(q.grade,hit.grade)
		q.rise=maxi(q.rise,hit.rise)
		q.step=maxi(q.step,hit.step)
		if not hit.ok and hit.bad.is_empty() and error=="":error=hit.message
		var blocked:String=t._reserved_by(item,site)
		if not blocked.is_empty() and error=="":error=blocked
		var place:=Soil.inspect(t,item,site,{},free)
		if place.ok:
			if not free.has(place.group):free[place.group]={}
			free[place.group][place.index]=false
			q.plots[item]=place
			if q.bed.is_empty():q.bed=place
		elif error=="":error=place.message
		q.sites[item]=site
		board.pieces[item]=site
		if hit.ok:board.index_piece(item)
	if not q.bad.is_empty():error="%d 格不合格 · %s"%[q.bad.size(),q.bad.values()[0]]
	if error=="" and check_routes:
		var lanes:=board.routing("",{},data.zone)
		q.network=lanes
		error=lanes.message
	q.survey_ok=error==""
	if error=="":error=t.eligible_teacher()
	if error=="":error=t.missing(budget)
	q.ok=error==""
	q.message=error
	q.serial=board._next_id
	return q

static func plant(t,data:Dictionary) -> Dictionary:
	# Always quote again, even if a still-visible plan looked affordable.
	var offer:=quote(t,data)
	if not offer.ok:return C.fail(offer.message)
	t.pay(offer.price)
	for id:String in offer.sites:
		var site:Dictionary=offer.sites[id]
		if id in offer.supply.used:
			t.layout.stored.erase(id)
			t.rotation.relocate(id,offer.plots[id].group)
		Soil.enter(t,id,site,offer.plots[id])
		t.layout.pieces[id]=site
	t.layout._next_id=offer.serial
	t.layout.reindex()
	t.reconcile_loan()
	var words:="围好 %d 畦大田，已留出田埂入口。"%offer.total
	if offer.frames:
		words="铺好 %d 畦预制田框。"%offer.frames if offer.native==0 else "围好 %d 畦泥地，另铺 %d 畦预制田框。"%[offer.native,offer.frames]
	if offer.supply.used:words+="  用旧框 %d 个。"%offer.supply.used.size()
	if offer.supply.cash:words+="  补土 %d 点。"%offer.supply.cash
	return t.done("decorate",words,{"supply":offer.supply,"targets":offer.sites.keys(),"target":offer.sites.keys().front(),
		"native":offer.native,"frames":offer.frames,"price":offer.price,"group":offer.group})

## Recover the original plot arrangement without destroying crops, soil or
## irrigation. Separately placed or partly paved beds are not silently skipped.
static func retrofit(t,group:String,apply:=false) -> Dictionary:
	var err:String=t.eligible_teacher()
	if err!="":return C.fail(err)
	if group in ["loan","glass","coast"]:return C.fail("这里不适合拆框圈田。")
	var ids:Array=t.farm.members(group)
	var changes:=[]
	var blocked:=[]
	for id:String in ids:
		if id not in t.layout.pieces:return C.fail("有田框不在现场，请重新检查。")
		var site:Dictionary=t.layout.pieces[id]
		if site.kind!="soil" or not t.layout.bare(site):blocked.append(str(int(t.farm.plots[id].index)+1))
		elif t.staff.field_locked(id) or t.occupied_lane(site):return C.fail("同学或农机正在作业，请等收工。")
		elif not site.get("earth",false):changes.append(id)
	if not blocked.is_empty():return C.fail("第 "+"、".join(blocked)+" 畦缺少天然泥地，请先移开铺装或搬走田框。")
	if changes.is_empty():return C.fail("这里没有可改造的预制田框。")
	if ids.size()<2:return C.fail("至少需要两畦相邻的田。")
	var positions:={}
	for id:String in ids:positions[id]=t.layout.pieces[id]
	if not connected(positions):return C.fail("田框之间相距太远，请先把它们排在一起。")
	if not apply:return {"ok":true,"message":"","count":changes.size(),"total":ids.size(),"ids":changes}
	for id:String in changes:t.layout.pieces[id].earth=true
	t.layout.reindex()
	t.farm.rev+=1
	return t.done("renovate","拆下 %d 块旧田框，围成大田。作物和土壤都已保留。"%changes.size(),{"count":changes.size()})

static func ground_reason(b:B,site:Dictionary) -> String:
	if site.is_empty():return ""
	var box:=B.bounds(site)
	var found:={}
	var extras:=[]
	for y in range(box.position.y,box.end.y):
		for x in range(box.position.x,box.end.x):
			var issue:String=b.tilth_issue(site.zone,Vector2i(x,y))
			if issue=="":continue
			var tag:=""
			if issue.begins_with("石板铺装"):tag="石板铺装"
			elif issue.begins_with("地基已加固"):tag="地基已加固"
			elif issue=="水域" or issue=="基础伸入水域":tag="水域"
			elif issue=="软泥" or issue.begins_with("软泥"):tag="软泥承载不足"
			elif issue=="土地未开垦":tag="土地未开垦"
			elif issue=="界外":tag="界外"
			else:tag=issue.trim_suffix("，需预制田框")
			if not found.has(tag):
				found[tag]=true
				if tag not in ["石板铺装","地基已加固","水域","软泥承载不足","土地未开垦","界外"]:
					extras.append(tag)
	if found.is_empty():return ""
	var tags:=PackedStringArray()
	for key:String in ["石板铺装","地基已加固","水域","软泥承载不足","土地未开垦","界外"]:
		if found.has(key):tags.append(key)
	for key:String in extras:
		tags.append(key)
	return "、".join(tags)+"，保留预制框"

static func _bed_lock_reason(t,id:String,site:Dictionary) -> String:
	if site.get("kind","")!="soil":return "非标准田框"
	var box:=B.bounds(site)
	for y in range(box.position.y,box.end.y):
		for x in range(box.position.x,box.end.x):
			if t.layout.item_at(site.zone,Vector2i(x,y))!=id:return "地块占用已变化"
	for task:String in t.projects:
		var work:Dictionary=t.projects[task]
		var kind:String=str(work.get("kind",""))
		if kind=="base":
			var changes:Dictionary=work.get("changes",{})
			for y in range(box.position.y,box.end.y):
				for x in range(box.position.x,box.end.x):
					if t.layout.ground_key(site.zone,Vector2i(x,y)) in changes:
						return "地基正在加固中"
		elif kind=="building":
			var old_site:Dictionary=work.get("old",{})
			if not old_site.is_empty() and old_site.get("zone","")==site.zone and box.intersects(B.bounds(old_site)):
				return "已为在建工程保留"
	if t.staff.field_locked(id):return "同学正在作业，请等收工"
	if t.occupied_lane(site):return "农机正在通行，请等收工"
	return ""

static func _retrofit_stamp(t,group:String) -> Dictionary:
	var members:Array=t.farm.members(group)
	var sites:={}
	var grounds:={}
	var locks:={}
	var floors:={}
	for id:String in members:
		if t.layout.pieces.has(id):
			var site:Dictionary=t.layout.pieces[id]
			sites[id]=site.duplicate(true)
			grounds[id]=ground_reason(t.layout,site)
			locks[id]=_bed_lock_reason(t,id,site)
			var box:=B.bounds(site)
			var floor_map:Dictionary=t.layout._floors.get(site.zone,{})
			for y in range(box.position.y,box.end.y):
				for x in range(box.position.x,box.end.x):
					var cell:=Vector2i(x,y)
					if floor_map.has(cell):
						floors[t.layout.ground_key(site.zone,cell)]=t.layout.item_at(site.zone,cell,true)
		else:
			grounds[id]="田框不在现场"
			locks[id]="田框不在现场"
	var proj_keys:=[]
	for task:String in t.projects:
		var work:Dictionary=t.projects[task]
		var kind:String=str(work.get("kind",""))
		if kind in ["base","building"] or str(work.get("target",""))==group or (kind=="lot" and "n"+str(work.get("lot",-1))==group):
			proj_keys.append(task)
	proj_keys.sort()
	return {
		"group":group,
		"members":members,
		"sites":sites,
		"grounds":grounds,
		"locks":locks,
		"floors":floors,
		"projects":proj_keys,
	}

static func retrofit_plan(t,group:String) -> Dictionary:
	var err:String=t.eligible_teacher()
	var ids:Array=t.farm.members(group)
	var beds:=[]
	var ready:=[]
	var kept:=[]
	var busy:=[]
	var earth:=[]
	var reasons:={}
	var has_missing:=false
	for id:String in ids:
		var plot:Dictionary=t.farm.plots[id]
		var present:bool=t.layout.pieces.has(id)
		var site:Dictionary=t.layout.pieces.get(id,{})
		var is_earth:bool=present and bool(site.get("earth",false))
		var g_reason:=ground_reason(t.layout,site) if present else "田框不在现场"
		var l_reason:=_bed_lock_reason(t,id,site) if present else "田框不在现场"
		var status:=""
		var reason:=""
		if not present:
			status="missing"
			reason="田框不在现场"
			has_missing=true
		elif is_earth:
			status="earth"
			reason="已是泥地大田"
			earth.append(id)
		elif g_reason!="":
			status="kept"
			reason=g_reason
			kept.append(id)
		elif l_reason!="":
			status="busy"
			reason=l_reason
			busy.append(id)
		else:
			status="ready"
			reason=""
			ready.append(id)
		if reason!="":reasons[id]=reason
		beds.append({
			"id":id,
			"index":int(plot.index),
			"number":int(plot.index)+1,
			"status":status,
			"reason":reason,
			"earth":is_earth,
			"bare":present and g_reason=="",
			"crop":str(plot.get("crop","")),
		})
	var ok:=(err=="") and (group not in ["loan","glass","coast"]) and (not ready.is_empty())
	var msg:=""
	if err!="":msg=err
	elif group in ["loan","glass","coast"]:msg="这里不适合拆框圈田。"
	elif ids.is_empty():msg="这个田区还没有田畦。"
	elif ready.is_empty():
		if not busy.is_empty():msg=str(reasons[busy[0]])
		elif not kept.is_empty():msg="该区暂无天然泥地预制框（%s）。"%reasons[kept[0]]
		elif has_missing:msg="田框不在现场，请重新检查。"
		else:msg="这里没有可改造的预制田框。"
	return {
		"ok":ok,
		"message":msg,
		"group":group,
		"beds":beds,
		"ready":ready,
		"kept":kept,
		"busy":busy,
		"earth":earth,
		"count":ready.size(),
		"total":ids.size(),
		"reasons":reasons,
		"mixed":(not kept.is_empty()) and (not ready.is_empty() or not earth.is_empty()),
		"stamp":_retrofit_stamp(t,group),
	}

static func retrofit_selected(t,group:String,selected:Array,apply:=false,expected:Dictionary={}) -> Dictionary:
	var err:String=t.eligible_teacher()
	if err!="":return C.fail(err)
	if group in ["loan","glass","coast"]:return C.fail("这里不适合拆框圈田。")
	if selected.is_empty():return C.fail("请至少选择一畦可改的预制田框。")
	var seen:={}
	for item in selected:
		if not item is String or item=="" or seen.has(item):
			return C.fail("选中的田畦清单无效。")
		seen[item]=true
	var members:Array=t.farm.members(group)
	if not expected.is_empty():
		var live_stamp:=_retrofit_stamp(t,group)
		var stale:=false
		for key:String in ["group","members","sites","grounds","locks","floors"]:
			if not expected.has(key) or expected[key]!=live_stamp[key]:
				stale=true
				break
		if not stale and expected.has("projects") and expected["projects"]!=live_stamp["projects"]:
			stale=true
		if stale:return C.fail("现场地面、占用或作业已变化，本次未改动，请重新核对。")
	var ordered:=[]
	for m:String in members:
		if seen.has(m):ordered.append(m)
	if ordered.size()!=seen.size():
		return C.fail("选中的田畦已不在现场，本次未改动。")
	for id:String in ordered:
		if not t.layout.pieces.has(id):
			return C.fail("选中的田畦已不在现场，本次未改动。")
		var site:Dictionary=t.layout.pieces[id]
		var num:=int(t.farm.plots[id].index)+1
		if site.kind!="soil" or site.get("earth",false):
			return C.fail("第 %d 畦已是泥地大田或状态已变，本次未改动。"%num)
		var g_reason:=ground_reason(t.layout,site)
		if g_reason!="":
			return C.fail("第 %d 畦%s，本次未改动。"%[num,g_reason])
		var l_reason:=_bed_lock_reason(t,id,site)
		if l_reason!="":
			return C.fail("第 %d 畦%s，本次未改动。"%[num,l_reason])
	if not apply:
		return {"ok":true,"message":"","group":group,"ids":ordered,"count":ordered.size(),"total":members.size(),"stamp":_retrofit_stamp(t,group)}
	for id:String in ordered:
		t.layout.pieces[id].earth=true
	t.layout.reindex()
	t.farm.rev+=1
	var kept_after:=0
	for m:String in members:
		var p_site:Dictionary=t.layout.pieces.get(m,{})
		if not p_site.is_empty() and not p_site.get("earth",false):kept_after+=1
	var msg:="拆下 %d 块旧田框围作栅栏，保留 %d 畦预制框。作物与土壤均已留在原地。"%[ordered.size(),kept_after] if kept_after>0 else "拆下 %d 块旧田框围作栅栏，作物、肥力与畦号均已保留。"%ordered.size()
	return t.done("renovate",msg,{"group":group,"count":ordered.size(),"ids":ordered,"kept":kept_after})

static func neighbors(sites:Dictionary) -> Dictionary:
	# The original north beds have narrow irrigation channels between them.
	# A gap of up to two half-metre cells is a furrow, not another outer edge.
	var sides:={}
	for id:String in sites:sides[id]={}
	for first:String in sites:
		var p:Dictionary=sites[first]
		var a:=B.bounds(p)
		for other:String in sites:
			if first>=other:continue
			var q:Dictionary=sites[other]
			if p.zone!=q.zone:continue
			var b:=B.bounds(q)
			var direction:=Vector2i.ZERO
			if a.position.y==b.position.y and a.size.y==b.size.y:
				if b.position.x-a.end.x in [0,1,2]:direction=Vector2i.RIGHT
				elif a.position.x-b.end.x in [0,1,2]:direction=Vector2i.LEFT
			if a.position.x==b.position.x and a.size.x==b.size.x:
				if b.position.y-a.end.y in [0,1,2]:direction=Vector2i.DOWN
				elif a.position.y-b.end.y in [0,1,2]:direction=Vector2i.UP
			if direction!=Vector2i.ZERO:
				sides[first][direction]=other
				sides[other][-direction]=first
	return sides

static func connected(sites:Dictionary) -> bool:
	if sites.is_empty():return false
	var graph:=neighbors(sites)
	var queue:=[sites.keys().front()]
	var visited:={}
	while not queue.is_empty():
		var id:String=queue.pop_back()
		if id in visited:continue
		visited[id]=true
		for other:String in graph[id].values():
			if not other in visited:queue.append(other)
	return visited.size()==sites.size()
