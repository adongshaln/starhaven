extends "res://tests/test_campaign.gd"
const F=preload("res://scripts/settlement/view/FieldLight.gd")
const Model=preload("res://scripts/settlement/view/SeasonModels.gd")
const W=preload("res://scripts/settlement/view/Wayside.gd")
const Track=preload("res://scripts/settlement/DrivePath.gd")
const Cycle=preload("res://scripts/world/TownLighting.gd")

func light_checks() -> void:
	var light:=Cycle.new()
	var sky:=F.sky_lamp()
	var env:=Environment.new()
	for season in 4:
		for weather in C.WEATHER:
			var curve:=[]
			var jump_size:=.0
			var last:=-1.
			for minute in range(0,1441,5):
				F.sample(light,sky,env,false,minute,season,weather)
				if last>=0.:jump_size=maxf(jump_size,absf(last-light.key_power))
				last=light.key_power
				if minute%360==0:curve.append(last)
			check(jump_size<.072 and is_equal_approx(curve[0],curve[-1]),"continuous hour "+weather+str(season))
			check(curve[2]>curve[0]*2. and curve[2]>.32,"sun and moon "+weather)
			check(light.lamps>.99 and env.fog_enabled and sky.visible,"midnight lamps")
			F.sample(light,sky,env,false,720.,season,weather)
			check(light.lamps<.01 or (weather=="rainy" and light.lamps>.50),"noon lamps "+weather)
			F.sample(light,sky,env,true,720.,season,weather)
			check(not sky.visible and not env.fog_enabled,"cutaways clear")
	F.sample(light,sky,env,false,360.,1,"sunny")
	var summer:=light.day
	F.sample(light,sky,env,false,360.,3,"sunny")
	check(light.day<summer-.6,"long summer mornings")
	F.sample(light,sky,env,false,360.,0,"sunny")
	check(light.key_color.r>light.key_color.b and sky.light_color.b>sky.light_color.r,"complementary dawn")
	check(light.key_power>.8 and light.angle.x < -21.,"legible sunrise")
	for size in [4.,11.,36.,93.]:
		var at:=maxf(34.,1.35*size)
		F.distance_haze(env,at,size*1.3,size)
		check(env.fog_depth_begin>at and env.fog_depth_end>env.fog_depth_begin+7.,"keep foreground clear")
	sky.free()

func verges() -> void:
	var board:=B.new(false)
	var verge:=W.new()
	var models:=Model.new()
	for name in W.PLANTS:check(ResourceLoader.exists(models.asset_path(name)),"meadow model "+name)
	var groups:={}
	for n in 24:board.clearings.append(n)
	verge.fields(groups,board,null,321)
	var before:Dictionary=groups.duplicate(true)
	groups.clear()
	verge.fields(groups,board,null,321)
	check(groups==before and groups.size()==W.PLANTS.size(),"stable seeded flora")
	var bush:Transform3D=groups.meadow_clover[13]
	var p:=B.cell(bush.origin)
	board.set_piece("custom",B.make("tile","north",p))
	groups.clear()
	verge.fields(groups,board,null,321)
	check(not bush in groups.meadow_clover,"player tiles remove weeds")
	board.set_piece("custom",{})
	groups.clear()
	verge.fields(groups,board,null,321)
	check(groups==before,"removed props restore verge")
	var lane:=Track.new()
	lane.build({"approach":[-72,-46,54,-46],"rows":[54,-46,54,-6],"back":[54,-6,76,-6]})
	groups.clear()
	verge.fields(groups,board,lane,321)
	var removed:=0
	var unsafe:=0
	var plants:=0
	for kind in groups:
		removed+=before[kind].size()-groups[kind].size()
		for pose:Transform3D in groups[kind]:
			plants+=1
			if lane.touches(W.cover(pose.origin,.294*pose.basis.get_scale().x)):unsafe+=1
	check(unsafe==0 and removed>12 and plants>1400,"full tractor clearance")
	groups.clear()
	verge.fields(groups,board,null,11613)
	check(groups!=before,"town seed changes verges")
	print("CHECK patches ",plants," removed along lane ",removed)

func estate_bounds() -> void:
	var models:=Model.new()
	var parent:=Node3D.new()
	root.add_child(parent)
	for id in C.STATIONS+["six_paths"]:
		var home:=models.spawn(parent,id)
		var motion:Node3D=home.get_node_or_null("StationMotion")
		if id in C.STATIONS:check(motion!=null,"operating part "+id)
		for turn in 4:
			home.rotation.y=turn*PI*.5
			var dimensions:=B.shape(id,turn)
			for angle in 5:
				if motion!=null:
					match id:
						"river_wheel","engine_yard":motion.pivot.rotation.z=.631*angle
						"sun_nursery","signal_house":motion.pivot.rotation.y=.622*angle
						"reed_basin":motion._tip(-.271+.191*angle)
						"birch_retreat":motion.pivot.rotation.x=.051*(angle-2)
				# A rotated mesh's AABB can overestimate a round wheel. Check
				# the transformed vertices against the deed, including gutters.
				var bound:=Vector3.ZERO
				for part:MeshInstance3D in home.find_children("*","MeshInstance3D",true,false):
					var pose:=part.global_transform
					for vertex in part.mesh.get_faces():
						var point:Vector3=pose*vertex
						bound=bound.max(point.abs())
				check(bound.x<=dimensions.x*.25+.007 and bound.z<=dimensions.y*.25+.007,
					"%s %d / %d fit in deed %s"%( [id,turn,angle,bound] ))
		home.free()
	parent.free()

func run():
	light_checks()
	estate_bounds()
	verges()
	print("FAIL" if errors else "PASS"," seasons and landscape ",tests-errors,"/",tests)
	quit(1 if errors else 0)
