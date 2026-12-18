extends "res://scripts/settlement/Commons.gd"

## Buildings use persistent instance ids. The foundation holds its physical
## footprint while the work is pending. Blueprints and services are separate.
const Track=preload("res://scripts/settlement/DrivePath.gd")
const Edit=preload("res://scripts/settlement/Renovation.gd")
const Water=preload("res://scripts/settlement/WaterGrid.gd")
const Cropland=preload("res://scripts/settlement/Cropland.gd")
const Soil=preload("res://scripts/settlement/SoilLedger.gd")
const NEEDS_STAFF:={
	"kitchen":["chef"],
	"market_hall":["vendor","packing"],
	"well":["water","spray4","spray8","spray16"],"mill":["flour"],"oven":["bread"],
	"smeltery":["smelt_c","smelt_i","spray4","spray8","spray16","can"],
	"shed":["practice","lesson","tutor","exam","coach","reap","plant"],"mine_station":["quartz"],
	"pier":["sail","shipping","pilot","chart"],"glasshouse":["water","harvest","sow","care","fieldwork"],
}
var _active_drive:Dictionary={}
var _tractor_path:=Track.new()
var stored_fields:Dictionary={}
var pending_retire:Array=[]

func requirement(id:String) -> String:
	if id in C.BLOCKS:
		var spec:Dictionary=C.BLOCKS[id]
		var needs:Variant=spec.get("needs","")
		if needs is String and needs!="":
			if not active(needs):return "先启用"+C.name_of(needs)
		elif needs is Array:
			for need:String in needs:
				if need!="" and not active(need):return "先启用"+C.name_of(need)
		if spec.get("founded",false) and city.founded_day<=0:
			return "先完成正式建镇"
		return ""
	if id in projects:return "工程正在等待施工"
	if id in layout.stored and layout.stored[id].kind==id:return "已收纳，可直接放回"
	if active(id):return "已投入运行"
	if achieved(id):return ""
	if id in C.STATIONS:return districts.requirement(self,id)
	match id:
		"kitchen":
			if not flags.has("offered"):return "在祭坛放上第一份收成"
		"well":
			if score<10:return "先建露天食堂"
		"glasshouse","mill":
			if not achieved("well"):return "先建引水井"
		"barn","shed","pier","dorm":
			if layout.clearings.is_empty():return "在北原开垦一块地"
			if id=="dorm" and tasks.wishes<1:return "先完成一份个人心愿"
		"hall":
			if score<72:return "建设 %d / 72"%score
			if joy<75:return "幸福 %d / 75"%joy
			if tasks.public_count==0:return "完成一项公共委托"
		"compost":
			if harvests<1:return "先收获一畦作物"
		"smeltery":
			if not flags.has("copper"):return "带回第一车铜矿"
		"mine_station":
			if not active("smeltery"):return "先建冶炼房"
		"oven":
			if not active("mill"):return "先建山风磨坊"
		"market_hall":
			if not flags.has("first_market"):return "在河湾集市至少成交一轮，并等到收摊"
		"fruit_house":
			if not achieved("well"):return "先修好引水井，开放果苗铺"
			if orchard.records.is_empty():return "采下第一批果实"
		"hub":
			if not achieved("barn"):return "先建红瓦谷仓"
		"observatory":
			if sea.trips==0:return "完成一次出航"
		_:return "没有这张图纸"
	return ""

## Read-only health/service query for other settlement modules. It checks the
## stored site itself (true zone and kind) and active(id), so a pending build,
## a packed site or a same-kind site on the other map never counts. There may
## be several matching sites; any one finished and enabled instance answers
## true. Deliberately does not touch city.plan or the zone snapshot: callers
## such as the night report run while those caches are being computed.
func has_service(zone:String,kind:String) -> bool:
	if kind=="":return false
	for id:String in layout.pieces:
		var site:Dictionary=layout.pieces[id]
		if site.get("zone","")!=zone or site.get("kind","")!=kind:continue
		if active(id):return true
	return false

func _reserve_project(id:String,title:String,cost:Dictionary,work:int,extra:Dictionary) -> Dictionary:
	if projects.has(id):return C.fail("工程已经登记")
	var err:=missing(cost)
	if err!="":return C.fail(err)
	var p:={"id":id,"name":title,"held":0,"remaining":work,"work":work,"escrow":pay(cost),"price":cost.duplicate(),"start":day}
	p.merge(extra)
	projects[id]=p
	if work<=0:return complete_project(id)
	return done("project","%s 立项 · 还需 %d 人班"%[title,work],{"target":id,"work":work})

func build(id:String,where:Dictionary={}) -> Dictionary:
	if eligible_teacher()!="":return C.fail(eligible_teacher())
	var err:=requirement(id)
	if err!="":return C.fail(err)
	if id in C.BLOCKS:
		var site:Dictionary=city.candidate(self,id) if where.is_empty() else where.duplicate()
		if site.get("kind","")!=id:return C.fail("图纸与地基不符")
		var survey:=preview("",site)
		if not survey.ok:return C.fail(survey.message)
		var block:Dictionary=C.BLOCKS[id]
		var price:=C.cost(block)
		err=missing(price)
		if err!="":return C.fail(err)
		var serial:=layout._next_id
		var address:=layout.uid()
		layout.set_piece(address,site)
		var reserved:=_reserve_project(address,block.name,price,block.work,{"kind":"building","old":{},"stored":{},"at":site})
		if not reserved.ok:
			layout.set_piece(address,{})
			layout._next_id=serial
		return reserved
	var data:=layout.candidate(id) if where.is_empty() else where.duplicate()
	if data.get("kind","")!=id:return C.fail("图纸与地基不符")
	var result:=preview(id,data)
	if not result.ok:return C.fail(result.message)
	var spec:Dictionary=C.PROJECTS[id]
	var need:=C.cost(spec)
	err=missing(need)
	if err!="":return C.fail(err)
	var old:Dictionary=layout.pieces.get(id,{}).duplicate()
	var stored:Dictionary=layout.stored.get(id,{}).duplicate()
	layout.set_piece(id,data)
	return _reserve_project(id,spec.name,need,spec.work,{"kind":"building","old":old,"stored":stored,"at":data})

func lot_cost(prepare_only:=false) -> Dictionary:
	var next:=layout.clearings.size()
	for p:Dictionary in projects.values():
		if p.kind=="lot":next+=1
	var increment:=2*floori(next/4.0)
	# The built-in perimeter is the same four bundles as sixteen
	# hand-placed beds. A blank clearing has no fence to pay for.
	var wood:=6+increment
	if prepare_only:wood-=int(Cropland.invoice(16,0).wood)
	return {"cost":180+120*next,"wood":wood,"stone":4+increment}

func lot_issue(i:int) -> String:
	if not achieved("well"):return "先修好引水井，打开北路"
	if i<0 or i>=24:return "没有这片土地"
	if i in layout.clearings:return "这片地已经开垦"
	for p:Dictionary in projects.values():
		if p.kind=="lot":return "请先完成 "+p.name
	if i<6:return ""
	if not i-6 in layout.clearings and not (i%6>0 and i-1 in layout.clearings) and not (i%6<5 and i+1 in layout.clearings):
		return "先从南面或相邻田区接路"
	return ""

func reclaim(i:int,turn:=0,dense:=false,prepare_only:=false) -> Dictionary:
	if eligible_teacher()!="":return C.fail(eligible_teacher())
	var err:=lot_issue(i)
	if err!="":return C.fail(err)
	var labor:=1 if layout.clearings.is_empty() else 2
	var plan:={"kind":"lot","lot":i,"turn":posmod(turn,2),"dense":dense}
	if prepare_only:plan.prepare_only=true
	var caption:=("整地 " if prepare_only else "开垦 ")+Board.lot_name(i)
	return _reserve_project("field:"+str(i),caption,lot_cost(prepare_only),labor,plan)

func module_issue(id:String,target:String) -> String:
	if not id in C.MODULES:return "没有这项扩建"
	if id+":"+target in projects:return "扩建正在施工"
	match id:
		"beds":
			if not active("dorm"):return "先建合住宿舍"
			if staff_limit()>=14:return "床位已充足"
		"storage":
			if not active("barn"):return "先建谷仓"
		"skiff","cutter":
			if not active("pier"):return "先修好码头"
			if not sea.trip.is_empty():return "船已有安排"
			if id=="skiff" and (not sea.any_repair(0) or sea.outfitting!=0):return "完成近海工程后改装一次"
			if id=="cutter" and (not sea.any_repair(1) or not active("observatory") or not achieved("hall") or sea.outfitting!=1):return "需中海工程、测候台、会堂，限一次"
		"outpost":
			if not target in sea.islands or not sea.islands[target].deed:return "交付第二个家的定居委托"
			if sea.islands[target].outpost:return "这座岛已经建仓。"
			if not "7" in tasks.milestones and sea.islands.values().any(func(i):return i.outpost):
				return "先从第一座分岛仓成功运回两批货。"
		"canal":
			if not active("well"):return "需要引水井供水"
			if not target.begins_with("n") or int(target.substr(1)) not in layout.clearings:return "请选择已开垦的田"
			if target in farm.irrigated:return "已有支渠"
		"intake":
			if farm.irrigated.is_empty() or not active("well"):return "先接通一条支渠"
			if farm.intake>=12:return "水量已经足够"
	return ""

func expand(id:String,target:="") -> Dictionary:
	if eligible_teacher()!="":return C.fail(eligible_teacher())
	if not id in ["canal","outpost"]:target=""
	var err:=module_issue(id,target)
	if err!="":return C.fail(err)
	var spec:Dictionary=C.MODULES[id]
	var title:String=spec.name
	if id=="canal":title+=" · "+Fields.region_name(target)
	if id=="outpost":title+=" · "+sea.location(target).name
	return _reserve_project(id+":"+target,title,C.cost(spec),spec.work,{"kind":"module","module":id,"target":target})

func improvement(data:Dictionary) -> Dictionary:
	var where:Dictionary=layout.can_place("",data,false)
	if where.repair.is_empty():return C.fail("没有需要加固的软地基")
	var cost:={"cost":0,"stone":0}
	var light:=0
	var heavy:=0
	var changes:={}
	for p:Vector2i in where.repair:
		var g:=layout.grade(data.zone,p)
		var key:=layout.ground_key(data.zone,p)
		if g==1:light+=1
		if g+int(where.repair[p])>=3:heavy+=1
		changes[key]=g+int(where.repair[p])
	if heavy>0 and staff.best("营造")<2:return C.fail("重型地基需要营造 2 级")
	cost.cost=2*light+4*heavy
	cost.stone=light+2*heavy
	return {"ok":true,"cost":cost,"work":ceili(light/8.0)+ceili(heavy/4.0),"changes":changes}

func reinforce(data:Dictionary) -> Dictionary:
	if eligible_teacher()!="":return C.fail(eligible_teacher())
	var q:=improvement(data)
	if not q.ok:return q
	return _reserve_project("base","地基加固",q.cost,q.work,{"kind":"base","changes":q.changes})

func _release_missing(target:String) -> void:
	for k:String in staff.orders.keys():
		var o:Dictionary=staff.orders[k]
		if o.job=="construct" and o.get("target","")==target and not o.get("started",false):staff.orders.erase(k)

func cancel_project(id:String) -> Dictionary:
	if id not in projects:return C.fail("工程不在队列里")
	var p:Dictionary=projects[id]
	if p.held>0 or p.remaining<p.work:return C.fail("工程已动工，进度会保留到下次施工")
	if p.kind=="road":return tasks.cancel(self,id)
	if p.kind=="building":
		# A shift of an old camp may be reversed before work starts. If
		# another project has since cut its access, preserve it in storage.
		if not p.old.is_empty() and not layout.can_place(id,p.old).ok:
			layout.set_piece(id,{})
			layout.stored[id]=p.old
			notify("原址已无法放回，"+C.name_of(p.old.kind)+"保存在收纳里")
		else:layout.set_piece(id,p.old)
		if not p.stored.is_empty():layout.stored[id]=p.stored
	refund(p.escrow)
	projects.erase(id)
	_release_missing(id)
	return done("cancel","撤销"+p.name+"，材料与点数已返还")

func complete_project(id:String) -> Dictionary:
	if id not in projects:return C.fail("没有工程记录")
	var p:Dictionary=projects[id]
	if p.remaining>0:return C.fail("施工尚未完成")
	if p.kind=="building":
		var check:=layout.can_place(id,layout.pieces[id])
		if not check.ok:
			p.remaining=1
			return C.fail("工地需要清障 · "+check.message)
	projects.erase(id)
	_release_missing(id)
	match p.kind:
		"road":return tasks.finish(self,"P01")
		"lot":
			var lot:=int(p.lot)
			layout.clearings.append(lot)
			var group:="n"+str(lot)
			var blank:bool=p.get("prepare_only",false)==true
			if not blank:
				farm.unlock(group)
				for i in 16:
					var uid:=Board.field_id(lot,i)
					layout.pieces[uid]=Cropland.north_site(lot,i,int(p.turn),p.get("dense",false)==true)
					if not layout.bare(layout.pieces[uid]):layout.pieces[uid].erase("earth")
					if weather=="rainy" and minute>=360 and minute<1080:farm.plots[uid].wet=true
			else:
				ledger.affairs.append(Board.lot_name(lot)+" 已整地，可从北原图册自行圈田或种果树。")
			items.loam+=C.FRAME_LOAM
			ledger.affairs.append("北原开垦　·　筛出泥土 ×%d"%C.FRAME_LOAM)
			layout.reindex()
			if Board.lot_type(lot)==1:items.wood+=8
			if layout.clearings.size()==1:
				var line:="我们在"+Board.lot_name(lot)+"留了一片空地。" if blank else "我们把第一排田埂留在了"+Board.lot_name(lot)+"。"
				book.note("ST04",day,"两条北路",line+"现在能从这里一直看见来时的小路。")
		"building":
			investments[id]=p.price.duplicate()
			var kind:String=layout.pieces[id].kind
			var spec:Dictionary=C.BLOCKS[kind] if kind in C.BLOCKS else C.PROJECTS[id]
			if kind not in C.BLOCKS and not achieved(id):
				built[id]=day
				score=mini(100,score+int(spec.get("score",0)))
				if id=="kitchen":joy=mini(100,joy+6)
				if id=="barn":
					farm.unlock(Fields.HOME)
					for i in range(6,9):
						var field:="plot%d"%i
						if field in layout.pieces:layout.pieces[field].kind="soil"
						if field in layout.stored:layout.stored[field].kind="soil"
						if field in farm.plots:farm.plots[field].locked=false
						if field in stored_fields:stored_fields[field].locked=false
				if id=="hall":festival_story()
			if id=="glasshouse":farm.unlock(Fields.GLASS)
			layout.reindex()
		"module":
			modules[p.module]=int(modules.get(p.module,0))+1
			match p.module:
				"canal":farm.irrigated.append(p.target)
				"intake":farm.intake+=1
				"skiff":sea.outfitting=1
				"cutter":sea.outfitting=2
				"outpost":
					sea.docks_on(p.target)
					tasks.council.check(self)
			layout.revision+=1
		"base":
			layout.improved.merge(p.changes,true)
			layout.revision+=1
	ledger.affairs.append(p.name)
	tasks.check(self)
	return done("built",p.name+" 完成",{"target":id})

func festival_story() -> void:
	var pages:=[book._line("narrator","最后一面彩旗挂上了会堂。清晨，河面把整排屋顶的颜色带到下游。","festival"),
		book._line("ako_dress","第一天的空格，我总算知道要填什么了。","", "greet"),
		book._line("arisu_maid","老师，这是大家一起存下来的进度！","", "cheer","happy")]
	if not staff.drivers.is_empty():pages.append(book._line("narrator","第一张驾驶证的复印件上，签着"+C.name_of(staff.drivers[0])+"的名字。"))
	if not sea.records.is_empty():pages.append(book._line("narrator","相框里还有一张从"+sea.port_name(sea.records.back())+"带回来的海图。"))
	pages.append(book._line("hoshino","嗯……那就慢慢吃吧。明天的事，明天再一起想。"))
	book.log_scene("ST10",day,pages,"我们在新世界有了第一座会堂。")

func tractor_manufacture_issue() -> String:
	if eligible_teacher()!="":return eligible_teacher()
	if tractor:return "镇上的拖拉机已入库"
	if not active("smeltery"):return "需要能使用的冶炼房"
	if not active("shed"):return "需要农机棚存放拖拉机"
	return missing(C.cost(C.TRANSFORM.tractor))

func make_tractor() -> Dictionary:
	var problem:=tractor_manufacture_issue()
	if problem!="":return C.fail(problem)
	pay(C.cost(C.TRANSFORM.tractor))
	tractor=true
	layout.revision+=1
	return done("tractor","冶炼房已造好拖拉机，停入农机棚")

func removal_issue(id:String,clear_crop:=false) -> String:
	if id=="altar":return "星穗祭坛是固定的镇心"
	if not id in layout.pieces and not id in layout.stored:return "设施不存在"
	if id in projects:return "先完成或取消施工"
	if id=="pier" and not sea.trip.is_empty():return "有预约船次，请先取消或等船回港"
	if id=="market_hall" and market.stalls.has("3"):return "第四个摊位还有货品，请先收回。"
	if id=="fruit_house" and preserves.line:return "果坊正在加工，待出炉后再搬迁。可先撤回候做批次。"
	if id=="mine_station" and not mine.is_empty():return "矿车尚未归还"
	if id=="dorm" and staff.workers_in(day).size()>4+2*int(city.founded_day>0):return "今天的出勤人数仍需要这些床位"
	if id in orchard.trees and staff.field_locked(id):return "同学正在果园里工作，收工后才能移栽。"
	if id=="loan":return "借田在恢复自有田后自动归还"
	if id in farm.plots:
		if staff.field_locked(id):return "这一畦正在工作中"
		if farm.plots[id].crop!="" and not clear_crop:return "还有作物。可以先收获，或确认清除"
	for order:Dictionary in staff.orders.values():
		if id=="hall" and order.get("started",false) and order.job in lessons.ROLES:
			return "会堂正在上公开课，收工后再改动。"
		if order.get("started",false) and order.job=="seminar" and districts.relies_on(order.target,id):
			return "有同学正在实习，收工后再改动"
		if order.get("started",false) and order.job in NEEDS_STAFF.get(id,[]):
			if id=="glasshouse" and order.get("group","")!=Fields.GLASS:continue
			return "有人正在这里工作，收工后再改动"
	return ""

func fee(id:String,data:Dictionary) -> int:
	if not id in investments:return 0
	var start:Dictionary=layout.pieces.get(id,layout.stored.get(id,{}))
	if start.is_empty():return 0
	if layout.pieces.has(id) and start.zone==data.zone and Board.position(start).distance_to(Board.position(data))<.36:return 0
	return ceili(float(investments[id].get("cost",0))*.1)

func vehicle_order() -> Dictionary:
	for order:Dictionary in staff.orders.values():
		if order.get("started",false) and order.job in School.MACHINES:return order
	return {}

func driving_path() -> Track:
	var order:=vehicle_order()
	var track:Dictionary=order.get("drive",{})
	if track!=_active_drive:
		_active_drive=track.duplicate(true)
		_tractor_path.build(track)
	return _tractor_path

func occupied_lane(location:Dictionary) -> bool:
	return location.zone==Board.NORTH and location.kind not in ["tile","canal"] and driving_path().touches(Board.bounds(location))

func _reserved_by(id:String,data:Dictionary) -> String:
	if data.kind in C.BLOCKS and data.zone==Board.NORTH and not achieved("well"):return "先修复引水井，打通北原"
	if data.kind in C.TREES and not id in orchard.trees:
		var blocked:=orchard.unlock_issue(self,C.TREES[data.kind])
		if blocked!="":return blocked
	if occupied_lane(data):return "这里有正在作业的拖拉机，请保留返程路线至收工。"
	if data.kind=="six_paths" and not districts.all_done():return "在北原六站各完成首班实习后获得纪念图纸。"
	if data.kind=="island_light" and "shapes" not in tasks.council.stamps:return "在联岛议事中完成「六种风土」后解锁灯塔图纸。"
	if data.kind in tasks.news.PROGRAMS and not tasks.news.known.has(data.kind):return "先在委托栏完成对应的周工程。"
	if (data.kind in fairs.REWARDS or data.kind=="four_winds") and not data.kind in fairs.honors:return "需先在季节庆典中取得图纸。"
	var inlet:=Water.reserved(self,data)
	if inlet!="":return inlet
	var area:=Board.bounds(data)
	for task:String in projects:
		var work:Dictionary=projects[task]
		if task==id:continue
		if work.kind=="building" and not work.old.is_empty() and work.old.zone==data.zone and area.intersects(Board.bounds(work.old)):
			return "已为"+work.name+"的旧址保留，完工或撤销后可用。"
		if work.kind=="base":
			for x in range(area.position.x,area.end.x):
				for y in range(area.position.y,area.end.y):
					if layout.ground_key(data.zone,Vector2i(x,y)) in work.changes:return "地基仍在加固中，请收工后再放置。"
	return ""

func preview(id:String,data:Dictionary,route:=true) -> Dictionary:
	if data.get("kind","")=="cropland":
		if id!="":return C.fail("不能用大田替换已有设施。")
		return Cropland.quote(self,data,route)
	if not data.has_all(["zone","x","y","kind","turn"]) or data.zone not in [Board.HOME,Board.NORTH]:return C.fail("位置无效")
	if (not data.kind in Board.Profiles.PROFILES and not data.kind in Board.EXTRAS) or int(data.turn) not in [0,1,2,3]:return C.fail("图纸无效")
	var fill:=0
	if data.kind in ["soil","meadow"]:
		var src:Dictionary=layout.pieces.get(id,layout.stored.get(id,{}))
		var fit:=Soil.fit(layout,src,data)
		fill=fit.loam
		data=fit.site
	var result:=layout.can_place(id,data,route)
	result.fee=fee(id,data)
	result.loam=fill
	result.site=data
	result.price={"loam":fill} if fill>0 else {}
	var problem:=_reserved_by(id,data)
	if data.kind in ["soil","meadow"]:
		var sample:=Soil.inspect(self,id,data)
		result.bed=sample
		if not sample.ok and problem=="":problem=sample.message
		result.survey_ok=result.ok and problem==""
		if problem=="" and fill>items.loam:problem=missing({"loam":fill})
	if result.ok and problem!="":
		result.ok=false
		result.message=problem
	return result

func _count_permanent() -> int:
	var n:=0
	for id in farm.plots:
		var f:Dictionary=farm.plots[id]
		if id!="loan" and not f.locked and (id in layout.pieces or (f.group==Fields.GLASS and active("glasshouse"))):n+=1
	return n

## Only return stored frames to places that still pass today's survey. An
## occupied garden, a paved square and a removed frame are never overwritten.
func returnable_beds(zone:String) -> Dictionary:
	var moves:={}
	for id:String in layout.stored:
		var site:Dictionary=layout.stored[id]
		if site.zone!=zone or site.kind!="soil":continue
		var patch:=Board.bounds(site)
		var paved:=false
		for x in range(patch.position.x,patch.end.x):
			for y in range(patch.position.y,patch.end.y):
				if layout._floors[zone].has(Vector2i(x,y)):
					paved=true
					break
			if paved:break
		if paved:continue
		moves[id]=site.duplicate()
		if not plan_edit(moves).ok:moves.erase(id)
		if moves.size()>=16:break
	return moves

func reconcile_loan() -> void:
	if "loan" not in farm.plots or _count_permanent()==0:return
	if farm.plots.loan.crop!="" or staff.field_locked("loan"):return
	farm.plots.erase("loan")
	layout.set_piece("loan",{})
	farm.rev+=1
	notify("自有田已恢复，借田归还公社")

func loan_field() -> Dictionary:
	if eligible_teacher()!="":return C.fail(eligible_teacher())
	if "loan" in farm.plots:return C.fail("已借了一畦公田")
	if _count_permanent()>0:return C.fail("当前还有可用农田")
	var land:=Board.make("soil","north",Vector2i(22,109))
	layout.set_piece("loan",land)
	var row:=Fields.empty("loan",0)
	if not flags.has("offered") and not flags.has("transfer") and farm.count()==0:
		flags.transfer=true
		row.crop="wheat"
		row.trial=30.0
		row.trial_duration=30.0
	farm.plots.loan=row
	farm.rev+=1
	return done("loan","北原南口有一畦免费公田，收完最后一茬再归还")

func plan_edit(shifts:Dictionary={},pack:Array=[],draw:Array=[]) -> Dictionary:
	return Edit.quote(self,shifts,pack,draw)

func renovate(shifts:Dictionary={},pack:Array=[],draw:Array=[]) -> Dictionary:
	return Edit.commit(self,shifts,pack,draw)

func move(id:String,data:Dictionary) -> Dictionary:
	if eligible_teacher()!="":return C.fail(eligible_teacher())
	var problem:=removal_issue(id)
	if problem!="":return C.fail(problem)
	var original:Dictionary=layout.pieces.get(id,layout.stored.get(id,{}))
	if data.get("kind","")!=original.kind:return C.fail("不能在搬迁时变更图纸")
	var result:=preview(id,data)
	if not result.ok:return C.fail(result.message)
	if result.fee>points:return C.fail("搬迁需要 %d 点"%result.fee)
	pay({"cost":result.fee,"loam":result.loam})
	data=result.site
	if original.kind in ["soil","meadow"]:
		Soil.leave(self,id)
		rotation.relocate(id,result.bed.group)
		Soil.enter(self,id,data,result.bed)
	layout.set_piece(id,data)
	reconcile_loan()
	return done("move","%s已放到新位置"%C.name_of(original.kind),{"target":id,"fee":result.fee})

func decorate(data:Dictionary) -> Dictionary:
	if eligible_teacher()!="":return C.fail(eligible_teacher())
	var kind:String=data.get("kind","")
	if kind=="cropland":return Cropland.plant(self,data)
	if kind in C.TREES:return orchard.place(self,data)
	if kind not in C.DECOR and kind not in ["soil","bridge"]:return C.fail("没有这种装饰")
	if kind=="bridge" and (layout.pieces.has("bridge") or layout.stored.has("bridge")):return C.fail("请移动已有的桥")
	var result:=preview("",data)
	if not result.ok:return C.fail(result.message)
	var cost:=int(C.DECOR.get(kind,0))
	if points<cost:return C.fail("布置需要 %d 点"%cost)
	pay({"cost":cost,"loam":result.loam})
	data=result.site
	var id:="bridge" if kind=="bridge" else layout.uid()
	if kind=="soil":Soil.enter(self,id,data,result.bed)
	layout.set_piece(id,data)
	reconcile_loan()
	return done("decorate","放下"+C.name_of(kind),{"target":id})

func retrofit_fields(group:String) -> Dictionary:
	return Cropland.retrofit(self,group,true)

func retrofit_plan(group:String) -> Dictionary:
	return Cropland.retrofit_plan(self,group)

func retrofit_plots(group:String,selected:Array,expected:Dictionary={}) -> Dictionary:
	return Cropland.retrofit_selected(self,group,selected,true,expected)

func order_loam(packs:=1) -> Dictionary:
	if eligible_teacher()!="":return C.fail(eligible_teacher())
	if packs<1 or packs>16:return C.fail("一次可订购 1 至 16 袋。")
	var fee_:int=C.SOIL_PRICE*packs
	if points<fee_:return C.fail("订购泥土需要 %d 点。"%fee_)
	pay({"cost":fee_})
	items.loam+=C.FRAME_LOAM*packs
	return done("loam","泥土入仓 ×%d　·　花费 %d 点"%[packs*C.FRAME_LOAM,fee_])

func returns_for(id:String) -> Dictionary:
	var receipt:Dictionary=investments.get(id,{})
	var qty:={}
	for key in ["wood","stone"]:
		var n:=floori(float(receipt.get(key,0))*.60)
		if n>0:qty[key]=n
	return qty

func remove(id:String,store:=true,clear_crop:=false) -> Dictionary:
	if eligible_teacher()!="":return C.fail(eligible_teacher())
	var reason:=removal_issue(id,clear_crop)
	if reason!="":return C.fail(reason)
	if store and not id in layout.pieces:return C.fail("已经收纳")
	var data:Dictionary=layout.pieces.get(id,layout.stored.get(id,{})).duplicate()
	if id=="bridge" and layout.pieces.has(id):
		var safety:=layout.routing(id,{},Board.HOME)
		if safety.message!="":return C.fail(safety.message)
	var back:={}
	if data.kind in C.TREES:orchard.remove_tree(id,store)
	if data.kind in ["meadow","soil"]:
		Soil.leave(self,id)
		rotation.removed(id,store)
		if store:
			var p:Dictionary=farm.plots[id]
			stored_fields[id]=Fields.empty(p.group,p.index,p.locked)
		else:stored_fields.erase(id)
		farm.plots.erase(id)
		pending_retire.erase(id)
		farm.rev+=1
	if store:
		layout.pieces.erase(id)
		layout.stored[id]=data
		layout.reindex()
	else:
		back=returns_for(id)
		grant(back)
		investments.erase(id)
		city.forget(id)
		if id=="dorm":modules.erase("beds")
		if id=="barn":modules.erase("storage")
		layout.set_piece(id,{})
	var msg:=C.name_of(data.kind)+("已收纳" if store else "已拆除")
	if not back.is_empty():msg+=" · 返还 "+C.pretty(back)
	if _count_permanent()==0 and not "loan" in farm.plots:notify("菜园已腾空。需要时可在祭坛借用公田。")
	return done("remove",msg,{"target":id,"back":back})

func retire(id:String) -> Dictionary:
	if not id in farm.plots or id=="loan" or farm.plots[id].group==Fields.GLASS:return C.fail("无法预约")
	if id in pending_retire:
		pending_retire.erase(id)
		return done("retire","已取消退耕预约")
	if farm.plots[id].crop=="":return remove(id)
	pending_retire.append(id)
	return done("retire","这畦末收后会收起田框")
