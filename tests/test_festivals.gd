extends "res://tests/test_campaign.gd"

const Fair=preload("res://scripts/settlement/Festivals.gd")
func calendar(d:int):
	sim.current_day=d
	t.day=d
	t.minute=720.
	sim.game_minutes=720.
	t.ledger=t.fresh_page()
	t.weather="sunny"

func ownership():
	start()
	boost()
	t.farm.deposit("carrot",2,2)
	t.farm.deposit("wheat",1,0)
	t.farm.deposit("spinach",1,1)
	good(t.reserve("carrot",1))
	bad(t.fairs.offer(t,2,"","",true),"no reserved food in any display")
	good(t.reserve("carrot",0))
	var before:=t.farm.storage.duplicate(true)
	var candidate:=t.fairs.offer(t,2)
	good(candidate)
	check(t.farm.storage==before and t.fairs.deposits.is_empty(),"preview has no side effects")
	good(t.fairs.offer(t,2,"hoshino","",true))
	check(t.farm.count()==0,"escrow")
	save_load()
	good(t.fairs.withdraw(t,2))
	check(t.farm.grade_count("carrot",2)==2 and t.farm.grade_count("spinach",1)==1,"same quality returned")
	bad(t.fairs.withdraw(t,2),"no duplicate return")
	good(t.fairs.offer(t,2,"hoshino","",true))
	bad(t.fairs.offer(t,2,"ako_dress","",true),"one pledge per stall")
	bad(t.tasks.celebrate(t,0),"no early opening")
	calendar(14)
	save_load()
	jump(22)
	check(t.fairs.deposits.is_empty() and t.farm.grade_count("carrot",2)==2 and t.farm.count()==4,"no-show returns everything")
	check(t.tasks.fairs.front().missed,"recap on absence")
	bad(t.tasks.celebrate(t,0),"no late opening")
	jump(6)
	check(t.day==15 and t.fairs.cargo==0 and t.fairs.closing.missed,"recap persists across season")

func rotation():
	start()
	boost()
	bad(t.fairs.offer(t,0),"no rotation yet")
	good(t.manual(["plot0"],"harvest"))
	good(t.manual(["plot0"],"sow","wheat"))
	if not t.farm.plots.plot0.wet:good(t.manual(["plot0"],"water"))
	jump(6)
	good(t.manual(["plot0"],"harvest"))
	bad(t.fairs.offer(t,0),"one real crop not a rotation")
	good(t.manual(["plot0"],"sow","bean"))
	good(t.manual(["plot0"],"water"))
	bad(t.fairs.offer(t,0),"must harvest, not just plant")
	for day in 3:
		jump(6)
		if t.farm.plots.plot0.ready:break
		good(t.manual(["plot0"],"water"))
	good(t.manual(["plot0"],"harvest"))
	good(t.fairs.offer(t,0,"arisu_maid","garden",true))
	check(t.fairs.rotations.garden.visits==1,"real rotation")
	good(t.remove("plot0",false))
	calendar(14)
	good(t.tasks.celebrate(t,0))
	save_load()
	check(t.tasks.festival.exhibits["0"].story.contains("青豆"),"preserve a subsequently removed field")
	check(not "0" in t.fairs.seals and "rose_lattice" in t.fairs.honors,"main display unlock without stamp")
	jump(6)
	check(t.fairs.rotations.is_empty() and t.tasks.fairs.front().rotations==1,"rotate evidence only resets in new season")

func four_seasons():
	start()
	unlock()
	build_now("mill")
	build_now("oven")
	t.joy=89
	for id in C.CROPS:t.farm.deposit(id,15)
	var clock:=B.make("four_winds","home",Vector2i(36,9))
	bad(t.decorate(clock),"clock is earned")
	bad(t.renovate({},[],[clock]),"no unlock bypass through batch painting")
	t.staff.pupils.arisu_maid.xp["料理"]=20
	t.fairs.rotations={"garden":{"name":"河湾菜园 · 1 号畦","day":5,"visits":1,"crop":"bean"}}
	t.fairs.harvests={"bean":2}
	t.book.leads={"islet":{"name":"向阳岛","text":"航标"}}
	for i in 3:t.staff.pupils[t.staff.roster[i]].outing=1
	for season in 4:
		var day:=(season+1)*14
		calendar(day)
		if season==0:bad(t.tasks.celebrate(t,1),"special at joy 90")
		if season==1:
			bad(t.fairs.offer(t,0),"real arrival required")
			t.fairs.record_boat("near",{"wood":6})
			bad(t.fairs.offer(t,2),"third stage requires 15")
			t.fairs.record_boat("far",{"quartz":7,"iron":2})
		var joy_before:=t.joy
		for slot in 3:
			good(t.fairs.offer(t,slot,"","",true))
			save_load()
		good(t.tasks.celebrate(t,0 if season==0 else 1))
		check(t.joy==mini(100,joy_before+3),"festival happiness")
		check(t.tasks.festival.exhibits.size()==3 and t.fairs.deposits.is_empty(),"all entries on opening")
		bad(t.tasks.celebrate(t,0),"no duplicate celebration")
		bad(t.fairs.withdraw(t,1),"donations spent")
		check(Fair.REWARDS[season] in t.fairs.honors and str(season) in t.fairs.seals,"season stamp")
		jump(22)
		check(t.tasks.fairs.size()==season+1 and t.tasks.fairs[0].stamp,"history")
		jump(6)
	check(t.fairs.honors.size()==5,"collection complete")
	var result:=t.decorate(clock)
	good(result)
	save_load()
	if result.ok:
		var id:String=result.target
		check(t.layout.pieces[id].kind=="four_winds","clock stored as plot")
		good(t.remove(id))
		good(t.move(id,clock))
	check(t.tasks.fairs.front().season==3 and t.tasks.fairs.back().season==0,"four original seasonal snapshots")

func run():
	SLOT="user://qa_fairs.json"
	ownership()
	rotation()
	four_seasons()
	if is_instance_valid(sim):sim.free()
	for ext in ["",".previous",".writing"]:
		if FileAccess.file_exists(SLOT+ext):DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT+ext))
	print("PASS" if not errors else "FAIL"," festivals ",tests-errors,"/",tests)
	quit(int(errors>0))
