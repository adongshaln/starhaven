extends RefCounted

## Addresses are site ids, never coordinates. Layout edits, construction and
## storage change the derived allocation without editing the school roster.
const C=preload("res://scripts/settlement/Charter.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const Paths=preload("res://scripts/settlement/Trellis.gd")
const Care=preload("res://scripts/settlement/Welfare.gd")
const NIGHTS:=3
const HOME_REST:=Vector3i(5,0,-2)
const OVERFLOW:=Vector3i(-10,-3,4)
var preferred:Dictionary={}
var housing_order:Array=[]
var founded_day:=0
var streak:=0
var evening_day:=0
var visits:Dictionary={}
var last:Dictionary={}
var _key:Array=[]
var _plan:Dictionary={}
var _path_key:Array=[]
var _routes:Dictionary={}
var _crop_rev:=-1
var _obstacles:Dictionary={}

func candidate(t,kind:String,zone:=B.HOME) -> Dictionary:
	# Prefer the selected zone. The north road only opens with the well.
	var sites:=[]
	if zone==B.HOME:
		for x in [25,35]:
			for y in [-17,-6,5]:sites.append(B.make(kind,zone,Vector2i(x,y)))
	if not t.achieved("well") and sites.is_empty():return candidate(t,kind,B.HOME)
	if t.achieved("well"):
		for y in [103,113]:
			for x in [31,42,53,64,75,86,97,-46,-57,-68,-79,-90,-101]:
				sites.append(B.make(kind,B.NORTH,Vector2i(x,y)))
	for place:Dictionary in sites:
		if t.layout.can_place("",place,false).ok and t.preview("",place).ok:return place
	return sites[0]

func label(t,id:String) -> String:
	if id=="":return "临时借宿"
	if id=="hall":return "营地通铺"
	var site:Dictionary=t.layout.pieces.get(id,t.layout.stored.get(id,{}))
	if site.is_empty():return "原址已移除"
	var name:=C.name_of(site.kind)
	if site.kind in C.BLOCKS:
		name+=" · "+("河湾" if site.zone==B.HOME else "北原")+" (%d, %d)"%[site.x,site.y]
	return name

func plan(t) -> Dictionary:
	var stamp:=[t.layout.get_instance_id(),t.layout.revision]
	if stamp!=_path_key or _crop_rev!=t.farm.rev:
		var obstacles:={}
		for id:String in t.farm.plots:
			if C.CROPS.get(t.farm.plots[id].get("crop",""),{}).get("trellis",false):obstacles[id]=true
		if stamp!=_path_key or obstacles!=_obstacles:
			_path_key=stamp
			_routes={}
			_key=[]
			_obstacles=obstacles
		_crop_rev=t.farm.rev
	var off:=[]
	for who:String in t.staff.roster:
		if t.staff.pupils[who].stop:off.append(who)
	var key:=[stamp,t.day,t.weather,t.staff.roster,t.modules.get("beds",0),preferred,housing_order,
		t.projects.size(),off,t.sea.trip.get("at_sea",false),t.sea.trip.get("crew",[]),t.staff.strike.is_empty()]
	if key!=_key:
		_key=key.duplicate(true)
		_plan=_compute(t,t.layout,_routes)
	return _plan

## Same calculation as a live neighbourhood, against a temporary footprint.
## In particular a preview must never advance the lot serial or change beds.
func forecast(t,id:String,site:Dictionary) -> Dictionary:
	var board:=B.new(false)
	board.pieces=t.layout.pieces.duplicate()
	board.clearings=t.layout.clearings
	board.improved=t.layout.improved
	board._next_id=t.layout._next_id
	board.stored=t.layout.stored
	board.pieces[id if id!="" else board.uid()]=site
	# Buildings change obstacles, never the paving layer. The temporary
	# AccessGrid is built directly from pieces, without indexing every tile.
	board._floors=t.layout._floors
	var routes:Dictionary={}
	var old_zone:String=t.layout.pieces.get(id,site).zone
	for venue in plan(t).venues:
		if t.layout.pieces[venue].zone not in [old_zone,site.zone]:
			routes[venue]=_routes[venue]
	return _compute(t,board,routes)

func forget(id:String) -> void:
	for who in preferred.keys():
		if preferred[who]==id:preferred.erase(who)

func assign(t,who:String,to:String,swap:="") -> Dictionary:
	if who not in t.staff.roster:return C.fail("找不到这位学生")
	if to=="":
		preferred.erase(who)
		return t.done("housing","恢复自动分配")
	var p:=plan(t)
	if to not in p.homes or to=="hall":return C.fail("这栋住宅还不能入住")
	var old:String=p.address.get(who,"")
	var home:Dictionary=p.homes[to]
	if swap!="":
		if swap==who or swap not in home.people or old==to:return C.fail("入住情况已变化")
		if old in ["","hall"]:
			# Put the displaced resident in the exact temporary slot that
			# changed hands. All other automatic assignments keep their order.
			housing_order=[]
			for building:Dictionary in p.homes.values():housing_order.append_array(building.people)
			housing_order.append_array(p.overflow)
			var a:=housing_order.find(who)
			var b:=housing_order.find(swap)
			housing_order[a]=swap
			housing_order[b]=who
			preferred.erase(swap)
		else:preferred[swap]=old
	elif old!=to and home.people.size()>=home.capacity:return C.fail("已满员，请选一位同学换房")
	preferred[who]=to
	return t.done("housing",C.name_of(who)+"入住"+label(t,to))

func _compute(t,board,routes:Dictionary) -> Dictionary:
	var students:Array=t.staff.roster
	var queue:=housing_order.duplicate()
	for who:String in students:
		if who not in queue:queue.append(who)
	var p:={"homes":{},"venues":{},"address":{},"destinations":{},"minutes":{},"options":{},
		"total":students.size(),"beds":0,"housed":0,"camp":0,"seats":0,"overflow":[]}
	var ids:=[]
	for key:String in board.pieces:
		if key=="dorm" or board.pieces[key].kind in C.BLOCKS:ids.append(key)
	ids.sort_custom(func(a:String,b:String):return a.naturalnocasecmp_to(b)<0)
	for id:String in ids:
		var site:Dictionary=board.pieces[id]
		var kind:String=site.kind
		if id in t.projects:continue
		var spec:Dictionary=C.BLOCKS.get(kind,{})
		var beds:=int(spec.get("beds",0))
		if kind=="dorm" and (t.achieved("dorm") or board!=t.layout):beds=2*(1+int(t.modules.get("beds",0)))
		if beds>0:
			p.beds+=beds
			p.homes[id]={"kind":kind,"capacity":beds,"people":[]}
		if "seats" in spec:
			var n:int=spec.seats
			if kind=="commons_park" and t.weather in ["rainy","snow"]:n=2
			if kind=="cafe" and not t.active("kitchen"):n=0
			p.venues[id]={"kind":kind,"capacity":n,"people":[]}
			p.seats+=n
	# Permanent slots first. Packing a building keeps its reservations so
	# placing it again brings the same students back.
	for who:String in queue:
		var id:String=preferred.get(who,"")
		if id in p.homes and p.homes[id].people.size()<p.homes[id].capacity:_place(p,who,id)
	for id:String in p.homes:
		for who:String in queue:
			if p.homes[id].people.size()>=p.homes[id].capacity:break
			if who not in p.address:_place(p,who,id)
	p.housed=p.address.size()
	if board.pieces.get("hall",{}).get("kind","") in ["camp","hall"] and "hall" not in t.projects:
		p.homes.hall={"kind":"camp","capacity":4,"people":[]}
	for who:String in queue:
		if who in p.address:continue
		if "hall" in p.homes and p.camp<4:
			_place(p,who,"hall")
			p.camp+=1
		else:p.overflow.append(who)
	var maps:={}
	for id:String in p.venues:
		var venue:Dictionary=p.venues[id]
		if id not in routes:
			var zone:String=board.pieces[id].zone
			if zone not in maps:maps[zone]=Paths.walk(board,zone,Paths.cells(board,t.farm.plots,zone))
			routes[id]=_distances(board,maps[zone],id,p.homes,C.BLOCKS[venue.kind].reach)
		for home:String in routes[id]:
			if not home in p.options:p.options[home]=[]
			if venue.capacity>0:p.options[home].append({"site":id,"minutes":routes[id][home]})
	for options:Array in p.options.values():options.sort_custom(func(a,b):return a.minutes<b.minutes)
	# Rotate the first choice each day. An augmenting path lets someone
	# with two options give way to a neighbour with just one.
	var away:=[]
	for i in students.size():
		var who:String=students[(i+t.day-1)%students.size()]
		if can_visit(t,who):_seat(p,who,{})
		else:away.append(who)
	# Remaining capacity still counts toward infrastructure coverage. A
	# resident at sea or on leave never takes a place from a local visitor.
	for who:String in away:_seat(p,who,{})
	p.covered=p.destinations.size()
	return p

func _place(p:Dictionary,who:String,id:String) -> void:
	p.address[who]=id
	p.homes[id].people.append(who)

func _seat(p:Dictionary,who:String,seen:Dictionary) -> bool:
	var choices:Array=p.options.get(p.address.get(who,""),[])
	for reroute in [false,true]:
		for choice:Dictionary in choices:
			var id:String=choice.site
			if id in seen:continue
			var venue:Dictionary=p.venues[id]
			if venue.people.size()>=venue.capacity:
				if not reroute:continue
				seen[id]=true
				for other:String in venue.people:
					if _seat(p,other,seen):
						venue.people.erase(other)
						break
				if venue.people.size()>=venue.capacity:continue
			venue.people.append(who)
			p.destinations[who]=id
			p.minutes[who]=choice.minutes
			return true
	return false

## Integer-cost Dijkstra, bounded by the venue's walking budget. Use the
## surveyed pedestrian grid including bridge, trellises and door aprons.
func _distances(board,grid,id:String,homes:Dictionary,limit:int,trace:Variant=null) -> Dictionary:
	var result:={}
	var zone:String=board.pieces[id].zone
	var targets:={}
	var destinations:={}
	var entrances:=B.doors(board.pieces[id])
	for home:String in homes:
		if board.pieces[home].zone!=zone:continue
		for door in B.doors(board.pieces[home]):
			if not grid.reachable(door):continue
			for start:Vector2i in entrances:
				if absi(door.x-start.x)+absi(door.y-start.y)>limit:continue
				targets[grid.loc(door)]=home
				destinations[home]=true
				break
	if targets.is_empty():return result
	var levels:=[]
	for i in limit+1:levels.append([])
	var parent:={}
	var best:=PackedInt32Array()
	best.resize(grid.walk.size())
	best.fill(2147483647)
	for door in entrances:
		if not grid.reachable(door):continue
		var start:int=grid.loc(door)
		best[start]=0
		levels[0].append(start)
	var paving:={}
	for cell:Vector2i in board._floors[zone]:paving[grid.loc(cell)]=true
	var walk:PackedByteArray=grid.walk
	var steps:=[-1,1,grid.stride,-grid.stride]
	for cost in limit+1:
		for at:int in levels[cost]:
			if cost!=best[at]:continue
			if at in targets and targets[at] not in result:
				result[targets[at]]=cost
				if trace!=null:
					var cell:=at
					while true:
						trace.append(grid.origin+Vector2i(cell%grid.stride,floori(float(cell)/grid.stride)))
						if cell not in parent:break
						cell=parent[cell]
					return result
				if result.size()==destinations.size():return result
			var next:=cost+(1 if at in paving else 2)
			if next>limit:continue
			for step:int in steps:
				var k:=at+step
				if walk[k]!=grid.VISITED or best[k]<=next:continue
				if trace!=null:parent[k]=at
				best[k]=next
				levels[next].append(k)
	return result

func can_visit(t,who:String) -> bool:
	return not Care.at_sea(t,who) and not t.staff.pupils[who].stop and t.staff.strike.is_empty()

func site_for(t,who:String) -> String:
	if t.minute>=1260 or t.minute<360:return plan(t).address.get(who,"")
	if t.minute>=1080 and t.minute<1200 and can_visit(t,who):return plan(t).destinations.get(who,"")
	return ""

func evening(t) -> void:
	if evening_day==t.day:return
	evening_day=t.day
	visits={}
	var p:=plan(t)
	for who:String in p.destinations:
		var id:String=p.destinations[who]
		var spec:Dictionary=C.BLOCKS[p.venues[id].kind]
		var r=t.resident(who)
		var attend:bool=r!=null and can_visit(t,who)
		visits[who]={"kind":p.venues[id].kind,"attend":attend}
		if not attend:continue
		var before:Vector3i=t.staff.state_of(r)
		t.staff._change(r,Vector3i(0,spec.mood,-spec.relief))
		Care.record(t,who,"leisure",spec.name,before)

func issue(t,p:Dictionary) -> String:
	if not t.staff.strike.is_empty():return "先解决停工问题"
	if not t.active("kitchen"):return "先启用露天食堂"
	if not t.active("well"):return "先启用引水井"
	if p.housed<p.total:return "还缺 %d 个正式床位"%(p.total-p.housed)
	if p.covered<p.total:
		if p.seats<p.total:return "还缺 %d 个娱乐座位"%(p.total-p.seats)
		return "有 %d 人步行范围内没有空位"%(p.total-p.covered)
	if evening_day!=t.day:return "等待 20:00 开放娱乐设施"
	for who in t.staff.roster:
		if who not in visits:return "今天 20:00 未覆盖全员"
	if not t.ledger.get("missed_meals",[]).is_empty():return "今晚有人缺餐"
	return ""

func night(t) -> void:
	if last.get("day",0)==t.day:return
	var p:=plan(t)
	var reason:=issue(t,p)
	var count:=0
	for visit:Dictionary in visits.values():
		if evening_day==t.day and visit.attend:count+=1
	var rest:={}
	for who:String in t.staff.roster:
		if Care.at_sea(t,who):continue
		var home:String=p.address.get(who,"")
		rest[who]=-1 if home=="" else 0 if home=="hall" else 1
	var delta:=2 if reason=="" else -mini(3,p.overflow.size())
	t.joy=clampi(t.joy+delta,0,100)
	if not p.overflow.is_empty():t.issue("借宿 %d 人 · 在镇务中补充床位"%p.overflow.size())
	if founded_day==0:
		streak=streak+1 if reason=="" else 0
		if streak>=NIGHTS:
			founded_day=t.day
			t.score=mini(100,t.score+8)
			t.notify("正式建镇 · 建设 +8　每日出勤名额 +2")
	last={"day":t.day,"housed":p.housed,"total":p.total,"guests":count,"rest":rest,"issue":reason}
	if p.beds or p.seats or p.overflow or founded_day:
		t.ledger.affairs.append("镇务 · 安居 %d/%d　休闲 %d 人　%s"%[p.housed,p.total,count,reason if reason!="" else "全员保障"])

func recovery(t,who:String,night_day:int) -> Vector3i:
	if night_day<1:return Vector3i.ZERO
	var rank:=0
	if last.get("day",0)==night_day:rank=int(last.rest.get(who,0))
	elif night_day>=t.day and not Care.at_sea(t,who):
		var home:String=plan(t).address.get(who,"")
		rank=-1 if home=="" else 0 if home=="hall" else 1
	return HOME_REST if rank==1 else OVERFLOW if rank<0 else Vector3i.ZERO

func save() -> Dictionary:
	return {"preferred":preferred.duplicate(),"order":housing_order.duplicate(),"streak":streak,"founded":founded_day,
		"evening":evening_day,"visits":visits.duplicate(true),"last":last.duplicate(true)}

func restore(data:Dictionary) -> void:
	preferred=data.get("preferred",{}).duplicate()
	housing_order=data.get("order",[]).duplicate()
	streak=int(data.get("streak",0))
	founded_day=int(data.get("founded",0))
	evening_day=int(data.get("evening",0))
	visits=data.get("visits",{}).duplicate(true)
	last=data.get("last",{}).duplicate(true)
	_key=[]
	_path_key=[]

func nearby(t,who:String) -> Array:
	var p:=plan(t)
	if who not in p.address:return []
	var home:Dictionary=t.layout.pieces[p.address[who]]
	var sites:=[]
	for id:String in p.venues:
		if t.layout.pieces[id].zone==home.zone and p.venues[id].capacity>0:sites.append(id)
	sites.sort_custom(func(a,b):return B.position(home).distance_squared_to(B.position(t.layout.pieces[a]))<B.position(home).distance_squared_to(B.position(t.layout.pieces[b])))
	return sites

## Traces are reconstructed on demand, even beyond the normal service
## budget. Bridges, field margins and reserved cells cannot be paved.
func street(t,who:String,target:String) -> Dictionary:
	if target not in nearby(t,who):return {}
	var home:String=plan(t).address[who]
	var place:Dictionary=t.layout.pieces[target]
	var grid:=Paths.walk(t.layout,place.zone,Paths.cells(t.layout,t.farm.plots,place.zone))
	var trace:=[]
	var found:=_distances(t.layout,grid,target,{home:true},1024,trace)
	if not found.has(home):return {}
	var tiles:=[]
	for cell:Vector2i in trace.slice(1):
		if t.layout._floors[place.zone].has(cell):continue
		if t.preview("",B.make("tile",place.zone,cell)).ok:tiles.append(cell)
	return {"home":home,"target":target,"who":who,"zone":place.zone,"minutes":found[home],"route":trace,
		"limit":C.BLOCKS[place.kind].reach,"tiles":tiles,"price":tiles.size()*C.DECOR.tile}

func pave(t,quote:Dictionary) -> Dictionary:
	if t.eligible_teacher()!="":return C.fail(t.eligible_teacher())
	var current:=street(t,quote.get("who",""),quote.get("target",""))
	if current.is_empty() or current!=quote:return C.fail("路线有变化，请重新查看")
	if current.tiles.is_empty():return C.fail("沿途没有需要铺设的地块")
	if current.price>t.points:return C.fail("铺设需要 %d 点"%current.price)
	t.pay({"cost":current.price})
	for cell:Vector2i in current.tiles:
		t.layout.pieces[t.layout.uid()]=B.make("tile",current.zone,cell)
	t.layout.reindex()
	return t.done("decorate","铺好 %d 格石板路　·　步行节省 %d 分钟"%[current.tiles.size(),current.tiles.size()])
