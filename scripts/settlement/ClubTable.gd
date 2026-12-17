extends RefCounted
## One deterministic tabletop per activity and game day. It has no access to
## the town's clock, wallets or random stream. Abandoning a round is harmless.
const SIZE:=3
const GRID:=[Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT]
const KEEPSAKES:=["parcel_pumpkin","parcel_wheat","parcel_corn","parcel_spinach","sample_cherry","sample_mandarin","parcel_carrot","sample_apple"]
const NOTE_NAMES:=["低音","中音","高音","和音"]
const NOTES:=["echo_do","echo_mi","echo_sol","echo_la"]
const BARS:=4
var rng:=RandomNumberGenerator.new()
var activity:=""
var slots:Array=[]
var solution:Array=[]
var open:=[]
var matched:=[]
var target:=[]
var running:=[]
var verses:=[]
var moves:=0
var budget:=0
var mistakes:=0
var helpers:=0
var verse:=0
var step:=0
var done:=false
var columns:=3

func _mix(items:Array) -> Array:
	for n in range(items.size()-1,0,-1):
		var j:=rng.randi_range(0,n)
		var tmp=items[n]
		items[n]=items[j]
		items[j]=tmp
	return items

func begin(kind:String,world_seed:int,date:int) -> void:
	activity=kind
	rng.seed=world_seed*4099+date*101+kind.hash()
	slots.clear()
	solution.clear()
	open.clear()
	matched.clear()
	target.clear()
	running.clear()
	verses.clear()
	moves=0
	mistakes=0
	helpers=0
	budget=0
	done=false
	verse=0
	step=0
	columns=4 if kind in ["pages","music"] else 3
	match kind:
		"pages":
			var deck:=_mix(KEEPSAKES.duplicate()).slice(0,4)
			slots=_mix(deck+deck)
			budget=6
		"blooms":
			target=_mix([0,1,2])
			for color in target:
				for i in 3:solution.append(color)
			for attempt in 24:
				slots=_mix(solution.duplicate())
				if distance()>=3:break
			if distance()<3:slots=solution.slice(3)+solution.slice(0,3)
			budget=distance()+1
		"signal":_canal()
		"music":
			slots=[0,1,2,3]
			for i in BARS:
				var notes:=[]
				for n in i+2:
					var key:=rng.randi_range(0,3)
					if n==1 and key==notes[0]:key=(key+1)%4
					notes.append(key)
				verses.append(notes)
			budget=1

static func turn(mask:int) -> int:
	return ((mask<<1)|(mask>>3))&15

static func turns(mask:int,goal:int) -> int:
	for i in 4:
		if mask==goal:return i
		mask=turn(mask)
	return 0

static func adjacent(at:int,side:int) -> int:
	var p:Vector2i=Vector2i(at%3,floori(at/3.))+GRID[side]
	return p.x+p.y*3 if Rect2i(0,0,3,3).has_point(p) else -1

func _canal() -> void:
	# Grow a spanning tree from the well. Scramble by valid quarter turns.
	solution.resize(9)
	solution.fill(0)
	var joined:=[4]
	var edges:=[]
	var start:=4
	while joined.size()<9:
		for side in 4:
			var next:=adjacent(start,side)
			if next>=0 and next not in joined:edges.append([start,next,side])
		var edge:Array=edges.pop_at(rng.randi_range(0,edges.size()-1))
		while edge[1] in joined:edge=edges.pop_at(rng.randi_range(0,edges.size()-1))
		solution[edge[0]]|=1<<edge[2]
		solution[edge[1]]|=1<<((edge[2]+2)%4)
		start=edge[1]
		joined.append(start)
	for attempt in 24:
		slots=solution.duplicate()
		budget=0
		for i in slots.size():
			for j in rng.randi_range(0,3):slots[i]=turn(slots[i])
			budget+=turns(slots[i],solution[i])
		flood()
		if budget>=6 and running.size()<7:break
	if running.size()>=7 or budget<6:
		budget=0
		for i in slots.size():
			slots[i]=turn(solution[i])
			budget+=turns(slots[i],solution[i])
		flood()
	budget+=3

func flood() -> void:
	running=[4]
	var next:=0
	while next<running.size():
		var index:int=running[next]
		next+=1
		for side in 4:
			if not (int(slots[index])&(1<<side)):continue
			var sibling:=adjacent(index,side)
			if sibling<0 or sibling in running:continue
			if int(slots[sibling])&(1<<((side+2)%4)):running.append(sibling)
	# The pieces have exactly 16 ends. A connected 9-node board must use
	# all of them as reciprocal pairs, including those near the rim.

func distance() -> int:
	var missing:=0
	var direct:=0
	var pairs:=[0,0,0,0,0,0,0,0,0]
	for i in slots.size():
		if slots[i]!=solution[i]:
			missing+=1
			pairs[slots[i]*3+solution[i]]+=1
	for c in 3:
		for other in c:direct+=mini(pairs[c*3+other],pairs[other*3+c])
	return direct+2*floori((missing-direct*2)/3.)

func hint() -> Array:
	if done:return []
	match activity:
		"signal":
			for i in slots.size():
				if slots[i]!=solution[i]:return [i]
		"blooms":
			for i in slots.size():
				if slots[i]==solution[i]:continue
				var fallback:=[]
				for j in slots.size():
					if slots[j]!=solution[i] or solution[j]==slots[j]:continue
					if solution[j]==slots[i]:return [i,j]
					fallback=[i,j]
				return fallback
		"pages":
			if open.size()==1:
				for i in slots.size():
					if i not in open and slots[i]==slots[open[0]]:return [i]
			else:
				for i in slots.size():
					if i not in matched:return [i,slots.rfind(slots[i])]
		"music":return [verses[verse][step]]
	return []

func press(i:int) -> String:
	if done or i<0 or i>=slots.size():return ""
	var result:=""
	match activity:
		"pages":
			if i in matched:return ""
			if open.size()==2:open.clear()
			if i in open:return ""
			open.append(i)
			if open.size()==1:return "pick"
			moves+=1
			if slots[open[0]]==slots[i]:
				matched.append_array(open)
				open.clear()
				done=matched.size()==slots.size()
				result="match"
			else:
				mistakes+=1
				result="miss"
		"blooms":
			if open.is_empty():
				open=[i]
				return "pick"
			var old:int=open[0]
			open.clear()
			if i==old or slots[i]==slots[old]:return "cancel"
			var prior:int=slots[old]
			slots[old]=slots[i]
			slots[i]=prior
			moves+=1
			done=slots==solution
			result="swap"
		"signal":
			if slots[i]==15:return ""
			slots[i]=turn(slots[i])
			moves+=1
			flood()
			done=running.size()==9
			result="turn"
		"music":
			moves+=1
			if verses[verse][step]!=i:
				step=0
				mistakes+=1
				return "again"
			step+=1
			if step<verses[verse].size():return "note"
			verse+=1
			step=0
			done=verse>=verses.size()
			result="verse"
	return "finish" if done else result

func rating() -> int:
	if not done:return 0
	return 3 if helpers==0 and (mistakes<=budget if activity=="music" else moves<=budget) else 2

func score_text() -> String:
	match activity:
		"pages":return "翻了 %d 对，集齐四组收藏"%moves
		"blooms":return "交换 %d 次，三排花都摆好"%moves
		"signal":return "转动 %d 次，水流过九格田"%moves
		"music":return "完成四段合奏，重来 %d 次"%mistakes
	return ""
