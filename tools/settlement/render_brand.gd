extends SceneTree
## Godot --path . --script res://tools/settlement/render_brand.gd
## Render the same modeled pin as both the App icon and the first loading cue.

func _initialize() -> void:
	render.call_deferred()

func render() -> void:
	var target:="res://assets/branding/"
	DirAccess.make_dir_recursive_absolute(target)
	var viewport:=SubViewport.new()
	viewport.size=Vector2i(2048,2048)
	viewport.mesh_lod_threshold=0.
	viewport.msaa_3d=Viewport.MSAA_4X
	viewport.world_3d=World3D.new()
	viewport.transparent_bg=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var scene:=Node3D.new()
	viewport.add_child(scene)
	var models:=preload("res://scripts/settlement/view/SeasonModels.gd").new()
	models.spawn(scene,"harvest_seal")
	var camera:=Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=2.41
	scene.add_child(camera)
	camera.position=Vector3(0,0,4.2)
	camera.current=true
	var env:=Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color(0,0,0,0)
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("#ebfbff")
	env.ambient_light_energy=.371
	env.ssao_enabled=true
	env.ssao_intensity=2.5
	env.ssao_radius=.289
	env.ssao_power=1.75
	camera.environment=env
	illuminate(scene,Vector3(-2.2,3.15,4.),Color("#FFF5DF"),1.48,true)
	illuminate(scene,Vector3(3.,1.5,-.23),Color("#D7F2FF"),.88,false)
	illuminate(scene,Vector3(.15,-.7,.3),Color("#FFA25F"),.35,false)
	for i in 5:await process_frame
	await RenderingServer.frame_post_draw
	var shot:=viewport.get_texture().get_image()
	for item in [["mark",1024],["launch",256]]:
		shot.resize(item[1],item[1],Image.INTERPOLATE_LANCZOS)
		shot.fix_alpha_edges()
		if shot.save_png(target+item[0]+".png")!=OK:quit(2);return
	print("PASS emblem")
	viewport.free()
	quit()

func illuminate(scene:Node3D,source:Vector3,tint:Color,energy:float,shadow:bool) -> void:
	var lamp:=DirectionalLight3D.new()
	scene.add_child(lamp)
	lamp.look_at_from_position(source,Vector3.ZERO)
	lamp.light_color=tint
	lamp.light_energy=energy
	lamp.shadow_enabled=shadow
	lamp.shadow_blur=3.2
	lamp.shadow_bias=.025
	lamp.shadow_normal_bias=.32
	lamp.light_angular_distance=3.4
	lamp.directional_shadow_max_distance=7.
	lamp.directional_shadow_mode=DirectionalLight3D.SHADOW_ORTHOGONAL
