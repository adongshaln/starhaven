extends "res://tests/test_breeze.gd"

const Week=preload("res://scripts/settlement/story/FirstWeek.gd")

func advance_story(skip:=false) -> void:
	for step in 16:
		if not h.reader.visible:break
		h.reader.gate=0.
		h.reader.elapsed=1.
		if is_instance_valid(h.reader.caption):h.reader.caption.visible_ratio=1.
		h.reader.advance(0 if h.reader.last_beat.has("choices") else -1,skip)
		await frame(1)
	verify(not h.reader.visible and not w._stage_active and w.cast.is_empty(),"exit reader")
	await frame()

func check_scene(key:String,tab:int) -> void:
	var entry:=t.book.get_entry(key)
	h.read_from_journal(key,tab)
	await frame()
	verify(h.reader.visible and w._stage_active and t.book.current.key==key,"open "+key)
	verify(not w.level.visible and w.stage_props.get_child_count()>1,"furnished scene "+key)
	if entry.props.week=="SIDE_RAIN":
		verify(not w._rain.visible and w.stage_props.has_node("RainPool"),"after rain and reflected pool")
	verify(w._story_weather==entry.props.weather and w.cast.size()==entry.props.cast.size(),"weather and cast "+key)
	for actor in entry.props.cast:
		verify(actor in w.cast and w.cast[actor].is_visible_in_tree(),"actor "+actor)
	verify(Rect2(Vector2.ZERO,h.root.size).grow(1.).encloses(h.reader.board.get_global_rect()),"dialogue in viewport "+key)
	await advance_story()
	verify(w.level.visible and w._story_weather=="","back to town "+key)
	verify(h.mode=="history" and h.here.args.get("tab")==tab,"return to original shelf "+key)
	validate("back "+key)

func run() -> void:
	root.size=Vector2i(1280,800)
	begin()
	await frame()
	# The shared layout fixture suppresses the prologue for page tests.
	verify(t.book.begin("ST01") and t.book.next(-1,true),"skip prologue")
	verify(t.manual(["plot0"],"harvest").ok and t.offer("wheat",3).ok,"earn first chapter")
	h.refresh()
	verify(h.alert_button.visible and h.alert_button.text.contains(Week.UI.main_tab),"main badge")
	h.alert_button.pressed.emit()
	await frame()
	verify(h.reader.visible and t.book.current.get("key","")=="ST02","direct main alert")
	await advance_story(true)
	verify(not h.alert_button.visible and not t.book.pending_side.is_empty(),"side story stays optional")
	await page("updates")
	await page("history",{"tab":4})
	await check_scene("side/SIDE_ARISU",4)
	var saved:=t.book.save()
	await check_scene("side/SIDE_ARISU",4)
	verify(t.book.save()==saved,"replay is read-only")
	h.close()
	verify(t.build("kitchen").ok,"kitchen built")
	await page("morning")
	await page("duty",{"tab":2})
	# Exercise the remaining sets without depending on a particular seed for rain.
	for code:String in Week.Text.SCENES:
		if code in ["OFFER_READY","SIDE_ARISU"]:continue
		var side:=code.begins_with("SIDE_")
		var key:=("side/" if side else "fixture/")+code
		t.weather="rainy" if code=="SIDE_RAIN" else "sunny"
		Week._put(t,key,code)
		t.weather="sunny"
		await check_scene(key,4 if side else 0)
	for size in [Vector2i(1024,640),Vector2i(1280,720)]:
		root.size=size
		await frame()
		for tab in [0,4,5,1,2,3]:await page("history",{"tab":tab})
	await stop()
	print("PASS" if not failed else "FAIL"," week UI ",checks-failed,"/",checks," pages ",screens)
	quit(failed)
