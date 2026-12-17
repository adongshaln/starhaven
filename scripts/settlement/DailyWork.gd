extends "res://scripts/settlement/Irrigation.gd"

const CRAFTS:=["smelt_c","smelt_i","bread","flour","can"]
const RECIPES:={
	"smelt_c":[{"copper":4,"coal":1},{"bronze":1}],
	"smelt_i":[{"iron":4,"coal":1},{"steel":1}],
	"bread":[{"flour":1},{"bread":2}],
	"flour":[{"wheat":3},{"flour":1}],
	"can":[{"bronze":1,"cost":10},{}]
}

const MINE_NODE_MINUTES:=30
const MINE_SIDE_MINUTES:=15
const BRANCH_LOAD:={"stone":2,"loam":C.FRAME_LOAM}
const EXCURSIONS:={"main":["三站直行",3,false],"soil":["取土后返镇",2,true],"full":["满载加取土",3,true]}

func mine_issue(code:String) -> String:
	if not code in C.MINES:return "未发现矿脉"
	if not flags.has("offered"):return "首次献祭后开启浅矿"
	if mine_uses>=2:return "今天的两个采矿名额已经用完"
	if code=="iron" and (not flags.has("copper") or not active("smeltery")):return "带回铜矿并建成冶炼房"
	if code=="quartz" and (not active("mine_station") or staff.best("矿务")<2):return "需要矿车站和矿务 2 级"
	return ""

## A route is an intention. Every stop, including the branch, stays
## optional and the actual wagon contents are the only deposit at return.
static func wagon_yield(code:String,stops:int,side:bool) -> Dictionary:
	if not code in C.MINES or stops<0 or stops>3:return {}
	var result:={}
	var vein:Dictionary=C.MINES[code].output
	for key:String in vein:
		var count:=floori(float(vein[key])*stops/3.)
		if count>0:result[key]=count
	if side and stops>=2:result.merge(BRANCH_LOAD)
	return result

func mine_quote(code:String,route:="main") -> Dictionary:
	if code not in C.MINES or route not in EXCURSIONS:return C.fail("请选择现有矿道与路线。")
	var stops:int=EXCURSIONS[route][1]
	var side:bool=EXCURSIONS[route][2]
	var minutes:=stops*MINE_NODE_MINUTES+int(side)*MINE_SIDE_MINUTES
	var err:=eligible_teacher()
	if err=="":err=mine_issue(code)
	if err=="" and minute>1330:err="矿车今晚要归库了，明早再来"
	if err=="" and not sea.trip.is_empty() and not sea.trip.delivery and sea.trip.start==day and minute<480 and minute+105>=480:err="出发时间临近，先调整航次"
	return {"ok":err=="","message":err,"items":wagon_yield(code,stops,side),"minutes":minutes,"finish":minute+minutes,
		"route":route,"stops":stops,"detour":side,"code":code}

func enter_mine(code:String,route:="main") -> Dictionary:
	var q:=mine_quote(code,route)
	if not q.ok:return C.fail(q.message)
	mine={"code":code,"step":0,"ore":{},"detour":false,"day":day,"start":minute,"nodes":[],"route":route}
	mine_uses+=1
	return done("enter_mine","矿车驶入"+C.MINES[code].name)

func wagon_plan() -> Dictionary:
	if mine.is_empty():return {}
	var route:String=mine.get("route","main")
	if route not in EXCURSIONS:route="main"
	var taken:=int(mine.step)
	var stations:=maxi(taken,int(EXCURSIONS[route][1]))
	var branch:bool=mine.detour or (EXCURSIONS[route][2] and taken<=2)
	var minutes:=(stations-taken)*MINE_NODE_MINUTES+int(branch and not mine.detour)*MINE_SIDE_MINUTES
	return {"items":wagon_yield(mine.code,stations,branch),"minutes":minutes,"finish":minute+minutes,
		"stops":stations,"detour":branch,"complete":minutes==0,"route":route}

func _record_ore(code:String,rewards:Dictionary) -> void:
	grant(rewards)
	seen_ore[code]=int(seen_ore.get(code,0))+1
	if code=="copper" and rewards.get("copper",0)>=4:
		if not flags.has("copper"):
			book.note("ST11",day,"第一车矿","车轮碾过木轨，铜矿和煤分开码在篷布上。可以着手盖冶炼房了。")
			notify("发现铜矿 · 冶炼房图纸已解锁")
		flags.copper=day

func mine_action(action:String) -> Dictionary:
	if mine.is_empty():return C.fail("还未进入矿道")
	var ore:Dictionary=mine.ore
	var code:String=mine.code
	if action=="return":
		if not ore.is_empty():_record_ore(code,ore)
		mine={}
		return done("mine_return","返回镇上　"+C.pretty(ore),{"items":ore})
	if action=="detour":
		if mine.detour or mine.step!=2:return C.fail("第二处矿点后可以走岔道")
		mine.detour=true
		ore.merge(BRANCH_LOAD)
		mine.nodes.append("side")
		engine.jump_to_hour((minute+MINE_SIDE_MINUTES)/60.0)
		return done("mine_work","岔路拾得　"+C.pretty(BRANCH_LOAD))
	if not action in ["left","right"] or mine.step>=3:return C.fail("沿着轨道返回吧")
	var index:=int(mine.step)
	mine.nodes.append(action)
	var before:=wagon_yield(code,index,false)
	var after:=wagon_yield(code,index+1,false)
	for item in after:
		var n:=int(after[item])-int(before.get(item,0))
		if n>0:ore[item]=int(ore.get(item,0))+n
	mine.step+=1
	if mine.step==3 and action=="right" and not seen_ore.has(code+"/shard"):
		seen_ore[code+"/shard"]=day
		book.note("ore/"+code,day,"石屑里的星光",C.MINES[code].name+"尽头的岩面上，有人刻过一行很小的刻度。")
	engine.jump_to_hour((minute+MINE_NODE_MINUTES)/60.0)
	return done("mine_work","矿车　"+C.pretty(ore))

func process_plan(job:String,who:String,n:int) -> Dictionary:
	if not job in RECIPES:return C.fail("没有这种加工配方")
	var recipe:Array=RECIPES[job]
	var maximum:=2 if job.begins_with("smelt") else 4+floori(staff.level(who,"料理")/2.0)
	if job=="can":maximum=1
	if job=="flour" and weather=="wind":
		maximum+=1+int(has_perk("wind"))*2
		for i in layout.clearings:
			if Board.lot_type(i)==5:maximum+=1;break
	var materials:Dictionary=recipe[0]
	var batches:=mini(n,maximum) if n>0 else maximum
	for key in materials:
		batches=mini(batches,floori(float(available(key))/int(materials[key])))
	if batches==0:return C.fail(missing(materials))
	var price:={}
	var output:={}
	for k in materials:price[k]=int(materials[k])*batches
	for k in recipe[1]:output[k]=int(recipe[1][k])*batches
	return {"ok":true,"price":price,"output":output,"batches":batches,"message":C.pretty(price)+"  →  "+(C.pretty(output) if job!="can" else "铜长嘴壶")}

func bottle_quote(group:String,anchor:="") -> Dictionary:
	if eligible_teacher()!="":return C.fail(eligible_teacher())
	if items.water<1:return C.fail("尚未带回储水")
	var choices:=[]
	var recommended:=0
	var selected:=-1
	var highest:=-1
	for row:Array in field_rows(group):
		var ids:=[]
		var priority:=0
		for id:String in row:
			if direct_issue(id,"water","")!="":continue
			ids.append(id)
			var plot:Dictionary=farm.plots[id]
			if plot.crop!="" and not plot.ready:priority+=1
		if ids.is_empty():continue
		if anchor in row:selected=choices.size()
		if priority>highest:
			recommended=choices.size()
			highest=priority
		choices.append(ids)
	if choices.is_empty():return C.fail("这块地不缺水")
	if selected<0:selected=recommended
	return {"ok":true,"message":"","ids":choices[selected],"choices":choices,"selected":selected}

func bottled_water(group:String,anchor:="",expected:Array=[]) -> Dictionary:
	var plan:=bottle_quote(group,anchor)
	if not plan.ok:return plan
	var ids:Array=plan.ids
	if not expected.is_empty() and ids!=expected:return C.fail("田垄或湿度有变化，请重新核对要浇的畦。")
	items.water-=1
	for id in ids:farm.apply_job(self,id,"water","")
	return done("water","用储水浇了 %d 畦"%ids.size(),{"ids":ids})

## Using stored water by hand does not dispatch a row or an irrigation run.
func bottle_one_quote(group:String,anchor:="") -> Dictionary:
	if eligible_teacher()!="":return C.fail(eligible_teacher())
	if items.water<1:return C.fail("尚未带回储水")
	var choices:=[]
	var plants:=[]
	for id:String in farm.members(group):
		if direct_issue(id,"water","")!="":continue
		choices.append([id])
		var plot:Dictionary=farm.plots[id]
		if plot.crop!="" and not plot.ready:plants.append(id)
	if choices.is_empty():return C.fail("这块地不缺水")
	var selected:=choices.find([anchor])
	if selected<0:selected=choices.find([plants.front()]) if not plants.is_empty() else 0
	return {"ok":true,"message":"","ids":choices[selected],"choices":choices,"selected":selected}

func bottled_water_one(group:String,id:String) -> Dictionary:
	var quote:=bottle_one_quote(group,id)
	if not quote.ok:return quote
	if quote.ids!=[id]:return C.fail("田况有变化，请重新选择要浇的畦。")
	var result:=farm.apply_job(self,id,"water","")
	if not result.ok:return result
	items.water-=1
	_after_plot(result)
	return done("water","用储水浇了这一畦",{"ids":[id]})

func launch(order:Dictionary) -> String:
	var job:String=order.job
	if job=="seminar":return districts.launch(self,order)
	if job=="packing":return counter.dispatch(self,order)
	if job=="vendor":return market.staff_start(self,order)
	if job=="orchard":return orchard.launch(self,order)
	if job=="chef":return dining.launch(self,order)
	if job in School.FARM_JOBS:return launch_fields(order)
	if job in C.MINES:
		if mine_issue(job)!="":return mine_issue(job)
		mine_uses+=1
	elif job in CRAFTS:
		var plan:=process_plan(job,order.who,int(order.get("count",0)))
		if not plan.ok:return plan.message
		order.escrow=pay(plan.price)
		order.output=plan.output
	elif job in SPRAYS:
		var plan:=spray_plan(order)
		if not plan.ok:return plan.message
		order.escrow=pay(plan.cost)
		order.units=plan.units
		order.replace=plan.remove
		order.stow=plan.stow
	elif job=="construct":
		if order.target not in projects:return "该工程已完工或撤销"
		var p:Dictionary=projects[order.target]
		if p.remaining<=p.held:return "该工程已经排满"
		p.held+=1
	elif job in ["practice","chart"]:
		if points<120:return "报名需 120 点"
		order.escrow=pay({"cost":120})
	elif job=="sail" and not sea.trip.get("at_sea",false):return "本次航行取消"
	return ""

func complete(order:Dictionary) -> Dictionary:
	var job:String=order.job
	var id:String=order.who
	var p:Dictionary=staff.pupils[id]
	var label:=School.job_name(job)+"完成"
	if job in lessons.ROLES:
		var prompt:="给"+C.name_of(order.peer)+"上了" if job=="instruct" else "听了"+C.name_of(order.peer)+"的"
		return {"ok":true,"message":prompt+order.target+"公开课"}
	if job=="seminar":return districts.finish(self,order)
	if job=="packing":return counter.settle(self,order)
	if job=="vendor":return market.staff_finish(self,order)
	if job=="orchard":return orchard.finish(self,order)
	if job=="chef":return dining.finish(self,order)
	if job in School.FARM_JOBS:return finish_fields(order)
	if job=="construct":
		var target:String=order.target
		if target not in projects:return C.fail("工地已撤销")
		var plan:Dictionary=projects[target]
		plan.remaining-=1
		plan.held-=1
		if plan.remaining<=0:return complete_project(target)
		label=plan.name+"　余 %d 人班"%plan.remaining
	elif job in ["wood","stone"]:
		var amount:=4+floori(staff.level(id,"营造")/2.0)+int(has_perk("haul"))
		items[job]+=amount
		label=C.ITEMS[job]+" ×%d"%amount
	elif job in C.MINES:
		var reward:Dictionary=C.MINES[job].output.duplicate()
		if staff.level(id,"矿务")>=4:reward.stone=1
		_record_ore(job,reward)
		label=C.pretty(reward)
	elif job in CRAFTS:
		grant(order.output)
		if job=="can":copper_can=true
		else:label=C.pretty(order.output)
		if job=="smelt_c":flags.bronze=day
	elif job in SPRAYS:
		var stowed:Array=order.get("stow",[])
		farm.sprinklers=Water.handle_replacements(farm.sprinklers,order.replace,stowed,order.units)
		_pipes_changed()
		label="装好 %d 套，次晨开始浇水"%order.units.size()
		if stowed.size()>0:label+="，另收回 %d 套"%stowed.size()
	elif job=="practice":
		p.practice=true
		label="模拟练习完成，可以预约实考"
	elif job=="hydro":p.hydro+=1
	elif job=="chart":
		p.pilot=true
		label="通过航务考核，取得领航证"
	elif job in ["exam","coach"]:
		p.pending=true
		papers[id]={"day":day,"answers":[],"assisted":job=="coach"}
		if job=="coach":return grade_exam(id)
		label="排程答卷已放在教室，请老师批阅"
		notify(C.name_of(id)+"的答卷准备好了")
	elif job=="sail":
		label="海上轮值 · "+sea.location(sea.trip.target).name
	return {"ok":true,"message":label}

func answer(id:String,option:int) -> Dictionary:
	if not papers.has(id) or option not in [0,1,2]:return C.fail("没有等待作答的试题")
	var paper:Dictionary=papers[id]
	if paper.answers.size()>=3:return C.fail("请提交考卷")
	var q:Dictionary=School.EXAM[paper.answers.size()]
	paper.answers.append(option)
	return done("answer",("答对了。" if q.correct==option else "再想想。")+q.why,{"right":q.correct==option,"n":paper.answers.size()})

func grade_exam(id:String) -> Dictionary:
	if id not in papers:return C.fail("没有待批的考卷")
	var p:Dictionary=staff.pupils[id]
	var paper:Dictionary=papers[id]
	if not paper.assisted and paper.answers.size()!=3:return C.fail("三张排程表都要回答")
	var right:=0
	var topic:=""
	for i in School.EXAM.size():
		if paper.assisted or paper.answers[i]==School.EXAM[i].correct:right+=1
		elif topic=="":topic=School.EXAM[i].topic
	var passed:=right>=2
	var first:String=staff.drivers.front() if not staff.drivers.is_empty() else ""
	var other:=""
	for who in staff.roster:
		if who!=id and not staff.is_busy(who) and not sea.fed_today(who,day):other=who;break
	var retake:bool=p.failed>0
	p.pending=false
	if passed:
		p.cert=true
		if id not in staff.drivers:staff.drivers.append(id)
		adjust(id,1,"通过农机排程考试")
	else:
		p.failed+=1
		p.mistake=topic
	papers.erase(id)
	tasks.paths.grade(self,id,passed,right)
	book.exam(day,{"who":id,"passed":passed,"score":right,"names":names(),"topic":topic,"first":first,
		"first_correct":paper.assisted or paper.answers[0]==School.EXAM[0].correct,"rank":staff.drivers.size(),
		"companion":other,"assisted":paper.assisted,"retake":retake,"tractor":tractor,
		"present":first!="" and not staff.is_busy(first) and not sea.fed_today(first,day)})
	tasks.check(self)
	return done("exam",C.name_of(id)+("取得农机驾驶证" if passed else "可以下班次免费补考"),{"passed":passed,"score":right})
