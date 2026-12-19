extends RefCounted

## A quote is a view of the real inventory. Moving the rail updates labels only;
## the confirmed transaction still goes through Town.offer or Town.reserve.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const Rail=preload("res://scripts/settlement/ui/AmountRail.gd")
var h
var t:Town
var item:String
var booking:=false
var high:=false
var amount:=0
var stock:=0
var max_n:=0
var min_n:=1
var required:=0
var rail:Rail
var count:Label
var message:Label
var price:Label
var remaining:Label
var warning:Label
var keep:Button
var accept:Button
var order:Button
var steps:Dictionary
var choice:Dictionary
var go:Callable

func open(host,args:Dictionary,sell:Callable,reserve:Callable) -> void:
	h=host
	t=h.t
	item=args.get("crop","")
	if item not in t.farm.storage:
		h.back()
		return
	booking=args.get("reserve",false)
	go=reserve if booking else sell
	choice=args
	high=args.get("high",false)
	stock=t.farm.quantity(item)
	max_n=stock if booking else t.farm.available(item)
	min_n=0 if booking or max_n==0 else 1
	required=maxi(2,t.supper_after_sale(item,0).needed)
	amount=clampi(args.get("n",t.farm.reserves[item] if booking else max_n),min_n,max_n)
	var title:=("预留" if booking else "献上")+C.name_of(item)
	h.panel_page(title,"仓内 %d 份　·　已预留 %d 份"%[stock,t.farm.reserves[item]],684,538)
	var row:=U.row(h.body,18)
	row.add_child(h.miniatures.card(C.packaged(item),111,true))
	var info:=U.col(row,3,true)
	info.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var summary:=U.row(info,7)
	U.label(summary,C.name_of(item),21,U.INK,true)
	if item==t.farm.preferred and not booking:U.tag(summary,"正常价偏好  +25%",U.SUN,U.CINNAMON)
	if t.farm.bonus_today and not booking:U.tag(summary,"幸福  +10%",U.MINT,U.TIDE)
	count=U.label(info,"",26,U.TIDE,true)
	count.add_theme_font_override("font",U.title_font())
	var quota:=maxi(0,12-int(t.farm.sold.get(item,0)))
	if booking:
		U.wrap(info,"预留的收成会留给食堂和委托。献祭和普通加工会跳过这部分。",15)
	else:
		U.wrap(info,"基础价 %d 点　·　今日还能按正常价献上 %d 份"%[C.produce_price(item),quota],15)
	rail=Rail.new()
	h.body.add_child(rail)
	rail.setup(min_n,max_n,amount)
	rail.changed.connect(_adjust)
	rail.tooltip_text="拖动或用方向键调整数量　·　Home 最少，End 最多"
	var picks:=U.row(h.body,7)
	steps.clear()
	for pair in [["−5",-5],["−1",-1],["+1",1],["+5",5]]:
		var btn:=U.button(picks,pair[0],_increment.bind(pair[1]),U.SOFT,0,42,17)
		U.grow(btn)
		steps[pair[1]]=btn
	U.grow(U.button(picks,"全部",_adjust.bind(max_n),U.MINT,0,42))
	var limit:=mini(max_n,stock-required)
	keep=U.button(picks,"清空" if booking else ("留两份" if required==2 else "留%d份"%required),_adjust.bind(0 if booking else limit),U.SOFT,0,42)
	U.grow(keep)
	keep.visible=booking or item in C.CROPS
	keep.disabled=not booking and limit<1
	if keep.disabled:keep.tooltip_text="库存不够留出 %d 份，可以先返回。"%required
	var receipt:=U.col(U.box(h.body,U.MINT,17,13,21),6)
	var figures:=U.row(receipt,9)
	price=U.label(figures,"",19,U.TIDE,true,true)
	remaining=U.label(figures,"",15,U.INK,true)
	message=U.wrap(receipt,"",15,U.INK)
	if not booking:
		var priority:=U.row(h.body,10)
		order=U.button(priority,"",_quality,U.SOFT,129,39,15)
		U.wrap(priority,"每升一档，按基础价多给 20%。超过正常价额度的部分按批量价。",14)
	warning=U.wrap(h.body,"",15,U.MUTED)
	h.footer("返回" if booking else "先不献祭",h.back,U.SOFT,167)
	accept=h.footer("确认",_submit)
	_adjust(amount)

func _increment(delta:int) -> void:
	_adjust(amount+delta)

func _quality() -> void:
	high=not high
	choice.high=high
	_adjust(amount)

func _adjust(value:int) -> void:
	amount=clampi(value,min_n,max_n)
	choice.n=amount
	rail.set_amount(amount)
	count.text="%d / %d 份"%[amount,max_n]
	for step:int in steps:steps[step].disabled=amount==min_n if step<0 else amount==max_n
	if booking:
		price.text="预留 %d 份"%amount
		remaining.text="可自由使用 %d 份"%(stock-amount)
		message.text="清空预留后，所有库存都可自由使用。" if amount else "不再预留，现有收成可以用于献祭或加工。"
		warning.text="预留不会额外占用仓容。可以随时回来调整数量。"
		accept.text="确认预留　%d 份"%amount
		return
	order.text="先献特优" if high else "先献普通"
	var quote:=t.farm.quote(item,amount,high)
	var after:=t.supper_after_sale(item,amount)
	var payment:=int(quote.get("payment",0))
	price.text="小镇点数　+%d"%payment
	remaining.text="仓内还剩 %d 份"%(stock-amount)
	message.text=quote.message
	if after.risk:warning.text="今晚的普通餐还缺 %d 份同种粮食。请在 22 点前补齐。"%after.missing
	elif after.needed>0:warning.text="晚饭有着落。还可以用 %d 份%s备好普通餐。"%[after.needed,C.name_of(after.crop)]
	else:warning.text="献祭后将有 %d 点。"%(t.points+payment)
	if t.guided and t.book.Week.during_week(t) and not t.flags.has("offered"):
		if t.points+payment<30 and stock==amount:
			warning.text+="  "+t.book.Week.UI.low_offer
		elif after.risk:warning.text+="  "+t.book.Week.UI.save_meal
	warning.add_theme_color_override("font_color",U.DANGER if after.risk else U.TIDE)
	var color:=U.SUN if after.risk else U.TIDE
	if accept.get_meta("offer_color",U.VOID)!=color:
		U.paint(accept,color,16)
		accept.set_meta("offer_color",color)
	accept.text="确认献祭　+%d 点"%payment
	accept.disabled=not quote.ok

func _submit() -> void:
	if booking:go.call(item,amount)
	else:go.call(item,amount,high)
