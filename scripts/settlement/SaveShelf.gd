extends RefCounted
## Only validated snapshots get a Play button. Backups can be opened as
## independent towns, so inspecting an older season never rolls back a slot.
const C=preload("res://scripts/settlement/Charter.gd")
const Archive=preload("res://scripts/settlement/SaveArchive.gd")
const TITLE:="res://scenes/Welcome.tscn"
const MAIN:="res://scenes/Main.tscn"
const PREFIX:="starhaven_"
const SELECTED:="starhaven_selection"

static func entry(path:String,suffix:String) -> Dictionary:
	var filename:=path+suffix
	var data:=Archive.read(filename)
	if data.is_empty():return {}
	var info:Dictionary=data.seasons
	var stamp:=FileAccess.get_modified_time(filename)*1000
	if Archive.Guard.integer(data.get("saved_msec"),0,9007199254740991):stamp=int(data.saved_msec)
	return {"path":path,"load":filename,"type":"seasons",
		"previous":suffix!="","temporary":suffix==Archive.TEMP,"daily":suffix in Archive.DAYS,
		"name":str(info.get("name","星穗镇")).left(12),
		"day":C.clean_int(data.current_day,1),"clock":float(data.game_minutes),
		"stamp":stamp,"score":C.clean_int(info.get("score")),
		"joy":C.clean_int(info.get("joy"),32),"points":C.clean_int(info.get("points")),
		"seed":C.clean_int(info.sea.seed,1,2147483647)}

static func read_slot(path:String) -> Dictionary:
	for suffix:String in Archive.SUFFIXES:
		var slot:=entry(path,suffix)
		if not slot.is_empty():return slot
	var history:=days(path)
	return {} if history.is_empty() else history.front()

static func days(path:String) -> Array:
	var history:=[]
	for suffix:String in Archive.DAYS:
		var record:=entry(path,suffix)
		if not record.is_empty():history.append(record)
	history.sort_custom(func(a,b):return a.day>b.day)
	return history

static func scan() -> Dictionary:
	var paths:={}
	for filename:String in DirAccess.get_files_at("user://"):
		if not filename.begins_with(PREFIX):continue
		var stem:=filename.trim_suffix(Archive.TEMP).trim_suffix(Archive.OLD)
		for suffix:String in Archive.DAYS:stem=stem.trim_suffix(suffix)
		if stem.ends_with(".json"):paths["user://"+stem]=true
	var slots:=[]
	var damaged:=[]
	for path:String in paths:
		var slot:=read_slot(path)
		if not slot.is_empty():slots.append(slot)
		else:damaged.append(path.get_file())
	slots.sort_custom(func(a,b):return a.stamp>b.stamp if a.stamp!=b.stamp else a.path>b.path)
	return {"slots":slots,"damaged":damaged}

static func saves() -> Array:
	return scan().slots

static func new_file() -> String:
	var stem:="user://"+PREFIX+str(int(Time.get_unix_time_from_system()))
	var id:=0
	while Archive.exists(stem+"_"+str(id)+".json"):id+=1
	return stem+"_"+str(id)+".json"

static func start(name:String,seed_value:int) -> Dictionary:
	return {"path":new_file(),"type":"new","name":name,"seed":seed_value,"load":""}

static func fork(slot:Dictionary,label:String) -> Dictionary:
	var chosen:=label.strip_edges().left(12)
	if chosen.is_empty() or slot.get("type","")!="seasons":return {}
	return {"path":new_file(),"type":"fork","load":slot.load,"name":chosen}

static func date(slot:Dictionary) -> String:
	var suffix:="   中断时的进度" if slot.get("temporary",false) else ("   上一次备份" if slot.previous else "")
	if slot.get("daily",false):suffix="   每日留档"
	return C.date(slot.day)+"    "+C.clock(slot.clock)+suffix

static func when(slot:Dictionary) -> String:
	var seconds:=int(slot.stamp/1000.)+int(Time.get_time_zone_from_system().bias)*60
	var d:=Time.get_datetime_dict_from_unix_time(seconds)
	return "%d/%02d/%02d  %02d:%02d"%[d.year,d.month,d.day,d.hour,d.minute]
