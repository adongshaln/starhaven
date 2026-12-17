extends RefCounted
## A standing crop sequence is advice, independent of the staff rota. Each
## bed advances after its own final harvest or a genuinely empty fallow day.
## Signing a plan never bills seeds, books a shift, or changes a planted bed.
const C=preload("res://scripts/settlement/Charter.gd")
const F=preload("res://scripts/settlement/Fields.gd")
const REST:="fallow"
const MAX_STEPS:=6
var plans:Dictionary={}
var revision:=0

static func valid_group(group:String) -> bool:
	if F.Board.local_group(group) or group=="glass":return true
	if not group.begins_with("n") or not group.substr(1).is_valid_int():return false
	var i:=int(group.substr(1))
	return i>=0 and i<24 and "n"+str(i)==group

static func title(crop:String) -> String:
	return "休耕" if crop==REST else C.name_of(crop)

static func formula(steps:Array) -> String:
	var chain:=PackedStringArray()
	for crop in steps:chain.append(title(crop))
	return " → ".join(chain)

static func accessible(t,group:String) -> bool:
	return valid_group(group) and not (group=="glass" and not t.active("glasshouse")) and not t.farm.members(group).is_empty()

static func draft(steps:Array,cycle:bool,bridge:bool,date:int) -> Dictionary:
	return {"steps":steps.duplicate(),"cycle":cycle,"bridge":bridge,"made":date,"beds":{}}

static func valid_steps(steps:Variant) -> bool:
	if not steps is Array or steps.is_empty() or steps.size()>MAX_STEPS:return false
	for crop in steps:
		if not crop is String or (crop!=REST and crop not in C.CROPS):return false
	return true

static func same(plan:Dictionary,other:Dictionary) -> bool:
	return not plan.is_empty() and plan.steps==other.steps and plan.cycle==other.cycle and plan.bridge==other.bridge

func set_plan(t,groups:Array,steps:Array,cycle:=true,bridge:=false) -> Dictionary:
	if t.eligible_teacher()!="":return C.fail(t.eligible_teacher())
	if not valid_steps(steps):return C.fail("每份计划可安排一到六步。")
	if not groups or groups.size()>26+F.Board.BANKS.size():return C.fail("请勾选要种的田区。")
	var targets:=[]
	for g in groups:
		if not g is String or not accessible(t,g) or g in targets:return C.fail("请检查田区，收起的田和借田不能登记。")
		targets.append(g)
	var rule:=draft(steps,cycle,bridge,t.day)
	var changed:=0
	for g:String in targets:
		if same(plans.get(g,{}),rule):continue
		plans[g]=rule.duplicate(true)
		changed+=1
	if changed==0:return {"ok":true,"changed":0,"message":"计划相同，各畦的进度照旧。"}
	revision+=1
	return t.done("rotation","已为 %d 处田区记下种植顺序。已有作物先收完，尚未花费种子点数。"%changed,{"changed":changed})

func cancel(t,group:String) -> Dictionary:
	if t.eligible_teacher()!="":return C.fail(t.eligible_teacher())
	if group not in plans:return C.fail("这里没有轮作计划。")
	plans.erase(group)
	revision+=1
	var row:Dictionary=t.office.settings.get("groups",{}).get(group,{})
	var change:="田里的作物照常生长。"
	if row.get("mode","")=="calendar":
		row.mode="gather"
		t.office.plan_version+=1
		change="共管改为收获和补浇，已开工的班次照旧。"
	return t.done("rotation",F.region_name(group)+"已取消轮作。"+change)

static func state(plan:Dictionary,id:String) -> Dictionary:
	return plan.beds.get(id,{"step":0,"planted":0})

static func target(plan:Dictionary,row:Dictionary) -> String:
	if plan.is_empty():return ""
	var n:int=plan.steps.size()
	if row.step>=n and not plan.cycle:return ""
	return plan.steps[int(row.step)%n]

static func wanted(plan:Dictionary,row:Dictionary,day:int,crop_unlocked:bool,inside:bool) -> String:
	var crop:=target(plan,row)
	if crop=="" or crop==REST:return ""
	if crop_unlocked and (inside or C.season(day) in C.CROPS[crop]["in"]):return crop
	return "wheat" if plan.bridge else ""

func next_seed(t,id:String) -> String:
	if id not in t.farm.plots:return ""
	var p:Dictionary=t.farm.plots[id]
	if p.locked or p.crop!="" or not p.group in plans:return ""
	if p.group=="glass" and not t.active("glasshouse"):return ""
	var plan:Dictionary=plans[p.group]
	var row:=state(plan,id)
	var next:=target(plan,row)
	return wanted(plan,row,t.day,t.farm.unlocked(t,next),p.group=="glass")

func eligible(t,group:String,wet_only:=false,check_locks:=true) -> Dictionary:
	var batches:={}
	if group not in plans:return batches
	for id:String in t.farm.members(group):
		var crop:=next_seed(t,id)
		if crop=="" or (check_locks and t.staff.field_locked(id)):continue
		if wet_only and not t.farm.plots[id].wet and (group=="glass" or t.weather!="rainy"):continue
		if crop not in batches:batches[crop]=[]
		batches[crop].append(id)
	return batches

func explain(t,id:String) -> String:
	if not id in t.farm.plots:return ""
	var plot:Dictionary=t.farm.plots[id]
	if not plot.group in plans:return ""
	var plan:Dictionary=plans[plot.group]
	var row:=state(plan,id)
	var crop:=target(plan,row)
	if crop=="":return "已完成本轮，留空等新安排。"
	var tag:="第 %d 步　"%[1+int(row.step)%plan.steps.size()]
	if row.planted:return tag+title(crop)+("二采中" if plot.second else "已种，收完再换茬")
	if plot.crop!="":return tag+"收完"+title(plot.crop)+"再"+("休耕" if crop==REST else "种"+title(crop))
	if crop==REST:
		return tag+("今天留空，午夜完成休耕" if plot.fallow else "今天不足整日，从明天起休耕一天")
	var err:String=t.farm.seed_issue(t,crop,plot.group)
	if err!="":return tag+"等"+title(crop)+("，可先种小麦" if plan.bridge else "，暂时留空")+"。"+err
	return tag+"下一茬种"+title(crop)

func _advance(t,group:String,id:String,plan:Dictionary,row:Dictionary) -> void:
	row.step+=1
	row.planted=0
	plan.beds[id]=row
	revision+=1
	if row.step%plan.steps.size()==0 and not t.book.has("cycle/"+group):
		t.book.note("cycle/"+group,t.day,F.region_name(group)+"的第一轮",t.farm.field_name(id)+"先完成了"+formula(plan.steps)+"。")
		t.notify(F.region_name(group)+"第一畦完成轮作。")

func worked(t,info:Dictionary) -> void:
	if plans.is_empty() or info.kind not in ["sow","harvest"] or not info.plot in t.farm.plots:return
	var p:Dictionary=t.farm.plots[info.plot]
	if p.group not in plans:return
	var plan:Dictionary=plans[p.group]
	var row:=state(plan,info.plot)
	var next:=target(plan,row)
	if info.kind=="sow":
		# A deliberate detour (including a winter wheat bridge) does not
		# consume a step or lock the player out of planting by hand.
		row.planted=t.day if info.crop==next else 0
		plan.beds[info.plot]=row
		revision+=1
	elif p.crop=="" and row.planted>0 and info.crop==next:
		_advance(t,p.group,info.plot,plan,row)

func before_midnight(t) -> void:
	for group:String in plans:
		var plan:Dictionary=plans[group]
		if REST not in plan.steps or (group=="glass" and not t.active("glasshouse")):continue
		for id:String in t.farm.members(group):
			var p:Dictionary=t.farm.plots[id]
			if p.crop!="" or not p.fallow:continue
			var row:=state(plan,id)
			if target(plan,row)==REST:_advance(t,group,id,plan,row)

func relocate(id:String,new_group:String) -> void:
	# Within the same region a numbered frame keeps its next instruction.
	# Between regions it joins the destination plan at the first step.
	for group:String in plans:
		if group==new_group:continue
		if plans[group].beds.erase(id):revision+=1

func removed(id:String,stored:bool) -> void:
	for plan:Dictionary in plans.values():
		if id not in plan.beds:continue
		if stored:plan.beds[id].planted=0
		else:plan.beds.erase(id)
		revision+=1

func save() -> Dictionary:
	return plans.duplicate(true)

func restore(data:Dictionary) -> void:
	plans=data.duplicate(true)
	for group:String in plans:
		var plan:Dictionary=plans[group]
		plan.made=int(plan.made)
		for row:Dictionary in plan.beds.values():
			row.step=int(row.step)
			row.planted=int(row.planted)
	revision+=1
