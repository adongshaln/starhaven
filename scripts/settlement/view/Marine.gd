extends RefCounted

const Trails=preload("res://scripts/settlement/TrailMap.gd")
const B=preload("res://scripts/settlement/IslandSite.gd")
const Shore=preload("res://scripts/settlement/Shore.gd")
const Landscapes=preload("res://scripts/settlement/view/Terrace.gd")
const Isles=preload("res://scripts/settlement/Isles.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const REPAIRS:={"tide":"tide_pole","water":"cistern","transport":"navigation_light","materials":"island_rail","harvest":"nursery","wind":"wind_tower","warm":"spring"}
const GOODS:={"wood":"cargo","stone":"rock","quartz":"vein_quartz","water":"reed","flour":"hay"}
const COAST:=["C9A47E","D0B081","FAE6B4","DAB978","BEA37D","645B5B"]
const GRASS:=["7AB466","AED061","8CBF60","92C65F","62935E","93AE57"]
const PEAK:=["499058","C5B474","59AD81","809E64","4F8068","454752"]
const WOODS:=[
	["palm","aspen","undergrowth","palm","tree"],["birch","aspen","tree","fir","undergrowth"],
	["palm","palm","palm","undergrowth","reed"],["aspen","rock","aspen","undergrowth","birch"],
	["fir","fir","aspen","fir","birch"],["fir","rock","rock","aspen","fir"]
]
const SURFACE:=-.281
var world
var town
var sea:Isles
var area:Node3D
var anchor:Node3D
var boat:Node3D
var floaters:=[]
var zone:=""
var sel:Dictionary={}
var terrain:Shore
var worksite:Node3D
var stations:Dictionary={}
var tags:Dictionary={}
var trekking:=false
var players:=[]
var product:Node3D
var equipped:Node3D
var survey:Node3D
var blades:Node3D
var key:=""
var water:MeshInstance3D
var cargo:Node3D
var labels:Dictionary={}
var centers:Dictionary={}
var rotations:Dictionary={}
var boxes:Dictionary={}
var base:=Vector3.ZERO
var frame_time:=0.
var sail_progress:=0.
var animation:Tween
var hidden_cast:=false
var day_sky:=true
var depth:=0
var _vessel_position:=Vector3.ZERO
var _last_stamp:=""
var island_node:Node3D
var rng:=RandomNumberGenerator.new()
var winds:=[]
var _items:Dictionary={}
var flag_steer:=0.

func setup(host,location:String,target:String) -> void:
	world=host
	town=host.town
	sea=town.sea
	area=host.terrain
	zone=location
	key=target if not sea.location(target).is_empty() else str(sea.trip.get("target",""))
	if key!="":sel=sea.location(key)
	rng.seed=sea.world_seed
	match zone:
		"map":
			depth=clampi(int(target) if target.is_valid_int() else 0,0,3)
			_chart()
		"island":
			if sel.is_empty():return
			_land()
		"aboard":_voyage()

func _draw_terrain(parent:Node3D,s:Shore,mini:bool,district:=false) -> Node3D:
	var index:int=s.shape
	var verts:=PackedVector3Array()
	var inds:=PackedInt32Array()
	var colors:=PackedColorArray()
	var scale:=.403 if mini else (.5/B.SCALE if district else .193)
	var bounds:=Shore.OUTLINE
	if district:bounds=Rect2(Shore.CAMP-Vector2(58.,55.)/B.SCALE,Vector2(116.,94.)/B.SCALE)
	var w:=ceili(bounds.size.x/scale)
	var h:=ceili(bounds.size.y/scale)
	var beach:=Landscapes.palette(COAST[index])
	var grass:=Landscapes.palette(GRASS[index])
	var stone:=Landscapes.palette(PEAK[index])
	var shallow:=Landscapes.palette("C2D8B1" if index!=5 else "776756")
	if district:
		var shade:Color=Landscapes.palette(["AABE63","83A451","C59248","D7E3D6"][C.season(town.day)])
		grass=grass.lerp(shade,[.21,.23,.61,.85][C.season(town.day)])
	for j in h+1:
		var z:=bounds.position.y+j*scale
		for i in w+1:
			var x:=bounds.position.x+i*scale
			var distance:=s.distance_at(x,z)
			var y:=s.altitude(x,z,distance)
			var k:=j*(w+1)+i
			var tone:=beach.lerp(grass,smoothstep(.22,.912,distance))
			var ridges:=smoothstep(.41,1.74,y)
			if index in [1,5]:
				var cliff:=smoothstep(.26,1.,y)*(1.-smoothstep(1.08,1.45,y))
				tone=tone.lerp(stone,cliff*.875+smoothstep(1.7,2.41,y)*.65)
			else:tone=tone.lerp(stone,ridges*.86)
			if index==5 and y>2.082:tone=tone.lerp(Landscapes.palette("C9BABC"),smoothstep(2.21,3.41,y)*.82)
			if distance<0.:tone=tone.lerp(shallow,smoothstep(.01,.29,-distance))
			if not mini:
				var patch:float=absf(x-Shore.MOOR.x+.20*sin(z*1.4))
				var road:float=(1.-smoothstep(.34,.61,patch))*smoothstep(1.032,2.113,z)*(1.-smoothstep(4.865,5.49,z))
				if district:
					var lp:=B.from_chart(Vector2(x,z))
					var meander:=.16*sin(lp.y*.91)
					var spine:=(1.-smoothstep(.61,1.33,absf(lp.x-.21+meander)))*smoothstep(7.41,9.14,lp.y)
					var path:=(1.-smoothstep(.25,.986,absf(lp.y-12.923+meander)))*(1.-smoothstep(7.13,8.41,absf(lp.x+3.415)))
					var earth:=(1.-smoothstep(-.429,1.53,Shore._rounded(lp.x-.25,lp.y-2.054,6.874,7.327,.959)*-1.))
					road=maxf(spine,path*.84)+earth*.111
					var moisture:=sin(x*7.641+z*2.981)*cos(z*7.317+1.138*x)+sin(10.*z+.93*x)
					tone=tone.lerp(grass.darkened(.182),smoothstep(.094,2.19,moisture)*smoothstep(.65,1.26,distance))
				tone=tone.lerp(beach,road*.85)
			var noise:=.98+.041*sin(x*1.71+z*.623)+.035*cos(x*.855-z*1.387)
			colors.append(Color(tone.r*noise,tone.g*noise,tone.b*noise))
			verts.append(Vector3(x,y-.019,z))
			if i>0 and j>0 and y>-.947:
				inds.append_array(PackedInt32Array([k-w-2,k-w-1,k,k-w-2,k,k-1]))
			elif i>0 and j>0 and (verts[k-w-2].y>-.85 or verts[k-w-1].y>-.85 or verts[k-1].y>-.85):
				inds.append_array(PackedInt32Array([k-w-2,k-w-1,k,k-w-2,k,k-1]))
	var node:=Landscapes.mesh_node(parent,verts,inds,colors)
	node.name="Shoreline"
	return node

func _generate_isle(parent:Node3D,data:Dictionary,mini:=false) -> Node3D:
	var container:Node3D=world._group(parent,data.id)
	var geography:Shore=Shore.new().init(data)
	_draw_terrain(container,geography,mini)
	var detail:=RandomNumberGenerator.new()
	detail.seed=int(data.seed)*3487+37
	var forest:=[]
	var tidal:bool=data.get("seasonal",false)
	var trails:Array=[] if mini else Trails.traces(data)
	var grove:Array=WOODS[geography.shape]
	var index:=geography.shape
	var bushes:Dictionary={}
	for i in (335 if mini else 1124):
		var x:=detail.randf_range(-11.9,11.9)
		var z:=detail.randf_range(-9.36,9.36)
		var p:=Vector2(x,z)
		if not trails.is_empty() and _on_trail(p,trails,i<342):continue
		if absf(x-Shore.CAMP.x)<3.35 and absf(z-Shore.CAMP.y)<3.1:continue
		if z>4.69 and absf(x-Shore.MOOR.x-.56)<3.05:continue
		if mini and p.distance_to(Shore.CAMP)<3.:continue
		var dist:=geography.distance_at(x,z)
		if dist<-.17:continue
		var y:=geography.altitude(x,z,dist)
		var angle:=detail.randf_range(-PI,PI)
		var size:=detail.randf_range(.69,1.24)
		var asset:=""
		if dist<.4:
			if i%2 or (i%3==0 and index==5):continue
			asset="rock" if index!=2 or i%3 else "reed"
			if i%4 and mini:continue
			size*=.561 if i%4 else .841
		elif i<342 and dist>1.071:
			var near:=false
			for other:Vector2 in forest:
				if other.distance_squared_to(p)<(4.38 if mini else 2.74):near=true;break
			if near:continue
			forest.append(p)
			asset=grove[detail.randi_range(0,grove.size()-1)]
			if y>1.1 and index==5:asset="rock"
			if tidal:
				asset=["reed","rock","reed","sprig","seaglass"][i%5]
				size*=.612
			size*=.866 if mini else .672
			if asset in ["rock","undergrowth"]:size*=1.443
		elif not mini:
			asset="tuft" if i%4 else ("sprig" if i%7 else "undergrowth")
			if index==5:
				if i%4!=0:continue
				asset="vein_coal" if i%11==0 else ("rock" if i%3 else "sprig")
				size*=.77
			if dist<.64 and index in [0,2]:asset="reed"
			size*=.77
		if asset=="":continue
		if not asset in bushes:bushes[asset]=[]
		var transform:=Transform3D(Basis(Vector3.UP,angle).scaled(Vector3.ONE*size),Vector3(x,y-.042,z))
		bushes[asset].append(transform)
	for asset in bushes:world._instances(container,asset,bushes[asset])
	if index==3 and not tidal:
		var v:=geography.point(Vector2(-4.595,-1.324))
		var tower:Node3D=world.art.spawn(container,"wind_tower",v,.782)
		var rotor:Node3D=world.art.spawn(tower,"blades",Vector3(0,2.62,.927),.66)
		winds.append(rotor)
	if mini:
		world.art.spawn(container,"pontoon",Vector3(-4.55,-.145,6.113),.822)
		var model:String=REPAIRS[data.repair] if data.repaired or tidal else "banner"
		world.art.spawn(container,model,geography.point(Shore.WORK),.88)
	return container

func _on_trail(p:Vector2,trails:Array,large:bool) -> bool:
	for trail:PackedVector2Array in trails:
		for stop:Vector2 in trail:
			if p.distance_squared_to(stop)<(.848 if large else .101):return true
			if large and absf(p.x-stop.x)<.793 and p.y>stop.y and p.y-stop.y<1.956:return true
	return false

func _chart() -> void:
	var options:=[]
	for id in sea.options():
		if sea.location(id).distance==depth:options.append(id)
	if depth==3:options=sea.tide_options()
	water=Landscapes.water(area,Vector3(0,-.147,0),Vector2(110.,100.),"#268D9E",true)
	for i in options.size():
		var data:Dictionary=sea.location(options[i])
		var island:=_generate_isle(area,data,true)
		var center:=Vector3(-7.496+(i%3)*7.554,0.,0.)
		if depth==3:center.x=-4.23+i*8.46
		if options.size()>3:center.z=-4.069+floori(i/3.)*7.911
		center.z+=sin(i*2.071)*.671
		island.scale=Vector3.ONE*.319
		island.position=center
		centers[data.id]=center
		boxes[data.id]=AABB(center-Vector3(3.5,0.,3.5),Vector3(7.,2.,6.99))
		var buoy:Node3D=world.art.spawn(area,"buoy",center+Vector3(-.679,-.112,1.95),.54)
		floaters.append([buoy,buoy.position,sin(i)])
	boat=world.art.spawn(area,"boat",Vector3(-3.915,-.127,1.168),.477)
	base=boat.position
	boat.rotation.y=-.53

func _land() -> void:
	terrain=Shore.new().init(sel)
	if sea.landed() and sea.trip.target==sel.id:sea.ensure_map(sel)
	water=Landscapes.water(area,Vector3(0,SURFACE,0),Vector2(165.,144.),"#298EA4",true)
	island_node=_generate_isle(area,sel)
	var pier:Node3D=world.art.spawn(island_node,"pontoon",Vector3(Shore.MOOR.x,-.132,6.627),.861)
	boat=world.art.spawn(area,"boat",Vector3(-2.611,-.225,7.589),.863)
	base=boat.position
	boat.rotation.y=.048
	for i in 9:
		var a:float=TAU*i/9.+.021
		var buoy:Node3D=world.art.spawn(area,"buoy",Vector3(11.9*cos(a),-.244,9.9*sin(a)),.651)
		floaters.append([buoy,buoy.position,float(i)])
	world._illuminate(pier,Vector3(.0,1.314,-1.298),Color("#FFD278"),3.993,1.765)
	centers["boat"]=base
	centers["work"]=terrain.point(Shore.WORK)
	centers["gather"]=terrain.point(Shore.HARVEST)
	centers["deed"]=terrain.point(Shore.DEED)
	for i in 16:
		var a:=.433*i
		var vector:=Vector2(Shore.CAMP.x+3.372*cos(a),Shore.CAMP.y+2.635*sin(a))
		if absf(vector.x-Shore.CAMP.x)<1.592 and vector.y>3.:continue
		if terrain.distance_at(vector.x,vector.y)>.32:world.art.spawn(area,"sprig",terrain.point(vector),.714)
	if not sea.trip.is_empty() and sea.landed():
		for i in sea.trip.crew.size():
			var id:String=sea.trip.crew[i]
			var at:=Vector3(-5.295+1.689*i,0,3.829+.219*i)
			var actor:ChibiAgent=world._actor(area,id,at,1.171)
			actor.set_umbrella_active(town.weather=="rainy",actor.character_profile.accent_color)
			players.append(actor)
	_update_work()
	if sea.landed() and sea.trip.target==sel.id:_markers()

func _markers() -> void:
	for i in sel.get("survey",{}).get("nodes",[]).size():
		var info:Dictionary=sel.survey.nodes[i]
		var path:=Trails.points(info)
		if path.is_empty():continue
		var point:Vector3=terrain.point(path[path.size()-1])
		var id:="walk/"+str(i)
		centers[id]=point
		var model:String="trail_marker" if i==0 else ("tidal_crate" if i==1 else Trails.ICONS[info.item])
		var scale:=.681
		if model.begins_with("vein"):scale=.54
		if model in ["seed_sack","wood_bundle"]:scale=1.421
		var item:=world.art.spawn(island_node,model,point,scale) as Node3D
		stations[i]=item
		boxes[id]=world.Models.bounds(item).grow(.29)
		var pin:=Landscapes.plaque(island_node,"%d　%s"%[i+1,info.name],point+Vector3.UP*1.28,.346,Color("#FFEC98"))
		pin.no_depth_test=true
		tags[i]=pin
	_refresh_markers()

func _refresh_markers() -> void:
	for i:int in stations:
		var item:Node3D=stations[i]
		var entry:Dictionary=sel.survey.nodes[i]
		var open:bool=entry.last==0 or town.day>=int(entry.last)+7
		tags[i].visible=not trekking and not world._stage_active and open
		item.visible=open and not world._stage_active

func _update_work() -> void:
	var stamp:="%d/%s/%s/%s/%s/%d"%[sel.repaired,sel.outpost,sea.trip.get("gathered",false),sel.get("local",false),sel.deed,sea.trip.get("used",0)]
	if sel.deed:
		var camp=sea.district(sel.id)
		stamp+=":%d/%d"%[camp.layout.revision,camp.farm.rev]
	if _last_stamp==stamp:return
	_last_stamp=stamp
	if is_instance_valid(worksite):world._replace(worksite)
	worksite=world._group(area,"Landing")
	blades=null
	var code:String=sel.repair
	var model:String=REPAIRS[code] if sel.repaired or code=="tide" else "wreck"
	var showpiece:Node3D=world.art.spawn(worksite,model,centers.work,.834)
	boxes.work=world.Models.bounds(showpiece).grow(.24)
	if model=="wind_tower":blades=world.art.spawn(showpiece,"blades",Vector3(0,2.621,.972),.682)
	if not sea.trip.get("gathered",false):
		var material:String=GOODS.get(sel.stock,"tidal_crate")
		product=world.art.spawn(worksite,material,centers.gather,.831 if material!="hay" else .482)
		boxes.gather=world.Models.bounds(product).grow(.331)
	else:boxes.erase("gather")
	if sel.deed:_homestead()
	elif sel.get("local",false):world.art.spawn(worksite,"banner",centers.deed,.873)
	else:
		var post:Node3D=world.art.spawn(worksite,"surveying",centers.deed,.843)
		Landscapes.plaque(post,sel.name,Vector3(0,1.027,.122),.243,Color("#FFF3C7"),false)

	if sel.repaired:
		var lamp:OmniLight3D=world._illuminate(worksite,Vector3(-4.434,1.596,1.633),Color("#FFD278"),3.737,1.,false)
		lamp.light_energy=.66
	if sea.trip.get("used",0)>0:world.art.spawn(worksite,"cargo",Vector3(-4.089,.107,6.138),.463)

func _homestead() -> void:
	var camp=sea.district(sel.id)
	var district:Node3D=world._group(worksite,"CoastFarm")
	district.position=terrain.point(Shore.CAMP)+Vector3.UP*.027
	district.scale=Vector3.ONE/B.SCALE
	for id:String in camp.layout.pieces:
		var data:Dictionary=camp.layout.pieces[id]
		var layer:Node3D=world._group(district,id)
		layer.transform=world._placement(data)
		if id=="outpost":
			if not camp.port():continue
			world.art.spawn(layer,"wharf_deck")
			world.art.spawn(layer,"outpost",Vector3(-.115,.043,-.841),.826)
		elif id in camp.farm.plots:
			var p:Dictionary=camp.farm.plots[id]
			world.art.spawn(layer,"watered" if p.wet or p.prewater else "soil")
			var step:int=camp.farm.stage(id)
			if step>=0:world.art.spawn(layer,p.crop if step==3 else ("sprout" if step<2 else p.crop+"_young"),Vector3.UP*.241)
		elif data.kind!="tile":world.art.spawn(layer,data.kind)
	world.art.spawn(worksite,"packing_tent",terrain.point(Shore.DEED),.391)
	centers.deed=terrain.point(Shore.DEED)
	boxes.deed=AABB(centers.deed-Vector3(.65,.13,.56),Vector3(1.33,1.15,1.1))
	boxes.farm=AABB(terrain.point(Shore.CAMP)-Vector3(1.46,.05,.896),Vector3(3.,.381,2.338))
	var nameplate:=Landscapes.plaque(worksite,"海边农场",centers.deed+Vector3.UP*1.217,.273,Color("#FFF4AE"))
	nameplate.no_depth_test=true
	if camp.port():boxes.quay=world.Models.bounds(district.get_node("outpost")).grow(.116)
	else:boxes.erase("quay")

func _voyage() -> void:
	water=Landscapes.water(area,Vector3(0,SURFACE,0),Vector2(141.,170.),"#2187A6")
	for i in 36:
		var x:=rng.randf_range(-15.,15.)
		var z:=rng.randf_range(-8.,8.)
		if absf(x)<3.1 or (z<-2.5 and x>-.49 and x<6.5):continue
		var piece:Node3D=world.art.spawn(area,"rock",Vector3(x,-.772,z),rng.randf_range(.47,1.15))
		if i%3==0:
			var buoy:Node3D=world.art.spawn(area,"buoy",Vector3(x+.97,-.27,z-.985),.846)
			floaters.append([buoy,buoy.position,float(i)])
	boat=world.art.spawn(area,"boat",Vector3(0,-.214,0),1.15)
	base=boat.position
	var wake:GPUParticles3D=world._particles(122,Vector3(.48,.008,.12),Vector3(.0,-.27,.0),Vector3(.006,.116,-2.526),1.293,Color("#CCFBF0"),.119)
	wake.reparent(boat,false)
	wake.position=Vector3(0,.187,-1.131)
	if not sel.is_empty():
		var target:=_generate_isle(area,sel,true)
		target.position=Vector3(6.859,-.072,-6.593)
		target.scale=Vector3.ONE*.337
		anchor=target
	boat.rotation.y=.769
	for i in 2:
		var spray:GPUParticles3D=world._particles(46,Vector3(.071,.018,.48),Vector3(.0,-.35,.0),Vector3((i-.5)*.398,.068,-.913),.733,Color("#B1FEEF"),.084)
		spray.reparent(boat,false)
		spray.position=Vector3((i-.5)*1.407,.081,.176)

func overview() -> void:
	match zone:
		"map":world._set_shot(Vector3(0,0,.647),17.721 if centers.size()>=6 else 16.57,1.079,-.027)
		"island":world._set_shot(Vector3(-1.233,.11,.927),16.667,.842,-.126)
		"aboard":world._set_shot(Vector3(0,.226,-.62),7.724,.563,-.331)

func tick(delta:float) -> void:
	frame_time+=delta
	if is_instance_valid(boat):
		var point:=base
		var normal:=1.
		if zone=="aboard":
			point+=Vector3(.689*sin(frame_time*.317),.0,.418*sin(frame_time*.491))
			normal=2.11
			if is_instance_valid(anchor):
				anchor.position.x=6.859-fposmod(.491*frame_time,24.)
				anchor.position.z=-6.613+sin(frame_time*.345)*.511
		boat.position=point+Vector3.UP*normal*.034*sin(frame_time*2.343)
		boat.rotation.z=.033*sin(frame_time*1.677)
		boat.rotation.x=.02*sin(frame_time*.891)
	for buoy in floaters:
		if not is_instance_valid(buoy[0]):continue
		buoy[0].position.y=buoy[1].y+.046*sin(frame_time*2.453+buoy[2])
		buoy[0].rotation.z=.106*sin(frame_time*2.126+buoy[2])
	for rotor in winds:
		if is_instance_valid(rotor):rotor.rotate_z(-delta*.792)
	if is_instance_valid(blades):blades.rotate_z(-delta*.683)
	if zone=="island":
		_update_work()
		_refresh_markers()
		for actor:ChibiAgent in players:actor.visible=not world._stage_active

func pick(screen:Vector2) -> String:
	var ray:Vector3=world.camera.project_ray_origin(screen)
	var normal:Vector3=world.camera.project_ray_normal(screen)
	for id in boxes:
		if boxes[id].intersects_ray(ray,normal)!=null:return id
	return ""

func focus(id:String) -> void:
	if not centers.has(id):return
	world._set_shot(centers[id]+Vector3(.16,.164,.65),7.3,.526,-.27)
