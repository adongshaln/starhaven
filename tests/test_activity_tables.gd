extends "res://tests/test_campaign.gd"
const Games=preload("res://scripts/settlement/ClubTable.gd")
const Club=preload("res://scripts/settlement/AfterClass.gd")
const Lens=preload("res://scripts/settlement/view/FollowCamera.gd")

func random_tables():
	var game:=Games.new()
	var clone:=Games.new()
	var varieties:={}
	var examples:=int(OS.get_environment("STARHAVEN_PUZZLES"))
	if examples<=0:examples=500
	for kind in Club.NIGHTS:
		variety(game,clone,kind,examples,varieties)
		if errors:break
	print("CHECK game samples ",examples," unique ",varieties)

func variety(game:Games,clone:Games,kind:String,examples:int,varieties:Dictionary):
	var samples:={}
	for seed_key in examples:
		game.begin(kind,seed_key*1173,seed_key+1)
		clone.begin(kind,seed_key*1173,seed_key+1)
		check(game.slots==clone.slots and game.verses==clone.verses,"repeatable")
		check(game.press(-1)=="" and game.press(game.slots.size())=="" and game.rating()==0,"timing or index")
		var roll=game.verses if kind=="music" else game.slots
		samples[str(roll)]=true
		if kind=="pages":
			for pose in game.slots:check(game.slots.count(pose)==2,"four pairs")
		if kind=="blooms":check(game.distance()>=3,"scramble blooms")
		if kind=="signal":
			check(game.running.size()<9,"starts dry")
			var count:=0
			for i in 9:
				for s in 4:
					if not game.solution[i]&(1<<s):continue
					var other:=Games.adjacent(i,s)
					check(other>=0 and game.solution[other]&(1<<((s+2)%4))!=0,"water stays in bounds")
					count+=1
			check(count==16,"eight edges")
		var press_count:=0
		while not game.done and press_count<38:
			var help:=game.hint()
			if not help:break
			for cell in help:
				check(game.press(cell)!="","valid move "+kind+" "+str(seed_key))
				press_count+=1
		check(game.rating()==3,"can achieve three stars "+kind+" "+str(seed_key))
		check(game.done and game.hint().is_empty() and game.press(0)=="" and game.score_text()!="","single settlement")
		if kind=="signal":check(game.running.size()==9,"all watered")
		if kind=="blooms":check(game.distance()==0 and game.solution==game.slots and game.moves+1==game.budget,"optimal bloom swaps")
		if errors:break
	varieties[kind]=samples.size()
	check(samples.size()>=mini(16,examples),"does not repeat every day")

func mistakes():
	var table:=Games.new()
	table.begin("pages",551,3)
	check(table.press(0)=="pick" and table.press(0)=="","no self matching")
	for i in 8:
		if table.slots[i]!=table.slots[0]:
			check(table.press(i)=="miss","different books")
			break
	var pair:=table.hint()
	check(table.press(pair[0])=="pick" and table.press(pair[1])=="match","matching books")
	check(table.press(pair[0])=="","cannot reuse paid pair")
	table.begin("music",17,1)
	check(table.press((table.verses[0][0]+1)%4)=="again" and table.step==0,"reset after wrong note")
	table.helpers+=1
	for chorus in table.verses:
		for key in chorus:table.press(key)
	check(table.done and table.rating()==2 and table.verse==4,"assisted rating")
	table.begin("blooms",441,2)
	check(table.press(1)=="pick" and table.press(1)=="cancel" and table.moves==0,"cancelled swap")

func framing():
	var boxes:={"far":AABB(Vector3(-2,0,2.4),Vector3(4.,3.,2.))}
	check(not Lens.clear_line(boxes,Vector3.ZERO,0.,.38),"foreground wall")
	var pitch:=Lens.desired_pitch(boxes,Vector3.ZERO,0.,.38)
	check(pitch>.38 and Lens.clear_line(boxes,Vector3.ZERO,0.,pitch),"automatic clearance")
	check(is_equal_approx(Lens.desired_pitch(boxes,Vector3.ZERO,PI,.38),.38),"wall behind")
	var viewer:=Lens.new()
	viewer.magnify(-250.)
	viewer.tilt(1.,11.)
	check(not viewer.automatic and is_equal_approx(viewer.pitch,Lens.HIGH) and viewer.zoom>=2.3,"manual view")
	viewer.reset()
	check(viewer.automatic and viewer.zoom>3.,"resume")

func run():
	random_tables()
	mistakes()
	framing()
	print("PASS" if errors==0 else "FAIL"," tabletop ",tests-errors,"/",tests)
	quit(int(errors>0))
