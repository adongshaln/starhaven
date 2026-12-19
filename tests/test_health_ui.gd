extends "res://tests/test_breeze.gd"

const Health=preload("res://scripts/settlement/ui/HealthPanel.gd")

func press_label(parent:Node,label:String) -> bool:
	for child in parent.find_children("*","Button",true,false):
		if child.text==label and child.is_visible_in_tree() and not child.disabled:
			child.pressed.emit()
			return true
	return false

func advance_day() -> void:
	h.close()
	sim.jump_to_hour(6.)
	h.speed=0.
	await frame()

func run() -> void:
	root.size=Vector2i(1280,800)
	begin()
	await frame()
	verify(t.book.begin("ST01") and t.book.next(-1,true),"skip story")
	await page("city",{"tab":5,"who":t.staff.roster[0]})
	await advance_day()
	await advance_day()
	var warning:=Health.warning(t)
	verify(warning.get("tired",0)==4 and warning.get("sick",-1)==0,"warning before illness")
	await page("morning")
	verify(press_label(h.body,"分配住房"),"open housing from warning")
	await frame()
	verify(h.mode=="city" and h.here.args.tab==2,"correct housing tab")
	var who:String=t.staff.roster[0]
	verify(press_label(h.body,Health.status(t,who)),"open night report")
	await frame()
	verify(h.mode=="city" and h.here.args.tab==5,"report tab")
	validate("first report")
	for d in 3:
		if Health.warning(t).get("sick",0)>0:break
		await advance_day()
	var patients:=t.staff.roster.filter(func(id):return t.city.health.is_sick(id))
	verify(not patients.is_empty(),"sick roster through the clock")
	if patients:
		who=patients[0]
		var before:=t.city.health.save()
		await page("morning")
		await page("city",{"tab":2})
		await page("city",{"tab":5,"who":who})
		await page("wellbeing",{"id":who})
		await page("staff",{"day":t.day})
		for id:String in patients:
			verify(not h.school_pages._match_day(id,t.day,1) and h.school_pages._match_day(id,t.day,2),"sick filters "+id)
		if patients.size()==t.staff.roster.size():
			verify(not press_label(h.content,"快速排班"),"no quick jobs when everyone is resting")
		var disabled:=0
		for btn in h.body.find_children("*","Button",true,false):
			if btn.disabled and btn.tooltip_text==Health.roster(t,who):disabled+=1
		verify(disabled==2,"two unavailable shifts explained")
		await page("shift",{"id":who,"day":t.day,"half":0})
		verify(t.city.health.save()==before,"no settlement from opening a panel")
	for kind in ["infirmary","bathhouse"]:await page("city",{"tab":1,"kind":kind})
	await stop()
	print("PASS" if not failed else "FAIL"," health UI ",checks-failed,"/",checks," pages ",screens)
	quit(failed)
