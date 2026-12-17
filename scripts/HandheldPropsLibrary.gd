class_name HandheldPropsLibrary
extends RefCounted

## Reusable static 3D factory for chibi handheld micro-props.
## Every prop is returned hidden (`visible = false`) with its local origin at the
## natural hand-grip pivot so any ChibiAgent can attach and track it directly.


static func create_phone_prop() -> Node3D:
	var prop: Node3D = Node3D.new()
	prop.name = "PhoneProp"
	prop.visible = false

	var body_mi: MeshInstance3D = MeshInstance3D.new()
	body_mi.name = "PhoneBody"
	var body_box: BoxMesh = BoxMesh.new()
	body_box.size = Vector3(0.088, 0.142, 0.015)
	body_mi.mesh = body_box
	var body_mat: StandardMaterial3D = _make_mat(Color("#8AC4F2"), 0.55, 0.0, 0.25)
	body_mi.material_override = body_mat
	prop.add_child(body_mi)

	var cam_mi: MeshInstance3D = MeshInstance3D.new()
	cam_mi.name = "PhoneCameraBump"
	var cam_box: BoxMesh = BoxMesh.new()
	cam_box.size = Vector3(0.028, 0.032, 0.004)
	cam_mi.mesh = cam_box
	cam_mi.position = Vector3(0.022, 0.044, 0.0085)
	cam_mi.material_override = _make_mat(Color("#72AFE0"), 0.48, 0.0, 0.30)
	prop.add_child(cam_mi)

	var scr_mi: MeshInstance3D = MeshInstance3D.new()
	scr_mi.name = "PhoneScreen"
	var scr_box: BoxMesh = BoxMesh.new()
	scr_box.size = Vector3(0.074, 0.124, 0.006)
	scr_mi.mesh = scr_box
	scr_mi.position = Vector3(0.0, 0.0, -0.008)
	var scr_mat: StandardMaterial3D = StandardMaterial3D.new()
	scr_mat.albedo_color = Color("#D8F3FF")
	scr_mat.roughness = 0.35
	scr_mat.emission_enabled = true
	scr_mat.emission = Color("#A8E0FF")
	scr_mat.emission_energy_multiplier = 1.65
	scr_mi.material_override = scr_mat
	prop.add_child(scr_mi)

	var scr_light: OmniLight3D = OmniLight3D.new()
	scr_light.name = "PhoneScreenLight"
	scr_light.position = Vector3(0.0, 0.02, -0.05)
	scr_light.light_color = Color("#B5E4FF")
	scr_light.light_energy = 0.42
	scr_light.omni_range = 1.1
	scr_light.shadow_enabled = false
	prop.add_child(scr_light)

	return prop


static func create_snack_pudding_prop() -> Node3D:
	var prop: Node3D = Node3D.new()
	prop.name = "SnackProp"
	prop.visible = false

	var plate_mi: MeshInstance3D = MeshInstance3D.new()
	plate_mi.name = "Plate"
	var plate_cyl: CylinderMesh = CylinderMesh.new()
	plate_cyl.bottom_radius = 0.060
	plate_cyl.top_radius = 0.074
	plate_cyl.height = 0.014
	plate_cyl.radial_segments = 24
	plate_mi.mesh = plate_cyl
	plate_mi.material_override = _make_mat(Color("#FAF7F2"), 0.55, 0.0, 0.28)
	prop.add_child(plate_mi)

	var pud_mi: MeshInstance3D = MeshInstance3D.new()
	pud_mi.name = "PuddingBody"
	var pud_cyl: CylinderMesh = CylinderMesh.new()
	pud_cyl.bottom_radius = 0.048
	pud_cyl.top_radius = 0.036
	pud_cyl.height = 0.058
	pud_cyl.radial_segments = 24
	pud_mi.mesh = pud_cyl
	pud_mi.position = Vector3(0.0, 0.034, 0.0)
	pud_mi.material_override = _make_mat(Color("#F9DA78"), 0.52, 0.0, 0.25)
	prop.add_child(pud_mi)

	var car_mi: MeshInstance3D = MeshInstance3D.new()
	car_mi.name = "CaramelCap"
	var car_cyl: CylinderMesh = CylinderMesh.new()
	car_cyl.bottom_radius = 0.038
	car_cyl.top_radius = 0.032
	car_cyl.height = 0.015
	car_cyl.radial_segments = 24
	car_mi.mesh = car_cyl
	car_mi.position = Vector3(0.0, 0.064, 0.0)
	car_mi.material_override = _make_mat(Color("#9E5329"), 0.45, 0.0, 0.34)
	prop.add_child(car_mi)

	return prop


static func create_silver_spoon_prop() -> Node3D:
	var prop: Node3D = Node3D.new()
	prop.name = "SpoonProp"
	prop.visible = false

	var metal_mat: StandardMaterial3D = _make_mat(Color("#E8ECF2"), 0.25, 0.78, 0.55)

	var handle_mi: MeshInstance3D = MeshInstance3D.new()
	handle_mi.name = "SpoonHandle"
	var handle_cyl: CylinderMesh = CylinderMesh.new()
	handle_cyl.bottom_radius = 0.005
	handle_cyl.top_radius = 0.005
	handle_cyl.height = 0.11
	handle_cyl.radial_segments = 14
	handle_mi.mesh = handle_cyl
	handle_mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	handle_mi.position = Vector3(0.045, 0.0, 0.0)
	handle_mi.material_override = metal_mat
	prop.add_child(handle_mi)

	var bowl_mi: MeshInstance3D = MeshInstance3D.new()
	bowl_mi.name = "SpoonBowl"
	var bowl_sph: SphereMesh = SphereMesh.new()
	bowl_sph.radius = 0.016
	bowl_sph.height = 0.022
	bowl_sph.radial_segments = 16
	bowl_sph.rings = 8
	bowl_mi.mesh = bowl_sph
	bowl_mi.scale = Vector3(1.15, 0.45, 0.85)
	bowl_mi.position = Vector3(0.10, 0.0, 0.0)
	bowl_mi.material_override = metal_mat
	prop.add_child(bowl_mi)

	return prop


static func create_study_pencil_prop() -> Node3D:
	var prop: Node3D = Node3D.new()
	prop.name = "StudyPencilProp"
	prop.visible = false

	# Grip origin at y = 0.0; graphite tip points toward -Y, eraser toward +Y
	var shaft_mi: MeshInstance3D = MeshInstance3D.new()
	shaft_mi.name = "PencilShaft"
	var shaft_cyl: CylinderMesh = CylinderMesh.new()
	shaft_cyl.bottom_radius = 0.0065
	shaft_cyl.top_radius = 0.0065
	shaft_cyl.height = 0.112
	shaft_cyl.radial_segments = 6
	shaft_mi.mesh = shaft_cyl
	shaft_mi.position = Vector3(0.0, 0.026, 0.0)
	shaft_mi.material_override = _make_mat(Color("#F2A699"), 0.72, 0.0, 0.22)
	prop.add_child(shaft_mi)

	var wood_mi: MeshInstance3D = MeshInstance3D.new()
	wood_mi.name = "PencilWoodCone"
	var wood_cyl: CylinderMesh = CylinderMesh.new()
	wood_cyl.bottom_radius = 0.0018
	wood_cyl.top_radius = 0.0065
	wood_cyl.height = 0.022
	wood_cyl.radial_segments = 10
	wood_mi.mesh = wood_cyl
	wood_mi.position = Vector3(0.0, -0.041, 0.0)
	wood_mi.material_override = _make_mat(Color("#F0D5B2"), 0.84, 0.0, 0.18)
	prop.add_child(wood_mi)

	var tip_mi: MeshInstance3D = MeshInstance3D.new()
	tip_mi.name = "PencilTip"
	var tip_cyl: CylinderMesh = CylinderMesh.new()
	tip_cyl.bottom_radius = 0.0005
	tip_cyl.top_radius = 0.0019
	tip_cyl.height = 0.008
	tip_cyl.radial_segments = 8
	tip_mi.mesh = tip_cyl
	tip_mi.position = Vector3(0.0, -0.056, 0.0)
	tip_mi.material_override = _make_mat(Color("#3A3F4B"), 0.60, 0.0, 0.24)
	prop.add_child(tip_mi)

	var ferrule_mi: MeshInstance3D = MeshInstance3D.new()
	ferrule_mi.name = "PencilFerrule"
	var ferrule_cyl: CylinderMesh = CylinderMesh.new()
	ferrule_cyl.bottom_radius = 0.0068
	ferrule_cyl.top_radius = 0.0068
	ferrule_cyl.height = 0.012
	ferrule_cyl.radial_segments = 12
	ferrule_mi.mesh = ferrule_cyl
	ferrule_mi.position = Vector3(0.0, 0.088, 0.0)
	ferrule_mi.material_override = _make_mat(Color("#DFBE7A"), 0.35, 0.65, 0.45)
	prop.add_child(ferrule_mi)

	var eraser_mi: MeshInstance3D = MeshInstance3D.new()
	eraser_mi.name = "PencilEraser"
	var eraser_cyl: CylinderMesh = CylinderMesh.new()
	eraser_cyl.bottom_radius = 0.0064
	eraser_cyl.top_radius = 0.0062
	eraser_cyl.height = 0.014
	eraser_cyl.radial_segments = 12
	eraser_mi.mesh = eraser_cyl
	eraser_mi.position = Vector3(0.0, 0.101, 0.0)
	eraser_mi.material_override = _make_mat(Color("#F7B7C4"), 0.85, 0.0, 0.16)
	prop.add_child(eraser_mi)

	return prop


static func create_tea_mug_prop() -> Node3D:
	var prop: Node3D = Node3D.new()
	prop.name = "TeaMugProp"
	prop.visible = false

	var ceramic_mat: StandardMaterial3D = _make_mat(Color("#FAF6EE"), 0.56, 0.0, 0.28)

	var body_mi: MeshInstance3D = MeshInstance3D.new()
	body_mi.name = "MugBody"
	var body_cyl: CylinderMesh = CylinderMesh.new()
	body_cyl.bottom_radius = 0.035
	body_cyl.top_radius = 0.039
	body_cyl.height = 0.072
	body_cyl.radial_segments = 22
	body_mi.mesh = body_cyl
	body_mi.position = Vector3(0.0, -0.001, 0.0)
	body_mi.material_override = ceramic_mat
	prop.add_child(body_mi)

	var rim_mi: MeshInstance3D = MeshInstance3D.new()
	rim_mi.name = "MugRim"
	var rim_torus: TorusMesh = TorusMesh.new()
	rim_torus.inner_radius = 0.032
	rim_torus.outer_radius = 0.040
	rim_torus.rings = 22
	rim_torus.ring_segments = 10
	rim_mi.mesh = rim_torus
	rim_mi.position = Vector3(0.0, 0.037, 0.0)
	rim_mi.material_override = ceramic_mat
	prop.add_child(rim_mi)

	var handle_mi: MeshInstance3D = MeshInstance3D.new()
	handle_mi.name = "MugHandle"
	var handle_torus: TorusMesh = TorusMesh.new()
	handle_torus.inner_radius = 0.015
	handle_torus.outer_radius = 0.024
	handle_torus.rings = 16
	handle_torus.ring_segments = 10
	handle_mi.mesh = handle_torus
	handle_mi.position = Vector3(0.036, 0.0, 0.0)
	handle_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	handle_mi.material_override = ceramic_mat
	prop.add_child(handle_mi)

	var tea_mi: MeshInstance3D = MeshInstance3D.new()
	tea_mi.name = "MugTea"
	var tea_cyl: CylinderMesh = CylinderMesh.new()
	tea_cyl.bottom_radius = 0.033
	tea_cyl.top_radius = 0.033
	tea_cyl.height = 0.004
	tea_cyl.radial_segments = 20
	tea_mi.mesh = tea_cyl
	tea_mi.position = Vector3(0.0, 0.036, 0.0)
	tea_mi.material_override = _make_mat(Color("#B87A4B"), 0.34, 0.0, 0.36)
	prop.add_child(tea_mi)

	return prop


static func create_open_book_prop() -> Node3D:
	var prop: Node3D = Node3D.new()
	prop.name = "OpenBookProp"
	prop.visible = false

	var cover_mat: StandardMaterial3D = _make_mat(Color("#6EB5E8"), 0.72, 0.0, 0.22)
	var page_mat: StandardMaterial3D = _make_mat(Color("#FAF5E8"), 0.88, 0.0, 0.14)
	var ribbon_mat: StandardMaterial3D = _make_mat(Color("#F2889B"), 0.80, 0.0, 0.18)

	var spine_mi: MeshInstance3D = MeshInstance3D.new()
	spine_mi.name = "BookSpine"
	var spine_box: BoxMesh = BoxMesh.new()
	spine_box.size = Vector3(0.024, 0.148, 0.014)
	spine_mi.mesh = spine_box
	spine_mi.position = Vector3(0.0, 0.0, 0.008)
	spine_mi.material_override = cover_mat
	prop.add_child(spine_mi)

	var cov_l_mi: MeshInstance3D = MeshInstance3D.new()
	cov_l_mi.name = "BookCoverL"
	var cov_box: BoxMesh = BoxMesh.new()
	cov_box.size = Vector3(0.098, 0.150, 0.006)
	cov_l_mi.mesh = cov_box
	cov_l_mi.position = Vector3(-0.052, 0.0, 0.002)
	cov_l_mi.rotation_degrees = Vector3(0.0, 22.0, 0.0)
	cov_l_mi.material_override = cover_mat
	prop.add_child(cov_l_mi)

	var cov_r_mi: MeshInstance3D = MeshInstance3D.new()
	cov_r_mi.name = "BookCoverR"
	cov_r_mi.mesh = cov_box
	cov_r_mi.position = Vector3(0.052, 0.0, 0.002)
	cov_r_mi.rotation_degrees = Vector3(0.0, -22.0, 0.0)
	cov_r_mi.material_override = cover_mat
	prop.add_child(cov_r_mi)

	var page_l_mi: MeshInstance3D = MeshInstance3D.new()
	page_l_mi.name = "BookPagesL"
	var page_box: BoxMesh = BoxMesh.new()
	page_box.size = Vector3(0.090, 0.138, 0.012)
	page_l_mi.mesh = page_box
	page_l_mi.position = Vector3(-0.048, 0.0, -0.005)
	page_l_mi.rotation_degrees = Vector3(0.0, 22.0, 0.0)
	page_l_mi.material_override = page_mat
	prop.add_child(page_l_mi)

	var page_r_mi: MeshInstance3D = MeshInstance3D.new()
	page_r_mi.name = "BookPagesR"
	page_r_mi.mesh = page_box
	page_r_mi.position = Vector3(0.048, 0.0, -0.005)
	page_r_mi.rotation_degrees = Vector3(0.0, -22.0, 0.0)
	page_r_mi.material_override = page_mat
	prop.add_child(page_r_mi)

	var rib_mi: MeshInstance3D = MeshInstance3D.new()
	rib_mi.name = "BookBookmark"
	var rib_box: BoxMesh = BoxMesh.new()
	rib_box.size = Vector3(0.010, 0.042, 0.004)
	rib_mi.mesh = rib_box
	rib_mi.position = Vector3(0.010, -0.082, -0.006)
	rib_mi.material_override = ribbon_mat
	prop.add_child(rib_mi)

	return prop


static func create_gamepad_prop() -> Node3D:
	var prop: Node3D = Node3D.new()
	prop.name = "GamepadProp"
	prop.visible = false

	var shell_mat: StandardMaterial3D = _make_mat(Color("#F4F7FC"), 0.48, 0.0, 0.30)
	var cyan_mat: StandardMaterial3D = _make_mat(Color("#4EC5F1"), 0.46, 0.0, 0.32)
	var pink_mat: StandardMaterial3D = _make_mat(Color("#FF6B9D"), 0.46, 0.0, 0.32)
	var dark_mat: StandardMaterial3D = _make_mat(Color("#323A48"), 0.55, 0.0, 0.25)

	var body_mi: MeshInstance3D = MeshInstance3D.new()
	body_mi.name = "GamepadBody"
	var body_box: BoxMesh = BoxMesh.new()
	body_box.size = Vector3(0.132, 0.032, 0.072)
	body_mi.mesh = body_box
	body_mi.material_override = shell_mat
	prop.add_child(body_mi)

	var grip_l_mi: MeshInstance3D = MeshInstance3D.new()
	grip_l_mi.name = "GamepadGripL"
	var grip_box: BoxMesh = BoxMesh.new()
	grip_box.size = Vector3(0.036, 0.030, 0.048)
	grip_l_mi.mesh = grip_box
	grip_l_mi.position = Vector3(-0.054, -0.004, -0.034)
	grip_l_mi.rotation_degrees = Vector3(0.0, 16.0, 0.0)
	grip_l_mi.material_override = cyan_mat
	prop.add_child(grip_l_mi)

	var grip_r_mi: MeshInstance3D = MeshInstance3D.new()
	grip_r_mi.name = "GamepadGripR"
	grip_r_mi.mesh = grip_box
	grip_r_mi.position = Vector3(0.054, -0.004, -0.034)
	grip_r_mi.rotation_degrees = Vector3(0.0, -16.0, 0.0)
	grip_r_mi.material_override = pink_mat
	prop.add_child(grip_r_mi)

	var stick_l_mi: MeshInstance3D = MeshInstance3D.new()
	stick_l_mi.name = "GamepadStickL"
	var stick_cyl: CylinderMesh = CylinderMesh.new()
	stick_cyl.bottom_radius = 0.011
	stick_cyl.top_radius = 0.013
	stick_cyl.height = 0.014
	stick_cyl.radial_segments = 12
	stick_l_mi.mesh = stick_cyl
	stick_l_mi.position = Vector3(-0.032, 0.021, 0.006)
	stick_l_mi.material_override = dark_mat
	prop.add_child(stick_l_mi)

	var btn_r_mi: MeshInstance3D = MeshInstance3D.new()
	btn_r_mi.name = "GamepadButtonsR"
	var btn_cyl: CylinderMesh = CylinderMesh.new()
	btn_cyl.bottom_radius = 0.010
	btn_cyl.top_radius = 0.010
	btn_cyl.height = 0.010
	btn_cyl.radial_segments = 12
	btn_r_mi.mesh = btn_cyl
	btn_r_mi.position = Vector3(0.034, 0.020, 0.006)
	btn_r_mi.material_override = pink_mat
	prop.add_child(btn_r_mi)

	return prop


static func create_umbrella_prop(canopy_color: Color = Color("#7EC4F8")) -> Node3D:
	var prop: Node3D = Node3D.new()
	prop.name = "UmbrellaProp"
	prop.visible = false

	var silver_mat: StandardMaterial3D = _make_mat(Color("#EDF1F7"), 0.28, 0.72, 0.52)
	var wood_mat: StandardMaterial3D = _make_mat(Color("#B8845A"), 0.76, 0.0, 0.20)
	var lace_mat: StandardMaterial3D = _make_mat(Color("#FFFDF9"), 0.86, 0.0, 0.14)
	var canopy_mat: StandardMaterial3D = _make_mat(_soften_umbrella_color(canopy_color), 0.54, 0.0, 0.26)
	canopy_mat.resource_name = "UmbrellaCanopyMat"
	canopy_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	prop.set_meta("canopy_material", canopy_mat)

	# Grip origin at y = 0.0; shaft extends upward (+Y) 0.78m so canopy clears head & halo by ~0.15m.
	var shaft_mi: MeshInstance3D = MeshInstance3D.new()
	shaft_mi.name = "UmbrellaShaft"
	var shaft_cyl: CylinderMesh = CylinderMesh.new()
	shaft_cyl.bottom_radius = 0.008
	shaft_cyl.top_radius = 0.0075
	shaft_cyl.height = 0.78
	shaft_cyl.radial_segments = 10
	shaft_mi.mesh = shaft_cyl
	shaft_mi.position = Vector3(0.0, 0.38, 0.0)
	shaft_mi.material_override = silver_mat
	shaft_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(shaft_mi)

	# Warm wood grip sleeve & J-hook base below the palm pivot
	var grip_mi: MeshInstance3D = MeshInstance3D.new()
	grip_mi.name = "UmbrellaGrip"
	var grip_cyl: CylinderMesh = CylinderMesh.new()
	grip_cyl.bottom_radius = 0.013
	grip_cyl.top_radius = 0.013
	grip_cyl.height = 0.10
	grip_cyl.radial_segments = 12
	grip_mi.mesh = grip_cyl
	grip_mi.position = Vector3(0.0, -0.01, 0.0)
	grip_mi.material_override = wood_mat
	grip_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(grip_mi)

	var j_bot_mi: MeshInstance3D = MeshInstance3D.new()
	j_bot_mi.name = "UmbrellaJHookBottom"
	var j_bot_cyl: CylinderMesh = CylinderMesh.new()
	j_bot_cyl.bottom_radius = 0.012
	j_bot_cyl.top_radius = 0.012
	j_bot_cyl.height = 0.048
	j_bot_cyl.radial_segments = 10
	j_bot_mi.mesh = j_bot_cyl
	j_bot_mi.position = Vector3(0.0, -0.062, -0.020)
	j_bot_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	j_bot_mi.material_override = wood_mat
	j_bot_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(j_bot_mi)

	var j_tip_mi: MeshInstance3D = MeshInstance3D.new()
	j_tip_mi.name = "UmbrellaJHookTip"
	var j_tip_cyl: CylinderMesh = CylinderMesh.new()
	j_tip_cyl.bottom_radius = 0.0115
	j_tip_cyl.top_radius = 0.0115
	j_tip_cyl.height = 0.036
	j_tip_cyl.radial_segments = 10
	j_tip_mi.mesh = j_tip_cyl
	j_tip_mi.position = Vector3(0.0, -0.046, -0.040)
	j_tip_mi.material_override = wood_mat
	j_tip_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(j_tip_mi)

	var runner_mi: MeshInstance3D = MeshInstance3D.new()
	runner_mi.name = "UmbrellaRunner"
	var runner_cyl: CylinderMesh = CylinderMesh.new()
	runner_cyl.bottom_radius = 0.015
	runner_cyl.top_radius = 0.015
	runner_cyl.height = 0.022
	runner_cyl.radial_segments = 10
	runner_mi.mesh = runner_cyl
	runner_mi.position = Vector3(0.0, 0.55, 0.0)
	runner_mi.material_override = silver_mat
	runner_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(runner_mi)

	# 12-sided rounded umbrella canopy dome (rim at y = 0.595, crown at y = 0.785)
	var canopy_mi: MeshInstance3D = MeshInstance3D.new()
	canopy_mi.name = "UmbrellaCanopy"
	var canopy_cyl: CylinderMesh = CylinderMesh.new()
	canopy_cyl.top_radius = 0.04
	canopy_cyl.bottom_radius = 0.48
	canopy_cyl.height = 0.19
	canopy_cyl.radial_segments = 12
	canopy_cyl.cap_bottom = false
	canopy_mi.mesh = canopy_cyl
	canopy_mi.position = Vector3(0.0, 0.69, 0.0)
	canopy_mi.material_override = canopy_mat
	canopy_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(canopy_mi)

	# Fine white lace trim ring around canopy edge
	var lace_mi: MeshInstance3D = MeshInstance3D.new()
	lace_mi.name = "UmbrellaLaceTrim"
	var lace_torus: TorusMesh = TorusMesh.new()
	lace_torus.inner_radius = 0.468
	lace_torus.outer_radius = 0.490
	lace_torus.rings = 12
	lace_torus.ring_segments = 8
	lace_mi.mesh = lace_torus
	lace_mi.position = Vector3(0.0, 0.596, 0.0)
	lace_mi.material_override = lace_mat
	lace_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(lace_mi)

	# Silver finial bead crowning the umbrella tip
	var finial_mi: MeshInstance3D = MeshInstance3D.new()
	finial_mi.name = "UmbrellaFinial"
	var finial_sph: SphereMesh = SphereMesh.new()
	finial_sph.radius = 0.018
	finial_sph.height = 0.036
	finial_sph.radial_segments = 12
	finial_sph.rings = 8
	finial_mi.mesh = finial_sph
	finial_mi.position = Vector3(0.0, 0.796, 0.0)
	finial_mi.material_override = silver_mat
	finial_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(finial_mi)

	return prop


static func tint_umbrella_prop(prop: Node3D, canopy_color: Color) -> void:
	if prop == null:
		return
	var softened: Color = _soften_umbrella_color(canopy_color)
	if prop.has_meta("canopy_material"):
		var raw_mat: Variant = prop.get_meta("canopy_material")
		if raw_mat is StandardMaterial3D:
			(raw_mat as StandardMaterial3D).albedo_color = softened
			return
	var canopy_node: Node = prop.get_node_or_null("UmbrellaCanopy")
	if canopy_node is MeshInstance3D:
		var mat: Material = (canopy_node as MeshInstance3D).material_override
		if mat is StandardMaterial3D:
			(mat as StandardMaterial3D).albedo_color = softened


static func _soften_umbrella_color(canopy_color: Color) -> Color:
	return canopy_color.lerp(Color("#FFF8F2"), 0.25)


static func create_guitar_prop(body_color: Color = Color("#7A4988")) -> Node3D:
	var prop: Node3D = Node3D.new()
	prop.name = "GuitarProp"
	prop.visible = false

	var body_mat: StandardMaterial3D = _make_mat(body_color, 0.36, 0.08, 0.42)
	var guard_mat: StandardMaterial3D = _make_mat(Color("#FAF7F2"), 0.42, 0.0, 0.30)
	var maple_mat: StandardMaterial3D = _make_mat(Color("#E6C69A"), 0.62, 0.0, 0.22)
	var fret_mat: StandardMaterial3D = _make_mat(Color("#47352D"), 0.70, 0.0, 0.18)
	var dark_hw_mat: StandardMaterial3D = _make_mat(Color("#2D323D"), 0.44, 0.25, 0.34)
	var chrome_mat: StandardMaterial3D = _make_mat(Color("#E8EEF5"), 0.22, 0.82, 0.58)

	# Streamlined double-bout miniature electric bass body centered near right-hand strum zone;
	# neck extends along +X toward left fretting hand, front face is +Z.
	var lower_bout: MeshInstance3D = MeshInstance3D.new()
	lower_bout.name = "GuitarLowerBout"
	var lower_cyl: CylinderMesh = CylinderMesh.new()
	lower_cyl.bottom_radius = 0.092
	lower_cyl.top_radius = 0.092
	lower_cyl.height = 0.028
	lower_cyl.radial_segments = 20
	lower_bout.mesh = lower_cyl
	lower_bout.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	lower_bout.scale = Vector3(1.12, 1.0, 0.96)
	lower_bout.position = Vector3(-0.072, -0.008, 0.0)
	lower_bout.material_override = body_mat
	lower_bout.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(lower_bout)

	var upper_bout: MeshInstance3D = MeshInstance3D.new()
	upper_bout.name = "GuitarUpperBout"
	var upper_cyl: CylinderMesh = CylinderMesh.new()
	upper_cyl.bottom_radius = 0.068
	upper_cyl.top_radius = 0.068
	upper_cyl.height = 0.028
	upper_cyl.radial_segments = 18
	upper_bout.mesh = upper_cyl
	upper_bout.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	upper_bout.scale = Vector3(1.06, 1.0, 0.94)
	upper_bout.position = Vector3(0.026, 0.014, 0.0)
	upper_bout.material_override = body_mat
	upper_bout.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(upper_bout)

	var waist_mi: MeshInstance3D = MeshInstance3D.new()
	waist_mi.name = "GuitarWaist"
	var waist_box: BoxMesh = BoxMesh.new()
	waist_box.size = Vector3(0.115, 0.116, 0.028)
	waist_mi.mesh = waist_box
	waist_mi.position = Vector3(-0.024, 0.002, 0.0)
	waist_mi.material_override = body_mat
	waist_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(waist_mi)

	var horn_mi: MeshInstance3D = MeshInstance3D.new()
	horn_mi.name = "GuitarUpperHorn"
	var horn_cap: CapsuleMesh = CapsuleMesh.new()
	horn_cap.radius = 0.017
	horn_cap.height = 0.064
	horn_mi.mesh = horn_cap
	horn_mi.rotation_degrees = Vector3(0.0, 0.0, -72.0)
	horn_mi.position = Vector3(0.062, 0.056, 0.0)
	horn_mi.material_override = body_mat
	horn_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(horn_mi)

	# Pearl-white contoured pickguard
	var guard_mi: MeshInstance3D = MeshInstance3D.new()
	guard_mi.name = "GuitarPickguard"
	var guard_cyl: CylinderMesh = CylinderMesh.new()
	guard_cyl.bottom_radius = 0.060
	guard_cyl.top_radius = 0.060
	guard_cyl.height = 0.005
	guard_cyl.radial_segments = 18
	guard_mi.mesh = guard_cyl
	guard_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	guard_mi.scale = Vector3(1.24, 1.0, 0.82)
	guard_mi.position = Vector3(-0.006, -0.014, 0.015)
	guard_mi.material_override = guard_mat
	guard_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(guard_mi)

	# Dual bass pickups & chrome bridge
	for p_idx: int in range(2):
		var pu_mi: MeshInstance3D = MeshInstance3D.new()
		pu_mi.name = "GuitarPickup_%d" % p_idx
		var pu_box: BoxMesh = BoxMesh.new()
		pu_box.size = Vector3(0.016, 0.044, 0.009)
		pu_mi.mesh = pu_box
		pu_mi.position = Vector3(-0.036 + float(p_idx) * 0.044, 0.004, 0.018)
		pu_mi.material_override = dark_hw_mat
		pu_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		prop.add_child(pu_mi)

	var bridge_mi: MeshInstance3D = MeshInstance3D.new()
	bridge_mi.name = "GuitarBridge"
	var bridge_box: BoxMesh = BoxMesh.new()
	bridge_box.size = Vector3(0.022, 0.048, 0.008)
	bridge_mi.mesh = bridge_box
	bridge_mi.position = Vector3(-0.098, 0.004, 0.017)
	bridge_mi.material_override = chrome_mat
	bridge_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(bridge_mi)

	# Long slender bass neck & rosewood fretboard
	var neck_mi: MeshInstance3D = MeshInstance3D.new()
	neck_mi.name = "GuitarNeck"
	var neck_box: BoxMesh = BoxMesh.new()
	neck_box.size = Vector3(0.285, 0.026, 0.014)
	neck_mi.mesh = neck_box
	neck_mi.position = Vector3(0.205, 0.004, 0.004)
	neck_mi.material_override = maple_mat
	neck_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(neck_mi)

	var fret_mi: MeshInstance3D = MeshInstance3D.new()
	fret_mi.name = "GuitarFretboard"
	var fret_box: BoxMesh = BoxMesh.new()
	fret_box.size = Vector3(0.278, 0.023, 0.005)
	fret_mi.mesh = fret_box
	fret_mi.position = Vector3(0.202, 0.004, 0.013)
	fret_mi.material_override = fret_mat
	fret_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(fret_mi)

	# 4 fine silver bass strings spanning bridge to headstock nut
	var string_box: BoxMesh = BoxMesh.new()
	string_box.size = Vector3(0.435, 0.0018, 0.0018)
	for s_idx: int in range(4):
		var str_mi: MeshInstance3D = MeshInstance3D.new()
		str_mi.name = "GuitarString_%d" % s_idx
		str_mi.mesh = string_box
		var y_off: float = -0.0075 + float(s_idx) * 0.005
		str_mi.position = Vector3(0.122, 0.004 + y_off, 0.0185)
		str_mi.material_override = chrome_mat
		str_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		prop.add_child(str_mi)

	# Sculpted headstock + 4 silver tuning pegs along top edge
	var head_mi: MeshInstance3D = MeshInstance3D.new()
	head_mi.name = "GuitarHeadstock"
	var head_box: BoxMesh = BoxMesh.new()
	head_box.size = Vector3(0.088, 0.036, 0.014)
	head_mi.mesh = head_box
	head_mi.position = Vector3(0.386, 0.009, 0.004)
	head_mi.rotation_degrees = Vector3(0.0, 0.0, 6.0)
	head_mi.material_override = maple_mat
	head_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(head_mi)

	var peg_cyl: CylinderMesh = CylinderMesh.new()
	peg_cyl.bottom_radius = 0.0042
	peg_cyl.top_radius = 0.0056
	peg_cyl.height = 0.016
	peg_cyl.radial_segments = 10
	for k_idx: int in range(4):
		var peg_mi: MeshInstance3D = MeshInstance3D.new()
		peg_mi.name = "GuitarTuningPeg_%d" % k_idx
		peg_mi.mesh = peg_cyl
		peg_mi.position = Vector3(0.354 + float(k_idx) * 0.019, 0.031 + float(k_idx) * 0.0015, 0.004)
		peg_mi.material_override = chrome_mat
		peg_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		prop.add_child(peg_mi)

	return prop


static func create_paintbrush_prop() -> Node3D:
	var prop: Node3D = Node3D.new()
	prop.name = "PaintbrushProp"
	prop.visible = false

	# Grip origin at y = 0.0; painted bristle tip points toward +Y
	var wood_mi: MeshInstance3D = MeshInstance3D.new()
	wood_mi.name = "BrushHandle"
	var wood_cyl: CylinderMesh = CylinderMesh.new()
	wood_cyl.bottom_radius = 0.0042
	wood_cyl.top_radius = 0.0068
	wood_cyl.height = 0.145
	wood_cyl.radial_segments = 12
	wood_mi.mesh = wood_cyl
	wood_mi.position = Vector3(0.0, 0.008, 0.0)
	wood_mi.material_override = _make_mat(Color("#D8A674"), 0.72, 0.0, 0.22)
	wood_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(wood_mi)

	var ferrule_mi: MeshInstance3D = MeshInstance3D.new()
	ferrule_mi.name = "BrushFerrule"
	var ferrule_cyl: CylinderMesh = CylinderMesh.new()
	ferrule_cyl.bottom_radius = 0.0070
	ferrule_cyl.top_radius = 0.0066
	ferrule_cyl.height = 0.022
	ferrule_cyl.radial_segments = 12
	ferrule_mi.mesh = ferrule_cyl
	ferrule_mi.position = Vector3(0.0, 0.091, 0.0)
	ferrule_mi.material_override = _make_mat(Color("#E2E8F0"), 0.26, 0.78, 0.54)
	ferrule_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(ferrule_mi)

	var bristle_mi: MeshInstance3D = MeshInstance3D.new()
	bristle_mi.name = "BrushBristleBase"
	var bristle_cyl: CylinderMesh = CylinderMesh.new()
	bristle_cyl.bottom_radius = 0.0065
	bristle_cyl.top_radius = 0.0048
	bristle_cyl.height = 0.016
	bristle_cyl.radial_segments = 12
	bristle_mi.mesh = bristle_cyl
	bristle_mi.position = Vector3(0.0, 0.110, 0.0)
	bristle_mi.material_override = _make_mat(Color("#3C3A45"), 0.78, 0.0, 0.16)
	bristle_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(bristle_mi)

	var tip_mi: MeshInstance3D = MeshInstance3D.new()
	tip_mi.name = "BrushCobaltTip"
	var tip_cyl: CylinderMesh = CylinderMesh.new()
	tip_cyl.bottom_radius = 0.0048
	tip_cyl.top_radius = 0.0008
	tip_cyl.height = 0.020
	tip_cyl.radial_segments = 12
	tip_mi.mesh = tip_cyl
	tip_mi.position = Vector3(0.0, 0.128, 0.0)
	tip_mi.material_override = _make_mat(Color("#2F6CE5"), 0.36, 0.0, 0.34)
	tip_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(tip_mi)

	return prop


static func create_paint_palette_prop() -> Node3D:
	var prop: Node3D = Node3D.new()
	prop.name = "PaintPaletteProp"
	prop.visible = false

	# Oval natural wood palette cradled horizontally in the left palm
	var board_mi: MeshInstance3D = MeshInstance3D.new()
	board_mi.name = "PaletteBoard"
	var board_cyl: CylinderMesh = CylinderMesh.new()
	board_cyl.bottom_radius = 0.078
	board_cyl.top_radius = 0.078
	board_cyl.height = 0.010
	board_cyl.radial_segments = 24
	board_mi.mesh = board_cyl
	board_mi.scale = Vector3(1.24, 1.0, 0.90)
	board_mi.material_override = _make_mat(Color("#DFB889"), 0.74, 0.0, 0.20)
	board_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(board_mi)

	var thumb_ring_mi: MeshInstance3D = MeshInstance3D.new()
	thumb_ring_mi.name = "PaletteThumbRing"
	var thumb_torus: TorusMesh = TorusMesh.new()
	thumb_torus.inner_radius = 0.011
	thumb_torus.outer_radius = 0.017
	thumb_torus.rings = 14
	thumb_torus.ring_segments = 8
	thumb_ring_mi.mesh = thumb_torus
	thumb_ring_mi.position = Vector3(-0.044, 0.003, -0.022)
	thumb_ring_mi.material_override = _make_mat(Color("#C69B6A"), 0.78, 0.0, 0.18)
	thumb_ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(thumb_ring_mi)

	# 5 pastel pigment dabs arranged cleanly along the outer arc
	var dab_colors: Array[Color] = [
		Color("#F59AB4"),
		Color("#FAD96B"),
		Color("#75D69E"),
		Color("#62B8F6"),
		Color("#B28DF0"),
	]
	var dab_offsets: Array[Vector3] = [
		Vector3(-0.046, 0.008, 0.028),
		Vector3(-0.008, 0.008, 0.046),
		Vector3(0.036, 0.008, 0.038),
		Vector3(0.062, 0.008, 0.008),
		Vector3(0.052, 0.008, -0.028),
	]
	var dab_sph: SphereMesh = SphereMesh.new()
	dab_sph.radius = 0.014
	dab_sph.height = 0.014
	dab_sph.radial_segments = 14
	dab_sph.rings = 8
	for idx: int in range(dab_colors.size()):
		var dab_mi: MeshInstance3D = MeshInstance3D.new()
		dab_mi.name = "PalettePigment_%d" % idx
		dab_mi.mesh = dab_sph
		dab_mi.position = dab_offsets[idx]
		dab_mi.scale = Vector3(1.0, 0.45, 1.0)
		dab_mi.material_override = _make_mat(dab_colors[idx], 0.42, 0.0, 0.30)
		dab_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		prop.add_child(dab_mi)

	return prop


static func create_wrench_prop() -> Node3D:
	var prop: Node3D = Node3D.new()
	prop.name = "WrenchProp"
	prop.visible = false

	var metal_mat: StandardMaterial3D = _make_mat(Color("#CFD8E3"), 0.28, 0.70, 0.52)
	var accent_mat: StandardMaterial3D = _make_mat(Color("#A8B7C9"), 0.34, 0.60, 0.46)

	# Grip origin at y = 0.0; open jaw points toward +Y
	var shaft_mi: MeshInstance3D = MeshInstance3D.new()
	shaft_mi.name = "WrenchShaft"
	var shaft_cap: CapsuleMesh = CapsuleMesh.new()
	shaft_cap.radius = 0.010
	shaft_cap.height = 0.160
	shaft_mi.mesh = shaft_cap
	shaft_mi.scale = Vector3(1.15, 1.0, 0.58)
	shaft_mi.position = Vector3(0.0, 0.015, 0.0)
	shaft_mi.material_override = metal_mat
	shaft_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(shaft_mi)

	var jaw_base_mi: MeshInstance3D = MeshInstance3D.new()
	jaw_base_mi.name = "WrenchJawBase"
	var jaw_base_cyl: CylinderMesh = CylinderMesh.new()
	jaw_base_cyl.bottom_radius = 0.022
	jaw_base_cyl.top_radius = 0.022
	jaw_base_cyl.height = 0.012
	jaw_base_cyl.radial_segments = 16
	jaw_base_mi.mesh = jaw_base_cyl
	jaw_base_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	jaw_base_mi.position = Vector3(0.0, 0.095, 0.0)
	jaw_base_mi.material_override = metal_mat
	jaw_base_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(jaw_base_mi)

	var prong_box: BoxMesh = BoxMesh.new()
	prong_box.size = Vector3(0.010, 0.026, 0.012)
	for side_i: int in range(2):
		var side_sign: float = -1.0 if side_i == 0 else 1.0
		var prong_mi: MeshInstance3D = MeshInstance3D.new()
		prong_mi.name = "WrenchJawProng_%d" % side_i
		prong_mi.mesh = prong_box
		prong_mi.position = Vector3(side_sign * 0.014, 0.114, 0.0)
		prong_mi.rotation_degrees = Vector3(0.0, 0.0, -side_sign * 10.0)
		prong_mi.material_override = metal_mat
		prong_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		prop.add_child(prong_mi)

	var ring_mi: MeshInstance3D = MeshInstance3D.new()
	ring_mi.name = "WrenchTailRing"
	var ring_torus: TorusMesh = TorusMesh.new()
	ring_torus.inner_radius = 0.008
	ring_torus.outer_radius = 0.017
	ring_torus.rings = 14
	ring_torus.ring_segments = 8
	ring_mi.mesh = ring_torus
	ring_mi.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	ring_mi.position = Vector3(0.0, -0.068, 0.0)
	ring_mi.material_override = accent_mat
	ring_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(ring_mi)

	return prop


static func create_shopping_basket_prop() -> Node3D:
	var prop: Node3D = Node3D.new()
	prop.name = "ShoppingBasketProp"
	prop.visible = false

	# Grip origin at y = 0.0 (top handle bar); Angel 24 sky-blue miniature basket hangs below (-Y)
	var blue_mat: StandardMaterial3D = _make_mat(Color("#4DB9F5"), 0.46, 0.0, 0.28)
	var rim_mat: StandardMaterial3D = _make_mat(Color("#F6FAFF"), 0.44, 0.0, 0.26)
	var handle_mat: StandardMaterial3D = _make_mat(Color("#3896D6"), 0.42, 0.0, 0.30)
	var snack_box_mat: StandardMaterial3D = _make_mat(Color("#FF9CB6"), 0.56, 0.0, 0.22)
	var drink_mat: StandardMaterial3D = _make_mat(Color("#7EE1FA"), 0.32, 0.0, 0.38)
	var bread_mat: StandardMaterial3D = _make_mat(Color("#F0B96A"), 0.72, 0.0, 0.18)

	# Carry handle arch (top bar passes through local origin)
	var top_bar_mi: MeshInstance3D = MeshInstance3D.new()
	top_bar_mi.name = "BasketHandleTop"
	var top_cyl: CylinderMesh = CylinderMesh.new()
	top_cyl.bottom_radius = 0.007
	top_cyl.top_radius = 0.007
	top_cyl.height = 0.156
	top_cyl.radial_segments = 10
	top_bar_mi.mesh = top_cyl
	top_bar_mi.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	top_bar_mi.material_override = handle_mat
	top_bar_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(top_bar_mi)

	var strut_cyl: CylinderMesh = CylinderMesh.new()
	strut_cyl.bottom_radius = 0.0055
	strut_cyl.top_radius = 0.0055
	strut_cyl.height = 0.118
	strut_cyl.radial_segments = 8
	for side_i: int in range(2):
		var side_sign: float = -1.0 if side_i == 0 else 1.0
		var strut_mi: MeshInstance3D = MeshInstance3D.new()
		strut_mi.name = "BasketHandleStrut_%d" % side_i
		strut_mi.mesh = strut_cyl
		strut_mi.position = Vector3(side_sign * 0.078, -0.056, 0.0)
		strut_mi.rotation_degrees = Vector3(0.0, 0.0, side_sign * 7.0)
		strut_mi.material_override = handle_mat
		strut_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		prop.add_child(strut_mi)

	# Open-top Angel 24 basket base + 4 perimeter walls + white top rim collar
	var base_mi: MeshInstance3D = MeshInstance3D.new()
	base_mi.name = "BasketBase"
	var base_box: BoxMesh = BoxMesh.new()
	base_box.size = Vector3(0.168, 0.012, 0.122)
	base_mi.mesh = base_box
	base_mi.position = Vector3(0.0, -0.222, 0.0)
	base_mi.material_override = blue_mat
	base_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(base_mi)

	var fb_wall_box: BoxMesh = BoxMesh.new()
	fb_wall_box.size = Vector3(0.174, 0.106, 0.010)
	for z_i: int in range(2):
		var z_sign: float = -1.0 if z_i == 0 else 1.0
		var wall_mi: MeshInstance3D = MeshInstance3D.new()
		wall_mi.name = "BasketWallFB_%d" % z_i
		wall_mi.mesh = fb_wall_box
		wall_mi.position = Vector3(0.0, -0.168, z_sign * 0.058)
		wall_mi.material_override = blue_mat
		wall_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		prop.add_child(wall_mi)

	var lr_wall_box: BoxMesh = BoxMesh.new()
	lr_wall_box.size = Vector3(0.010, 0.106, 0.122)
	for x_i: int in range(2):
		var x_sign: float = -1.0 if x_i == 0 else 1.0
		var wall_mi: MeshInstance3D = MeshInstance3D.new()
		wall_mi.name = "BasketWallLR_%d" % x_i
		wall_mi.mesh = lr_wall_box
		wall_mi.position = Vector3(x_sign * 0.084, -0.168, 0.0)
		wall_mi.material_override = blue_mat
		wall_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		prop.add_child(wall_mi)

	# Crisp white Angel 24 rim accent strips
	var rim_fb_box: BoxMesh = BoxMesh.new()
	rim_fb_box.size = Vector3(0.184, 0.014, 0.014)
	for z_i: int in range(2):
		var z_sign: float = -1.0 if z_i == 0 else 1.0
		var rim_mi: MeshInstance3D = MeshInstance3D.new()
		rim_mi.name = "BasketRimFB_%d" % z_i
		rim_mi.mesh = rim_fb_box
		rim_mi.position = Vector3(0.0, -0.114, z_sign * 0.060)
		rim_mi.material_override = rim_mat
		rim_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		prop.add_child(rim_mi)

	var rim_lr_box: BoxMesh = BoxMesh.new()
	rim_lr_box.size = Vector3(0.014, 0.014, 0.130)
	for x_i: int in range(2):
		var x_sign: float = -1.0 if x_i == 0 else 1.0
		var rim_mi: MeshInstance3D = MeshInstance3D.new()
		rim_mi.name = "BasketRimLR_%d" % x_i
		rim_mi.mesh = rim_lr_box
		rim_mi.position = Vector3(x_sign * 0.086, -0.114, 0.0)
		rim_mi.material_override = rim_mat
		rim_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		prop.add_child(rim_mi)

	# Cute miniature groceries peeking out of the basket: snack box, drink bottle, golden pastry
	var snack_mi: MeshInstance3D = MeshInstance3D.new()
	snack_mi.name = "BasketSnackBox"
	var snack_box: BoxMesh = BoxMesh.new()
	snack_box.size = Vector3(0.056, 0.086, 0.036)
	snack_mi.mesh = snack_box
	snack_mi.position = Vector3(-0.042, -0.158, -0.012)
	snack_mi.rotation_degrees = Vector3(4.0, 12.0, 8.0)
	snack_mi.material_override = snack_box_mat
	snack_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(snack_mi)

	var bottle_mi: MeshInstance3D = MeshInstance3D.new()
	bottle_mi.name = "BasketDrinkBottle"
	var bottle_cyl: CylinderMesh = CylinderMesh.new()
	bottle_cyl.bottom_radius = 0.018
	bottle_cyl.top_radius = 0.015
	bottle_cyl.height = 0.096
	bottle_cyl.radial_segments = 14
	bottle_mi.mesh = bottle_cyl
	bottle_mi.position = Vector3(0.042, -0.152, -0.010)
	bottle_mi.rotation_degrees = Vector3(-5.0, 0.0, -7.0)
	bottle_mi.material_override = drink_mat
	bottle_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(bottle_mi)

	var cap_mi: MeshInstance3D = MeshInstance3D.new()
	cap_mi.name = "BasketDrinkCap"
	var cap_cyl: CylinderMesh = CylinderMesh.new()
	cap_cyl.bottom_radius = 0.010
	cap_cyl.top_radius = 0.010
	cap_cyl.height = 0.014
	cap_cyl.radial_segments = 10
	cap_mi.mesh = cap_cyl
	cap_mi.position = Vector3(0.048, -0.098, -0.014)
	cap_mi.material_override = rim_mat
	cap_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(cap_mi)

	var bun_mi: MeshInstance3D = MeshInstance3D.new()
	bun_mi.name = "BasketBakeryBun"
	var bun_sph: SphereMesh = SphereMesh.new()
	bun_sph.radius = 0.030
	bun_sph.height = 0.042
	bun_sph.radial_segments = 14
	bun_sph.rings = 8
	bun_mi.mesh = bun_sph
	bun_mi.position = Vector3(0.002, -0.148, 0.022)
	bun_mi.scale = Vector3(1.12, 0.72, 0.92)
	bun_mi.material_override = bread_mat
	bun_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	prop.add_child(bun_mi)

	return prop


static func _make_mat(
	albedo: Color,
	roughness: float = 0.72,
	metallic: float = 0.0,
	spec: float = 0.22
) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = roughness
	mat.metallic = metallic
	mat.metallic_specular = spec
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	return mat
