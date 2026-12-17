extends RefCounted
## Optional, local-only photo collection, shared across towns on this machine.
## Progress can always load even after moving the entire photo folder.
const FOLDER:="user://starhaven_album"
const HEAD:="postcard-"

static func open_folder() -> bool:
	if DirAccess.make_dir_recursive_absolute(FOLDER)!=OK:return false
	return OS.shell_open(ProjectSettings.globalize_path(FOLDER))==OK

static func _destination(stem:String,ext:String) -> String:
	if not stem.begins_with(HEAD) or stem.get_file()!=stem or not stem.trim_prefix(HEAD).replace("-","").is_valid_int():return ""
	return FOLDER.path_join(stem+ext)

static func add(raw:Image,notes:Dictionary) -> Dictionary:
	if raw==null or raw.is_empty():return {"ok":false,"message":"没有取得相片，请稍后重试。"}
	if DirAccess.make_dir_recursive_absolute(FOLDER)!=OK:return {"ok":false,"message":"无法建立本地相册。"}
	var prefix:=HEAD+str(int(Time.get_unix_time_from_system()*1000.))+"-"
	var serial:=0
	while FileAccess.file_exists(_destination(prefix+str(serial),".png")):serial+=1
	var stem:=prefix+str(serial)
	var full:=_destination(stem,".png")
	if raw.save_png(full)!=OK:return {"ok":false,"message":"无法保存，请检查可用空间。"}
	var entry:=notes.duplicate()
	entry.stem=stem
	entry.width=raw.get_width()
	entry.height=raw.get_height()
	var f:=FileAccess.open(_destination(stem,".json"),FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify(entry))
		f.close()
	var tile:=raw.duplicate() as Image
	var w:=mini(416,tile.get_width())
	tile.resize(w,maxi(1,roundi(w*float(tile.get_height())/tile.get_width())),Image.INTERPOLATE_LANCZOS)
	tile.convert(Image.FORMAT_RGB8)
	tile.save_jpg(_destination(stem,".jpg"),.89)
	return {"ok":true,"stem":stem,"message":"已收入本机相册"}

static func contents(seed_value:=-1) -> Array:
	var list:=[]
	if not DirAccess.dir_exists_absolute(FOLDER):return list
	for filename:String in DirAccess.get_files_at(FOLDER):
		if not filename.begins_with(HEAD) or not filename.ends_with(".png"):continue
		var stem:=filename.trim_suffix(".png")
		var sidecar:=_destination(stem,".json")
		if sidecar=="":continue
		var date:=""
		var town:=""
		var title:="河湾留影"
		var world:=-1
		if FileAccess.file_exists(sidecar):
			var meta:=JSON.new()
			if meta.parse(FileAccess.get_file_as_string(sidecar))==OK and meta.data is Dictionary:
				date=str(meta.data.get("date","")).left(40)
				town=str(meta.data.get("town","")).left(12)
				title=str(meta.data.get("title",title)).left(36)
				var raw:Variant=meta.data.get("seed")
				if raw is int or raw is float:world=int(raw)
		if seed_value!=-1 and seed_value!=world:continue
		list.append({"title":title,"town":town,"date":date,"stem":stem,"seed":world})
	list.sort_custom(func(a,b):return a.stem.naturalnocasecmp_to(b.stem)>0)
	return list

static func texture(stem:String,small:=false) -> Texture2D:
	var path:=_destination(stem,".png")
	if path=="" or not FileAccess.file_exists(path):return null
	var data:=Image.new()
	if small:
		var jpeg:=_destination(stem,".jpg")
		if FileAccess.file_exists(jpeg) and data.load(jpeg)==OK:return ImageTexture.create_from_image(data)
	if data.load(path)!=OK:return null
	return ImageTexture.create_from_image(data)
