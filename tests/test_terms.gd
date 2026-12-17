extends "res://tests/test_campaign.gd"
const Terms=preload("res://scripts/settlement/Terms.gd")
const Art=preload("res://scripts/settlement/view/SeasonModels.gd")
const Archive=Terms.Shelf.Archive

func reach(id:String) -> void:
	match id:
		"club":
			var offer:=t.club.invitation(t)
			check(offer.size()>0 and t.pots>=t.required_meals(),"premade supper")
			good(t.club.settle(t,offer.activity,offer.crew,2),"gathering")
		"machine":
			var order:=t.vehicle_order()
			check(order.get("job")=="reap" and order.who=="arisu_maid","active harvest")
			var before:=t.farm.quantity("wheat")
			jump(12)
			check(t.farm.quantity("wheat")>before and t.staff.active_job("arisu_maid").is_empty(),"machine receipt")
		"shore":
			check(t.sea.landed(),"resumes on island")
			good(t.sea.work(t,"repair"))
			good(t.sea.work(t,"gather"))
			jump(18)
			check(t.sea.trips==1 and not t.sea.away(),"returned")
		"market":
			check(t.market.open(t) and t.market.stalls.size()==4 and t.market.clerk(t)=="ako_dress","in market")
			jump(18)
			check(t.market.history.front().income>0 and t.ledger.market==t.market.history.front().income,"sale paid")
		"campus":
			check(t.districts.all_done(),"all stations")
			assign(1,"seminar",0,{"target":"river_wheel"})
			jump(9)
			save_load()
			jump(12)
			check(t.districts.rolls.river_wheel.latest==t.day,"real class after load")
		"lesson":
			var subject:="营造"
			check(subject in t.lessons.projects,"lesson recorded")
			for n in 2:
				good(t.lessons.answer(t,subject,n,t.lessons.question(subject).right))
				if n==0:save_load()
			good(t.staff.assign(t,"yuuka_pajama",t.day+1,0,{"job":"wood"}))
			jump(6)
			jump(12)
			good(t.lessons.sign(t,subject))

func sample(id:String) -> void:
	var source:=Terms.file(id)
	var fingerprint:=FileAccess.get_sha256(source)
	var data:=Archive.read(source)
	check(not data.is_empty() and Terms.matches(id,data),"valid template "+id)
	if data.is_empty():return
	var route:=Terms.fork(id)
	check(route.type=="fork" and route.load==source and route.path.begins_with("user://starhaven_"),"isolated destination")
	check(not FileAccess.file_exists(route.path),"reading does not create files")
	start()
	check(sim.load_from_file(route.load),"load actual progression")
	t=sim.township
	t.star_name=route.name
	Terms.start(t,id)
	check(t.day==Terms.LIST[id].time[0] and t.minute==Terms.LIST[id].time[1],"saved date")
	check(t.book.unread.is_empty() and t.book.current.is_empty(),"clean pause")
	check(Terms.pending(t)==id and not Terms.achieved(t,id),"unplayed")
	check(sim.save_to_file(route.path),"install new town")
	var alt:=Terms.fork(id)
	check(alt.load==route.load and alt.path!=route.path and not FileAccess.file_exists(alt.path),"independent second branch")
	save_load()
	reach(id)
	check(Terms.achieved(t,id) and t.flags.has("term_done") and not Terms.pending(t),"reached goal "+id)
	check(t.book.has("term/"+id),"archived moment "+id)
	var n:=t.book.records.size()
	Terms.check(t)
	check(n==t.book.records.size(),"no duplicate notification")
	save_load()
	check(Terms.pending(t)=="" and t.star_name==Terms.LIST[id].label,"completed progression persists")
	check(sim.load_from_file(route.path),"original copy still playable")
	t=sim.township
	check(Terms.pending(t)==id,"starting point unchanged")
	good(Terms.hide(t))
	save_load()
	check(Terms.pending(t)=="" and not Terms.achieved(t,id),"opt out")
	check(fingerprint==FileAccess.get_sha256(source),"unchanged resource")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(route.path))

func run():
	SLOT="user://qa_sample_progress.json"
	var art:=Art.new()
	check(Terms.fork("../classic").is_empty() and Terms.file("unknown")=="","static source allowlist")
	for id in Terms.LIST:
		check(ResourceLoader.exists(art.asset_path(Terms.LIST[id].asset)),"preview resource "+id)
		sample(id)
	if is_instance_valid(sim):sim.free()
	print("PASS" if not errors else "FAIL"," six playable terms ",tests-errors,"/",tests)
	quit(1 if errors else 0)
