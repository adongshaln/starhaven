extends RefCounted
## Spatial actions follow the accepted work order. No write access to XP,
## route payment or inventory is needed to act out a shift.
const Actor=preload("res://scripts/settlement/view/FarmActor.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const S=preload("res://scripts/settlement/School.gd")
const FACILITIES:={
	"instruct":"hall","attend":"hall","packing":"market_hall","chef":"kitchen","smelt_c":"smeltery","smelt_i":"smeltery","can":"smeltery","quartz":"mine_station",
	"practice":"shed","lesson":"shed","tutor":"shed","exam":"shed","coach":"shed","chart":"pier",
	"pilot":"pier","bread":"oven","flour":"mill","hydro":"well"
}
const RESTS:={
	"hina_dress":["read","tea","stretch"],"hoshino":["tea","stretch","watch"],"arisu_maid":["read","chat","stretch"],
	"ako_dress":["read","tea","watch"],"kazusa_band":["music","music","read"],"midori_maid":["paint","paint","chat"],
	"shiroko_riding":["stretch","stretch","watch"],"noa_pajama":["read","tea","paint"],"mika":["serve","chat","tea"],
	"mari_idol":["chat","music","tea"],"yuuka_pajama":["read","read","stretch"]
}
const SHORT_LINES:={
	"instruct":["这道题我们一起算。","就拿昨天的工作举例吧。"],
	"attend":["我打算明天自己试试。","这一段我记在本子上了。"],
	"packing":["预留的那袋单独放吧。","我来数最后一遍。"],
	"river_wheel":["水管尽头也出水了。","先把这桶留给远一点的田。"],
	"sun_nursery":["根都站稳了。","这盘壮苗该见见太阳了。"],
	"birch_retreat":["落叶先留给树根。","这捆正好够修长椅。"],
	"reed_basin":["筛底这颗是石英。","再把砂子过一遍。"],
	"engine_yard":["明早出车前再核对一次。","把铜件和铁件分开放。"],
	"signal_house":["来船认出我们的旗了。","风转向了，记一下。"],
	"water":["这排还有两畦。","水沿着田埂慢慢渗下去了。","另一行我也看过了。"],
	"harvest":["这篮有点沉哦。","这一茬正合适。","慢慢来，别压坏了。"],
	"sow":["留好间隔，再撒下一把。","这一行交给我吧。"],
	"construct":["从门口就能看见河。","把那块木料递给我吧。"],
	"wood":["这些正好够用。","一起扛回去吧。"],"stone":["先挑平整的。","石料归到这一边。"],
	"care":["新叶真漂亮。","原来水珠能挂这么久。"],"spray4":["明早就知道了。"],
	"copper":["铜矿分在这边。"],"iron":["矿车要回来了。"],"bread":["闻到面包香了吗？"],
	"tea":["慢慢喝，先别急。"],"meal":["老师也来坐吧。","好热，先吹一吹。"],
	"read":["原来如此……","这页先折个角。"],"lesson":["让我再算一次。"],
	"rest":["今天想歇一会儿。","这一班先让我缓一缓。"],
	"music":["这段和上次不太一样。"],"chat":["去河边走走？","又有新芽了呀。"],
}
const SHORT_PERSONAL:={
	"arisu_maid":"今天的冒险从哪里开始？","hina_dress":"风很凉，坐一会儿吧。","ako_dress":"今日的账，我已经核对过了。",
	"hoshino":"唔……晒太阳的好地方。","midori_maid":"这抹绿，我要记下来。","shiroko_riding":"嗯，沿着河跑一圈。",
	"yuuka_pajama":"还得把明天的份也算上。","noa_pajama":"这件事，我会记下来的。"
}
var view
var t:Town
var rng:=RandomNumberGenerator.new()
var since_order:=0.
var turn_timer:=.0
var next_phrase:=4.
var invitation:Dictionary={}
var leader:=""
var spoken_at:=-99.
const INVITATIONS:={"pages":"今晚一起翻翻收藏册吗？","signal":"桌上的小渠还差几段。","music":"来听一段新曲子吧。","blooms":"窗边的三排花，怎么摆好呢？"}
var since_change:=.0
var occupied:Dictionary={}
var event_data:Dictionary={}
var current_key:=""
var control_state:=""
var ambience:Node3D
var smoke:=[]
var steam:=[]
var fireflies:=[]
var festival_lanterns:=[]
var bases:Dictionary={}
var parked_driver:Actor
var exhaust:GPUParticles3D
var water_sprays:=[]
var _served:=[]
var _notify_bar:Dictionary={}

func setup(world) -> void:
	view=world
	t=view.town
	rng.seed=t.sea.world_seed+812
	turn_timer=.0

func site_for(o:Dictionary) -> String:
	var job:String=o.get("job","")
	if job=="vendor":return "market_hall" if t.active("market_hall") else "altar"
	if job in ["construct","seminar"]:return o.get("target","")
	return FACILITIES.get(job,"")

func area_for(id:String) -> String:
	if id not in t.staff.roster:return ""
	var task:=t.staff.active_job(id)
	if task.get("job","")=="sail" and t.sea.trip.get("at_sea",false):return ""
	var point:=site_for(task)
	var list:Array=task.get("plots",[])
	if point in t.layout.pieces:return t.layout.pieces[point].zone
	if not list.is_empty() and list[0] in t.layout.pieces:return t.layout.pieces[list[0]].zone
	if (task.get("job","") in Town.SPRAYS or point.begins_with("field:")) and (str(task.get("group","")).begins_with("n") or point.begins_with("field:")):return "north"
	if task.is_empty() or task.job=="rest":
		if leader==id and invitation.get("site","") in t.layout.pieces:return t.layout.pieces[invitation.site].zone
		var local:=t.city.site_for(t,id)
		if local in t.layout.pieces:return t.layout.pieces[local].zone
		elif t.pots>0 and t.minute>=1080 and t.active("kitchen"):return t.layout.pieces.kitchen.zone
		elif not t.staff.strike.is_empty() and t.active("kitchen"):return t.layout.pieces.kitchen.zone
	return "home"

func roster() -> Array:
	invitation=t.club.invitation(t)
	leader=invitation.get("leader","") if t.minute<t.club.HOST_LEAVES else ""
	var expected:=[]
	for id:String in t.staff.roster:
		if area_for(id)==view.zone:expected.append(id)
	return expected

func _job_kind(o:Dictionary) -> String:
	if o.is_empty():return "rest"
	return o.get("operation",o.job) if not o.job in S.MACHINES else o.job

func _door(id:String,offset:int=0) -> Vector3:
	var location:Dictionary=t.layout.pieces.get(id,{})
	if location.is_empty():return Vector3.ZERO
	var doors:=B.doors(location)
	var point:=B.world(doors[offset%doors.size()])
	var outward:=Vector3.BACK.rotated(Vector3.UP,-float(location.turn)*PI*.5)*(-1 if id=="pier" else 1)
	return point+outward*(.172+offset%2*.073)

func station_front(site:String,turn:int) -> Vector3:
	var data:Dictionary=t.layout.pieces[site]
	var x:float=[-.884,.38,1.21,-.28][posmod(turn,4)]
	var local:=Vector3(x,0.,B.shape(site).y*.25+.762)
	return view.pos(site)+local.rotated(Vector3.UP,-PI*.5*float(data.turn))

func _personal_time(id:String) -> String:
	if t.staff.pupils[id].stop or not t.staff.strike.is_empty():return "rest"
	if t.minute>=1320 or t.minute<360:return "sleep"
	if t.pots>0 and t.minute>=1080 and t.active("kitchen"):return "meal"
	var activities:Array=RESTS.get(id,["tea","chat","watch","stretch"])
	return activities[rng.randi_range(0,activities.size()-1)]

func _schedule(id:String,agent:Actor,order:Dictionary) -> Dictionary:
	var index:=t.staff.roster.find(id)
	var site:=site_for(order)
	var targets:Array=order.get("plots",[])
	var job:=_job_kind(order)
	if job=="vendor":job="serve"
	if job=="seminar":job=site
	var free:=job=="rest"
	var focus:=Vector3.ZERO
	var at:=Vector3.ZERO
	var carry:=""
	var seat:=Vector3.ZERO
	var turn:=agent.task_turn
	var corner:=float(turn%3-1)
	if free:job=_personal_time(id)
	if free and id==leader and invitation.get("site","") in t.layout.pieces:
		site=invitation.site
		job={"pages":"read","blooms":"paint","signal":"watch","music":"music"}.get(invitation.activity,"watch")
		if t.weather=="rainy":job="watch"
	elif free:
		var local:=t.city.site_for(t,id)
		if local in t.layout.pieces:
			site=local
			var kind:String=t.layout.pieces[site].kind
			job=C.BLOCKS.get(kind,{}).get("activity","sleep" if job=="sleep" else "watch")
			corner=(index%4-1.5)*1.12
	if not targets.is_empty():
		var field:String=targets[turn%targets.size()]
		if order.get("job","")=="orchard":
			job=order.get("tree_ops",{}).get(field,"care")
			if job=="dust":job="care"
		if not field in t.layout.pieces:
			site="glasshouse"
		else:
			focus=view.pos(field)
			var gap:=1.485
			at=focus+Vector3(.319*corner,0,-gap if turn%3!=2 else gap)
			if job=="water":carry="watering_can"
			if job=="sow":carry="seed_sack"
	if order.get("job","") in Town.SPRAYS:
		var group:String=order.get("group","")
		var members:=t.farm.members(group)
		if group=="glass":site="glasshouse"
		elif not members.is_empty():
			focus=Town.Water.center(order.units[0])
			at=focus+Vector3(1.384,0,1.423)
	if site in t.layout.pieces:
		at=_door(site,index)
		focus=view.pos(site)
		var offset:=Vector3.RIGHT.rotated(Vector3.UP,-PI*.5*float(t.layout.pieces[site].turn))
		at+=offset*(.543*corner)
		if free and id==leader:
			var forward:=Vector3.BACK.rotated(Vector3.UP,-PI*.5*float(t.layout.pieces[site].turn))
			at+=forward*.49
			focus=at+forward*2.-offset*.442
		if order.get("job","") in ["instruct","attend"]:
			var forward:=Vector3.BACK.rotated(Vector3.UP,-PI*.5*float(t.layout.pieces[site].turn))
			var side:=1. if job=="attend" else -1.
			var opening:=B.position(t.layout.pieces[site])+forward*(B.shape("hall").y*.25+.752)
			at=opening+offset*side*.688
			focus=opening-offset*side*.821
			job="read" if job=="attend" else "chat"
		elif order.get("job","")=="packing":
			job="serve"
		if order.get("job","")=="seminar":
			at=station_front(site,turn)
			var side:=Vector3.BACK.rotated(Vector3.UP,-PI*.5*float(t.layout.pieces[site].turn))
			focus=at+side*.931+offset*(-.812 if turn%2==0 else .737)
			if turn%3==1:
				focus=view.pos(site)+Vector3.UP*.62
				job="read"
	elif site.begins_with("field:"):
		focus=view.pos(site)
		at=focus+Vector3(corner*1.18,0,2.153)
	elif site=="P01":
		focus=Vector3(13.413,0,.51)
		at=focus+Vector3(1.1*corner,0,.719)
	elif job in ["wood","stone","copper","iron","quartz"]:
		if job=="wood":
			focus=Vector3(-12.384,0,-6.147+float((index*4+turn*3)%13))
			at=focus+Vector3(1.113,0,.3)
		else:
			focus=Vector3(15.98,0,-7.914)
			at=focus+Vector3((index%3-1)*1.119,0,1.25)
			if job!="stone" and t.active("mine_station"):at=_door("mine_station",index)
		if turn%2==1:
			var drop:="barn" if t.active("barn") else ("kitchen" if t.active("kitchen") else "altar")
			if job in C.MINES and t.active("smeltery"):drop="smeltery"
			if t.layout.pieces[drop].zone==view.zone:
				at=_door(drop,index)
				focus=view.pos(drop)
				carry="wood_bundle" if job=="wood" else ("rock" if job=="stone" else "vein_"+job)
	elif job in ["meal","rest"]:
		var spot:="kitchen" if "kitchen" in view.sites else "altar"
		focus=view.pos(spot)
		var i:=roster().find(id)
		if view.events.meal_position!=Vector3.ZERO:focus=view.events.meal_position
		if view.events.meal_position!=Vector3.ZERO and i>=0 and i<6:
			var x:float=[-.851,.851,-.851,.851,0.,0.][i]
			var side:float=-1. if i in [0,1,4] else 1.
			seat=focus+Vector3(x,.158,side*.986)
			at=focus+Vector3(x,0,side*1.263)
		else:
			var a:=TAU*float(index)/maxi(4,t.staff.roster.size())
			at=focus+Vector3(2.59*cos(a),0.,2.164*sin(a))
	elif job=="sleep":
		var spot:="dorm" if t.active("dorm") else ("hall" if t.layout.pieces.has("hall") else "altar")
		at=_door(spot,index)+Vector3(corner,0,0)
		focus=view.pos(spot)
	elif at==Vector3.ZERO:
		var free_spots:=[Vector3(5.217,0,.412),Vector3(-2.116,0,-2.263),Vector3(2.1,0,3.013),
			Vector3(-.267,0,6.13),Vector3(-4.388,0,1.13),Vector3(-7.543,0,-2.31),Vector3(5.147,0,-2.818),Vector3(-2.147,0,4.114)]
		if job=="read":free_spots+=[Vector3(4.44,0,-2.384),Vector3(.51,0,3.56)]
		at=free_spots[rng.randi_range(0,free_spots.size()-1)]
		focus=at+Vector3(rng.randf_range(-.63,.63),.76,1.53)
		if job=="chat":
			for other in view.students:
				if other==id:continue
				var friend:Actor=view.students[other]
				if not friend.visible or friend._is_moving or friend.job=="sleep":continue
				focus=friend.position+Vector3.UP*.946
				at=friend.position+Vector3(.978,0,.423)
				break
	agent.task_turn+=1
	at=_choose_space(id,at)
	return {"point":at,"target":focus,"job":job,"tool":carry,"idle":free,"seat":seat}

func _choose_space(id:String,spot:Vector3) -> Vector3:
	var at:Vector3=view.path_point(spot)
	if is_free(id,at):return at
	for d in [.81,1.31,1.78]:
		for j in 8:
			var test:Vector3=view.path_point(spot+Vector3(cos(PI*j/4.),0,sin(PI*j/4.))*float(d))
			if is_free(id,test):return test
	return at

func is_free(id:String,where:Vector3) -> bool:
	for who in occupied:
		if who!=id and where.distance_squared_to(occupied[who])<.63:return false
	return true

func _step_into(actor:Actor,plan:Dictionary,arrived:bool) -> void:
	if not is_instance_valid(actor) or not actor.is_inside_tree():return
	if not arrived:
		actor.next_wander=1.65
		return
	actor.activity(plan.job,plan.target)
	actor.next_wander=rng.randf_range(7.76,14.45) if plan.idle else rng.randf_range(6.1,9.21)
	if plan.seat!=Vector3.ZERO:
		actor.settle(plan.seat,plan.target,plan.job=="meal")
		actor.next_wander=284.
	if plan.job=="sleep":
		actor.hide()
		actor.next_wander=185.
		return
	var job:String=t.staff.active_job(actor.agent_id).get("job","")
	_try_say(actor,job if job in ["instruct","attend","packing"] else plan.job)

func _try_say(actor:Actor,job:String) -> void:
	if next_phrase>0. or not actor.visible:return
	var words:=""
	var mood:="normal"
	if actor.agent_id in t.staff.requests:
		words="老师，我想换一班。"
		mood="sweat"
	elif actor.agent_id==leader and not invitation.is_empty() and t.total_time()-spoken_at>26.:
		words=INVITATIONS[invitation.activity]
		spoken_at=t.total_time()
	elif job in SHORT_LINES and rng.randf()<.74:
		var choices:Array=SHORT_LINES[job]
		words=choices[rng.randi_range(0,choices.size()-1)]
	elif actor.agent_id in SHORT_PERSONAL and job in ["chat","tea","read","watch"]:words=SHORT_PERSONAL[actor.agent_id]
	if words=="":return
	actor.talk(words,mood)
	next_phrase=rng.randf_range(11.,21.)

func restart() -> void:
	turn_timer=.0
	current_key=""
	occupied.clear()
	for actor:Actor in view.students.values():
		actor.break_for_next()
		actor.position_token=""
		actor.show()

func tick(delta:float,speed:float,moving:bool) -> void:
	turn_timer-=delta
	since_order+=delta
	next_phrase-=delta
	if turn_timer<=0.:
		view._spawn_roster()
		turn_timer=1.3
	var phase:="night" if t.minute>=1320 or t.minute<360 else ("evening" if t.minute>=1080 else ("lunch" if t.minute>=720 and t.minute<840 else "day"))
	if phase=="evening" and t.minute>=1200:phase="return" if t.minute>=1260 else "supper"
	var stamp:="%s/%s/%s/%s/%d/%d"%[t.day,phase,t.pots,view.zone,t.layout.revision,t.staff.agreements]
	stamp+="/"+leader
	if phase in ["return","evening"]:stamp+=str(t.city.preferred.hash())
	if stamp!=current_key:
		since_change=.0
		current_key=stamp
		occupied.clear()
		for agent:Actor in view.students.values():agent.position_token=""
	since_change+=delta
	for id:String in view.students:
		var actor:Actor=view.students[id]
		actor.time_scale=clampf(speed*1.03,1.,2.1)
		var order:=t.staff.active_job(id)
		var job:=_job_kind(order)
		var token:=str(order.get("day",0))+"/"+str(order.get("half",-1))+"/"+job
		if actor.position_token!=token:
			actor.break_for_next()
			actor.show()
			actor.set_umbrella_active(t.weather=="rainy" and job in ["rest","wood","stone"],actor.character_profile.accent_color)
			actor.position_token=token
			actor.task_turn=0
			actor.next_wander=rng.randf_range(.0,.45) if job!="rest" else rng.randf_range(.74,5.0)
			if phase in ["evening","supper","return"] and (t.pots>0 or id==leader or t.city.site_for(t,id)!=""):actor.next_wander=minf(actor.next_wander,.45)
			if job=="seminar":
				# Arrivals from another map already reached this building in
				# simulation time. Start the local action even while inspecting
				# a paused shift. Students visible elsewhere still walk here.
				var stop:=station_front(order.target,0)
				if actor.position.distance_to(stop)<.714:
					var arrival:=_schedule(id,actor,order)
					occupied[id]=arrival.point
					_step_into(actor,arrival,true)
			if phase=="night" and job=="rest":
				actor.hide()
				actor.next_wander=244.
		if job in S.MACHINES and is_instance_valid(view.vehicle):
			_driver(actor,view.vehicle)
			continue
		if actor._is_moving or not actor.visible:continue
		actor.next_wander-=delta*maxf(.91,speed*.66) if moving else 0.
		if not moving or actor.next_wander>0. or since_change<.24:continue
		if NavigationServer3D.map_get_iteration_id(view.get_world_3d().navigation_map)==0:continue
		var plan:=_schedule(id,actor,order)
		var target:Vector3=plan.point
		occupied[id]=target
		if actor.position.distance_squared_to(target)<.197:
			_step_into(actor,plan,true)
		else:
			var callback:=func(success:bool):_step_into(actor,plan,success)
			actor.walk_with(target,plan.target,callback,plan.tool)
			actor.next_wander=7.2

func _driver(actor:Actor,tractor:Node3D) -> void:
	if actor.job!="driver":
		actor.activity("driver",tractor.position+Vector3.BACK)
		actor.set_umbrella_active(false)
		actor.collision_layer=0
		actor._use_fixed_interact_yaw=false
		actor._has_face_target=false
	actor.position=tractor.transform*Vector3(0,.767,-.584)
	actor.rotation.y=tractor.rotation.y
