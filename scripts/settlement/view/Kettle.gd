extends Node3D
## The outdoor copper pan only turns for a queued batch. The sample under
## the dispensing tap tracks the actual finishing bottle.
var owner_view
var wheel:Node3D
var jar:Node3D
var steam:GPUParticles3D
var pilot:OmniLight3D
var sku:=""

func build(w,base:Node3D) -> void:
	name="BottleLine"
	owner_view=w
	base.add_child(self)
	wheel=w.art.spawn(self,"fruit_pulley",Vector3(1.549,2.031,-.344))
	steam=w._particles(13,Vector3(.04,.032,.04),Vector3(.148,.317,.028),Vector3(.122,.747,.011),1.974,Color(.89,.781,.584,.217),.162)
	steam.reparent(self,false)
	steam.position=Vector3(.626,3.683,-1.103)
	var paint:StandardMaterial3D=steam.draw_pass_1.material
	paint.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	paint.emission_energy_multiplier=.205
	pilot=w._illuminate(self,Vector3(1.662,.891,.153),Color("#FF9B46"),1.913,.0,false)
	refresh()

func refresh() -> void:
	var batches:Array=owner_view.town.preserves.line
	var item:String=batches[0].id if batches else ""
	var working:=item!=""
	steam.emitting=working
	pilot.light_energy=.616 if working else 0.
	if item!=sku:
		sku=item
		if is_instance_valid(jar):owner_view._replace(jar)
		if working:jar=owner_view.art.spawn(self,"sample_"+sku,Vector3(1.326,.732,.532),.408)

func _process(delta:float) -> void:
	var running=owner_view.town.preserves.line
	if sku!=(running[0].id if running else ""):refresh()
	if sku!="" and is_visible_in_tree():wheel.rotate_y(-delta*2.077)
