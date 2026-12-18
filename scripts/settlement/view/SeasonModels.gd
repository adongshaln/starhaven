extends "res://scripts/world/ValleyModels.gd"

const Charter=preload("res://scripts/settlement/Charter.gd")
const Campus=preload("res://scripts/settlement/view/CampusView.gd")
const EXTENSION:="res://assets/library/settlement/"
const BUILDINGS:="res://assets/library/buildings/"
const NATURAL:=["riverside","bank_path","tree","sprig","tuft","undergrowth","shrub","meadow","aspen","fir","birch","rock","reed"]+preload("res://scripts/settlement/view/Wayside.gd").PLANTS
var plants:=ShaderMaterial.new()
var shown_season:=-1
var _paths:Dictionary={}

func _init() -> void:
	super()
	var script:=Shader.new()
	script.code="""
shader_type spatial;
uniform int season = 0;
uniform float chill = 0.;
uniform float rain = 0.;
instance uniform bool north_pasture = false;
uniform float breeze = 1.;
varying vec3 world;
void vertex(){
	world = (MODEL_MATRIX * vec4(VERTEX,1.)).xyz;
	float leaf = smoothstep(.014,.13,COLOR.g - COLOR.b) * smoothstep(.02,.23,COLOR.g-COLOR.r*.76);
	float high = smoothstep(.18,3.3,VERTEX.y);
	float wave = sin(TIME*1.73 + world.x*.93 + world.z*.52) + .52*sin(TIME*2.3+world.z*1.11);
	VERTEX.x += .031*wave*high*leaf*breeze;
}
// A world-anchored palette keeps adjoining parcels seamless. Filter the
// short blades and wheel tracks out at the scale of the district map.
float mottling(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.-2.*f);
	vec4 n=vec4(i.x,i.x+1.,i.x,i.x+1.)*.1031+vec4(i.y,i.y,i.y+1.,i.y+1.)*.11369;
	n=fract(n);
	n*=n+33.33;
	n=fract(n*(n+19.19));
	return mix(mix(n.x,n.y,f.x),mix(n.z,n.w,f.x),f.y)-.5;
}
vec3 ground_pigment(vec3 tint,vec2 p,float grass,float width) {
	float coarse=mottling(p*.66+vec2(.48*sin(p.y),.44*cos(p.x)));
	float mid=mottling(p*vec2(2.9,3.86)+coarse);
	float small=mottling(p*vec2(7.62,12.49)+mid)*(1.-smoothstep(.022,.118,width));
	float lump=smoothstep(-.21,.23,coarse+.46*mid+.19*small)-.5;
	float sprout=smoothstep(.20,.375,small-.33*mid);
	float bush=clamp(grass*.87+.09,.0,1.);
	tint*=1.+bush*(lump*vec3(.316,.206,.095)+vec3(.128,.077,.033)*sprout);
	tint*=1.+mid*.097+small*.156;
	if (north_pasture && abs(p.x)<55.1 && p.y>-48.5 && p.y<51.) {
		vec2 run=abs(mod(p+vec2(63.,39.05),vec2(18.,24.5))-vec2(9.,12.25));
		float lane=min(run.x,run.y)+coarse*.146+mid*.109+.037*small;
		float ruts=1.-smoothstep(.041,.119+width,abs(lane-.423));
		float path=1.-smoothstep(.32,.814+width,lane);
		vec3 earth=vec3(.686,.515,.254)*(1.-ruts*.163+.23*coarse+.13*mid+.193*small);
		float edge=(1.-smoothstep(54.02,55.1,abs(p.x)))*smoothstep(-48.5,-47.,p.y)*(1.-smoothstep(49.61,51.,p.y));
		tint=mix(tint,earth,path*.91*edge);
	}
	return tint*(1.-rain*.127);
}
void fragment(){
	vec3 tint = COLOR.rgb;
	float leaf = smoothstep(.012,.074,tint.g - tint.b) * smoothstep(.0,.094,tint.g - tint.r*.81);
	float blossom = smoothstep(.02,.15,tint.r - tint.g) * smoothstep(.04,.16,tint.b - tint.g*.72) * smoothstep(.31,.73, tint.r);
	float y = dot(tint,vec3(.2126,.7152,.0722));
	float wave = .5+.25*sin(world.x*.6+world.z*.2)+.25*cos(world.z*.92+world.x*.21);
	float canopy = smoothstep(.25,2.1,world.y);
	float footprint=length(fwidth(world.xz));
	float up=normalize((INV_VIEW_MATRIX*vec4(NORMAL,0.)).xyz).y;
	if (world.y<.05 && up>.43) {
		float exposure=1.-smoothstep(.017,.05,world.y);
		tint=mix(tint,ground_pigment(tint,world.xz,leaf,footprint),exposure);
	}
	if(season==1) {
		tint = mix(tint,tint * vec3(.66,1.02,.88),leaf*.72);
		tint = mix(tint,vec3(.38,.75,.125)*y,blossom*.81);
	} else if(season==2) {
		vec3 wheat = mix(vec3(1.06,.93,.24),vec3(1.71,.55,.087),wave);
		tint = mix(tint,y*mix(wheat,vec3(1.98,.44,.061),canopy*wave),leaf*.91);
		tint = mix(tint,vec3(.92,.245,.065)*y,blossom*.91);
	} else if(season==3) {
		float snow = smoothstep(.037,.763,up + wave*.133);
		tint = mix(tint, y * vec3(.4,.65,.81),leaf*.88);
		float track = north_pasture ? (1.-leaf)*.43 : .0;
		tint = mix(tint,vec3(.87,.95,1.) * (.8+.2*wave),snow*(.86-track)+chill*.065);
	} else {
		tint = mix(tint,tint*vec3(.94,1.01,.97),leaf*.56);
	}
	ALBEDO = tint;
	ROUGHNESS = .91-.354*rain;
	SPECULAR = .15+.126*rain;
}
"""
	plants.shader=script

func season(index:int,weather:String) -> void:
	shown_season=index
	plants.set_shader_parameter("season",index)
	plants.set_shader_parameter("rain",1.0 if weather=="rainy" else 0.0)
	plants.set_shader_parameter("chill",1.0 if weather=="snow" else 0.0)
	plants.set_shader_parameter("breeze",2.8 if weather=="wind" else 1.0)

func asset_path(id:String) -> String:
	if id not in _paths:
		var path:=EXTENSION+id+".glb"
		var crop_scene:=EXTENSION+"crops/"+id+".tscn"
		if id in Charter.BLOCKS:
			var spec:Dictionary=Charter.BLOCKS[id]
			var model:String=str(spec.get("model",""))
			if spec.get("library","")=="settlement" or model=="" or model==id:
				_paths[id]=EXTENSION+id+".glb"
			elif model.begins_with("settlement/"):
				_paths[id]=EXTENSION+model.substr(11)+".glb"
			else:
				_paths[id]=BUILDINGS+model+".glb"
		elif ResourceLoader.exists(path):_paths[id]=path
		elif ResourceLoader.exists(crop_scene):_paths[id]=crop_scene
		else:_paths[id]=BASE+id+".glb"
	return _paths[id]

func spawn(parent:Node,id:String,pos:=Vector3.ZERO,scale:=1.0) -> Node3D:
	if id in Charter.BLOCKS:
		var block_scale:float=float(Charter.BLOCKS[id].get("scale",1.0))
		if not is_equal_approx(block_scale,1.0):
			# Keep the footprint and pivot independent of the supplied mesh scale.
			var lot:=Node3D.new()
			parent.add_child(lot)
			lot.position=pos
			lot.scale=Vector3.ONE*scale
			super(lot,id,Vector3.ZERO,block_scale)
			return lot
		return super(parent,id,pos,scale)
	var instance:=super(parent,id,pos,scale)
	if id in Campus.PARTS:Campus.new().create(self,instance,id)
	if id=="market_hall":
		var hands:=preload("res://scripts/settlement/view/FlowerClock.gd").new()
		hands.name="MarketClock"
		hands.build(instance)
		hands.scale=Vector3.ONE*.598
		hands.position=Vector3(0,3.196-1.419*.598,1.001)
	if id=="four_winds":
		var clock:=preload("res://scripts/settlement/view/FlowerClock.gd").new()
		clock.name="FlowerClock"
		clock.build(instance)
	if id in NATURAL or id.ends_with("_tree_leaf") and id!="mandarin_tree_leaf":
		for part:MeshInstance3D in instance.find_children("*","MeshInstance3D",true,false):
			for surface in part.mesh.get_surface_count():
				var material:=part.mesh.surface_get_material(surface)
				if material!=null and material.resource_name=="Pigment":
					part.set_surface_override_material(surface,plants)
	return instance
