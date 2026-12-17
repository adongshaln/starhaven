extends "res://tests/test_campaign.gd"

const Farm=preload("res://scripts/settlement/Cropland.gd")
const Rails=preload("res://scripts/settlement/view/FarmRails.gd")
const Water=preload("res://scripts/settlement/WaterGrid.gd")
const Finder=preload("res://scripts/settlement/FarmSurvey.gd")

func field(turn:int) -> Dictionary:
	var draft:=Farm.draft(B.NORTH,Farm.north_origin(0,turn),4,4,turn)
	draft.method=Farm.MIXED
	return draft

func north():
	start()
	unlock()
	good(t.renovate({},t.farm.members("n0")))

func repave(point:Vector2i):
	return t.decorate(B.make("tile",B.NORTH,point))

func strip(turn:int):
	north()
	var draft:=field(turn)
	var plan:=Farm.split(draft)
	var expected:={}
	var feature:={}
	for i in [0,1,4,5,14]:
		var box:=B.bounds(plan[i])
		# One corner is sufficient. Two paving tiles on the same bed still
		# consume just one bag, regardless of orientation.
		for p:Vector2i in [box.position,box.end-Vector2i.ONE]:
			var laid:Dictionary=repave(p)
			good(laid)
			if laid.ok:feature[p]=laid.target
		expected[box.get_center()]=true
	var plain:=draft.duplicate()
	plain.erase("method")
	var check_tile:=t.preview("",plain)
	check(not check_tile.ok and check_tile.frame_issue==5,"strict site identifies 5 beds")
	var wrong:=draft.duplicate()
	wrong.method="unknown"
	bad(t.decorate(wrong),"reject arbitrary methods")
	t.items.loam=29
	t.items.wood=3
	draft.price={}
	draft.frames=0
	var before:=t.save()
	var bid:=t.preview("",draft)
	check(not bid.ok and bid.survey_ok and bid.price=={"loam":30,"wood":3} and bid.frames==5 and bid.native==11,"mixed bill")
	bad(t.decorate(draft),"one missing handful")
	check(before==t.save(),"no partial planting on loam shortage")
	t.items.wood=2
	t.items.loam=30
	before=t.save()
	bad(t.decorate(draft),"fence shortage")
	check(t.save()==before,"no partial planting on wood shortage")
	t.items.wood=3
	var q:=t.preview("",draft)
	good(q)
	check(q.price==Farm.cost(draft,t.layout) and q.pattern.length()==16,"estimate uses actual ground")
	var spread:=Water.trial_sprayers(t.layout,q)
	check(spread.blocked>0 and spread.covered.size()<16,"frame occupies a prospective irrigation takeoff")
	var planted:=t.decorate(draft)
	good(planted,"build all")
	if not planted.ok:return
	check(t.items.loam==0 and t.items.wood==0 and planted.frames==5 and planted.native==11,"charged once")
	var natural:={}
	var framed:=[]
	for id in planted.targets:
		var site:Dictionary=t.layout.pieces[id]
		var under:=B.bounds(site).get_center()
		check(site.get("earth",false)==(not expected.has(under)),"matches selected material "+str(under))
		if site.get("earth",false):natural[id]=site
		else:framed.append(id)
		check(not site.has("method") and t.farm.plots[id].group=="n0","ordinary persisted bed")
	var rails:=Rails.poses(natural,t.layout)
	check(rails.size()==Rails.town_rails(t,B.NORTH).size() and rails.size()>0,"only native perimeter")
	save_load()
	check(t.farm.members("n0").size()==16 and t.items.loam==0 and t.items.wood==0,"save round trip")
	for id in framed:good(t.remove(id,true))
	for p in feature:check(feature[p]==t.layout.item_at(B.NORTH,p),"original pavement stays")
	check(Rails.town_rails(t,B.NORTH).size()==rails.size(),"removing framed beds leaves fence intact")

func ground_change():
	north()
	var draft:=field(0)
	t.items.wood=4
	t.items.loam=0
	var quote:=t.preview("",draft)
	good(quote)
	check(quote.price=={"wood":4} and quote.frames==0,"all earth")
	var tile:Dictionary=repave(B.bounds(draft).get_center())
	good(tile)
	bad(t.decorate(draft),"new ground after preview rechecked")
	t.items.loam=6
	var fresh:=t.preview("",draft)
	check(quote.pattern!=fresh.pattern and fresh.price.loam==6,"changed ticket")
	draft.method=Farm.FRAMES
	var frames:=t.preview("",draft)
	check(frames.survey_ok and not frames.ok and frames.price=={"loam":96},"all 16 frames charged")
	t.items.loam=96
	good(t.decorate(draft))
	check(t.items.wood==4 and t.items.loam==0 and Rails.town_rails(t,B.NORTH).is_empty(),"all frames no fence")
	save_load()
	check(t.farm.members("n0").size()==16,"bulk frames survive")

func hazards():
	start()
	boost()
	var box:=Farm.draft("home",Vector2i(18,-6),1,1)
	for method:String in [Farm.MIXED,Farm.FRAMES]:
		box.method=method
		bad(t.decorate(box),"no filling a river")
		var altar:=box.duplicate()
		altar.x=-3
		bad(t.decorate(altar),"never replace altar")
	north()
	var draft:=field(0)
	t.farm.sprinklers.append(Water.unit("n0","spray4",Vector2i.ZERO,false,1))
	good(t.preview("",draft),"natural at takeoff")
	draft.method=Farm.FRAMES
	bad(t.decorate(draft),"raised bed would cover a takeoff")
	start()
	boost()
	var east:=Farm.draft("home",Vector2i(30,-11),1,1)
	east.method=Farm.MIXED
	var rock:=t.preview("",east)
	good(rock,"all rock")
	check(rock.price=={"loam":6},"rock requires frame")
	var more:=Finder.new().find(t,east)
	check(not more.is_empty() and more.get("method","")==Farm.MIXED,"search keeps material method")

func sources():
	north()
	var draft:=field(0)
	var positions:=Farm.split(draft)
	for i in [0,1,2,3,4]:
		good(repave(B.bounds(positions[i]).position))
	# The sixteen original earthen plots in storage have never been filled.
	check(Farm.stored_frames(t).is_empty(),"earth cannot be reused as raised frames")
	var frames:=[]
	for i in [0,1]:
		var frame:=t.decorate(positions[i])
		good(frame)
		if frame.ok:frames.append(frame.target)
	good(t.renovate({},frames))
	check(Farm.stored_frames(t).size()==2 and t.stored_fields.has(frames[0]),"eligible stock")
	t.items.wood=3
	t.items.loam=11
	t.points=23
	var base:=t.save()
	var q:=t.preview("",draft)
	check(q.price=={"wood":3,"loam":30} and q.supply.used.is_empty() and not q.ok,"no defaults")
	draft.reuse=true
	q=t.preview("",draft)
	check(q.supply.need==18 and q.price=={"wood":3,"loam":18},"only deduct actual inventory")
	draft.order_fill=true
	q=t.preview("",draft)
	check(q.supply.packs==2 and q.price=={"wood":3,"cost":24,"loam":6},"partial bag retained")
	bad(t.decorate(draft),"not enough town points")
	check(t.save()==base,"insufficient funds retain all stored items and soil")
	t.points=25
	var occupied:=t.decorate(B.make("fence","north",B.bounds(positions.back()).position))
	good(occupied)
	t.points=25
	base=t.save()
	bad(t.decorate(draft),"cannot buy on a failed site")
	check(base==t.save(),"failed site spends nothing")
	good(t.remove(occupied.target,false))
	t.points=25
	var prior:int=t.ledger.spent
	var result:=t.decorate(draft)
	good(result)
	if not result.ok:return
	check(t.points==1 and t.ledger.spent==prior+24 and t.items.loam==5 and t.items.wood==0,"one joint invoice")
	for id:String in frames:
		check(id in result.targets and id in t.layout.pieces and id not in t.stored_fields and id not in t.layout.stored,"unique restored id "+id)
		check(not t.layout.pieces[id].has("earth") and not t.layout.pieces[id].has("order_fill"),"no placement preferences on save")
	check(t.farm.members("n0").size()==16 and Farm.stored_frames(t).is_empty(),"register all at once")
	save_load()
	check(t.points==1 and t.items.loam==5 and t.farm.members("n0").size()==16,"single charge survives save")
	good(t.renovate({},frames))
	var row:=Farm.draft("north",Vector2i(draft.x,draft.y),2,1)
	row.method=Farm.FRAMES
	row.reuse=true
	row.order_fill=true
	q=t.preview("",row)
	check(q.ok and q.price.is_empty() and q.supply.used.size()==2,"restore both for free")
	good(t.decorate(row))
	check(t.items.loam==5 and t.points==1 and t.ledger.spent==prior+24,"fully reused, no fill")
	row.reuse="free"
	bad(t.preview("",row),"bad option")

func run():
	SLOT="user://qa_mixed_ground.json"
	for turn in 4:strip(turn)
	sources()
	ground_change()
	hazards()
	if is_instance_valid(sim):sim.free()
	for ext in ["",".previous",".writing"]:
		if FileAccess.file_exists(SLOT+ext):DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT+ext))
	print("PASS" if not errors else "FAIL"," mixed ground ",tests-errors,"/",tests)
	quit(int(errors>0))
