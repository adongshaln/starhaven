extends RefCounted
## Keep the tree's world node and identity through ripening, watering and
## harvest. Rebuild only the component of a specimen that actually changed.
const C=preload("res://scripts/settlement/Charter.gd")
const Orchard=preload("res://scripts/settlement/Orchard.gd")
const Models=preload("res://scripts/settlement/view/SeasonModels.gd")
var slots:Dictionary={}
var last_rev:=-1
var last_date:=-1

static func asset(crop:String,stage:String) -> String:
	return C.FRUIT[crop].tree+("" if stage=="ripe" else "_"+stage)

func reset() -> void:
	slots.clear()
	last_rev=-1
	last_date=-1

func register(w,id:String,placement:Transform3D) -> void:
	var anchor:Node3D=w._group(w.structures,"Specimen_"+id)
	anchor.transform=placement
	w.sites[id]=anchor
	slots[id]={"anchor":anchor,"drip":null,"wet":null,"mesh":null,"stage":"","label":null}

func update(w) -> void:
	if last_rev==w.town.orchard.rev and last_date==w.town.day:return
	last_rev=w.town.orchard.rev
	last_date=w.town.day
	for id in slots:
		var part:Dictionary=slots[id]
		var p:Dictionary=w.town.orchard.trees.get(id,{})
		if p.is_empty():continue
		var stage:=Orchard.phase(p,w.town.day)
		var at:Node3D=part.anchor
		if stage!=part.stage:
			if is_instance_valid(part.mesh):w._replace(part.mesh)
			part.mesh=w.art.spawn(at,asset(p.crop,stage))
			part.stage=stage
			w._site_bounds[id]=Models.bounds(part.mesh).grow(.044)
		if p.drip>0 and not is_instance_valid(part.drip):part.drip=w.art.spawn(at,"orchard_drip")
		if p.wet and not is_instance_valid(part.wet):part.wet=w.art.spawn(at,"orchard_water")
		if is_instance_valid(part.wet):part.wet.visible=p.wet

func celebrate(w,data:Dictionary) -> void:
	var shown:=0
	for id:String in data.get("ids",[]):
		if id not in slots:continue
		var op:String=data.get("tree_ops",{}).get(id,data.get("job",""))
		var pos:Vector3=w.pos(id)
		if op=="water":w._water(pos+Vector3(-.22,.095,.582))
		if op=="harvest":
			var item:String=w.town.orchard.trees[id].crop
			w._fly(item,pos+Vector3(.672,1.574,.483),pos+Vector3(.347,.41,1.043))
		if op in ["manure","dust","drip","prune"]:w._confetti(pos+Vector3.UP*1.194)
		shown+=1
		if shown>=4:break
