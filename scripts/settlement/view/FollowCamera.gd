extends RefCounted

## Preserve the player's composition and avoid repeatedly swinging the camera
## as the pupil walks past roofs. The clock, paths and schedule remain live.
const LOW:=.236
const HIGH:=1.198
var zone:=""
var bookmark:=[]
var maps:Dictionary={}
var pitch:=.394
var yaw:=-.27
var zoom:=4.72
var lifted:=.0
var clear_time:=.0
var automatic:=true
var cooldown:=.0
var frame:Vector3
var selected:=""

func begin(w) -> void:
	zone=w.zone
	bookmark=[w._target,w._zoom,w._aim_pitch,w._aim_yaw]
	maps=w._camera_bookmarks.duplicate(true)

func reset() -> void:
	automatic=true
	pitch=.394
	yaw=-.27
	zoom=4.72
	lifted=.0
	cooldown=.0

func tilt(dx:float,dy:float) -> void:
	yaw+=dx
	if dy!=0.:
		automatic=false
		pitch=clampf(pitch+dy,LOW,HIGH)
		lifted=.0
	cooldown=.0

func magnify(steps:float) -> void:
	zoom=clampf(zoom*exp(steps*.107),2.37,11.1)

static func clear_line(boxes:Dictionary,point:Vector3,rotation:float,angle:float) -> bool:
	var eye:=point+Vector3.UP*.884
	var aside:=Vector3(cos(rotation),0,-sin(rotation))*.192
	var reach:=Vector3(sin(rotation)*cos(angle),sin(angle),cos(rotation)*cos(angle))*17.
	for volume:AABB in boxes.values():
		if volume.end.y<eye.y-.04:continue
		if eye.distance_squared_to(volume.get_center())>440.:continue
		var box:=volume.grow(.043)
		if box.intersects_segment(eye,eye+reach)!=null:return false
		if box.intersects_segment(eye+aside,eye+aside+reach)!=null:return false
		if box.intersects_segment(eye-aside,eye-aside+reach)!=null:return false
	return true

static func desired_pitch(boxes:Dictionary,point:Vector3,rotation:float,base:float) -> float:
	for delta in [.0,.218,.469,.715,1.028]:
		var next:=minf(HIGH,base+float(delta))
		if clear_line(boxes,point,rotation,next):return next
		if next==HIGH:break
	return HIGH

func track(w,who:String,dt:float,cut:=false) -> bool:
	var area:String=w.daily_rounds.area_for(who)
	if area not in ["home","north"]:return false
	if area!=w.zone:
		w.switch_zone(area)
		cut=true
	if who not in w.students:w._spawn_roster()
	if who not in w.students:return false
	var pupil=w.students[who]
	if not is_instance_valid(pupil):return false
	var position:Vector3=pupil.position
	var changed:=who!=selected
	if changed:
		selected=who
		cut=cut or frame.distance_squared_to(position)>80.0 or w.display.less_motion()
	if cut or changed:
		clear_time=.0
		lifted=.0
		cooldown=.0
	frame=position
	clear_time+=dt
	cooldown-=dt
	if automatic and cooldown<=.0:
		cooldown=.124
		var aim:=desired_pitch(w._site_bounds,position,yaw,pitch)
		if aim>pitch+lifted-.03 or clear_time>.95:
			lifted=maxf(.0,aim-pitch)
			clear_time=.0
	var size:=maxf(zoom,5.91) if pupil.job=="driver" else zoom
	var shoulder:=Vector3.UP*(.921 if not pupil.eating else .835)
	w._set_shot(position+shoulder,size,pitch+lifted,yaw,cut)
	return true

func end(w,restore:=true) -> void:
	if restore and zone!=w.zone:w.switch_zone(zone)
	if restore and not bookmark.is_empty():
		w._set_shot(bookmark[0],bookmark[1],bookmark[2],bookmark[3],true)
	w._camera_bookmarks=maps.duplicate(true)
