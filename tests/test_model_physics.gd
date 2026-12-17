extends SceneTree

const WALK_FLOOR_Z: float = 1.72
var _room: RoomBuilder
var _actors: Array[ChibiAgent] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_room = RoomBuilder.new()
	root.add_child(_room)
	_room.build_room()
	await _physics_frames(4)
	var sections: Array[Callable] = [
		_test_desk_garment_clearance, _test_imported_models, _test_residents_pass, _test_blocked_route,
		_test_drag_and_floor_drop, _test_furniture_drop, _test_cursor_release, _test_moving_parts,
		_test_sofa_slots, _test_furniture_mesh_fallback, _test_sleep_hit_volume, _test_ray_entry,
	]
	var count: int = 0
	for test: Callable in sections:
		var passed: bool = await test.call()
		_clear_actors()
		if not passed:
			root.remove_child(_room)
			_room.free()
			quit(1)
			return
		count += 1
		print("[MODEL_PHYSICS] PASS %s" % test.get_method())
	root.remove_child(_room)
	_room.free()
	print("[MODEL_PHYSICS] %d/%d PASS" % [count, sections.size()])
	quit(0)


func _test_imported_models() -> bool:
	var profiles: Array[ChibiProfile] = [
		ChibiProfile.create_ako_dress_default(), ChibiProfile.create_ako_uniform(),
		ChibiProfile.create_hina_dress(), ChibiProfile.create_hoshino_default(),
		ChibiProfile.create_custom({"character_id": "taller_resident", "display_name": "测试住户",
			"glb_path": "res://assets/characters/chibi.glb", "target_body_height": 1.38}),
	]
	var radii: Array[float] = []
	for profile: ChibiProfile in profiles:
		var model: ChibiAgent = _add_actor(profile, Vector3(-0.80 + 0.4 * radii.size(), 0.0, WALK_FLOOR_Z))
		await _physics_frames(2)
		var radius: float = model.get_body_collision_radius()
		var body: CapsuleShape3D = model.body_collider.shape as CapsuleShape3D
		if not _check(model.loaded_mesh_count > 0 and model.motion_rig != null and radius >= 0.19 and body.height > radius * 2.0
				and model.collision_layer == ChibiAgent.RESIDENT_COLLISION_LAYER and model.body_collider.position.y - body.height * 0.5 > 0.0,
				"%s must produce a body capsule above the floor" % profile.character_id):
			return false
		radii.append(radius)
		root.remove_child(model)
		_actors.erase(model)
		model.free()
	return _check(radii[-1] > radii[-2] * 1.20, "A taller future profile must automatically use a wider physical envelope")


func _test_residents_pass() -> bool:
	var first: ChibiAgent = _add_actor(ChibiProfile.create_ako_dress_default(), Vector3(-1.20, 0.0, WALK_FLOOR_Z))
	var other: ChibiAgent = _add_actor(ChibiProfile.create_hina_dress(), Vector3(0.0, 0.0, WALK_FLOOR_Z))
	await _physics_frames(4)
	var reached: Array[String] = []
	first.arrived_at_target.connect(func(id: String, _act: String) -> void: reached.append(id))
	first.move_to(Vector3(1.15, 0.0, WALK_FLOOR_Z), Vector3.RIGHT, "Room", "wander")
	var minimum: float = INF
	for frame: int in range(110):
		await physics_frame
		minimum = minf(minimum, first.global_position.distance_to(other.global_position))
		if not reached.is_empty():
			break
	var limit: float = first.get_body_collision_radius() + other.get_body_collision_radius()
	print("[MODEL_PHYSICS] Walking minimum center clearance %.3fm, radii sum %.3fm" % [minimum, limit])
	return _check(minimum >= limit - 0.012 and reached == ["Room"],
		"Residents should walk around each other without overlapping, then reach the destination")


func _test_blocked_route() -> bool:
	var actor: ChibiAgent = _add_actor(ChibiProfile.create_ako_uniform(), Vector3(0.95, 0.0, 0.70))
	var desk: InteractableFurniture = _room.get_furniture("Desk_01")
	var wall: StaticBody3D = StaticBody3D.new()
	var collider: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(7.0, 2.1, 0.18)
	collider.shape = shape
	wall.position = Vector3(0.0, 1.05, -0.05)
	wall.add_child(collider)
	_room.add_child(wall)
	await _physics_frames(3)
	var finished: Array[String] = []
	actor.navigation_failed.connect(func(id: String, _act: String) -> void: finished.append("blocked " + id))
	actor.arrived_at_target.connect(func(id: String, _act: String) -> void: finished.append("arrived " + id))
	var moved: bool = actor.move_to_furniture(desk, "study")
	var took_slot: bool = desk.get_occupant_ids() == [actor.agent_id]
	await _until(func() -> bool: return not finished.is_empty(), 180)
	var passed: bool = moved and took_slot and finished == ["blocked Desk_01"] and desk.has_free_slot()
	passed = passed and actor.global_position.z >= actor.get_body_collision_radius() + 0.025
	_room.remove_child(wall)
	wall.free()
	return _check(passed, "A blocker inserted after navigation baking must stop the capsule, report failure and release the reserved desk")


func _test_drag_and_floor_drop() -> bool:
	var actor: ChibiAgent = _add_actor(ChibiProfile.create_hoshino_default(), Vector3(1.35, 0.0, -0.52))
	var fridge: InteractableFurniture = _room.get_furniture("Fridge_01")
	await _physics_frames(3)
	actor.begin_gentle_pickup()
	var clear_during_carry: bool = true
	for frame: int in range(135):
		actor.update_gentle_drag(fridge.global_position, 1.0 / 60.0)
		clear_during_carry = clear_during_carry and not _overlaps(actor, fridge.collider_body)
		await physics_frame
	var hover_height: float = actor.global_position.y
	var over_fridge: bool = Vector2(actor.global_position.x, actor.global_position.z).distance_to(
		Vector2(fridge.global_position.x, fridge.global_position.z)) < 0.20
	var callbacks: Array[Dictionary] = []
	var expected: Dictionary = actor.end_gentle_drop(null, "", fridge.global_position,
		func(result: Dictionary) -> void: callbacks.append(result))
	var delayed: bool = callbacks.is_empty()
	var clear_during_landing: bool = true
	for frame: int in range(170):
		await physics_frame
		clear_during_landing = clear_during_landing and not _overlaps(actor, fridge.collider_body)
		if not callbacks.is_empty():
			break
	print("[MODEL_PHYSICS] Fridge hover foot height %.3fm, clearance maintained %s" % [hover_height, clear_during_carry and clear_during_landing])
	return _check(clear_during_carry and clear_during_landing and hover_height > 1.70 and over_fridge and delayed
		and callbacks.size() == 1 and callbacks[0]["dropped_on"] == "Floor" and expected["dropped_on"] == "Floor"
		and absf(actor.global_position.y) < 0.015 and actor.collision_layer == ChibiAgent.RESIDENT_COLLISION_LAYER,
		"Dragging over the fridge and releasing must keep the capsule clear and report only a completed floor landing")


func _test_furniture_drop() -> bool:
	var desk: InteractableFurniture = _room.get_furniture("Desk_01")
	var other: ChibiAgent = _add_actor(ChibiProfile.create_ako_dress_default(), Vector3(1.7, 0.0, 0.85))
	var actor: ChibiAgent = _add_actor(ChibiProfile.create_hina_dress(), Vector3(0.35, 0.0, 0.90))
	await _physics_frames(3)
	desk.claim_slot(other.agent_id)
	actor.begin_gentle_pickup()
	var first_result: Array[Dictionary] = []
	actor.end_gentle_drop(desk, "study", Vector3(1.1, 0.0, -1.02), func(result: Dictionary) -> void: first_result.append(result))
	if not _check(await _until(func() -> bool: return not first_result.is_empty(), 100)
			and first_result[0]["dropped_on"] == "Floor" and desk.get_occupant_ids() == [other.agent_id],
			"Dropping on a full desk must fall back to a clear floor without stealing a slot"):
		desk.release_slot(other.agent_id)
		return false
	desk.release_slot(other.agent_id)
	actor.begin_gentle_pickup()
	var accepted: Array[Dictionary] = []
	actor.end_gentle_drop(desk, "study", Vector3.INF, func(result: Dictionary) -> void: accepted.append(result))
	var waiting: bool = accepted.is_empty() and desk.get_occupant_ids() == [actor.agent_id]
	if not _check(waiting and await _until(func() -> bool: return not accepted.is_empty(), 100)
			and accepted[0]["dropped_on"] == desk.furniture_id and actor.get_engaged_furniture() == desk,
			"A valid drop must reserve the correct desk and only confirm after reaching its approach point"):
		return false
	actor.set_idle()
	var remained_reserved: bool = desk.get_occupant_ids() == [actor.agent_id]
	var freed: bool = await _until(func() -> bool: return desk.has_free_slot(), 100)
	return _check(remained_reserved and freed, "A dismount must reserve the chair until the resident is clear")


func _test_moving_parts() -> bool:
	var fridge: InteractableFurniture = _room.get_furniture("Fridge_01")
	var desk: InteractableFurniture = _room.get_furniture("Desk_01")
	var door: MeshInstance3D = fridge.model_root.find_child("FridgeUpperDoor", true, false) as MeshInstance3D
	var chair: MeshInstance3D = desk.model_root.find_child("ChairBack", true, false) as MeshInstance3D
	var door_proxy: AnimatableBody3D = door.get_node("MovingCollider") as AnimatableBody3D
	var chair_proxy: AnimatableBody3D = chair.get_node("MovingCollider") as AnimatableBody3D
	fridge.close_fridge_door(0.0)
	desk.slide_desk_chair(false, 0.0)
	await _physics_frames(2)
	var door_start: Vector3 = door.to_global(door.get_aabb().get_center())
	var chair_start: Vector3 = chair.to_global(chair.get_aabb().get_center())
	fridge.open_fridge_door(0.15)
	desk.slide_desk_chair(true, 0.15)
	await _physics_frames(28)
	var door_open: Vector3 = door.to_global(door.get_aabb().get_center())
	var chair_out: Vector3 = chair.to_global(chair.get_aabb().get_center())
	var moves: bool = door_open.distance_to(door_start) > 0.35 and chair_out.distance_to(chair_start) > 0.19
	moves = moves and _part_collides_at(door_open, door_proxy) and _part_collides_at(chair_out, chair_proxy)
	fridge.close_fridge_door(0.15)
	desk.slide_desk_chair(false, 0.15)
	await _physics_frames(28)
	return _check(moves and _part_collides_at(door_start, door_proxy) and _part_collides_at(chair_start, chair_proxy)
		and not _part_collides_at(door_open, door_proxy) and not _part_collides_at(chair_out, chair_proxy),
		"Door and chair collision must follow the animated parts and clear the previous footprint")


func _test_cursor_release() -> bool:
	var actor: ChibiAgent = _add_actor(ChibiProfile.create_ako_uniform(), Vector3(1.45, 0.0, 0.45))
	var camera_rig: CameraRig = CameraRig.new()
	root.add_child(camera_rig)
	var controller: PlayerInteractionController = PlayerInteractionController.new()
	controller.setup(camera_rig, _room, null)
	root.add_child(controller)
	await _physics_frames(3)
	var fridge: InteractableFurniture = _room.get_furniture("Fridge_01")
	var desk: InteractableFurniture = _room.get_furniture("Desk_01")
	var dropped: Array[String] = []
	controller.agent_dropped_on_furniture.connect(func(_agent: ChibiAgent, furn: InteractableFurniture, _act: String) -> void:
		dropped.append(furn.furniture_id)
	)
	controller._begin_drag_for_agent(actor)
	controller._update_drop_furniture_preview(desk.global_position)
	var had_stale_preview: bool = controller._drop_target_furniture == desk
	controller._handle_lmb_released(camera_rig.camera.unproject_position(fridge.global_position))
	await _until(func() -> bool: return not dropped.is_empty(), 140)
	var passed: bool = had_stale_preview and dropped == [fridge.furniture_id] and desk.has_free_slot()
	root.remove_child(controller)
	controller.free()
	root.remove_child(camera_rig)
	camera_rig.free()
	return _check(passed, "A fast mouse release must use its own coordinates and not the previous furniture highlight")


func _test_sofa_slots() -> bool:
	var sofa: InteractableFurniture = _room.get_furniture("Sofa_01")
	var left: ChibiAgent = _add_actor(ChibiProfile.create_ako_dress_default(), Vector3(-1.15, 0.0, 1.35))
	var right: ChibiAgent = _add_actor(ChibiProfile.create_hoshino_default(), Vector3(-0.95, 0.0, 0.22))
	await _physics_frames(3)
	left.arrived_at_target.connect(func(_target: String, action: String) -> void: left.enter_furniture_interaction(sofa, action))
	right.arrived_at_target.connect(func(_target: String, action: String) -> void: right.enter_furniture_interaction(sofa, action))
	var reserved: bool = left.move_to_furniture(sofa, "rest") and right.move_to_furniture(sofa, "play_phone")
	reserved = reserved and sofa.get_occupant_ids() == [left.agent_id, right.agent_id] and not sofa.has_free_slot()
	var seated: bool = await _until(func() -> bool:
		return left._interaction_pose_mode == "sofa_drink_tea" and right._interaction_pose_mode == "play_phone", 260)
	if not _check(reserved and seated and left.global_position.distance_to(right.global_position) > 0.60,
			"Concurrent approaches must keep their reserved cushions and seat different residents"):
		return false
	var mug: Node3D = sofa.model_root.find_child("TableMug", true, false) as Node3D
	var right_cushion: Node3D = sofa.model_root.find_child("SeatCushionR", true, false) as Node3D
	await _physics_frames(42)
	var compressed: float = right_cushion.scale.y
	if not _check(not mug.visible and left.tea_mug_prop.visible and right.phone_prop.visible,
			"Only the left resident holds the shared mug while the other resident uses her phone"):
		return false
	var foot_positions: Array[Vector3] = []
	var skel: Skeleton3D = right.motion_rig.get_skeleton()
	right.motion_rig.modification_processed.connect(func() -> void:
		for bone: String in ["Bip001 L Foot", "Bip001 R Foot"]:
			var index: int = skel.find_bone(bone)
			if index >= 0:
				foot_positions.append(sofa.to_local(skel.to_global(skel.get_bone_global_pose(index).origin)))
	, CONNECT_ONE_SHOT)
	await process_frame
	await process_frame
	if not _check(foot_positions.size() == 2 and foot_positions.all(func(foot: Vector3) -> bool:
		return foot.z > 0.416 and foot.y < 0.423), "Hoshino's boots should hang in front of the cushion instead of cutting through its edge"):
		return false
	print("[MODEL_PHYSICS] Hoshino feet relative to the sofa %s" % [foot_positions])
	var carried: ChibiAgent = _add_actor(ChibiProfile.create_ako_uniform(), Vector3(-0.55, 0.0, 0.20))
	var head: Dictionary = right.get_head_hit_sphere()
	var head_center: Vector3 = head["center"]
	await _physics_frames(2)
	carried.begin_gentle_pickup()
	var free_of_seated_pose: bool = true
	for frame: int in range(115):
		carried.update_gentle_drag(head_center, 1.0 / 60.0)
		free_of_seated_pose = free_of_seated_pose and not _overlaps(carried, right._pose_body)
		await physics_frame
	var feet: Vector3 = carried.global_position
	if not _check(right._pose_body.collision_layer == ChibiAgent.RESIDENT_COLLISION_LAYER and free_of_seated_pose
			and Vector2(feet.x - head_center.x, feet.z - head_center.z).length() < 0.17
			and feet.y > head_center.y + float(head["radius"]) - 0.07,
			"Dragging over an occupied seat must clear the seated resident's pose as well as the sofa"):
		return false
	left.set_idle()
	await _until(func() -> bool: return sofa.get_occupant_ids() == [right.agent_id], 90)
	return _check(mug.visible and not left.tea_mug_prop.visible and right.phone_prop.visible and is_equal_approx(right_cushion.scale.y, compressed),
		"The mug must return when the left resident leaves while the right cushion and phone stay active")


func _test_furniture_mesh_fallback() -> bool:
	var fixture: InteractableFurniture = InteractableFurniture.new()
	var loaded: bool = fixture.setup("FutureDesk", "新家具", "res://assets/furniture/desk.glb",
		PackedStringArray(["study"]), [], Vector3.ZERO, Vector3.ZERO, 0.0, "sit_desk")
	var shape: CollisionShape3D = fixture.collider_body.get_child(0) as CollisionShape3D if loaded else null
	var box: BoxShape3D = shape.shape as BoxShape3D if shape != null else null
	var passed: bool = box != null and box.size.x > 1.0 and box.size.y > 0.8 and box.size.z > 0.9
	fixture.free()
	return _check(passed, "Future furniture without an explicit collision spec must get a box fitted to its visible mesh")


func _test_desk_garment_clearance() -> bool:
	var desk: InteractableFurniture = _room.get_furniture("Desk_01")
	var actor: ChibiAgent = _add_actor(ChibiProfile.create_ako_dress_default(), desk.get_interact_global_position())
	await _physics_frames(3)
	actor.enter_furniture_interaction(desk, "study")
	if not _check(await _until(func() -> bool: return actor._interaction_pose_mode == "desk_write", 125), "Dress Ako must reach the normal writing pose"):
		return false
	await _physics_frames(42)
	var results: Array[int] = []
	var seat: MeshInstance3D = desk.get_seat_surface(0)
	for sample: int in range(5):
		actor.motion_rig.modification_processed.connect(func() -> void:
			results.append(_count_garment_vertices_inside_seat(actor, seat))
		, CONNECT_ONE_SHOT)
		await _physics_frames(7)
	print("[MODEL_PHYSICS] Fully skinned skirt vertices inside the desk cushion %s" % [results])
	return _check(results.size() == 5 and results.all(func(count: int) -> bool: return count == 0),
		"The seated dress must clear the chair cushion across the writing motion")


func _count_garment_vertices_inside_seat(actor: ChibiAgent, seat: MeshInstance3D) -> int:
	var skel: Skeleton3D = actor.motion_rig.get_skeleton()
	var into_seat: Transform3D = seat.global_transform.affine_inverse() * skel.global_transform
	var bounds: AABB = seat.get_aabb().grow(-0.007)
	var count: int = 0
	for child: Node in actor.model_instance.find_children("*Body*", "MeshInstance3D", true, false):
		var mesh: MeshInstance3D = child as MeshInstance3D
		if not mesh.is_visible_in_tree() or mesh.skin == null:
			continue
		var bind_poses: Array[Transform3D] = []
		var is_garment: Array[bool] = []
		for bind: int in mesh.skin.get_bind_count():
			var bone: int = mesh.skin.get_bind_bone(bind)
			if bone < 0:
				bone = skel.find_bone(mesh.skin.get_bind_name(bind))
			bind_poses.append(skel.get_bone_global_pose(bone) * mesh.skin.get_bind_pose(bind))
			is_garment.append(skel.get_bone_name(bone).contains("dress"))
		var arrays: Array = mesh.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var binds: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var stride: int = floori(float(binds.size()) / float(vertices.size()))
		for vertex: int in vertices.size():
			var posed: Vector3 = Vector3.ZERO
			var garment_weight: float = 0.0
			for influence: int in range(vertex * stride, (vertex + 1) * stride):
				var bind: int = binds[influence]
				var weight: float = weights[influence]
				posed += (bind_poses[bind] * vertices[vertex]) * weight
				if is_garment[bind]:
					garment_weight += weight
			if garment_weight > 0.5 and bounds.has_point(into_seat * posed):
				count += 1
	return count


func _test_sleep_hit_volume() -> bool:
	var bed: InteractableFurniture = _room.get_furniture("Bed_01")
	var actor: ChibiAgent = _add_actor(ChibiProfile.create_hina_dress(), bed.get_interact_global_position())
	await _physics_frames(3)
	var interacted: bool = actor.enter_furniture_interaction(bed, "sleep")
	var asleep: bool = await _until(func() -> bool: return actor._interaction_pose_mode == "sleep_bed", 160)
	await _physics_frames(28)
	var body: Dictionary = actor.get_body_hit_aabb_or_capsule()
	var axis: Vector3 = body["p1"] - body["p0"]
	var current_height: float = actor.global_position.y
	actor.begin_gentle_pickup()
	return _check(interacted and asleep and Vector2(axis.x, axis.z).length() > absf(axis.y) * 2.0
		and actor.is_being_held and actor.global_position.y >= current_height and not _overlaps(actor, bed.collider_body)
		and bed.has_free_slot(), "A sleeping resident must have a horizontal pose hit volume and lift up clear of the bed")


func _test_ray_entry() -> bool:
	var input_controller: PlayerInteractionController = PlayerInteractionController.new()
	var lateral: float = input_controller._ray_intersects_capsule(Vector3(-2.0, 0.5, 0.0), Vector3.RIGHT,
		Vector3.ZERO, Vector3.UP, 0.25)
	var down: float = input_controller._ray_intersects_capsule(Vector3(0.0, 3.0, 0.0), Vector3.DOWN,
		Vector3.ZERO, Vector3.UP, 0.25)
	var miss: float = input_controller._ray_intersects_capsule(Vector3(-2.0, 1.6, 0.0), Vector3.RIGHT,
		Vector3.ZERO, Vector3.UP, 0.25)
	input_controller.free()
	return _check(is_equal_approx(lateral, 1.75) and is_equal_approx(down, 1.75) and miss < 0.0,
		"Pointer picking should rank the first physical entry distance, including along the capsule axis")


func _add_actor(profile: ChibiProfile, at: Vector3) -> ChibiAgent:
	var agent: ChibiAgent = ChibiAgent.new()
	agent.character_profile = profile
	agent.agent_id = profile.character_id
	agent.position = at
	root.add_child(agent)
	_actors.append(agent)
	return agent


func _clear_actors() -> void:
	for agent: ChibiAgent in _actors:
		root.remove_child(agent)
		agent.free()
	_actors.clear()


func _overlaps(agent: ChibiAgent, target: CollisionObject3D) -> bool:
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = agent.body_collider.shape
	query.transform = agent.body_collider.global_transform
	query.exclude = [agent.get_rid()]
	for hit: Dictionary in _room.get_world_3d().direct_space_state.intersect_shape(query):
		if hit.get("collider") == target:
			return true
	return false


func _part_collides_at(point: Vector3, target: CollisionObject3D) -> bool:
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	var shape: SphereShape3D = SphereShape3D.new()
	shape.radius = 0.012
	query.shape = shape
	query.transform.origin = point
	query.collision_mask = InteractableFurniture.MOVING_COLLISION_LAYER
	for hit: Dictionary in _room.get_world_3d().direct_space_state.intersect_shape(query):
		if hit.get("collider") == target:
			return true
	return false


func _physics_frames(count: int) -> void:
	for frame: int in range(count):
		await physics_frame


func _until(predicate: Callable, max_frames: int) -> bool:
	for frame: int in range(max_frames):
		if predicate.call():
			return true
		await physics_frame
	return predicate.call()


func _check(condition: bool, message: String) -> bool:
	if not condition:
		printerr("[MODEL_PHYSICS] FAIL %s" % message)
	return condition
