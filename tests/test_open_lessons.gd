extends "res://tests/test_campaign.gd"
const Cases=preload("res://scripts/settlement/LessonCases.gd")
const Lessons=preload("res://scripts/settlement/OpenLessons.gd")
const Art=preload("res://scripts/settlement/view/SeasonModels.gd")
const Outlook=preload("res://scripts/settlement/Outlook.gd")
const S=preload("res://scripts/settlement/School.gd")
const A:="arisu_maid"
const H:="hina_dress"
const D:="ako_dress"
const O:="hoshino"
const TOPIC:="营造"

func build_fixture(id:String):
	t.layout.set_piece(id,t.layout.candidate(id))
	t.built[id]=t.day

func setup_course(skill:=TOPIC):
	start()
	boost()
	build_fixture("hall")
	build_now("kitchen")
	build_now("well")
	build_block_now("commons_park")
	build_block_now("apartments")
	t.staff.learn(t,A,skill,30,false)
	if skill=="机械":t.staff.pupils[A].cert=true
	if skill=="航务":t.staff.pupils[A].pilot=true

func test_cases():
	var art:=Art.new()
	for skill in C.SKILLS:
		check(ResourceLoader.exists(art.asset_path(Cases.model(skill))),"teaching kit "+skill)
		check(skill in Cases.TITLES and skill in Lessons.EXERCISES,"topics "+skill)
		for serial in 107:
			var seen:=[]
			for i in 3:
				var q:=Cases.study(skill,serial,i)
				check(not q.is_empty() and q==Cases.study(skill,serial,i),"stable lesson")
				if q.is_empty():continue
				check(q.topic not in seen and q.choices.size()==3 and q.right in [0,1,2],"unique cases")
				seen.append(q.topic)
				for option in q.choices:check(q.choices.count(option)==1,"no duplicate options")
				for row in Cases.BANK[skill]:
					if row[0]==q.topic:check(row[1]==q.choices[q.right] and row[4]==q.why,"answer key")
		check(Cases.study(skill,0,3).is_empty(),"invalid case")
	check(Cases.study("unknown",0,0).is_empty(),"invalid topic")

func pair():
	setup_course()
	var before:=t.save()
	good(t.lessons.plan(t,TOPIC,A,H,1,0))
	check(t.save()==before,"preview side-effect free")
	bad(t.lessons.plan(t,TOPIC,A,A,1,0,true),"same person twice")
	bad(t.lessons.plan(t,"未知",A,H,1,0,true),"no unknown kit")
	bad(t.lessons.plan(t,TOPIC,A,H,5,0,true),"four day horizon")
	bad(t.lessons.plan(t,TOPIC,D,H,1,0,true),"level 5 required")
	bad(t.staff.assign(t,H,1,0,{"job":"attend","target":TOPIC,"peer":A}),"cannot book only one half")
	t.staff.learn(t,D,"机械",30,false)
	t.staff.learn(t,D,"航务",30,false)
	bad(t.lessons.plan(t,"机械",D,O,1,0,true),"instructor driver licence")
	bad(t.lessons.plan(t,"航务",D,O,1,0,true),"instructor pilot licence")
	t.staff.pupils[D].cert=true
	t.staff.pupils[D].pilot=true
	t.staff.requests=[H]
	bad(t.lessons.plan(t,TOPIC,A,H,1,0,true),"listen to a rest request")
	t.staff.requests.clear()
	t.resident(H).energy=23
	bad(t.lessons.plan(t,TOPIC,A,H,1,0,true),"sleepy pupil")
	t.resident(H).energy=89
	good(t.lessons.plan(t,TOPIC,A,H,1,0,true))
	check(t.staff.orders.size()==2 and t.staff.workers_in(1).size()==2,"both real members")
	bad(t.lessons.plan(t,"机械",D,O,1,0,true),"one classroom")
	bad(t.lessons.plan(t,"航务",D,H,1,1,true),"one student project")
	bad(t.lessons.plan(t,TOPIC,A,D,1,1,true),"one cohort per topic")
	bad(t.staff.relay(t,H,D,1,0,true),"cannot relay a class")
	bad(t.staff.assign(t,H,1,0,{"job":"wood"}),"no silent replacement")
	var snapshot:=t.save()
	var next:=Outlook.plan(t,1,2)
	good(next)
	check(snapshot==t.save(),"four day outlook cannot start class")
	save_load()
	good(t.lessons.cancel(t,TOPIC))
	check(t.staff.orders.is_empty(),"unbook both together")
	bad(t.lessons.cancel(t,TOPIC),"no double withdrawal")
	good(t.lessons.plan(t,TOPIC,A,H,1,0,true))
	t.staff.requests=[A]
	good(t.staff.accept_rest(t,A))
	check(t.staff.entry(A,1,0).granted and t.staff.entry(H,1,0).is_empty(),"respect promise and release partner")
	bad(t.lessons.plan(t,TOPIC,A,H,1,0,true),"no booking over protected rest")
	check(t.lessons.projects.is_empty(),"no teaching credit without class")
	for cause in ["moved","strike","exhaustion","level","absent","warning","break"]:
		setup_course()
		good(t.lessons.plan(t,TOPIC,A,H,1,0,true))
		match cause:
			"moved":t.layout.set_piece("hall",{})
			"strike":t.staff.strike={"people":[A,D],"agreed":false}
			"exhaustion":t.resident(H).energy=11.
			"level":t.staff.pupils[A].xp[TOPIC]=29
			"absent":t.staff.orders.erase(S.key(A,1,0))
			"warning":t.staff.requests=[A]
			"break":t.staff.pupils[H].stop=true
		jump(9)
		check(t.staff.active_job(A).job=="rest" and t.staff.active_job(H).job=="rest","protect both "+cause)
		t.staff.strike.clear()
		jump(12)
		check(t.lessons.projects.is_empty() and t.staff.xp(H,TOPIC)==0,"no rewards "+cause)

func finish_cases(skill:String):
	var exam:=t.lessons.question(skill)
	if exam.is_empty():check(false,"initial review "+skill);return
	bad(t.lessons.answer(t,skill,0,-1),"invalid answer")
	var feedback:=t.lessons.answer(t,skill,0,(exam.right+1)%3)
	good(feedback)
	check(not feedback.right and t.lessons.question(skill)==exam,"retry case")
	save_load()
	check(t.lessons.question(skill)==exam and t.lessons.projects[skill].errors==1,"same question after reload")
	for i in Lessons.QUESTIONS:
		var question:=t.lessons.question(skill)
		good(t.lessons.answer(t,skill,i,question.right),"review")
		bad(t.lessons.answer(t,skill,i,question.right),"no stale click")
	check(t.lessons.question(skill).is_empty(),"review done")

func fieldwork(skill:String):
	match skill:
		"农艺":assign(1,"harvest",0)
		"水利":
			while t.weather=="rainy":jump(6)
			good(t.manual(["plot3"],"sow","wheat"))
			assign(1,"water",1)
		"机械":
			build_fixture("shed")
			bad(t.staff.assign(t,H,t.day,0,{"job":"plant","group":"garden"}),"no free driving permit")
			assign(1,"practice",0)
		"矿务":assign(1,"copper",0)
		"营造":assign(1,"wood",0)
		"料理":
			build_fixture("mill")
			t.farm.deposit("wheat",3)
			assign(1,"flour",0,{"count":1})
		"航务":
			build_fixture("pier")
			t.farm.deposit("wheat",3)
			good(t.sea.book_route(t,t.sea.options()[0],[H],t.day),"sailing as crew")
		"商贸":
			build_fixture("kitchen")
			while t.day<6:jump(6)
			t.farm.deposit("wheat",6,2)
			good(t.market.consign(t,0,"wheat",6,2,0))
			assign(1,"vendor",1)
	jump(18)

func careers():
	for skill:String in C.SKILLS:
		setup_course(skill)
		var before:int=t.affinity(H)
		var initial:float=sim.rel_graph.get_affinity(A,H)
		good(t.lessons.plan(t,skill,A,H,1,0,true))
		# A third student with the very same subject must not receive an
		# invisible second mentorship paid from this classroom.
		if skill==TOPIC:assign(2,"stone",0)
		jump(10)
		bad(t.lessons.cancel(t,skill),"class in session")
		bad(t.remove("hall"),"teaching site in use")
		check(t.staff.active_job(A).job=="instruct" and t.staff.active_job(H).job=="attend","paired classroom")
		check(t.staff.xp(H,skill)==0 and t.lessons.projects.is_empty(),"no startup credit")
		save_load()
		jump(12)
		check(skill in t.lessons.projects,"commission from class "+skill)
		if skill not in t.lessons.projects:continue
		check(t.staff.xp(H,skill)==2 and t.staff.pupils[A].mentored==1 and t.staff.pupils[H].study_days==1,"one mentorship "+skill)
		check(t.staff.work_log[-3].kind=="轻" and (t.affinity(H)==before+1),"light duty, teacher trust")
		check(sim.rel_graph.get_affinity(A,H)==initial+1,"partners")
		if skill==TOPIC:check(t.staff.xp(D,TOPIC)==1,"no double mentorship")
		bad(t.lessons.sign(t,skill),"still has homework")
		if skill!="商贸":finish_cases(skill)
		bad(t.lessons.sign(t,skill),"review alone is insufficient")
		if skill==TOPIC:
			assign(1,"stone",1)
			jump(18)
			check(t.lessons.projects[skill].worked==0,"independent work needs another date")
		jump(6)
		bad(t.lessons.plan(t,skill,A,D,t.day,0,true),"finish current commission")
		fieldwork(skill)
		check(t.lessons.projects[skill].worked==t.day,"later work "+skill)
		if skill=="商贸":
			check(t.market.profit>0,"real sale")
			finish_cases(skill)
		if skill=="航务":check(not t.staff.pupils[H].pilot,"no free pilot permit")
		if skill=="机械":check(t.staff.pupils[H].practice and not t.staff.pupils[H].cert,"practice only")
		save_load()
		var old:=t.staff.xp(H,skill)
		var result:=t.lessons.sign(t,skill)
		good(result,"graduation "+skill)
		if not result.ok:continue
		check(t.staff.xp(H,skill)==old+2 and t.book.has("open/"+skill),"earned experience and keepsake")
		result.record.teacher="oops"
		check(t.lessons.diplomas[skill][H].teacher==A,"safe returned copy")
		bad(t.lessons.sign(t,skill),"same diploma")
		var record:=t.lessons.save()
		save_load()
		check(t.lessons.save()==record,"round trip "+skill)
		bad(t.lessons.plan(t,skill,A,H,t.day+1,0,true),"cannot farm graduation points")
		if skill==TOPIC:
			jump(6)
			assign(3,"stone",0)
			assign(3,"wood",1)
			jump(18)
			check(t.staff.xp(O,TOPIC)==3 and O in t.lessons.notes_read[TOPIC],"archive benefit only once")
			save_load()
			check(t.lessons.notes_read[TOPIC][O]==t.day,"usage recorded")

func damaged():
	setup_course()
	good(t.lessons.plan(t,TOPIC,A,H,1,0,true))
	var data:=t.save()
	data.erase("lessons")
	check(Town.valid(data),"no prior graduation archive")
	for issue in ["orphan","wrong_peer","wrong_skill","duplex","jumped","changed_slot","repeat"]:
		data=t.save()
		var order:Dictionary=data.staff.orders[S.key(H,1,0)]
		match issue:
			"orphan":data.staff.orders.erase(S.key(H,1,0))
			"wrong_peer":order.peer=D
			"wrong_skill":order.target="农艺"
			"duplex":order.job="instruct"
			"jumped":order.started=true;order.burden="轻";order.second=false
			"changed_slot":order.half=1
			"repeat":order["repeat"]=true
		check(not Town.valid(data),"reject order "+issue)
	jump(12)
	for issue in ["extra","unregistered","unknown","same","wrong_count","fake","stage","wrong_number","unearned"]:
		data=t.save()
		var record:Dictionary=data.lessons.projects[TOPIC]
		match issue:
			"extra":data.lessons.projects["农艺"]=record.duplicate()
			"unregistered":record.pupil="noa_pajama"
			"unknown":data.lessons.notes["unknown"]={A:4}
			"same":record.pupil=record.teacher
			"wrong_count":record.solved=5
			"fake":record.job="copper";record.worked=2
			"stage":record.job="wood";record.worked=1
			"wrong_number":record.errors="X"
			"unearned":data.lessons.diplomas={TOPIC:{H:record.duplicate()}}
		check(not Town.valid(data),"reject project "+issue)

func run():
	SLOT="user://qa_open_lessons.json"
	test_cases()
	pair()
	careers()
	damaged()
	if is_instance_valid(sim):sim.free()
	print("PASS" if not errors else "FAIL"," open lessons ",tests-errors,"/",tests)
	quit(1 if errors else 0)
