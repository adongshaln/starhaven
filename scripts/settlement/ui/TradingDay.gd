extends RefCounted
const C=preload("res://scripts/settlement/Charter.gd")
const T=preload("res://scripts/settlement/Town.gd")
const M=preload("res://scripts/settlement/Market.gd")
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const Scene=preload("res://scripts/settlement/view/MarketDock.gd")
var h
var t:T
var market:M
var scene:Scene
var controls:Control
var opening:Dictionary
var index:=-1
var msg:=""
var busy_until:=0
var offers:=[]
var action:Button

func enter(host,slot:=-1) -> void:
	h=host
	t=h.t
	market=t.market
	opening=h.here.duplicate(true)
	h.close()
	h.mode="trading"
	h.overlay.hide()
	h.normal.hide()
	h.notices.hide()
	controls=U.full(h.context)
	scene=Scene.new()
	scene.open(h.land)
	offers=M.demands(t,M.upcoming(t))
	_select(slot if slot<M.capacity(t) else -1,true)

func _select(i:int,snap:=false) -> void:
	if i>=M.capacity(t):return
	index=i
	msg=""
	scene.show_stall(i,snap)
	_draw()

func _draw() -> void:
	U.remove_all(controls)
	action=null
	var top:=U.box(controls,U.DARK,13,9,15,Color(1.,1.,.94,.22),6)
	U.place(top,.5,.0,-455,19,910,62)
	var bar:=U.row(top,8)
	U.button(bar,"‹  返回",cancel,U.TIDE,83,42)
	U.label(bar,"河湾集市"+("　·　开市" if M.open(t) else "　·　备摊"),18,U.CLOUD,true,true)
	U.label(bar,C.clock(t.minute)+"　"+("成交 %d 轮　+%d 点"%[market.success,market.profit] if M.open(t) else C.date(M.upcoming(t))+" 14 时开市"),15,U.SUN,true)
	U.button(bar,"全景",_select.bind(-1),U.TIDE,72)
	U.button(bar,"采购单",_jump.bind("market",{"tab":0}),U.MINT,81)
	U.button(bar,"摆货",_jump.bind("market",{"tab":1}),U.SUN,72)
	U.button(bar,"账单",_jump.bind("market",{"tab":2}),U.TIDE,71)
	if index>=0:_inspect()
	var band:=U.box(controls,U.DARK,14,11,17,Color(1.,1.,.96,.25),5)
	U.place(band,.5,1.,-469,-143,938,119)
	var stack:=U.col(band,7)
	var row:=U.row(stack,8)
	var due:=market.next(t)
	if M.open(t) and due>=0:
		var guest:Dictionary=offers[due]
		var captain:=market.clerk(t)
		var proposal:=market.proposal(t,captain,guest,market.stalls,index)
		var summary:=U.col(row,3,true)
		U.label(summary,"%s　%s　·　首选 %s　·　替代 %s、%s"%[C.clock(guest.hour),guest.title,C.name_of(guest.choices[0]),C.name_of(guest.choices[1]),C.name_of(guest.choices[2])],16,U.CLOUD,true)
		U.label(summary,(C.name_of(captain)+"值摊" if captain!="" else "老师接待")+"　·　"+proposal.message,14,U.SUN)
		U.button(row,"等到 "+C.clock(guest.hour),_wait,U.TIDE,118,41)
		action=U.button(row,"成交  +%d"%proposal.amount if proposal.ok else "暂不匹配",_sell,U.SUN,136,41)
		action.disabled=not proposal.ok
	else:
		var label:="在摊位调价和补货，开市后可接待五轮来客。"
		if M.open(t):label="今天的来客已经到齐。18 时收摊后余货将自动退回。"
		U.label(row,label,16,U.CLOUD,true,true)
		if M.open(t):U.button(row,"18 时收摊",_advance.bind(1080),U.SUN,137,42)
		elif M.held_on(t.day) and t.minute<840.:
			U.button(row,"快进到 14 时",_advance.bind(840),U.SUN,142,42)
		else:U.button(row,"查看日历",_jump.bind("calendar"),U.SUN,112,42)
	var tabs:=U.row(stack,8)
	for i in M.capacity(t):
		var lot:Dictionary=market.stalls.get(str(i),{})
		var label:String="%d　"%(i+1)
		if lot:label+=C.name_of(lot.id)+" ×%d　%02d 点"%[lot.n,M.price(lot.id,lot.grade,lot.tier)]
		else:label+="空摊"
		U.grow(U.button(tabs,label,_select.bind(i),U.SUN if i==index else U.TIDE,127,36,14))
	if msg!="":
		var flash:=U.box(controls,U.DARK,12,7,12,Color(1.,1.,1.,.23))
		U.place(flash,.5,1.,-214,-194,428,42)
		flash.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var hint:=U.label(flash,msg,15,U.SUN,true)
		hint.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER

func _inspect() -> void:
	var info:=U.box(controls,U.PAPER,17,15,18,U.LINE,7)
	U.place(info,1.,.5,-351,-203,324,346)
	var card:=U.col(info,10)
	var heading:=U.row(card,5)
	U.label(heading,"第 %d 摊"%(index+1),19,U.IRIS,true,true)
	U.button(heading,"返回全景",_select.bind(-1),U.SOFT,87,34,14)
	var lot:Dictionary=market.stalls.get(str(index),{})
	if not lot:
		U.wrap(card,"这个摊位还空着。可以从粮仓或林间果坊挑出货物。每个摊位可以放八份同品质的同种货。",16,U.INK)
		U.spacer(card)
		U.button(card,"挑选货物",_load,U.IRIS,0,42)
		return
	var title:=C.name_of(lot.id)+"　×%d"%lot.n
	U.label(card,title,21,U.IRIS,true)
	U.wrap(card,(C.GRADES[lot.grade] if M.food(lot.id) else "果坊成品")+"　·　每份 %d 点"%M.price(lot.id,lot.grade,lot.tier),16,U.INK)
	var tone:=U.row(card,6)
	for i in 3:U.grow(U.button(tone,M.TONES[i],_price.bind(i),U.IRIS if i==lot.tier else U.SOFT,77,36,14))
	U.wrap(card,"平价多卖一份，精选和珍藏单价更高。首选品和特优鲜货更容易谈到好价。",14,U.MUTED)
	U.spacer(card)
	var options:=U.row(card,6)
	U.grow(U.button(options,"收回",_take,U.BLUSH,75,41))
	U.grow(U.button(options,"补货",_load,U.MINT,83,41)).disabled=lot.n>=M.STOCK_MAX
	U.grow(U.button(options,"下一摊",_select.bind((index+1)%M.capacity(t)),U.SOFT,75,41))

func _load() -> void:
	_jump("market_stock",{"slot":index,"dock":true})

func _price(tier:int) -> void:
	var result:=market.change_price(t,index,tier)
	msg=result.message
	if result.ok:
		h._save_now()
		scene.set_inventory()
		h._tone()
	_draw()

func _take() -> void:
	var result:=market.take_back(t,index)
	msg=result.message
	if result.ok:
		h._save_now()
		scene.set_inventory()
	_draw()

func _sell() -> void:
	if Time.get_ticks_msec()<busy_until:return
	var result:=market.serve(t,index)
	if result.ok:_report(result.receipt)
	else:msg=result.message
	_draw()

func _wait() -> void:
	if Time.get_ticks_msec()<busy_until:return
	var i:=market.next(t)
	if i<0:return
	var serial:=market.serial
	t.skip_to(M.BELLS[i])
	if market.serial>serial:_report(market.receipts.back())
	else:scene.refresh_sky()
	_draw()

func _report(receipt:Dictionary) -> void:
	msg=receipt.message
	busy_until=Time.get_ticks_msec()+624
	if receipt.ok:
		h._tone("stamp")
		scene.receive(receipt)
	else:scene.refresh_sky()
	h._save_now()

func _advance(to:int) -> void:
	_end()
	h.advance_to(to)
	if to==1080 and h.mode=="" and not h._deferred_view and not h.reader.visible:
		h.visit_ui("market",{"tab":2})
	elif to==840 and h.mode=="" and t.eligible_teacher()=="" and not h.reader.visible and h._deferred_view=="" and t.book.unread.is_empty():
		h.open_stalls()

func event(e:InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_ESCAPE:
				if index>=0:_select(-1)
				else:cancel()
			KEY_LEFT:_select(posmod(index-1,M.capacity(t)) if index>=0 else M.capacity(t)-1)
			KEY_RIGHT:_select(posmod(index+1,M.capacity(t)))
			KEY_SPACE,KEY_ENTER:
				if is_instance_valid(action) and not action.disabled:_sell()
			KEY_1,KEY_2,KEY_3,KEY_4:_select(e.keycode-KEY_1)
	elif e is InputEventMouseButton and e.pressed:
		if e.button_index==MOUSE_BUTTON_RIGHT:_select(-1)
		if e.button_index==MOUSE_BUTTON_LEFT:
			var hit:=scene.hit(e.position)
			if hit>=0 and hit!=index:_select(hit)

func _end() -> void:
	scene.close()
	h.context.remove_child(controls)
	controls.queue_free()
	h._controller=null
	h.close()
	h._area_buttons()

func _jump(page:String,opts:Dictionary={}) -> void:
	_end()
	h.visit_ui(page,opts)
	if page!="market":h.history.append({"page":"market","args":{"tab":1}})

func cancel() -> void:
	_end()
	if opening:h.visit_ui(opening.page,opening.args)
