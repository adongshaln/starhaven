extends Node3D

## A detail of one host building, inside its own reserved footprint. Neither a
## second site nor a save entry. Follows moves, demolition and quarter turns.
const OFFSETS:={"camp":Vector3(-1.227,.003,1.46),"hall":Vector3(-1.611,.003,1.487),"dorm":Vector3(1.13,.003,1.568)}
const CHIME:=Vector3(.315,1.10,.218)
const WICK:=Vector3(.0,1.085,.165)
const PANEL:=AABB(Vector3(-.394,.087,-.191),Vector3(.788,1.17,.448))
var host:=""
var bell:Node3D
var lamp:OmniLight3D
var active:=false
var emblem:Node3D
var theme:=""
const PINS:={"pages":[.405,.042],"blooms":[.411,.002],"signal":[.548,.002],"music":[.363,.002]}

func attach(w,building:String) -> void:
	host=building
	name="ActivityStand"
	w.sites[building].add_child(self)
	var kind:String=w.town.layout.pieces[building].kind
	position=OFFSETS[kind]
	rotation.y=-.112 if kind=="dorm" else .112
	scale=Vector3.ONE*.933
	w.art.spawn(self,"evening_easel")
	bell=w.art.spawn(self,"evening_chime",CHIME)
	lamp=w._illuminate(self,WICK,Color("#FFCC75"),1.974,.0,false)

func refresh_offer(w,offer:Dictionary) -> void:
	var next:String=offer.get("activity","")
	if next==theme:return
	theme=next
	active=theme!=""
	if is_instance_valid(emblem):
		remove_child(emblem)
		emblem.queue_free()
		emblem=null
	if not active:return
	# A miniature of the selected tabletop game is pinned to the corkboard.
	var pin:Array=PINS[theme]
	var axis:=Vector3(.0,.139173,.990268)
	emblem=w.art.spawn(self,w.town.club.NIGHTS[theme][3],Vector3(.0,.697,.117)+axis*pin[1],pin[0])
	emblem.rotation.x=deg_to_rad(82.)

func sample(w) -> void:
	refresh_offer(w,w.daily_rounds.invitation)
	var strength:=1. if active else .31
	lamp.light_energy=strength*w.light_cycle.lamps
	lamp.visible=lamp.light_energy>.025
	if w.display.less_motion():
		bell.rotation.z=0.
		return
	var wind:=1.93 if w.town.weather=="wind" else 1.
	bell.rotation.z=wind*(.069 if active else .027)*(sin(w._time*3.978)+.19*sin(w._time*5.786))

func hit(camera:Camera3D,p:Vector2) -> bool:
	if not is_visible_in_tree():return false
	var origin:=to_local(camera.project_ray_origin(p))
	var direction:=global_transform.basis.inverse()*camera.project_ray_normal(p)
	return PANEL.intersects_ray(origin,direction)!=null
