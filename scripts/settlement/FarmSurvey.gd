extends RefCounted

## Cheap area sums reject footprints with any occupied, paved or unsuitable
## square. A candidate still has to pass the live site and access checks.
const B=preload("res://scripts/settlement/SiteBoard.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Farm=preload("res://scripts/settlement/Cropland.gd")
var area:Rect2i
var zone:String
var outdoor:=false
var stride:=0
var blocked:=PackedInt32Array()
var natural:=PackedInt32Array()
var paving:=PackedInt32Array()
var plans:=[]
var prior:Dictionary={}
var key:=""
var index:=0

func _scan(t,site:Dictionary) -> void:
	var b:B=t.layout
	zone=site.zone
	outdoor=site.kind=="cropland"
	var needs_bare:bool=outdoor and site.get("method",Farm.EARTH)==Farm.EARTH
	if zone==B.HOME:area=B.HOUSE
	else:
		var lot:=B.at_lot(B.bounds(site).get_center())
		if lot not in b.clearings:
			if b.clearings.is_empty():area=Rect2i();return
			lot=b.clearings.front()
		area=Rect2i(B.lot_origin(lot),Vector2i(36,49))
	stride=area.size.x+1
	var n:=stride*(area.size.y+1)
	blocked.resize(n)
	natural.resize(n)
	paving.resize(n)
	blocked.fill(0)
	natural.fill(0)
	paving.fill(0)
	for y in area.size.y:
		var bad:=0
		var exposed:=0
		var tile:=0
		for x in area.size.x:
			var cell:=area.position+Vector2i(x,y)
			var bare:=b.tilth_issue(zone,cell)==""
			if (not bare and (needs_bare or b.grade(zone,cell)<1)) or b._cells[zone].has(cell):bad+=1
			if bare:exposed+=1
			if b._floors[zone].has(cell):tile+=1
			var i:=(y+1)*stride+x+1
			blocked[i]=blocked[i-stride]+bad
			natural[i]=natural[i-stride]+exposed
			paving[i]=paving[i-stride]+tile

func _sum(series:PackedInt32Array,x:int,z:int,w:int,d:int) -> int:
	var a:=z*stride+x
	var b:=a+d*stride
	return series[b+w]-series[b]-series[a+w]+series[a]

static func planned(t,current_zone:String) -> Dictionary:
	var result:={}
	for kind:String in B.DEFAULTS:
		if kind not in C.PROJECTS or kind in t.projects or t.achieved(kind):continue
		var recommended:Dictionary=t.layout.candidate(kind)
		if recommended.zone!=current_zone:continue
		var box:=B.bounds(recommended)
		for point in B.apron(recommended):box=box.expand(point+Vector2i.ONE).expand(point)
		result[kind]=box
	return result

static func overlap(t,site:Dictionary) -> String:
	var area_:=B.bounds(site)
	var future:=planned(t,site.zone)
	for key_:String in future:
		if future[key_].intersects(area_):return C.name_of(key_)
	return ""

func _rank(t,site:Dictionary,preferred:String,allow_resize:bool) -> void:
	plans.clear()
	index=0
	if not area.has_area():return
	var target:=B.bounds(site).get_center()
	var proposals:=[site.duplicate()]
	if allow_resize and outdoor and zone==B.HOME:
		for scale:Vector2i in [Vector2i(2,1),Vector2i(1,2),Vector2i.ONE]:
			if scale.x*scale.y>=site.cols*site.rows:continue
			var changed:=Farm.draft(zone,target,scale.x,scale.y,site.turn)
			if site.has("method"):changed.method=site.method
			proposals.append(changed)
	var permitted:={}
	for k:String in B.BANKS:permitted[k]=16-t.farm.members(k).size()
	permitted.garden=(9 if t.achieved("barn") else 6)-t.farm.members("garden").size()
	if zone==B.NORTH:
		var north_key:="n"+str(B.at_lot(area.get_center()))
		permitted[north_key]=16-t.farm.members(north_key).size()
	var desired:=1
	if outdoor:desired=int(site.rows*site.cols)
	var future:=planned(t,zone).values()
	for plan:Dictionary in proposals:
		var size:=B.footprint(plan)
		for z in range(0,area.size.y-size.y+1):
			for x in range(0,area.size.x-size.x+1):
				if _sum(blocked,x,z,size.x,size.y)>0:continue
				var at:=area.position+Vector2i(x,z)
				var box:=Rect2i(at,size)
				if zone==B.HOME and at.x< -23:continue
				var count:=int(plan.rows*plan.cols) if outdoor else 1
				var district:=B.home_district(box.get_center()) if zone==B.HOME else "n"+str(B.at_lot(at))
				if permitted[district]<count:continue
				var rank:=float((desired-count)*50000)+float(box.get_center().distance_squared_to(target))
				if preferred!="" and district!=preferred:rank+=4200.
				if plan.get("method","")==Farm.MIXED:
					rank+=(size.x*size.y-_sum(natural,x,z,size.x,size.y))*45.
				if not outdoor or plan.get("method","")==Farm.FRAMES:
					rank+=_sum(natural,x,z,size.x,size.y)*44.
					if _sum(paving,x,z,size.x,size.y)>0:rank+=3900.
				for choice:Rect2i in future:
					if choice.intersects(box):rank+=6200.
				var candidate:=plan.duplicate()
				candidate.x=at.x
				candidate.y=at.y
				plans.append([rank,candidate])
	plans.sort_custom(func(a,b):return a[0]<b[0])

func find(t,site:Dictionary,preferred:="",allow_resize:=false) -> Dictionary:
	if site.kind not in ["soil","cropland"]:return {}
	var shape:=B.footprint(site)
	var stamp:="%s %s %s %d %d %d %s"%[site.zone,site.kind,shape,site.turn,t.layout.revision,t.rev,allow_resize]+str(site.get("method",""))+preferred
	if key!=stamp or not prior or B.bounds(prior)!=B.bounds(site):
		_scan(t,site)
		_rank(t,site,preferred,allow_resize)
		key=stamp
	if plans.is_empty():return {}
	# If every legal site coincides with the current draft there is no change.
	var overlap:={}
	var box:=B.bounds(site)
	for ignored in plans.size():
		var position:=index
		var candidate:Dictionary=plans[position][1]
		index=(index+1)%plans.size()
		var candidate_box:=B.bounds(candidate)
		if not allow_resize and candidate_box==box:continue
		if not allow_resize and candidate_box.intersects(box):
			if overlap.is_empty() and _valid(t,candidate):overlap=candidate
			continue
		if _valid(t,candidate):
			prior=candidate.duplicate()
			return candidate.duplicate()
	if overlap:
		prior=overlap.duplicate()
		return overlap.duplicate()
	return {}

func _valid(t,site:Dictionary) -> bool:
	var result:Dictionary=t.preview("",site)
	return result.get("survey_ok",result.ok)
