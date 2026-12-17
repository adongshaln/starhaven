extends Node
## Keep one reference to each character's imported PackedScene between
## miniature views. Do not construct a skeleton, props or navigation agent
## until someone is actually on stage. One outstanding I/O request at a time.
const C=preload("res://scripts/settlement/Charter.gd")
var queued:Array[String]=[]
var current:=""
var scenes:Dictionary={}
var portraits:Dictionary={}

func _ready() -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	set_process(false)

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

func _process(_delta:float) -> void:
	if not current.is_empty():
		var status:=ResourceLoader.load_threaded_get_status(current)
		if status==ResourceLoader.THREAD_LOAD_IN_PROGRESS:return
		if status==ResourceLoader.THREAD_LOAD_LOADED:
			scenes[current]=ResourceLoader.load_threaded_get(current)
		current=""
	if queued.is_empty():
		set_process(false)
		return
	var next:String=queued.pop_front()
	if ResourceLoader.has_cached(next):
		scenes[next]=ResourceLoader.load(next)
	elif ResourceLoader.load_threaded_request(next,"PackedScene")==OK:
		current=next

func _exit_tree() -> void:
	if not current.is_empty():ResourceLoader.load_threaded_get(current)
	current=""
	queued.clear()
	portraits.clear()
	scenes.clear()
