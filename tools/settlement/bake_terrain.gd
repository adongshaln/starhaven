extends SceneTree
## godot --headless --path . --script res://tools/settlement/bake_terrain.gd
const Terrace=preload("res://scripts/settlement/view/Terrace.gd")

func _initialize() -> void:
	var model:=Terrace.surface_mesh()
	if model.get_surface_count()!=1 or model.surface_get_array_len(0)!=179*182:
		push_error("Terrain surface incomplete")
		quit(2)
		return
	var err:=ResourceSaver.save(model,Terrace.GROUND,ResourceSaver.FLAG_COMPRESS)
	if err!=OK:push_error(error_string(err))
	else:print("PASS north surface ",model.get_aabb()," ",model.surface_get_array_len(0)," vertices")
	quit(err)
