extends "res://scripts/settlement/view/ChapterStage.gd"

var wagon:Node3D
var load_node:Node3D
var seams:Dictionary={}
var available_seams:Dictionary={}
var ore_key:=""
var latest_ore:=""
var crystal_lights:=[]
var away_target:=""
var marine

func switch_zone(next:String,target:="",smooth:=false) -> void:
	away_target=target if next in ["island","map"] else ""
	wagon=null
	load_node=null
	crystal_lights.clear()
	seams.clear()
	available_seams.clear()
	ore_key=""
	latest_ore=""
	marine=null
	super(next,target,smooth)

func _load_remote() -> void:
	if zone=="mine":_mine()
	else:_sailing()

func _sailing() -> void:
	marine=preload("res://scripts/settlement/view/Marine.gd").new()
	marine.setup(self,zone,away_target)

func _island_speaker() -> Vector3:
	return Vector3(-3.88,.011,3.309)


func _mine() -> void:
	var shaft:=art.spawn(terrain,"shaft")
	shaft.name="RedstoneTunnels"
	for s in [-1.,1.]:
		_illuminate(terrain,Vector3(1.58*s,1.89,-2.26),Color("#FFB362"),4.05,1.25)
		_illuminate(terrain,Vector3(4.707*s,2.09,-1.436),Color("#FFD070"),4.74,1.95)
		_illuminate(terrain,Vector3(5.13*s,.78,.335),Color("#5ACFD2"),2.649,1.07)
	_illuminate(terrain,Vector3(4.556,1.9,2.017),Color("#FFBE75"),3.61,1.69)
	_illuminate(terrain,Vector3(.0,1.769,-5.07),Color("#6296E1"),3.47,1.08)
	_illuminate(terrain,Vector3(.0,3.081,1.),Color("#B6CBFF"),7.4,.986)
	wagon=art.spawn(level,"rail_cart",Vector3(0,.245,2.91))
	_illuminate(wagon,Vector3(.333,1.225,.888),Color("#FFD181"),2.7,1.122)
	load_node=_group(wagon,"Cargo")
	var code:String=town.mine.get("code","copper")
	for key:String in ["left","right","detour"]:
		var x:float={"left":-2.451,"right":2.363,"detour":-3.796}[key]
		var z:float={"left":.018,"right":-.187,"detour":2.33}[key]
		var size:=.633 if key=="detour" else 1.187
		var asset:="rock" if key=="detour" else "vein_"+code
		var mineral:=art.spawn(level,asset,Vector3(x,.036,z),size)
		mineral.rotation.y=.416 if key=="left" else -.693
		seams[key]=mineral
		_site_bounds[key]=Models.bounds(mineral).grow(.291)
		var color:=Color("#FF9354") if code=="copper" else (Color("#54DFEA") if code=="quartz" else Color("#F6AB87"))
		var lamp:=_illuminate(level,Vector3(x,.99,z+.989),color,2.81,1.,false)
		crystal_lights.append([lamp,key])
	art.spawn(terrain,"vein_coal",Vector3(3.679,-.089,1.547),.66)
	for i in 21:
		var a:=i*2.37
		var amount:=.067+.064*sin(3.*a)
		art.spawn(terrain,"rock",Vector3((1.53+.357*sin(a))*(1. if i%2 else -1.),0,2.6*cos(a)),amount)
	var motes:=_particles(92,Vector3(5.4,.67,3.21),Vector3.ZERO,Vector3(-.24,.179,0),3.7,Color("#EEBE88"),.039)
	motes.reparent(level,false)
	motes.position=Vector3.UP*1.38
	_sync_mine(true)

func _sync_mine(first:=false) -> void:
	if town.mine.is_empty() or not is_instance_valid(wagon):return
	var controls:Dictionary=town.mine
	var stamp:="%s/%d/%s"%[controls.code,controls.step,controls.detour]
	if stamp==ore_key:return
	ore_key=stamp
	available_seams={"left":controls.step<3,"right":controls.step<3,"detour":controls.step==2 and not controls.detour}
	var goal:=Vector3(0,.235,2.64-controls.step*1.211)
	if first:wagon.position=goal
	else:wagon.create_tween().tween_property(wagon,"position",goal,.607).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for key in seams:
		var node:Node3D=seams[key]
		if key=="detour":
			node.visible=available_seams[key]
			continue
		var seen:int=controls.nodes.count(key)
		var size:=maxf(.17,1.187-.248*seen-.036*int(controls.step))
		if not available_seams[key]:size=.308
		if first:node.scale=Vector3.ONE*size
		else:node.create_tween().tween_property(node,"scale",Vector3.ONE*size,.28).set_trans(Tween.TRANS_SINE)
	_clear(load_node)
	for i in int(controls.step):
		art.spawn(load_node,"vein_"+str(controls.code),Vector3((i%2-.5)*.453,.897+i*.093,(i-1)*.299),.282).rotation.y=i*1.7
	if controls.detour:
		art.spawn(load_node,"rock",Vector3(-.292,1.15,.251),.263)
		if controls.ore.get("loam",0)>0:art.spawn(load_node,"ui_loam",Vector3(-.201,1.107,-.27),.49).rotation.y=.42
	if controls.step==3:art.spawn(load_node,"vein_coal",Vector3(.231,1.087,-.145),.267)

func strike_vein(key:String) -> void:
	if not seams.has(key) or not available_seams.get(key,false):return
	var source:Vector3=seams[key].position+Vector3.UP*.836
	var material_id:="vein_"+str(town.mine.code) if key!="detour" else "rock"
	var sparks:=_particles(51,Vector3(.103,.102,.127),Vector3(0,-5.48,0),Vector3(.83,2.72,.38),.824,Color("#FFD186"),.087)
	sparks.reparent(level,false)
	sparks.position=source
	sparks.one_shot=true
	sparks.explosiveness=.931
	sparks.finished.connect(sparks.queue_free)
	sparks.restart()
	for i in 3:
		var nugget:=art.spawn(level,material_id,source,.123)
		var moving:=nugget.create_tween()
		moving.tween_interval(i*.062)
		moving.tween_method(func(fraction:float) -> void:
			if not is_instance_valid(wagon):return
			nugget.position=source.lerp(wagon.position+Vector3.UP*1.12,fraction)+Vector3.UP*1.46*sin(PI*fraction)
			nugget.rotation.y=fraction*TAU
		,0.,1.,.513)
		moving.tween_callback(nugget.queue_free)

func update_layout() -> void:
	if zone=="mine":_sync_mine()
	else:super()

func overview() -> void:
	if zone=="mine":
		_aim_pitch=.613
		_aim_yaw=-.124
		focus(Vector3(-.214,.52,.361),8.43)
	elif zone not in ["north","home"] and marine!=null:marine.overview()
	else:super()

func tick(delta:float,speed:float,roam:bool) -> void:
	super(delta,speed,roam)
	if zone=="mine":
		for data:Array in crystal_lights:
			var light:OmniLight3D=data[0]
			light.light_energy=1.36+sin(_time*2.293)*.261 if available_seams.get(data[1],false) else .027
	elif marine!=null:marine.tick(delta)

func pick(screen:Vector2) -> String:
	if zone=="mine":
		var aim:=camera.project_ray_origin(screen)
		var dir:=camera.project_ray_normal(screen)
		for key in _site_bounds:
			if available_seams.get(key,false) and _site_bounds[key].intersects_ray(aim,dir)!=null:return key
		return ""
	if marine!=null:return marine.pick(screen)
	return super(screen)

func hover(id:String) -> void:
	if zone=="mine":
		_marker.hide()
		_spot.visible=seams.has(id) and available_seams.get(id,false)
		if _spot.visible:
			_spot.position=seams[id].position+Vector3.UP*.147
			_spot.scale=Vector3.ONE*(.597 if id=="detour" else 1.13)
		return
	super(id)
