extends "res://tests/test_city.gd"

const Week=preload("res://scripts/settlement/story/FirstWeek.gd")
const Steps=preload("res://scripts/settlement/FirstSteps.gd")

func read(key:String,answer:int,checkpoint:=false) -> void:
	var book=t.book
	check(book.begin(key),"open "+key)
	if book.current.is_empty():return
	if answer<0:
		check(book.next(-1,true),"skip "+key)
		return
	for i in 16:
		var prompt:bool=book.page().has("choices")
		if book.next(answer if prompt else -1):break
		if checkpoint and prompt:
			var page:Dictionary=book.page().duplicate(true)
			var before:int=book.playhead
			save_load()
			book=t.book
			check(book.current.get("key","")==key and book.playhead==before and book.page()==page,"reply bookmark "+key)
	check(book.current.is_empty() and book.get_entry(key).completed,"completed "+key)

func branch(key:String,variant:String) -> void:
	var entry:=t.book.get_entry(key)
	check(entry.get("props",{}).get("week","")==variant,key+" recorded "+variant)

func first_meal(option:int) -> void:
	start(false)
	read("ST01",option)
	good(t.manual(["plot0"],"harvest"))
	var sale:=t.offer("wheat",3)
	good(sale)
	branch("ST02","OFFER_READY")
	check(t.book.get_entry("ST02").props.payment==sale.payment,"payment is the settled quote")
	check(t.book.pending_main==["ST02"] and t.book.pending_side==["side/SIDE_ARISU"],"distinct inboxes")
	good(t.build("kitchen"))
	check(Steps.week_tip(t).text==Week.UI.save_meal,"food before housing")
	good(t.manual(["plot2"],"water"))
	jump(9)
	good(Hands.play(t,["plot1","plot2"],"harvest"))
	good(t.cook("carrot"))
	check(Steps.week_tip(t).text==Week.UI.home_cost,"starter budget")
	branch("ST03","MEAL")
	check(t.book.unread.is_empty(),"no takeover during field work")
	read("ST03",1,true)
	var meal:=t.book.get_entry("ST03")
	var echo:String="echoSkip" if option<0 else "echo"+str(option)
	check(meal.props.echo==echo and meal.pages[0].text==Week.Text.SCENES.MEAL[echo],"meal remembers "+echo)
	read("side/SIDE_ARISU",0,true)
	check(t.book.pending_main==["ST02"] and t.book.pending_side.is_empty(),"one side story consumed")
	var before:=t.save()
	read("ST03",0)
	read("side/SIDE_ARISU",1)
	check(t.save()==before,"replay cannot rewrite saves, choices, stocks or milestones")
	read("ST02",-1)
	save_load()
	check(t.book.pending_main.is_empty() and t.book.pending_side.is_empty(),"no requeue after skip")
	check(t.book.get_entry("ST02").skipped and not t.book.tags.has("week/offer_ready_0"),"skip does not choose")

func natural_week() -> void:
	# The existing city route uses the original supplies, actual shifts and
	# one plot per teacher action. Never grant money, health or buildings.
	from_camp()
	check(not t.book.has("week/camp"),"housing ready before third night")
	branch("week/room","ROOM_SOME")
	branch("week/rest","WELL")
	check(t.book.get_entry("week/room").day==2,"earliest settled bedding")
	check(t.book.get_entry("week/rest").day==3,"first well conversation")
	check(t.book.pending_side.size()>=6,"ordinary play unlocks all non-weather stories")
	read("week/rest",1)
	jump(6)
	check(t.day==7 and not t.book.has("week/seven"),"last day remains playable")
	jump(18)
	branch("week/seven","SEVEN")
	check(Steps.week_tip(t).text==Week.UI.week_end,"open-ended finish")
	read("week/seven",0,true)
	check(t.book.get_entry("week/seven").props.echo=="echo1","evening remembers rest reply")
	var pending:=t.book.pending_side.duplicate()
	jump(6)
	save_load()
	check(t.day==8 and Steps.week_tip(t).is_empty(),"normal next day")
	check(t.book.pending_side==pending,"optional episodes persist")
	for key in pending:
		check(key not in t.book.unread,"optional "+key)
		read(key,1)
	check(t.book.pending_side.is_empty(),"read after day seven")

func later() -> void:
	start()
	good(t.manual(["plot0"],"harvest"))
	good(t.offer("wheat",1))
	branch("ST02","OFFER_LOW")
	good(t.offer("wheat",2))
	branch("ST02","OFFER_LOW")
	for day in range(2,8):
		jump(6)
		if day==3:check(not t.book.has("week/camp"),"camp check waits for dusk")
		if day==7:good(t.enter_mine("copper"))
		jump(18)
		if day==3:branch("week/camp","CAMP")
		if day==5:branch("week/rest","REST")
	check(not t.book.has("week/seven") and t.flags.has("week_return"),"not at the river while away")
	save_load()
	good(t.mine_action("return"))
	branch("week/seven","SEVEN")
	check(not t.flags.has("week_return"),"catch-up consumed")
	read("week/seven",1)
	check(t.book.get_entry("week/seven").props.echo=="echoSkip","no invented answer for unread story")
	read("week/rest",0)
	var size:=t.book.records.size()
	Week.settle(t)
	check(t.book.records.size()==size,"repeated signal cannot duplicate any events")
	read("week/seven",0)
	check(t.book.get_entry("week/seven").props.echo=="echoSkip","older choice made late never rewrites replay")

func skipped_after_reply() -> void:
	start()
	Week._put(t,"week/rest","REST")
	check(t.book.begin("week/rest"),"open rest choice")
	for n in 12:
		if t.book.page().has("choices"):break
		t.book.next()
	t.book.next(0)
	t.book.next(-1,true)
	save_load()
	Week._put(t,"week/seven","SEVEN")
	read("week/seven",0)
	check(t.book.get_entry("week/seven").props.echo=="echo0","skipping the last page cannot undo an answer")

func dry_week() -> void:
	start()
	for day in range(1,8):
		if day>1:jump(6)
		t.weather="sunny"
		jump(18)
	check(t.flags.has("week_rain") and not t.book.has("side/SIDE_RAIN"),"no invented rain")
	save_load()
	jump(6)
	t.weather="rainy"
	jump(18)
	branch("side/SIDE_RAIN","SIDE_RAIN")
	check(not t.flags.has("week_rain") and t.book.get_entry("side/SIDE_RAIN").day==8,"first real rain after a dry week")
	var size:=t.book.records.size()
	Week.settle(t)
	check(t.book.records.size()==size,"rain memory recorded once")

func variants() -> void:
	start()
	t.weather="rainy"
	jump(18)
	branch("side/SIDE_RAIN","SIDE_RAIN")
	t.weather="sunny"
	save_load()
	check(t.book.get_entry("side/SIDE_RAIN").props.weather=="rainy","weather frozen in journal")
	unlock()
	var location:=t.city.candidate(t,"apartments")
	var build:=t.build("apartments",location)
	good(build)
	if build.ok:
		t.projects[build.target].remaining=0
		good(t.complete_project(build.target))
		branch("week/room","ROOM_ALL")
	start()
	t.guided=false
	check(Steps.week_tip(t).is_empty(),"guidance switch")
	t.flags.term=true
	Week.settle(t)
	Week.offered(t,11)
	Week.meal(t)
	check(t.book.pending_side.is_empty() and t.book.pending_main.is_empty(),"no injection into scenario saves")

func run():
	SLOT="user://qa_first_week.json"
	for choice in [-1,0,1]:first_meal(choice)
	natural_week()
	skipped_after_reply()
	dry_week()
	later()
	variants()
	if FileAccess.file_exists(SLOT):DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT))
	sim.free()
	print("PASS" if errors==0 else "FAIL"," first week ",tests-errors,"/",tests)
	quit(errors)
