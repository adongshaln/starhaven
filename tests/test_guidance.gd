extends "res://tests/test_campaign.gd"

## Follow the displayed actions with only normal player commands. No injected
## money or changes to the day number in the guided opening.
const Guide=preload("res://scripts/settlement/FirstSteps.gd")

func dispatch(input:Dictionary) -> Dictionary:
	var first:=t.staff.next_slot(t)
	for d in [first.x,first.x+1]:
		for h in range(first.y if d==first.x else 0,2):
			for id in t.staff.roster:
				if not t.staff.entry(id,d,h).is_empty():continue
				var answer:=t.staff.assign(t,id,d,h,input,false)
				if answer.ok:return answer
	return C.fail("no free shift")

func follow(step:Dictionary) -> Dictionary:
	var args:Dictionary=step.args
	match step.action:
		"field_action":return t.manual_one(args.id,args.job,args.seed)
		"sale":return t.offer(args.crop,args.n)
		"staff":return dispatch(args)
		"bell":return t.skip_to(args.at)
		"rest":return t.skip_to(360)
		"build_at":return t.build(args.id)
		"north":return t.reclaim(0)
		"kitchen":return t.cook(args.guide)
		"tasks":
			var taken:=t.tasks.accept(t,"W01")
			if not taken.ok:return taken
			return t.tasks.contribute(t,"W01")
		"request":return t.tasks.contribute(t,args.code)
		"reopen":
			var moves:=t.returnable_beds(B.HOME)
			return t.renovate(moves) if not moves.is_empty() else t.loan_field()
		"altar":
			if t._count_permanent()==0:return t.loan_field()
			for id in C.CROPS:
				if t.farm.reserves[id]>0:return t.reserve(id,0)
	return C.fail("unexpected action "+str(step))

func farm_start(variant:String) -> void:
	start()
	if variant=="late":
		good(t.manual(["plot0"],"harvest"))
		var order:=Guide.recommended(t)
		check(not order.is_empty() and order.all(func(o):return o.half==1),"late start only offers afternoons")
		good(t.staff.apply_suggestion(t,order))
	elif variant=="skip":
		jump(15)
		check(Guide.recommended(t).is_empty(),"after second bell no first-day orders")
	elif variant=="sell":
		good(t.manual(["plot0"],"harvest"))
		good(t.offer("wheat",1))
		jump(9)
		good(t.manual(["plot1"],"harvest"))
		good(t.offer("carrot",4))
	elif variant=="vacant":
		for i in 9:good(t.remove("plot"+str(i),true,true))
		check(Guide.advice(t).action=="reopen","loan safety path")
	elif variant=="reserved":
		good(t.manual(["plot0"],"harvest"))
		good(t.reserve("wheat",3))
	elif variant=="alternate":
		assign(0,"stone",0)
		var order:=Guide.recommended(t)
		good(t.staff.apply_suggestion(t,order))
		check(t.staff.entry("arisu_maid",1,0).job=="stone","respect handpicked job")
	else:
		var order:=Guide.recommended(t)
		check(order.size()==4,"four students, one shift each")
		good(t.staff.apply_suggestion(t,order))
	var count:=0
	while Guide.available(t) and count<95 and t.day<12:
		var before:=t.save()
		var advice:=Guide.advice(t)
		check(before==t.save(),"no side effect from observing")
		if advice.is_empty():break
		var r:=follow(advice)
		good(r,variant+" day "+str(t.day)+" "+str(advice.title))
		if not r.ok:break
		check(t.save()!=before or advice.action in ["rest","bell"],"step makes progress")
		count+=1
		if count%6==2:
			var next:=Guide.advice(t)
			save_load()
			check(Guide.advice(t)==next,"same suggestion after loading")
		if t.day==2 and t.minute==360 and variant=="default":
			check(t.points==48 and t.farm.ready_count()==4 and t.joy==43 and t.items.wood==8 and t.items.stone==4,"day one pacing under single-bed guidance")
			check(t.reports.front().warnings.is_empty(),"no duplicate work")
			check(t.reports.front().student==3,"honor assigned watering")
	check(0 in t.layout.clearings,"found north "+variant+" at "+str(count)+" "+str(Guide.advice(t)))
	print("CHECK opening ",variant," ",count," steps, day ",t.day," cash ",t.points," joy ",t.joy," milestones ",t.tasks.milestones)

func garden_recovery() -> void:
	start()
	good(t.manual(["plot0"],"harvest"))
	good(t.offer("wheat",3))
	for i in 9:good(t.remove("plot"+str(i),true,true))
	good(t.decorate(B.make("tile",B.HOME,Vector2i(-20,-2))))
	good(t.decorate(B.make("bench",B.HOME,Vector2i(-14,4))))
	var plan:=t.returnable_beds(B.HOME)
	check(plan.size()==4 and not "plot0" in plan and not "plot4" in plan,"leave paved squares and benches untouched")
	good(t.renovate(plan))
	check(t._count_permanent()==4,"restored only clear sites")
	check(t.layout.item_at(B.HOME,Vector2i(-20,-2))!="" and t.layout.item_at(B.HOME,Vector2i(-14,4))!="","keep decorations")
	start()
	for i in 9:good(t.remove("plot"+str(i),false,true))
	check(t.returnable_beds(B.HOME).is_empty(),"dismantled frames are not stored")
	good(t.loan_field())
	check(Guide.advice(t).spot=="loan","guidance finds distant plot")
	good(t.manual(["loan"],"water"))
	jump(9)
	good(t.manual(["loan"],"harvest"))
	good(t.offer("wheat",3))
	good(t.decorate(B.make("soil",B.HOME,Vector2i(27,6))))
	check(not "loan" in t.farm.plots and t._count_permanent()==1,"free bed at alternate location")

func dinner() -> void:
	start()
	good(t.manual(["plot0"],"harvest"))
	good(t.offer("wheat",3))
	good(t.build("kitchen"))
	t.farm.deposit("wheat",2)
	var simple:=t.supper_after_sale("wheat",1)
	check(simple.risk and simple.missing==1,"do not recommend selling the last serving")
	t.farm.deposit("carrot",2)
	check(not t.supper_after_sale("wheat",2).risk,"there is another meal")
	good(t.reserve("carrot",2))
	check(not t.supper_after_sale("wheat",2).risk,"use reserved food for kitchen")
	t.built.dorm=1
	t.layout.set_piece("dorm",B.recommended("dorm"))
	good(t.invite("mika"))
	for i in 5:assign(i,"wood",1)
	check(t.supper_after_sale("wheat",2).needed==4 and t.supper_after_sale("wheat",2).risk,"five workers need two pots")
	t.farm.deposit("wheat",3)
	check(not t.supper_after_sale("wheat",1).risk,"leave enough for both pots")
	good(t.cook("wheat"))
	check(not t.supper_after_sale("wheat",1).risk and t.supper_after_sale("wheat",1).needed==0,"payment already settled")

func run():
	SLOT="user://qa_guidance.json"
	for variant in ["default","late","skip","sell","alternate","reserved","vacant"]:farm_start(variant)
	dinner()
	garden_recovery()
	sim.free()
	for path in [SLOT,SLOT+".previous",SLOT+".writing"]:
		if FileAccess.file_exists(path):DirAccess.remove_absolute(path)
	print("PASS" if not errors else "FAIL"," guidance ",tests-errors,"/",tests)
	quit(int(errors>0))
