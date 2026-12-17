extends Node3D

## The van and the outdoor cats are scenery, not duplicate simulated residents.
## The van follows the recessed road, yielding to walkers who approach its lane.
const Lighting = preload("res://scripts/world/TownLighting.gd")
const Shuttle = preload("res://assets/library/streets/postal_shuttle.glb")
const CatNames := ["奶糖", "芝麻", "小橘"]
const Perches := [
	[Vector3(-30.35, 0.065, 3.91), Vector3(-34.3, 0.0, 2.91), Vector3(-20.58, 0.01, -1.73)],
	[Vector3(-5.02, 0.0, 2.89), Vector3(7.49, 0.02, -2.15), Vector3(-9.43, 0.0, 2.7)],
	[Vector3(20.05, 0.08, -3.27), Vector3(33.12, 0.0, 2.85), Vector3(38.2, 0.0, -1.86)],
]
const Hints := [
	["住宅区的喷泉旁", "住宅区的南侧人行道", "森绿公寓旁"],
	["甜品店对面", "街心公园的凉亭旁", "便利店对面"],
	["学园喷泉旁", "游戏部宿舍对面", "学园樱花广场"],
]
const LIMIT := 41.45
const RADIUS := 0.60
const TURN := RADIUS * PI
const LOOP := LIMIT * 4.0 + TURN * 2.0
const STOPS := [9.0, 37.0, 68.0, 101.0, 126.0, 153.0]
var van: Node3D
var cats: Array[Node3D] = []
var wheels: Array[Node3D] = []
var _mats: Dictionary = {}
var _window: StandardMaterial3D
var _distance := 5.6
var _next_stop := 0
var _hold := 0.0
var _speed := 1.75
var _elapsed := 0.0
var _found := [-10.0, -10.0, -10.0]
var _day := -1


func build(lamps: StandardMaterial3D, spill: ShaderMaterial) -> void:
	van = Node3D.new()
	van.name = "MailVan"
	add_child(van)
	var body: Node3D = Shuttle.instantiate()
	van.add_child(body)
	var meshes := body.find_children("*", "MeshInstance3D", true, false)
	if body is MeshInstance3D:
		meshes.append(body)
	_window = StandardMaterial3D.new()
	_window.albedo_color = Color("#345266")
	_window.emission_enabled = true
	_window.emission = Color("#ffac59")
	for mesh: MeshInstance3D in meshes:
		for i in mesh.mesh.get_surface_count():
			var mat: StandardMaterial3D = mesh.get_active_material(i)
			match mat.resource_name:
				"Pigment":
					var paint: StandardMaterial3D = mat.duplicate()
					paint.vertex_color_use_as_albedo = true
					mesh.set_surface_override_material(i, paint)
				"TownGlass": mesh.set_surface_override_material(i, _window)
				"Lantern": mesh.set_surface_override_material(i, lamps)
	for side in [-1, 1]:
		Lighting.pool(van, spill, Vector3(2.1, 0.060, side * 0.33), Vector2(3.2, 1.25))
		for axle in [-0.97, 0.97]:
			var wheel := Node3D.new()
			van.add_child(wheel)
			wheel.position = Vector3(axle, 0.205, side * 0.51)
			wheels.append(wheel)
			for part in 2:
				var disc := CylinderMesh.new()
				disc.bottom_radius = 0.209 if part == 0 else 0.126
				disc.top_radius = disc.bottom_radius
				disc.height = 0.154 if part == 0 else 0.17
				var tyre := _shape(wheel, disc, Vector3.ZERO, "#293343" if part == 0 else "#ffe4a5")
				tyre.rotation.x = PI * 0.5
			_ball(wheel, Vector3(0.062, 0, 0.089 * side), Vector3.ONE * 0.06, "#ad7156")
	_place_van()
	for fur in ["#ffefe0", "#596478", "#eb9653"]:
		_make_cat(fur)
	_set_day(1)


func _place_van() -> void:
	var p := _distance
	var turn := 0.0
	if p <= LIMIT * 2.0:
		van.position.x = -LIMIT + p
		van.position.z = 0.4 - RADIUS
	elif p < LIMIT * 2.0 + TURN:
		turn = (p - LIMIT * 2.0) / RADIUS
		van.position.x = LIMIT + sin(turn) * RADIUS
		van.position.z = 0.4 - cos(turn) * RADIUS
	elif p <= LIMIT * 4.0 + TURN:
		turn = PI
		van.position.x = LIMIT * 3.0 + TURN - p
		van.position.z = 0.4 + RADIUS
	else:
		turn = PI + (p - LIMIT * 4.0 - TURN) / RADIUS
		van.position.x = -LIMIT + sin(turn) * RADIUS
		van.position.z = 0.4 - cos(turn) * RADIUS
	van.position.y = -0.025
	van.rotation.y = -turn


func _set_day(day: int) -> void:
	_day = day
	for i in cats.size():
		cats[i].position = Perches[i][(day - 1) % 3]


func advance(dt: float, day: int, lamps: float, walkers: Dictionary) -> void:
	if _day != day:
		_set_day(day)
	_elapsed += dt
	_window.emission_energy_multiplier = 0.78 * lamps
	var gap := fposmod(STOPS[_next_stop] - _distance, LOOP)
	_hold = maxf(0.0, _hold - dt)
	var target := minf(2.55, sqrt(5.0 * gap))
	if _hold > 0:
		target = 0.0
	for walker: ChibiAgent in walkers.values():
		var rel := van.to_local(walker.global_position)
		if rel.x > 0.0 and absf(rel.z) < 0.82:
			target = minf(target, maxf(0.0, (rel.x - 1.93) * 2.0))
	_speed = move_toward(_speed, target, dt * (4.5 if target < _speed else 1.56))
	var step := minf(gap, _speed * dt)
	_distance = fposmod(_distance + step, LOOP)
	if gap - step < 0.008:
		_next_stop = (_next_stop + 1) % STOPS.size()
		_hold = 2.6
		_speed = 0
	_place_van()
	for wheel in wheels:
		wheel.rotate_z(-step / 0.209)
	for i in cats.size():
		var cat := cats[i]
		var t := _elapsed + 3.7 * i
		var hop := maxf(0.0, 1.0 - (_elapsed - float(_found[i])) * 1.4)
		cat.position.y = Perches[i][(day - 1) % 3].y + sin(hop * PI) * 0.35
		var head := cat.get_node("Head") as Node3D
		head.rotation.y = sin(t * 1.34) * 0.42
		head.rotation.x = -0.37 + sin(t * 2.72) * 0.09
		var tail := cat.get_node("Tail") as Node3D
		tail.rotation.z = -0.84 + 0.48 * sin(t * 2.43)


func pick(cam: Camera3D, point: Vector2) -> int:
	for i in cats.size():
		var center := cats[i].global_position + Vector3.UP * 0.36
		if cam.is_position_in_frustum(center):
			var projected := cam.unproject_position(center)
			var radius := projected.distance_to(cam.unproject_position(center + Vector3.RIGHT * 0.51))
			if point.distance_to(projected) < maxf(radius, 18.0):
				return i
	return -1


func pet(index: int) -> void:
	_found[index] = _elapsed


func _make_cat(fur: String) -> void:
	var cat := Node3D.new()
	cat.name = CatNames[cats.size()]
	add_child(cat)
	cats.append(cat)
	_ball(cat, Vector3(0, 0.24, -0.06), Vector3(0.48,0.51,0.54), fur)
	for side in [-1,1]:
		_ball(cat, Vector3(0.128 * side, 0.079, 0.134), Vector3(0.18,0.15,0.23), "#fff4dc")
	var head := Node3D.new()
	head.name = "Head"
	head.position = Vector3(0,0.505,0.103)
	cat.add_child(head)
	_ball(head, Vector3.ZERO, Vector3(0.58,0.49,0.46), fur)
	for side in [-1,1]:
		var ear := CylinderMesh.new()
		ear.radial_segments = 5
		ear.bottom_radius = 0.117
		ear.top_radius = 0.014
		ear.height = 0.235
		var tip := _shape(head, ear, Vector3(0.168 * side,0.23,0), fur)
		tip.rotation.z = -side * 0.32
		_ball(head, Vector3(0.11 * side,0,0.21), Vector3(0.063,0.089,0.042), "#2b2032")
		_ball(head, Vector3(0.057 * side,-0.076,0.222), Vector3(0.13,0.095,0.058), "#fff6d9")
	_ball(head, Vector3(0,-0.049,0.254), Vector3(0.06,0.045,0.043), "#bd6343")
	_ball(cat, Vector3(0,0.34,0.108), Vector3(0.47,0.12,0.37), "#c9433f")
	var tail := Node3D.new()
	tail.name = "Tail"
	tail.position = Vector3(0.09,0.14,-0.23)
	cat.add_child(tail)
	_ball(tail, Vector3(0,0.204,0), Vector3(0.12,0.54,0.115), fur)
	_ball(tail, Vector3(0,0.43,0), Vector3(0.13,0.22,0.132), "#ffdec2")


func _ball(parent: Node3D, pos: Vector3, dimensions: Vector3, color: String) -> void:
	var mesh := SphereMesh.new()
	mesh.radial_segments = 10
	mesh.rings = 5
	_shape(parent, mesh, pos, color).scale = dimensions


func _shape(parent: Node3D, mesh: Mesh, pos: Vector3, color: String) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.position = pos
	if not _mats.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(color)
		mat.roughness = 0.86
		_mats[color] = mat
	piece.material_override = _mats[color]
	parent.add_child(piece)
	return piece
