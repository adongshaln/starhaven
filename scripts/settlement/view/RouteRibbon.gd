extends Node3D

## A ground ribbon and a mechanically identical test vehicle use the actual
## driving trace. The survey never applies jobs or advances the town clock.
const Path=preload("res://scripts/settlement/DrivePath.gd")
const Grid=preload("res://scripts/settlement/DriveGrid.gd")
const Machine=preload("res://scripts/settlement/view/MachineRun.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const Terr=preload("res://scripts/settlement/view/Terrace.gd")
var path:=Path.new()
var land
var model:Node3D
var car:Machine
var geometry:Node3D
var pins:Node3D
var ghost:Node3D
var follow:=false
var running:=false
var scroll:=0.
var focus_at:=Vector3.ZERO
var zoom:=9.8
var failure:=Vector3.ZERO
var yard:=Vector3.ZERO
var plots:=[]
var station:=""

func display(host,order:Dictionary,region:String,job:String) -> void:
	land=host
	host.level.add_child(self)
	geometry=host._group(self,"Road")
	pins=host._group(self,"Parcel")
	ghost=host._group(self,"Projection")
	var b:B=host.town.layout
	if "shed" in b.pieces and b.pieces.shed.zone==B.NORTH:
		var box:=Grid.yard(b.pieces.shed)
		yard=Vector3(box.get_center().x*.5,.06,box.get_center().y*.5)
	else:yard=Vector3(.0,.1,58.)
	var lot:=int(region.substr(1))
	focus_at=B.world(B.lot_origin(lot))+Vector3(8.65,.227,8.891)
	if not order.ok:
		var id:String=order.get("blocked","")
		failure=yard
		if id in b.pieces:failure=B.position(b.pieces[id])
		elif order.has("partial") and order.partial.size()>=2:
			var part:=Grid.unpack(order.partial)
			failure=part[-1]
			var stops:=[]
			for i in part.size()-1:
				var dist:=ceili(part[i].distance_to(part[i+1])/.57)
				for n in dist:stops.append(part[i].lerp(part[i+1],float(n)/dist)+Vector3.UP*.38)
			host._tile_layer(geometry,stops,Color("#FFE393"),Vector3(.22,.076,.22),true)
		var label:=Terr.plaque(pins,"检查通路",failure+Vector3.UP*2.756,.41,Color("#FFE1D1"))
		label.no_depth_test=true
		host._tile_layer(pins,[failure+Vector3.UP*.108],Color(.896,.162,.074,.627),Vector3(2.15,.112,2.15),true)
		return
	path.build(order.drive)
	land._roadside(path)
	plots=order.plots.duplicate()
	var centers:=[]
	for id:String in plots:
		var p:=B.position(b.pieces[id])
		centers.append(p+Vector3.UP*.225)
	if centers.size()>0:
		var dims:=B.shape("soil",b.pieces[plots[0]].turn)
		host._tile_layer(pins,centers,Color(.863,.948,.465,.19),Vector3(dims.x*.49,.013,dims.y*.49),true)
	_draw()
	car=Machine.new()
	model=car.build(land,{"drive":order.drive,"plots":plots,"half":0,"job":job,"who":""},ghost,true)
	model.hide()
	for part:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		part.transparency=.149
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pl:=Terr.plaque(pins,"出发",yard+Vector3.UP*2.39,.47,Color("#D9FFF5"))
	pl.no_depth_test=true

func _draw() -> void:
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var width:=.258
	var ups:=Vector3.UP*.382
	for i in path.headings.size():
		var a:=path.points[i]
		var b:=path.points[i+1]
		var p:=Vector3(a.x,0.,a.y)+ups
		var q:=Vector3(b.x,0.,b.y)+ups
		var from:=path.distances[i]
		var to:=path.distances[i+1]
		var unit:=(q-p).normalized()
		if unit.length_squared()<.5:continue
		var normal:=Vector3.UP.cross(unit)
		var field:bool=from+.01>=path.arrive and to-.01<=path.leave
		var tint:=Color("#ffd26d") if field else (Color("#43dcc5") if from<path.arrive else Color("#62b9f0"))
		if not field:
			p+=normal*.211
			q+=normal*.211
		# Each ribbon edge is a real world-space strip. Dashes scroll in
		# route order, so arrows also show which side is the return lane.
		for vertex in [0,1,2,2,1,3]:
			var side:float=1. if vertex%2 else -1.
			var end:bool=vertex>=2
			var v:Vector3=(q if end else p)+normal*width*side+unit*(.029 if end else -.029)
			surface.set_color(tint.srgb_to_linear())
			surface.set_uv(Vector2(to if end else from,side))
			surface.add_vertex(v)
	var road:=MeshInstance3D.new()
	road.mesh=surface.commit()
	var shader:=Shader.new()
	shader.code="""
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled;
void fragment(){
	float x=fract((UV.x-.64*TIME)/1.39+.193*abs(UV.y));
	float close=1.-smoothstep(.61,.69,abs(UV.y));
	float mark=step(.54,x)*step(x,.79)*close;
	float edge=smoothstep(.67,.91,abs(UV.y));
	ALBEDO=mix(mix(COLOR.rgb,vec3(.99,.97,.83),mark),vec3(.02,.20,.156),edge);
	ALPHA=.939-edge*.23;
}
"""
	var paint:=ShaderMaterial.new()
	paint.shader=shader
	paint.render_priority=10
	road.material_override=paint
	road.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	geometry.add_child(road)

func aim(key:String,snap:=false) -> void:
	follow=false
	running=false
	ghost.hide()
	geometry.show()
	pins.show()
	match key:
		"field":land._set_shot(focus_at+Vector3(-.73,0.,.234),21.118,1.052,-.072,snap)
		"yard":land._set_shot(yard+Vector3(-1.128,.45,-1.979),14.989,.839,-.256,snap)
		"failed":land._set_shot(failure+Vector3(-1.512,.45,.117),13.6,.814,-.171,snap)
		_:
			var pos:=path.bounds.get_center() if path.length>0 else Vector2(focus_at.x,focus_at.z)
			var rect:=path.bounds.size
			var distance:=maxf(24.9,maxf(rect.x*1.079,rect.y*1.422))
			land._set_shot(Vector3(pos.x-distance*.129,.1,pos.y-.49),distance,1.163,-.053,snap)

func demo() -> void:
	if not is_instance_valid(model):return
	follow=true
	running=true
	scroll=0.
	geometry.hide()
	pins.hide()
	ghost.show()
	model.show()
	land._aim_yaw=-.36
	land._aim_pitch=.607
	land._zoom=zoom
	tick(.0,true)

func tick(dt:float,snap:=false) -> void:
	if not follow or not is_instance_valid(model):return
	if running:scroll=fposmod(scroll+dt/25.,1.)
	car.phase=scroll
	car.tick(dt,1.)
	station=car.section
	land._target=model.position+Vector3(-zoom*.1,.518,0.)
	if snap or land._focus.distance_to(land._target)>11.:land.snap_camera()
