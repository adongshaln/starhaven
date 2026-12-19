extends SceneTree
## A disposable private directory holds deliberately interrupted commits.
## Nothing here depends on, scans, rewrites or deletes an existing user slot.
const Sim=preload("res://scripts/sim/LifeSimEngine.gd")
const Store=preload("res://scripts/settlement/SaveArchive.gd")
const Shelf=preload("res://scripts/settlement/SaveShelf.gd")
var checks:=0
var failures:=0
var sim:Sim
var folder:="user://test-archive-"+str(OS.get_process_id())+"-"+str(Time.get_ticks_usec())
var path:=folder+"/starhaven_fixture.json"

func _initialize() -> void:run.call_deferred()

func check(ok:bool,label:String) -> void:
	checks+=1
	if not ok:
		printerr("FAIL "+label)
		failures+=1

func overwrite(filename:String,s:String) -> void:
	var f:=FileAccess.open(filename,FileAccess.WRITE)
	f.store_string(s)
	f.close()

func load_progress(wanted:int,extension:String) -> void:
	var slot:=Shelf.read_slot(path)
	check(not slot.is_empty(),"slot found "+extension)
	if slot.is_empty():return
	check(slot.load==path+extension and slot.path==path,"choice "+extension)
	check(slot.points==wanted,"header points")
	check(sim.load_from_file(slot.load),"recover")
	check(sim.township.points==wanted,"loaded points")

func damaged_data(source:Dictionary) -> void:
	var tests:=[
		["seasons/city/health",{}],["seasons/city/health/morning_day",99999],["seasons/city/health/states/hoshino",{"debt":3,"sick_days":-1}],
		["seasons/staff/wake_day",99999],["seasons/version",5],["registered_spaces",[]],["version","3"],["seasons/version","3"],["seasons/farm/plots/plot1/crop",3],["current_day",0],["game_minutes",1440],
		["profiles/hoshino",[]],["residents/hoshino",false],["rel_graph",null],
		["seasons",null],["seasons/points",{}],["seasons/joy","30"],
		["seasons/layout/pieces/altar/turn",1],["seasons/layout/pieces/altar/x",-9],
		["seasons/layout/pieces/plot1/x",100000],["seasons/layout/pieces/plot2/kind","fruit"],
		["seasons/layout/pieces/plot1",false],["seasons/staff/pupils/hoshino/xp",{"机械":"坏档"}],
		["seasons/staff/roster",["hoshino"]],["seasons/staff/orders",{"a":null}],
		["seasons/sea/islands/isle_03/id",3],["seasons/sea/seed",{}],["seasons/sea/seed",-7],["seasons/sea/islands/isle_00/width",0],
		["seasons/sea/islands/isle_00/shape",99],["seasons/sea/islands/isle_01/seed",null],
		["seasons/sea/trip",{"target":"missing"}],["seasons/sea/trip",{"cargo":7}],
		["seasons/book/records",[null]],["seasons/items/wood","缺失"],["seasons/farm/plots/plot0/crop","fish"],
		["seasons/farm/storage/bean",[-1,1,1]],["seasons/farm/sprinklers",[{}]],
		["seasons/dining/table",[{"chef":"bad"}]],["seasons/projects",{"well":{"kind":"building"}}]
	]
	var saved:=sim.township
	for bad in tests:
		var data:=source.duplicate(true)
		var parts:PackedStringArray=bad[0].split("/")
		var row:Dictionary=data
		for i in parts.size()-1:row=row[parts[i]]
		row[parts[-1]]=bad[1]
		var raw:=JSON.stringify(data)
		var name:=folder+"/corrupt.json"
		overwrite(name,raw)
		check(Shelf.read_slot(name).is_empty(),"not advertised "+bad[0])
		check(not sim.load_from_file(name),"rejected "+bad[0])
		check(sim.township==saved and saved.points==128,"no partial replacement "+bad[0])
		check(not sim.save_to_file(name) and FileAccess.get_file_as_string(name)==raw,"never overwrite sole corrupt source")

func run() -> void:
	if DirAccess.make_dir_absolute(folder)!=OK:printerr("FAIL private dir");quit(1);return
	sim=Sim.new()
	root.add_child(sim)
	sim.begin_four_seasons(9215,"星穗・备份")

	sim.township.points=64
	check(sim.save_to_file(path),"first")
	var first:=FileAccess.get_file_as_string(path)
	check(first.contains('"_digest"') and not FileAccess.file_exists(path+Store.OLD),"first receipt")
	check(Store.decode(first.replace("星穗","冬穗")).is_empty(),"digest detects well-formed change")
	sim.township.points=128
	check(sim.save_to_file(path),"second")
	for i in 3:check(sim.save_to_file(path),"duplicate")
	check(FileAccess.get_file_as_string(path+Store.OLD)==first,"duplicates keep last distinct commit")
	var second:=FileAccess.get_file_as_string(path)
	load_progress(128,"")
	var data:=Store.decode(second)
	data.erase("saved_msec")
	check(not Store.decode(JSON.stringify(data)).is_empty(),"unsigned legacy v3")
	damaged_data(data)
	check(not sim.save_to_file(folder+"/missing/directory/slot.json"),"failed disk write reports false")
	overwrite(path+Store.TEMP,first)
	load_progress(128,"")
	overwrite(path+Store.TEMP,second.left(90))
	overwrite(path,"{}")
	load_progress(64,Store.OLD)
	sim.township.points=192
	check(sim.save_to_file(path),"new commit after recovery")
	check(FileAccess.get_file_as_string(path+Store.OLD)==first,"valid backup intact after recovery")
	var rescued:=false
	for file in DirAccess.get_files_at(folder):
		if ".damaged-" in file and FileAccess.get_file_as_string(folder.path_join(file))=="{}":rescued=true
	check(rescued,"original preserved")
	DirAccess.remove_absolute(path)
	overwrite(path+Store.TEMP,second)
	load_progress(128,Store.TEMP)
	sim.township.points=320
	check(sim.save_to_file(path),"resume after interruption")
	check(FileAccess.get_file_as_string(path+Store.OLD)==second,"promoted pending kept")
	load_progress(320,"")
	var copy:=folder+"/independent.json"
	check(sim.save_to_file(copy,"山风镇"),"save copy")
	check(Shelf.read_slot(copy).name=="山风镇" and sim.township.star_name=="星穗・备份","copy name independent")
	check(Shelf.read_slot(path).name=="星穗・备份","unchanged name")
	check(Shelf.fork(Shelf.read_slot(copy),"   ").is_empty(),"reject nameless copy")
	for d in range(1,6):
		if d>1:sim.jump_to_hour(6)
		check(sim.current_day==d,"advance one day")
		sim.township.points=d*100
		check(sim.save_to_file(path) and Store.keep_day(path,d),"first snapshot day "+str(d))
		sim.township.points+=99
		check(sim.save_to_file(path) and Store.keep_day(path,d),"later snapshot")
		var list:=Shelf.days(path)
		check(list.size()==mini(3,d),"bounded history")
		check(list[0].day==d and list[0].points==d*100,"first save never replaced")
		var restore:=Shelf.fork(list[0],"春  "+str(d))
		check(restore.path!=path and restore.load==list[0].load,"fork path")
	check(Shelf.days(path).back().day==3,"rolling backup")
	overwrite(path,"")
	overwrite(path+Store.OLD,"{")
	load_progress(500,Store.DAYS[5%3])
	check(Shelf.read_slot(path).daily,"fallback uses daily")
	check(Shelf.read_slot(copy).points==320,"independent town untouched")
	sim.free()
	for file in DirAccess.get_files_at(folder):DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("PASS" if failures==0 else "FAIL"," archive ",checks-failures,"/",checks)
	quit(0 if failures==0 else 1)
