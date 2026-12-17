extends "res://tests/test_campaign.gd"
const Walk=preload("res://scripts/settlement/view/WalkMesh.gd")
const Grid=preload("res://scripts/settlement/AccessGrid.gd")
const Terrace=preload("res://scripts/settlement/view/Terrace.gd")
const View=preload("res://scripts/settlement/view/TownView.gd")
var atlas:=Walk.new()
var cells:=0
var portals:=0

func _verify_map(zone:String):
	var grid:Grid=t.layout.access(zone)
	var mesh:=atlas.mesh(grid,zone)
	check(atlas.mesh(grid,zone)==mesh,"navigation remains cached")
	var vertices:=mesh.vertices
	var seen:=PackedByteArray()
	seen.resize(grid.walk.size())
	for i in mesh.get_polygon_count():
		var poly:=mesh.get_polygon(i)
		check(poly.size()==4,"one convex rectangle")
		var p:=B.cell(vertices[poly[0]])
		var end:=B.cell(vertices[poly[2]])
		for y in range(p.y,end.y):
			for x in range(p.x,end.x):
				var loc:=grid.loc(Vector2i(x,y))
				seen[loc]+=1
	var mismatched:=0
	for n in seen.size():
		if (seen[n]!=1 if grid.walk[n]==Grid.VISITED else seen[n]!=0):mismatched+=1
	cells+=grid.region.get_area()
	check(mismatched==0,"exact reachability "+zone+" "+str(mismatched))
	print("CHECK ",zone," ",grid.region.get_area()," cells -> ",mesh.get_polygon_count()," faces")
	return mesh

func _legs(w,place:String):
	for i in 4:
		await physics_frame
		await process_frame
	var source:=B.world(t.layout.gateway(place))
	var map=w.get_world_3d().navigation_map
	var m:Grid=t.layout.access(place)
	for id in m.exits:
		var dest:=B.world(m.exits[id])
		var track:=NavigationServer3D.map_get_path(map,source,dest,true)
		check(not track.is_empty() and track[-1].distance_to(dest)<.32,"door path "+id)
	for id in m.sieves:
		var selected:=-1
		for i in m.sieves[id]:
			if m.walk[i]==Grid.VISITED:selected=i;break
		check(selected>=0,"walkway "+id)
		if selected<0:continue
		var point:=m.origin+Vector2i(selected%m.stride,floori(float(selected)/m.stride))
		var dest:=B.world(point)
		var track:=NavigationServer3D.map_get_path(map,source,dest,true)
		portals+=1
		check(not track.is_empty() and track[-1].distance_to(dest)<.32,"actual path "+id)

func run():
	start()
	unlock()
	build_now("shed")
	var before=_verify_map("home")
	var plan:Dictionary=t.layout.pieces.bridge.duplicate()
	good(t.remove("bridge"))
	check(before!=_verify_map("home"),"ferry replaces bridge")
	good(t.move("bridge",plan))
	_verify_map("north")
	for i in range(1,24):
		lot_now(i)
		if i%5==2:_verify_map("north")
	var final:NavigationMesh=_verify_map("north")
	check(final.get_polygon_count()<4900,"large farm surface reduced")
	var baked:Mesh=load(Terrace.GROUND)
	check(baked.get_aabb().is_equal_approx(Terrace.surface_mesh().get_aabb()),"baked geometry")
	var w:=View.new()
	root.add_child(w)
	w.setup(sim,null)
	await _legs(w,"home")
	var ids:={}
	for id in w.students:ids[id]=w.students[id].get_instance_id()
	w.switch_zone("north")
	for id in ids:
		check(not w._resting[id].is_visible_in_tree() and not w._resting[id].can_process() and w._resting[id].collision_layer==0,"retired actor is inert")
	await _legs(w,"north")
	w.switch_zone("home")
	for id in ids:
		var r=w.students[id]
		check(r.is_visible_in_tree() and r.can_process() and r.collision_layer!=0 and r.get_instance_id()==ids[id],"resumed actor")
	for i in 4:w.switch_zone("north");w.switch_zone("home")
	check(w._resting.is_empty() and w._wardrobe.get_child_count()==0 and w.students.size()==ids.size(),"no duplicate characters")
	w.free()
	sim.free()
	await process_frame
	await physics_frame
	print("PASS" if not errors else "FAIL"," walk surface ",tests-errors,"/",tests," · ",cells," cells, ",portals," field destinations")
	quit(1 if errors else 0)
