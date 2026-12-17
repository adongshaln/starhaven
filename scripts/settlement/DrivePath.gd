extends RefCounted

## Physical centreline. Round each right angle with a circular arc, preserve
## reversing manoeuvres and sample exactly the same curve in preview and play.
## x and y in this script map to Godot X and Z, in metres.
const HALF_WIDTH:=.975
const REACH:=1.40
const TURN_RADIUS:=1.19
const TREAD:=.034
var points:=PackedVector2Array()
var headings:=PackedVector2Array()
var distances:=PackedFloat32Array()
var backwards:=PackedByteArray()
var swept:=[]
var length:=0.
var arrive:=0.
var leave:=0.
var reverse:=false
var bounds:=Rect2()

func _segment(p:Vector2,weight:float) -> void:
	if points.is_empty():
		points.append(p)
		distances.append(0.)
		return
	var previous:=points[-1]
	var distance:=p.distance_to(previous)
	if distance<.0001:return
	var unit:Vector2=(p-previous)/distance
	var normal:=Vector2(-unit.y,unit.x)
	var reach:=distance*.5+REACH
	var center:Vector2=(previous+p)*.5
	var width:=HALF_WIDTH
	if weight<1.:width+=TREAD
	var radius:=unit.abs()*reach+normal.abs()*width
	var cover:=Rect2(center-radius,radius*2.)
	bounds=cover if swept.is_empty() else bounds.merge(cover)
	swept.append([cover,center,unit,normal,reach,width])
	length+=distance
	headings.append(-unit if reverse else unit)
	backwards.append(int(reverse))
	points.append(p)
	distances.append(length)

func build(track:Dictionary) -> void:
	points.clear()
	headings.clear()
	distances.clear()
	backwards.clear()
	swept.clear()
	reverse=false
	length=0.
	arrive=0.
	leave=0.
	var path:=PackedVector2Array()
	var sections:=[]
	for key in ["approach","rows","back"]:
		var line:Array=track.get(key,[])
		for i in range(0,line.size()-1,2):
			var p:=Vector2(line[i],line[i+1])*.5
			if path.is_empty() or p!=path[-1]:path.append(p)
		sections.append(path.size()-1)
	for i in path.size():
		var p:=path[i]
		if i==0 or i==path.size()-1:_segment(p,1.)
		else:
			var first:=p-path[i-1]
			var last:=path[i+1]-p
			var r:=minf(TURN_RADIUS,.49*minf(first.length(),last.length()))
			var a:=first.normalized()
			var b:=last.normalized()
			var dot:=a.dot(b)
			if absf(dot)>.995:
				_segment(p,1.)
				if dot<0.:reverse=not reverse
			else:
				var turn:=b-a
				var axis:=p+turn*r
				var angle:=a.angle_to(b)
				_segment(p-a*r,1.)
				for j in range(1,11):
					_segment(axis-b.rotated(angle*j/10.)*r,.5)
		if i==sections[0]:arrive=length
		if i==sections[1]:leave=length

func touches(area:Rect2i) -> bool:
	var object:=Rect2(Vector2(area.position)*.5,Vector2(area.size)*.5)
	if not bounds.intersects(object):return false
	var half:=object.size*.5
	var center:=object.get_center()
	for seg:Array in swept:
		var box:Rect2=seg[0]
		if not object.intersects(box):continue
		var offset:Vector2=center-seg[1]
		var a:Vector2=seg[2]
		var b:Vector2=seg[3]
		if absf(a.dot(offset))>seg[4]+a.abs().dot(half):continue
		if absf(b.dot(offset))>seg[5]+b.abs().dot(half):continue
		return true
	return false

func distance_at(fraction:float) -> float:
	# Transit is faster than a field pass. Even the nearest plot gets the
	# majority of the work shift, keeping the driver visible at the field.
	var t:=clampf(fraction,0.,1.)
	var road:=maxf(.1,arrive+length-leave)
	var total_weight:=road*.31+leave-arrive
	var time_on_road:=clampf(road*.31/total_weight,.16,.47)
	var cut:=time_on_road*arrive/road
	if t<cut:return arrive*t/cut
	if t<1.-time_on_road+cut:return lerpf(arrive,leave,(t-cut)/(1.-time_on_road))
	return lerpf(leave,length,1.-(1.-t)/maxf(.0001,time_on_road-cut))

func sample(at:float) -> Dictionary:
	if points.size()<2:return {"point":Vector3.ZERO,"dir":Vector3.FORWARD,"reverse":false}
	var d:=clampf(at,0.,length)
	var i:=clampi(distances.bsearch(d)-1,0,headings.size()-1)
	var lo:=distances[i]
	var hi:=distances[i+1]
	var mix:=clampf((d-lo)/maxf(.00001,hi-lo),0.,1.)
	var p:=points[i].lerp(points[i+1],mix)
	var dir:=headings[i]
	var u:=i-1 if mix<.5 else i+1
	if u>=0 and u<headings.size() and backwards[i]==backwards[u]:
		var k:=clampf(.5-minf(.5,minf(d-lo,hi-d)/.273),.0,.5)
		dir=dir.lerp(headings[u],k).normalized()
	return {"point":Vector3(p.x,0,p.y),"dir":Vector3(dir.x,0,dir.y),"reverse":backwards[i]!=0,"work":d>=arrive and d<=leave}
