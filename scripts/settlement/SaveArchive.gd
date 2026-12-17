extends RefCounted
## Commits happen by rename within one directory. Always keep a playable copy
## while staging a save, including the first save after an interrupted write.
const Guard=preload("res://scripts/settlement/SaveGuard.gd")
const TEMP:=".writing"
const OLD:=".previous"
const SUFFIXES:=["",TEMP,OLD]
const DAYS:=[".day0",".day1",".day2"]
static var _known:Dictionary={}
static var _gameplay:Dictionary={}
static var _recorded:Dictionary={}

static func exists(path:String) -> bool:
	for suffix:String in SUFFIXES+DAYS:
		if FileAccess.file_exists(path+suffix):return true
	return false

static func encode(data:Dictionary) -> String:
	var text:=JSON.stringify(data,"",true,true)
	if not data.has("seasons"):return text
	# Hash the exact stored bytes. JSON.parse converts integers to floats,
	# so hashing a second serialization would change valid checksums.
	return text.left(-1)+',"_digest":"'+text.sha256_text()+'"}'

static func decode(text:String) -> Dictionary:
	var decoder:=JSON.new()
	if text.is_empty() or decoder.parse(text)!=OK or not decoder.data is Dictionary:return {}
	var data:Dictionary=decoder.data
	if data.has("_digest"):
		if not data._digest is String or data._digest.length()!=64:return {}
		var suffix:String=',"_digest":"'+data._digest+'"}'
		if not text.ends_with(suffix) or (text.trim_suffix(suffix)+"}").sha256_text()!=data._digest:return {}
		data.erase("_digest")
	return data if Guard.file(data) else {}

static func read(path:String) -> Dictionary:
	if not FileAccess.file_exists(path):return {}
	return decode(FileAccess.get_file_as_string(path))

static func good(path:String) -> bool:
	if not FileAccess.file_exists(path):return false
	var content:=FileAccess.get_file_as_string(path)
	if content.is_empty():return false
	var hash:=content.sha256_text()
	if _known.get(path,"")==hash:return true
	if decode(content).is_empty():return false
	_known[path]=hash
	return true

static func _rescue(path:String,valid:bool) -> bool:
	if valid:return true
	var damaged:=FileAccess.file_exists(path)
	var pending:=good(path+TEMP)
	if damaged:
		if not pending and not good(path+OLD):return false
		var dest:=path+".damaged-"+str(int(Time.get_unix_time_from_system()*1000.))
		if FileAccess.file_exists(dest) or DirAccess.rename_absolute(path,dest)!=OK:return false
	if pending:
		# Never truncate the only complete snapshot (main was already rotated).
		if DirAccess.rename_absolute(path+TEMP,path)!=OK:return false
	return true

static func write(path:String,data:Dictionary) -> bool:
	if not Guard.file(data):return false
	var pending:=path+TEMP
	var previous:=path+OLD
	var content:=encode(data)
	# Validate the actual serialized representation too. JSON numerics can
	# change type. A new field must not pass in memory and fail on restart
	# after the previous backup was already rotated.
	if data.has("seasons") and decode(content).is_empty():return false
	if not _rescue(path,good(path)):return false
	# Each return to title gets an updated timestamp. An unchanged town
	# must not replace an older, useful restore point with the same progress.
	var signature:=""
	if data.has("seasons"):
		signature=JSON.stringify([data.current_day,data.game_minutes,data.seasons,data.rel_graph],"",true,true).sha256_text()
	var file:=FileAccess.open(pending,FileAccess.WRITE)
	if file==null:return false
	file.store_string(content)
	file.flush()
	var complete:=file.get_error()==OK
	file.close()
	if not complete or FileAccess.get_file_as_string(pending)!=content:
		DirAccess.remove_absolute(pending)
		return false
	var state:Dictionary=_gameplay.get(path,{})
	var repeat:bool=signature!="" and state.get("signature")==signature and state.get("hash")==_known.get(path)
	var rotate:bool=FileAccess.file_exists(path) and not repeat
	if rotate and DirAccess.rename_absolute(path,previous)!=OK:return false
	if DirAccess.rename_absolute(pending,path)!=OK:
		if rotate:DirAccess.rename_absolute(previous,path)
		return false
	_known[path]=content.sha256_text()
	_gameplay[path]={"signature":signature,"hash":_known[path]}
	return true

## Keep the first local save after dawn for each of the last three days.
## Daily history is optional and never touches the live slot or its backup.
static func keep_day(path:String,day:int) -> bool:
	var name:String=path+DAYS[posmod(day,DAYS.size())]
	if _recorded.get(path,-1)==day and FileAccess.file_exists(name):return true
	if read(name).get("current_day",-1)==day:
		_recorded[path]=day
		return true
	if not good(path):return false
	var pending:=name+".new"
	if DirAccess.copy_absolute(path,pending)!=OK:return false
	if read(pending).get("current_day",-1)!=day or DirAccess.rename_absolute(pending,name)!=OK:
		if FileAccess.file_exists(pending):DirAccess.remove_absolute(pending)
		return false
	_recorded[path]=day
	return true
