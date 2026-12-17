extends RefCounted

## One bill and one application for a whole plan, including swaps. Validate
## against the final grid with all sources removed, then attach soil to the land.
const B=preload("res://scripts/settlement/SiteBoard.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Soil=preload("res://scripts/settlement/SoilLedger.gd")
const BEDS:=["soil","meadow"]

static func swap(b,id:String,other:String,turn:int=-1) -> Dictionary:
	if id==other or not b.pieces.has(id) or not b.pieces.has(other):return {}
	var plan:={}
	for first in [id,other]:
		var obj:Dictionary=b.pieces[first]
		var dest:Dictionary=b.pieces[other if first==id else id]
		var face:=turn if first==id and turn>=0 else int(obj.turn)
		var center:=B.position(dest)
		var shape:=B.shape(obj.kind,face)
		var p:=Vector2i(roundi(center.x*2.-.5*shape.x),roundi(center.z*2.-.5*shape.y))
		plan[first]=B.make(obj.kind,dest.zone,p,face)
	return plan

static func _new_board(source:B) -> B:
	var b:=B.new(false)
	b.pieces=source.pieces.duplicate()
	b.stored=source.stored.duplicate()
	b.clearings=source.clearings
	b.improved=source.improved
	b._next_id=source._next_id
	return b

static func _error(message:String,loc:Dictionary,subject:="") -> Dictionary:
	var r:=C.fail(message)
	if not loc.is_empty():r.at=B.bounds(loc).get_center()
	r.subject=subject
	return r

static func _valid_shape(data:Dictionary) -> bool:
	return data.has_all(["kind","x","y","turn","zone"]) and data.zone in [B.HOME,B.NORTH] and int(data.turn) in [0,1,2,3]

static func quote(t,move:Dictionary,pack:Array,draw:Array) -> Dictionary:
	if t.eligible_teacher()!="":return C.fail(t.eligible_teacher())
	if move.is_empty() and pack.is_empty() and draw.is_empty():return C.fail("先选需要调整的物件。")
	var b:=_new_board(t.layout)
	var remove:Dictionary={}
	var zones:Dictionary={}
	var destinations:Dictionary={}
	var stored:Dictionary={}
	var costs:=0
	var fill:=0
	var floor_area:=0
	var skipped:=0
	for id:String in move.keys()+pack:
		if id in remove:continue
		if id=="altar" and not move.has(id):
			skipped+=1
			continue
		if id in move and id in pack:return C.fail("不能同时收纳和搬迁同一件物品。")
		var why:String=t.removal_issue(id)
		if why!="":return _error(why,t.layout.pieces.get(id,{}),id)
		if id not in b.pieces and (id in pack or id not in b.stored):return C.fail("现场已发生变化，请重新选择。")
		var source:Dictionary=b.pieces.get(id,b.stored.get(id,{}))
		if id in b.pieces:
			zones[source.zone]=true
			remove[id]=source
			b.pieces.erase(id)
		if move.has(id):
			var dest:Dictionary=move[id]
			if not _valid_shape(dest) or source.kind!=dest.kind:return C.fail("搬迁不可更换建筑图纸。")
			destinations[id]=dest.duplicate()
			b.stored.erase(id)
			costs+=t.fee(id,dest)
		else:
			b.stored[id]=source
			stored[id]=source
			floor_area+=B.bounds(source).get_area()
	var stock:Dictionary={}
	for id:String in b.stored:
		var kind:String=b.stored[id].kind
		if kind not in C.DECOR or id in stored:continue
		if not stock.has(kind):stock[kind]=[]
		stock[kind].append(id)
	var reclaimed:=0
	for dest:Dictionary in draw:
		if not _valid_shape(dest) or not C.DECOR.has(dest.kind):return C.fail("这件物品需要单独选址。")
		var id:=""
		if stock.has(dest.kind) and not stock[dest.kind].is_empty():
			id=stock[dest.kind].pop_back()
			reclaimed+=1
			b.stored.erase(id)
		else:
			id=b.uid()
			costs+=int(C.DECOR[dest.kind])
		destinations[id]=dest.duplicate()
	if destinations.is_empty() and stored.is_empty():return C.fail("祭坛始终留在原位。")
	b.reindex()
	var plots:Dictionary={}
	var slots:Dictionary={}
	# Validate all incoming foundations before inserting the next one in
	# the working index. This catches same-cell duplicates in a single stroke.
	# Assess beds against the final pavement even in a move + paving stroke.
	var incoming:=destinations.keys()
	incoming.sort_custom(func(a,b):return destinations[a].kind=="tile" and destinations[b].kind!="tile")
	for id:String in incoming:
		var site:Dictionary=destinations[id]
		if site.kind in BEDS:
			var source:Dictionary=t.layout.pieces.get(id,t.layout.stored.get(id,{}))
			var fit:=Soil.fit(b,source,site)
			site=fit.site
			destinations[id]=site
			fill+=fit.loam
		var problem:String=t._reserved_by(id,site)
		if problem!="":return _error(problem,site,id)
		var zone:String=site.zone
		zones[zone]=true
		var hit:=b.can_place(id,site,false)
		if not hit.ok:
			var result:=_error(hit.message,site,id)
			if not hit.bad.is_empty():result.at=hit.bad.keys()[0]
			return result
		if site.kind in BEDS:
			var available:=Soil.inspect(t,id,site,remove,slots)
			if not available.ok:return _error(available.message,site,id)
			plots[id]=available
			if not slots.has(available.group):slots[available.group]={}
			slots[available.group][available.index]=site.kind=="meadow"
		b.pieces[id]=site
		b.index_piece(id)
	for zone:String in zones:
		var warning:=b.routing("",{},zone)
		if warning.message!="":
			var err:=C.fail(warning.message)
			if warning.has("point"):err.at=warning.point
			return err
	var budget:String=t.missing({"cost":costs,"loam":fill})
	return {"ok":budget=="","message":budget,"charge":costs,"loam":fill,"count":stored.size()+destinations.size(),"board":b,
		"remove":remove,"destinations":destinations,"stored":stored,"plots":plots,"original":t.layout.revision,
		"area":floor_area*.25,"skipped":skipped,"reused":reclaimed,"placed":draw.size(),"moved":move.size()}

static func commit(t,move:Dictionary,pack:Array,draw:Array) -> Dictionary:
	var q:=quote(t,move,pack,draw)
	if not q.ok:return q
	t.pay({"cost":q.charge,"loam":q.loam})
	for id:String in q.remove:
		if q.remove[id].kind in BEDS:Soil.leave(t,id)
		if q.remove[id].kind in C.TREES and id in q.stored:t.orchard.remove_tree(id,true)
	for id:String in q.remove:
		if q.remove[id].kind not in BEDS:continue
		if id in q.stored:
			t.rotation.removed(id,true)
			var p:Dictionary=t.farm.plots[id]
			t.stored_fields[id]=t.farm.empty(p.group,p.index,p.locked)
			t.pending_retire.erase(id)
		t.farm.plots.erase(id)
		t.farm.rev+=1
	for id:String in q.plots:
		t.rotation.relocate(id,q.plots[id].group)
		Soil.enter(t,id,q.destinations[id],q.plots[id])
	var old:B=t.layout
	old.pieces=q.board.pieces
	old.stored=q.board.stored
	old._next_id=q.board._next_id
	old.reindex()
	t.reconcile_loan()
	if t._count_permanent()==0 and not "loan" in t.farm.plots:t.notify("没有在用田畦，可在祭坛借一畦公田。")
	var bill:="整理 %d 件　·　%s"%[q.count,("%d 点"%q.charge) if q.charge>0 else "免费"]
	if q.loam>0:bill+="　·　泥土 ×%d"%q.loam
	if q.skipped>0:bill+="　·　保留祭坛"
	return t.done("renovate",bill,{"fee":q.charge,"loam":q.loam,"count":q.count,"reused":q.reused,"stored":q.stored.keys(),"moved":move.keys()})
