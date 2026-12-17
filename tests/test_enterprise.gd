extends "res://tests/test_first_year.gd"
## Continue the same productive save into a second year. Purchase all seeds,
## pay for every structure, accrue actual job skills and protect evening meals.
const B=preload("res://scripts/settlement/SiteBoard.gd")
const Press=preload("res://scripts/settlement/FruitHouse.gd")
const Market=preload("res://scripts/settlement/Market.gd")
var garden:Array=[]
var saplings:Array=[]
var wares:=0
var bought:=0
var markets:=0
var market_income:=0
var start_cash:=0
var prepared:={}
var fruit_total:=0
var dripped:=0

func _initialize():
	campaign_file="user://qa_starhaven_enterprise.json"
	super()

func open_orchard():
	for i in 8:
		var crop:String=C.FRUIT.keys()[floori(i/2.)]
		var site:=B.make(C.FRUIT[crop].tree,"north",B.lot_origin(0)+Vector2i(4+5*(i%4),35+floori(i/4.)*6))
		var result:=t.decorate(site)
		if go(result,"pay for "+crop):
			bought+=int(C.FRUIT[crop].cost)
			saplings.append(result.target)
	check(t.points==start_cash-bought and saplings.size()==8,"paid for every tree")

func crew(n:int):
	if n==1:
		assign(0,"smelt_c",0)
		assign(1,"iron",0)
		assign(2,"copper",0)
		go(t.build("compost"))
		assign(3,"construct",0,"compost")
	elif n<=10:
		assign(0,"smelt_i" if n==2 else "smelt_c",0,"","wheat",1)
		if n<=8:assign(1,"copper",0)
	elif n%3==0:assign(1,"wood",0)
	if Market.held_on(t.day):assign(2,"vendor",1)

func small_farm(n:int):
	if n==1:
		var all:=t.farm.plots.keys().filter(func(id):return t.farm.plots[id].ready)
		harvest(all)
		for i in 4:
			plant(["glass"+str(i)],["radish","carrot","spinach","bean"][i])
	else:harvest(garden)
	plant(garden)
	water(garden)
	var greenhouse:=t.farm.members("glass")
	if n<4:
		if t.farm.ready_count("glass"):harvest(greenhouse)
		if n!=3:water(greenhouse)

func trees(n:int):
	for key in saplings:
		var p:Dictionary=t.orchard.trees[key]
		if p.ripe:go(t.orchard.manual(t,key,"harvest"))
		if t.orchard.needs(p,t.day) and not p.wet:go(t.orchard.manual(t,key,"water"))
		if not p.trained and t.orchard.issue(t,key,"prune")=="":go(t.orchard.manual(t,key,"prune"))
		if p.growth>0 and not p.fertile and t.items.humus>0:go(t.orchard.manual(t,key,"manure"))
		# Keep the first copper bar until the workshop is commissioned.
		if not p.drip and t.items.bronze>int(not t.active("fruit_house")) and n>=3:
			go(t.orchard.manual(t,key,"drip"))

func school_fair():
	markets+=1
	var sku:=["wheat","cherry","peach","apple","mandarin"]
	var crop:String=sku[C.season(t.day)+1]
	var tray:=[["wheat",0],["wheat",1],[crop,2],[Press.BATCHES.keys()[C.season(t.day)],0]]
	for index in t.market.capacity(t):
		var prefer:Array=tray[index]
		var options:=[prefer,[crop,1],["wheat",2],["wheat",1],["wheat",0]]
		for opt in options:
			var qty:=mini(8,t.market.count(t,opt[0],opt[1]))
			if qty==0:continue
			go(t.market.consign(t,index,opt[0],qty,opt[1],1))
			break
	check(t.market.stalls.size()>=1,"at least one tray on the wharf")

func projects(n:int):
	if n==7 or n==8:
		var blueprint:="fruit_house" if n==7 else "market_hall"
		if go(t.build(blueprint)):
			for i in [1,2,3]:assign(i,"construct",1,blueprint)
		else:return
	if t.active("fruit_house") and t.items.wood>4:
		for product in Press.BATCHES:
			var info:Dictionary=Press.BATCHES[product]
			if t.farm.available(info.crop)>=6 and t.preserves.line.size()<2:
				go(t.preserves.enqueue(t,product,true))
				wares+=1
	if Market.held_on(t.day):school_fair()
	sell("wheat",25)

func tonight():
	if t.active("fruit_house"):
		for product in Press.BATCHES:
			var dish:String=Press.BATCHES[product].dish
			if dish in prepared or not t.dining.prepare(t,dish,"table").ok:continue
			if go(t.dining.cook(t,dish)):prepared[dish]=true
			return
	if t.required_meals()>t.pots:go(t.cook("wheat"))

func after_spring():
	super()
	if errors:return
	start_cash=t.points
	open_orchard()
	garden=t.farm.members("garden").slice(0,5)
	if errors:return
	for n in range(1,57):
		day=t.day
		crew(n)
		small_farm(n)
		trees(n)
		projects(n)
		check(t.minute<840,"before afternoon bell")
		until(14)
		if Market.held_on(t.day):
			until(16)
			roundtrip()
		until(18)
		if Market.held_on(t.day):
			check(t.ledger.market>0 and t.market.stalls.is_empty(),"active market closes")
			market_income+=int(t.ledger.market)
		tonight()
		fruit_total+=int(t.ledger.fruit)
		dripped+=int(t.ledger.drip)
		check(t.ledger.tree_dry==0 and not t.staff.strike,"watered orchard and sustainable roster")
		if n%5==0:roundtrip()
		night()
		if n%14==0:
			print("CHECK enterprise ",n," harvested ",fruit_total," batches ",wares," sales ",market_income," cash ",t.points)
		if errors>2:break
	check(t.day==113 and t.active("fruit_house") and t.active("market_hall"),"third spring")
	check(prepared.size()==4,"four different fruit recipes")
	check(wares>=10 and dripped>10 and fruit_total>=100,"commercial volumes")
	check(t.market.history.size()==8 and markets==8 and t.market.attended==8,"eight market days using real stock")
	check(t.staff.level(t.staff.roster[2],"商贸")>=2,"practical career progress")
	for key in saplings:check(t.orchard.trees[key].drip>0,"all root valves paid")
	check(t.orchard.records.size()==4 and t.preserves.book.size()==4,"all products recorded")
	roundtrip()
