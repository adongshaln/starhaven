extends RefCounted
## A frame is transportable, the living soil stays at its coordinates.
## The thirty samples beneath a removed bed are saved lazily. Repositioning a
## frame without cultivating does not repaint the underlying patch.
const B=preload("res://scripts/settlement/SiteBoard.gd")
const C=preload("res://scripts/settlement/Charter.gd")

## A purchased frame can be moved intact. Bare furrows do not become a
## free raised bed when moved onto a road, including via a swap or storage.
static func fit(board:B,source:Dictionary,dest:Dictionary) -> Dictionary:
	var site:=dest.duplicate()
	site.erase("earth")
	site.erase("bank")
	site.erase("by_location")
	var loam:=0
	if site.kind=="soil":
		if site.zone==B.HOME:
			# Old moves may be replays of a saved plan. Preserve their original
			# address unless asked to survey by location or restoring an annex.
			if source.is_empty() or source.has("bank") or dest.get("by_location",false):
				var area:=B.home_district(B.bounds(site).get_center())
				if area in B.BANKS:site.bank=area
		if source.is_empty():
			loam=C.FRAME_LOAM
		elif source.get("earth",false):
			if board.bare(site):site.earth=true
			else:loam=C.FRAME_LOAM
	return {"site":site,"loam":loam}

static func region(data:Dictionary) -> String:
	if data.zone==B.HOME:return data.get("bank","garden")
	return "n"+str(B.at_lot(B.bounds(data).get_center()))

static func slot_center(group:String,index:int) -> Vector3:
	if group in B.BANKS:
		var base:Vector2i=B.BANKS[group][1]
		return Vector3(base.x*.5+(index%4-1.5)*3.,0.,base.y*.5+(floori(index/4.)-1.5)*3.)
	if group=="garden":return Vector3(-9.+3.*(index%3),0.,-.25+3.*floori(index/3.))
	return B.position(B.make("soil",B.NORTH,B.field_loc(int(group.substr(1)),index)))

static func inspect(t,id:String,data:Dictionary,removed:Dictionary={},occupied:Dictionary={}) -> Dictionary:
	var group:=region(data)
	var box:=B.bounds(data)
	if data.zone==B.NORTH:
		var lot:=B.at_lot(box.get_center())
		if lot<0:return C.fail("北原南门是设施带，田框放在已开垦的田区。")
		if lot not in t.layout.clearings:return C.fail("请先开垦这片土地。")
		for p:Vector2i in [box.position,box.end-Vector2i.ONE]:
			if B.at_lot(p)!=lot:return C.fail("一畦不能横跨两个田区。")
	var used:Dictionary=occupied.get(group,{}).duplicate()
	var already_open:=0
	for other in t.farm.members(group,true):
		if other==id or other in removed:continue
		var plot:Dictionary=t.farm.plots[other]
		used[int(plot.index)]=plot.locked
	for locked in used.values():
		if not locked:already_open+=1
	var total:=9 if group=="garden" else 16
	var open:=6 if group=="garden" and not t.achieved("barn") else total
	if data.kind=="soil" and already_open>=open:
		return C.fail("田区已满 · %d / %d 畦。先收起一个田框。"%[already_open,open])
	var best:=-1
	var distance:=1.0e8
	for index in total:
		if index in used:continue
		var delta:=slot_center(group,index).distance_squared_to(B.position(data))
		if delta<distance:
			best=index
			distance=delta
	if best<0:return C.fail("田框名额已用完，先收起一畦。")
	return {"ok":true,"index":best,"group":group,"distance":sqrt(distance),"limit":open,"count":already_open}

static func _mark(field:Dictionary) -> String:
	return "%s/%d/%d"%[field.last,field.fertility,int(field.fallow)]

static func leave(t,id:String) -> void:
	if not id in t.farm.plots or not id in t.layout.pieces:return
	var field:Dictionary=t.farm.plots[id]
	if field.get("ground_tag","")==_mark(field):return
	var location:Dictionary=t.layout.pieces[id]
	var region_box:=B.bounds(location)
	var tag:=[field.fertility,field.last,field.fallow]
	for x in range(region_box.position.x,region_box.end.x):
		for y in range(region_box.position.y,region_box.end.y):
			t.farm.soil_history[t.layout.ground_key(location.zone,Vector2i(x,y))]=tag

static func sample(t,data:Dictionary) -> Dictionary:
	var area:=B.bounds(data)
	var old:Variant=t.farm.soil_history.get(t.layout.ground_key(data.zone,area.get_center()))
	if old is Dictionary and old.has_all(["last","fertility","fallow"]):
		return {"last":str(old.last),"fertility":C.clean_int(old.fertility,2,3),"fallow":old.fallow==true}
	var total:=0
	var resting:=0
	var tally:={}
	var family:=""
	for x in range(area.position.x,area.end.x):
		for y in range(area.position.y,area.end.y):
			var item:Variant=t.farm.soil_history.get(t.layout.ground_key(data.zone,Vector2i(x,y)))
			if item is Array and item.size()==3:
				total+=C.clean_int(item[0],2,3)
				resting+=int(item[2]==true)
				var key:=str(item[1])
				tally[key]=int(tally.get(key,0))+1
				if int(tally[key])*2>=area.get_area():family=key
			else:total+=2
	return {"fertility":floori(float(total)/area.get_area()),"last":family,"fallow":resting*2>area.get_area()}

static func enter(t,id:String,data:Dictionary,chosen:Dictionary) -> void:
	var plot:Dictionary=t.farm.empty(chosen.group,int(chosen.index),data.kind=="meadow")
	plot.merge(sample(t,data),true)
	plot.ground_tag=_mark(plot)
	if t.weather=="rainy" and t.minute>=360 and t.minute<1080:
		plot.wet=true
		plot.watered_by="rain"
	t.farm.plots[id]=plot
	t.stored_fields.erase(id)
	t.farm.rev+=1
