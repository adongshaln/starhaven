extends RefCounted

## Continuous terrain with small variations across parcels. All models are
## placed in metres, not camera space. The same parcel ids drive the survey.
const B=preload("res://scripts/settlement/SiteBoard.gd")
const C=preload("res://scripts/settlement/Charter.gd")
var natural:Dictionary={}
const Wayside=preload("res://scripts/settlement/view/Wayside.gd")
var verge:=Wayside.new()
var labels:Array=[]
var blocks:Array=[]
var lane

static func palette(hex:String) -> Color:
	return Color.from_string(hex,Color.WHITE).srgb_to_linear()

static func mesh_node(parent:Node,vertices:PackedVector3Array,indices:PackedInt32Array,colors:PackedColorArray,mat:Material=null) -> MeshInstance3D:
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in vertices.size():
		surface.set_color(colors[i])
		surface.add_vertex(vertices[i])
	for i in indices:surface.add_index(i)
	surface.generate_normals()
	var result:=MeshInstance3D.new()
	result.mesh=surface.commit()
	if mat!=null:result.material_override=mat
	else:
		var paint:=StandardMaterial3D.new()
		paint.vertex_color_use_as_albedo=true
		paint.cull_mode=BaseMaterial3D.CULL_DISABLED
		paint.roughness=.92
		result.material_override=paint
	parent.add_child(result)
	return result

static func water(parent:Node,center:Vector3,size:Vector2,shade:="#238f9b",deep:=false) -> MeshInstance3D:
	var node:=MeshInstance3D.new()
	var surface:=PlaneMesh.new()
	surface.size=size
	node.mesh=surface
	node.position=center
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var shader:=Shader.new()
	shader.code="""
shader_type spatial;
render_mode cull_disabled;
uniform vec3 base : source_color;
uniform float tide = 1.;
uniform float depth = 0.;
varying vec3 loc;
void vertex(){
	loc=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
	vec2 p = loc.xz;
	float t = TIME*tide;
	float drift=.68*sin(p.x*.923+p.y*.572+t*.411) + .357*sin(p.y*1.13-t*.414+p.x*.209);
	p += vec2(drift*.449,drift*.173);
	float a = sin(p.x*2.74 + sin(p.y*.92+t*.484)*1.4 + t*.69);
	float b = cos(p.y*11.2 - t*1.71 + 1.25*a);
	float c = sin(p.y*6.53+sin(p.x*1.51+t*.26)*3.04+t*1.5);
	float ripples = smoothstep(1.665,1.951,a+b) + .47*smoothstep(1.783,2.001,c+b);
	vec3 blue = base * (.89 + .156*c+.083*a);
	vec3 reef = vec3(.065,.57,.522);
	float shoal = 1.-smoothstep(3.,12.,length(p)+sin(p.y*.94+p.x*.5));
	ALBEDO = mix(blue,reef,shoal*depth*.58) + ripples*vec3(.195,.32,.358)*(.54+.433*drift);
	NORMAL = normalize(NORMAL+vec3(.063*a,.045*b,.017*c));
	ROUGHNESS=.34;
	SPECULAR=.27;
}
"""
	var material:=ShaderMaterial.new()
	material.shader=shader
	material.set_shader_parameter("base",Color(shade))
	material.set_shader_parameter("depth",1. if deep else .0)
	node.material_override=material
	parent.add_child(node)
	return node

static func plaque(parent:Node,title:String,point:Vector3,height:float,tint:=Color("#fff7d7"),border:=true) -> Label3D:
	var label:=Label3D.new()
	label.font=ThemeHelper.get_chinese_font()
	label.text=title
	label.font_size=54
	label.pixel_size=height/54.
	label.modulate=tint
	label.position=point
	label.outline_modulate=Color("#164439")
	label.outline_size=11 if border else 0
	label.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	label.billboard=BaseMaterial3D.BILLBOARD_ENABLED if border else BaseMaterial3D.BILLBOARD_DISABLED
	label.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(label)
	return label

func _add(asset:String,point:Vector3,size:float,yaw:float) -> void:
	if lane!=null and lane.length>0. and asset not in ["tuft","sprig"]:
		var r:=4 if asset in ["tree","aspen","fir","birch","rock","stump"] else 2
		if lane.touches(Rect2i(B.cell(point)-Vector2i.ONE*r,Vector2i.ONE*(r*2+1))):return
	if not asset in natural:natural[asset]=[]
	natural[asset].append(Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3.ONE*size),point))

static func _edge(x:float,z:float) -> float:
	var dist:=maxf(absf(x)-54.,maxf(-z-50.,z-62.))
	if dist>1.:
		var t:=smoothstep(1.,24.,dist)
		var ridge:=6.5+1.27*sin(x*.48+z*.21)+1.82*cos(z*.187-x*.3)+1.82*sin(z*.125+x*.06)
		return ridge*t*(1.-smoothstep(24.,63.,dist))*(.26 if z>61. else 1.)
	return 0.

static func _river(x:float,z:float) -> float:
	var edge:float=absf(x+56.9+.57*sin(z*.41)+.35*cos(z*.29))
	return minf(edge,absf(z+54.+1.11*cos(x*.212)))

static func _soil(x:float,z:float) -> float:
	var water_line:=_river(x,z)
	water_line=minf(water_line+maxf(0.,(z-57.)*.32),Vector2(x+58.,(z-61.5)*.92).length()*.58)
	if water_line<2. and z<68 and x<60.:
		return -1.1+1.1*smoothstep(1.34,2.,water_line)
	return _edge(x,z)

const GROUND:="res://assets/library/settlement/north_surface.res"
var surface:Mesh

## Ground elevation, permanent paths and geological tint are independent of
## the current seed. Regenerate this resource after editing the district grid.
static func surface_mesh() -> ArrayMesh:
	var rng:=RandomNumberGenerator.new()
	rng.seed=4421*515+787
	var verts:=PackedVector3Array()
	var inds:=PackedInt32Array()
	var colors:=PackedColorArray()
	var width:=178
	var top:=181
	for j in top+1:
		var z:=float(j-86)
		for i in width+1:
			var x:=float(i-89)
			var n:=j*(width+1)+i
			if i>0 and j>0:inds.append_array(PackedInt32Array([n-width-2,n-width-1,n,n-width-2,n,n-1]))
			var h:=_soil(x,z)
			var col:=palette("83AF50")
			var distance:=maxf(absf(x)-54.,maxf(-z-50.,z-62.))
			var mottling:=.93+sin(x*.29+z*.37)*.049+cos(z*.601+x*.216)*.042+rng.randf_range(-.021,.031)
			if distance>0:
				col=palette("5B9B50").lerp(palette("408485"),smoothstep(.12,4.,h))
			else:
				var lot:=B.at_lot(Vector2i(roundi(x*2),roundi(z*2)))
				var kind:=B.lot_type(lot)
				col=palette(["92BE64","85AF54","ADC057","90BA54","78B568","79AC5D"][kind])
				var lx:=fposmod(x+54.,18.)
				var lz:=fposmod(z+47.5,24.5)
				var road:=minf(minf(lx,18.-lx),absf(lz-20.7)*.97)
				if z<50.:
					col=col.lerp(palette("dec489"),(1.-smoothstep(.19,1.2,road))*.86)
				elif absf(z-51.81)<1.1 or absf(x-1.)<1.18:col=palette("D5B873")
			if h<0:col=palette("C2B484")
			verts.append(Vector3(x,h-.019,z))
			colors.append(Color(col.r*mottling,col.g*mottling,col.b*mottling))
	var mesh_builder:=SurfaceTool.new()
	mesh_builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in verts.size():
		mesh_builder.set_color(colors[index])
		mesh_builder.add_vertex(verts[index])
	for index in inds:mesh_builder.add_index(index)
	mesh_builder.generate_normals()
	return mesh_builder.commit()

func create(world) -> void:
	lane=null
	var parent:Node3D=world.terrain
	var rng:=RandomNumberGenerator.new()
	rng.seed=world.town.sea.world_seed*515+787
	# Preserve the seed stream used for authored worlds before mesh baking.
	for i in 179*182:rng.randf()
	if surface==null:surface=load(GROUND) if ResourceLoader.exists(GROUND) else surface_mesh()
	var land:=MeshInstance3D.new()
	land.mesh=surface
	land.material_override=world.art.plants
	parent.add_child(land)
	land.name="NorthMeadows"
	land.set_instance_shader_parameter("north_pasture",true)
	water(parent,Vector3(-56.3,-.238,0),Vector2(14.,139.),"#41BCB1")
	water(parent,Vector3(3,-.24,-54),Vector2(113.,10.),"#37AFAF")
	natural.clear()
	for i in 684:
		var side:=i%4
		var offset:=rng.randf_range(3.,14.)
		var x:=rng.randf_range(-71.,71.) if side>1 else (-60.-offset if side==0 else 54.+offset)
		var z:=rng.randf_range(-58.,65.) if side<2 else (-56.-offset if side==2 else 60.+offset)
		var turn:=rng.randf_range(-PI,PI)
		if _river(x,z)<2.5:continue
		var pick:String=["aspen","fir","birch","aspen","rock","fir","tree"][i%7]
		if z>62.:pick=["rock","undergrowth","aspen","sprig","fir"][i%5]
		_add(pick,Vector3(x,_soil(x,z)-.056,z),rng.randf_range(.8,1.55),turn)
	for i in 215:
		var z:=rng.randf_range(-52.,53.)
		_add(["reed","rock","sprig"][i%3],Vector3(-54.9-.64*sin(z*.41)-.35*cos(z*.29),-.052,z),rng.randf_range(.66,1.06),rng.randf()*TAU)
	for i in 66:
		var z:=rng.randf_range(-51.,52.)
		_add("river_iris",Vector3(-54.77-.557*sin(z*.41)-.35*cos(z*.29),-.066,z),rng.randf_range(.82,1.34),rng.randf()*TAU)
	for name in natural:world._instances(parent,name,natural[name])
	world.art.spawn(parent,"wooden_gate",Vector3(.7,0,63.49),1.39)

# Check the mesh footprint, not only its origin. A verge tree spawned one
# cell outside a planted orchard could otherwise grow through its canopy.
static func clear_margin(board:B,at:Vector3,margin:Vector2i) -> bool:
	var near:=B.cell(at)
	for x in range(near.x-margin.x,near.x+margin.x+1):
		for z in range(near.y-margin.y,near.y+margin.y+1):
			if board.item_at(B.NORTH,Vector2i(x,z))!="":return false
	return true

func fields(world,projection=null) -> void:
	natural.clear()
	labels.clear()
	blocks.clear()
	var seed_value:int=world.town.sea.world_seed
	var parent:Node3D=world._lane_signs
	lane=world.town.driving_path() if projection==null else projection
	for index in 24:
		var rng:=RandomNumberGenerator.new()
		rng.seed=seed_value*17+index*5461+1
		var origin:=B.world(B.lot_origin(index))
		var center:=origin+Vector3(8.6,0,8.66)
		var ready:bool=index in world.town.layout.clearings
		var kind:=B.lot_type(index)
		var commissioned:bool=("field:"+str(index)) in world.town.projects
		blocks.append(center)
		var start:=origin+Vector3(2.42,0,17.633)
		if clear_margin(world.town.layout,start,Vector2i(3,1)) and not lane.touches(Rect2i(B.cell(start)-Vector2i(2,1),Vector2i(4,3))):
			_add("surveying",start,1.11,0.)
			var code:=String.chr(65+index%6)+str(1+floori(index/6.))
			plaque(parent,code,start+Vector3(0,1.133,.157),.38,Color("#fff5c8"),false)
		if not ready:
			var group:String=["河湾","白桦林","向阳台地","中央平原","芦苇湾","北风口"][kind]
			var title:=group+"   "+String.chr(65+index%6)+str(1+floori(index/6.))
			if commissioned:title+=" · 整地中"
			var badge:=plaque(parent,title,center+Vector3.UP*2.22,.91)
			labels.append(badge)
			if commissioned:world.art.spawn(parent,"foundation",center,1.66)
			var density:int=[10,27,13,6,11,10][kind]
			for j in density:
				var p:=center+Vector3(rng.randf_range(-5.49,5.49),0,rng.randf_range(-5.793,5.844))
				if p.distance_to(center)<(4.3 if commissioned else 2.9):continue
				var asset:String=[["rock","aspen","stump"],["birch","birch","fir"],["rock","rock","stump"],["stump","rock","sprig"],["reed","reed","undergrowth"],["aspen","rock","fir"]][kind][j%3]
				var amount:=rng.randf_range(.768,1.23)
				_add(asset,p,amount,rng.randf_range(-PI,PI))
			if kind==5:_add("banner",origin+Vector3(4,0,4),1.59,0)
			for i in 128:
				var p:=origin+Vector3(rng.randf_range(1.1,16.8),.012,rng.randf_range(1.0,17.07))
				_add("tuft" if i%4 else "sprig",p,rng.randf_range(.8,1.72),rng.randf_range(-PI,PI))
		for i in 22:
			var v:=origin+Vector3(.65+.75*i,0,17.46+.226*sin(i*.74))
			if i in [0,1,2,3,4,11,12,13,20,21]:continue
			var size:=rng.randf_range(.72,1.12)
			var angle:=rng.randf()*PI
			if not clear_margin(world.town.layout,v,Vector2i.ONE*(2 if i%5<2 else 0)):continue
			_add("undergrowth" if i%5<2 else "sprig",v,size,angle)
		for i in 5:
			var v:=origin+Vector3(1.43+i*3.24+rng.randf_range(-.36,.36),0,23.39+rng.randf_range(-.36,.41))
			if i in [0,4]:continue
			var size:=rng.randf_range(.78,1.161)
			var angle:=rng.randf()*PI
			if not clear_margin(world.town.layout,v,Vector2i.ONE*(2 if i==3 else 3)):continue
			var tree:String=["tree","aspen","fir","rock","birch"][i]
			if ready and i!=3 and not clear_margin(world.town.layout,v,Vector2i(6,9)):
				tree="undergrowth" if i%2 else "meadow_gold"
			_add(tree,v,size,angle)
	var rng:=RandomNumberGenerator.new()
	rng.seed=3441
	for i in 145:
		var p:=Vector3(rng.randf_range(-53.5,53.5),0,rng.randf_range(52.9,61.4))
		if world.town.layout.item_at("north",B.cell(p))!="" or absf(p.x-.7)<1.47:continue
		_add("sprig" if i%4==0 else "tuft",p,rng.randf_range(.8,1.31),rng.randf()*TAU)
	for i in 87:
		var p:=Vector3(-53.+i*1.25,0,62.47+.321*sin(i))
		if absf(p.x-.7)<2.35:continue
		_add(["aspen","undergrowth","sprig","undergrowth","rock","undergrowth","tree"][i%7],p,rng.randf_range(.7,1.249),rng.randf()*TAU)
	verge.fields(natural,world.town.layout,lane,seed_value)
	for name in natural:world._instances(parent,name,natural[name])
	natural.clear()

func tick(view:Camera3D) -> void:
	var meters_per_pixel:=view.size/maxf(1.,view.get_viewport().get_visible_rect().size.y)
	for label:Label3D in labels:
		var show_label:=view.size>23.
		if label.visible!=show_label:label.visible=show_label
		if show_label and not is_equal_approx(label.pixel_size,meters_per_pixel/3.):label.pixel_size=meters_per_pixel/3.

