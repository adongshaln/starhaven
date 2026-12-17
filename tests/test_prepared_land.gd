extends "res://tests/test_campaign.gd"

const Field=preload("res://scripts/settlement/Cropland.gd")
const Inventory=preload("res://scripts/settlement/SiteInventory.gd")

func ready_for_land():
	start()
	boost()
	build_now("kitchen")
	build_now("well")

func by_hand():
	start()
	bad(t.reclaim(0,0,false,true),"the well still matters")
	ready_for_land()
	var initial:=t.lot_cost()
	var direct:=t.lot_cost(true)
	check(direct=={"cost":180,"wood":2,"stone":4},"survey only price")
	check(initial.wood-direct.wood==Field.invoice(16,0).wood,"defer only the fence")
	bad(t.reclaim(6,0,false,true),"no road, no clearing")
	t.items.wood=direct.wood
	t.items.stone=direct.stone
	t.items.loam=0
	t.points=direct.cost
	bad(t.reclaim(0,0,true),"cannot afford early fences")
	good(t.reclaim(0,0,false,true))
	check(t.points==0 and t.items.wood==0 and t.items.stone==0 and t.farm.members("n0").is_empty(),"reserve once")
	var raw:=t.save()
	raw.projects["field:0"].prepare_only="yes"
	check(not Town.valid(raw),"invalid layout option")
	save_load()
	check(t.projects["field:0"].prepare_only,"choice after reload")
	good(t.cancel_project("field:0"))
	check(t.points==direct.cost and t.items.wood==2 and t.items.stone==4 and not t.layout.clearings,"full unstarted refund")
	good(t.reclaim(0,0,false,true))
	assign(0,"construct",0,{"target":"field:0"})
	jump(10)
	check(t.projects["field:0"].held==1 and not t.layout.clearings,"work actually started")
	save_load()
	jump(12)
	check(t.layout.clearings==[0] and t.farm.members("n0",true).is_empty() and t.items.loam==6,"no ghost field, one bag")
	check(not t.layout.pieces.has("n0_0") and "n0" not in t.farm.groups(),"no preregistration")
	check(t.lot_issue(6)=="" and t.lot_cost().cost==300,"counts for road and next price")
	save_load()
	var where:=Field.draft("north",Field.north_origin(0,0),4,4,0)
	var quote:=t.preview("",where)
	check(quote.survey_ok and quote.price=={"wood":4} and not quote.ok,"ready to draw")
	assign(1,"wood",1)
	jump(18)
	var stock:int=t.items.wood
	var made:=t.decorate(where)
	good(made,"use own fences")
	if not made.ok:return
	check(t.items.wood==stock-4 and t.farm.members("n0").size()==16 and t.items.loam==6,"all 16 registered, no fill")
	check(made.targets.front().begins_with("prop"),"manually registered IDs")
	save_load()
	check(t.farm.members("n0").size()==16,"new area persists")
	good(Hands.play(t,t.farm.members("n0").slice(0,2),"sow","wheat"))
	good(Hands.play(t,t.farm.members("n0").slice(0,2),"water"))
	jump(6)
	jump(6)
	check(t.farm.ready_count("n0")==2,"normally planted and harvested after prewater")

func accounting():
	ready_for_land()
	good(t.reclaim(1,1,false,true))
	var wood:int=t.items.wood
	t.projects["field:1"].remaining=0
	good(t.complete_project("field:1"))
	check(t.items.wood==wood+8 and t.farm.members("n1").is_empty(),"birch salvage without auto-filled fields")
	good(t.expand("canal","n1"))
	t.projects["canal:n1"].remaining=0
	good(t.complete_project("canal:n1"))
	check(t.farm.beds(t,"n1"),"install canal before drawing beds")
	good(t.reclaim(7,0,true))
	t.projects["field:7"].remaining=0
	good(t.complete_project("field:7"))
	check(t.farm.members("n7").size()==16 and t.farm.members("n1").is_empty(),"independent downstream layout")
	ready_for_land()
	good(t.reclaim(0))
	var data:=t.save()
	data.projects["field:0"].erase("dense")
	data.projects["field:0"].erase("prepare_only")
	check(Town.valid(data),"legacy project accepted")
	t.restore(sim,data)
	t.projects["field:0"].remaining=0
	good(t.complete_project("field:0"))
	check(t.farm.members("n0").size()==16 and B.bounds(t.layout.pieces.n0_0).position==B.field_loc(0,0),"legacy design still spaced")

func team():
	ready_for_land()
	lot_now()
	good(t.reclaim(3,0,true,true))
	const ID="field:3"
	var school:=t.staff
	var blank:=school.construction_plan(t,ID)
	check(blank.open==2 and blank.pending==0 and blank.eta<0,"two unfilled shifts")
	var props:={"target":ID}
	assign(0,"construct",0,props)
	var p:=school.construction_plan(t,ID)
	check(p.open==1 and p.active==0 and p.pending==1,"one seat left")
	var present:=school.entry(school.roster[0],t.day,0)
	check(school.construction_plan(t,ID,present)==p,"editing the same entry")
	var worker:String=school.roster[1]
	var candidate:={"who":worker,"day":t.day,"half":0,"target":ID,"job":"construct"}
	var quoted:=school.construction_plan(t,ID,candidate)
	check(quoted.open==0 and quoted.eta==school.time_slot(t.day,0) and quoted.surplus==0,"both before noon")
	check(school.construction_plan(t,ID)==p and school.orders.size()==1,"preview is read only")
	check(school.construction_plan(t,ID,{"who":present.who,"day":t.day,"half":0,"job":"rest"}).open==2,"rest instead")
	assign(1,"construct",1,props,t.day+1)
	var later:=school.construction_plan(t,ID)
	check(later.open==0 and later.eta==school.time_slot(t.day+1,1) and school.construction_status(t,later).contains("明天 18:00"),"next-day handover")
	check(school.suggest(t,t.day,"garden","works","wheat").filter(func(o):return o.job=="construct").is_empty(),"quick plan skips filled jobs")
	var first:=school.construction_plan(t,ID,candidate)
	check(first.eta==school.time_slot(t.day,0) and first.surplus==1,"earliest completion and extra reservation")
	assign(1,"rest",1,{},t.day+1)
	check(school.construction_plan(t,ID).open==1,"cancelled shift reopens seat")
	assign(1,"construct",0,props)
	check(school.construction_plan(t,ID)==quoted,"confirmed reservation matches preview")
	jump(9)
	p=school.construction_plan(t,ID)
	check(p.active==2 and p.pending==0 and p.surplus==0 and p.eta==quoted.eta,"active work not counted twice")
	save_load()
	check(t.staff.construction_plan(t,ID)==p,"active work after reload")
	jump(12)
	check(t.staff.construction_plan(t,ID).is_empty() and 3 in t.layout.clearings,"both pupils finished")
	good(t.reclaim(4,0,true,true))
	assign(1,"construct",1,{"target":"field:4"})
	assign(0,"construct",0,{"target":"field:4"},t.day+1)
	jump(15)
	p=t.staff.construction_plan(t,"field:4")
	check(p.active==1 and p.pending==1 and p.open==0 and p.eta==t.staff.time_slot(t.day+1,0),"one working and one booked")
	jump(18)
	check(t.staff.construction_plan(t,"field:4").pending==1 and t.projects["field:4"].remaining==1,"half done")
	jump(6)
	jump(12)
	check(4 in t.layout.clearings,"next team finished")

func run():
	SLOT="user://qa_blank_lot.json"
	by_hand()
	accounting()
	team()
	if is_instance_valid(sim):sim.free()
	for ext in ["",".previous",".writing"]:
		if FileAccess.file_exists(SLOT+ext):DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT+ext))
	print("PASS" if not errors else "FAIL"," prepared land ",tests-errors,"/",tests)
	quit(int(errors>0))
