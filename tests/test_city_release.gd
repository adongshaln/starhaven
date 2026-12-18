extends "res://tests/test_city.gd"

## No balance grants or instant projects. Continue the six-day opening route.
const Text=preload("res://scripts/settlement/ui/CityText.gd")
const Book=preload("res://scripts/settlement/ui/PreviewBook.gd")
const Terms=preload("res://scripts/settlement/Terms.gd")
const Fork=preload("res://scripts/settlement/Outlook.gd")

func release_data() -> void:
	check(Text.available("zone.panel_title") and Text.available("block.bakery_effect"),"city catalog")
	check(Text.get_text("zone.preview_happy",{"value":"+9"}).contains("+9"),"parameter")
	check(Text.get_text("zone.preview_happy",{},"safe")=="safe" and Text.get_text("unknown",{},"safe")=="safe","missing key or parameter")
	var atlas:Book=load(Book.PATH)
	for key in C.BLOCKS:
		check(atlas.frames.has(key) and Image.new().load_png_from_buffer(atlas.frames[key])==OK,"preview "+key)
	var face_count:=0
	for key:String in atlas.frames:
		if key.begins_with("student/"):face_count+=1
	check(face_count==281,"portrait count")

func first_street() -> void:
	from_camp()
	check(t.day==6 and t.points==424 and t.staff_limit()==6,"unchanged first six days")
	jump(6)
	assign(0,"wood",0)
	assign(1,"wood",0)
	assign(2,"stone",0)
	good(Hands.play(t,t.farm.members("garden"),"harvest"))
	good(t.cook("wheat"))
	jump(12)
	var north:=t.city.zone_snapshot(t,"north")
	var south:=t.city.zone_snapshot(t,"home")
	var cake:=t.city.candidate(t,"bakery")
	var flower:=t.city.candidate(t,"flower_shop","north")
	var projected:=t.city.zone_preview(t,"north",{"":flower})
	var saved:=t.save()
	var x:=t.build("bakery",cake)
	var y:=t.build("flower_shop",flower)
	good(x,"earned bakery")
	good(y,"earned flower shop")
	if not x.ok or not y.ok:return
	check(t.points==24 and t.items.wood==saved.items.wood-11 and t.items.stone==saved.items.stone-5,"materials & currency")
	check(t.city.zone_snapshot(t,"north")==north and t.city.zone_snapshot(t,"home")==south,"work in progress")
	assign(0,"construct",1,{"target":x.target})
	assign(1,"construct",1,{"target":x.target})
	assign(3,"construct",1,{"target":y.target})
	jump(18)
	var actual:=t.city.zone_snapshot(t,"north")
	for key in ["happiness","comfort","greenery_power","archetype"]:check(projected[key]==actual[key],"preview matches "+key)
	check(t.active(x.target) and t.active(y.target) and t.city.plan(t).seats==8,"real construction completed")
	check(t.city.zone_snapshot(t,"home").happiness==south.happiness+9,"bakery coverage")
	good(t.remove(y.target))
	check(t.city.zone_snapshot(t,"north")==north,"packed building no longer contributes")
	good(t.move(y.target,flower))
	check(t.city.zone_snapshot(t,"north")==actual,"restored building contributes once")
	print("Day 7 · real projects ",t.points," points after placing stored flower shop, ",t.city.plan(t).seats," seats")
	for bell in [19.98,20.,21.98,22.,5.98,6.]:
		jump(bell)
		var before:=t.save()
		var copy:=Fork.fork(t)
		check(copy.township.city.zone_snapshot(copy.township,"north")==actual,"forecast copy agrees")
		copy.free()
		check(t.save()==before,"forecast is read-only")
		var state:=t.city.save()
		save_load()
		check(t.city.save()==state and t.city.zone_snapshot(t,"north")==actual and t.staff_limit()==6,"bell roundtrip "+str(bell))
	check(t.city.last.day==7 and t.city.last.guests==4,"four evening visits")
	for c in Terms.LIST:
		check(sim.load_from_file(Terms.file(c)),"legacy sample "+c)
		t=sim.township
		var snapshot:=t.save()
		for zone in ["home","north"]:t.city.zone_snapshot(t,zone)
		check(Town.valid(t.save()) and t.save()==snapshot,"old save unchanged "+c)

func run():
	SLOT="user://qa_city_release.json"
	release_data()
	first_street()
	sim.free()
	for ext in ["",".previous",".writing"]:
		if FileAccess.file_exists(SLOT+ext):DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT+ext))
	print("PASS" if not errors else "FAIL"," city_release ",tests-errors,"/",tests)
	quit(errors)
