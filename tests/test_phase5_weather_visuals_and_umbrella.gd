extends SceneTree

const DistrictBuilderScript = preload("res://scripts/world/DistrictBuilder.gd")
const RoomBuilderScript = preload("res://scripts/RoomBuilder.gd")
const CharacterCatalogScript = preload("res://scripts/CharacterCatalog.gd")
const ChibiAgentScript = preload("res://scripts/ChibiAgent.gd")

var _district: DistrictBuilderScript = null
var _room: RoomBuilderScript = null
var _agent: ChibiAgentScript = null
var _baseline_nodes: int = 0
var _case_number: int = 0
var _failed_assertions: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_baseline_nodes = get_node_count()

	var cases: Array[Callable] = [
		_test_01_district_weather_particles_and_wet_road,
		_test_02_district_firewall_and_event_highlight,
		_test_03_room_weather_shader_and_warm_lamps,
		_test_04_agent_umbrella_equip_tint_pose_and_walk_persistence,
		_test_05_district_inactive_pauses_weather_particles,
		_test_06_zero_leak_cleanup,
	]

	for test_fn: Callable in cases:
		_case_number += 1
		var before_fail: int = _failed_assertions
		await test_fn.call()
		if before_fail == _failed_assertions:
			print("[PHASE5_E2 %d/6] PASS %s" % [_case_number, test_fn.get_method()])

	if _failed_assertions == 0:
		print("[PHASE5_E2] 6/6 PASS")
	else:
		printerr("[PHASE5_E2] %d failed assertions" % _failed_assertions)
	_force_cleanup_remaining()
	quit(0 if _failed_assertions == 0 else 1)


func _expect(cond: bool, msg: String) -> bool:
	if not cond:
		_failed_assertions += 1
		printerr("[PHASE5_E2 %d/6] FAIL %s" % [_case_number, msg])
	return cond


func _test_01_district_weather_particles_and_wet_road() -> void:
	_district = DistrictBuilderScript.new()
	root.add_child(_district)
	var summary: Dictionary = _district.build_continuous_world()
	_expect(bool(summary.get("is_continuous_world", false)), "Continuous 88m town built")
	_expect(_district.get_weather() == "sunny", "DistrictBuilder default weather is sunny")

	_district.update_time_of_day(12.0)
	_district.set_building_window_lit("bldg_villa_ako", true)
	var ako_hero: Node3D = _district.hero_buildings["bldg_villa_ako"] as Node3D
	var ako_window: MeshInstance3D = ako_hero.get_node("WindowLight") as MeshInstance3D

	var sunny_sun: float = _district.district_sun_light.light_energy
	var sunny_road_rough: float = _district._road_asphalt_mat.roughness
	var sunny_lamp: float = _district._street_lamp_material.emission_energy_multiplier
	_expect(_district._rain_particles != null and _district._sakura_particles != null,
		"Weather particle nodes created")
	_expect(not _district._rain_particles.emitting and not _district._rain_particles.visible,
		"Sunny disables rain particles")
	_expect(not _district._sakura_particles.emitting and not _district._sakura_particles.visible,
		"Sunny disables sakura particles")
	_expect(sunny_road_rough >= 0.80, "Sunny road stays matte (roughness=%.2f)" % sunny_road_rough)
	_expect(not ako_window.visible, "Sunny noon hides resident window light")

	_district.set_weather("cloudy")
	var cloudy_sun: float = _district.district_sun_light.light_energy
	var cloudy_road_rough: float = _district._road_asphalt_mat.roughness
	_expect(_district.get_weather() == "cloudy", "Switched district weather to cloudy")
	_expect(cloudy_sun < sunny_sun * 0.85, "Cloudy softens sun energy (%.3f < %.3f)" % [cloudy_sun, sunny_sun])
	_expect(cloudy_road_rough >= 0.80, "Cloudy road stays matte (roughness=%.2f)" % cloudy_road_rough)
	_expect(not _district._rain_particles.emitting and not _district._sakura_particles.emitting,
		"Cloudy keeps both particle systems off")

	_district.set_weather("rainy")
	var rainy_sun: float = _district.district_sun_light.light_energy
	var rainy_road_rough: float = _district._road_asphalt_mat.roughness
	var rainy_road_spec: float = _district._road_asphalt_mat.metallic_specular
	var rainy_lamp: float = _district._street_lamp_material.emission_energy_multiplier
	var rainy_sidewalk_rough: float = _district._sidewalk_mats[0].roughness if not _district._sidewalk_mats.is_empty() else 1.0
	_expect(_district.get_weather() == "rainy", "Switched district weather to rainy")
	_expect(_district._rain_particles.emitting and _district._rain_particles.visible,
		"Rainy enables rain particles")
	_expect(not _district._sakura_particles.emitting and not _district._sakura_particles.visible,
		"Rainy disables sakura particles")
	_expect(rainy_road_rough < 0.40 and rainy_road_spec >= 0.60,
		"Rainy road becomes glossy wet (roughness=%.2f, spec=%.2f)" % [rainy_road_rough, rainy_road_spec])
	_expect(rainy_sidewalk_rough <= 0.50,
		"Rainy sidewalks become damp (roughness=%.2f)" % rainy_sidewalk_rough)
	_expect(rainy_sun < sunny_sun * 0.60, "Rainy dims sunlight significantly (%.3f vs %.3f)" % [rainy_sun, sunny_sun])
	_expect(rainy_lamp >= 1.45, "Rainy lights up warm daytime street lamps (%.2f)" % rainy_lamp)
	_expect(ako_window.visible, "Rainy daytime lights occupied building window marker")

	_district.set_weather("sakura")
	var sakura_sun: float = _district.district_sun_light.light_energy
	var sakura_road_rough: float = _district._road_asphalt_mat.roughness
	_expect(_district.get_weather() == "sakura", "Switched district weather to sakura")
	_expect(_district._sakura_particles.emitting and _district._sakura_particles.visible,
		"Sakura enables petal particles")
	_expect(not _district._rain_particles.emitting and not _district._rain_particles.visible,
		"Sakura disables rain particles")
	_expect(sakura_road_rough >= 0.80, "Sakura road stays matte (roughness=%.2f)" % sakura_road_rough)
	_expect(not ako_window.visible, "Sakura noon hides resident window light")

	_district.set_weather("sunny")
	_expect(not _district._rain_particles.emitting and not _district._sakura_particles.emitting,
		"Restoring sunny turns off all weather particles")
	_expect(_district._road_asphalt_mat.roughness >= 0.80,
		"Restoring sunny restores matte asphalt (roughness=%.2f)" % _district._road_asphalt_mat.roughness)
	_expect(is_equal_approx(_district.district_sun_light.light_energy, sunny_sun),
		"Restoring sunny matches baseline sun energy")
	_expect(is_equal_approx(_district._street_lamp_material.emission_energy_multiplier, sunny_lamp),
		"Restoring sunny matches baseline street lamp emission")

	print("[PHASE5_E2 1] District noon metrics: sun(sunny=%.2f cloudy=%.2f rainy=%.2f sakura=%.2f) road_rough(sunny=%.2f rainy=%.2f) lamp(sunny=%.2f rainy=%.2f)" % [
		sunny_sun, cloudy_sun, rainy_sun, sakura_sun, sunny_road_rough, rainy_road_rough, sunny_lamp, rainy_lamp
	])


func _test_02_district_firewall_and_event_highlight() -> void:
	_district.set_weather("rainy")
	_district.set_event_highlight_building("bldg_shop_cafe", true, Color("#FF9E5E"))
	_expect(_district.get_event_highlighted_building_id() == "bldg_shop_cafe",
		"Event highlight tracks active building id")

	var cafe_hero: Node3D = _district.hero_buildings["bldg_shop_cafe"] as Node3D
	var cafe_banner: MeshInstance3D = cafe_hero.get_node_or_null("EventBanner") as MeshInstance3D
	_expect(cafe_banner != null and cafe_banner.visible, "bldg_shop_cafe EventBanner visible when highlighted")

	var weather_root: Node = _district.get_node_or_null("WeatherEffectsRoot")
	var backdrop_root: Node = _district.get_node_or_null("BackdropBuildingsRoot")
	_expect(weather_root != null and weather_root.get_parent() == _district,
		"WeatherEffectsRoot is a direct child of DistrictBuilder (sibling to HeroBuildings)")
	_expect(backdrop_root != null and not backdrop_root.is_ancestor_of(weather_root),
		"WeatherEffectsRoot is strictly outside BackdropBuildingsRoot")
	_expect(_district._rain_particles.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		and _district._sakura_particles.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		"Both weather particle systems disable shadow casting")

	var stats: Dictionary = _district.get_performance_stats()
	var all_lights: Array[Node] = _district.find_children("*", "Light3D", true, false)
	_expect(all_lights.size() == 1 and all_lights[0] == _district.district_sun_light,
		"Entire 88m town still has strictly 1 Light3D under rainy + event highlight (got %d)" % all_lights.size())
	_expect(int(stats.get("backdrop_light_count", -1)) == 0, "backdrop_light_count == 0")
	_expect(int(stats.get("backdrop_script_count", -1)) == 0, "backdrop_script_count == 0")
	_expect(int(stats.get("backdrop_multimesh_count", 99)) <= 6,
		"backdrop_multimesh_count <= 6 (got %d)" % int(stats.get("backdrop_multimesh_count", 99)))
	_expect(int(stats.get("district_realtime_light_count", -1)) == 1, "district_realtime_light_count == 1")

	var banner_lights: Array[Node] = cafe_banner.find_children("*", "Light3D", true, false)
	_expect(banner_lights.is_empty(), "EventBanner uses zero Light3D nodes")
	_expect(cafe_banner.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		"EventBanner disables shadow casting")

	# Switching highlight to another building turns off the previous one
	_district.set_event_highlight_building("bldg_academy_main", true, Color("#7CB6F5"))
	var acad_hero: Node3D = _district.hero_buildings["bldg_academy_main"] as Node3D
	var acad_banner: MeshInstance3D = acad_hero.get_node_or_null("EventBanner") as MeshInstance3D
	_expect(not cafe_banner.visible and acad_banner != null and acad_banner.visible,
		"Switching event highlight turns off previous banner and lights new banner")
	_expect(_district.get_event_highlighted_building_id() == "bldg_academy_main",
		"Updated event highlight id matches new building")

	_district.set_event_highlight_building("bldg_academy_main", false)
	_expect(not acad_banner.visible and _district.get_event_highlighted_building_id().is_empty(),
		"Disabling event highlight hides banner and clears active id")


func _test_03_room_weather_shader_and_warm_lamps() -> void:
	_room = RoomBuilderScript.new()
	root.add_child(_room)
	_room.build_room()
	_room.update_time_of_day(12.0)

	var sky_mat: ShaderMaterial = _room._sky_shader_mat
	_expect(sky_mat != null, "RoomBuilder exterior sky shader material exists")
	_expect(_room.get_weather() == "sunny", "RoomBuilder default weather is sunny")

	var sunny_overcast: float = float(sky_mat.get_shader_parameter("overcast_factor"))
	var sunny_rain: float = float(sky_mat.get_shader_parameter("rain_intensity"))
	var sunny_sakura: float = float(sky_mat.get_shader_parameter("sakura_intensity"))
	var sunny_sun: float = _room.sun_light.light_energy
	var sunny_bed: float = _room.bedside_lamp_light.light_energy
	var sunny_desk: float = _room.desk_lamp_light.light_energy
	var sunny_shade_em: float = _room._bed_lamp_shade_mat.emission_energy_multiplier if _room._bed_lamp_shade_mat != null else 0.0

	_expect(is_zero_approx(sunny_overcast) and is_zero_approx(sunny_rain) and is_zero_approx(sunny_sakura),
		"Sunny sky uniforms are strictly 0.0 (overcast=%.2f rain=%.2f sakura=%.2f)" % [
			sunny_overcast, sunny_rain, sunny_sakura
		])

	_room.set_weather("cloudy")
	var cloudy_overcast: float = float(sky_mat.get_shader_parameter("overcast_factor"))
	var cloudy_sun: float = _room.sun_light.light_energy
	_expect(_room.get_weather() == "cloudy" and cloudy_overcast >= 0.40 and cloudy_sun < sunny_sun * 0.80,
		"Cloudy raises overcast_factor=%.2f and softens sun (%.2f vs %.2f)" % [
			cloudy_overcast, cloudy_sun, sunny_sun
		])

	_room.set_weather("rainy")
	var rainy_overcast: float = float(sky_mat.get_shader_parameter("overcast_factor"))
	var rainy_rain: float = float(sky_mat.get_shader_parameter("rain_intensity"))
	var rainy_sakura: float = float(sky_mat.get_shader_parameter("sakura_intensity"))
	var rainy_sun: float = _room.sun_light.light_energy
	var rainy_bed: float = _room.bedside_lamp_light.light_energy
	var rainy_desk: float = _room.desk_lamp_light.light_energy
	var rainy_shade_em: float = _room._bed_lamp_shade_mat.emission_energy_multiplier if _room._bed_lamp_shade_mat != null else 0.0

	_expect(_room.get_weather() == "rainy" and rainy_rain > 0.8 and rainy_overcast > 0.7 and is_zero_approx(rainy_sakura),
		"Rainy activates rain_intensity=%.2f & overcast=%.2f" % [rainy_rain, rainy_overcast])
	_expect(rainy_sun < sunny_sun * 0.55,
		"Rainy noon sunlight drops significantly (%.2f vs %.2f)" % [rainy_sun, sunny_sun])
	_expect(rainy_bed >= sunny_bed + 0.60 and rainy_desk >= sunny_desk + 0.60,
		"Rainy noon boosts cozy indoor lamps by >= +0.60 (bed=%.2f->%.2f, desk=%.2f->%.2f)" % [
			sunny_bed, rainy_bed, sunny_desk, rainy_desk
		])
	_expect(rainy_shade_em > sunny_shade_em + 0.30,
		"Rainy daytime synchronizes bed lamp shade self-emission (%.2f->%.2f)" % [sunny_shade_em, rainy_shade_em])

	_room.set_weather("sakura")
	var sakura_rain: float = float(sky_mat.get_shader_parameter("rain_intensity"))
	var sakura_val: float = float(sky_mat.get_shader_parameter("sakura_intensity"))
	var sakura_overcast: float = float(sky_mat.get_shader_parameter("overcast_factor"))
	var sakura_sun_col: Color = _room.sun_light.light_color
	_expect(_room.get_weather() == "sakura" and sakura_val > 0.8 and is_zero_approx(sakura_rain) and is_zero_approx(sakura_overcast),
		"Sakura activates sakura_intensity=%.2f and clears rain/overcast" % sakura_val)

	_room.set_weather("sunny")
	_expect(is_zero_approx(float(sky_mat.get_shader_parameter("rain_intensity")))
		and is_zero_approx(float(sky_mat.get_shader_parameter("sakura_intensity")))
		and is_zero_approx(float(sky_mat.get_shader_parameter("overcast_factor"))),
		"Restoring room sunny resets weather shader uniforms to 0.0")
	_expect(is_equal_approx(_room.sun_light.light_energy, sunny_sun)
		and is_equal_approx(_room.bedside_lamp_light.light_energy, sunny_bed),
		"Restoring room sunny returns exact V4.1 baseline lighting")

	print("[PHASE5_E2 3] Room noon metrics: sun(sunny=%.2f cloudy=%.2f rainy=%.2f) bed_lamp(sunny=%.2f rainy=%.2f) shade_em(%.2f->%.2f) sakura_sun_tint=%s" % [
		sunny_sun, cloudy_sun, rainy_sun, sunny_bed, rainy_bed, sunny_shade_em, rainy_shade_em, str(sakura_sun_col)
	])


func _test_04_agent_umbrella_equip_tint_pose_and_walk_persistence() -> void:
	# Ensure room navmesh is ready while district is inactive so ChibiAgent walks cleanly
	_district.set_district_active(false)
	_room.set_room_active(true)
	for _i: int in range(6):
		await physics_frame
		await process_frame

	_agent = ChibiAgent.new()
	_agent.character_profile = CharacterCatalogScript.create_profile("ako_dress")
	_agent.agent_id = "ako_dress"
	_agent.position = Vector3(-0.4, 0.0, 0.8)
	root.add_child(_agent)
	await physics_frame
	await process_frame

	_expect(_agent.umbrella_prop != null, "ChibiAgent builds umbrella_prop in _setup_held_props")
	_expect(not _agent.is_umbrella_active() and not _agent.umbrella_prop.visible,
		"Umbrella prop defaults to hidden & inactive")

	var umb_lights: Array[Node] = _agent.umbrella_prop.find_children("*", "Light3D", true, false)
	_expect(umb_lights.is_empty(), "UmbrellaProp contains zero Light3D nodes")
	var umb_meshes: Array[Node] = _agent.umbrella_prop.find_children("*", "MeshInstance3D", true, false)
	_expect(umb_meshes.size() >= 4, "UmbrellaProp contains shaft, canopy, trim and finial meshes (%d)" % umb_meshes.size())
	for mesh_node: Node in umb_meshes:
		var mi: MeshInstance3D = mesh_node as MeshInstance3D
		_expect(mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			"Umbrella submesh disables shadow casting: %s" % mi.name)

	var custom_pink: Color = Color("#F39CB2")
	_agent.set_umbrella_active(true, custom_pink)
	await physics_frame
	await process_frame
	await physics_frame
	await process_frame

	_expect(_agent.is_umbrella_active() and _agent.umbrella_prop.visible,
		"set_umbrella_active(true) equips and shows umbrella")

	var canopy_mi: MeshInstance3D = _agent.umbrella_prop.get_node_or_null("UmbrellaCanopy") as MeshInstance3D
	var expected_tint: Color = custom_pink.lerp(Color("#FFF8F2"), 0.25)
	_expect(canopy_mi != null and canopy_mi.material_override is StandardMaterial3D
		and (canopy_mi.material_override as StandardMaterial3D).albedo_color.is_equal_approx(expected_tint),
		"Umbrella canopy tinted cleanly with softened accent color")

	var upright_dot_idle: float = _agent.umbrella_prop.global_basis.y.normalized().dot(Vector3.UP)
	var canopy_rim_y: float = _agent.umbrella_prop.global_position.y + 0.595
	_expect(upright_dot_idle > 0.95,
		"Umbrella shaft stays upright while standing (dot=%.4f > 0.95)" % upright_dot_idle)
	_expect(canopy_rim_y > _agent.global_position.y + 1.05,
		"Umbrella canopy rim hovers cleanly above character head/halo (rim_y=%.3f)" % canopy_rim_y)

	# Trigger walking navigation (which internally invokes _hide_all_props()) and verify umbrella persists!
	_agent.move_to(Vector3(1.1, 0.0, 0.9), Vector3(1.5, 0.0, 0.9), "Room", "wander")
	for _step: int in range(6):
		await physics_frame
		await process_frame

	var upright_dot_walk: float = _agent.umbrella_prop.global_basis.y.normalized().dot(Vector3.UP)
	_expect(_agent.is_umbrella_active() and _agent.umbrella_prop.visible,
		"Umbrella remains open across move_to() -> _hide_all_props()")
	_expect(upright_dot_walk > 0.95,
		"Umbrella shaft stays upright while walking (dot=%.4f > 0.95)" % upright_dot_walk)

	_agent.set_umbrella_active(false)
	_expect(not _agent.is_umbrella_active() and not _agent.umbrella_prop.visible,
		"set_umbrella_active(false) cleanly hides umbrella")

	print("[PHASE5_E2 4] Umbrella pose check: upright_idle=%.4f upright_walk=%.4f rim_y=%.3fm" % [
		upright_dot_idle, upright_dot_walk, canopy_rim_y
	])


func _test_05_district_inactive_pauses_weather_particles() -> void:
	_room.set_room_active(false)
	_district.set_district_active(true)
	_district.set_weather("rainy")
	_expect(_district._rain_particles.emitting and _district._rain_particles.visible,
		"Active rainy district emits rain particles")

	_district.set_district_active(false)
	_expect(not _district._rain_particles.emitting and not _district._rain_particles.visible,
		"Inactive district pauses and hides rain particles")
	_expect(not _district._sakura_particles.emitting and not _district._sakura_particles.visible,
		"Inactive district keeps sakura particles stopped")

	_district.set_district_active(true)
	_expect(_district._rain_particles.emitting and _district._rain_particles.visible,
		"Reactivating rainy district resumes rain particles")

	_district.set_weather("sakura")
	_expect(_district._sakura_particles.emitting and _district._sakura_particles.visible,
		"Active sakura district emits petal particles")
	_district.set_district_active(false)
	_expect(not _district._sakura_particles.emitting and not _district._sakura_particles.visible,
		"Inactive district pauses and hides sakura particles")
	_district.set_district_active(true)
	_expect(_district._sakura_particles.emitting and _district._sakura_particles.visible,
		"Reactivating sakura district resumes petal particles")


func _test_06_zero_leak_cleanup() -> void:
	var tracked_ids: Array[int] = []
	for node: Node in [_agent, _room, _district]:
		if node != null and is_instance_valid(node):
			tracked_ids.append(node.get_instance_id())
			for desc: Node in node.find_children("*", "", true, false):
				tracked_ids.append(desc.get_instance_id())

	_force_cleanup_remaining()
	await process_frame

	for nid: int in tracked_ids:
		_expect(not is_instance_id_valid(nid), "Freed node instance id=%d cleanly" % nid)

	_expect(get_node_count() == _baseline_nodes,
		"SceneTree node count restored to baseline (%d == %d)" % [get_node_count(), _baseline_nodes])


func _force_cleanup_remaining() -> void:
	if _agent != null and is_instance_valid(_agent):
		if _agent.get_parent() != null:
			_agent.get_parent().remove_child(_agent)
		_agent.free()
	_agent = null

	if _room != null and is_instance_valid(_room):
		if _room.get_parent() != null:
			_room.get_parent().remove_child(_room)
		_room.free()
	_room = null

	if _district != null and is_instance_valid(_district):
		if _district.get_parent() != null:
			_district.get_parent().remove_child(_district)
		_district.free()
	_district = null
