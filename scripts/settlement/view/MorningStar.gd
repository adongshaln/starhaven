extends Node3D

## Position is derived from the current frame/building each tick, so the
## pin follows a relocated plot and disappears when a site is stowed.
var host
var item:Node3D
var active:=""
var time:=0.

func setup(world) -> void:
	host=world
	world.goal_pin=self
	host.add_child(self)
	item=host.art.spawn(self,"morning_star",Vector3.ZERO,.926)
	hide()

func point(id:String) -> void:
	if id!=active:time=.0
	active=id
	if id=="":hide()

func _process(delta:float) -> void:
	if active=="" or host._stage_active or not host.level.visible or not host.zone in ["home","north"]:
		hide()
		return
	var t=host.town
	var at:=Vector3.ZERO
	var height:=2.1
	if active in t.layout.pieces:
		if t.layout.pieces[active].zone!=host.zone:hide();return
		at=host.pos(active)
		if active in t.farm.plots:
			var stage:int=t.farm.stage(active)
			height=1.79 if stage==3 else (1.37 if stage==2 else .823)
		elif active=="altar":height=3.09
		else:height=2.455 if active=="kitchen" else 1.804
	elif active in host.students and host.students[active].visible:
		at=host.students[active].position
		height=1.734
	else:hide();return
	if host.camera.size>37.:hide();return
	time+=delta
	var factor:=clampf(host.camera.size/12.,.81,1.89)
	position=at+Vector3.UP*(height+.084*sin(time*3.36))
	item.scale=Vector3.ONE*factor
	rotation.y=host._yaw+.178*sin(time*1.67)
	rotation.x=-host._pitch*.69
	show()
