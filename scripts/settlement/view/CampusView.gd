extends Node3D

## The small moving meshes are separate exports centred on their actual pivots.
## Previews and the construction ghost display the same parts at rest.
const PARTS:={
	"signal_house":["wind_cups",Vector3(.493,5.079,-.237)],
	"reed_basin":["tipping_bamboo",Vector3(-1.238,.949,.556)],
	"engine_yard":["turbine",Vector3(-1.936,1.715,1.748)],
	"sun_nursery":["sun_flower",Vector3(.0,3.348,-.437)],
	"birch_retreat":["reading_swing",Vector3(-1.589,2.092,.789)],
	"river_wheel":["wheel_blades",Vector3(-1.365,1.349,1.028)],
}
var pivot:Node3D
var district:=""
var water:MeshInstance3D
var clock:=.0

func create(art,home:Node3D,id:String) -> void:
	district=id
	name="StationMotion"
	home.add_child(self)
	pivot=art.spawn(self,PARTS[id][0],PARTS[id][1])
	if id=="reed_basin":
		water=MeshInstance3D.new()
		var mesh:=CylinderMesh.new()
		mesh.height=1.
		mesh.top_radius=.027
		mesh.bottom_radius=.023
		mesh.radial_segments=8
		var paint:=StandardMaterial3D.new()
		paint.albedo_color=Color("#83E3D2")
		paint.roughness=.239
		mesh.material=paint
		water.mesh=mesh
		water.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(water)
		_tip(-.271)

func _tip(radians:float) -> void:
	pivot.rotation.z=radians
	var depth:=1.513-(.949-.534*tan(radians)+.106/cos(radians))
	water.scale.y=depth
	water.position=Vector3(-1.772,1.513-depth*.5,.564)

func connect_lights(world) -> void:
	if district=="signal_house":
		world._illuminate(self,Vector3(.493,5.491,-.237),Color("#F6974A"),3.21,1.07)
		world._illuminate(self,Vector3(.467,2.761,1.051),Color("#FFCB8A"),4.321,.761)
	if district=="reed_basin":
		world._illuminate(self,Vector3(1.248,1.641,-.437),Color("#FFBF76"),4.372,.926)
		world._illuminate(self,Vector3(-1.115,.698,.212),Color("#8CEBC6"),2.934,.597)
	if district=="engine_yard":
		for x in [-.433,.877]:world._illuminate(self,Vector3(x,.824,-.331),Color("#FF9A48"),2.71,.958,true,.347)
	if district=="sun_nursery":
		for side in [-1,1]:world._illuminate(self,Vector3(1.818*side,1.221,.311),Color("#FFBE66"),2.76,.74)
	if district=="birch_retreat":world._illuminate(self,Vector3(.653,1.754,.092),Color("#FFDB8B"),3.532,1.025,true,.214)
	if district=="river_wheel":
		world._illuminate(self,Vector3(-1.087,1.683,1.69),Color("#83DED5"),3.181,.399)

func tick(delta:float,world) -> void:
	if world.display.less_motion():return
	clock+=delta
	var operating:bool=world.town.districts.trained(world.town,district)
	match district:
		"signal_house":pivot.rotate_y(delta*(3.62 if world.town.weather=="wind" else 1.062))
		"reed_basin":
			var phase:=fposmod(clock*(.179 if operating else .147),1.)
			var tilt:=smoothstep(.56,.816,phase)-smoothstep(.817,.987,phase)
			_tip(-.271+tilt*.76)
		"engine_yard":pivot.rotate_z(delta*(2.434 if operating else .646))
		"sun_nursery":
			pivot.rotation.y=deg_to_rad(world.sun.rotation_degrees.y)*.809
			pivot.rotation.x=sin(clock*1.13)*.033-.085
		"birch_retreat":
			# Small-angle pendulum period for 1.38 m ropes.
			pivot.rotation.x=(.103 if world.town.weather=="wind" else .056)*sin(clock*2.666)
		"river_wheel":
			var speed:=.61 if operating else .393
			if world.town.weather=="rainy":speed*=1.397
			if world.town.active("well"):pivot.rotate_z(speed*delta)
