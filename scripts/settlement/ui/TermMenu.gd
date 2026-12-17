extends RefCounted
## The diorama uses a fresh LifeSimEngine with a frozen clock. It never
## hands its writable state to Main. Play reads the original template again.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const Terms=preload("res://scripts/settlement/Terms.gd")
const Game=preload("res://scripts/sim/LifeSimEngine.gd")
const View=preload("res://scripts/settlement/view/TownView.gd")
const Room=preload("res://scripts/settlement/view/ClubRoom.gd")
const Market=preload("res://scripts/settlement/view/MarketDock.gd")
const C=Terms.C
var host
var simulation:Game
var world:View
var social:Room
var selection:=[]
var panels:=[]
var names:=[]
var dates:=[]
var dots:Control
var tab_id:Label
var keyline:Label
var secondary:Control
var chosen:=""
var heading:Label
var summary:Label
var instruction:Label
var score:Label
var play:Button
var angle:=.0
var yaw:=.0
var ready:=false
var pending:=""
var delay:=.0
var shade:ColorRect

func enter(welcome) -> void:
	host=welcome
	host.page="terms"
	U.remove_all(host.menu)
	host.cover.dim.hide()
	shade=U.full(host.menu,Color(U.DARK,1.))
	shade.modulate.a=0.
	var wash:=U.soft_edge(host.menu,Color(U.DARK,.71))
	wash.anchor_bottom=0.
	wash.offset_bottom=139
	var top:=U.row(host.menu,14)
	U.place(top,0.,0.,36,24,745,54)
	U.button(top,"返回",host._front,U.PAPER,83,41,16)
	var title:=U.label(top,"四季选章",25,U.PAPER,true)
	title.add_theme_font_override("font",U.title_font())
	U.shade_text(title,4,.68,2)
	var hint:=U.label(top,"六天，六种生活。开始后另存为新镇。",15,U.CLOUD,true)
	U.shade_text(hint,3,.65,1)
	var dots_box:=U.box(host.menu,U.GLASS,8,3,22,Color(U.PAPER,.33))
	U.place(dots_box,1.,0.,-213,29,172,40)
	dots=preload("res://scripts/settlement/ui/PageDots.gd").new()
	dots_box.add_child(dots)
	dots.setup(Terms.LIST.size(),0,true)
	dots.chosen.connect(func(i:int):choose(Terms.LIST.keys()[i]))
	var fade:=U.soft_edge(host.menu,Color("#19244CFD"))
	fade.flip_v=true
	fade.anchor_top=1.
	fade.offset_top=-386
	fade.texture.gradient.offsets=PackedFloat32Array([.0,.56,1.])
	fade.texture.gradient.colors=PackedColorArray([Color(U.DARK,.99),Color(U.DARK,.741),Color(U.DARK,0.)])
	var footer:=U.col(host.menu,17)
	footer.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	U.place(footer,.5,1.,-575,-287,1150,259)
	var header:=U.row(footer,15)
	var words:=U.col(header,4,true)
	var banner:=U.row(words,13)
	tab_id=U.label(banner,"",27,U.SUN,true)
	tab_id.add_theme_font_override("font",U.numbers())
	U.shade_text(tab_id,5,.65,2)
	heading=U.label(banner,"",29,U.PAPER,true)
	heading.add_theme_font_override("font",U.title_font())
	U.shade_text(heading,6,.69,2)
	score=U.label(banner,"",16,U.PAPER,true)
	U.shade_text(score,4,.7,2)
	summary=U.label(words,"",17,U.PAPER,true)
	U.shade_text(summary,4,.72,2)
	instruction=U.label(words,"",16,U.SUN,true)
	U.shade_text(instruction,4,.71,2)
	var go:=U.col(header,7)
	go.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	play=U.button(go,"从这天开始   ›",_start,U.SUN,229,58,20)
	var ctrls:=U.row(go,6)
	ctrls.alignment=BoxContainer.ALIGNMENT_CENTER
	U.keycap(ctrls,"1 – 6")
	U.shade_text(U.label(ctrls,"选章",14,U.PAPER,true),4,.61,1)
	U.keycap(ctrls,"Enter")
	U.shade_text(U.label(ctrls,"开始",14,U.PAPER,true),4,.61,1)
	var list:=U.row(footer,14)
	for i in Terms.LIST.size():
		var id:String=Terms.LIST.keys()[i]
		var card:Dictionary=Terms.LIST[id]
		var when:=C.date(card.time[0])+"   "+C.clock(card.time[1])
		var btn:=U.hit(list,"%02d　%s"%[i+1,card.title],choose.bind(id),167,140,25,.049)
		U.grow(btn)
		var backing:=U.shape(btn,U.GLASS,23)
		panels.append(backing)
		var model:TextureRect=host.miniatures.card(card.asset if id!="shore" else "ui_boat",76,true)
		btn.add_child(model)
		U.middle(model,76,76,0.,-28.)
		var nameplate:=U.centered(btn,card.title,17,U.PAPER)
		U.place(nameplate,.5,1.,-87,-61,174,29)
		names.append(nameplate)
		var time:=U.centered(btn,when,13,U.MINT)
		U.place(time,.5,1.,-87,-33,174,23)
		dates.append(time)
		var number:=U.label(btn,"%02d"%(i+1),15,U.MUTED,true)
		U.place(number,.0,.0,13,9,34,25)
		number.add_theme_font_override("font",U.numbers())
		number.name="Index"
		btn.tooltip_text=card.goal
		selection.append(btn)
	choose("club")
	U.appear(footer,.18)

func choose(id:String) -> void:
	if id not in Terms.LIST or host.click_lock or (chosen==id and ready):return
	chosen=id
	ready=false
	play.disabled=true
	var card:Dictionary=Terms.LIST[id]
	heading.text=card.title
	summary.text=card.blurb
	instruction.text="体验目标　·　"+card.goal
	score.text="正在翻开这一天…"
	var index:=Terms.LIST.keys().find(chosen)
	tab_id.text="%02d"%(index+1)
	dots.select(index)
	for i in selection.size():
		var active:=i==index
		var skin:=U.frame(U.PAPER if active else Color(U.DARK,.72),0,0,24,U.SUN if active else Color(U.PAPER,.32),5 if active else 0)
		if active:skin.set_border_width_all(4)
		panels[i].add_theme_stylebox_override("panel",skin)
		names[i].add_theme_color_override("font_color",U.INK if active else U.CLOUD)
		dates[i].add_theme_color_override("font_color",U.MUTED if active else U.SOFT)
		selection[i].get_node("Index").add_theme_color_override("font_color",U.CINNAMON if active else U.SUN)
	host.get_viewport().gui_release_focus()
	# Coalesce rapid navigation and render the new selection first.
	pending=id
	delay=.045 if U.reduced else .14

func _clear() -> void:
	ready=false
	if is_instance_valid(world):
		world.hide()
		world.process_mode=Node.PROCESS_MODE_DISABLED
		world.queue_free()
	if is_instance_valid(simulation):simulation.queue_free()
	world=null
	simulation=null
	social=null

func _load(id:String) -> void:
	_clear()
	simulation=Game.new()
	host.add_child(simulation)
	if not simulation.load_from_file(Terms.file(id)):
		score.text="进度不可用"
		instruction.text="这一章没有读完，请换一章或回标题。"
		return

	var t:=simulation.township
	if t==null or int(t.day)!=Terms.LIST[id].time[0] or int(t.minute)!=Terms.LIST[id].time[1]:
		score.text="进度与章节不符"
		return
	host.view.hide()
	world=View.new()
	host.add_child(world)
	var first:="north" if id in ["machine","campus"] else ("island" if id=="shore" else "home")
	world.setup(simulation,null,first,t.sea.trip.target if id=="shore" else "")
	var area:="home"
	match id:
		"club":
			area="club"
			social=Room.new()
			social.open(world,t.club.invitation(t).get("crew",[]))
			var game:=preload("res://scripts/settlement/ClubTable.gd").new()
			game.begin("blooms",t.sea.world_seed,t.day)
			social.show_board(game)
			_frame(Vector3(.0,.936,.163),6.984,.648,-.228)
		"machine":
			area="north"
			world.tick(.001,.0,false)
			var pivot:Vector3=world.vehicle.position if is_instance_valid(world.vehicle) else world.pos("field:0")
			_frame(pivot+Vector3(.0,.61,.0),6.23,.512,-.757)
		"shore":
			area="island"
			_frame(Vector3(-1.1,.112,.927),18.64,.857,-.183)
		"market":
			var dock:=Market.new()
			dock.open(world)
			_frame(Vector3(0,1.38,-.15),12.91,.515,-.118)
		"campus":
			area="north"
			_frame(world.pos("river_wheel")+Vector3(.0,1.105,.751),8.792,.556,-.34)
		"lesson":
			area="class"
			var pair:Dictionary=t.lessons.projects["营造"].duplicate()
			pair.subject="营造"
			world.start_scene({"id":"open_class","props":pair})
			_frame(Vector3(.0,1.226,.125),4.936,.238,-.058)
	score.text="%d 位同学　·　%d 点　·　幸福 %d"%[t.staff.roster.size(),t.points,t.joy]
	if is_instance_valid(host.sound):
		host.sound.select_world(t,area)
		host.sound.sync_scene_ambience(area not in ["club","class"],t.minute/60.,t.weather)
	play.disabled=false
	ready=true

func _frame(at:Vector3,size:float,pitch:float,orientation:float) -> void:
	angle=.0
	yaw=orientation
	var shift:=Vector3(.0,-size*.223,.0).rotated(Vector3.UP,yaw)
	world._set_shot(at+shift,size,pitch,yaw,true)

func tick(delta:float) -> void:
	if pending!="":
		delay-=minf(delta,.05)
		shade.modulate.a=move_toward(shade.modulate.a,1.,delta*9.)
		if delay>0:return
		var next:=pending
		pending=""
		_load(next)
		return
	if not ready:return
	if shade.modulate.a>0:shade.modulate.a=move_toward(shade.modulate.a,0.,delta*(11. if U.reduced else 5.))
	angle+=delta
	if not world.display.less_motion():world._aim_yaw=yaw+.051*sin(angle*.271)
	world.tick(delta,.0,false)
	if is_instance_valid(social):social.tick(delta)

func _start() -> void:
	if not ready:return
	var route:=Terms.fork(chosen)
	if route.is_empty():
		instruction.text="无法复制该进度，原有存档保留。"
		play.disabled=true
		return
	host._play(route)

func leave() -> void:
	_clear()
	host.cover.dim.show()
	host.view.show()
	host.view.camera.make_current()
	if is_instance_valid(host.sound):
		host.sound.select_world(host.game.township,"home",{},host.view._daytime)
		host.sound.sync_scene_ambience(true,host.view._daytime/60.,host.game.township.weather)

func key(code:int) -> void:
	var i:=Terms.LIST.keys().find(chosen)
	if code==KEY_ESCAPE:host._front()
	elif code in [KEY_ENTER,KEY_KP_ENTER]:_start()
	elif code in [KEY_LEFT,KEY_UP]:choose(Terms.LIST.keys()[posmod(i-1,Terms.LIST.size())])
	elif code in [KEY_RIGHT,KEY_DOWN]:choose(Terms.LIST.keys()[posmod(i+1,Terms.LIST.size())])
	elif code>=KEY_1 and code<=KEY_6:choose(Terms.LIST.keys()[code-KEY_1])
