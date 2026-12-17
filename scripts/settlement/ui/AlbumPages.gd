extends RefCounted
const C=preload("res://scripts/settlement/Charter.gd")
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const Album=preload("res://scripts/settlement/Album.gd")
const PAGE:=6
var h
var list:Array
var world:bool

func render(host,args:Dictionary) -> void:
	h=host
	world=args.get("world",false)
	list=Album.contents(h.t.sea.world_seed if world else -1)
	if args.has("stem"):
		for i in list.size():
			if list[i].stem==args.stem:
				single(i)
				return
	var pages:=maxi(ceili(list.size()/float(PAGE)),1)
	var page:=clampi(int(args.get("page",0)),0,pages-1)
	h.panel_page("河湾相册","%d 张　·　本机照片"%list.size(),927,697)
	h.tab("所有小镇",h.visit_ui.bind("album",{"world":false},false),not world)
	h.tab("同一片群岛",h.visit_ui.bind("album",{"world":true},false),world)
	if not list.is_empty():
		var grid:=GridContainer.new()
		grid.columns=3
		grid.add_theme_constant_override("h_separation",10)
		grid.add_theme_constant_override("v_separation",11)
		h.body.add_child(grid)
		for i in range(page*PAGE,mini((page+1)*PAGE,list.size())):
			var entry:Dictionary=list[i]
			var card:=U.col(U.box(grid,U.SOFT,8,8,11),4)
			var open:=U.button(card,"",h.visit_ui.bind("album",{"stem":entry.stem,"world":world}),U.DARK,263,147)
			open.tooltip_text=entry.town+"　"+entry.date
			_picture(open,entry.stem,true)
			var row:=U.row(card,6)
			U.label(row,entry.title,14,U.IRIS,true,true).clip_text=true
			U.label(row,entry.town.left(6),13,U.MUTED)
		if pages>1:
			var navigation:=U.row(h.body)
			U.button(navigation,"上一页",_page.bind(page-1),U.SOFT,93,34,14).disabled=page==0
			U.label(navigation,"%d  /  %d"%[page+1,pages],14,U.MUTED,true,true).horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			U.button(navigation,"下一页",_page.bind(page+1),U.SOFT,93,34,14).disabled=page+1==pages
	else:
		h.inline_item(h.body,"还没有留下照片","在河湾或北原按 P 取景。持证同学完成第一班机耕、两位同学成为正式搭档后，也可以在实习簿里拍照。","duty_book",U.MINT,92)
	h.footer("照片目录",_open,U.SOFT)
	h.footer("实作留影",h.visit_ui.bind("practicum",{"tab":2}),U.MINT)
	h.footer("就地取景",h.take_portrait.bind("town","")).disabled=h.land.zone not in ["home","north","island","glass","mine","fairground"]

func _page(i:int) -> void:
	h.visit_ui("album",{"page":i,"world":world},false)

func _open() -> void:
	if not Album.open_folder():h.toast("无法打开本地照片目录。")

func _picture(container:Control,stem:String,small:bool) -> void:
	var frame:=TextureRect.new()
	frame.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	frame.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED if small else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame.mouse_filter=Control.MOUSE_FILTER_IGNORE
	container.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.texture=Album.texture(stem,small)
	if frame.texture==null:U.label(container,"文件不可用",15,U.SUN)

func single(i:int) -> void:
	var entry:Dictionary=list[i]
	h.panel_page(entry.title,"%d  /  %d"%[i+1,list.size()],1024,712)
	var area:=ColorRect.new()
	area.color=U.DARK
	area.custom_minimum_size.y=clampf(h.root.size.y-311.,260.,469.)
	h.body.add_child(area)
	_picture(area,entry.stem,false)
	U.label(h.body,entry.town+"    /    "+entry.date,16,U.IRIS,true).horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	h.footer("上一张",_single.bind(i-1),U.SOFT).disabled=i<=0
	h.footer("照片目录",_open,U.SOFT)
	h.footer("下一张",_single.bind(i+1),U.MINT).disabled=i+1>=list.size()

func _single(i:int) -> void:
	h.visit_ui("album",{"stem":list[i].stem,"world":world},false)
