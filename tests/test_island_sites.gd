extends SceneTree

## The deck built by P04, its 4 x 4 crop rectangle and a working bore
## must fit simultaneously, with all 18 entrances connected to the dock.
## Full sweep over 18,000 islands: STARHAVEN_WORLDS=1000 godot --headless
## --path . -s res://tests/test_island_sites.gd
const B=preload("res://scripts/settlement/IslandSite.gd")
const I=preload("res://scripts/settlement/Isles.gd")
func _init():
	var t=Time.get_ticks_msec()
	var isles=I.new()
	var layer=B.new()
	var n=0
	var worlds:=6
	if OS.has_environment("STARHAVEN_WORLDS"):worlds=maxi(1,OS.get_environment("STARHAVEN_WORLDS").to_int())
	for i in worlds:
		isles.generate(i*11549+491)
		for isle:Dictionary in isles.islands.values():
			layer.survey(isle)
			for j in 16:layer.pieces["b"+str(j)]=B.make("soil",B.COAST,B.slot(j))
			layer.pieces.well=B.make("well",B.COAST,B.WATERWELL)
			layer.reindex()
			for id in layer.pieces:
				var r=layer.can_place(id,layer.pieces[id])
				if not r.ok:
					print("FAIL ",i," ",isle.name," ",id," ",r.message," ",r.bad.keys().slice(0,1))
					quit(1)
					return
			n+=1
		if i%100==0:print("CHECK ",n," island sites ",Time.get_ticks_msec()-t," ms")
	print("PASS ",n," parcels ",Time.get_ticks_msec()-t," ms")
	quit()
