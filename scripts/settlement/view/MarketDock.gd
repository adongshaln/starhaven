extends Node3D
## Tables are measured in world metres. A stocked slot has one 3D model
## per real unit. Nothing in the presentation creates, sells or refunds goods.
const M=preload("res://scripts/settlement/Market.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const T=preload("res://scripts/settlement/Town.gd")
const Terr=preload("res://scripts/settlement/view/Terrace.gd")
const Actor=preload("res://scripts/settlement/view/FarmActor.gd")
var w
var t:T
var market:M
var saved:=[]
var counters:=[]
var signs:=[]
var prices:=[]
var items:=[]
var goods:=[]
var customers:=[]
var clerk:Actor
var runner:Actor
var goal:=Vector3.ZERO
var idle:=0.
var boat:Node3D
var passing:=0.
var selected:=-1
var waiting:=0

func open(view) -> void:
	w=view
	t=w.town
	market=t.market
	w.stage.add_child(self)
	saved=[w._target,w._zoom,w._aim_pitch,w._aim_yaw,w._daytime,w.level.visible,w._dust.visible]
	w.level.hide()
	w._marker.hide()
	w._spot.hide()
	w._dust.hide()
	name="MarketLanding"
	refresh_sky()
	_dock()
	_tables()
	_people()
	set_inventory()
	show_stall(-1,true)

func refresh_sky() -> void:
	w._daytime=clampf(t.minute,500.,1140.) if M.held_on(t.day) else 943.
	w._last_time_sample=-500.
	w._update_light()
	w.portrait_sun.light_energy=maxf(.429,w.portrait_sun.light_energy)
	w.camera.environment.ambient_light_energy=maxf(.384,w.camera.environment.ambient_light_energy)

func _dock() -> void:
	w.art.spawn(self,"fair_stage")
	var sea:=Terr.water(self,Vector3(0,-.774,-.31),Vector2(80.,81.),"#298E97",true)
	sea.material_override.set_shader_parameter("tide",.826)
	var rng:=RandomNumberGenerator.new()
	rng.seed=5412
	for i in 23:
		var x:=i*1.173-13.5
		var z:=sin(.713*i)*.513-10.017
		if t.active("market_hall") and absf(x)<5.28:
			if i%2==0:w.art.spawn(self,"reed",Vector3(x,-.843,-7.621),.982)
			continue
		w.art.spawn(self,"rock",Vector3(x,-1.309,z),rng.randf_range(1.37,2.082))
		w.art.spawn(self,["aspen","tree","birch","fir"][i%4],Vector3(x-.511,-1.345,z-.593),rng.randf_range(1.54,2.164))
		if i%2==0:w.art.spawn(self,"reed",Vector3(x,-.843,z+1.231),1.43)
	boat=w.art.spawn(self,"boat",Vector3(-5.3,-.76,-5.94),.589)
	boat.rotation.y=PI*.5
	for side in [-1,1]:
		for j in 3:
			var x:=float(side)*(7.824+j*.491)
			w.art.spawn(self,"buoy",Vector3(x,-.742,-3.194-j*1.81),.63)
		for j in 2:
			w.art.spawn(self,"garden_box",Vector3(6.906*side,0,1.676+j*.711),.815)
		var light:OmniLight3D=w._illuminate(self,Vector3(side*4.013,2.671,.41),Color("#FFD798"),6.954,.0,false)
		light.light_energy=.65
	if t.active("market_hall"):
		var hall:Node3D=w.art.spawn(self,"market_hall",Vector3(.0,-.431,-10.774),1.513)
		for n in 8:w.art.spawn(self,"rock",Vector3(-4.437+n*1.227,-1.112,-8.61),1.265)
		hall.rotation.y=-.056
		hall.get_node("MarketClock").set_time(t.minute)

func _tables() -> void:
	var cap:=M.capacity(t)
	for i in cap:
		var x:float=(float(i)-(cap-1)*.5)*(3.528 if cap==4 else 4.541)
		var anchor:Node3D=w._group(self,"Booth"+str(i))
		anchor.position=Vector3(x,.003,-.521 if absf(x)>2. else -.911)
		anchor.rotation.y=-.027*x
		counters.append(anchor)
		w.art.spawn(anchor,"counter_"+str(i))
		items.append(w._group(anchor,"Basket"))
		var title:=Terr.plaque(anchor,"",Vector3(.0,3.979,-.08),.275,Color("#FFFBE4"))
		title.outline_size=17
		signs.append(title)
		var price:=Terr.plaque(anchor,"",Vector3(0,.514,.676),.158,Color("#613721"),false)
		price.outline_size=0
		prices.append(price)
		goods.append([])
		var lamp:OmniLight3D=w._illuminate(anchor,Vector3(0.,1.821,.662),Color("#FFF2D9"),2.41,.0,false)
		lamp.light_energy=.432

func _actor(id:String,point:Vector3,task:String,direction:float) -> Actor:
	var child:Actor=w._actor(self,id,point,1.806)
	child.rotation.y=direction
	child.collision_layer=0
	child.collision_mask=0
	child.activity(task,point+Vector3(sin(direction),.869,cos(direction)))
	return child

func _people() -> void:
	var who:=market.clerk(t)
	if who!="":clerk=_actor(who,Vector3(-.521,.011,-2.131),"serve",.0)
	var guests:=[]
	for key:String in t.staff.roster:
		if key==who or not w.sim.profiles.has(key):continue
		if t.staff.pupils[key].stop or t.staff.pupils[key].warn:continue
		if key in t.sea.trip.get("crew",[]) and t.sea.trip.at_sea:continue
		var job:Dictionary=t.staff.active_job(key)
		if job.get("job","rest")=="rest" and not job.get("granted",false):guests.append(key)
	if guests:
		runner=_actor(guests.pop_at(posmod(market.serial+t.day,guests.size())),Vector3(-.612,.011,1.652),"read",-2.67)
		set_goal(0)
	for i in mini(counters.size(),guests.size()):
		var x:float=counters[i].position.x
		if who!="" and absf(x)<=1.2:continue
		var person:=_actor(guests[i],Vector3(x+.096,.016,counters[i].position.z-.847),["read","tea","watch","stretch"][i],-.136)
		customers.append(person)
	if guests.size()>counters.size():customers.append(_actor(guests[-1],Vector3(5.876,.013,1.642),"tea",-2.04))

func _unit(index:int,n:int,sku:String) -> Node3D:
	var at:=Vector3((n%4-1.5)*.501,.91,-.239 if n<4 else .275)
	var item:Node3D=w.art.spawn(items[index],C.packaged(sku),at)
	item.rotation.y=.171*sin(n*2.151)
	var box:AABB=w.art.bounds(item)
	item.scale*=(.324 if sku in C.CROPS and sku not in ["pumpkin","tomato"] else .431)/maxf(.081,box.size[box.get_longest_axis_index()])
	box=w.art.bounds(item)
	# Convert the world-space bounds center back to this rotated tray.
	var table:Node3D=items[index]
	var offset:=table.to_local(box.get_center())
	item.position+=Vector3(at.x-offset.x,.909-box.position.y,at.z-offset.z)
	return item

func set_inventory() -> void:
	for i in counters.size():
		var lot:Dictionary=market.stalls.get(str(i),{})
		var shown:Array=goods[i]
		var id:String=lot.get("id","")
		if shown and shown[0].get_meta("sku")!=id:
			w._clear(items[i])
			shown.clear()
		var occupied:=int(lot.get("n",0))
		while shown.size()>occupied:w._replace(shown.pop_back())
		while shown.size()<occupied:
			var item:=_unit(i,shown.size(),id)
			item.set_meta("sku",id)
			shown.append(item)
		signs[i].text="%d　%s"%[i+1,C.name_of(id)+" ×"+str(occupied) if occupied else "空摊"]
		prices[i].text="%d 点"%M.price(id,lot.grade,lot.tier) if occupied else "待补货"

func set_goal(index:int) -> void:
	if not is_instance_valid(runner):return
	var booth:Node3D=counters[index]
	goal=Vector3(booth.position.x-.992,.012,booth.position.z+1.607)
	waiting=index
	idle=0.

func receive(row:Dictionary) -> void:
	if row.ok:
		var i:=int(row.slot)
		set_goal(i)
		var target_point:Vector3=goal+Vector3.UP*.881 if is_instance_valid(runner) else counters[i].position+Vector3(1.11,1.318,.46)
		for j in mini(row.n,goods[i].size()):
			var item:Node3D=goods[i].pop_back()
			item.reparent(self)
			var begin:=item.position
			var size:=item.scale
			var tween:=item.create_tween()
			tween.tween_interval(.046*j)
			tween.tween_method(func(f:float):
				item.position=begin.lerp(target_point,f)+Vector3.UP*.744*sin(f*PI)
				item.scale=size*(1.-.968*smoothstep(.44,1.,f))
			,.0,1.,.574)
			tween.tween_callback(item.queue_free)
		if is_instance_valid(clerk):clerk.play_oneshot_anim("greet","cheer")
	set_inventory()
	refresh_sky()

func show_stall(index:int,instant:=false) -> void:
	selected=index
	for marker in signs:marker.visible=index<0
	if index<0:w._set_shot(Vector3(.0,1.156,.379),11.751,.467,-.041,instant)
	else:
		var center:Vector3=counters[index].position
		w._set_shot(center+Vector3(.921,1.409,.063),5.427,.303,.123-index*.058,instant)
		set_goal(index)

func hit(point:Vector2) -> int:
	var spot:Vector3=w.ground(point,1.11)
	for i in counters.size():
		var rel:Vector3=spot-counters[i].position
		if absf(rel.x)<1.61 and rel.z> -3.58 and rel.z<1.87:return i
	return -1

func _process(dt:float) -> void:
	passing+=dt
	boat.position=Vector3(10.622*sin(passing*.113-.704),-.767+.044*sin(passing*1.951),-6.231+.136*sin(passing*.337))
	boat.rotation.z=.051*sin(passing*1.821)
	boat.rotation.y=PI*.5 if cos(passing*.113-.704)>0. else -PI*.5
	if not is_instance_valid(runner):return
	var diff:Vector3=goal-runner.position
	diff.y=.0
	if diff.length()>.013:
		runner.follow_trail(runner.position+diff.normalized()*minf(diff.length(),dt*1.774),dt)
		idle=.0
	else:
		if idle==0.:
			runner.activity("read",counters[waiting].global_position+Vector3.UP*1.1)
		idle+=dt
		if idle>5.617 and selected==-1:set_goal((waiting+1)%counters.size())

func close() -> void:
	w.level.visible=saved[5]
	w._dust.visible=saved[6]
	w._daytime=saved[4]
	w._last_time_sample=-500.
	w._update_light()
	w._set_shot(saved[0],saved[1],saved[2],saved[3],true)
	w._replace(self)
