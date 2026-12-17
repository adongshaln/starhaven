extends RefCounted
## The cards group similar objects, but positioning, costs and removal
## always use the original object ID. A whole-stack change has a separate bill.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const F=preload("res://scripts/settlement/Fields.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const Reg=preload("res://scripts/settlement/SiteInventory.gd")
const Stage=preload("res://scripts/settlement/ui/Exhibit.gd")
const Dots=preload("res://scripts/settlement/ui/PageDots.gd")
const SIZE:=8
const ACCENT:=Color("#A34454")
var h
var t:Town
var store:=false
var args:Dictionary
var index:Dictionary
var shelf:Dictionary
var stacks:=[]
var selected:Dictionary
var member:=""
var pos:=0
var page:=0
var section:=0
var nav:Callable
var move:Callable
var locate:Callable
var edit:Callable
var landscape:Callable
const InsetView=preload("res://scripts/settlement/ui/SurveyWindow.gd")
var inset:InsetView
var picture:Stage
var live_sheet:Dictionary={}
var ordered:=[]
var confirm:Button

func setup(host,in_store:bool,options:Dictionary,toolbar:Callable,place:Callable,go:Callable,choose:Callable,outline:Callable) -> void:
	h=host
	t=h.t
	store=in_store
	args=options
	nav=toolbar
	move=place
	locate=go
	edit=choose
	landscape=outline
	inset=null
	shelf=t.layout.stored if store else t.layout.pieces
	index=Reg.catalog(t,store)
	section=clampi(int(args.get("section",1 if args.has("group") else 0)),0,Reg.TYPES.size()-1)
	for i in Reg.TYPES.size():
		if index.counts[section]>0:break
		if index.counts[i]>0:section=i
	stacks=index.sections[section]
	selected={}
	for stack:Dictionary in stacks:
		if args.get("key","")==stack.key or (args.has("group") and stack.group==args.group):
			selected=stack
			break
	if not selected and stacks:selected=stacks.front()
	if selected:
		page=floori(stacks.find(selected)/float(SIZE))
		pos=clampi(int(args.get("pos",0)),0,selected.ids.size()-1)
		member=selected.ids[pos]
		args.key=selected.key
		args.section=section
		args.erase("group")
	if args.get("action","")!="" and selected:
		_check()
		return
	h.panel_page("小镇收纳室" if store else "地块整理","%d 件　·　%d 点　·　泥土 %d"%[shelf.size(),t.points,t.items.loam],973,678)
	nav.call(4 if store else 3)
	if not selected:
		h.inline_item(h.body,"收纳室还是空的","整地时可以框选路面、装饰和空畦。放回旧框不用再填土。","garden_box",U.CUSTARD,116)
		h.footer("地块整理",h.visit_ui.bind("outline",{},false),U.SOFT)
		h.footer("框选收纳",landscape.bind("pack"))
		return
	h.page_keys=key
	var band:=U.row(h.body,7)
	for i in Reg.TYPES.size():
		if index.counts[i]==0:continue
		U.button(band,Reg.TYPES[i]+"  "+str(index.counts[i]),_category.bind(i),ACCENT if section==i else U.SOFT,98,37,14)
	U.spacer(band)
	if _pages()>1:
		U.button(band,"‹  Q",_turn.bind(page-1),U.SOFT,63,36,14).disabled=page==0
		if _pages()<=6:
			var dots:=Dots.new()
			band.add_child(dots)
			dots.setup(_pages(),page)
			dots.chosen.connect(_turn)
		else:U.label(band,"%d / %d"%[page+1,_pages()],15,U.INK,true)
		U.button(band,"E  ›",_turn.bind(page+1),U.SOFT,63,36,14).disabled=page+1>=_pages()
	var body:=U.row(h.body,14)
	var left:=U.col(body,10,true)
	left.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	var grid:=GridContainer.new()
	grid.columns=2 if stacks.size()>1 else 1
	grid.add_theme_constant_override("h_separation",9)
	grid.add_theme_constant_override("v_separation",9)
	left.add_child(grid)
	var subset:=stacks.slice(page*SIZE,(page+1)*SIZE)
	var map_available:bool=selected.ids.size()>1 and selected.zone==h.land.zone
	var single:bool=map_available and args.get("map",false)
	if map_available and subset.size()>4:
		U.button(band,"全部列表" if single else "实景选取",_toggle_map,U.MINT,96,36,14)
	if single:
		subset=[selected]
		grid.columns=1
	for stack:Dictionary in subset:_tile(grid,stack)
	if subset.size()<=4:
		if map_available:
			var banner:=U.row(left,9)
			U.label(banner,"原址预览" if store else "实景选取",15,ACCENT,true)
			var tip:="点击选一件　·　拖动框选原址放回" if store else "点击选一件　·　拖动框选收纳"
			if not store and section==1:tip="点击看田　·　框选只收空畦和待垦地"
			U.label(banner,tip,14,U.MUTED,false,true)
			inset=InsetView.new()
			var free:Array=selected.empty if not store and section==1 else selected.ids
			inset.mount(left,h.land,shelf,selected.ids,member,_map_pick,234 if subset.size()<=2 else 161,store,free,_selected_area)
		else:_hint(left)
	_side(body)
	if store:
		h.footer("地块整理",h.visit_ui.bind("outline",{},false),U.SOFT)
		h.footer("整地模式",edit,U.MINT)
		h.footer("批量铺设",landscape.bind("tile"))
	else:
		h.footer("建造农田",h.visit_ui.bind("farmland",{"group":selected.group} if selected.group!="" else {}),U.SOFT)
		h.footer("选取地块或装饰",edit,U.MINT)
		h.footer("框选收纳",landscape.bind("pack"))

func _tile(parent:Node,stack:Dictionary) -> void:
	var current:bool=stack.key==selected.key
	var id:String=stack.ids[0]
	var title:String=stack.name
	var state:String=stack.area+"　·　%d 件"%stack.ids.size()
	if stack.section==1:state="露地 %d　框 %d　待垦 %d"%[stack.native,stack.raised,stack.closed]
	elif stack.section==0:
		if store:state=stack.area+"　·　收纳中"
		elif id=="altar":state="固定镇心"
		elif id in t.projects:state=stack.area+"　·　施工中"
		elif t.active(id):state=stack.area+"　·　使用中"
		else:state=stack.area+"　·　初始设施"
	var btn:=U.hit(parent,title+"　"+state,_pick.bind(stack.key,0),240,82,19,.034)
	U.grow(btn)
	U.shape(btn,U.CUSTARD if current else U.SOFT,19,U.SUN if current else U.VOID,2 if current else 0)
	var image:TextureRect=h.miniatures.card(stack.icon,65,true)
	btn.add_child(image)
	U.place(image,0.,.5,6,-32,65,65)
	U.place(U.label(btn,title,16,U.INK,true),0.,.5,76,-28,159,27)
	U.place(U.label(btn,state,13,U.CINNAMON if current else U.MUTED),0.,.5,76,2,163,24)
	btn.tooltip_text=title+"　·　"+state

func _hint(parent:Node) -> void:
	var words:="拖动右侧实物可查看细节。左右键换分类，上下键查看同组的另一件物品。"
	if section==1:
		words="收起空畦时会跳过仍在种植、正在作业的田。想腾出种着作物的地方，可以等这一茬收完再退耕。"
	elif section==2:words="每片石板可以单独移动。祭坛始终在原位，周围的铺装可以收起或换位置。"
	elif section==3:words="收起路灯、标牌和栅栏可以留给下次布置，批量铺设时会先取用收纳中的同类物件。"
	if store:words="可以单件选址，也可以把同组物件放回原址。整组放回前会核对地面、通道、占地和费用。"
	var guide:=U.row(U.box(parent,U.MINT,10,8,17),10)
	guide.add_child(h.miniatures.card("ui_lens",51,true))
	U.wrap(guide,words,14,U.INK)

func _side(parent:Node) -> void:
	var piece:Dictionary=shelf[member]
	var frame:=U.box(parent,U.SOFT,14,11,22)
	frame.custom_minimum_size.x=358
	frame.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	var col:=U.col(frame,7)
	var line:=U.row(col,6)
	U.label(line,Reg.label(piece),17,U.INK,true,true)
	if selected.ids.size()>1:
		U.button(line,"‹",_cycle.bind(-1),U.PAPER,38,32,17)
		U.label(line,"%d / %d"%[pos+1,selected.ids.size()],14,U.MUTED,true)
		U.button(line,"›",_cycle.bind(1),U.PAPER,38,32,17)
	picture=Stage.new()
	picture.mount(col,310,125)
	picture.present(Reg.picture(piece))
	var dims:=F.Board.footprint(piece)
	var title:="原址" if store else "位置"
	var address:="%s　%s（%d, %d）　·　%d × %d 格"%[title,selected.area,piece.x,piece.y,dims.x,dims.y]
	U.label(col,address,14,U.MUTED)
	if section==1:
		var plot:Dictionary=t.stored_fields.get(member,{}) if store else t.farm.plots.get(member,{})
		var state:="空畦" if plot.get("crop","")=="" else C.name_of(plot.crop)
		if plot.get("locked",false):state="待开垦"
		if member in t.pending_retire:state+="　·　末收后退耕"
		U.label(col,"%s　·　第 %d 畦　%s"%[F.region_name(selected.group),int(plot.get("index",0))+1,state],14,U.TIDE,true)
	if store:_stored(col,piece)
	else:_live(col,piece)

func _stored(col:Control,piece:Dictionary) -> void:
	var cost:=t.fee(member,piece)
	var note:="选址免费。放回前还会检查原址有没有被占用。"
	if cost>0:note="放回需 %d 点搬迁费。建设值仍然保留。"%cost
	elif piece.get("earth",false):note="放回天然泥地免费，换到铺装上需要 %d 份泥土。"%C.FRAME_LOAM
	elif piece.kind=="soil":note="已经填过土，放回无需再次支付泥土。"
	U.wrap(col,note,14)
	var row:=U.row(col,7)
	U.grow(U.button(row,"拆除",h.visit_ui.bind("remove",{"id":member,"store":false}),U.PAPER,0,38))
	U.grow(U.button(row,"选址放回",move.bind("move",member,piece),ACCENT,0,38))
	U.button(col,"原址放回这一件",_ask.bind("single"),U.MINT,0,38)
	if selected.ids.size()>1:U.button(col,"整组放回原址　·　%d 件"%selected.ids.size(),_ask.bind("all"),U.CUSTARD,0,38)

func _live(col:Control,piece:Dictionary) -> void:
	var why:=t.removal_issue(member)
	if member=="altar":
		U.wrap(col,"祭坛固定在镇心。周围的田地和石板可以自由整理。",14)
		var row:=U.row(col,7)
		U.grow(U.button(row,"定位",locate.bind(member),U.MINT,0,38))
		U.grow(U.button(row,"去献祭",h.visit_ui.bind("altar"),ACCENT,0,38))
		return
	if why!="":U.wrap(col,why,14,U.CINNAMON)
	elif section==0:
		var fee:=ceili(float(t.investments.get(member,{}).get("cost",0))*.1)
		U.wrap(col,"搬迁费 %d 点。原地转向免费。"%fee if fee else "原地转向和另选位置都免费。",14)
	var row:=U.row(col,6)
	U.grow(U.button(row,"定位",locate.bind(member),U.PAPER,0,38))
	U.grow(U.button(row,"管理",h.visit_ui.bind("property",{"id":member}),U.PAPER,0,38))
	U.grow(U.button(row,"搬迁",move.bind("move",member,piece),ACCENT,0,38)).disabled=why!=""
	var direct:=U.row(col,7)
	U.grow(U.button(direct,"拆除",h.visit_ui.bind("remove",{"id":member,"store":false}),U.BLUSH,0,36))
	U.grow(U.button(direct,"收纳这一件",h.visit_ui.bind("remove",{"id":member,"store":true}),U.MINT,0,36))
	if section==1 and member!="loan":
		U.button(col,"收起空畦和待垦地　·　%d 畦"%selected.empty.size(),_ask.bind("empty"),U.PAPER,0,36,14).disabled=selected.empty.is_empty()
		var plan:=U.row(col,6)
		if selected.growing:
			U.grow(U.button(plan,"预约退耕 %d 畦"%selected.growing.size(),_ask.bind("retire"),U.CUSTARD,0,36,14))
		if selected.ordered:
			U.grow(U.button(plan,"撤销预约 %d 畦"%selected.ordered.size(),_ask.bind("undo"),U.PAPER,0,36,14))
	elif section in [2,3] and selected.ids.size()>1:
		U.button(col,"整组收纳　·　%d 件"%selected.ids.size(),_ask.bind("all"),U.CUSTARD,0,38)

func _toggle_map() -> void:
	args.map=not args.get("map",false)
	h.redraw(false)

func _selected_area(ids:Array) -> void:
	if ids.is_empty():
		h.toast("没有选中可整理的同组物件。")
		return
	h.visit_ui("stored" if store else "outline",{"key":selected.key,"pos":pos,"section":section,"action":"range","objects":ids})

func _ask(action:String) -> void:
	h.visit_ui("stored" if store else "outline",{"key":selected.key,"pos":pos,"section":section,"action":action})

func _check() -> void:
	var action:String=args.action
	ordered.clear()
	var retire:=action in ["retire","undo"]
	var title:="放回原址" if store else "确认收纳"
	match action:
		"range":
			ordered=args.get("objects",[]).duplicate()
			for id in ordered:
				if not id in selected.ids:ordered=[];break
		"empty":ordered=selected.empty.duplicate()
		"single":ordered=[member]
		"retire":ordered=selected.growing.duplicate();title="预约末收后退耕"
		"undo":ordered=selected.ordered.duplicate();title="撤销退耕预约"
		_:ordered=selected.ids.duplicate()
	h.panel_page(title,selected.name,692,419)
	if ordered.is_empty():
		h.paragraph("这组物件的位置发生了变化。")
		h.footer("返回",h.back)
		return
	if retire:
		h.inline_item(h.body,selected.name+"　·　%d 畦"%ordered.size(),"本茬作物照常生长。收完后将收起选中的田畦，地表和肥力留在原处。" if action=="retire" else "这些田收完后留在原处，可以继续播种。","ui_sickle",U.CUSTARD,81)
		var slots:=PackedStringArray()
		for id in ordered:slots.append(str(int(t.farm.plots[id].index)+1))
		h.paragraph("畦号　"+"、".join(slots))
		h.footer("再想想",h.back,U.SOFT)
		h.footer("确认预约" if action=="retire" else "确认撤销",_retire)
		return
	live_sheet=Reg.plan(t,ordered,store)
	var note:="所有物件一起检查。原址被占用时，可返回收纳室单独选址。" if store else "收纳后可在收纳室选址放回。原有位置和建造记录会保留。"
	if action=="empty" or (section==1 and not store):note="只收起空闲的田畦和待垦地。已种的作物、作业中的田和其他田区都会保留。"
	h.inline_item(h.body,"%d 件　·　占地 %.1f 平方米"%[ordered.size(),live_sheet.get("meters",0.)],note,selected.icon,U.MINT,85)
	if live_sheet.has("charge"):
		var words:="费用 %d 点　·　泥土 %d 份"%[live_sheet.charge,live_sheet.loam]
		if live_sheet.charge==0 and live_sheet.loam==0:words="不消耗点数和泥土。"
		h.paragraph(words,U.TIDE)
	if not live_sheet.ok:
		var problem:String=live_sheet.message
		if live_sheet.has("at"):problem+="　位置（%d, %d）"%[live_sheet.at.x,live_sheet.at.y]
		h.paragraph(problem,U.DANGER)
	h.footer("返回",h.back,U.SOFT)
	confirm=h.footer("确认原址放回" if store else "确认收纳",_submit)
	confirm.disabled=not live_sheet.ok

func _retire() -> void:
	var undo:bool=args.action=="undo"
	for id in ordered:
		if id not in t.farm.plots or t.farm.plots[id].crop=="" or (id in t.pending_retire)!=undo:
			h.toast("田况已变化，请重新确认。")
			h.back()
			return
	for id in ordered:t.retire(id)
	h._save_now()
	h.back()
	h.toast(("已撤销 %d 畦的预约" if undo else "已预约 %d 畦末收后退耕")%ordered.size())

func _submit() -> void:
	var result:=Reg.restore_or_store(t,ordered,store,live_sheet)
	if not h.handle(result):
		if result.get("changed",false):h.redraw(false)
		return
	h.land.update_layout()
	h._save_now()
	h.back()

func _pages() -> int:
	return maxi(1,ceili(stacks.size()/float(SIZE)))

func _category(next:int) -> void:
	if next<0 or next>=Reg.TYPES.size() or index.counts[next]==0:return
	h.visit_ui("stored" if store else "outline",{"section":next},false)

func _map_pick(id:String) -> void:
	if id in selected.ids:_pick(selected.key,selected.ids.find(id))

func _pick(which:String,at:int) -> void:
	if which not in index.items:return
	h.visit_ui("stored" if store else "outline",{"section":section,"key":which,"pos":at,"map":args.get("map",false)},false)

func _cycle(by:int) -> void:
	if selected.ids.size()>1:_pick(selected.key,posmod(pos+by,selected.ids.size()))

func _turn(next:int) -> void:
	if next>=0 and next<_pages() and next!=page:_pick(stacks[next*SIZE].key,0)

func key(code:int) -> bool:
	if is_instance_valid(inset) and inset.picking:
		if code==KEY_ESCAPE:inset.abort()
		return true
	match code:
		KEY_LEFT,KEY_RIGHT:
			var by:=1 if code==KEY_RIGHT else -1
			for i in range(1,Reg.TYPES.size()):
				var next:=posmod(section+i*by,Reg.TYPES.size())
				if index.counts[next]>0:_category(next);break
		KEY_Q,KEY_PAGEUP:_turn(page-1)
		KEY_E,KEY_PAGEDOWN:_turn(page+1)
		KEY_UP:_cycle(-1)
		KEY_DOWN:_cycle(1)
		_:return false
	return true
