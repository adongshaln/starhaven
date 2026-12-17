extends RefCounted
## Solar time is shared with the lamps and windows. Separate a warm key from
## the skylight so that low sun does not turn green crops and shadows brown.
const Cycle=preload("res://scripts/world/TownLighting.gd")

static func sky_lamp() -> DirectionalLight3D:
	var lamp:=DirectionalLight3D.new()
	lamp.name="Skylight"
	lamp.sky_mode=DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	lamp.light_cull_mask=3
	lamp.light_specular=.0
	lamp.visible=false
	return lamp

static func sample(light:Cycle,sky:DirectionalLight3D,env:Environment,indoors:bool,at:float,season:int,weather:String) -> void:
	var offset:float=sin((at/1440.-.5)*TAU)*[.0,1.05,.0,-1.1][season]
	var hour:=at/60.-offset
	light.sample(hour,"cloudy" if weather=="snow" else weather,env)
	sky.visible=not indoors
	env.fog_enabled=not indoors
	if indoors:return
	var height:=cos((hour-12.)*TAU/24.)
	var glare:=light.gold*(1.-light.cloud*.68)
	var dawn:=1.-smoothstep(9.,15.,hour)
	var warm:=Color("#ffb477").lerp(Color("#ffd09c"),dawn)
	var day_tint:Color=[Color("#fff7e6"),Color("#fff6dc"),Color("#ffeed2"),Color("#fff8eb")][season]
	if weather=="sakura":day_tint=day_tint.lerp(Color("#ffd3d5"),.28)
	var tint:=Color("#82a4ff").lerp(day_tint,smoothstep(-.32,.38,height))
	var bath:=smoothstep(-.24,.19,height)
	tint=tint.lerp(warm,glare*.91)
	light.key_color=tint.lerp(Color("#c3d7f2"),light.cloud*.71)
	light.key_power=(lerpf(.316,1.13,bath)+glare*(.146+.012*dawn))*(1.-.669*light.cloud)
	light.angle.x-=light.gold*(6.5+dawn*2.)+.67
	# Cold reflected light from the opposite hemisphere, strongest at sunrise.
	sky.rotation_degrees=Vector3(-38.+glare*12.,light.angle.y+154.,0.)
	sky.light_color=Color("#869eff").lerp(Color("#a4d5ff"),light.day)
	sky.light_energy=.067+glare*.166+light.cloud*.077+light.night*.08
	var ambient:=Color("#7796df").lerp(Color("#d9ecff"),light.day)
	ambient=ambient.lerp(Color("#cadcfe"),glare*.54)
	env.ambient_light_color=ambient.lerp(Color("#bdd1e9"),light.cloud*.38)
	env.ambient_light_energy=lerpf(.286,.438,light.day)+glare*.082+.089*light.cloud
	env.tonemap_exposure*=1.+.032*glare+.05*light.night
	env.background_color=env.background_color.lerp(Color("#ffdfbb"),dawn*glare*.47)
	# Depth haze starts behind the plane of focus in all zoom settings.
	env.fog_mode=Environment.FOG_MODE_DEPTH
	env.fog_light_color=Color("#3d518f").lerp(Color("#bde2fa"),light.day).lerp(warm,glare*.65)
	env.fog_light_color=env.fog_light_color.lerp(Color("#9baec6"),light.cloud*.51)
	env.fog_light_energy=.81
	env.fog_density=.102+.02*glare+.085*light.cloud
	env.fog_depth_curve=1.39
	env.fog_sky_affect=.0

static func distance_haze(env:Environment,depth:float,span:float,size:float) -> void:
	var start:=depth+clampf(size*.045,.61,2.17)
	env.fog_depth_begin=start
	env.fog_depth_end=maxf(start+7.3,depth+maxf(8.2,(span-7.2)*1.24))
