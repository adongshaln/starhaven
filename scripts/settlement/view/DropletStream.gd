extends MultiMeshInstance3D

## Reusable trajectories for hand watering and the first morning spray.
## Individual drops retain launch velocity after the arm has moved.
const MAX_DROPS:=72
const GRAVITY:=Vector3(0,-7.2,0)
var emitting:=false
var speed:=1.94
var spread:=.21
var lifetime:=.623
var rate:=67.0
var floor_height:=.26
var source:Node3D
var phases:=PackedFloat32Array()
var locations:=PackedVector3Array()
var velocities:=PackedVector3Array()
var clock:=.0
var rng:=RandomNumberGenerator.new()
var head:=0
var rest:=0.

func _init() -> void:
	var model:=SphereMesh.new()
	model.radius=.022
	model.height=.057
	model.radial_segments=6
	model.rings=3
	var paint:=StandardMaterial3D.new()
	paint.albedo_color=Color("#83D5F2")
	paint.emission_enabled=true
	paint.emission=Color("#82EAFF")
	paint.emission_energy_multiplier=.671
	paint.roughness=.239
	model.material=paint
	multimesh=MultiMesh.new()
	multimesh.transform_format=MultiMesh.TRANSFORM_3D
	multimesh.mesh=model
	multimesh.instance_count=MAX_DROPS
	multimesh.visible_instance_count=0
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	phases.resize(MAX_DROPS)
	locations.resize(MAX_DROPS)
	velocities.resize(MAX_DROPS)
	phases.fill(-1.)
	top_level=true

func _ready() -> void:
	global_transform=Transform3D.IDENTITY
	rng.seed=hash(name)

func _process(delta:float) -> void:
	if not emitting and rest<=0:return
	if not is_instance_valid(source):
		emitting=false
		multimesh.visible_instance_count=0
		return
	if emitting:
		rest=lifetime+.21
		clock+=minf(delta,.16)*rate
		while clock>=1.:
			clock-=1.
			phases[head]=.0
			locations[head]=source.global_position
			var offset:=Vector3(rng.randf_range(-spread,spread),rng.randf_range(-spread,spread),-1.)
			velocities[head]=source.global_basis.orthonormalized()*offset.normalized()*speed*rng.randf_range(.85,1.17)
			head=(head+1)%MAX_DROPS
	else:rest-=delta
	var visible_drops:=0
	for i in MAX_DROPS:
		if phases[i]<0:continue
		var time:=phases[i]+delta
		var point:=locations[i]+velocities[i]*time+GRAVITY*.5*time*time
		if time>lifetime or point.y<floor_height:
			phases[i]=-1.
			continue
		phases[i]=time
		var basis3:=Basis.looking_at(velocities[i]+GRAVITY*time,Vector3.RIGHT)*Basis(Vector3.RIGHT,PI*.5)
		basis3=basis3.scaled(Vector3.ONE*(.65+.26*sin(i*4.28)))
		multimesh.set_instance_transform(visible_drops,Transform3D(basis3,point))
		visible_drops+=1
	multimesh.visible_instance_count=visible_drops
