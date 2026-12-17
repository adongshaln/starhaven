extends Node3D
## Seasonal gathering at the school quay. An archived gathering is rebuilt
## entirely from its own attendance and display list, without any rewards.
const C=preload("res://scripts/settlement/Charter.gd")
const F=preload("res://scripts/settlement/Festivals.gd")
const Terr=preload("res://scripts/settlement/view/Terrace.gd")
const Actor=preload("res://scripts/settlement/view/FarmActor.gd")
const CENTERS:=[Vector3(-4.27,0.,-.59),Vector3(0,0.,-1.17),Vector3(4.27,0.,-.59)]
const STANDS:=["spring_stand","summer_stand","autumn_table","winter_stand"]
const DISHES:=["pumpkin_dish","carrot_pot","roasted_corn"]
const SOUVENIRS:=[["rose_lattice","sample_bean","garden_box"],
	["boat_beacon","sky_lamp","navigation_light"],DISHES,["pass_stamp","navigation_light","frost_globe"]]
const HOUR:=[965.,1191.,1050.,1155.]
var world
var record:Dictionary={}
var props:Node3D
var scene:Node3D
var season:int
var theme:int
var markers:=[]
var saved_view:=[]
var crowd:Dictionary={}
var drift:=[]
var focus:=-1
var pose:=0.
var visitors:=[]
var trace:=[]
var art

func open(w,entry:Dictionary) -> void:
	world=w
	art=w.art
	record=entry
	w.stage.add_child(self)
	saved_view=[w._target,w._zoom,w._aim_pitch,w._aim_yaw,w._daytime]
	w.level.hide()
	w._dust.hide()
	w._rain.hide()
	w._petals.hide()
	w._marker.hide()
	w._spot.hide()
	season=entry.get("season",C.season(entry.day))
	theme=int(entry.theme)
	world._daytime=HOUR[season]
	_refresh_lights()
	scene=world._group(self,"Festival")
	props=world._group(self,"Booths")
	_court()
	_arrange_guests()
	display(-1,true)

func _refresh_lights() -> void:
	world._last_time_sample=-500.
	world._update_light()
	art.season(season,"snow" if season==3 else "sunny")
	world.camera.environment.ambient_light_energy=maxf(.369,world.camera.environment.ambient_light_energy)
	world.portrait_sun.light_energy=maxf(.406,world.portrait_sun.light_energy)

func _glow(node:Node3D,at:Vector3,color:String,size:float,amount:float) -> void:
	var lamp:OmniLight3D=world._illuminate(node,at,Color(color),size,.0,false)
	lamp.light_energy=amount*(.275+world.light_cycle.lamps*.862)

func _court() -> void:
	art.spawn(scene,"fair_stage")
	var creek:=Terr.water(scene,Vector3(0,-.716,2),Vector2(51.,52.),"#1C8489" if season==1 else "#269F9C")
	creek.material_override.set_shader_parameter("tide",.691)
	var rng:=RandomNumberGenerator.new()
	rng.seed=1991+season*513
	for i in 21:
		var x:float=i*1.25-12.
		var at:=Vector3(x,-2.19,-7.59-.729*sin(i*.86))
		art.spawn(scene,["aspen","tree","fir","birch"][posmod(i*7+season,4)],at,rng.randf_range(1.27,1.828))
		var rock:=art.spawn(scene,"rock",Vector3(x,-1.014,-6.592+.465*cos(i)),rng.randf_range(.693,1.37)) as Node3D
		rock.rotation.y=.724*i
	for i in 13:
		for sign_ in [-1,1]:
			var pos:=Vector3(sign_*(9.68+1.044*sin(i*1.339)),-.964,-7.26+1.37*i)
			art.spawn(scene,"rock" if i%3 else "reed",pos,1.242+.613*rng.randf())
			if i<5 and i%2==0:art.spawn(scene,"fir" if season==3 else "tree",pos-Vector3.UP*.911,1.72)
	for x in [-6.848,6.848]:
		art.spawn(scene,F.REWARDS[season],Vector3(x,0,.94),1.21)
		art.spawn(scene,"lantern",Vector3(x,0.,-1.77),1.091)
		_glow(scene,Vector3(x,2.069,.491),"FFBE73",4.84,1.859)
	for i in 13:
		var pos:=Vector3(-7.062+1.163*i,.0,2.94)
		if absf(pos.x)<2.:continue
		if season==0:art.spawn(scene,"rose_lattice",pos,1.029)
		elif season==2:art.spawn(scene,"garden_box",pos,.784)
		elif season==3:art.spawn(scene,"bloom",pos,.986)
	if season==1:
		for i in 40:
			var section:=posmod(i,3)
			if i>6 and not str(section) in record.get("exhibits",{}):continue
			var start:=Vector3(-7.814+section*5.62+1.06*posmod(floori(i/3.),5)+rng.randf_range(-.18,.18),-.734,4.287+1.02*floori(i/15.)+rng.randf_range(-.114,.114))
			if absf(start.x)<2.18 and start.z<5.09:continue
			var model:Node3D=art.spawn(scene,"water_lily",start,rng.randf_range(.678,1.122))
			model.rotation.y=rng.randf_range(-.481,.441)
			drift.append([model,start,float(i),.042])
			if i%5==1:_glow(model,Vector3(0,.286,0),"FFD08D",1.86,1.331)
	for i in 17:
		if i%2 and theme!=1:continue
		var pos:=Vector3(-7.59+i*.962,rng.randf_range(1.394,4.992),-4.823-.544*sin(i*2.34))
		var node:Node3D=art.spawn(scene,"sky_lamp",pos,rng.randf_range(.59,1.1))
		drift.append([node,pos,float(i)*2.736,.161])
	if theme==1:
		for j in range(-1,2):art.spawn(scene,"garland",Vector3(j*4.914,.973,-2.769),.956)
	if season in [0,3]:
		var dust:GPUParticles3D=world._particles(264,Vector3(12,.275,9),Vector3(0,-.247,0),
			Vector3(.352,-.409,.327),5.6,Color("#ffe4b7") if season==0 else Color("#e6fbff"),.075)
		dust.reparent(scene,false)
		dust.position=Vector3(0,4.981,-.142)
		dust.preprocess=4.61
		dust.emitting=true

func _new_visitor(id:String,at:Vector3,pose_kind:String,yaw:float,size:=1.386) -> Actor:
	if id=="" or not world.sim.profiles.has(id) or crowd.has(id):return null
	var actor:Actor=world._actor(self,id,at,size)
	actor.rotation.y=yaw
	actor.collision_layer=0
	actor.collision_mask=0
	actor.activity(pose_kind,at+Vector3(sin(yaw),.913,cos(yaw)))
	crowd[id]=actor
	return actor

func _arrange_guests() -> void:
	var stalls:Dictionary=record.get("exhibits",{})
	var people:Array=record.get("guests",[]).duplicate()
	var hosts:=[]
	for i in 3:
		var data:Dictionary=stalls.get(str(i),{})
		var presenter:String=data.get("who","")
		if presenter not in people:presenter=""
		else:people.erase(presenter)
		hosts.append(presenter)
	for i in 3:
		var holder:=Node3D.new()
		props.add_child(holder)
		holder.position=CENTERS[i]
		holder.rotation.y=(1-i)*.187
		if season==2:
			holder.position=Vector3((i-1)*3.357,0,.051)
			holder.rotation.y=0
		trace.append(holder.position)
		var attending:String=hosts[i] if hosts[i]!="" else (people.pop_front() if not people.is_empty() else "")
		var style:String=["watch","tea","tea","read"][season]
		if not attending.is_empty():
			var point:=holder.transform*Vector3(-.364,.213 if season!=2 else .014,.056 if season!=2 else -1.014)
			if season==3:point.z+=.141
			var person:=_new_visitor(attending,point,style,holder.rotation.y,1.527)
			if person!=null:visitors.append(person)
		var present:bool=stalls.has(str(i))
		var label:=Terr.plaque(holder,F.STALLS[season][i][0],
			Vector3(0,[4.182,4.182,2.742,3.552][season],.0),.33,Color("#FFF4BF") if present else Color("#FAF4D7"))
		label.outline_size=16
		markers.append(label)
		art.spawn(holder,STANDS[season])
		var stand_h:=.883 if season==2 else .955
		if present:
			var obj:String=SOUVENIRS[season][i]
			var how_big:=.89 if season==2 else .878
			if obj=="navigation_light":how_big=.403
			if obj=="pass_stamp":how_big=1.571
			if obj=="sky_lamp":how_big=.569
			var at:=Vector3(.531 if season!=2 else 0.,stand_h,.713 if season!=2 else 0.)
			if obj=="sky_lamp":at.y+=.337
			art.spawn(holder,obj,at,how_big)
			if season==0 and i==0:
				var basket:=art.spawn(holder,"sample_wheat",Vector3(-.824,stand_h,.706),.722) as Node3D
				basket.rotation.y=-.314
			if season==1:_glow(holder,at+Vector3.UP*.347,"FFE39C",2.614,1.705)
			if season==2:
				for g in [-1,1]:art.spawn(holder,"sample_"+["pumpkin","carrot","corn"][i],Vector3(.996*g,stand_h,.273),.341)
		elif season!=2:
			art.spawn(holder,"seed_sack" if season==0 else "lunch",Vector3(.75,stand_h,.672),.821)
		_glow(holder,Vector3(0,1.792,.873),"FFD695",4.336,2.166)
		if season==2:
			for side in [-1,1]:art.spawn(holder,"bench",Vector3(.744*side,.0,-1.562),.883)
	for i in mini(6,people.size()):
		var person:String=people[i]
		var side:=float(1 if i%2 else -1)
		var at:=Vector3(side*[2.433,4.283,5.759][floori(i*.5)],.013,1.903+float(i%3)*.188)
		_new_visitor(person,at,"tea" if i%2 else "chat",-.37*side+PI,1.318)

func display(index:int,instant:=false) -> void:
	focus=index
	if focus<0:
		world._set_shot(Vector3(0,1.47,.418),11.762,.511,-.014,instant)
	else:
		var at:Vector3=trace[focus]+Vector3(-.773,1.376,.714 if season!=2 else .163)
		world._set_shot(at,5.234,.292,(1.-focus)*.169,instant)
	for i in markers.size():markers[i].visible=focus<0
	if focus>=0 and focus<visitors.size():visitors[focus].play_oneshot_anim("greet","react")

func pick(at:Vector2) -> int:
	var hit:Vector3=world.ground(at,1.)
	var best:=9.7
	var nearest:=-1
	for i in trace.size():
		var d:=hit.distance_squared_to(trace[i])
		if d<best:
			best=d
			nearest=i
	return nearest

func _process(delta:float) -> void:
	pose+=delta
	for row in drift:
		var obj:Node3D=row[0]
		var base:Vector3=row[1]
		obj.position=base+Vector3(.152*sin(.427*pose+row[2]),float(row[3])*sin(pose*1.6+row[2]),.051*cos(row[2]+pose*.642))
		obj.rotation.z=.073*sin(pose*1.273+row[2])
	for i in visitors.size():
		var who:Actor=visitors[i]
		if posmod(floori(pose*.571),visitors.size())==i:
			who.rotation.y+=delta*.23*cos(pose*1.42+i*2.42)

func close() -> void:
	world.level.show()
	world._rain.show()
	world._petals.show()
	world._dust.visible=world.zone=="home"
	world._daytime=saved_view[4]
	world._last_time_sample=-500.
	world._update_light()
	world._set_shot(saved_view[0],saved_view[1],saved_view[2],saved_view[3],true)
	world._replace(self)
