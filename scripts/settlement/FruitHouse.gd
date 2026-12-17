extends RefCounted
## One physical work line. The queue owns the exact fruit lots from order time.
## A wait can be canceled, processing has to finish, and an idle workshop cannot
## retroactively work through yesterday's bells.
const C=preload("res://scripts/settlement/Charter.gd")
const LIMIT:=3
const BATCHES:={
	"cherry_jam":{"crop":"cherry","minutes":210,"need":{"cherry":3,"wood":1},"dish":"jam_roll","task":"小火收汁","label":"红樱果酱"},
	"peach_jar":{"crop":"peach","minutes":300,"need":{"peach":3,"wood":1},"dish":"peach_bowl","task":"热封入罐","label":"蜜桃罐头"},
	"apple_ring":{"crop":"apple","minutes":420,"need":{"apple":3,"wood":1},"dish":"apple_stew","task":"慢烘果圈","label":"苹果干"},
	"citrus_tea":{"crop":"mandarin","minutes":240,"need":{"mandarin":3,"wood":1},"dish":"citrus_pot","task":"浸出橘香","label":"蜜橘露"}
}
var line:Array=[]
var book:Dictionary={}
var reports:Array=[]
var serial:=0
var completed:=0
var tolerance:Dictionary={}
var latest:=0
var rev:=0

static func duration(time:float) -> String:
	var n:=ceili(time)
	if n<60:return "%d 分钟"%n
	return "%d 小时"%floori(n/60.)+(" %d 分"%(n%60) if n%60 else "")

static func time_label(time:float) -> String:
	var n:=ceili(time)
	return C.date(1+floori(n/1440.))+" "+C.clock(n%1440)

func workload() -> float:
	var waiting:=.0
	for row:Dictionary in line:waiting+=float(row.left)
	return waiting

func plan(t,id:String,high:=false,auto:=false) -> Dictionary:
	if not id in BATCHES:return C.fail("没有这种果品。")
	if not t.active("fruit_house"):return C.fail("先建好林间果坊。")
	if not auto and t.eligible_teacher()!="":return C.fail(t.eligible_teacher())
	if line.size()>=LIMIT:return C.fail("三个位置已经排满。")
	var rule:Dictionary=BATCHES[id]
	var error:String=t.missing(rule.need)
	if error!="":return C.fail(error)
	var choice:Dictionary=t.farm.quote(rule.crop,rule.need[rule.crop],high)
	if not choice.ok:return choice
	var score:int=choice.parts[1]+2*choice.parts[2]
	var count:=3 if score>=4 else 2
	return {"ok":true,"id":id,"minutes":rule.minutes,"till":t.total_time()+workload()+rule.minutes,"parts":choice.parts,"n":count,
		"message":("高品质原料，多装一份。" if count==3 else "常规装量。"),"quality":score}

func enqueue(t,id:String,high:=false,auto:=false) -> Dictionary:
	var proposal:=plan(t,id,high,auto)
	if not proposal.ok:return proposal
	var recipe:Dictionary=BATCHES[id]
	var payment:Dictionary=t.pay(recipe.need,false,high)
	if payment.is_empty():return C.fail("请重新检查原料。")
	serial+=1
	var row:={"id":id,"serial":serial,"payment":payment,"day":t.day,"n":proposal.n,
		"left":float(recipe.minutes),"auto":auto}
	line.append(row)
	rev+=1
	var message:=C.name_of(id)+" ×%d　·　预计 "%proposal.n+time_label(proposal.till)+" 出炉"
	if auto:return {"ok":true,"message":message}
	return t.done("batch_order",message,{"serial":serial})

func cancel(t,number:int) -> Dictionary:
	if t.eligible_teacher()!="":return C.fail(t.eligible_teacher())
	for i in line.size():
		var row:Dictionary=line[i]
		if row.serial!=number:continue
		if i==0:return C.fail("本批已经投料，出炉后才能腾出位置。")
		t.refund(row.payment)
		line.remove_at(i)
		rev+=1
		return t.done("batch_order","退回 "+C.pretty(BATCHES[row.id].need)+"，原有品质保留。")
	return C.fail("找不到这批订单。")

func reorder(t,number:int) -> Dictionary:
	if t.eligible_teacher()!="":return C.fail(t.eligible_teacher())
	for i in range(2,line.size()):
		if line[i].serial==number:
			var row:Dictionary=line.pop_at(i)
			line.insert(1,row)
			rev+=1
			return t.done("batch_order",C.name_of(row.id)+" 移到下一批。")
	return C.fail("不能打断正在加工的批次。")

func advance(t,minutes:float) -> void:
	if line.is_empty() or minutes<=0. or not t.active("fruit_house"):return
	var remaining:=minutes
	var time:float=t.total_time()
	while remaining>.0000001 and not line.is_empty():
		var first:Dictionary=line[0]
		var use:=minf(remaining,first.left)
		first.left=maxf(.0,float(first.left)-use)
		time+=use
		remaining-=use
		if first.left>.000001:break
		line.pop_front()
		_finish(t,first,time)

func _finish(t,row:Dictionary,at:float) -> void:
	var id:String=row.id
	t.items[id]+=int(row.n)
	book[id]=int(book.get(id,0))+int(row.n)
	completed+=1
	if book[id]==row.n:
		t.book.note("preserve/"+id,t.day,"果坊里的"+C.name_of(id),"木架上摆好了第一批"+C.name_of(id)+"。小灶上可以试做"+t.dining.MENU[BATCHES[id].dish].name+"。")
	var label:="%s ×%d"%[C.name_of(id),row.n]
	t.ledger.affairs.append("果坊出炉　"+label)
	reports.push_front({"id":id,"serial":row.serial,"n":row.n,"auto":row.auto,"at":ceili(at-.000001)})
	if reports.size()>32:reports.pop_back()
	t.notify(label+" 已入库")
	t.pulse("preserves",{"id":id,"n":row.n})
	rev+=1

func configure(t,id:String,keep:int) -> Dictionary:
	if not t.active("fruit_house"):return C.fail("请放回林间果坊。")
	if completed<3:return C.fail("完成三批加工后，可约定每日补做。")
	if keep not in [0,3,6,9] or not id in BATCHES:return C.fail("请核对品种和留果量。")
	tolerance={"id":id,"keep":keep}
	return t.done("batch_order","每天 6 时检查一次，最多补做一批"+C.name_of(id)+"。")

func stop(t) -> Dictionary:
	tolerance={}
	return t.done("batch_order","停止后续补做。已经投料的批次照常完工。")

func dawn(t) -> void:
	if latest>=t.day:return
	latest=t.day
	if not tolerance or not t.active("fruit_house"):return
	var rule:Dictionary=BATCHES[tolerance.id]
	var id:String=rule.crop
	var result:Dictionary
	if t.farm.available(id)<tolerance.keep+rule.need[id]:
		result=C.fail("本次保留鲜果，未达到补做门槛。")
	else:result=enqueue(t,tolerance.id,false,true)
	tolerance.note=result.message
	tolerance.day=t.day
	tolerance.ok=result.ok
	if result.ok:t.ledger.affairs.append("晨间补做　"+C.name_of(tolerance.id))

func save() -> Dictionary:
	return {"book":book.duplicate(),"reports":reports.duplicate(true),"serial":serial,"line":line.duplicate(true),
		"completed":completed,"tolerance":tolerance.duplicate(),"latest":latest}

func restore(data:Dictionary) -> void:
	line.clear()
	serial=C.clean_int(data.get("serial"))
	for row:Dictionary in data.get("line",[]):
		var copy:=row.duplicate(true)
		for key in ["serial","n","day"]:copy[key]=int(copy[key])
		copy.left=float(copy.left)
		serial=maxi(serial,copy.serial)
		line.append(copy)
	completed=C.clean_int(data.get("completed"))
	book=C.copy_data(data.get("book"),{})
	reports=C.copy_data(data.get("reports"),[])
	latest=C.clean_int(data.get("latest"))
	tolerance=C.copy_data(data.get("tolerance"),{})
	if tolerance:tolerance.keep=int(tolerance.keep)
	rev+=1
