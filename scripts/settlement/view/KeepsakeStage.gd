extends RefCounted
## A portrait set seen through the game camera. Every piece, driver and plant
## is a model, lit together. The player's actual buildings never move.
const C=preload("res://scripts/settlement/Charter.gd")
const Terrace=preload("res://scripts/settlement/view/Terrace.gd")

static func details(t,which:String,id:String) -> Dictionary:
	if which=="S01" and t.tasks.paths.qualified(t,id):
		var record:Dictionary=t.tasks.paths.drivers[id].first
		var caption:="%s的第一班机耕"%C.name_of(id)
		return {"title":caption,"when":int(record.day),"info":"%s　·　%d 畦"%["机播" if record.job=="plant" else "机收",record.rows],
			"who":id,"crop":str(record.get("crop","wheat")),"setting":"farm","partner":""}
	if which=="S02" and id in t.tasks.paths.duets:
		var record:Dictionary=t.tasks.paths.duets[id]
		if record.unlocked<=0:return {}
		return {"title":C.name_of(record.a)+"与"+C.name_of(record.b)+"的搭档日","when":int(record.unlocked),
			"info":"学园实作　·　搭档","who":record.a,"partner":record.b,"setting":"farm","crop":"wheat"}
	return {}

static func _add(w,id:String,x:float,y:float,z:float,s:=1.,yaw:=.0) -> Node3D:
	var node:Node3D=w.art.spawn(w.stage_props,id,Vector3(x,y,z),s)
	node.rotation.y=yaw
	return node

static func arrange(w,props:Dictionary) -> void:
	w.level.hide()
	w.original_world=false
	w._rain.hide()
	w._dust.hide()
	w._petals.hide()
	w._daytime=911.
	var duo:bool=props.partner!=""
	_add(w,"summer_hill",.0,0.,.0)
	_add(w,"barn",-3.54,-.024,-4.6,.955,.314)
	var mill:=_add(w,"mill",4.63,-.053,-6.73,1.11,-.373)
	var blades:Node3D=w.art.add_blades(mill)
	blades.create_tween().set_loops().tween_property(blades,"rotation:z",TAU,19.).as_relative()
	for i in 12:
		_add(w,["tree","birch","aspen","tree","fir"][i%5],-9.1+i*1.57,-.071,-7.3+1.3*sin(2.14*i),.68+.31*cos(i*.9),i)
	for i in 8:
		_add(w,"fence",float(i)*1.96-6.5,-.086,-2.18,.89,0.)
	for i in 4:
		_add(w,"shrub",(-1 if i%2==0 else 1)*(2.92+.231*i),.0,-1.76,.88,.75*i)
	for i in 6:
		var crop:String=props.crop if props.crop in C.CROPS else "wheat"
		_add(w,crop,-4.69+i*1.9,-.139,-3.09,.78,.0)
	_add(w,"tree",1.39,-.05,-5.16,.74,.095)
	_add(w,"birch",-1.84,-.043,-5.98,.86,.817)
	_add(w,"garland",.06,-.258,-2.27,.91,.02)
	for i in 3:
		var lamp:=OmniLight3D.new()
		lamp.name="PinLight"+str(i)
		lamp.position=Vector3((i-1)*1.71,1.873,-1.34)
		lamp.omni_range=4.26
		lamp.omni_attenuation=.79
		lamp.light_color=Color("#FFA34D")
		lamp.shadow_enabled=false
		w.stage_props.add_child(lamp)
	var sign_pos:=Vector3(-1.529 if not duo else -1.869,.013,.538)
	var plaque:=_add(w,"photo_stand",sign_pos.x,sign_pos.y,sign_pos.z,.75,.17)
	Terrace.plaque(plaque,"搭 档" if duo else "机 耕 实 习",Vector3(0,.843,.141),.174,Color("#FFDF8B"),false)
	Terrace.plaque(plaque,C.date(props.when),Vector3(0,.617,.141),.123,Color("#FCF5E5"),false)
	_add(w,"hay",-2.623,.0,-.736,.872,.137)
	_add(w,"wood_bundle",2.17,.0,.941,.579,-.351)
	w.art.spawn(plaque,"harvest_seal",Vector3(0,1.193,.079),.196)
	if duo:
		_add(w,"field_cart",1.814,-.023,.107,.827,-.581)
		_add(w,"rose_lattice",.0,-.019,-1.298,1.341,.0)
		_add(w,"garden_box",.0,.0,-1.09,.854)
		w._arrange(props.who,Vector3(-.606,.014,.163),.189,1.547)
		w._arrange(props.partner,Vector3(.569,.014,.107),-.191,1.516)
		w.scene_point=Vector3(0,1.034,.082)
		w._set_shot(w.scene_point,3.51,.249,.02,true)
	else:
		_add(w,"tractor",.85,-.014,-.144,.953,.731)
		_add(w,"field_cart",-2.172,-.01,-.653,.776,.624)
		_add(w,"seed_sack",-1.094,.017,.967,.621,.234)
		w._arrange(props.who,Vector3(-.512,.005,.32),.04,1.687)
		w.scene_point=Vector3(.043,1.033,.12)
		w._set_shot(w.scene_point,3.43,.292,.149,true)

static func relight(w,index:int) -> void:
	var env:Environment=w.camera.environment
	for i in 3:
		var lamp:=w.stage_props.get_node_or_null("PinLight"+str(i)) as OmniLight3D
		if lamp:lamp.light_energy=[.0,.122,.77][index]
	w.sun.light_energy=[1.38,1.27,.399][index]
	w.sun.shadow_opacity=[.861,.915,.58][index]
	w.sun.shadow_blur=[1.46,1.66,2.48][index]
	w.sun.light_color=[Color("#FFF4DB"),Color("#FFD496"),Color("#BED2FD")][index]
	w.sun.rotation_degrees=[Vector3(-42,-32,0),Vector3(-26,-58,0),Vector3(-31,27,0)][index]
	w.portrait_sun.light_energy=[.229,.332,.478][index]
	w.portrait_sun.light_color=[Color("#FFF3E4"),Color("#FFE1C9"),Color("#FFDFCA")][index]
	env.ambient_light_color=[Color("#EDF8FD"),Color("#FCE1F5"),Color("#ABC4F6")][index]
	env.ambient_light_energy=[.399,.382,.291][index]
	env.background_color=[Color("#ADD7E7"),Color("#F6BD91"),Color("#283C69")][index]
	env.tonemap_exposure=[.974,1.026,1.106][index]
	env.glow_intensity=[.16,.423,.62][index]
	w.art.season(C.season(w.active_record.props.when),"sunny")
	w.art.update([.0,.375,1.][index])
