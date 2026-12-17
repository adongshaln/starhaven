extends RefCounted

## A comparison of planting rules, distinct from the scheduled labour forecast.
## Assume timely harvest and sowing, current buildings, seed budget available,
## and sale of only this region's new produce. Reuse the real field transitions,
## water allocator and two-tier prices inside a private copy of this town.
const C=preload("res://scripts/settlement/Charter.gd")
const T=preload("res://scripts/settlement/Town.gd")
const R=preload("res://scripts/settlement/Rotation.gd")
const Outlook=preload("res://scripts/settlement/Outlook.gd")
const TOTALS:=["count","seed_cost","water","grown","missed","fallow","waiting","gross","good","excellent","sown"]
const PERIOD:=14

static func _totals() -> Dictionary:
	var report:={}
	for code in TOTALS:report[code]=0
	return report

static func _roll(t:T) -> void:
	t.rotation.before_midnight(t)
	t.farm.midnight(t)
	t.day+=1
	t.minute=0.
	t.farm.new_prices(t)

static func _harvest(t:T,id:String,d:Dictionary,log:Dictionary) -> void:
	var info:=t.farm.apply_job(t,id,"harvest","")
	if not info.ok:return
	t.rotation.worked(t,info)
	var key:String=info.crop
	if not key in d.outputs:d.outputs[key]=[0,0,0]
	d.outputs[key][info.quality]+=int(info.n)
	d.count+=int(info.n)
	if info.quality==2:d.excellent+=int(info.n)
	elif info.quality==1:d.good+=int(info.n)
	log.pick=key
	log.grade=info.quality
	log.units=info.n

static func _plant(t:T,id:String,d:Dictionary,log:Dictionary) -> void:
	var p:Dictionary=t.farm.plots[id]
	var plan:Dictionary=t.rotation.plans[p.group]
	var row:=R.state(plan,id)
	var ahead:=R.target(plan,row)
	var seed:=t.rotation.next_seed(t,id)
	if seed=="":
		if ahead==R.REST:
			log.rest=true
			if p.fallow:d.fallow+=1
		elif ahead!="":
			d.waiting+=1
			log.wait=ahead
		return
	var info:=t.farm.apply_job(t,id,"sow",seed,"",false,true)
	if not info.ok:return
	t.rotation.worked(t,info)
	d.seed_cost+=int(C.CROPS[seed].seed)
	d.sown+=1
	d.seeds[seed]=int(d.seeds.get(seed,0))+1
	log.plant=seed
	log.bridge=seed!=ahead

static func _fill_water(t:T,id:String,d:Dictionary,log:Dictionary,supplement:bool) -> void:
	var p:Dictionary=t.farm.plots[id]
	if p.crop=="" or p.ready:return
	if not p.wet:
		d.water+=1
		if supplement:t.farm.apply_job(t,id,"water","")
		log.dry=not p.wet
	if not p.wet:d.missed+=1
	else:d.grown+=1

static func _day(t:T,group:String,entries:Array,through:int,supplement:bool) -> Dictionary:
	var d:=_totals()
	d.merge({"date":t.day,"outputs":{},"seeds":{},"beds":{},"preferred":t.farm.preferred,"fertility":0})
	d.weather=(t.weather if t.minute>=360. else t.forecast(t.day)) if t.day<=through else ""
	# Beyond the visible forecast the dry case cannot leak tomorrow's rain.
	t.weather=d.weather if d.weather!="" else "sunny"
	if t.minute<360.:
		t.minute=360.
		t.farm.morning(t)
	# Starter plots are the only minute-based crop. Resolve the initial trial
	# first, using the remaining portion of the daytime window.
	var trials:=false
	for id:String in entries:
		var p:Dictionary=t.farm.plots[id]
		if p.trial>0. and not p.ready:
			trials=true
			_fill_water(t,id,d,{},supplement)
	if trials:t.farm.advance_trials(1080.-t.minute)
	for id:String in entries:
		var log:={}
		var p:Dictionary=t.farm.plots[id]
		if p.ready:_harvest(t,id,d,log)
		if p.crop=="":_plant(t,id,d,log)
		if p.trial<0.:_fill_water(t,id,d,log,supplement)
		log.crop=p.crop
		log.second=p.second
		log.step=R.state(t.rotation.plans[group],id).step
		d.beds[id]=log
	# Already sold units still use today's shared quota. Existing warehouse
	# stock is excluded so it cannot masquerade as revenue from this plan.
	for crop:String in d.outputs:
		var buckets:Array=d.outputs[crop]
		t.farm.storage[crop]=buckets.duplicate()
		t.farm.reserves[crop]=0
		var sale:=t.farm.offer(crop,int(buckets[0]+buckets[1]+buckets[2]))
		d.gross+=int(sale.payment)
	d.net=d.gross-d.seed_cost
	t.farm.close_fields(t)
	_roll(t)
	for id:String in entries:
		var p:Dictionary=t.farm.plots[id]
		d.beds[id].soil=int(p.fertility)
		d.fertility+=int(p.fertility)
	return d

# The well serves the greenhouse and the garden from a shared pool. Each
# northern district has its own allocation. Preserve the complete canal order
# and physical site map (both affect access), but only iterate competing beds.
static func _isolate_supply(t:T,group:String) -> void:
	var linked:=["garden","glass"]+T.Board.BANKS.keys() if T.Board.local_group(group) or group=="glass" else [group]
	var relevant:={}
	for id in t.farm.plots:
		if t.farm.plots[id].group in linked:relevant[id]=t.farm.plots[id]
	t.farm.plots=relevant
	t.farm.sprinklers=t.farm.sprinklers.filter(func(u):return u.group in linked)
	for g in t.rotation.plans.keys():
		if g not in linked:t.rotation.plans.erase(g)

static func _simulate(source:T,group:String,order:Dictionary,supplement:bool,days:int) -> Dictionary:
	var clock:=Outlook.fork(source)
	var t:T=clock.township
	var report:=_totals()
	var entries:=t.farm.members(group)
	var through:=source.day+source.districts.range_days(source)
	report.merge({"ok":true,"days":[],"crops":{},"cash_needed":0,"balance":0,"area":entries.size(),"first":0,
		"through":through,"start":source.day,"from_minute":source.minute,"pending":false,"initial":0,"final":0,"ripe_tomorrow":0})
	var current:Dictionary=t.rotation.plans.get(group,{})
	if not R.same(current,order):
		t.rotation.plans[group]=R.draft(order.steps,order.cycle,order.bridge,t.day)
	# Finish an already-started shift on the real clock before evaluating
	# land it holds. Do not bill its harvest to the proposed next planting.
	for id in entries:
		if not t.staff.field_locked(id):continue
		report.pending=true
		clock.jump_to_hour(12. if t.minute<720. else 18.)
		break
	_isolate_supply(t,group)
	if t.minute>=1080.:_roll(t)
	entries=t.farm.members(group)
	report.area=entries.size()
	report.start=t.day
	report.from_minute=maxf(360,t.minute)
	for id in entries:report.initial+=int(t.farm.plots[id].fertility)
	for i in days:
		var d:=_day(t,group,entries,through,supplement)
		report.days.append(d)
		if report.first==0 and d.count>0:report.first=d.date
		report.cash_needed=maxi(report.cash_needed,int(d.seed_cost)-int(report.balance))
		report.balance+=int(d.net)
		report.final=d.fertility
		for code in TOTALS:report[code]+=int(d[code])
		for crop in d.outputs:
			var arr:Array=d.outputs[crop]
			report.crops[crop]=int(report.crops.get(crop,0))+int(arr[0]+arr[1]+arr[2])
	report.ripe_tomorrow=t.farm.ready_count(group)
	report.net=report.gross-report.seed_cost
	clock.free()
	return report

static func compare(source:T,group:String,order:Dictionary,days:=PERIOD) -> Dictionary:
	if not R.accessible(source,group):return C.fail("这里暂时没有可用田畦。")
	if not R.valid_steps(order.get("steps")) or not order.get("cycle") is bool or not order.get("bridge") is bool:return C.fail("请先选好种植顺序。")
	if days<1 or days>PERIOD:return C.fail("最多推演十四天。")
	var wet:=_simulate(source,group,order,true,days)
	var dry:=wet.duplicate(true) if wet.water==0 else _simulate(source,group,order,false,days)
	return {"ok":true,"tended":wet,"passive":dry,"message":""}
