extends SceneTree

## Sample the two seasonal sand bars and all eighteen permanent islands in
## a thousand independent worlds. Set STARHAVEN_WORLDS for a quick smoke pass.

const Shore=preload("res://scripts/settlement/Shore.gd")
const Islands=preload("res://scripts/settlement/Isles.gd")
const Paths=preload("res://scripts/settlement/TrailMap.gd")
func _init():
	var s=Shore.new()
	var a=Islands.new()
	var p=Paths.new()
	var errors=0
	var count=0
	var shapes={}
	var max_minutes=0
	var max_incline=0.
	var starts=0
	var n:=1000
	if OS.has_environment("STARHAVEN_WORLDS"):n=maxi(1,OS.get_environment("STARHAVEN_WORLDS").to_int())
	for i in n:
		a.generate(i*11549+491)
		if a.islands.size()!=18 or a.options().size()!=3:errors+=1
		for info in a.islands.values()+a.shoals.values():
			s.init(info)
			var signature=s.signature()
			if signature in shapes:errors+=1
			shapes[signature]=true
			if not s.safe_route():errors+=1
			var map=p.generate(info)
			if map.nodes.size()!=3:
				errors+=1
				if errors<12:print("FAIL count ",map.nodes.size()," ",signature)
			for r in map.nodes:
				var prev=Paths.START
				max_minutes=maxi(max_minutes,r.minutes)
				for point in Paths.points(r):
					if prev.distance_to(point)>Paths.STEP+.001:errors+=1
					var slope=absf(s.altitude(prev.x,prev.y)-s.altitude(point.x,point.y))
					max_incline=maxf(max_incline,slope)
					if s.distance_at(point.x,point.y)<.33 or slope>.28:errors+=1
					prev=point
					starts+=1
			count+=1
		if i%100==0:print("CHECK ",i," sets ",count," ",errors," errors")
	print("PASS" if errors==0 else "FAIL"," ",count," islands ",errors," problems, ",shapes.size()," signatures max walk min ",max_minutes," slope ",max_incline," path steps ",starts)
	quit(0 if not errors else 1)
