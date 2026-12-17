extends RefCounted
## A bridge or a single shared rope ferry connects the two banks. Clients
## call intercept before their usual locomotion step. The route is recalculated
## from the far bank, even for a job reassigned halfway across.
const B=preload("res://scripts/settlement/SiteBoard.gd")
const WEST:=8.27
const EAST:=12.24
const EMBARK:=9.10
const DISEMBARK:=11.40
var arch:=Rect2i()
var raft:Node3D
var level:=-99.
var guest:ChibiAgent
var direction:=1
var first:=Vector3.ZERO
var elapsed:=0.
var bob:=0.
var ferry_ops:=0
var step:=0

func create(view) -> void:
	var plan=view.town.layout.access(B.HOME)
	arch=plan.bridge_box
	if arch.has_area() or plan.jetty==plan.NO_BOAT:return
	level=plan.jetty*.5+.25
	for side in [1.,-1.]:
		var bank:Node3D=view.art.spawn(view.structures,"river_post",Vector3(8.29 if side>0 else 12.21,0,level))
		if side<0:bank.rotation.y=PI
		view._illuminate(bank,Vector3(0,.66,.492),Color("#ffbb67"),2.8,1.03,true,.14)
	raft=view.art.spawn(view.structures,"river_raft",Vector3(EMBARK,.065,level))
	view._illuminate(raft,Vector3(.49,.557,-.46),Color("#ffe292"),2.74,.71,true,.12)

func tick(time:float) -> void:
	if not is_instance_valid(raft):return
	bob=.018*sin(time*2.091)+.011*sin(time*3.99)
	raft.position.y=.064+bob
	raft.rotation.x=bob*.913
	if is_instance_valid(guest) and (not guest.is_inside_tree() or not guest._is_moving):
		abandon(guest)

func abandon(actor) -> void:
	if not is_instance_valid(guest) or guest!=actor:return
	actor.position=Vector3(WEST if actor.position.x<10.25 else EAST,0,level)
	actor.collision_layer=actor.RESIDENT_COLLISION_LAYER
	actor.foot_contact_shadow.show()
	actor._nav_stall_time=.0
	guest=null

func height(p:Vector3) -> float:
	if not arch.has_area():return 0.
	var x:=p.x-arch.get_center().x*.5
	if absf(x)>2.836 or absf(p.z-arch.get_center().y*.5)>1.162:return 0.
	return (.127+.2*cos(clampf(x/2.54,-1.,1.)*PI*.5))*(1.-smoothstep(2.46,2.831,absf(x)))

func intercept(actor,delta:float) -> bool:
	if not is_instance_valid(raft):return false
	if actor!=guest:
		var x:float=actor.position.x
		if x<8.31 or x>12.19 or absf(actor.position.z-level)>.352:return false
		if x<10.25 and actor._raw_target_pos.x<12.0:return false
		if x>=10.25 and actor._raw_target_pos.x>8.5:return false
		actor._set_pose_mode("stand")
		actor.velocity=Vector3.ZERO
		actor._decay_walk_gait_state(delta)
		if is_instance_valid(guest):return true
		guest=actor
		direction=1 if x<10.25 else -1
		elapsed=.0
		step=0
		first=actor.position
		actor.collision_layer=0
		actor.foot_contact_shadow.hide()
	var dock:=EMBARK if direction==1 else DISEMBARK
	var port:=DISEMBARK if direction==1 else EMBARK
	var exit_at:=Vector3(EAST if direction==1 else WEST,0,level)
	actor.rotation.y=lerp_angle(actor.rotation.y,PI*.5*direction,clampf(delta*7.,0.,1.))
	elapsed+=delta*actor.time_scale
	if step==0:
		raft.position.x=move_toward(raft.position.x,dock,2.168*delta*actor.time_scale)
		if is_equal_approx(raft.position.x,dock):
			step=1
			elapsed=0.
	elif step==1:
		var f:=clampf(elapsed/.357,0,1)
		actor.position=first.lerp(raft.position,f)+Vector3.UP*(.193*sin(f*PI))
		if f>=1.:
			step=2
			elapsed=.0
	elif step==2:
		var f:=clampf(elapsed/1.43,0,1)
		raft.position.x=lerpf(dock,port,smoothstep(0.,1.,f))
		actor.position=raft.position
		if f>=1.:
			step=3
			elapsed=.0
	else:
		var f:=clampf(elapsed/.37,0,1)
		actor.position=raft.position.lerp(exit_at,f)+Vector3.UP*(.183*sin(f*PI))
		if f>=1.:
			abandon(actor)
			ferry_ops+=1
			actor._set_pose_mode("walk")
			actor._nav_detour.clear()
			actor._last_path_points.clear()
			actor._compute_navigation_path()
	return true
