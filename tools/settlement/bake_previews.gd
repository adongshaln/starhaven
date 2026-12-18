extends SceneTree

## Developer-only. Run with a graphical editor build after importing art.
## Reuse the actual camera, lighting, scale, pose and materials of each card.
const Book=preload("res://scripts/settlement/ui/PreviewBook.gd")
const Minis=preload("res://scripts/settlement/ui/Miniatures.gd")
const Studio=preload("res://scripts/settlement/ui/Portraits.gd")
const Registry=preload("res://scripts/settlement/StudentRegistry.gd")
const View=preload("res://scripts/settlement/view/Grounds.gd")
const Sim=preload("res://scripts/sim/LifeSimEngine.gd")
var book:=Book.new()

func _initialize() -> void:
	if DisplayServer.get_name()=="headless" or not OS.has_feature("editor"):
		quit(2)
		return
	run.call_deferred()

func run() -> void:
	root.gui_disable_input=true
	var minis:=Minis.new()
	root.add_child(minis)
	var ids:=[]
	for dir:String in [minis.studio.BASE,minis.studio.EXTENSION,minis.studio.EXTENSION+"crops/"]:
		for file in DirAccess.get_files_at(dir):
			if file.get_extension() in ["glb","tscn"] and file.get_basename() not in ids:ids.append(file.get_basename())
	for id:String in minis.studio.Charter.BLOCKS:
		if id not in ids:ids.append(id)
	ids.sort()
	for i in range(0,ids.size(),8):
		var batch:={}
		for id:String in ids.slice(i,i+8):batch[id]=minis._lightbox(id)
		await RenderingServer.frame_post_draw
		for id:String in batch:
			var pic:Image=batch[id].get_texture().get_image()
			pic.fix_alpha_edges()
			book.frames[id]=pic.save_png_to_buffer()
			batch[id].queue_free()
		await process_frame
	print("Baked ",ids.size()," props")
	minis.queue_free()
	if OS.get_cmdline_user_args().has("--icons-only") and ResourceLoader.exists(Book.PATH):
		var earlier:=load(Book.PATH) as Book
		for id:String in Registry.get_all_ids():
			var key:="student/"+id
			if key not in earlier.frames:
				quit(1)
				return
			book.frames[key]=earlier.frames[key]
		quit(ResourceSaver.save(book,Book.PATH))
		return
	var world:=View.new()
	world.sim=Sim.new()
	root.add_child(world.sim)
	root.add_child(world)
	var studio:=Studio.new()
	root.add_child(studio)
	studio.setup(world)
	studio.room.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	var count:=0
	for id:String in Registry.get_all_ids():
		var agent:=world._actor(studio.room,id,Vector3.ZERO,1.36)
		agent.rotation.y=.11
		agent.set_emotion("happy")
		for i in 3:await process_frame
		RenderingServer.force_draw(false)
		var photo:=studio.room.get_texture().get_image()
		if photo.get_used_rect().size.y<20 or agent.loaded_mesh_count==0:
			push_error("Missing portrait "+id)
			quit(1)
			return
		book.frames["student/"+id]=photo.save_png_to_buffer()
		agent.queue_free()
		count+=1
		if count%10==0:print("Baked ",count," students")
		await process_frame
	if count!=Registry.count() or ids.is_empty() or ResourceSaver.save(book,Book.PATH)!=OK:
		quit(1)
		return
	print("PASS ",book.frames.size()," previews")
	quit()
