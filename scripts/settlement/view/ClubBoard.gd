extends Node3D

## All puzzles are physical pieces on the same table. Positions used for
## hit-testing are also the local anchors for the models, in metres.
const Table=preload("res://scripts/settlement/ClubTable.gd")
const Art=preload("res://scripts/settlement/view/SeasonModels.gd")
const Terr=preload("res://scripts/settlement/view/Terrace.gd")
const COLORS:=[Color("#F27E52"),Color("#FFC948"),Color("#69DFC2"),Color("#78C3FB")]
var world
var art:Art
var game:Table
var cells:=[]
var samples:=[]
var water:StandardMaterial3D
var dry:StandardMaterial3D
var mat_glow:StandardMaterial3D
var mat_good:StandardMaterial3D
var mat_hint:StandardMaterial3D
var mat_wait:StandardMaterial3D
var explicit:=[]
var hover:=-1
var reduced:=false
var radius:=Vector2(.346,.346)
var top:=.16
var clock:=.0

static func pigment(tint:Color,amount:=.0) -> StandardMaterial3D:
	var paint:=StandardMaterial3D.new()
	paint.albedo_color=tint
	paint.roughness=.643
	paint.emission_enabled=amount>0
	paint.emission=tint
	paint.emission_energy_multiplier=amount
	return paint

static func cube(parent:Node,at:Vector3,span:Vector3,mat:Material) -> MeshInstance3D:
	var part:=MeshInstance3D.new()
	var box:=BoxMesh.new()
	box.size=span
	box.material=mat
	part.mesh=box
	parent.add_child(part)
	part.position=at
	return part

static func disc(parent:Node,at:Vector3,r:float,d:float,mat:Material) -> MeshInstance3D:
	var part:=MeshInstance3D.new()
	var mesh:=CylinderMesh.new()
	mesh.height=d
	mesh.top_radius=r
	mesh.bottom_radius=r
	mesh.radial_segments=24
	mesh.material=mat
	part.mesh=mesh
	parent.add_child(part)
	part.position=at
	return part

func _number(parent:Node,cell:int,at:Vector3) -> void:
	var label:=Terr.plaque(parent,str(cell+1),at,.113,Color("#FFF8D7"),false)
	label.rotation.x=-PI*.5
	label.shaded=false
	label.outline_modulate=Color("#4C3424")
	label.outline_size=12
	label.double_sided=false

func center(index:int) -> Vector3:
	match game.activity:
		"pages":return Vector3((index%4-1.5)*.796,.0,(floori(index/4.)-.5)*1.092)
		"blooms":return Vector3(-.513+(index%3)*.823,.0,(floori(index/3.)-1)*.724)
		"music":return Vector3((index-1.5)*.845,.0,.067)
	return Vector3((index%3-1)*.703,.0,(floori(index/3.)-1)*.703)

func load_game(view,board:Table) -> void:
	world=view
	art=world.art
	game=board
	reduced=world.display.less_motion()
	mat_glow=pigment(Color("#FFBD54"),.31)
	mat_good=pigment(Color("#80E5B6"),.137)
	mat_hint=pigment(Color("#FFE79A"),.691)
	mat_wait=pigment(Color("#78502D"))
	water=pigment(Color("#26C8E6"),.123)
	dry=pigment(Color("#75523B"))
	match game.activity:
		"pages":
			radius=Vector2(.378,.516)
			top=.129
		"blooms":
			radius=Vector2(.398,.352)
			top=.34
			for row in 3:
				var p:=Vector3(-1.337,.0,(row-1)*.724)
				disc(self,p+Vector3.UP*.047,.293,.082,mat_glow)
				samples.append(art.spawn(self,"club_bud%d"%game.target[row],p+Vector3.UP*.089,.692))
		"music":
			radius=Vector2(.408,.568)
			top=.351
			# A row of bulbs echoes each note, with a second row of dots on
			# the drums themselves. The music is playable with sound off.
			for i in 5:
				var at:=Vector3((i-2)*.383,.097,-.798)
				disc(self,at,.146,.157,mat_wait)
				samples.append(disc(self,at+Vector3.UP*.09,.117,.067,mat_glow))
		"signal":
			for side in [-1,1]:
				art.spawn(self,"club_bud"+str(1+side),Vector3(side*1.363,0,.63),.83)
				art.spawn(self,"club_bud1",Vector3(side*1.382,0,.024),.685)
				art.spawn(self,"water_pail",Vector3(side*1.374,.245,-.614),.88)
	for i in game.slots.size():
		var cell:=Node3D.new()
		add_child(cell)
		cell.name="Place"+str(i)
		cell.position=center(i)
		var pad:MeshInstance3D
		if game.activity in ["blooms","music"]:
			pad=disc(cell,Vector3.UP*.021,.352 if game.activity=="blooms" else .397,.045,mat_wait)
		else:
			var size:=Vector3(.708,.033,.921) if game.activity=="pages" else Vector3(.668,.033,.668)
			pad=cube(cell,Vector3.UP*.021,size,mat_wait)
		var row:={"base":cell,"pad":pad,"part":null,"tilt":.0,"pressed":.0,
			"pipes":[],"angle":.0,"flipped":false}
		match game.activity:
			"pages":_book(row,i)
			"blooms":
				row.part=art.spawn(cell,"club_bud%d"%game.slots[i],Vector3.UP*.043,.905)
				_number(cell,i,Vector3(.239,.125,.184))
			"signal":_ditch(row,i)
			"music":_drum(row,i)
		cells.append(row)
	sync()

func _book(row:Dictionary,i:int) -> void:
	row.part=art.spawn(row.base,"club_book",Vector3.UP*.158)
	_number(row.part,i,Vector3(.007,.114,.274))
	var icon:=art.spawn(row.part,game.slots[i])
	var area: AABB=row.part.global_transform.affine_inverse()*art.bounds(icon)
	var ratio:=.468/maxf(area.size.x,maxf(area.size.y,area.size.z))
	icon.scale=Vector3.ONE*ratio
	# Attached to the underside. Hidden until the book turns over.
	icon.rotation.z=PI
	icon.position=Vector3(0,-.108,0)+Vector3(area.get_center().x,area.position.y,-area.get_center().z)*ratio
	icon.hide()
	row.icon=icon

func _ditch(row:Dictionary,i:int) -> void:
	row.part=art.spawn(row.base,"club_canal",Vector3.UP*.041)
	var base:Node3D=row.part
	row.pipes.append(disc(base,Vector3.UP*.17,.106,.031,dry))
	if i==4:art.spawn(base,"club_well")
	for bit in 4:
		if not int(game.slots[i])&(1<<bit):continue
		var arm:=art.spawn(base,"club_ditch")
		arm.rotation.y=-PI*.5*bit
		row.pipes.append(cube(arm,Vector3(.0,.177,-.179),Vector3(.157,.024,.348),dry))
	_number(row.base,i,Vector3(-.218,.279,.239))

func _drum(row:Dictionary,i:int) -> void:
	row.part=art.spawn(row.base,"club_tone%d"%i,Vector3.UP*.04)
	var light:=OmniLight3D.new()
	light.light_color=COLORS[i]
	light.omni_range=1.139
	light.omni_attenuation=.696
	light.position=Vector3.UP*.672
	light.light_energy=.0
	row.base.add_child(light)
	row.light=light
	row.bright=pigment(COLORS[i],.455)
	cube(row.base,Vector3(0,.044,.705),Vector3(.623,.074,.299),mat_wait)
	var tag:=Terr.plaque(row.base,str(i+1)+"  "+["Do","Mi","Sol","La"][i],Vector3(.0,.089,.701),.151,Color("#FFF1D5"),false)
	tag.rotation.x=-PI*.5

func pick(screen:Vector2) -> int:
	var point:Vector3=world.ground(screen,global_position.y+top)-global_position
	var cell:=-1
	var best:=INF
	for i in cells.size():
		var delta:Vector3=point-center(i)
		var score:=Vector2(delta.x,delta.z).length_squared()
		if absf(delta.x)<radius.x and absf(delta.z)<radius.y and score<best:
			cell=i
			best=score
	return cell

func pulse(index:int) -> void:
	if index<0 or index>=cells.size():return
	cells[index].pressed=.31

func update_meter(active:int,warm:bool) -> void:
	if game.activity!="music":return
	for i in samples.size():
		samples[i].visible=not game.done and i<game.verses[game.verse].size()
		samples[i].material_override=mat_hint if active==i else (mat_good if not warm and i<game.step else dry)

func sync(hit:=-1,previous:=-1,result:="") -> void:
	if game.activity=="blooms" and previous>=0 and result in ["swap","finish"]:
		var a:Node3D=cells[previous].part
		var b:Node3D=cells[hit].part
		a.reparent(cells[hit].base,true)
		b.reparent(cells[previous].base,true)
		cells[previous].part=b
		cells[hit].part=a
	if game.activity=="signal" and hit>=0 and result in ["turn","finish"]:cells[hit].angle-=PI*.5
	if hit>=0:pulse(hit)
	for index in cells.size():
		var row:Dictionary=cells[index]
		if game.activity=="pages":row.flipped=index in game.matched or index in game.open
		if game.activity=="signal":
			for strip:MeshInstance3D in row.pipes:strip.material_override=water if index in game.running else dry

func tick(dt:float) -> void:
	clock+=dt
	var ease:=1. if reduced else 1.-exp(-dt*14.)
	for i in cells.size():
		var c:Dictionary=cells[i]
		var item:Node3D=c.part
		c.pressed=maxf(0.,float(c.pressed)-dt)
		var strength:float=c.pressed/.31
		var lit:=i in explicit or game.done
		var touch:bool=i in game.open or hover==i or c.pressed>0
		var correct:bool=i in game.matched or (game.activity=="blooms" and game.solution[i]==game.slots[i])
		var tint:=mat_hint if lit else (mat_glow if touch else (mat_good if correct else mat_wait))
		if c.pad.material_override!=tint:c.pad.material_override=tint
		match game.activity:
			"pages":
				c.tilt=move_toward(float(c.tilt),float(int(c.flipped)),1. if reduced else dt*3.84)
				var f:=smoothstep(0.,1.,c.tilt)
				var arc:=sin(f*PI)
				item.rotation.z=PI*f
				item.position.y=.159+arc*.299+(.04 if hover==i and not reduced else 0.)
				c.icon.visible=f>.52
			"blooms":
				var dest:=.137 if i in game.open else .044
				item.position=item.position.lerp(Vector3.UP*dest,ease)
				if not reduced:item.position.y+=minf(.232,Vector2(item.position.x,item.position.z).length()*.153)*ease
			"signal":
				item.rotation.y=lerpf(item.rotation.y,c.angle,ease)
				item.position.y=.044 if reduced else .044+sin(strength*PI)*.063
			"music":
				c.light.light_energy=strength*2.26 if not reduced else strength*.652
				if strength>.0:
					c.pad.material_override=c.bright
				if not reduced:item.scale.y=1.-.105*sin(strength*PI)
