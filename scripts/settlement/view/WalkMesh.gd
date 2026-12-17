extends RefCounted
## Cut the grid only where reachability changes. Shared row and column cuts
## keep both ends of every portal identical. All half-metre cells, including
## the two shoulders of a bed, retain their original walkability.
const Grid=preload("res://scripts/settlement/AccessGrid.gd")
var _board:Dictionary={}

static func cuts(map:Grid) -> Array:
	var w:=map.region.size.x
	var h:=map.region.size.y
	var cols:=PackedByteArray()
	var rows:=PackedByteArray()
	cols.resize(w+1)
	rows.resize(h+1)
	cols[0]=1
	cols[w]=1
	rows[0]=1
	rows[h]=1
	var stride:=map.stride
	var mask:=map.walk
	for y in h:
		var at:=(y+1)*stride+1
		var left:=false
		for x in w:
			var value:=mask[at]==Grid.VISITED
			if x!=0 and left!=value:cols[x]=1
			if y!=0 and rows[y]==0 and value!=(mask[at-stride]==Grid.VISITED):rows[y]=1
			left=value
			at+=1
	var bridge:=map.bridge_box
	if bridge.has_area():
		for x in range(bridge.position.x,bridge.end.x+1):cols[x-map.region.position.x]=1
		for y in range(bridge.position.y,bridge.end.y+1):rows[y-map.region.position.y]=1
	var xs:=PackedInt32Array()
	var ys:=PackedInt32Array()
	for i in w+1:
		if cols[i]!=0:xs.append(map.region.position.x+i)
	for i in h+1:
		if rows[i]!=0:ys.append(map.region.position.y+i)
	return [xs,ys]

static func build(map:Grid) -> NavigationMesh:
	var breaks:=cuts(map)
	var xs:PackedInt32Array=breaks[0]
	var ys:PackedInt32Array=breaks[1]
	var grid:=NavigationMesh.new()
	grid.cell_size=.05
	grid.cell_height=.05
	var stride:=xs.size()
	var vertices:=PackedVector3Array()
	vertices.resize(ys.size()*stride)
	var bridge:=map.bridge_box
	var index:=0
	for y in ys:
		for x in xs:
			var height:=.0
			if bridge.has_point(Vector2i(x,y)):height=.21*sin(PI*float(x-bridge.position.x)/bridge.size.x)
			vertices[index]=Vector3(x*.5,height,y*.5)
			index+=1
	grid.vertices=vertices
	for j in ys.size()-1:
		for i in xs.size()-1:
			if not map.reachable(Vector2i(xs[i],ys[j])):continue
			var k:=j*stride+i
			grid.add_polygon(PackedInt32Array([k,k+1,k+1+stride,k+stride]))
	return grid

func mesh(map:Grid,zone:String) -> NavigationMesh:
	var item:Dictionary=_board.get(zone,{})
	if item.get("source")!=map or item.get("rev",-1)!=map.version:
		item={"source":map,"rev":map.version,"surface":build(map)}
		_board[zone]=item
	return item.surface
