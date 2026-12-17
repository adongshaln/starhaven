extends RefCounted

## A serpentine path uses the actual occupied bed positions. Wheel travel is
## independent on the front and rear axles, including the return headland.
var view
var vehicle:Node3D
const Track=preload("res://scripts/settlement/DrivePath.gd")
var route:=Track.new()
var start_minute:=480.
var coverage:=0.
var section:="出棚"
var exhaust:GPUParticles3D
var traveled:=.0
var length:=.0
var wheels:=[]
var thresholds:={}
var completed:Dictionary={}
var spray:GPUParticles3D
var reel:Node3D
var cut_planes:Dictionary={}
var crop_materials:Dictionary={}
static var moving_crop:Shader

var driver:=""
var style:=""
var initial:=true
var lamp:SpotLight3D
var preview:=false
var phase:=0.

func build(host,order:Dictionary,parent:Node,demo:=false) -> Node3D:
	preview=demo
	view=host
	driver=order.who
	style=order.job
	vehicle=view.art.spawn(parent,"working_tractor",Vector3.ZERO,1.099)
	wheels.clear()
	reel=null
	cut_planes.clear()
	crop_materials.clear()
	if style=="reap":
		view.art.spawn(vehicle,"grain_table",Vector3(0,.089,1.053))
		reel=view.art.spawn(vehicle,"reel",Vector3(0,.32,1.053))
	for side in [-1,1]:
		for front in [false,true]:
			var wheel:Node3D=view.art.spawn(vehicle,"wheel_front" if front else "wheel_back")
			var radius:=.331 if front else .497
			wheel.position=Vector3(.548*side,radius,.671 if front else -.637)
			if side<0:wheel.rotation.y=PI
			wheels.append([wheel,side,front,radius])
	lamp=SpotLight3D.new()
	lamp.rotation.x=-.293
	lamp.rotation.y=PI
	lamp.light_color=Color("#FFDA94")
	lamp.position=Vector3(0,1.125,1.116)
	lamp.spot_range=6.
	lamp.spot_angle=34.
	lamp.light_energy=.0
	vehicle.add_child(lamp)
	var drive:Dictionary=order.get("drive",{})
	if drive.is_empty():
		var plan:Dictionary=view.town.road_plan(order.group)
		if plan.ok:drive=plan.drive
	route.build(drive)
	length=route.length
	thresholds.clear()
	completed.clear()
	# Animation only. Amounts still settle atomically at the shift bell.
	for id:String in order.plots:
		if preview:break
		var target:Vector3=view.pos(id)
		var target2:=Vector2(target.x,target.z)
		var closest:=INF
		var pass_at:=route.leave
		for i in range(1,route.points.size()):
			if route.distances[i]<route.arrive-.001 or route.distances[i-1]>route.leave+.001:continue
			var a:=route.points[i-1]
			var b:=route.points[i]
			var p:=Geometry2D.get_closest_point_to_segment(target2,a,b)
			var proximity:=p.distance_squared_to(target2)
			if proximity<closest:
				closest=proximity
				pass_at=route.distances[i-1]+a.distance_to(p)
		thresholds[id]=pass_at+.353 if style=="reap" else pass_at+.843
		if style=="reap":
			var pose:=route.sample(pass_at-.84)
			var tangent:Vector3=pose.dir*(-1. if pose.reverse else 1.)
			cut_planes[id]=Vector3(tangent.x,tangent.z,pass_at)
	start_minute=480.+360.*float(order.half)
	traveled=.0
	initial=true
	exhaust=view._particles(20,Vector3(.021,.02,.027),Vector3.UP*.106,Vector3(.14,.43,-.103),.93,Color(.83,.81,.69,.336),.089)
	exhaust.reparent(vehicle,false)
	exhaust.position=Vector3(-.22,1.853,.449)
	spray=view._particles(99,Vector3(.817,.025,.036),Vector3.DOWN*4.72,Vector3(.0,.978,-.414),.506,Color("#f4cf65") if style=="reap" else Color("#ad703b"),.061)
	spray.reparent(vehicle,false)
	spray.position=Vector3(0,.193,-1.244 if style!="reap" else 1.039)
	tick(.0,1.)
	return vehicle

func _cut(id:String) -> void:
	var bed:Node3D=view._bed_nodes[id]
	if bed.get_child_count()<2:return
	var crop:Node3D=bed.get_child(1)
	var plane:Vector3=cut_planes[id]
	if not id in crop_materials:
		if moving_crop==null:
			moving_crop=Shader.new()
			moving_crop.code="""
shader_type spatial;
render_mode cull_disabled;
uniform vec2 direction;
uniform vec2 center;
uniform float limit=0.0;
void vertex(){
	vec2 xy=(MODEL_MATRIX*vec4(VERTEX,1.0)).xz-center;
	float u=dot(xy,direction);
	float fold=1.0-smoothstep(limit-.28,limit+.26,u);
	vec2 forward=(inverse(mat3(MODEL_MATRIX))*vec3(direction.x,0.,direction.y)).xz;
	float y=max(VERTEX.y,0.);
	VERTEX.xz+=forward*.41*fold*y;
	VERTEX.y-=y*fold*.977;
}
void fragment(){
	ALBEDO=COLOR.rgb;
	ROUGHNESS=.87;
	SPECULAR=.2;
}
"""
		var material:=ShaderMaterial.new()
		material.shader=moving_crop
		var start:Vector3=view.pos(id)
		material.set_shader_parameter("direction",Vector2(plane.x,plane.y))
		material.set_shader_parameter("center",Vector2(start.x,start.z))
		for mesh:MeshInstance3D in crop.find_children("*","MeshInstance3D",true,false):mesh.material_override=material
		if crop is MeshInstance3D:crop.material_override=material
		crop_materials[id]=material
		view.art.spawn(bed,"cut_rows",Vector3.UP*.251)
		for node in bed.get_children():
			if node is GPUParticles3D:node.emitting=false
	crop_materials[id].set_shader_parameter("limit",traveled-plane.z+1.239)

func _surface(p:Vector3) -> float:
	var id:String=view.town.layout.item_at("north",view.Board.cell(p))
	if id in view.town.farm.plots:
		var center:Vector3=view.pos(id)
		var d:=maxf(absf(p.x-center.x),absf(p.z-center.z))
		return .271-.113*smoothstep(.947,1.291,d)
	return .012

func tick(delta:float,speed:float) -> void:
	if length<=0. or not is_instance_valid(vehicle):return
	var progress:=phase if preview else clampf((float(view.town.minute)-start_minute)/240.,0.,1.)
	var position_on_route:=route.distance_at(progress)
	var distance:=position_on_route-traveled
	traveled=position_on_route
	coverage=clampf((traveled-route.arrive)/maxf(.1,route.leave-route.arrive),0.,1.)
	section="前往田区" if traveled<route.arrive else (("机播" if style=="plant" else "机收") if traveled<route.leave else "收车回棚")
	var here:=route.sample(traveled)
	var point:Vector3=here.point
	var to:Vector3=here.dir
	var next_turn:Vector3=route.sample(traveled+.62).dir
	var steer:=clampf(to.signed_angle_to(next_turn,Vector3.UP),-.53,.53)
	if here.reverse:
		distance=-distance
		steer=-steer
	if absf(distance)>1.84:initial=true
	if initial:distance=0.
	exhaust.emitting=not preview and speed>.0 and delta>0.
	spray.emitting=exhaust.emitting and here.work
	if is_instance_valid(reel):reel.rotation.x=fposmod(reel.rotation.x+distance*5.96,TAU)
	for id:String in thresholds:
		if id in completed:continue
		if style=="reap" and traveled<=thresholds[id] and traveled>thresholds[id]-3.17:_cut(id)
		if traveled>thresholds[id]:
			crop_materials.erase(id)
			completed[id]=true
			view._harvester_effect(id,style)
			if not initial and style=="reap":
				var at:Vector3=view.pos(id)
				var crop:String=view.town.farm.plots[id].crop
				view._fly(crop,at+Vector3.UP*.394,point+Vector3.UP*1.46)
	var left:=Vector3.UP.cross(to)
	var front:=_surface(point+to*.723)
	var rear:=_surface(point-to*.686)
	var h:=.5*(front+rear)
	var pitch:=-atan2((front-rear)*.688,1.407)
	var sway:=clampf((_surface(point+left*.546)-_surface(point-left*.546))*.167,-.061,.061)
	var damp:=1.-exp(-delta*14.)
	if initial:damp=1.
	vehicle.position=Vector3(point.x,lerpf(vehicle.position.y,h,damp),point.z)
	vehicle.rotation.x=lerp_angle(vehicle.rotation.x,pitch,damp)
	vehicle.rotation.y=atan2(to.x,to.z)
	vehicle.rotation.z=lerpf(vehicle.rotation.z,sway,damp)
	for item in wheels:
		var node:Node3D=item[0]
		var side:int=item[1]
		var radius:float=item[3]
		node.rotation.x+=side*distance/(radius*1.099)
		node.rotation.y=(PI if side<0 else 0.)+(steer if item[2] else 0.)
		var contact:=_surface(node.global_position)
		var want:=radius+clampf(contact-vehicle.position.y,-.099,.052)
		node.position.y=lerpf(node.position.y,want,damp)
		node.rotation.x=fposmod(node.rotation.x,TAU)
	lamp.light_energy=view.light_cycle.lamps*1.44
	initial=false
