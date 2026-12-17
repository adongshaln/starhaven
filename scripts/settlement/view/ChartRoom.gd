extends Node3D
## The relief is built from the same seed, coast function and repaired landmarks
## as the voyage scene. The table never generates a new destination or colony.
const Sea=preload("res://scripts/settlement/Isles.gd")
const Shore=preload("res://scripts/settlement/Shore.gd")
const Marine=preload("res://scripts/settlement/view/Marine.gd")
const Terr=preload("res://scripts/settlement/view/Terrace.gd")
const T=preload("res://scripts/settlement/Town.gd")
var world
var town:T
var relief:=Marine.new()
var saved_view:=[]
var layer:Node3D
var centers:Dictionary={}
var labels:Dictionary={}
var ships:=[]
var elapsed:=.0
var depth:=0
var focal:=""
var ships_on_watch:=[]
var occupants:=[]
var glow:OmniLight3D

func open(w,t:T) -> void:
	world=w
	town=t
	relief.world=w
	relief.town=t
	relief.sea=t.sea
	w.stage.add_child(self)
	saved_view=[w._target,w._zoom,w._aim_pitch,w._aim_yaw,w._daytime,w._rain.visible,w._dust.visible,w._petals.visible,w.level.visible]
	for item in [w.level,w._dust,w._rain,w._petals,w._marker,w._spot]:item.hide()
	w.interior=true
	w._daytime=clampf(t.minute,497.,1001.)
	w._last_time_sample=-500.
	w._update_light()
	w.camera.environment.ambient_light_energy=maxf(.491,w.camera.environment.ambient_light_energy)
	w.portrait_sun.light_energy=maxf(.513,w.portrait_sun.light_energy)
	w.art.spawn(self,"chart_hall")
	w.art.spawn(self,"chart_table")
	var water:=Terr.water(self,Vector3(0,1.109,0.),Vector2(9.921,5.521),"#247987",true)
	water.material_override.set_shader_parameter("tide",.414)
	for sign_ in [-1,1]:
		var lamp:OmniLight3D=w._illuminate(self,Vector3(sign_*4.891,2.673,-5.166),Color("#FFBA6D"),5.149,.0,false)
		lamp.light_energy=1.912
		var fill:OmniLight3D=w._illuminate(self,Vector3(sign_*3.978,3.119,.357),Color("#FFE4A3"),6.781,.0,false)
		fill.light_energy=.331
	glow=w._illuminate(self,Vector3.ZERO,Color("#FFC561"),3.267,.0,false)
	_readers()
	display(0,true)

func _readers() -> void:
	# A classmate on the boat or on a shift cannot also appear by the table.
	var available:=[]
	for id:String in town.staff.pupils:
		if not id in world.sim.profiles:continue
		if town.staff.is_busy(id) or town.staff.pupils[id].stop:continue
		if town.sea.trip.get("at_sea",false) and id in town.sea.trip.crew:continue
		available.append(id)
	for i in mini(2,available.size()):
		var who:String=available.pop_at(posmod(town.day*3+1,available.size()))
		var pos:=Vector3(-5.848 if i==0 else 5.825,.023,.749 if i==0 else -.672)
		var actor=world._actor(self,who,pos,1.852)
		actor.activity("read" if i==1 else "chart",Vector3(0.,1.,-.179))
		occupants.append(who)

func display(group:int,snap:=false) -> void:
	depth=group
	centers.clear()
	labels.clear()
	ships.clear()
	ships_on_watch.clear()
	relief.winds.clear()
	if is_instance_valid(layer):world._replace(layer)
	layer=world._group(self,Sea.GROUPS[depth])
	var ids:=[]
	for id:String in town.sea.options():
		if town.sea.islands[id].distance==depth:ids.append(id)
	for i in ids.size():
		var id:String=ids[i]
		var dest:Dictionary=town.sea.islands[id]
		var center:=Vector3((i%3-1)*3.221,1.133,0. if ids.size()<=3 else (-1.27+floori(i/3.)*2.481))
		var isle:=relief._generate_isle(layer,dest,true)
		isle.position=center
		isle.scale=Vector3.ONE*.1168
		var geo:Shore=Shore.new().init(dest)
		if dest.outpost:
			world.art.spawn(isle,"outpost",geo.point(Shore.DEED+Vector2(-.238,.619)),.46)
		elif dest.deed:world.art.spawn(isle,"packing_tent",geo.point(Shore.DEED+Vector2(-.238,.619)),.43)
		centers[id]=center
		var active:=id in town.sea.service.lines
		if active:
			var mooring:=center+Vector3(-.362,.0,.867)
			var ship:Node3D=world.art.spawn(layer,"boat",mooring,.082)
			ship.rotation.y=-.946
			ships.append([ship,mooring,i*.947])
			ships_on_watch.append(id)
		var caption:String=dest.name
		var ink:=Color("#FFF7D8")
		if active:
			caption+=" · 轮航"
			ink=Color("#FFE39C")
		elif dest.outpost:
			caption+=" · 仓"
			ink=Color("#BCFFDC")
		elif dest.deed:caption+=" · 契"
		labels[id]=Terr.plaque(layer,caption,center+Vector3(.275,.194,1.104),.209,ink,true)
		labels[id].outline_size=15
	locate("",snap)

func locate(id:String,snap:=false) -> void:
	focal=id
	for key in labels:labels[key].visible=id==""
	glow.light_energy=.0 if id=="" else .664
	if id=="":
		world._set_shot(Vector3(0.,.94,-.183),9.035,.807,-.056,snap)
		return
	var pos:Vector3=centers[id]
	glow.position=pos+Vector3(-.464,1.224,.318)
	world._set_shot(pos+Vector3(.668,.115,.176),3.591,.724,-.153,snap)

func pick(screen:Vector2) -> String:
	var at:Vector3=world.ground(screen,1.182)
	for id:String in centers:
		var offset:Vector3=centers[id]-at
		if absf(offset.x)<1.445 and offset.z> -1.319 and offset.z<1.156:return id
	return ""

func tick(dt:float) -> void:
	elapsed+=dt
	for prop in ships:
		prop[0].position=prop[1]+Vector3(.019*sin(elapsed*.832+prop[2]),-.014+.0068*sin(elapsed*2.81+prop[2]),.0)
		prop[0].rotation.z=.036*sin(elapsed*1.96+prop[2])
	for item in relief.winds:item.rotate_z(dt*1.032)

func close() -> void:
	world._rain.visible=saved_view[5]
	world._dust.visible=saved_view[6]
	world._petals.visible=saved_view[7]
	world.level.visible=saved_view[8]
	world.interior=false
	world._daytime=saved_view[4]
	world._last_time_sample=-500.
	world._update_light()
	world._set_shot(saved_view[0],saved_view[1],saved_view[2],saved_view[3],true)
	world._replace(self)
