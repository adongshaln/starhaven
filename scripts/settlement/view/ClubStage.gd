extends RefCounted

## Short meetings use the same furnished spaces at different hours and keep the
## playable town unchanged. The personal furniture comes from the supplied set.
const A=preload("res://scripts/settlement/view/FarmActor.gd")
const Terrace=preload("res://scripts/settlement/view/Terrace.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const FURNITURE:="res://assets/library/furniture/"
const INTERESTS:={
	"hina_dress":"ba_hina_upright_piano",
	"ako_dress":"ba_prefect_archive_wall",
	"arisu_maid":"ba_gamedev_arcade_cabinet",
	"hoshino":"ba_hoshino_whale_daybed",
	"mari_idol":"ba_mari_chapel_nook",
	"kazusa_band":"ba_kazusa_guitar_corner",
	"mika":"ba_bookshop_bakery_rack",
	"midori_maid":"ba_midori_art_easel",
	"momoi_maid":"ba_gamedev_arcade_cabinet",
	"shiroko_riding":"ba_shiroko_road_bike_rack",
	"yuuka_pajama":"ba_yuuka_accounting_station",
	"kisaki":"ba_kisaki_antique_shelf"
}
const MUSIC:={"hina_dress":true,"kazusa_band":true}

static func furniture(parent:Node,id:String,pos:Vector3,scale:=1.,yaw:=0.) -> Node3D:
	var scene:=load(FURNITURE+id+".glb") as PackedScene
	if scene==null:return null
	var item:=scene.instantiate() as Node3D
	item.position=pos
	item.rotation.y=yaw
	item.scale=Vector3.ONE*scale
	parent.add_child(item)
	return item

static func _inside(stage) -> void:
	stage.level.hide()
	stage.original_world=false
	stage._dust.hide()
	stage._petals.hide()
	stage._rain.hide()

static func _parlor(stage,id:String,topic:String) -> Vector3:
	_inside(stage)
	var room:Node3D=stage.stage_props
	stage.art.spawn(room,"common_room")
	furniture(room,"kk_cozy_armchair",Vector3(2.395,.05,.519),1.271,-.781)
	furniture(room,"kk_nightstand_lamp",Vector3(1.491,.044,-1.109),1.191,-.171)
	furniture(room,"ba_loaded_bookcase",Vector3(3.097,.047,-1.538),1.279,-.044)
	furniture(room,"kk_floor_lamp",Vector3(-2.675,.017,-1.02),1.397)
	furniture(room,INTERESTS.get(id,"ba_loaded_bookcase"),Vector3(-1.383,.03,-1.076),1.178,.183)
	furniture(room,"kk_low_coffee_table",Vector3(.179,.062,1.214),.843)
	var thing:Node3D=stage.art.spawn(room,"evening_player",Vector3(-.794,.076,.663),1.056)
	thing.rotation.y=.374
	if topic=="last_two":stage.art.spawn(room,"lunch",Vector3(.0,.596,.986),.675)
	for side in [-1,1]:
		var lamp:OmniLight3D=stage._illuminate(room,Vector3(-2.684 if side==-1 else 1.41,2.089 if side==-1 else 1.421,-.876),Color("#FFB968"),5.144,.0,false)
		lamp.light_energy=1.64
	var soft:OmniLight3D=stage._illuminate(room,Vector3(.112,2.857,.931),Color("#FFE1AC"),4.84,.0,false)
	soft.light_energy=.971
	var sky:OmniLight3D=stage._illuminate(room,Vector3(-.319,1.23,-3.32),Color("#4399C4"),3.94,.0,false)
	sky.light_energy=.887
	for n in 22:
		var x:float=n*.72-7.55
		var z:float=-6.6-n%4*1.18
		var height:float=2.11+.54*sin(x*.961)+.47*sin(x*.533)
		stage.art.spawn(room,["fir","aspen","tree"][n%3],Vector3(x,-3.4,z),height*.491)
	for n in 5:stage.art.spawn(room,"lantern",Vector3(-4.54+n*1.82,-1.676+.22*cos(n),-5.784-.91*(n%2)),1.07)
	return Vector3(.219,.067,-.052)

static func _outdoor(stage,person:String,place:String) -> Vector3:
	# A separate bend of the same river remains clear after the player
	# fills the town with lanterns and buildings.
	stage.level.hide()
	stage._dust.hide()
	var room:Node3D=stage.stage_props
	stage.art.spawn(room,"bank_path")
	Terrace.water(room,Vector3(3.,-.182,0),Vector2(6.36,49. if place=="week" else 41.),"#38bcb1")
	if place=="week":return Vector3(-2.72,.015,14.75)
	if person=="hoshino" or person=="kisaki":
		stage.art.spawn(room,"smooth_stone",Vector3.ZERO)
		stage.art.spawn(room,"garden_box",Vector3(-1.21,.0,-.142),.923)
		return Vector3(.044,.073,.372)
	if person in ["midori_maid","shiroko_riding"]:
		furniture(room,INTERESTS[person],Vector3(-1.275,.0,-.445),.91,.4)
	elif place=="garden":stage.art.spawn(room,"arch",Vector3(-.842,0,-1.346))
	else:stage.art.spawn(room,"garden_box",Vector3(-1.21,.0,-.142),.95)
	return Vector3(.138,.012,-.021)

static func open(stage,props:Dictionary) -> void:
	var who:String=props.who
	var place:String=props.setting
	var pose:String=props.get("pose","tea" if place=="parlor" else "watch")
	stage._daytime=float(props.get("at",968.))
	var at:=Vector3.ZERO
	if place=="class":
		_inside(stage)
		stage._furnish_class("放 学 以 后", C.name_of(who)+"　/　"+props.get("title","空白的一页"))
		if who in INTERESTS:furniture(stage.stage_props,INTERESTS[who],Vector3(-1.614,.048,-.913),.911,.186)
		at=Vector3(.151,.048,-.014)
	elif place=="parlor":at=_parlor(stage,who,props.get("topic",""))
	else:at=_outdoor(stage,who,place)
	var actor:A=stage._arrange(who,at,-.095 if place!="river" else .088,1.565)
	if actor!=null:
		actor.activity(pose,at+Vector3(-.14,.93,2.593))
		if place=="river" and who in ["hoshino","kisaki"]:
			actor._set_pose_mode("sit_sofa" if who=="hoshino" else "sofa_drink_tea")
			actor.foot_contact_shadow.hide()
	stage.scene_point=at+Vector3.UP*.337

static func shot(stage,record:Dictionary,line:Dictionary,first:bool) -> void:
	var place:String=record.props.setting
	var wide:bool=line.get("cue","") in ["school","wide","near"] or line.has("choices")
	var middle:Vector3=stage.scene_point
	if line.has("choices"):middle.y-=.137
	var zoom:=4.468 if wide else 3.276
	var yaw:=.132 if place=="river" else -.116
	if place in ["river","garden"]:
		middle.x+=.226
		yaw=.307
		zoom=4.224 if wide else 3.474
	if place=="parlor":
		zoom=4.398 if wide else 3.776
		yaw=-.213 if wide else -.126
		middle+=Vector3(-.176,.045,.198)
	elif place=="class":middle+=Vector3(-.182,.086,.061)
	stage._set_shot(middle,zoom,.271 if place in ["parlor","class"] else .391,yaw,first)
