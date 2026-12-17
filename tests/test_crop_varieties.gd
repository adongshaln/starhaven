extends "res://tests/test_campaign.gd"

const T=preload("res://scripts/settlement/Trellis.gd")
const Art=preload("res://scripts/settlement/view/SeasonModels.gd")
const NEW:=["potato","bok_choy","snap_pea","strawberry","blueberry","cucumber","sunflower","table_grape","buckwheat","beet","winter_leek","snow_melon"]

func seed_catalog():
	start()
	var expected:=[5,7,9,6]
	var dates:=[8,22,36,43]
	for season in 4:
		t.day=56+dates[season]
		var available:=0
		for crop:String in C.CROPS:
			if t.farm.seed_issue(t,crop,"garden")=="":available+=1
		check(available>=expected[season],"each season has several real planting options")
	t.day=1
	check(t.farm.seed_issue(t,"potato","garden")!="","starter progression unchanged")
	t.day=46
	check(t.farm.seed_issue(t,"blueberry","garden")!="","out of season blocked")
	check(t.farm.seed_issue(t,"blueberry","glass")=="","greenhouse allows ordinary out-of-season crops")
	check(t.farm.seed_issue(t,"table_grape","glass")!="","trellis outside only")
	check(t.farm.seed_issue(t,"table_grape","coast")!="","trellis does not bypass island pathing")
	for crop:String in NEW:
		var models:=Art.new()
		for key:String in [crop,crop+"_young","shoot_"+crop,"sample_"+crop,C.packaged(crop)]:
			check(ResourceLoader.exists(models.asset_path(key)),"model registered: "+key)
		var spec:Dictionary=C.CROPS[crop]
		if spec.get("trellis",false):
			check(spec.machine==0 and spec.price>=38,"trellis premium and hand work")
	var planter:Dictionary=t.farm.plots.plot3.duplicate()
	planter.fertility=2
	planter.group="garden"
	var original:int=t.farm.planting(t,planter,"potato").quality
	planter.group="n8"
	check(t.farm.planting(t,planter,"potato").quality==original+1,"potatoes prefer sunny terraces")
	check(C.CROPS.buckwheat.machine==2 and C.CROPS.winter_leek.machine==2,"machine-compatible alternatives")

func mature_once(id:String) -> void:
	var p:Dictionary=t.farm.plots[id]
	p.age=p.days
	p.ready=true

func blueberry_cycle():
	start()
	t.day=20
	t.points=1000
	good(t.farm.apply_job(t,"plot3","sow","blueberry"))
	mature_once("plot3")
	good(t.farm.apply_job(t,"plot3","harvest",""),"first berry harvest")
	check(t.farm.plots.plot3.crop=="blueberry" and t.farm.plots.plot3.second and t.farm.plots.plot3.days==2,"blueberry regrows in season")
	var backup:=t.farm.save()
	t.farm.restore(JSON.parse_string(JSON.stringify(backup)))
	check(t.farm.plots.plot3.second and t.farm.quantity("blueberry")==3,"regrowth and stock survive serialized restore")
	mature_once("plot3")
	good(t.farm.apply_job(t,"plot3","harvest",""),"second berry harvest")
	check(t.farm.plots.plot3.crop=="" and t.farm.quantity("blueberry")==6,"ends after two harvests")
	t.day=40
	good(t.farm.apply_job(t,"plot3","sow","blueberry"))
	t.day=43
	mature_once("plot3")
	good(t.farm.apply_job(t,"plot3","harvest",""))
	check(t.farm.plots.plot3.crop=="","late outdoor crop can finish but not regrow out of season")

func trellis_paths():
	start()
	t.day=12
	t.points=1000
	check(T.can_sow(t.layout,t.farm.plots,"plot3"),"initial trellis leaves a route")
	good(t.farm.apply_job(t,"plot3","sow","snap_pea"))
	var blocked:=T.cells(t.layout,t.farm.plots,B.HOME)
	var access:=T.walk(t.layout,B.HOME,blocked)
	check(blocked.size()==3,"a planted frame takes three half-metre cells")
	for cell:Vector2i in blocked:check(not access.reachable(cell),"navigation cannot cross frame")
	check(access._bed_reached(access.walk,access.sieves.plot3),"at least one side remains reachable")
	var stand:=T.build(root,blocked)
	check(stand.get_child_count()==3,"physics bodies for the same occupied cells")
	for body in stand.get_children():
		check(body is StaticBody3D and body.collision_layer==1 and body.get_child(0) is CollisionShape3D,"solid frame")
	stand.free()
	mature_once("plot3")
	good(t.farm.apply_job(t,"plot3","harvest",""))
	check(T.cells(t.layout,t.farm.plots,B.HOME)==blocked,"frames stay while the crop regrows")
	mature_once("plot3")
	good(t.farm.apply_job(t,"plot3","harvest",""))
	check(T.cells(t.layout,t.farm.plots,B.HOME).is_empty(),"finished crop frees the walking route")

func run():
	seed_catalog()
	blueberry_cycle()
	trellis_paths()
	sim.free()
	print("PASS" if not errors else "FAIL"," crop varieties ",tests-errors,"/",tests)
	quit(int(errors>0))
