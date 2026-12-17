extends Node3D

## Camera and scale change on the *same* coastline. The active colony owns
## the layout, this layer owns just the live meshes and cursor overlays.
const Site=preload("res://scripts/settlement/IslandSite.gd")
const Colony=preload("res://scripts/settlement/Colony.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Terrain=preload("res://scripts/settlement/view/Terrace.gd")
const Stage=preload("res://scripts/settlement/view/Marine.gd")
const INLET:=-.59
const SOIL:={"岩基":"66788E","实土":"B0CC75","硬土":"D2BE9E","含水层":"4FE7F9","水域":"45A0E6","松砂":"F6C862","软泥":"AE6250","界外":"AF4440"}
var t:Town
var world
var camp:Colony
var site:Site
var shore_data:Dictionary
var pieces:Dictionary={}
var terrain:Node3D
var lots:Node3D
var plants:Node3D
var selected:Node3D
var survey:Node3D
var cursor:Node3D
var ghost:Node3D
var target:=""
var before:=[]
var ship:Node3D
var rotors:=[]
var lit:=[]
var last_change:=-1
var last_farm:=-1
var last_sensor:=""
var last_cargo:=-1
var loading:Node3D
var stage_keys:Dictionary={}
var _edit:=""
var preview:={}
var _roster:=[]

func open(w,selected_camp:Colony) -> void:
	world=w
	t=w.town
	camp=selected_camp
	site=camp.layout
	shore_data=t.sea.islands[camp.address]
	w.stage.add_child(self)
	before=[w._target,w._zoom,w._aim_pitch,w._aim_yaw]
	w.level.hide()
	w._dust.hide()
	w._marker.hide()
	w._spot.hide()
	terrain=w._group(self,"Terrace")
	lots=w._group(self,"BuildingLots")
	plants=w._group(self,"Vegetation")
	selected=w._group(self,"FieldOutline")
	survey=w._group(self,"Survey")
	cursor=w._group(self,"Placement")
	survey.hide()
	_coast()
	update()
	view("farm",true)

func _coast() -> void:
	var geom:Node3D=world.marine._draw_terrain(terrain,site.shore,false,true)
	var base:=Site.Shore.CAMP
	geom.scale=Vector3.ONE*Site.SCALE
	geom.position=Vector3(-base.x,.019,-base.y)*Site.SCALE-Vector3.UP*.018
	Terrain.water(terrain,Vector3(0,INLET,0),Vector2(281,256),"#328D9D",true)
	for i in 2:world.art.spawn(terrain,"stepping_stones",Vector3(.18,0,12.95+i*2.64))
	var pier:Node3D=world.art.spawn(terrain,"pontoon",Vector3(.19,-.181,18.657),1.12)
	ship=world.art.spawn(terrain,"boat",Vector3(2.651,INLET+.055,19.91),1.19)
	ship.rotation.y=-.187
	loading=world._group(terrain,"Loading")
	for x in [-.871,1.291]:_glow(pier,Vector3(x,.987,-1.692),1.54)
	var asset:String=Stage.REPAIRS[shore_data.repair]
	var ruin:Node3D=world.art.spawn(terrain,asset,Vector3(.925,0,-6.634),.92)
	if asset=="wind_tower":rotors.append(world.art.spawn(ruin,"blades",Vector3(0,2.621,.972),.666))
	world.art.spawn(terrain,"packing_tent",Vector3(10.524,.002,1.574),1.075)
	_glow(terrain,Vector3(10.432,1.59,2.21),1.82)
	if not t.sea.trip.get("gathered",false):
		world.art.spawn(terrain,Stage.GOODS.get(shore_data.stock,"cargo"),Vector3(11.664,.01,3.143),.472)
	for i in t.sea.trip.crew.size():
		var id:String=t.sea.trip.crew[i]
		var at:=Vector3(8.972+1.353*i,.037,2.947)
		var actor=world._actor(self,id,at,1.45)
		actor.set_umbrella_active(t.weather=="rainy",actor.character_profile.accent_color)
		actor.rotation.y=-.869-.571*i
		actor.activity("care",at+Vector3(.911,.2,-1.014))
		_roster.append(actor)
	_scatter()

func _glow(container:Node3D,at:Vector3,amount:float) -> void:
	var lamp:OmniLight3D=world._illuminate(container,at,Color("#FFC979"),4.86,amount,false)
	lit.append([lamp,amount])

func _scatter() -> void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=int(shore_data.seed)*27+602
	var groups:={}
	var biome:Array=Stage.WOODS[int(shore_data.shape)]
	var trees:=[]
	for i in 2950:
		var x:=rng.randf_range(-41.,44.)
		var z:=rng.randf_range(-47.,26.)
		var p:=Vector2(x,z)
		var c:=Site.cell(Vector3(x,0,z))
		if Site.AREA.grow(2).has_point(c):continue
		var point:=Site.ocean(p)
		var margin:=site.shore.distance_at(point.x,point.y)
		if margin<-.13:continue
		var y:=site.shore.altitude(point.x,point.y,margin)*Site.SCALE
		var size:=rng.randf_range(.596,1.26)
		var kind:=""
		if margin<.21:
			kind="reed" if i%4==0 and margin>.04 else "rock"
			size*=.93 if i%3 else 1.354
		elif i<662:
			var near:=false
			for prior:Vector2 in trees:
				if prior.distance_squared_to(p)<6.33:near=true;break
			if near:continue
			kind=biome[rng.randi_range(0,biome.size()-1)]
			if y>9.5:kind="rock"
			size*=1.28
			trees.append(p)
		else:kind="tuft" if i%4 else ("sprig" if i%3 else "undergrowth")
		if not kind in groups:groups[kind]=[]
		var orientation:=Basis(Vector3.UP,rng.randf_range(-PI,PI)).scaled(Vector3.ONE*size)
		groups[kind].append(Transform3D(orientation,Vector3(x,y-.055,z)))
	for name_ in groups:world._instances(terrain,name_,groups[name_])

func view(key:String,snap:=false) -> void:
	match key:
		"quay":
			var at:=Site.position(site.pieces.get("outpost",Site.make("outpost",Site.COAST,Site.QUAY)))
			world._set_shot(Vector3(at.x*.552+.6,.761,at.z-.821),15.431,.726,-.283,snap)
		"overview":world._set_shot(Vector3(.4,.25,4.307),31.1,.861,-.209,snap)
		"well":world._set_shot(Site.position(site.pieces.get("well",Site.make("well",Site.COAST,Site.WATERWELL)))+Vector3(.789,.23,.91),11.75,.821,-.317,snap)
		"market":world._set_shot(Vector3(10.065,.93,2.956),7.66,.479,-.192,snap)
		"edit":world._set_shot(Vector3(3.12,.67,2.374),24.923,1.193,0.,snap)
		_:
			if camp.opened<=4:world._set_shot(Vector3(.053,.539,-3.159),15.362,.679,-.135,snap)
			else:world._set_shot(Vector3(.02,.45,1.629),20.637,.782,-.139,snap)

func pan(delta:Vector2) -> void:
	var offset:=Vector3(-delta.x,0,-delta.y/maxf(.324,sin(world._aim_pitch))).rotated(Vector3.UP,world._aim_yaw)
	offset*=world.camera.size/world.get_viewport().get_visible_rect().size.y
	var p:Vector3=world._target+offset
	world._target=Vector3(clampf(p.x,-19.,21.),p.y,clampf(p.z,-17.,21.))

func _plants() -> void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=int(shore_data.seed)*42
	var bunches:={}
	world._clear(plants)
	var walk:=site.access(Site.COAST)
	var reserved:Array=site.apron(site.pieces.outpost) if site.pieces.has("outpost") else []
	for i in 857:
		var c:=Vector2i(rng.randi_range(-38,37),rng.randi_range(-32,34))
		var size:=rng.randf_range(.669,1.069)
		var angle:=rng.randf_range(-PI,PI)
		var kind:="tuft" if i%3 else ("sprig" if i%4 else "undergrowth")
		var border:=absi(c.x)>=33 or c.y< -26
		if Site.CENTRAL.has_point(c) or (absi(c.x)<=5 and c.y>=15):continue
		if c.y>=24 and c.y<30 and absi(c.x)<22:continue
		if not site.open_zone(Site.COAST,c) or site.geology(Site.COAST,c)=="水域":continue
		if site.item_at(Site.COAST,c)!="" or c in reserved:continue
		if kind=="undergrowth":
			if not _tree_free(c):continue
			size*=.68
		if (border and i%4==0) or (i%9==1 and (c.x< -20 or c.y< -18 or c.x>=28)):
			var woods:Array=Stage.WOODS[shore_data.shape]
			kind=woods[posmod(i,woods.size())]
			if not _tree_free(c):continue
		elif (site.geology(Site.COAST,c) in ["软泥","松砂"] or not walk.reachable(c)) and _tree_free(c):
			kind="reed" if i%4 else "rock"
		if not kind in bunches:bunches[kind]=[]
		var at:=Site.world(c)+Vector3.UP*(_height(c)-.032)
		bunches[kind].append(Transform3D(Basis(Vector3.UP,angle).scaled(Vector3.ONE*size),at))
	for id:String in bunches:world._instances(plants,id,bunches[id])

func _tree_free(c:Vector2i) -> bool:
	for x in range(-2,3):
		for z in range(-2,3):
			if site.item_at(Site.COAST,c+Vector2i(x,z))!="":return false
	return true

func _process(delta:float) -> void:
	if not is_instance_valid(ship):return
	var clock:float=world._time
	ship.position.y=INLET+.095+sin(clock*1.666)*.051
	ship.rotation.z=.032*sin(clock*1.28)
	ship.rotation.x=.021*sin(clock*1.09)
	for rotor:Node3D in rotors:rotor.rotate_z(-delta*.893)

func _height(p:Vector2i) -> float:
	return float(site.elevation(Site.COAST,p))*.01

func pose(location:Dictionary) -> Transform3D:
	var tr:Transform3D=world._placement(location)
	tr.origin.y=_height(Site.bounds(location).get_center()) if location.kind!="outpost" else .038
	return tr

func _model(parent:Node3D,kind:String,mock:=false) -> Node3D:
	var asset:String="tile0" if kind=="tile" else kind
	var root:Node3D=world._group(parent,kind)
	if kind=="outpost":
		if not site.open_quay and not mock:
			world.art.spawn(root,"surveying",Vector3(.0,0.,-1.436))
			Terrain.plaque(root,"分岛仓预留地",Vector3(.0,1.07,-1.307),.238,Color("#FFF1C5"),false)
		else:
			world.art.spawn(root,"wharf_deck")
			world.art.spawn(root,"outpost",Vector3(-.115,.043,-.841),.826)
			if not mock:
				_glow(root,Vector3(-.37,1.641,.742),1.617)
				for side in [-1.,1.]:_glow(root,Vector3(side*2.22,1.,2.336),1.126)
	elif kind!="soil" or mock:
		world.art.spawn(root,asset)
		if kind=="lantern" and not mock:_glow(root,Vector3(0,1.906,0),1.386)
		if kind=="well" and camp.tier>0:
			world.art.spawn(root,"shore_pump",Vector3(-.886,.041,1.053),.962)
			if camp.tier==2:world.art.spawn(root,"shore_pump",Vector3(.851,.041,1.053),.966)
	return root

func update() -> void:
	if last_change!=site.revision or last_sensor!=str(camp.tier)+str(camp.port()):
		last_sensor=str(camp.tier)+str(camp.port())
		last_change=site.revision
		world._clear(lots)
		pieces.clear()
		stage_keys.clear()
		lit=lit.filter(func(p):return is_instance_valid(p[0]) and p[0].is_inside_tree())
		for id:String in site.pieces:
			var piece:Dictionary=site.pieces[id]
			var model:=_model(lots,piece.kind)
			model.transform=pose(piece)
			pieces[id]=model
		_plants()
		last_farm=-1
	if last_farm!=camp.farm.rev:
		last_farm=camp.farm.rev
		for id:String in camp.farm.plots:
			var plot:Dictionary=camp.farm.plots[id]
			var n:=camp.farm.stage(id)
			var wet:bool=plot.wet or plot.prewater
			var stamp:="%s/%s/%d"%[plot.crop,wet,n]
			if stage_keys.get(id,"")==stamp:continue
			stage_keys[id]=stamp
			var node:Node3D=pieces[id]
			world._clear(node)
			world.art.spawn(node,"watered" if wet else "soil")
			if n>=0:
				var code:String="sprout" if n<2 else plot.crop+("_young" if n==2 else "")
				var plant:Node3D=world.art.spawn(node,code,Vector3.UP*.242)
				if n==0:plant.scale=Vector3(.92,.471,.92)
	if last_cargo!=t.sea.trip.used:
		last_cargo=t.sea.trip.used
		world._clear(loading)
		for i in mini(3,ceili(float(last_cargo)/8.)):
			world.art.spawn(loading,"cargo",Vector3(-.398,.11,17.646+i*.868),.58)
	world._update_light()
	for pair:Array in lit:
		if is_instance_valid(pair[0]):pair[0].light_energy=.038+pair[1]*world.light_cycle.lamps

func mark(id:String) -> void:
	world._clear(selected)
	if id not in site.pieces:return
	var record:Dictionary=site.pieces[id]
	var width:=Site.shape(record.kind,record.turn)
	var at:=pose(record).origin+Vector3.UP*.191
	for sign_ in [-1.,1.]:
		world._tile_layer(selected,[at+Vector3(sign_*width.x*.248,0,0)],Color("#FFDA73"),Vector3(.052,.048,width.y*.5),true)
		world._tile_layer(selected,[at+Vector3(0,0,sign_*width.y*.248)],Color("#FFDA73"),Vector3(width.x*.5,.048,.052),true)

func hit(screen:Vector2,height:=.0) -> Vector2i:
	var cell:=Site.cell(world.ground(screen,height))
	for i in 3:
		if not Site.AREA.has_point(cell):return cell
		var y:=INLET if site.geology(Site.COAST,cell)=="水域" else _height(cell)+height
		var next:=Site.cell(world.ground(screen,y))
		if cell==next:return cell
		cell=next
	return cell

func pick(screen:Vector2) -> String:
	return site.item_at(Site.COAST,hit(screen,.206))

func planning(show:bool) -> void:
	survey.visible=show
	world._clear(survey)
	if not show:return
	var groups:={}
	for x in range(Site.AREA.position.x,Site.AREA.end.x):
		for y in range(Site.AREA.position.y,Site.AREA.end.y):
			var p:=Vector2i(x,y)
			var soil:=site.geology(Site.COAST,p)
			var color:String=SOIL.get(soil,"CE5447")
			var h:float=INLET if soil=="水域" else _height(p)
			if color not in groups:groups[color]=[]
			groups[color].append(Site.world(p)+Vector3.UP*(h+.05))
	for color in groups:
		var strong:bool=color in ["4FE7F9","CE5447","66788E"]
		world._tile_layer(survey,groups[color],Color(Color(color),.59 if strong else .242),Vector3(.462,.012,.462))

func clear_ghost() -> void:
	if _edit in pieces:pieces[_edit].show()
	world._clear(cursor)
	_edit=""
	if is_instance_valid(ghost):world._replace(ghost)
	ghost=null
	preview.clear()

func begin(id:String,kind:String) -> void:
	clear_ghost()
	mark("")
	_edit=id
	if id in pieces:pieces[id].hide()
	ghost=_model(self,kind,true)
	for piece:MeshInstance3D in ghost.find_children("*","MeshInstance3D",true,false):
		piece.transparency=.336
		piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func draw(draft:Dictionary,report:Dictionary) -> void:
	if not is_instance_valid(ghost) or draft==preview:return
	preview=draft.duplicate()
	ghost.transform=pose(draft)
	world._clear(cursor)
	var footprint:=Site.bounds(draft)
	var good:=[]
	var fail:=[]
	for x in range(footprint.position.x,footprint.end.x):
		for z in range(footprint.position.y,footprint.end.y):
			var p:=Vector2i(x,z)
			var at:=Site.world(p)+Vector3.UP*(_height(p)+.157)
			if p in report.get("bad",{}):fail.append(at)
			else:good.append(at)
	var clearance:=[]
	if Site.has_door(draft.kind):
		for p:Vector2i in Site.apron(draft):clearance.append(Site.world(p)+Vector3.UP*.212)
	if report.get("network",{}).has("point"):fail.append(Site.world(report.network.point)+Vector3.UP*.247)
	world._tile_layer(cursor,good,Color(.22,.987,.6,.52) if report.ok or not fail.is_empty() else Color(.95,.39,.18,.55),Vector3(.467,.016,.467),true)
	world._tile_layer(cursor,clearance,Color(.95,.867,.162,.626),Vector3(.461,.047,.461),true)
	world._tile_layer(cursor,fail,Color(.93,.149,.129,.79),Vector3(.467,.061,.467),true)

func close() -> void:
	if not is_instance_valid(world):return
	world.level.show()
	world._set_shot(before[0],before[1],before[2],before[3],true)
	world._last_time_sample=-500
	world._update_light()
	world.marine._last_stamp=""
	world.marine._update_work()
	world._replace(self)
