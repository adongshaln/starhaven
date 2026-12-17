extends Node
## Keep one reference to each character's imported PackedScene between
## miniature views. Do not construct a skeleton, props or navigation agent
## until someone is actually on stage. One outstanding I/O request at a time.
const C=preload("res://scripts/settlement/Charter.gd")
var queued:Array[String]=[]
var current:=""
var scenes:Dictionary={}
var portraits:Dictionary={}
var passage:=preload("res://scripts/settlement/ui/Passage.gd").new()

# One worker parses a self-contained file. The scene tree, animations and
# upload to the live viewport are owned exclusively by the main thread.
class Decode extends RefCounted:
	var path:String
	var state:GLTFState
	var doc:GLTFDocument
	var job:=-1

	func read() -> void:
		var bytes:=FileAccess.get_file_as_bytes(path)
		if bytes.is_empty():return
		doc=GLTFDocument.new()
		var parsed:=GLTFState.new()
		if doc.append_from_buffer(bytes,path.get_base_dir(),parsed)==OK:state=parsed

const RAW:="res://assets/library/characters_all/"
const MAX_CACHED:=6
var raw_scenes:Dictionary={}
var failed:Dictionary={}
var task:Decode

func preview_ready(path:String) -> bool:
	if not path.begins_with(RAW):return true
	if path in raw_scenes or path in failed:return true
	if not task:
		task=Decode.new()
		task.path=path
		task.job=WorkerThreadPool.add_task(task.read,false,"Student preview")
		set_process(true)
	return false

func _finish_decode() -> void:
	if not task or not WorkerThreadPool.is_task_completed(task.job):return
	WorkerThreadPool.wait_for_task_completion(task.job)
	var data:=task
	task=null
	if data.state:
		var model:=data.doc.generate_scene(data.state)
		if model:
			var packed:=PackedScene.new()
			var valid:=packed.pack(model)==OK and packed.get_state().get_node_count()>1
			model.free()
			if valid:
				if raw_scenes.size()>=MAX_CACHED:raw_scenes.erase(raw_scenes.keys()[0])
				raw_scenes[data.path]=packed
				return
	failed[data.path]=true

func _ready() -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	add_child(passage)
	set_process(false)

func prepare(profiles:Dictionary,ids:Array) -> void:
	var pending:=[]
	for id:String in ids:
		if not profiles.has(id):continue
		var path:String=profiles[id].glb_path
		if path.begins_with(RAW) or path in scenes or path==current:continue
		if ResourceLoader.load_threaded_request(path,"PackedScene")==OK:pending.append(path)
	while not pending.is_empty():
		await get_tree().process_frame
		for path:String in pending.duplicate():
			var status:=ResourceLoader.load_threaded_get_status(path)
			if status==ResourceLoader.THREAD_LOAD_IN_PROGRESS:continue
			if status==ResourceLoader.THREAD_LOAD_LOADED:scenes[path]=ResourceLoader.load_threaded_get(path)
			pending.erase(path)

func warm(profiles:Dictionary) -> void:
	if DisplayServer.get_name()=="headless":return
	for who:String in C.STUDENTS:
		if not profiles.has(who) or profiles[who]==null:continue
		var path:String=profiles[who].glb_path
		if not (path.begins_with("res://assets/characters/") or path.begins_with("res://assets/library/characters/")) or not path.ends_with(".glb"):continue
		if path in scenes or path==current or path in queued:continue
		if ResourceLoader.has_cached(path):
			scenes[path]=ResourceLoader.load(path)
		else:queued.append(path)
	if not queued.is_empty():set_process(true)

# Prepare the north terrain and recurring model sources over idle frames,
# without instantiating a second map or loading every catalog character.
func warm_north(art) -> void:
	var paths:=["res://assets/library/settlement/north_surface.res"]
	for key:String in ["aspen","fir","birch","rock","tree","sprig","reed","undergrowth","surveying","wooden_gate","river_iris","meadow_lilac","meadow_sedge","meadow_daisy","meadow_clover","meadow_gold","wayside","foxtail"]:
		paths.append(art.asset_path(key))
	for path:String in paths:
		if path in scenes or path==current or path in queued or ResourceLoader.has_cached(path):continue
		if ResourceLoader.exists(path):queued.append(path)
	if not queued.is_empty():set_process(true)

func _process(_delta:float) -> void:
	_finish_decode()
	if not current.is_empty():
		var status:=ResourceLoader.load_threaded_get_status(current)
		if status==ResourceLoader.THREAD_LOAD_IN_PROGRESS:return
		if status==ResourceLoader.THREAD_LOAD_LOADED:
			scenes[current]=ResourceLoader.load_threaded_get(current)
		current=""
	if queued.is_empty():
		set_process(task!=null)
		return
	var next:String=queued.pop_front()
	if ResourceLoader.has_cached(next):
		scenes[next]=ResourceLoader.load(next)
	elif ResourceLoader.load_threaded_request(next)==OK:
		current=next

func _exit_tree() -> void:
	if task:
		WorkerThreadPool.wait_for_task_completion(task.job)
		task=null
	raw_scenes.clear()
	if not current.is_empty():ResourceLoader.load_threaded_get(current)
	current=""
	queued.clear()
	portraits.clear()
	scenes.clear()
