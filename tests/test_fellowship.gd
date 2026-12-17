extends "res://tests/test_campaign.gd"
const Care=preload("res://scripts/settlement/Welfare.gd")
const Side=preload("res://scripts/settlement/story/Intervals.gd")
const Music=preload("res://scripts/settlement/Soundscape.gd")

func make_trusted(id:String,value:int):
	sim._change_player_affinity(id,value-t.affinity(id),"fixture")

func remember_choice():
	start()
	unlock()
	good(t.manual(["plot0"],"harvest"))
	var id:="arisu_maid"
	make_trusted(id,8)
	bad(t.share_time(id),"no morning meeting at lunch")
	jump(12)
	var at:=t.minute
	good(t.share_time(id))
	check(t.minute==at+30 and t.staff.pupils[id].outing==1,"thirty real minutes")
	bad(t.share_time(id),"a personal first cannot repeat")
	var key:="activity/"+id
	check(t.book.begin(key),"begin scene")
	t.book.next()
	check(t.book.page().has("choices"),"choice")
	save_load()
	t.book.next(0)
	check(t.book.tags.has(key+"/left") and t.book.page().speaker==id,"choice survived save")
	save_load()
	check(t.book.playhead==2,"resume after choice")
	check(t.book.next(),"end")
	var mood=t.resident(id).mood
	var trust:=t.affinity(id)
	var clock:=t.minute
	check(t.book.begin(key),"playback")
	t.book.next()
	t.book.next(1)
	check(t.book.next() and not t.book.tags.has(key+"/right"),"replaying does not change memories")
	check(t.resident(id).mood==mood and t.affinity(id)==trust and t.minute==clock,"no rewards or playtime on replay")
	t.farm.take("wheat",1)
	good(t.cook("wheat"))
	check(t.flags.simple_soup==1,"sparse meal cue")
	good(t.visit(id,"last_two"))
	var line=t.book.get_entry("moment/arisu_maid/1").pages.back()
	check(line.text==Side.Lines.VOICES.last_two[id],"author's exact scarcity response")
	bad(t.visit(id),"no same-day farming of chat")
	check(t.affinity_gains[id]<=6,"daily rapport limit")
	jump(22)
	check(t.conversation_topics("hina_dress")==["late"],"late night response")
	good(t.visit("hina_dress","late"))
	check(t.book.get_entry("moment/hina_dress/1").pages.back().text==Side.Lines.VOICES.late.hina_dress,"night lines use appropriate speaker")
	start()
	assign(2,"wood",0)
	bad(t.visit("ako_dress"),"no talking over beginning of shift")
	jump(9)
	bad(t.visit("ako_dress"),"busy student")
	jump(12)
	good(t.visit("ako_dress","thanks"))
	check(t.book.get_entry("moment/ako_dress/1").pages.back().text==Side.Lines.VOICES.thanks.ako_dress,"praise follows actual work")

func activities():
	for who:String in C.STUDENTS:
		start()
		t.staff.enroll(who)
		make_trusted(who,50)
		t.harvests=2
		t.pots=1
		var invitation:Array=Side.MOMENTS[who]
		var hour:=clampf(float(invitation[3])/60.,8.,21.)
		if hour>8.:jump(hour)
		good(t.share_time(who),who)
		var chapter:=t.book.get_entry("activity/"+who)
		check(chapter.props.who==who and chapter.pages.size()==2,"member-specific staging")
		check(t.book.begin(chapter.key),"open")
		t.book.next()
		t.book.next(1)
		check(t.book.page().text==invitation[9],"matching line")
		t.book.next()

func class_meeting():
	start()
	var id:="hina_dress"
	t.staff.pupils[id].xp["机械"]=2
	good(t.tasks.accept(t,"W03"))
	bad(t.tasks.contribute(t,"W03"),"wrong time")
	assign(1,"wood",1)
	jump(14)
	bad(t.tasks.contribute(t,"W03"),"actual shift prevents outing")
	jump(6)
	jump(14)
	good(t.tasks.contribute(t,"W03"))
	check(t.minute==870 and t.book.has("ST13") and t.tasks.wishes==1,"classroom meeting took 30m and completed once")
	bad(t.attend_class(id),"no second completion")
	save_load()
	check(t.book.get_entry("ST13").props.who==id,"same speaker after load")

func lessons():
	start()
	unlock()
	var id:="arisu_maid"
	make_trusted(id,19)
	bad(t.start_study(id,"营造"),"requires trust")
	make_trusted(id,20)
	good(t.start_study(id,"营造"))
	for i in range(3):
		assign(0,"wood",0)
		if i==0:assign(0,"stone",1)
		jump(18)
		if i==0:check(t.staff.pupils[id].study.progress==1,"one stamp per day")
		if i<2:
			save_load()
			jump(6)
	check(t.staff.pupils[id].study.is_empty() and t.staff.xp(id,"营造")==6 and t.staff.pupils[id].graduated.has("营造"),"three separate dates plus two bonus")
	bad(t.start_study(id,"营造"),"no duplicate diploma")
	bad(t.appoint(id,"n0"),"insufficient trust")
	make_trusted(id,62)
	good(t.appoint(id,"n0"))
	check(t.field_plan({"who":id,"job":"water","group":"n0"}).plots.size()==6,"local manual bonus")
	check(t.field_plan({"who":"ako_dress","job":"water","group":"n0"}).plots.size()==4,"no global bonus")
	save_load()
	check(t.steward("n0")==id,"steward saved")
	make_trusted("hina_dress",65)
	bad(t.appoint("hina_dress","n0"),"one at a time")
	good(t.appoint(id,""))
	check(t.field_plan({"who":id,"job":"water","group":"n0"}).plots.size()==4,"revoke bonus")

func soundcheck():
	var mgr:=Music.new()
	mgr.auto_load_settings=false
	root.add_child(mgr)
	check(Music.song("mine",8.,"sunny",0,false)=="caverns","mine score")
	check(Music.song("home",12.,"sunny",3,true)=="lanterns","festive override")
	check(Music.song("home",13.,"sunny",3,false)=="frost","season theme")
	check(Music.song("home",9.,"sunny",0,false,{"id":"outing","props":{"who":"hina_dress"}})=="afterglow","listening to the same piece")
	for key:String in Music.TITLES:
		var stream:=mgr.preload_track_stream(key)
		check(stream!=null and stream.stereo and stream.mix_rate==32000 and stream.loop_mode==AudioStreamWAV.LOOP_FORWARD and stream.loop_end==stream.data.size()/4,"stereo loop "+key)
	for key:String in Music.SOUNDS:
		var stream:=mgr.get_ui_chime_stream(key)
		check(stream!=null and stream.get_length()>.1 and stream.loop_mode==AudioStreamWAV.LOOP_DISABLED,"single physical sound "+key)
	mgr.set_trim("music",.41,false)
	var prefs:="user://qa_mixer.cfg"
	check(mgr.save_trims(prefs),"write trims")
	mgr.set_trim("music",.999,false)
	check(mgr.read_trims(prefs) and is_equal_approx(mgr.trims.music,.41),"read trims")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(prefs))
	mgr.stop_all_and_release()
	mgr.free()

func run():
	SLOT="user://qa_fellowship.json"
	remember_choice()
	activities()
	class_meeting()
	lessons()
	soundcheck()
	if is_instance_valid(sim):sim.free()
	for ext in ["",".previous",".writing"]:
		if FileAccess.file_exists(SLOT+ext):DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT+ext))
	print("PASS" if not errors else "FAIL"," fellowship ",tests-errors,"/",tests)
	quit(int(errors>0))
