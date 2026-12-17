extends "res://scripts/settlement/Fields.gd"

## Retain plot stages, crop pricing, soil, rotation and seed unlocks. Island
## bins, compost and boreholes stay local even when the camera goes home.
const Site=preload("res://scripts/settlement/IslandSite.gd")
var site:=Site.new()
var materials:Dictionary={}

func _init() -> void:
	super()
	plots.clear()

func _present(_c,id:String) -> bool:
	return site.pieces.has(id)

func _consume_humus(_c,spend:=false) -> bool:
	if materials.get("humus",0)<1:return false
	if spend:
		materials.humus-=1
		if materials.humus<=0:materials.erase("humus")
	return true

func _return_stalk(_c) -> void:
	var n:=int(materials.get("stalk",0))+1
	if n<4:materials.stalk=n
	else:
		materials.erase("stalk")
		materials.humus=int(materials.get("humus",0))+2

func _site_name(id:String) -> String:
	return "海边农场 · %d 号畦"%(int(plots[id].index)+1)

func _soil_bonus(_p:Dictionary,crop:String) -> bool:
	return site.shore.shape==1 and crop in ["carrot","radish","pumpkin"]

func seed_issue(c,crop:String,group:String) -> String:
	if site.shore.shape==5 and site.pieces.has("well") and unlocked(c,crop):return ""
	return super(c,crop,group)

func issue(c,id:String,job:String,seed:String="",auto:=false,prepaid:=false) -> String:
	if job=="fertilize" and materials.get("humus",0)<1:return "本地堆肥用完了。收获四畦能沤出两份，也能随船带来。"
	return super(c,id,job,seed,auto,prepaid)
