extends "res://scripts/settlement/FieldWork.gd"

const SPRAYS:=Water.TYPES
const PREVIOUS_HEAD:={"spray4":"","spray8":"spray4","spray16":"spray8"}

func _spray_slots(group:String,job:String,vertical:bool) -> Array:
	return Water.slots(group,job,vertical)

func installing(group:String) -> bool:
	for current:Dictionary in staff.orders.values():
		if current.get("started",false) and current.job in SPRAYS and current.group==group:return true
	return false

func _candidate(unit:Dictionary,seen:Array,previous:String) -> Dictionary:
	var reason:=Water.inlet_issue(layout,unit)
	if reason!="":return C.fail(reason)
	var consumed:=[]
	var saved:=[]
	var box:=Water.rect(unit)
	for other:Dictionary in seen:
		if other.get("stored",false) or other.group!=unit.group:continue
		if Water.physical_key(other)==Water.physical_key(unit):return C.fail("这个田角已有设备")
		if not box.encloses(Water.rect(other)):continue
		if previous==other.type and consumed.is_empty():consumed.append(other)
		elif Water.RANK[other.type]<Water.RANK[unit.type]:saved.append(other)
	if previous!="" and consumed.is_empty():return C.fail("覆盖区内需要一套已安装的"+C.name_of(previous))
	var additions:=0
	var targets:=[]
	for id in farm.members(unit.group):
		if not Water.serves(layout,unit,farm.plots[id],id):continue
		targets.append(id)
		var old:=false
		for other:Dictionary in seen:
			if not Water.serves(layout,other,farm.plots[id],id):continue
			old=true
			break
		if not old:additions+=1
	if targets.is_empty():return C.fail("接口范围内没有可耕种的田畦")
	if additions==0 and previous=="":return C.fail("范围里的田畦已经有喷头覆盖")
	return {"ok":true,"consumed":consumed,"saved":saved,"targets":targets}

func spray_plan(order:Dictionary,design:=false) -> Dictionary:
	var group:String=order.get("group","garden")
	var job:String=order.get("job","")
	if job not in SPRAYS:return C.fail("未知水利设备")
	if not farm.beds(self,group):return C.fail("先接通井和支渠，或扩建取水口")
	if group=="glass" and not active("glasshouse"):return C.fail("请先放回温室")
	if installing(group):return C.fail("同一块地已有安装班")
	var vertical:bool=order.get("vertical",false)
	var all:=_spray_slots(group,job,vertical)
	var at:=int(order.get("index",-1))
	if all.is_empty():return C.fail("这片土地没有适配的接口")
	if at>=all.size() or at< -1:return C.fail("请重新选取接口")
	var how_many:=clampi(int(order.get("count",1)),1,2 if job=="spray4" else 1)
	var units:=[]
	var consumed:=[]
	var stored:=[]
	var cost:={}
	var price:=C.cost(C.TRANSFORM[job])
	var previous:String=PREVIOUS_HEAD[job]
	var reason:="没有可用的田角"
	var date:=maxi(day,int(order.get("day",day)))+1
	var live:=farm.sprinklers.duplicate()
	for offset in all.size():
		var index:=(maxi(0,at)+offset)%all.size()
		var loc:Vector2i=all[index]
		var u:=Water.unit(group,job,loc,vertical,date)
		var result:=_candidate(u,live,previous)
		if not result.ok:
			reason=result.message
			if at>=0 and offset==0:return C.fail(reason)
			continue
		var need:=cost.duplicate()
		for k in price:need[k]=int(need.get(k,0))+int(price[k])
		if not design and missing(need)!="":
			if units.is_empty():return C.fail(missing(need))
			break
		cost=need
		units.append(u)
		consumed.append_array(result.consumed)
		stored.append_array(result.saved)
		live=Water.handle_replacements(live,result.consumed,result.saved,[u])
		if units.size()>=how_many:break
	if units.is_empty():return C.fail(reason)
	var change:=Water.difference(self,farm.sprinklers,live,group,date)
	var text:="%s · 晴天新增 %d 畦"%[C.pretty(cost),change.affected.size()]
	if not stored.is_empty():text+="，收回 %d 套旧设备"%stored.size()
	return {"ok":true,"units":units,"remove":consumed,"stow":stored,"cost":cost,"affected":change.affected,
		"report":change,"after":live,"message":text,"budget":missing(cost)}

func _device_error(i:int) -> String:
	if eligible_teacher()!="":return eligible_teacher()
	if i<0 or i>=farm.sprinklers.size():return "找不到这套设备"
	if installing(farm.sprinklers[i].group):return "这片田正在安装设备，收工后再调整"
	return ""

func _pipes_changed() -> void:
	farm.gear_revision+=1
	farm.rev+=1

func configure_head(i:int,action:String) -> Dictionary:
	var err:=_device_error(i)
	if err!="":return C.fail(err)
	var unit:Dictionary=farm.sprinklers[i]
	if unit.get("stored",false):return C.fail("先把设备放回田边")
	match action:
		"stow":
			unit.on=false
			unit.stored=true
		"priority":unit.priority=not unit.get("priority",false)
		"toggle":unit.on=not unit.get("on",true)
		_:return C.fail("无效操作")
	_pipes_changed()
	var message:="次晨启用" if unit.on else "已关阀，今天的水分不变"
	if action=="priority":message="优先为这一组田供水" if unit.priority else "已恢复按成熟时间分水"
	if action=="stow":message="喷头已收回，可以免费重新布置"
	return done("spray",message)

func toggle_spray(index:int) -> Dictionary:
	return configure_head(index,"toggle")

func rewire(i:int,group:String,index:int,vertical:bool,apply:=false) -> Dictionary:
	var err:=_device_error(i)
	if err!="":return C.fail(err)
	if installing(group):return C.fail("目标田有安装班，收工后再调整")
	var old:Dictionary=farm.sprinklers[i]
	var slots:=Water.slots(group,old.type,vertical)
	if index<0 or index>=slots.size():return C.fail("该田角不适用")
	if not group in farm.groups():return C.fail("请放回田框后再移装")
	var u:=Water.unit(group,old.type,slots[index],vertical,day+1)
	u.priority=old.get("priority",false)
	var issue:=Water.inlet_issue(layout,u)
	if issue!="":return C.fail(issue)
	if not farm.beds(self,group):return C.fail("先接上水源")
	for j in farm.sprinklers.size():
		var other:Dictionary=farm.sprinklers[j]
		if other.get("stored",false) or Water.physical_key(other)!=Water.physical_key(u):continue
		if j==i:return C.fail("选择另一处接口或旋转设备")
		return C.fail("这个田角已经有设备")
	var useful:=false
	for id in farm.members(group):
		if Water.serves(layout,u,farm.plots[id],id):useful=true;break
	if not useful:return C.fail("这里没有可覆盖的田畦")
	var proposed:=farm.sprinklers.duplicate()
	proposed[i]=u
	var change:=Water.difference(self,farm.sprinklers,proposed,group,day+1)
	var label:="移装后新增 %d 畦，另有 %d 畦失去覆盖"%[change.affected.size(),change.lost.size()]
	if not apply:return {"ok":true,"report":change,"after":proposed,"message":label,"cost":{},"units":[u],"remove":[],"stow":[]}
	farm.sprinklers=proposed
	_pipes_changed()
	return done("spray",label+"。次日清晨生效。")

func prioritize_canal(group:String) -> Dictionary:
	if eligible_teacher()!="":return C.fail(eligible_teacher())
	if not group in farm.irrigated:return C.fail("支渠未建成")
	if farm.irrigated.front()==group:return C.fail("已经最先供水")
	for id in farm.irrigated:
		if installing(id):return C.fail("有安装班正在接水，请收工后再切换。")
	farm.irrigated.erase(group)
	farm.irrigated.push_front(group)
	_pipes_changed()
	return done("spray",Fields.region_name(group)+"次日优先通水")
