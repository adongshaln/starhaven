extends "res://tests/test_campaign.gd"

const Club=preload("res://scripts/settlement/AfterClass.gd")
const S=preload("res://scripts/settlement/School.gd")
const A:="arisu_maid"
const H:="hina_dress"
const D:="ako_dress"
const O:="hoshino"

func pilot():
	start()
	check(Club.room(t)=="camp","first campsite can host")
	for who in C.STUDENTS:
		check(who in Club.LOANS and Club.LOANS[who][0] in Club.NIGHTS,"personal corner "+who)
	bad(t.club.settle(t,"pages",[A,H],3),"not time yet")
	check(t.minute==480 and not t.first_bell,"no free progress")
	jump(18)
	var now:=t.minute
	var event:=t.club.favorite(t)
	check(t.club.suggestion(t,event)==t.club.suggestion(t,event),"same guests")
	var bad_cases:=[[],[A],[H,H],[A,H,"not-local"],[A,H,D,O,"mika"],[H,0]]
	for group in bad_cases:bad(t.club.settle(t,event,group,2),"invalid company")
	bad(t.club.settle(t,"unknown",[A,H],3),"unknown activity")
	bad(t.club.settle(t,event,[A,H],0),"no unfinished awards")
	bad(t.club.settle(t,event,[A,H],4),"bounded stars")
	check(t.minute==now and t.club.records.is_empty(),"no charge for bad requests")
	var score:=t.affinity(A)
	var pair:float=t.engine.rel_graph.get_affinity(A,H)
	var before:=S.state_of(t.resident(A))
	var other:=S.state_of(t.resident(D))
	var people:=[A,H]
	var pick:=t.club.settle(t,"signal",people,3,"全部通水")
	good(pick)
	check(t.minute==1115 and t.club.count==1,"time only on completion")
	check(pick.record.change[A].mood==4 and pick.record.change[H].mood==3,"individual interests")
	check(S.state_of(t.resident(A))==before+Vector3i(0,4,-3),"actual gains")
	check(t.affinity(A)==score+2 and t.engine.rel_graph.get_affinity(A,H)==pair+1,"both kinds of trust")
	check(S.state_of(t.resident(D))==other,"only the company")
	people.clear()
	pick.record.crew.clear()
	check(t.club.records[0].crew==[A,H] and t.book.has("club/signal"),"independent keepsake")
	save_load()
	bad(t.club.settle(t,"music",[A,D],1),"one round a day after load")
	check(t.club.best.signal==3 and t.club.visits[A]==1,"permanent progress")
	bad(t.club.fit(t,A),"second meeting or outing required")
	jump(18)
	jump(18)
	good(t.club.settle(t,"signal",[A,H],1))
	check(t.club.best.signal==3 and t.club.visits[A]==2 and A in t.club.records[0].unlocked,"nonconsecutive attendance")
	bad(t.club.fit(t,A),"respect budget")
	t.points=500;t.items.wood=8
	good(t.club.fit(t,A))
	check(t.points==380 and t.items.wood==4 and t.club.displayed.signal==A,"pay furniture once")
	good(t.club.fit(t,A))
	check(t.club.displayed.is_empty(),"put in storage")
	good(t.club.fit(t,A))
	check(t.points==380 and t.items.wood==4,"free reinstall")
	save_load()
	jump(18)
	t.resident(A).mood=55
	t.resident(A).stress=34
	var bond:=t.club.settle(t,"music",[A,D],2)
	good(bond)
	check(bond.record.change[A].mood==4 and bond.record.change[A].stress==-4,"displayed item bonus")
	check(t.staff.pupils[A].diary.back().key=="club","welfare log")
	check(t.club.displayed.signal==A and t.club.visits[D]==1,"persistent furniture")
	var saved:=t.save()
	check(Town.valid(saved),"current format")
	saved.erase("club")
	check(Town.valid(saved),"old version")
	for problem in ["wrong_owner","absent_member","wrong_date","wrong_grade","bad_delta","bad_unlocks","unearned_display","lost_score","extra_visit","extra_record","repeat_unlock","quiet_text"]:
		saved=t.save()
		var row=saved.club.records[0]
		match problem:
			"wrong_owner":saved.club.displayed.music=A
			"absent_member":row.crew.append("bad_id")
			"wrong_date":row.date=0
			"wrong_grade":row.stars=5
			"bad_delta":row.change[A].mood="unexpected"
			"bad_unlocks":row.unlocked=[O]
			"unearned_display":saved.club.displayed.music=H
			"lost_score":saved.club.best.clear()
			"extra_visit":saved.club.visits[D]+=1
			"extra_record":saved.club.count+=1
			"repeat_unlock":row.unlocked=[A,A]
			"quiet_text":saved.club.quiet="yes"
		check(not Town.valid(saved),"reject "+problem)

func visuals():
	const Art=preload("res://scripts/settlement/view/SeasonModels.gd")
	const Stand=preload("res://scripts/settlement/view/InvitationStand.gd")
	var art:=Art.new()
	for path in ["evening_chime","evening_easel","class_keepsake","club_canvas","club_oak","club_table","club_stool"]:
		check(ResourceLoader.exists(art.asset_path(path)),"host prop "+path)
	for kind in Club.NIGHTS:
		check(kind in Stand.PINS and ResourceLoader.exists(art.asset_path(Club.NIGHTS[kind][3])),"invitation emblem "+kind)
	for kind in Stand.OFFSETS:
		var local:Vector3=Stand.OFFSETS[kind]
		for turn in 4:
			var plot:=B.make(kind,"home",Vector2i(-10,-9),turn)
			var mid:=B.position(plot)+B.offset(plot)
			for n in 8:
				var offset:Vector3=Stand.PANEL.get_endpoint(n)
				var corner:=local+offset.rotated(Vector3.UP,-.112 if kind=="dorm" else .112)*.933
				var point:=mid+corner.rotated(Vector3.UP,-turn*PI*.5)
				check(B.bounds(plot).has_point(B.cell(point)),"stand fits %s turn %d"%[kind,turn])

func invitations():
	start()
	check(t.club.invitation(t).is_empty(),"no morning invitation")
	bad(t.club.quiet(t),"no dismissal in advance")
	jump(18)
	var offer:=t.club.invitation(t)
	check(offer.get("site","")=="hall" and offer.get("venue","")=="camp","real camp site")
	if offer.is_empty():return
	var before:=t.save()
	check(offer==t.club.invitation(t) and t.save()==before,"read-only suggestion")
	check(t.club.supports(offer.leader,offer.activity) and offer.leader in offer.crew,"host likes the proposed activity")
	check(t.club.together(t,offer.activity,offer.crew)=="","accept as proposed")
	t.staff.requests=[offer.leader]
	check(offer.leader not in t.club.invitation(t).get("crew",[]),"no exhausted host")
	t.staff.requests.clear()
	t.sea.trip={"at_sea":true,"crew":[offer.leader],"delivery":true}
	check(offer.leader not in t.club.invitation(t).get("crew",[]),"no invitation from sea")
	t.sea.trip.clear()
	t.staff.strike={"people":offer.crew}
	check(t.club.invitation(t).is_empty(),"no pressure during strike")
	t.staff.strike.clear()
	t.staff.requests=t.staff.roster.slice(1)
	check(t.club.invitation(t).is_empty(),"no one-person meeting")
	t.staff.requests.clear()
	t.ambient_talk=false
	check(t.club.invitation(t).is_empty() and t.club.opening(t)=="","quiet preference affects prompts only")
	t.ambient_talk=true
	var bond:=t.affinity(offer.leader)
	good(t.club.quiet(t))
	bad(t.club.quiet(t),"not dismissible twice")
	check(t.minute==1080 and t.affinity(offer.leader)==bond and t.club.count==0,"dismissal costs nothing")
	save_load()
	check(t.club.invitation(t).is_empty() and t.club.quiet_day==t.day,"remember tonight")
	good(t.club.settle(t,offer.activity,offer.crew,2),"manual entry still allowed")
	jump(18)
	check(not t.club.invitation(t).is_empty(),"new evening")
	jump(21.5)
	check(t.club.invitation(t).is_empty(),"too late for a prompt")

func schedule():
	start()
	jump(18)
	var crew:=[A,H]
	t.staff.requests=[H]
	check(not H in t.club.suggestion(t,"music"),"protect rest")
	bad(t.club.settle(t,"music",crew,2),"rest request")
	t.staff.requests.clear()
	t.staff.strike={"people":crew}
	bad(t.club.settle(t,"music",crew,2),"collective break")
	t.staff.strike.clear()
	t.staff.pupils[A].stop=true
	bad(t.club.settle(t,"music",crew,2),"recovery")
	t.staff.pupils[A].stop=false
	t.sea.trip={"at_sea":true,"crew":[A],"delivery":true}
	bad(t.club.settle(t,"music",crew,2),"at sea")
	t.sea.trip.clear()
	t.resident(H).energy=14.
	bad(t.club.settle(t,"music",crew,2),"too tired")
	t.resident(H).energy=65.
	good(t.remove("hall"))
	bad(t.club.settle(t,"music",crew,2),"lost the tent")
	t.layout.set_piece("dorm",B.recommended("dorm"))
	t.built.dorm=1
	check(Club.room(t)=="dorm","dorm substitute")
	jump(21.+20./60.)
	good(t.club.settle(t,"music",crew,2))
	check(is_equal_approx(t.minute,1315.) and not t.fed,"before supper")
	jump(22)
	check(t.dining.last_served==t.day and not t.fed and t.ledger.served.is_empty(),"evening bell with no fabricated supper")
	jump(21.5)
	bad(t.club.settle(t,"music",crew,2),"too late")

func salon():
	start()
	boost()
	unlock()
	build_now("dorm")
	for id in C.STUDENTS:
		if id not in t.staff.roster:good(t.invite(id))
	check(t.staff.roster.size()==14,"full roster")
	for n in 34:
		jump(18)
		var activity:String=Club.NIGHTS.keys()[n%4]
		var crew:=t.club.suggestion(t,activity)
		check(crew.size()==4,"full evening")
		var happy:=t.joy
		good(t.club.settle(t,activity,crew,1+n%3))
		check(t.joy==mini(100,happy+2*int(n==3)),"milestone once")
		if n%7==0:save_load()
	for id in C.STUDENTS:
		check(t.club.visits[id]>=2,"rotate guests "+id)
		good(t.club.fit(t,id))
	check(t.club.count==34 and t.club.records.size()==Club.KEEP and t.club.records.back().date==7,"bounded timeline")
	check(t.club.best.size()==4 and t.club.furniture.size()==14 and t.club.displayed.size()==4,"collection and rooms")
	check(t.book.has("club/all"),"milestone")
	var original:Dictionary=t.club.save()
	save_load()
	check(t.club.save()==original,"complete collection and history survive")
	var balance:=t.points
	for id in C.STUDENTS:good(t.club.fit(t,id))
	check(t.points==balance,"no double spending on switches")

func run():
	SLOT="user://qa_after_class.json"
	visuals()
	pilot()
	invitations()
	schedule()
	salon()
	if is_instance_valid(sim):sim.free()
	print("PASS" if not errors else "FAIL"," evening activities ",tests-errors,"/",tests)
	quit(1 if errors else 0)
