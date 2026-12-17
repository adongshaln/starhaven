extends "res://tests/test_campaign.gd"

const Reg=preload("res://scripts/settlement/SiteInventory.gd")
const Art=preload("res://scripts/settlement/view/SeasonModels.gd")

func audit(stored:bool):
	var shelf:Dictionary=t.layout.stored if stored else t.layout.pieces
	var book:=Reg.catalog(t,stored)
	var found:={}
	var models:=Art.new()
	for index in book.sections.size():
		var seen:=0
		for section in book.sections[index]:
			check(section.section==index and section in book.items.values(),"lookup is reversible")
			check(ResourceLoader.exists(models.asset_path(section.icon)),"real preview "+section.icon)
			for id in section.ids:
				var shape:Dictionary=shelf[id]
				check(id not in found and Reg.section(id,shape.kind)==index and section.zone==shape.zone,"one location per item "+id)
				check(ResourceLoader.exists(models.asset_path(Reg.picture(shape))),"model exists")
				found[id]=1
				seen+=1
		check(seen==book.counts[index],"object count for section "+str(index))
	check(found.size()==shelf.size(),"complete map")
	return book

func plaza():
	start()
	var before:=t.save()
	var book:Dictionary=audit(false)
	check(book.counts==[8,9,180,51,0],"starter inventory")
	var road:Array=book.sections[2][0].ids
	check(t.save()==before and road.size()==180,"inspection has no effects")
	var both:=road.slice(0,2)
	bad(Reg.restore_or_store(t,["altar"],false),"protected altar")
	bad(Reg.restore_or_store(t,[road[0],road[0]],false),"no duplicate")
	bad(Reg.restore_or_store(t,[road[1],"plot2"],false),"growing field blocks the request")
	check(t.save()==before,"no partial charge")
	var q:=Reg.plan(t,road,false)
	check(q.ok and is_equal_approx(q.meters,45.) and q.charge==0 and q.loam==0,"survey for 45 m2")
	good(Reg.restore_or_store(t,both,false))
	bad(Reg.restore_or_store(t,road,false,q),"old selection cannot pack again")
	good(Reg.restore_or_store(t,both,true))
	var old:=Reg.restore_or_store(t,road,false,q)
	check(old.get("changed",false) and t.layout.stored.is_empty(),"new confirmation after a site revision")
	good(Reg.restore_or_store(t,road,false))
	check(t.layout.pieces.altar==before.layout.pieces.altar and t.layout.stored.size()==180,"altar survives")
	save_load()
	book=audit(true)
	check(book.sections[2].size()==1 and book.counts[2]==180,"one stack of 180 tiles")
	good(Reg.restore_or_store(t,book.sections[2][0].ids,true))
	check(t.layout.pieces==before.layout.pieces and t.layout.stored.is_empty(),"exact restoration after save")

func overlap():
	start()
	boost()
	var tiles:Array=Reg.catalog(t,false).sections[2].front().ids
	var point:=B.bounds(t.layout.pieces[tiles[0]]).position
	good(Reg.restore_or_store(t,tiles,false))
	# A new, separate object at an old address blocks the entire batch.
	var fresh:=t.decorate(B.make("tile","home",point))
	good(fresh)
	var before:=t.save()
	bad(Reg.restore_or_store(t,tiles,true),"old address unavailable")
	check(t.save()==before,"leave all 180 items in the store")
	good(t.remove(fresh.target,false))
	good(Reg.restore_or_store(t,tiles,true))
	good(t.retrofit_fields("garden"))
	var active:=Reg.catalog(t,false)
	var beds:Dictionary=active.sections[1][0]
	check(beds.native==6 and beds.closed==3 and beds.empty.size()==6 and beds.growing.size()==3,"summary by material and crop")
	good(Reg.restore_or_store(t,beds.empty,false))
	var stored:=Reg.catalog(t,true)
	check(stored.sections[1][0].native==3 and stored.sections[1][0].closed==3,"stored earth stays distinct from a frame")
	var cap:=B.bounds(t.layout.stored.plot3)
	var cover:=t.decorate(B.make("tile","home",cap.position))
	good(cover)
	var order:=Reg.plan(t,beds.empty,true)
	check(order.ok and order.loam==6,"recheck fill on repaved bed")
	t.items.loam=5
	bad(Reg.restore_or_store(t,beds.empty,true),"no overdraft")
	check(t.items.loam==5 and t.layout.stored.size()==6,"no half-restored beds")
	t.items.loam=6
	good(Reg.restore_or_store(t,beds.empty,true))
	check(t.items.loam==0 and not t.layout.pieces.plot3.get("earth",false),"one new raised frame")
	save_load()
	audit(false)

func facilities():
	start()
	unlock()
	build_now("barn")
	build_now("smeltery")
	var q:=Reg.plan(t,["smeltery","barn"],false)
	good(q)
	good(Reg.restore_or_store(t,["smeltery","barn"],false,q))
	var stored:Dictionary=audit(true)
	check(stored.counts[0]==2,"facility crates")
	var restore:=Reg.plan(t,["smeltery","barn"],true)
	good(restore)
	var paid:=t.fee("barn",t.layout.stored.barn)+t.fee("smeltery",t.layout.stored.smeltery)
	check(restore.charge==paid and paid>0,"one quote uses actual investment")
	t.points=paid-1
	bad(Reg.restore_or_store(t,["smeltery","barn"],true,restore),"funds rechecked")
	t.points=paid
	var score:=t.score
	good(Reg.restore_or_store(t,["smeltery","barn"],true,restore))
	check(t.points==0 and t.score==score and t.active("barn") and t.active("smeltery"),"restore services without rewards")

func run():
	SLOT="user://qa_land_register.json"
	plaza()
	overlap()
	facilities()
	if is_instance_valid(sim):sim.free()
	for ext in ["",".previous",".writing"]:
		if FileAccess.file_exists(SLOT+ext):DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT+ext))
	print("PASS" if not errors else "FAIL"," site inventory ",tests-errors,"/",tests)
	quit(int(errors>0))
