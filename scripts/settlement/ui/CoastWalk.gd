extends Control

## The player may skip the walk animation. The trip takes exactly one quoted
## amount of in-game time and one cargo transaction in either case.
const T=preload("res://scripts/settlement/Town.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const Path=preload("res://scripts/settlement/TrailMap.gd")
const Actor=preload("res://scripts/settlement/view/FarmActor.gd")
const Marine=preload("res://scripts/settlement/view/Marine.gd")
var t:T
var h
var m:Marine
var actor:Actor
var route:Dictionary
var index:int
var speed:=1.
var path:=PackedVector3Array()
var original:=Vector3.ZERO
var distance:=0.
var progress:=.0
var knots:=PackedFloat32Array()
var elapsed:=0.
var cut:=0.
var stage:=0
var picking:=false
var closed:=false
var bar:ProgressBar
var caption:Label
var accelerate:Button
var result:Label
var footer:Button
var visible_points:Node3D
var duration:=0
var carried:Node3D

func start(desk,n:int) -> void:
	h=desk
	t=h.t
	m=h.land.marine
	index=n
	var ask:=t.sea.survey_offer(t,index)
	if not ask.ok or m==null or m.players.is_empty():
		h._controller=null
		h.toast(ask.get("message","没有同行人"))
		queue_free()
		return
	duration=ask.minutes
	h.close()
	h.speed=0.
	h.mode="trail"
	h.normal.hide()
	h.overlay.hide()
	h.notices.hide()
	h.context.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	route=m.sel.survey.nodes[index]
	actor=m.players[0]
	original=actor.position
	m.trekking=true
	var points:=Path.points(route)
	var path2:=PackedVector2Array([Vector2(original.x,original.z)])
	path2.append_array(points)
	# Round only the inner few centimetres of a right-angle turn.
	for i in range(path2.size()):
		var pt:=path2[i]
		if i==0 or i==path2.size()-1:
			_insert(pt)
			continue
		var incoming:=pt-path2[i-1]
		var outgoing:=path2[i+1]-pt
		if incoming.normalized().dot(outgoing.normalized())>.999:
			_insert(pt)
		else:
			var a:=pt-incoming.limit_length(.135)
			var b:=pt+outgoing.limit_length(.135)
			_insert(a)
			_insert(pt.lerp(a.lerp(b,.5),.276))
			_insert(b)
	distance=maxf(0.07,distance-.427)
	visible_points=h.land._group(m.area,"MarkedFootpath")
	var locations:=[]
	for i in path.size():locations.append(path[i]+Vector3.UP*.051)
	h.land._tile_layer(visible_points,locations,Color("#FFE09F",.77),Vector3(.129,.027,.105))
	actor.set_umbrella_active(t.weather=="rainy",actor.character_profile.accent_color)
	var head:=U.box(self,U.DARK,17,11,16,Color(U.MINT,.24),5)
	U.place(head,.5,0.,-309,17,618,66)
	var top:=U.row(head,12)
	caption=U.label(top,route.name+"　/　前往勘察",17,U.CLOUD,true,true)
	accelerate=U.button(top,"快步",_speed,U.TIDE,87,43)
	footer=U.button(top,"跳过行走",_finish,U.MINT,108,43)
	var note:=U.box(self,U.PAPER,17,11,14,U.LINE,6)
	U.place(note,.5,1.,-308,-111,616,86)
	var body:=U.col(note,6)
	result=U.wrap(body,C.name_of(actor.agent_id)+"带路　·　"+ask.message,16,U.INK)
	bar=ProgressBar.new()
	bar.max_value=1.
	bar.show_percentage=false
	bar.add_theme_stylebox_override("background",U.frame(U.LINE,0,0,5))
	bar.add_theme_stylebox_override("fill",U.frame(U.TIDE,0,0,5))
	body.add_child(bar)
	bar.custom_minimum_size=Vector2(478,9)
	h._tone("soil_step")

func _insert(at:Vector2) -> void:
	var v:=m.terrain.point(at)+Vector3.UP*.019
	if not path.is_empty():
		if v.distance_to(path[path.size()-1])<.0007:return
		distance+=v.distance_to(path[path.size()-1])
	path.append(v)
	knots.append(distance)

func _position(along:float) -> Vector3:
	if along<=0.:return path[0]
	var k:=mini(knots.size()-1,maxi(1,knots.bsearch(along)))
	var f:=inverse_lerp(knots[k-1],knots[k],along)
	return path[k-1].lerp(path[k],clampf(f,0.,1.))

func _speed() -> void:
	speed=2.66 if speed<2. else 1.
	accelerate.text="慢走" if speed>2. else "快步"

func _process(delta:float) -> void:
	if closed or not is_instance_valid(actor) or path.is_empty():return
	elapsed+=delta*speed
	var at:=progress
	if stage==0:
		progress=minf(distance,progress+delta*1.781*speed)
		actor.follow_trail(_position(progress),delta)
		at=progress
		if progress>=distance:
			stage=1
			cut=elapsed
			var stop:=path[path.size()-1]
			actor.activity("harvest",stop)
			caption.text=route.name+"　/　观察"
			result.text=route.text
			h._tone("journal")
	elif stage==1:
		at=distance
		if elapsed-cut>1.741:
			stage=2
			caption.text=route.name+"　/　返回码头"
			if index in m.stations:m.stations[index].hide()
			carried=h.land.art.spawn(actor,"hamper",Vector3(0,.629,-.288),.593)
			h._tone("reap")
	elif stage==2:
		progress=maxf(.0,progress-delta*1.829*speed)
		actor.follow_trail(_position(progress),delta)
		at=distance+distance-progress
		if progress<=0.:_finish();return
	bar.value=at/(distance*2.)
	var lead:=_position(progress+.826 if stage==0 else maxf(.0,progress-.512))
	var look:=actor.position.lerp(lead,.296)+Vector3(.121,.364,-.141)
	h.land._set_shot(look,5.441 if stage==1 else 6.767,.593 if stage==1 else .821,-.269)

func _finish() -> void:
	if closed:return
	closed=true
	if is_instance_valid(carried):carried.hide();carried.queue_free()
	actor.break_for_next()
	actor.position=original
	actor.rotation.y=.046
	m.trekking=false
	if is_instance_valid(visible_points):h.land._replace(visible_points)
	var take:=t.sea.survey(t,index)
	h._controller=null
	h.close()
	h._area_buttons()
	if h.handle(take):
		h._save_now()
		h.land.overview()
		h._tone("event_chime")
	queue_free()

func event(e:InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ENTER,KEY_ESCAPE:_finish()
			KEY_SPACE:_speed()
			_:return
		h.get_viewport().set_input_as_handled()
