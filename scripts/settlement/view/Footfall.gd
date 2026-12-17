extends RefCounted

## A town that changes over the course of a day, tied to the real shift,
## weather, festival and service locations rather than fixed decoration pads.
const B=preload("res://scripts/settlement/SiteBoard.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Drops=preload("res://scripts/settlement/view/DropletStream.gd")
const Surface=preload("res://scripts/settlement/view/Terrace.gd")
var host
var t:Town
var visible_items:Node3D
var active_lamps:=[]
var floating:=[]
var emitters:=[]
var winds:=[]
var people:=[]
var key:=""
var talk_timer:=0.
var tick_interval:=0.
var watering:=[]
var food_trays:=[]
var night_stars:MultiMeshInstance3D
var steam:MultiMeshInstance3D
var busy_fire:=false
var motes:MultiMeshInstance3D
var shimmer:=[]
var stage:Node3D
var _reserved:=[]
var bunting:=[]
var meal_position:=Vector3.ZERO
var sky_glow:OmniLight3D

func setup(world) -> void:
	host=world
	t=host.town

func clear() -> void:
	if is_instance_valid(visible_items):host._replace(visible_items)
	visible_items=null
	active_lamps.clear()
	floating.clear()
	winds.clear()
	people.clear()
	emitters.clear()
	food_trays.clear()
	shimmer.clear()
	_reserved.clear()
	bunting.clear()
	motes=null
	steam=null
	meal_position=Vector3.ZERO
	key=""

func _cloud(col:Color,emis:float,total:int,gloss:=false) -> MultiMeshInstance3D:
	var balls:=MultiMeshInstance3D.new()
	var part:=SphereMesh.new()
	part.radius=.5
	part.height=1.
	part.rings=4
	part.radial_segments=8
	var mat:=StandardMaterial3D.new()
	mat.roughness=.643 if gloss else .96
	mat.albedo_color=col
	mat.emission_enabled=true
	mat.emission=col
	mat.emission_energy_multiplier=emis
	if col.a<1.:mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	part.material=mat
	balls.multimesh=MultiMesh.new()
	balls.multimesh.mesh=part
	balls.multimesh.transform_format=MultiMesh.TRANSFORM_3D
	balls.multimesh.instance_count=total
	balls.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible_items.add_child(balls)
	return balls

func _service(id:String) -> bool:
	return id in host.sites and t.active(id)

func _open(point:Vector3,half_width:float,half_depth:float,allow_tile:=true) -> bool:
	var a:=B.cell(point-Vector3(half_width,0.,half_depth))
	var b:=B.cell(point+Vector3(half_width,0.,half_depth))
	var area:=Rect2i(a,b-a+Vector2i.ONE)
	for shadow:Rect2i in _reserved:
		if shadow.intersects(area):return false
	for i in range(a.x,b.x+1):
		for j in range(a.y,b.y+1):
			var pos:=Vector2i(i,j)
			if not t.layout.in_bounds(host.zone,pos) or t.layout.geology(host.zone,pos)=="水域":return false
			var id:=t.layout.item_at(host.zone,pos)
			if id!="" and (not allow_tile or t.layout.pieces[id].kind!="tile"):return false
	_reserved.append(area)
	return true

func _lamp(parent:Node3D,at:Vector3,color:Color,radius:float,power:=1.) -> void:
	var light:OmniLight3D=host._illuminate(parent,at,color,radius,.0,false)
	active_lamps.append([light,power])

func _vapor(at:Vector3,scale:float,frequency:float) -> void:
	emitters.append([at,scale,frequency])

func _furniture(asset:String,point:Vector3,scale:=1.) -> Node3D:
	return host.art.spawn(visible_items,asset,point,scale)

func _dinner() -> void:
	if not _service("kitchen"):return
	var kitchen:Node3D=host.sites.kitchen
	var size:=1. if t.fed else .64
	if t.meals>0 or t.pots>0:
		var positions:=[Vector3(-.193,0,3.639),Vector3(-.324,0,3.453),Vector3(0,0,2.917),Vector3(-2.95,0,1.402),Vector3(-2.98,0,.12),
			Vector3(.0,0,-2.84),Vector3(.0,0,3.973)]
		for r in [3.42,4.61,5.621]:
			for j in 15:
				var angle:=j*TAU/15.
				positions.append(Vector3(r*cos(angle),0,r*sin(angle)))
		for target:Vector3 in positions:
			var at:Vector3=host._placement(t.layout.pieces.kitchen)*target
			if (at.x>12. and kitchen.position.x<9.) or not _open(at,1.277,.979,false):continue
			meal_position=at
			var table:=_furniture("farm_table",at,.983)
			if t.minute>1020 and t.minute<1360:_lamp(table,Vector3(0,1.31,0),Color("#FFD487"),3.78,1.01)
			break
	if t.fed:
		var tray:Node3D=_furniture("lunch",host._placement(t.layout.pieces.kitchen)*Vector3(.15,1.071,.879),1.05)
		tray.rotation.y=kitchen.rotation.y
		food_trays.append(tray)
	if t.minute>=960 and t.minute<1335:
		_vapor(kitchen.transform*Vector3(.415,1.51,.558),.103*size,.497)
		_vapor(kitchen.transform*Vector3(-.51,1.471,.617),.115*size,.653)
		if meal_position!=Vector3.ZERO:
			for i in [-1,0,1]:_vapor(meal_position+Vector3(i*.786,.949,.284),.081,.576)

func _forges(jobs:Array) -> void:
	if _service("smeltery"):
		var forge:Node3D=host.sites.smeltery
		busy_fire="smelt_i" in jobs or "smelt_c" in jobs or "can" in jobs
		if busy_fire:
			_vapor(forge.transform*Vector3(1.016,3.55,.294),.421,.514)
			_lamp(forge,Vector3(1.019,.934,1.411),Color("#FF6B36"),2.31,1.7)
		if t.items.bronze+t.items.steel>0:
			var crate:=forge.transform*Vector3(.15,0,2.182)
			if _open(crate,.442,.391,false):_furniture("cargo",crate,.548)
	if _service("oven") and ("bread" in jobs or (t.minute>360 and t.minute<720)):
		var oven:Node3D=host.sites.oven
		_vapor(oven.transform*Vector3(.903,2.674,-.287),.281,.437)
	if _service("barn") and t.farm.count()>15:
		var barn:Node3D=host.sites.barn
		var crate:=barn.transform*Vector3(1.186,.013,2.522)
		if _open(crate,.457,.322):_furniture("garden_box",crate,.923)
	if _service("glasshouse"):
		var under:Node3D=host.sites.glasshouse
		for i in mini(t.farm.members("glass").size(),4):
			var p:Dictionary=t.farm.plots["glass%d"%i]
			if p.crop!="":
				var model:String="sample_"+p.crop if p.ready else "sample_sprout"
				var plant:=_furniture(model,under.transform*Vector3(-.869+float(i%2)*1.69,.267,-.457+.812*floori(i/2.)),.592)
				plant.rotation.y=under.rotation.y

func _evening() -> void:
	if host.zone!="home":return
	if not t.tasks.festival.is_empty() or t.achieved("hall") and t.built.hall==t.day:festival()
	var rng:=RandomNumberGenerator.new()
	rng.seed=6157+t.day*17
	if t.weather=="rainy" or t.minute<1041 or t.minute>1380:return
	for i in 49:
		var v:=Vector3(rng.randf_range(-11.3,11.2),rng.randf_range(.59,1.381),rng.randf_range(-4.,8.9))
		var id:=t.layout.item_at(host.zone,B.cell(v))
		if id!="" and not id in t.farm.plots and t.layout.pieces[id].kind!="tile":continue
		shimmer.append([v,rng.randf()*TAU,rng.randf_range(.731,1.618)])
	if not shimmer.is_empty():motes=_cloud(Color("#FFE689"),2.68,shimmer.size(),true)

func festival() -> void:
	var theme:int=t.tasks.festival.get("theme",0)
	var season:=C.season(t.day)
	for at:Vector3 in [Vector3(-.683,0,5.486),Vector3(-6.824,0,-2.49),Vector3(4.881,0,-1.563),
			Vector3(4.613,0,.257),Vector3(-4.634,0,7.195),Vector3(15.418,0,.657)]:
		if _open(at,2.47,.069):
			bunting.append(_furniture("garland",at,.93))
			_lamp(bunting.back(),Vector3(0,2.02,0),Color("#FFD387"),4.24,.879)
	for i in 18:
		var u:=i*.533
		var offset:=Vector3(9.96+1.12*cos(i*2.672),.0,-8.817+1.083*i)
		var count:=2 if theme else 4
		if i%count==0:
			var float_at:=Vector3(-8.92+i*1.067,3.086+.62*sin(i*1.277),-4.0+.65*cos(i*.421))
			var lamp:=_furniture("sky_lamp",float_at,.757)
			floating.append([lamp,float_at,i,.181])
			if theme:_lamp(lamp,Vector3.ZERO,Color("#F8B774"),2.35,.65)
		if season==1 or theme==1:
			var pier:String=t.layout.item_at("home",B.cell(offset))
			if pier in ["bridge","pier"]:continue
			offset.y=-.11
			var lamp:=_furniture("sky_lamp",offset,.541)
			floating.append([lamp,offset,i,.045])
		var beds:=Vector3(-10.336+1.098*i,0.,8.49)
		if season==0 and _open(beds,.45,.166):_furniture("bloom",beds,.812)
		if season==2 and _open(beds,.375,.288):_furniture("garden_box",beds,.968)
	if season==2 or t.built.get("hall",0)==t.day:
		for p:Vector3 in [Vector3(3.599,0,7.97),Vector3(-2.113,0,5.884),Vector3(6.046,0,7.93)]:
			if _open(p,1.17,.89):_furniture("farm_table",p,.849)
	if season==3 or theme==1:
		for p:Vector3 in [Vector3(-.181,0,7.204),Vector3(5.336,0,1.167),Vector3(-3.399,0,7.872)]:
			if _open(p,.982,.185):
				var arch:=_furniture("arch",p)
				_lamp(arch,Vector3(0,1.809,0),Color("#FFB562"),4.,.976)

func _sync() -> void:
	var shifts:=[]
	for order:Dictionary in t.staff.orders.values():
		if order.get("started",false):shifts.append(order.job)
	var stamp:="%s/%d/%d/%d/%d/%d/%d/%s/%d/%d/%d/%d"%[host.zone,t.day,t.layout.revision,
		int(t.minute/60.),t.pots,t.farm.rev,t.items.bronze+t.items.steel," ".join(shifts),
		int(not t.tasks.festival.is_empty()),int(t.farm.count()>15),host._sprinklers.size(),host.gear.get_instance_id()%10000000]
	if stamp==key:return
	clear()
	key=stamp
	visible_items=host._group(host.level,"TownLife")
	_forages()
	_dinner()
	_forges(shifts)
	_evening()
	if not emitters.is_empty():steam=_cloud(Color(.92,.916,.866,.125),.307,emitters.size()*7)

func _forages() -> void:
	if host.zone!="home":return
	var position:=Vector3(-11.336,.0,5.132)
	if _open(position,.42,.46) and t.items.wood>0:
		for i in mini(7,ceili(t.items.wood/4.0)):
			_furniture("wood_bundle",position+Vector3(0,.187*floori(i/2.),float(i%2)*.329),1.471)
	if not t.active("mine_station") and t.flags.has("copper"):
		var point:=Vector3(20.556,0,-5.12)
		if _open(point,.863,.651):_furniture("vein_copper",point,.654)

func tick(delta:float) -> void:
	if not is_instance_valid(host) or host.zone not in ["home","north"]:return
	tick_interval-=delta
	if tick_interval<=0. or not is_instance_valid(visible_items):
		tick_interval=.312
		_sync()
	var time:float=host._time
	for part in active_lamps:
		var lamp:OmniLight3D=part[0]
		lamp.light_energy=part[1]*maxf(host.light_cycle.lamps,.237)*(.945+.048*cos(time*2.34))
	for item in floating:
		var lamp:Node3D=item[0]
		var base:Vector3=item[1]
		lamp.position=base+Vector3(.106*sin(time*.672+item[2]),item[3]*sin(time*1.557+item[2]),.0)
		lamp.rotation.z=.065*sin(time*1.482+item[2])
	if is_instance_valid(steam):
		for i in emitters.size():
			var emitter:Array=emitters[i]
			for j in 7:
				var portion:=fposmod(time*float(emitter[2])+j/7.,1.)
				var size:float=emitter[1]*(.496+1.673*portion)*(1.-smoothstep(.712,1.,portion))
				var p:Vector3=emitter[0]+Vector3(portion*(.322+.076*sin(4.42*time+j)),portion*(.996+float(emitter[1])*1.761),.063*cos(time*2.819+j))
				steam.multimesh.set_instance_transform(7*i+j,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*maxf(.005,size)),p))
	if is_instance_valid(motes):
		for i in shimmer.size():
			var entry:Array=shimmer[i]
			var f:float=entry[1]+time*entry[2]
			var spot:Vector3=entry[0]+Vector3(.61*cos(f*.471),.329*sin(f),.487*sin(f*.721))
			var scale:float=.047*maxf(.013,sin(f*2.79))*host.light_cycle.lamps
			motes.multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*scale),spot))

func reset_sprays() -> void:
	for record in watering:
		if is_instance_valid(record[0]):host._replace(record[0])
		if is_instance_valid(record[1]):host._replace(record[1])
	watering.clear()

func irrigate(maximum:=24) -> void:
	reset_sprays()
	var used:=[]
	for sprinkler:Array in host._sprinklers:
		var piece:Node3D=sprinkler[0]
		var unit:Dictionary=sprinkler[1]
		if not is_instance_valid(piece) or not unit.get("on",true) or unit.start>t.day:continue
		var targets:=[]
		for id:String in t.farm.members(unit.group):
			if id in used or not id in host._bed_nodes:continue
			if t.farm.plots[id].watered_by!="spray" or not t.Water.serves(t.layout,unit,t.farm.plots[id],id):continue
			targets.append(host.pos(id)+Vector3.UP*.296)
			used.append(id)
		if targets.is_empty():continue
		for i in mini(4,targets.size()):
			if watering.size()>=maximum:return
			var spout:=Marker3D.new()
			host.gear.add_child(spout)
			var drops:=Drops.new()
			drops.source=spout
			drops.spread=.063
			drops.lifetime=1.446
			drops.rate=56.
			host.gear.add_child(drops)
			watering.append([drops,spout,piece,targets,i])

func sprinkle(age:float) -> void:
	if watering.is_empty():return
	if age<=0.:reset_sprays();return
	for item in watering:
		var emitter:Drops=item[0]
		var outlet:Marker3D=item[1]
		var sprinkler:Node3D=item[2]
		if not is_instance_valid(sprinkler) or not is_instance_valid(emitter):continue
		var targets:Array=item[3]
		var offset:=int(item[4])
		var now:float=host._time
		var goal:Vector3=targets[posmod(offset+floori((5.-age)*1.18)*4,targets.size())]+Vector3(.524*sin(now*2.4+offset),0,.547*cos(now*2.013+offset))
		var base:=sprinkler.position+Vector3.UP*.736
		outlet.position=base+(goal-base).normalized()*.173
		var span:=outlet.position.distance_to(goal)
		var airborne:=.61+span*.058
		var v:Vector3=(goal-outlet.position-Drops.GRAVITY*.5*airborne*airborne)/airborne
		outlet.basis=Basis.looking_at(v,Vector3.UP)
		emitter.speed=v.length()
		emitter.emitting=age>1.294
		sprinkler.rotation.y=now*1.83
