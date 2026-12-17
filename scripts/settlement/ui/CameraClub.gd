extends RefCounted
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const T=preload("res://scripts/settlement/Town.gd")
const Stage=preload("res://scripts/settlement/view/KeepsakeStage.gd")
const Album=preload("res://scripts/settlement/Album.gd")
const SPOTS:={"home":"河湾小镇","north":"北原田野","mine":"矿道深处","island":"海岛手记","glass":"温室里","fairground":"四季会场"}
var h
var w
var t:T
var controls:Control
var print_mark:Control
var blinder:ColorRect
var flash:ColorRect
var postmark:Button
var hint:Label
var trigger:Button
var extra:Button
var lenses:Button
var lamp:Button
var idle_hint:=""
var current:String
var notes:Dictionary={}
var options:Dictionary={}
var opening:Dictionary
var previous:Array
var framing:Array
var old_lens:CameraAttributes
var preset:=0
var pose:=0
var lens:=false
var locked:=false
var drag:=-1
var counter:=0.
var original_labels:Array=[]
var center:Vector3

func enter(desk,which:String,id:String) -> void:
	h=desk
	w=h.land
	t=h.t
	current=which
	opening=h.here.duplicate(true)
	previous=[w._target,w._zoom,w._aim_pitch,w._aim_yaw]
	old_lens=w.camera.attributes
	if which=="town":
		if not w.zone in SPOTS:
			h.toast("到河湾、北原或岛上再拍吧。")
			h._controller=null
			return
		options={"title":SPOTS[w.zone],"when":t.day,"info":C.clock(t.minute)+"  ·  "+C.WEATHER[t.weather]}
	else:
		options=Stage.details(t,which,id)
		if options.is_empty() or t.eligible_teacher()!="":
			h.toast(t.eligible_teacher() if t.eligible_teacher()!="" else "没有找到这份实作记录")
			h._controller=null
			return
	notes={"town":t.star_name,"date":C.date(options.when)+"　"+options.info,"title":options.title,"kind":which,"seed":t.sea.world_seed}
	h.close()
	h.mode="camera"
	h.normal.hide()
	h.overlay.hide()
	h.notices.hide()
	if which!="town":w.start_scene({"id":which,"props":options})
	else:
		for label:Label3D in w.level.find_children("*","Label3D",true,false):
			if label.visible and label.billboard!=BaseMaterial3D.BILLBOARD_DISABLED:
				original_labels.append(label)
				label.hide()
		w._marker.hide()
		w._spot.hide()
	framing=[w._target,w._zoom,w._aim_pitch,w._aim_yaw]
	center=w._target
	_build()
	if which!="town":_switch_lens()

func _build() -> void:
	controls=U.full(h.context)
	var header:=U.box(controls,U.DARK,13,9,15,Color(1.,1.,.98,.26),6)
	U.place(header,.5,0.,-439,19,878,62)
	var row:=U.row(header,8)
	U.button(row,"‹  返回",cancel,U.TIDE,82,39)
	U.label(row,options.title,18,U.CLOUD,true,true).clip_text=true
	if current!="town":
		U.button(row,"摆姿势",_pose,U.TIDE,85,39)
		lamp=U.button(row,"日光",_light,U.TIDE,78,39)
	lenses=U.button(row,"景深　关",_switch_lens,U.TIDE,89,39)
	postmark=U.button(row,"落款　关",_mark,U.TIDE,89,39)
	U.button(row,"重置",_reset,U.TIDE,66,39)
	U.button(row,"相册",_album,U.SUN,69,39)
	var foot:=U.box(controls,U.DARK,14,11,18,Color(1.,1.,.98,.23),6)
	U.place(foot,.5,1.,-445,-94,890,71)
	var low:=U.row(foot,10)
	U.button(low,"左转",_turn.bind(-.138),U.TIDE,67,43)
	U.button(low,"右转",_turn.bind(.138),U.TIDE,67,43)
	U.button(low,"−",_zoom.bind(1.),U.TIDE,53,43,22)
	U.button(low,"＋",_zoom.bind(-1.),U.TIDE,53,43,20)
	idle_hint="左拖移动　右拖转向　滚轮缩放　空格拍摄"
	hint=U.label(low,idle_hint,15,U.CLOUD,false,true)
	hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	trigger=U.button(low,"拍一张",capture,U.SUN,127,47,17)
	print_mark=U.box(h.context,Color(.042,.143,.136,.83),17,10,15,Color(.95,1.,.75,.25))
	U.place(print_mark,.0,1.,32,-114,306,78)
	var signature:=U.row(print_mark,10)
	var pin:=TextureRect.new()
	pin.texture=preload("res://assets/branding/launch.png")
	pin.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	pin.custom_minimum_size=Vector2(52,52)
	pin.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	signature.add_child(pin)
	var text:=U.col(signature,3,true)
	U.label(text,t.star_name,20,U.CLOUD,true)
	U.label(text,notes.date,13,U.SUN)
	print_mark.hide()
	flash=U.full(h.context,Color(1.,.98,.85,.0))
	flash.hide()

func _mark() -> void:
	print_mark.visible=not print_mark.visible
	postmark.text="落款　开" if print_mark.visible else "落款　关"

func _light() -> void:
	if current=="town":return
	preset=(preset+1)%3
	Stage.relight(w,preset)
	lamp.text=["日光","夕照","灯下"][preset]

func _switch_lens() -> void:
	lens=not lens
	lenses.text="景深　开" if lens else "景深　关"
	if not lens:
		w.camera.attributes=old_lens
		return
	var effect:=CameraAttributesPractical.new()
	effect.dof_blur_far_enabled=true
	effect.dof_blur_near_enabled=current=="town"
	effect.dof_blur_amount=.148 if current!="town" else .116
	w.camera.attributes=effect
	_lens()

func _lens() -> void:
	var effect:CameraAttributesPractical=w.camera.attributes
	var dist:float=w.camera.position.distance_to(w._focus)
	effect.dof_blur_far_distance=dist+w.camera.size*.202
	effect.dof_blur_far_transition=w.camera.size*1.07
	effect.dof_blur_near_distance=dist-w.camera.size*.266
	effect.dof_blur_near_transition=w.camera.size*.885

func _pose() -> void:
	if current=="town" or locked:return
	for who:String in w.cast:
		var actor=w.cast[who]
		actor.set_emotion(["happy","surprised","happy","normal"][pose])
		actor.play_oneshot_anim(["greet","react","smile","greet"][pose],"greet")
	pose=(pose+1)%4

func _turn(dx:float) -> void:
	w._aim_yaw+=dx
	if current!="town":w._aim_yaw=clampf(w._aim_yaw,-.59,.612)

func _zoom(amount:float) -> void:
	var ratio:=exp(.107*amount)
	var far:float={"north":95.,"home":26.}.get(w.zone,24.)
	w._zoom=clampf(w._zoom*ratio,2.42,far) if current=="town" else clampf(w._zoom*ratio,1.78,5.86)

func _move(v:Vector2) -> void:
	var offset:=Vector3(v.x,.0,v.y/maxf(.42,sin(w._pitch))).rotated(Vector3.UP,w._yaw)
	if current=="town":
		w._target+=offset
		var limit:=Vector3(53.,4.,57.) if w.zone=="north" else (Vector3(23.,5.,11.) if w.zone=="home" else Vector3(16.,6.,16.))
		w._target=w._target.clamp(-limit,limit)
	else:
		var at:Vector3=w._target+Vector3(v.x,-v.y,.0).rotated(Vector3.UP,w._yaw)
		w._target=at.clamp(center-Vector3(1.19,.63,.758),center+Vector3(1.19,.88,.758))

func _reset() -> void:
	w._set_shot(framing[0],framing[1],framing[2],framing[3])

func tick(delta:float) -> void:
	if lens:_lens()
	if counter>0.:
		counter-=delta
		if counter<=0.:hint.text=idle_hint
	if locked:return
	if Input.is_key_pressed(KEY_Q):_turn(-delta)
	if Input.is_key_pressed(KEY_E):_turn(delta)
	_move(Input.get_vector("ui_left","ui_right","ui_up","ui_down")*delta*w._zoom*.427)

func event(e:InputEvent) -> void:
	if locked:return
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE,KEY_P:cancel()
			KEY_SPACE,KEY_ENTER: capture()
			KEY_R:_reset()
			KEY_H:controls.visible=not controls.visible
			KEY_G:_pose()
			KEY_L:_light()
	elif e is InputEventMouseButton:
		if e.button_index in [1,2]:drag=e.button_index if e.pressed else -1
		elif e.pressed and e.button_index in [4,5]:_zoom(-e.factor if e.button_index==4 else e.factor)
	elif e is InputEventMagnifyGesture:_zoom(8.*(1.-e.factor))
	elif e is InputEventMouseMotion:
		if drag==1 and e.button_mask&MOUSE_BUTTON_MASK_LEFT:
			_move(-e.relative*w.camera.size/maxf(1.,h.root.size.y))
		elif drag==2 and e.button_mask&MOUSE_BUTTON_MASK_RIGHT:
			_turn(e.relative.x*-.008)
			w._aim_pitch=clampf(w._aim_pitch+e.relative.y*.004,.185 if current!="town" else .33,1.26 if current=="town" else .62)

func capture() -> void:
	if locked:return
	locked=true
	controls.hide()
	h.notices.hide()
	await RenderingServer.frame_post_draw
	if not is_instance_valid(h) or not h.is_inside_tree():return
	var img:Image=h.get_viewport().get_texture().get_image()
	var result:=Album.add(img,notes)
	controls.show()
	hint.text=result.message
	counter=3.
	if result.ok:
		flash.show()
		flash.color.a=.0 if w.display.less_motion() else .53
		h._tone("journal")
		await h.create_tween().tween_property(flash,"color:a",.0,.202).finished
		flash.hide()
	locked=false

func _end() -> void:
	w.camera.attributes=old_lens
	if current!="town":w.finish_scene()
	for node in original_labels:
		if is_instance_valid(node):node.show()
	w._set_shot(previous[0],previous[1],previous[2],previous[3],true)
	for item in [controls,print_mark,flash]:
		h.context.remove_child(item)
		item.queue_free()
	h._controller=null
	h.close()
	h._area_buttons()

func _album() -> void:
	if locked:return
	_end()
	h.visit_ui("album")

func cancel() -> void:
	if locked:return
	_end()
	if not opening.is_empty():h.visit_ui(opening.page,opening.args)
