extends "res://tests/test_campaign.gd"

## 0.22 K: the infirmary is a passive same-zone service and the bathhouse is
## a real six-seat leisure venue. Both use the ordinary BLOCKS construction,
## move, storage and demolition pipeline.

const Art=preload("res://scripts/settlement/view/SeasonModels.gd")
const Rules=preload("res://scripts/settlement/ZoneRules.gd")
const SeasonDesk=preload("res://scripts/settlement/ui/SeasonUI.gd")
const World=preload("res://scripts/settlement/view/TownView.gd")

class Host extends Node:
	var audio_manager:=preload("res://scripts/settlement/Soundscape.gd").new()

var shell:Host
var w
var desk

func finish_site(kind:String,where:Dictionary={}) -> String:
	var result:=t.build(kind,where)
	good(result,kind)
	if not result.ok:return ""
	var id:String=result.target
	t.projects[id].remaining=0
	good(t.complete_project(id),kind)
	return id

func found_town() -> void:
	t.city.founded_day=maxi(1,t.day)
	t.city.streak=3

func ready_town() -> void:
	start()
	boost()
	t.staff.auto_feed=true
	build_now("kitchen")
	build_now("well")
	build_now("mill")
	found_town()

func blueprints_and_models() -> void:
	for kind in ["infirmary","bathhouse"]:
		check(kind in C.BLOCKS and not kind in C.PROJECTS and not kind in C.DECOR,"BLOCKS registry "+kind)
		check(kind in B.EXTRAS and kind in B.FOREGROUND and B.has_door(kind),"board registration "+kind)
	check(C.name_of("infirmary")=="保健室" and C.name_of("bathhouse")=="星穗汤屋","health names")
	var inf:Dictionary=C.BLOCKS.infirmary
	var bath:Dictionary=C.BLOCKS.bathhouse
	check(C.cost(inf)=={"cost":340,"wood":7,"stone":5} and inf.work==2,"infirmary cost and work")
	check(C.cost(bath)=={"cost":480,"wood":9,"stone":7} and bath.work==3,"bathhouse cost and work")
	check(inf.get("founded",false)==true and not inf.has("needs"),"infirmary needs formal founding only")
	check(bath.get("founded",false)==true and bath.get("needs",[])==["well","mill"],"bathhouse needs well, mill and founding")
	for key in ["beds","seats","reach","mood","relief","activity"]:
		check(not inf.has(key),"infirmary has no "+key)
	check(not bath.has("beds"),"bathhouse has no beds")
	check(bath.seats==6 and bath.reach==64 and bath.mood==3 and bath.relief==6 and bath.activity=="stretch","bathhouse leisure spec")
	check(is_equal_approx(float(inf.scale),1.0) and is_equal_approx(float(bath.scale),1.0),"settlement models use scale 1")
	var ip:Dictionary=B.profile("infirmary")
	var bp:Dictionary=B.profile("bathhouse")
	check(ip.w==8 and ip.h==8 and ip.grade==2,"infirmary 8x8 grade 2")
	check(bp.w==10 and bp.h==8 and bp.grade==3,"bathhouse 10x8 grade 3")
	for turn in 4:
		check(B.shape("infirmary",turn)==Vector2i(8,8),"infirmary shape turn "+str(turn))
		check(B.shape("bathhouse",turn)==(Vector2i(8,10) if turn%2 else Vector2i(10,8)),"bathhouse shape turn "+str(turn))
		var isite:=B.make("infirmary",B.NORTH,Vector2i(31,103),turn)
		var bsite:=B.make("bathhouse",B.NORTH,Vector2i(31,103),turn)
		for cell in B.apron(isite):check(not B.bounds(isite).has_point(cell),"infirmary apron outside "+str(turn))
		for cell in B.apron(bsite):check(not B.bounds(bsite).has_point(cell),"bathhouse apron outside "+str(turn))
	var art:=Art.new()
	check(art.asset_path("infirmary")=="res://assets/library/settlement/infirmary.glb","infirmary settlement path")
	check(art.asset_path("bathhouse")=="res://assets/library/settlement/bathhouse.glb","bathhouse settlement path")
	check(art.asset_path("cottage")=="res://assets/library/buildings/bldg_suburban_villa.glb","legacy cottage path")
	check(art.asset_path("apartments")=="res://assets/library/buildings/kk_emerald_rooftop_apt.glb","legacy apartments path")
	check(art.asset_path("bakery")=="res://assets/library/settlement/bakery.glb","0.21 settlement path stays")
	check(Rules.is_enabled_building("infirmary") and Rules.is_enabled_building("bathhouse"),"ZoneRules enabled automatically by BLOCKS")
	check(Rules.building("infirmary")==Rules.BUILDINGS.infirmary and Rules.building("bathhouse")==Rules.BUILDINGS.bathhouse,"no duplicated zone coefficients")
	check(not Rules.is_enabled_building("plaza_fountain"),"0.23 fountain stays unavailable")
	check(Rules.has_tag("infirmary","care") and Rules.has_tag("bathhouse","warm_light") and Rules.has_tag("bathhouse","bath"),"reserved tags activate")

func prerequisites_and_rights() -> void:
	start()
	boost()
	var snap:=t.save()
	check(t.requirement("infirmary")=="先完成正式建镇","infirmary locked before founding")
	check(t.requirement("bathhouse")=="先启用引水井","bathhouse locked before well")
	bad(t.build("infirmary",B.make("infirmary",B.HOME,Vector2i(25,-17))),"cannot order infirmary before founding")
	bad(t.build("bathhouse",B.make("bathhouse",B.HOME,Vector2i(25,-17))),"cannot order bathhouse before well")
	check(t.save()==snap,"locked health orders leave no side effects")
	build_now("kitchen")
	check(t.requirement("bathhouse")=="先启用引水井","bathhouse still wants well after kitchen")
	build_now("well")
	check(t.requirement("bathhouse")=="先启用山风磨坊","bathhouse wants mill after well")
	check(t.requirement("infirmary")=="先完成正式建镇","infirmary still wants founding")
	bad(t.build("bathhouse",B.make("bathhouse",B.HOME,Vector2i(25,-17))),"cannot order bathhouse before mill")
	build_now("mill")
	check(t.requirement("bathhouse")=="先完成正式建镇","bathhouse also needs founding after mill")
	check(t.requirement("infirmary")=="先完成正式建镇","infirmary awaits founding after well and mill")
	bad(t.build("bathhouse",B.make("bathhouse",B.HOME,Vector2i(25,-17))),"cannot order bathhouse before founding")
	found_town()
	check(t.requirement("infirmary")=="" and t.requirement("bathhouse")=="","both unlock at founding with well and mill active")
	# A started bathhouse keeps its right to finish and serve when the well is
	# stored. A stored bathhouse can still be put back without a live well.
	var pending_res:=t.build("bathhouse",B.make("bathhouse",B.HOME,Vector2i(25,-17)))
	good(pending_res,"order first bathhouse")
	var pending:String=pending_res.target
	var well_site:Dictionary=t.layout.pieces.well.duplicate()
	good(t.remove("well",true),"store well while bathhouse is in progress")
	check(t.requirement("bathhouse")=="先启用引水井","new bathhouse blocked when well is stored")
	bad(t.build("bathhouse",B.make("bathhouse",B.HOME,Vector2i(25,-17))),"cannot build a new bathhouse without the well")
	t.projects[pending].remaining=0
	good(t.complete_project(pending),"in-progress bathhouse still completes")
	check(t.active(pending) and t.has_service(B.HOME,"bathhouse"),"built bathhouse keeps its service")
	check(t.city.plan(t).venues.get(pending,{}).get("capacity",0)==6,"stored well does not close the built bathhouse")
	good(t.remove(pending,true),"store bathhouse without a live well")
	good(t.move(pending,B.make("bathhouse",B.HOME,Vector2i(25,-17))),"stored bathhouse has the right to be put back")
	check(t.active(pending) and t.has_service(B.HOME,"bathhouse"),"put-back bathhouse serves again")
	good(t.move("well",well_site),"put the well back")
	check(t.requirement("bathhouse")=="","new bathhouse orders reopen after the well returns")

func infirmary_service_states() -> void:
	ready_town()
	check(not t.has_service(B.HOME,"infirmary") and not t.has_service(B.NORTH,"infirmary"),"no service without a site")
	t.city._key=[]
	t.has_service(B.HOME,"infirmary")
	check(t.city._key.is_empty(),"has_service never computes city.plan")
	var res:=t.build("infirmary",B.make("infirmary",B.HOME,Vector2i(25,-17)))
	good(res,"order infirmary in home")
	var a:String=res.target
	check(not t.active(a) and not t.has_service(B.HOME,"infirmary"),"pending infirmary is not a service")
	check(t.city.zone_snapshot(t,B.HOME).sources.all(func(row):return row.id!=a),"pending infirmary has no zone stats source")
	t.projects[a].remaining=0
	good(t.complete_project(a),"finish infirmary")
	check(t.active(a) and t.has_service(B.HOME,"infirmary"),"finished infirmary serves its zone")
	check(not t.has_service(B.NORTH,"infirmary"),"the other zone cannot borrow the infirmary")
	var rows:Array=t.city.zone_snapshot(t,B.HOME).sources.filter(func(row):return row.id==a)
	check(rows.size()==1 and rows[0].kind=="infirmary" and rows[0].comfort==5 and rows[0].happy==2,"ZoneRules cares for the built infirmary")
	var north_site:=B.make("infirmary",B.NORTH,Vector2i(31,103))
	var pts:=t.points
	good(t.move(a,north_site),"relocate infirmary to north")
	check(t.points==pts-34,"cross-zone move charges 10 percent")
	check(t.layout.pieces[a].zone==B.NORTH,"site.zone holds the real zone")
	check(not t.has_service(B.HOME,"infirmary") and t.has_service(B.NORTH,"infirmary"),"service follows the moved site")
	check(t.city.zone_snapshot(t,B.HOME).sources.all(func(row):return row.id!=a),"old zone drops the moved source")
	check(t.city.zone_snapshot(t,B.NORTH).sources.filter(func(row):return row.id==a).size()==1,"new zone gains the moved source")
	good(t.remove(a,true),"store infirmary")
	check(a in t.layout.stored and not t.active(a),"stored infirmary is inactive")
	check(not t.has_service(B.NORTH,"infirmary") and not t.has_service(B.HOME,"infirmary"),"stored infirmary supplies nothing")
	good(t.move(a,north_site),"restore infirmary from storage")
	check(t.active(a) and t.has_service(B.NORTH,"infirmary"),"restored infirmary serves north")
	var wood0:int=t.items.wood
	var stone0:int=t.items.stone
	good(t.remove(a,false),"demolish infirmary")
	check(t.items.wood==wood0+4 and t.items.stone==stone0+3,"infirmary demolition returns 60 percent")
	check(not t.active(a) and not t.has_service(B.NORTH,"infirmary"),"demolished infirmary leaves no service")
	# Two same-zone infirmaries: storing one must not cancel the other.
	var s1:=finish_site("infirmary",B.make("infirmary",B.HOME,Vector2i(25,-17)))
	var s2:=finish_site("infirmary",B.make("infirmary",B.HOME,Vector2i(35,-17)))
	check(s1!="" and s2!="" and s1!=s2,"two infirmaries use distinct site ids")
	check(t.has_service(B.HOME,"infirmary"),"two infirmaries serve the zone")
	check(t.city.zone_snapshot(t,B.HOME).sources.filter(func(row):return row.kind=="infirmary").size()==2,"zone stats count both infirmaries once each")
	good(t.remove(s1,true),"store one of two infirmaries")
	check(t.has_service(B.HOME,"infirmary"),"the remaining active infirmary still serves")
	check(not t.active(s1) and t.active(s2),"only the stored site is inactive")
	check(t.city.zone_snapshot(t,B.HOME).sources.filter(func(row):return row.kind=="infirmary").size()==1,"one infirmary remains in zone stats")
	good(t.remove(s2,true),"store the other infirmary")
	check(not t.has_service(B.HOME,"infirmary"),"the service ends when all are stored")
	good(t.move(s2,B.make("infirmary",B.HOME,Vector2i(35,-17))),"put one infirmary back")
	check(t.has_service(B.HOME,"infirmary"),"restored infirmary serves again")

func bathhouse_actual_visit() -> void:
	ready_town()
	var res:=t.build("bathhouse",B.make("bathhouse",B.HOME,Vector2i(25,-17)))
	good(res,"order home bathhouse")
	var bh:String=res.target
	check(not t.has_service(B.HOME,"bathhouse"),"pending bathhouse is not a venue")
	t.projects[bh].remaining=0
	good(t.complete_project(bh),"finish bathhouse")
	check(t.active(bh),"bathhouse active")
	var apt:=finish_site("apartments",B.make("apartments",B.HOME,Vector2i(35,-17)))
	check(apt!="","same-zone apartment built beside the bathhouse")
	var p:=t.city.plan(t)
	check(p.venues.has(bh) and p.venues[bh].capacity==6 and p.seats==6,"bathhouse opens six seats")
	check(p.homes.has(apt) and p.homes[apt].people.size()==4,"four residents live in the same zone")
	check(p.venues[bh].people.size()==4 and p.covered==4,"all four same-zone residents get a seat")
	jump(19)
	check(t.city.site_for(t,t.staff.roster[0])==bh,"19:00 schedule targets the bathhouse")
	var person=t.resident(t.staff.roster[0])
	person.mood=50
	person.stress=40
	jump(20)
	check(person.mood==53 and person.stress==34,"bathhouse visit gives +3 mood and -6 stress once")
	check(t.city.visits.get(t.staff.roster[0],{}).get("kind","")=="bathhouse" and t.city.visits[t.staff.roster[0]].attend,"actual bathhouse visit is recorded")
	check(t.city.visits.size()==4,"all four residents actually attended")
	save_load()
	check(t.save().version==4 and Town.valid(t.save()),"V4 save valid with bathhouse visit")
	var before:=t.staff.state_of(t.resident(t.staff.roster[0]))
	t.city.evening(t)
	check(t.staff.state_of(t.resident(t.staff.roster[0]))==before,"reloaded bathhouse evening does not repeat")
	check(t.has_service(B.HOME,"bathhouse"),"bathhouse service survives the save")

func bathhouse_weather_and_zones() -> void:
	ready_town()
	var bh:=finish_site("bathhouse",B.make("bathhouse",B.HOME,Vector2i(25,-17)))
	t.weather="rainy"
	check(t.city.plan(t).venues[bh].capacity==6,"rain does not cut indoor bathhouse seats")
	t.weather="snow"
	check(t.city.plan(t).venues[bh].capacity==6,"snow does not cut indoor bathhouse seats")
	t.weather="sunny"
	check(t.city.plan(t).venues[bh].capacity==6,"sunny bathhouse capacity stays six")
	# A home bathhouse has no walkable option for north residents: seats are
	# not borrowed across a zone boundary.
	start()
	boost()
	t.staff.auto_feed=true
	build_now("kitchen")
	build_now("well")
	build_now("mill")
	found_town()
	var apt:=finish_site("apartments",B.make("apartments",B.NORTH,Vector2i(31,103)))
	check(apt!="","north apartment built")
	var home_bath:=finish_site("bathhouse",B.make("bathhouse",B.HOME,Vector2i(25,-17)))
	check(home_bath!="","home bathhouse built")
	var p:=t.city.plan(t)
	check(p.homes.has(apt) and p.homes[apt].people.size()==4,"north apartment houses all four")
	check(p.venues[home_bath].capacity==6,"home bathhouse has six seats")
	check(p.venues[home_bath].people.is_empty(),"north residents cannot borrow home bathhouse seats")
	check(p.destinations.is_empty(),"no one walks across zones for the bath")
	good(t.move(home_bath,B.make("bathhouse",B.NORTH,Vector2i(42,103))),"move bathhouse into the residents' zone")
	p=t.city.plan(t)
	check(p.venues[home_bath].people.size()==4 and p.covered==4,"same-zone north bathhouse serves all four north residents")

func bathhouse_no_vacancy() -> void:
	ready_town()
	t.layout.set_piece("dorm",t.layout.candidate("dorm"))
	t.built.dorm=1
	t.modules.beds=4
	for who in ["yuuka_pajama","noa_pajama","momoi_maid"]:
		sim.ensure_student_resident(who)
		t.staff.enroll(who)
	check(t.staff.roster.size()==7,"seven residents enrolled")
	var bh:=finish_site("bathhouse",B.make("bathhouse",B.HOME,Vector2i(25,-17)))
	var p:=t.city.plan(t)
	check(p.venues[bh].capacity==6 and p.venues[bh].people.size()==6,"six of seven residents get a seat")
	check(p.destinations.size()==6 and p.covered==6,"the seventh resident has no seat")
	var left:=0
	for who in t.staff.roster:
		if not p.destinations.has(who):left+=1
	check(left==1,"exactly one resident is left out")

func bathhouse_seat_without_attendance() -> void:
	ready_town()
	var bh:=finish_site("bathhouse",B.make("bathhouse",B.HOME,Vector2i(25,-17)))
	finish_site("apartments",B.make("apartments",B.HOME,Vector2i(35,-17)))
	jump(19)
	# The 18:00 finish may clear a stop order, so stop this resident after it.
	var absent:String=t.staff.roster[1]
	t.staff.pupils[absent].stop=true
	var p:=t.city.plan(t)
	check(p.venues[bh].people.size()==4,"a stopped resident may reserve a seat in the plan")
	var person=t.resident(absent)
	person.mood=50
	person.stress=40
	jump(20)
	check(person.mood==50 and person.stress==40,"a seat without actual attendance gives no bathhouse effect")
	check(t.city.visits.get(absent,{}).get("kind","")=="bathhouse" and t.city.visits[absent].attend==false,"the visit is recorded as not attended")
	check(t.resident(t.staff.roster[0]).mood!=50,"the attending neighbour still gets the visit")
	check(t.city.visits.size()==4,"the plan still lists all four seats")

func bathhouse_late_completion() -> void:
	ready_town()
	var res:=t.build("bathhouse",B.make("bathhouse",B.HOME,Vector2i(25,-17)))
	good(res,"order bathhouse before 20:00")
	var bh:String=res.target
	finish_site("apartments",B.make("apartments",B.HOME,Vector2i(35,-17)))
	jump(20)
	check(t.city.evening_day==t.day and t.city.visits.is_empty(),"no bathhouse visit exists at 20:00 without a finished venue")
	t.projects[bh].remaining=0
	good(t.complete_project(bh),"bathhouse completed after 20:00")
	check(t.active(bh) and t.has_service(B.HOME,"bathhouse"),"completed bathhouse is active")
	check(t.city.visits.is_empty(),"finishing after 20:00 does not invent attendance")
	var p:=t.city.plan(t)
	check(p.venues.has(bh) and p.venues[bh].people.size()==4,"the new plan sees the finished bathhouse")
	t.city.evening(t)
	check(t.city.visits.is_empty(),"the same-day evening never reruns after 20:00")
	jump(22)
	check(t.city.last.get("guests",0)==0,"that night records zero actual guests")
	check(t.city.last.get("issue","").contains("20:00"),"the night report names the missed 20:00 visit")

func legacy_and_repeat_load() -> void:
	start()
	for name in ["campus","club","lesson","machine","market","shore"]:
		check(sim.load_from_file("res://assets/campaign/%s.town"%name),"sample save loads: "+name)
		t=sim.township
		check(Town.valid(t.save()),"sample save stays valid: "+name)
		check(not t.has_service(B.HOME,"infirmary") and not t.has_service(B.NORTH,"bathhouse"),"no phantom health service in old save: "+name)
	ready_town()
	var bath:=finish_site("bathhouse",B.make("bathhouse",B.HOME,Vector2i(25,-17)))
	var apt:=finish_site("apartments",B.make("apartments",B.HOME,Vector2i(35,-17)))
	var inf:=finish_site("infirmary",B.make("infirmary",B.HOME,Vector2i(30,-9)))
	check(bath!="" and apt!="" and inf!="","both health sites and homes built for the archive")
	jump(20)
	check(t.city.visits.size()==4,"evening visit before saving")
	var snap:=t.save()
	check(Town.valid(snap),"V4 save valid with both health sites")
	save_load()
	check(t.has_service(B.HOME,"infirmary") and t.has_service(B.HOME,"bathhouse"),"both services survive a load")
	check(t.layout.pieces[bath].kind=="bathhouse" and t.active(bath),"bathhouse persists")
	var plan:=t.city.plan(t)
	check(plan.venues[bath].capacity==6 and plan.venues[bath].people.size()==4,"venue and seats restored after load")
	var mood:int=t.resident(t.staff.roster[0]).mood
	save_load()
	check(t.has_service(B.HOME,"infirmary") and t.city.visits.size()==4,"second load is stable")
	t.city.evening(t)
	check(t.resident(t.staff.roster[0]).mood==mood,"no duplicate visit effect after a repeated load")
	check(Town.valid(t.save()),"state remains valid after repeated load")

func text_all() -> String:
	if not is_instance_valid(desk.body):return ""
	var out:=PackedStringArray()
	for node:Node in desk.body.find_children("*","",true,false):
		if node is Label or node is Button:out.append(node.text)
	return "\n".join(out)

func buttons_with(caption:String) -> Array:
	var found:=[]
	for scope in [desk.body,desk.buttons]:
		if not is_instance_valid(scope):continue
		for node:Node in scope.find_children("*","Button",true,false):
			if node.text==caption or node.text.begins_with(caption):found.append(node)
	return found

func ui_catalogue_and_copy() -> void:
	if is_instance_valid(sim):sim.free()
	sim=Sim.new()
	root.add_child(sim)
	sim.begin_four_seasons(9351,"康养图纸测试")
	t=sim.township
	t.book.unread.clear()
	t.book.current.clear()
	t.flags.term_hide=true
	w=World.new()
	root.add_child(w)
	w.setup(sim,null)
	shell=Host.new()
	root.add_child(shell)
	shell.audio_manager.auto_load_settings=false
	shell.add_child(shell.audio_manager)
	desk=SeasonDesk.new()
	shell.add_child(desk)
	desk.setup(sim,w)
	desk.speed=0.
	desk.notices.hide()
	root.size=Vector2i(1280,800)
	boost()
	t.staff.auto_feed=true
	build_now("kitchen")
	build_now("well")
	build_now("mill")
	found_town()
	for kind in C.BLOCKS:
		desk.visit_ui("city",{"tab":1,"kind":kind})
		for i in 3:await process_frame
		var bounds:=Rect2(Vector2.ZERO,desk.root.size).grow(2.)
		check(desk.shade.visible and is_instance_valid(desk.modal_panel),"catalogue page opens for "+kind)
		if not is_instance_valid(desk.modal_panel):continue
		check(bounds.encloses(desk.modal_panel.get_global_rect()),"catalogue sheet fits the window for "+kind)
		check(desk.body.size.x<=desk.scroll_area.size.x+1.,"catalogue has no horizontal clipping for "+kind)
		check(desk.body.size.y<=desk.scroll_area.size.y+1.,"catalogue fits without scrolling for "+kind)
		check(desk.scroll_area.scroll_vertical==0,"catalogue opens at the top for "+kind)
		var spec:Dictionary=C.BLOCKS[kind]
		var selected:Array=[]
		for b in desk.body.find_children("*","Button",true,false):
			if b.text==spec.name and b.custom_minimum_size.x>=200:selected.append(b)
		check(selected.size()==1,"one chosen drawing button for "+kind)
		if selected.size()==1:
			check(desk.scroll_area.get_global_rect().encloses(selected[0].get_global_rect()),"chosen drawing visible for "+kind)
		var cost_label:=""
		for l in desk.body.find_children("*","Label",true,false):
			if l.text==C.pretty(C.cost(spec))+"　·　%d 人班"%spec.work:cost_label=l.text
		check(cost_label!="","chosen price is printed for "+kind)
		for l in desk.body.find_children("*","Label",true,false):
			if l.text==cost_label:check(desk.scroll_area.get_global_rect().encloses(l.get_global_rect()),"price visible with chosen drawing for "+kind)
		var place:Array=buttons_with("选址建造")
		check(place.size()==1,"place button exists for "+kind)
		if place.size()==1:
			check(not place[0].disabled,"place button enabled in a ready town for "+kind)
			check(bounds.encloses(place[0].get_global_rect()),"place button visible in the same window for "+kind)
	desk.visit_ui("city",{"tab":1,"kind":"infirmary"})
	for i in 3:await process_frame
	var inf_copy:=text_all()
	check(inf_copy.contains("同区生效，降低缺觉致病概率并减半静养天数。"),"infirmary effect comes from the ui_22 fallback")
	check(inf_copy.contains("被动照护设施，无座位，同区建多座不重复叠加。"),"infirmary hint explains passive no-seat stacking")
	desk.visit_ui("city",{"tab":1,"kind":"bathhouse"})
	for i in 3:await process_frame
	var bath_copy:=text_all()
	check(bath_copy.contains("6座，20:00实际到访可减压并抬升当晚睡眠档。"),"bathhouse effect names actual 20:00 attendance")
	check(bath_copy.contains("室内带暖灯，须同区步行可达且实际到访才生效。"),"bathhouse hint separates coverage from attendance")
	check(desk.works_pages.city.effect("infirmary")=="同区生效，降低缺觉致病概率并减半静养天数。","effect() uses CityText fallback for infirmary")
	check(desk.works_pages.city.effect("bathhouse")=="6座，20:00实际到访可减压并抬升当晚睡眠档。","effect() uses CityText fallback for bathhouse")
	check(buttons_with("住宅").size()==1 and buttons_with("休闲").size()==1 and buttons_with("照护").size()==1 and buttons_with("绿化").size()==1,"four groups expose the nine drawings")
	var inf_id:=finish_site("infirmary",B.make("infirmary",B.HOME,Vector2i(35,-17)))
	var bath_id:=finish_site("bathhouse",B.make("bathhouse",B.HOME,Vector2i(25,-17)))
	desk.visit_ui("property",{"id":inf_id})
	for i in 3:await process_frame
	check(text_all().contains("设施管理"),"passive infirmary property links to facility management")
	check(text_all().contains("同区生效"),"infirmary property describes its introduction")
	desk.visit_ui("property",{"id":bath_id})
	for i in 3:await process_frame
	check(text_all().contains("查看服务"),"seated bathhouse property links to its service")
	check(text_all().contains("20:00实际到访"),"bathhouse property describes actual attendance")
	if is_instance_valid(shell):
		shell.audio_manager.stop_all_and_release()
		shell.free()
	if is_instance_valid(w):w.free()
	if is_instance_valid(sim):sim.free()
	await process_frame

func run() -> void:
	SLOT="user://qa_health_blocks.json"
	blueprints_and_models()
	prerequisites_and_rights()
	infirmary_service_states()
	bathhouse_actual_visit()
	bathhouse_weather_and_zones()
	bathhouse_no_vacancy()
	bathhouse_seat_without_attendance()
	bathhouse_late_completion()
	legacy_and_repeat_load()
	await ui_catalogue_and_copy()
	if is_instance_valid(sim):sim.free()
	for ext in ["",".previous",".writing"]:
		if FileAccess.file_exists(SLOT+ext):DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT+ext))
	print("PASS" if errors==0 else "FAIL"," health blocks ",tests-errors,"/",tests)
	quit(int(errors>0))
