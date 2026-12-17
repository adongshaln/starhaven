extends "res://tests/test_campaign.gd"

## Every proposed edit uses the same masks as the navigation mesh. The
## independent BFS below also catches regressions in the compact scanline flood.
func _ordinary_bfs(map):
	var visited:={map.root_cell:true}
	var open:=[map.root_cell]
	while not open.is_empty():
		var p:Vector2i=open.pop_back()
		for dir in B.DIR:
			var n:Vector2i=p+dir
			if n in visited or not map.region.has_point(n) or map.walk[map.loc(n)]==1:continue
			visited[n]=true
			open.append(n)
	var mismatch:=0
	for y in range(map.region.position.y,map.region.end.y):
		for x in range(map.region.position.x,map.region.end.x):
			var pos:=Vector2i(x,y)
			if map.reachable(pos)!=visited.has(pos):mismatch+=1
	check(mismatch==0,"flood disagrees on %d cells"%mismatch)

func connectivity():
	start()
	boost()
	var b=t.layout
	_ordinary_bfs(b.access("home"))
	check(b.access("home").reachable(Vector2i(39,2)),"east accessible")
	var edge:=B.make("fence","home",B.ARRIVAL)
	bad(t.decorate(edge),"reserved step")
	var road:=B.make("tile","home",Vector2i(2,4))
	good(t.decorate(road))
	bad(t.decorate(road),"no duplicate road")
	# Enclose a facility at a distance, leaving the door itself completely free.
	var target:=B.make("fire","home",Vector2i(27,8))
	good(t.move("kitchen",target))
	var d:Vector2i=B.doors(target)[0]
	for offset in [Vector2i.LEFT,Vector2i.RIGHT]:good(t.decorate(B.make("fence","home",d+offset)))
	var q:=t.preview("",B.make("fence","home",d+Vector2i.DOWN))
	check(not q.ok and q.network.get("blocked","")=="kitchen","door is open but road closes")
	good(t.remove("bridge"))
	var grid=b.access("home")
	check(grid.jetty!=grid.NO_BOAT and grid.reachable(Vector2i(42,2)),"ferry after removing bridge")
	var row:int=grid.jetty
	good(t.decorate(B.make("fence","home",Vector2i(16,row))))
	check(b.access("home").jetty!=row,"ferry follows open bank")
	_ordinary_bfs(b.access("home"))
	var link:=B.recommended("bridge")
	link.y=-11
	bad(t.move("bridge",link),"lumber blocks the west end")
	link.y=2
	good(t.move("bridge",link))
	check(b.access("home").jetty==grid.NO_BOAT and b.access("home").reachable(Vector2i(20,4)),"bridge replaces ferry")
	save_load()
	check(t.layout.pieces.bridge.y==2,"bridge move persisted")
	_ordinary_bfs(t.layout.access("home"))
	start()
	unlock()
	var p:=B.make("bench","north",Vector2i(18,114))
	good(t.decorate(p))
	bad(t.decorate(B.make("tree","north",Vector2i(0,119))),"north gate")
	var oven:=B.make("oven","north",Vector2i(39,103))
	good(t.layout.can_place("oven",oven))
	t.layout.set_piece("oven",oven)
	var gate:Vector2i=B.doors(oven)[0]
	for offset in [Vector2i.RIGHT,Vector2i.LEFT]:good(t.decorate(B.make("fence","north",gate+offset)))
	bad(t.decorate(B.make("fence","north",gate+Vector2i.DOWN)),"north path cannot be cut")
	_ordinary_bfs(t.layout.access("north"))
	for i in 4:
		var data:=B.make("hall","home",Vector2i(25,7),i)
		check(B.apron(data).size()==8,"hall reserves 4 × 2")
		for point in B.apron(data):check(not B.bounds(data).has_point(point),"rotating apron never enters hall")
		data.kind="smeltery"
		check(B.apron(data).size()==6,"foundry reserves 3 × 2")

func ground_memory():
	start()
	unlock()
	var home:Dictionary=t.layout.pieces.plot3.duplicate()
	var north:Dictionary=t.layout.pieces.n0_0.duplicate()
	bad(t.move("plot3",B.make("soil","north",Vector2i(-79,54))),"full production parcel")
	bad(t.move("n0_0",B.make("soil","home",Vector2i(25,9))),"full home")
	t.farm.plots.plot3.fertility=0
	t.farm.plots.plot3.last="grain"
	good(t.remove("plot3"))
	good(t.move("n0_0",home))
	check(t.farm.plots.n0_0.fertility==0 and t.farm.plots.n0_0.group=="garden" and t.farm.plots.n0_0.index==3,"same land, different frame")
	good(t.move("plot3",north))
	check(t.farm.plots.plot3.fertility==2 and t.farm.plots.plot3.group=="n0" and t.farm.plots.plot3.index==0,"swap preserves land")
	save_load()
	good(t.remove("n0_0",false))
	var shifted:=home.duplicate()
	shifted.y-=1
	var put:=t.decorate(shifted)
	good(put)
	if put.ok:
		check(t.farm.plots[put.target].fertility==0,"one cell nudge cannot restore fertilizer")
		check(t.farm.plots[put.target].last=="grain","most of the soil still has its previous family")
		good(t.move(put.target,home))
		check(t.farm.plots[put.target].fertility==0,"moving an unworked frame cannot overwrite land")
	good(t.remove("plot3"))
	bad(t.move("plot3",B.make("soil","north",Vector2i(-76,83))),"bed across parcel boundary")
	var tilled:=B.make("soil","north",Vector2i(-104,57),1)
	good(t.move("plot3",tilled))
	var mask=t.layout.access("north")
	check(mask.reachable(Vector2i(-102,57)) and not mask.reachable(Vector2i(-102,59)),"rotated bed has rotated walkway")
	start()
	boost()
	build_now("kitchen")
	var orig:Dictionary=t.layout.pieces.well.duplicate()
	var alt:=B.make("well","home",Vector2i(27,6))
	good(t.build("well",alt))
	var reserved:=B.make("bench","home",Vector2i(orig.x,orig.y))
	bad(t.decorate(reserved),"old foundation reserved for undo")
	save_load()
	good(t.cancel_project("well"))
	check(t.layout.pieces.well==orig,"refund restores old source")
	check(t.points==99970 and t.items.wood==500,"refund is exact")

func full_survey():
	start()
	unlock()
	for i in range(1,24):
		t.points=100000
		for item in ["wood","stone"]:t.items[item]=500
		lot_now(i)
	var b:=t.layout
	check(b.clearings.size()==24 and t.farm.plots.size()==393,"all parcels active")
	_ordinary_bfs(b.access("north"))
	var count:=0
	var started:=Time.get_ticks_usec()
	for i in 24:
		var id:=B.field_id(i,i%16)
		if t.preview(id,b.pieces[id]).ok:count+=1
	var average:=(Time.get_ticks_usec()-started)/24000.
	print("CHECK 384 beds + 9, survey mean ",snappedf(average,.001)," ms for 24 checks")
	check(count==24,"full land accessible")
	var old_version:=b.revision
	for i in range(23,-1,-1):
		var id:=B.field_id(i,15)
		check(t.preview(id,b.pieces[id]).version==old_version,"preview is pure")

func editing():
	start()
	unlock()
	var swap:=t.Edit.swap(t.layout,"plot4","n0_6")
	var preview:=t.plan_edit(swap)
	good(preview)
	check(t.layout.pieces.plot4.zone=="home" and preview.board.pieces.plot4.zone=="north","read-only staging")
	t.farm.plots.plot4.fertility=1
	good(t.renovate(swap))
	check(t.farm.plots.plot4.index==6 and t.farm.plots.n0_6.index==4,"interzone two-way swap")
	check(t.farm.plots.n0_6.fertility==1,"swap uses physical soil")
	var price:=t.points
	var old_ground:=t.layout.save()
	var fail_plan=t.Edit.swap(t.layout,"plot0","n0_8")
	bad(t.renovate(fail_plan),"cannot accidentally clear a growing bed")
	check(t.layout.save()==old_ground and t.points==price,"all records unchanged")
	var plate:=B.make("tile","home",Vector2i(-10,7))
	var duplicates:=[plate,plate.duplicate()]
	bad(t.renovate({},["plot5"],duplicates),"duplicate tiles")
	check(t.layout.save()==old_ground and t.points==price,"rollback includes stored frames")
	var use:=[B.make("tile","home",Vector2i(-8,4)),B.make("tile","home",Vector2i(-7,4))]
	var batch:=t.plan_edit({},["plot5","altar"],use)
	good(batch)
	if batch.ok:check(batch.skipped==1 and batch.stored.size()==1 and batch.area==7.5,"altar excluded")
	good(t.remove("plot5"))
	bad(t.renovate({},["plot5","altar"],use),"review stale selection at commit")
	good(t.move("plot5",old_ground.pieces.plot5))
	good(t.renovate({},["plot5","altar"],use))
	check(t.points==price-2 and not "plot5" in t.farm.plots and t.layout.pieces.has("altar"),"paving and storage in one commit")
	var tile:=t.layout.item_at(B.HOME,Vector2i(-8,4))
	good(t.renovate({},[tile]))
	var reuse:=t.renovate({},[],[use.front()])
	good(reuse)
	if reuse.ok:check(t.points==price-2 and reuse.reused==1 and t.layout.item_at(B.HOME,Vector2i(-8,4))==tile,"use stock first")
	var door:=B.doors(t.layout.pieces.kitchen)[0]
	var wall:=[B.make("fence","home",door),B.make("fence","home",Vector2i(35,14))]
	bad(t.renovate({},[],wall),"batch preserves service clearance")
	check(t.layout.item_at(B.HOME,Vector2i(35,14))=="","no partial placement")
	t.points=0
	bad(t.renovate({},["plot3"],[B.make("lantern","home",Vector2i(-20,4))]),"no money")
	check("plot3" in t.farm.plots,"no loss if staging is over budget")
	save_load()
	check(t.layout.pieces.plot4.zone=="north" and "plot5" in t.layout.stored and t.points==0,"batch survives load")

func run():
	SLOT="user://qa_survey_slot.json"
	connectivity()
	ground_memory()
	editing()
	full_survey()
	if is_instance_valid(sim):sim.free()
	for ext in ["",".previous",".writing"]:
		if FileAccess.file_exists(SLOT+ext):DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT+ext))
	print("PASS" if not errors else "FAIL"," survey ",tests-errors,"/",tests)
	quit(int(errors>0))
