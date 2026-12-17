extends RefCounted

## Reachable sites only. The dock, route, marker, crew footsteps and cargo use
## the same saved trail. World-space coordinates serialize as ordinary numbers.
const Shore=preload("res://scripts/settlement/Shore.gd")
const STEP:=.413
const START:=Vector2(-4.5,3.882)
const DIRECTIONS:=[Vector2i.LEFT,Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN]
const RIDGES:=["月牙内湾","西台阶地","泉水分界","风旗下方","雾松林缘","黑石暖坡"]
const CLUES:=[
	"石阶的尽头还有半枚磨圆的系船环。背风的一面留着干燥的细沙。",
	"远处的平台和脚下的石层严丝合缝，中间只隔着一段浅水。",
	"这里有两条水线。上面那条是白色的，下面那条藏在苔藓底下。",
	"风旗已经褪色。顺着旧绳的方向走，能找到风轮用过的木销。",
	"树皮上有规律地刻着三道短线，沿林子一路指向海边。",
	"石壁上的水汽凝成小珠。向阳的一面已经有新芽了。"
]
const RESOURCES:=["wood","stone","humus","water","coal","copper"]
const ICONS:={"wood":"wood_bundle","stone":"rock","humus":"seed_sack","water":"reed",
	"coal":"vein_coal","copper":"vein_copper","quartz":"vein_quartz","seaglass":"seaglass","iron":"vein_iron"}
const REVISION:=1
var shore:Shore
var heights:Dictionary={}
var distance:Dictionary={}
var parent:Dictionary={}
var steps:Dictionary={}
var available:=[]
var reachable:=0
var max_slope:=.0

static func location(p:Vector2i) -> Vector2:
	return START+Vector2(p)*STEP

static func clear_of_objects(at:Vector2,index:int) -> bool:
	if at.distance_squared_to(Shore.WORK)<1.58 or at.distance_squared_to(Shore.HARVEST)<.674 or at.distance_squared_to(Shore.DEED)<1.28:return false
	if index==3 and at.distance_squared_to(Vector2(-4.595,-1.324))<1.351:return false
	if at.y>=4.877 and absf(at.x-Shore.MOOR.x)<3.2:return false
	return true

func _level(p:Vector2i) -> float:
	if p in heights:return heights[p]
	var at:=location(p)
	var y:=-99.
	if Shore.OUTLINE.has_point(at) and clear_of_objects(at,shore.shape):
		var margin:=shore.distance_at(at.x,at.y)
		if margin>=.336:
			y=shore.altitude(at.x,at.y,margin)
			distance[p]=margin
	heights[p]=y
	return y

func _build() -> void:
	var queue:Array[Vector2i]=[Vector2i.ZERO]
	parent={Vector2i.ZERO:Vector2i.ZERO}
	steps={Vector2i.ZERO:0}
	var cursor:=0
	while cursor<queue.size():
		var p:=queue[cursor]
		var surface:=_level(p)
		cursor+=1
		var from_start:float=steps[p]*STEP
		if from_start>=2.05 and location(p).distance_to(START)>1.751 and distance.get(p,0)>.541:
			available.append(p)
		for d:Vector2i in DIRECTIONS:
			var adj:=p+d
			if adj in steps:continue
			var grade:=absf(_level(adj)-surface)
			if grade>.276:continue
			steps[adj]=int(steps[p])+1
			parent[adj]=p
			queue.append(adj)
			max_slope=maxf(max_slope,grade)
	reachable=queue.size()

func _destination(index:int,other:Array) -> Vector2i:
	var best:=Vector2i.ZERO
	var score:=-INF
	for p:Vector2i in available:
		var dist:=steps[p]*STEP as float
		if dist>17.85:continue
		var at:=location(p)
		var apart:=100.
		for previous in other:apart=minf(apart,at.distance_to(previous))
		if apart<1.96:continue
		var rank:=0.
		match index:
			0:rank=heights[p]*2.35-absf(dist-11.6)*.12+distance[p]*.18
			1:rank=-absf(distance[p]-.624)*2.673-absf(dist-7.23)*.112
			2:rank=-absf(dist-5.122)*.226+distance[p]*.185
		rank+=minf(6.,apart)*.239+.312*sin(p.x*3.32+shore.phase+p.y*2.331+index*2.33)
		if at.distance_to(Shore.CAMP)<2.841:rank-=3.4
		if rank>score:
			score=rank
			best=p
	return best

func generate(data:Dictionary) -> Dictionary:
	shore=Shore.new().init(data)
	heights.clear()
	distance.clear()
	available.clear()
	max_slope=.0
	_build()
	var rng:=RandomNumberGenerator.new()
	rng.seed=int(data.seed)*8209+92
	var others:=[]
	var nodes:=[]
	var tide:bool=data.get("seasonal",false)
	for i in 3:
		var pick:=_destination(i,others)
		if pick==Vector2i.ZERO:continue
		var destination:=location(pick)
		others.append(destination)
		var path:=[]
		var cell:=pick
		while cell!=Vector2i.ZERO:
			path.push_front([cell.x,cell.y])
			cell=parent[cell]
		path.push_front([0,0])
		var names:=[RIDGES[shore.shape],"潮线上的木箱","向阳石径"]
		var goods:=[["wood","stone","water","wood","wood","quartz"][shore.shape],
			"seaglass" if tide else RESOURCES[rng.randi_range(0,RESOURCES.size()-1)],"humus" if data.distance==0 else "iron"]
		if tide:goods[2]="seaglass"
		var item:String=goods[i]
		var n:=rng.randi_range(2,4)+int(data.distance)
		if item in ["quartz","seaglass"]:n=1+rng.randi_range(0,1)
		var time:=15+5*ceili((path.size()-1)*STEP*.811)
		var seconds:=maxi(25,time+int(i==0)*15)
		var text:String=[CLUES[shore.shape],"箱盖内侧留着一道干燥的线。上一次涨潮，水只到这里。","石头背后有一条能避风的小路。已经把路线添上海图。"][i]
		if tide and i==2:
			names[i]="海玻璃滩"
			text="带回去的玻璃迎着光才看得见颜色。下一季这片浅滩会沉到水下。"
		nodes.append({"name":names[i],"kind":i,"item":item,"n":n,"minutes":seconds,"text":text,
			"route":path,"last":0,"visits":0,"distance":snappedf((path.size()-1)*STEP,.1)})
	return {"version":REVISION,"nodes":nodes,"reachable":reachable,"sequence":shore.signature()}

static func points(node:Dictionary) -> PackedVector2Array:
	var list:=PackedVector2Array()
	for v in node.route:list.append(location(Vector2i(v[0],v[1])))
	return list

static func traces(data:Dictionary) -> Array:
	var list:=[]
	for node in data.get("survey",{}).get("nodes",[]):
		list.append(points(node))
	return list
