extends RefCounted

## Mobile leaves reuse the same meshes as the static preview. Update just
## the affected transforms, even when all 24 northern lots have been opened.
const Rails=preload("res://scripts/settlement/view/FarmRails.gd")
const Motion=preload("res://scripts/settlement/view/GateMotion.gd")
var leaves:Array=[]
var batches:Dictionary={}
var container:Node3D
var preview:=false
var check_in:=0.

func clear() -> void:
	leaves.clear()
	batches.clear()
	container=null
	preview=false
	check_in=0.

func build(world,parent:Node3D,trace=null) -> void:
	clear()
	container=parent
	preview=trace!=null
	var rails:=Rails.town_rails(world.town,world.zone,leaves,trace)
	world._instances(parent,"fence",rails)
	var grouped:={}
	for gate:Dictionary in leaves:
		var kind:String=gate.asset
		if not grouped.has(kind):grouped[kind]=[]
		gate.index=grouped[kind].size()
		if preview and gate.vehicle:gate.amount=1.
		grouped[kind].append(Rails.transform(gate))
	for kind:String in grouped:
		var models:=[]
		for part:Array in world._prototype(parent,kind):
			var local:Transform3D=part[1]
			var stream:=MultiMesh.new()
			stream.mesh=part[0]
			stream.transform_format=MultiMesh.TRANSFORM_3D
			stream.instance_count=grouped[kind].size()
			for i in stream.instance_count:stream.set_instance_transform(i,grouped[kind][i]*local)
			var instance:=MultiMeshInstance3D.new()
			instance.name=kind
			instance.multimesh=stream
			parent.add_child(instance)
			models.append([stream,local])
		batches[kind]=models

func update(delta:float,world) -> void:
	if leaves.is_empty() or not is_instance_valid(container) or not container.is_visible_in_tree():return
	check_in-=delta
	if check_in<=0.:
		check_in=.071
		var people:=PackedVector3Array()
		for pupil in world.students.values():
			if is_instance_valid(pupil) and pupil.is_visible_in_tree():people.append(pupil.global_position)
		var tractor:Vector3=world.vehicle.global_position if is_instance_valid(world.vehicle) and world.machine.vehicle==world.vehicle else Vector3.INF
		detect(people,tractor)
	animate(delta,world.display.less_motion())

func detect(people:PackedVector3Array,tractor:Vector3) -> void:
	for gate:Dictionary in leaves:
		var at:Vector3=gate.center
		var limit:=1.02+float(gate.span)*.35+(.42 if gate.open else 0.)
		var open:bool=gate.vehicle and (preview or at.distance_squared_to(tractor)<(21. if gate.open else 16.))
		if not open:
			for point in people:
				if point.distance_squared_to(at)<limit*limit:open=true;break
		gate.open=open

func animate(delta:float,immediate:bool) -> void:
	for gate:Dictionary in leaves:
		var fraction:=Motion.approach(gate.amount,gate.open,delta,immediate)
		if gate.amount==fraction:continue
		gate.amount=fraction
		var pose:=Rails.transform(gate)
		for part:Array in batches[gate.asset]:part[0].set_instance_transform(gate.index,pose*part[1])
