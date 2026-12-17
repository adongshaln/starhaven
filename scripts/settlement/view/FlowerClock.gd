extends Node3D

var hour:Node3D
var minute:Node3D
var at:=-1.

func _hand(length:float,width:float,tone:String,z:float) -> Node3D:
	var pivot:=Node3D.new()
	pivot.position=Vector3(0,1.419,z)
	add_child(pivot)
	var arm:=MeshInstance3D.new()
	var mesh:=BoxMesh.new()
	mesh.size=Vector3(width,length,.029)
	var paint:=StandardMaterial3D.new()
	paint.albedo_color=Color(tone)
	paint.roughness=.33
	mesh.material=paint
	arm.mesh=mesh
	arm.position.y=length*.5-.052
	pivot.add_child(arm)
	return pivot

func build(parent:Node3D) -> void:
	parent.add_child(self)
	hour=_hand(.387,.071,"#145649",.182)
	minute=_hand(.506,.044,"#A44432",.226)
	set_time(610.)

func set_time(minutes:float) -> void:
	if is_equal_approx(at,minutes):return
	at=minutes
	hour.rotation.z=-TAU*fposmod(at/720.,1.)
	minute.rotation.z=-TAU*fposmod(at/60.,1.)
