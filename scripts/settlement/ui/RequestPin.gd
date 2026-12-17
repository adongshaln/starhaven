extends RefCounted

## A bookmark belongs to this play session. Check the serial as well as the
## code: a withdrawn request can be accepted again with the same code.
const C=preload("res://scripts/settlement/Charter.gd")
const Jobs=preload("res://scripts/settlement/Commissions.gd")
var code:=""
var serial:=-1

func clear() -> void:
	code=""
	serial=-1

func get_request(t) -> Dictionary:
	if code=="":return {}
	var item:Dictionary=t.tasks.accepted.get(code,{})
	if item.is_empty() or item.get("serial",0)!=serial:
		clear()
		return {}
	return item

func toggle(t,id:String) -> void:
	if get_request(t).get("code","")==id or not t.tasks.accepted.has(id):clear()
	else:
		code=id
		serial=t.tasks.accepted[id].get("serial",0)

static func when(data:Dictionary,t,short:=false) -> String:
	if not data.until:return "长期心愿" if data.wish else "长期工程"
	var days:int=data.until-t.day
	if days<=0:return "今天 22:00 前"
	if days==1:return "明天 22:00 前"
	if short:return "还剩 %d 天"%days
	return C.date(data.until)+" 22:00 前"

static func meter(data:Dictionary,t) -> Array:
	var goal:=int(data.get("need",0))
	if data.code=="W02":goal=4
	var done:=mini(int(data.earned),goal)
	var remain:=0
	var have:=0
	var total:=0
	var packed:=0
	var is_free:bool=not data.has("activity")
	for item:String in data.cost:
		var placed:=int(data.paid.get(item,0))
		total+=int(data.cost[item])
		packed+=placed
		var diff:=maxi(0,int(data.cost[item])-placed)
		remain+=diff
		have+=mini(diff,t.available(item,is_free))
	if data.code in t.projects:return [0,1,"派同学完成施工"]
	if data.code=="W03":
		var why:String=t.class_issue(data.who)
		return [int(why==""),1,"去教室见面" if why=="" else "下午留出休息班"]
	if Jobs.Council.transport(data.code) and t.sea.trip.get("project","")==data.code:
		var at_sea:bool=t.sea.trip.at_sea
		return [1,1,"物资已装船 · "+("在途" if at_sea else "待出航")]
	if done<goal:
		var label:String="照料" if data.code=="W02" else "活动"
		return [done,goal,"%s %d / %d"%[label,done,goal]]
	if remain>0:
		var copy:="备齐 %d / %d"%( [have+packed,total] )
		if packed:copy="装箱 %d / %d"%[packed,total]
		if have==remain:copy="物资备齐，可装船" if Jobs.Council.transport(data.code) else "物资备齐，可交付"
		return [packed+have,total,copy]
	return [1,1,"可签收"]

static func detail(data:Dictionary,t) -> String:
	var code_:String=data.code
	if code_=="W03":
		var why:String=t.class_issue(data.who)
		return why if why!="" else "去教室找"+C.name_of(data.who)+"，需要 30 分钟。"
	if code_=="W02":return "请%s照料田地　%d / 4 畦"%[C.name_of(data.who),mini(4,data.earned)]
	if code_ in t.projects:return "物资交齐，去班表安排施工。"
	if Jobs.Council.transport(code_) and t.sea.trip.get("project","")==code_:
		return meter(data,t)[2]+"，去码头查看。"
	if data.earned<data.get("need",0):return data.goal+"　%d / %d"%[data.earned,data.need]
	var remaining:Dictionary=t.tasks.balance(code_)
	var needed:Dictionary={}
	for item:String in remaining:
		var diff:int=remaining[item]-t.available(item,not data.has("activity"))
		if diff>0:needed[item]=diff
	if needed:
		if code_=="W01" and data.paid.is_empty() and "carrot" in remaining and t.farm.quantity("wheat")>=2:return "还缺胡萝卜，也能用两份小麦交付。"
		return "还缺 "+C.pretty(needed,"、")
	return str(meter(data,t)[2])+"。点标题查看委托。"
