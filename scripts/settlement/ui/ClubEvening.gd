extends RefCounted
const Album=preload("res://scripts/settlement/Album.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const Room=preload("res://scripts/settlement/view/ClubRoom.gd")
const Table=preload("res://scripts/settlement/ClubTable.gd")
const Club=preload("res://scripts/settlement/AfterClass.gd")
const GUIDE:={
	"pages":"点击书盒或按 1 至 8。翻两本相同的收藏品，就留在桌上。六次以内配齐可得三星。",
	"blooms":"按左边金色底座上的花样，把每行摆成同一种花。点击两盆交换，也可按 1 至 9。",
	"signal":"逐格点击或按 1 至 9，顺时针转动。让井水经过全部九格，中间的水井也能转。",
	"music":"先听和看，再按顺序点鼓或按 1 至 4 重复。答错会重放这一段，不限时。",
}
var h
var t:Town
var room:Room
var game:=Table.new()
var root:Control
var content:Control
var back_to:Dictionary
var kind:=""
var event_id:=""
var party:Array=[]
var mode:=""
var status:Label
var notes:Label
var detail:Label
var count:Label
var hint_button:Button
var replay:Button
var demonstrate:Button
var pending:Dictionary={}
var focus:=""
var owner:=""
var gate:=.0
var hide_cards:=.0
var grace:=.0
var bar_time:=.0
var note_slot:=-1
var assisted:=false
var shutter:Button
var pose:Button
var view_button:Button
var busy:=false
var frame:=0

func enter(desk,run_kind:String,activity:String,chosen:Array,corner:String,person:String) -> void:
	h=desk
	t=h.t
	var err:=t.club.room_issue(t)
	kind=run_kind
	event_id=activity
	party=chosen.duplicate()
	if kind=="visit":err=t.club.together(t,event_id,party)
	if err!="" or not event_id in Club.NIGHTS:
		h._controller=null
		h.toast(err if err!="" else "请重新选择活动。")
		return
	back_to=h.here.args.duplicate(true)
	h.close()
	h.mode="club_table"
	h.normal.hide()
	h.overlay.hide()
	h.notices.hide()
	h._clear_hover()
	root=U.full(h.context)
	room=Room.new()
	room.open(h.land,party if kind=="visit" else [])
	if kind=="room":
		if corner in Club.NIGHTS:_tour(corner,person)
		else:_tour()
	else:_new_round()

func _root_bar(title:String,sub:String) -> void:
	root.show()
	U.remove_all(root)
	var top:=U.box(root,U.DARK,13,8,16,Color(.9,.95,.94,.22),6)
	U.place(top,.5,.0,-349,18,698,58)
	var row:=U.row(top,11)
	U.label(row,title,19,U.PAPER,true)
	count=U.label(row,sub,15,U.SUN,false,true)
	U.button(row,"返回活动室",_back,U.PAPER,118,40,15)
	content=U.full(root)

func _wide() -> void:
	_tour()

func _tour(corner:="",person:="") -> void:
	mode="room"
	focus=corner
	owner=person
	var material:="木厅" if Club.room(t)!="camp" else "帐篷"
	_root_bar("放学后　/　"+material,"家具 %d 件　·　%d 点　·　木料 %d"%[t.club.furniture.size(),t.points,t.items.wood])
	if corner=="":
		room.refresh_furniture()
		room.wide()
		var low:=U.box(content,U.PAPER,13,10,15,U.LINE,4)
		U.place(low,.5,1.,-328,-91,656,68)
		var buttons:=U.row(low,9)
		for spot in Club.NIGHTS:
			U.grow(U.button(buttons,Club.NIGHTS[spot][1],_pick_corner.bind(spot),U.IRIS if t.club.displayed.has(spot) else U.MINT,0,44))
		return
	if owner=="" or not Club.supports(owner,corner):owner=_items(corner)[0]
	room.refresh_furniture({corner:owner})
	room.closeup(corner)
	var spec:Array=Club.LOANS[owner]
	var actual:bool=t.club.displayed.get(corner,"")==owner
	var known:bool=owner in t.club.furniture
	var open:=t.club.ready(t,owner)
	var price:=t.club.costs(owner)
	var expense:=t.missing(price)
	var description:="已收纳，可以免费放回。" if known else "添置需要 "+C.pretty(price)+"。"
	if actual:description="正在使用，换下后可以免费摆回。"
	elif owner not in t.staff.roster:description="还没邀请她来镇上，先看看实景。"
	elif not open:description="一起参加两次聚会或完成个人邀约。已参加 %d 次。"%t.club.visits.get(owner,0)
	elif expense!="":description+=" "+expense+"。"
	var panel:=U.box(content,U.PAPER,16,12,16,U.LINE,4)
	U.place(panel,.5,1.,-372,-132,744,111)
	var row:=U.row(panel,11)
	U.button(row,"‹",_cycle.bind(-1),U.SOFT,44,56,22)
	h.portraits.add_card(row,owner,68)
	var copy:=U.col(row,4,true)
	copy.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	U.label(copy,C.name_of(owner)+"的"+spec[1],18,U.IRIS,true)
	U.wrap(copy,description,14,U.MUTED)
	U.button(row,"›",_cycle.bind(1),U.SOFT,44,56,22)
	var nav:=U.col(row,5)
	var fit:=U.button(nav,"收起" if actual else ("免费放回" if known else "添置并摆放"),_buy,U.IRIS,122,41,15)
	fit.disabled=not known and (not open or expense!="")
	U.button(nav,"回到全景",_wide,U.MINT,122,34,14)
	var list:=U.box(content,U.DARK,9,7,11)
	U.place(list,.0,.5,20,-107,129,215)
	var stack:=U.col(list,7)
	for spot in Club.NIGHTS:
		U.button(stack,Club.NIGHTS[spot][1],_pick_corner.bind(spot),U.SUN if spot==corner else U.TIDE,106,43,15)

func _items(corner:String) -> Array:
	var list:=[]
	for id in Club.LOANS:
		if Club.supports(id,corner):list.append(id)
	return list

func _pick_corner(corner:String) -> void:
	_tour(corner,t.club.displayed.get(corner,_items(corner)[0]))

func _cycle(direction:int) -> void:
	if focus=="":
		_pick_corner(Club.NIGHTS.keys()[0 if direction>0 else -1])
		return
	var list:=_items(focus)
	_tour(focus,list[posmod(list.find(owner)+direction,list.size())])

func _buy() -> void:
	var putting_away:bool=t.club.displayed.get(focus,"")==owner
	if h.handle(t.club.fit(t,owner)):
		h._save_now()
		_tour("" if putting_away else focus,owner)

func _new_round() -> void:
	mode="play"
	pending.clear()
	game.begin(event_id,t.sea.world_seed,t.day)
	room.show_board(game)
	var header:String=Club.NIGHTS[event_id][0]
	_root_bar(header,"单人试玩，不计时间和奖励" if kind=="practice" else "今晚围桌　·　收桌后经过 35 分钟")
	var bottom:=U.box(content,U.PAPER,16,11,16,U.LINE,6)
	U.place(bottom,.5,1.,-415,-138,830,119)
	var column:=U.col(bottom,7)
	var head:=U.row(column,8)
	status=U.label(head,"",17,U.IRIS,true,true)
	detail=U.label(head,"",14,U.CINNAMON)
	var row:=U.row(column,8)
	notes=U.wrap(row,GUIDE[event_id],15,U.INK)
	notes.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	hint_button=U.button(row,"提示",_hint,U.MINT,73,43)
	if event_id=="music":replay=U.button(row,"再听一遍",_again,U.MINT,104,43,14)
	demonstrate=U.button(row,"请同学完成" if kind=="visit" else "看解法",_confirm,U.IRIS,114,43,15)
	gate=.56 if not room.world.display.less_motion() else .123
	grace=.0
	hide_cards=.0
	note_slot=-1
	assisted=false
	if event_id=="music":_play_call(.83)
	_progress()

func _progress() -> void:
	if mode!="play":return
	match event_id:
		"pages":status.text="已配对 %d / 4　·　已翻 %d 对"%[floori(game.matched.size()*.5),game.moves]
		"signal":status.text="通水 %d / 9　·　转动 %d 次"%[game.running.size(),game.moves]
		"blooms":
			var fits:=0
			for i in 9:fits+=int(game.solution[i]==game.slots[i])
			status.text="已归位 %d / 9　·　交换 %d 次"%[fits,game.moves]
		"music":
			if game.done:return
			status.text="第 %d / 4 段　·　%s"%[game.verse+1,"听示范" if note_slot>=0 else "轮到老师　%d / %d"%[game.step,game.verses[game.verse].size()]]
			hint_button.disabled=note_slot>=0
			replay.disabled=note_slot>=0
	detail.text="使用过提示，本轮最高两星" if game.helpers else ("一段弹错可以重来" if event_id=="music" else "%d 次以内，独立完成得三星"%game.budget)

func _clear_book() -> void:
	hide_cards=.0
	if game.activity=="pages" and game.open.size()==2:
		game.open.clear()
		room.play.sync()

func _hint() -> void:
	if mode!="play" or note_slot>=0 or game.done:return
	_clear_book()
	if event_id=="blooms" and game.open:game.open.clear()
	var help:=game.hint()
	if not help:return
	game.helpers+=1
	room.play.explicit=help
	grace=3.84
	var digits:=PackedStringArray()
	for i in help:digits.append(str(i+1))
	notes.text="按亮起的编号　"+"、".join(digits)+"。"
	if event_id=="signal":notes.text+="先转这一格，再看看水路。"
	_progress()

func _play_call(delay:float) -> void:
	if game.done:return
	game.step=0
	note_slot=0
	bar_time=delay
	room.play.update_meter(-1,true)
	_progress()

func _again() -> void:
	if playing_notes() and note_slot<0:_play_call(.39)

func playing_notes() -> bool:
	return event_id=="music" and mode in ["play","help","auto","settling"]

func _beat(key:int) -> void:
	h._tone(Table.NOTES[key])
	room.play.pulse(key)

func _call(dt:float) -> void:
	if note_slot<0 or game.done:return
	bar_time-=dt
	if bar_time>0:return
	var score:Array=game.verses[game.verse]
	if note_slot>=score.size():
		note_slot=-1
		room.play.update_meter(-1,false)
		notes.text="轮到你了。按顺序点鼓，或按数字键 1、2、3、4。需要时可以再听一遍。"
		_progress()
		return
	var num:int=score[note_slot]
	_beat(num)
	room.play.update_meter(note_slot,true)
	notes.text="听示范　　"+str(num+1)+"    "+["Do","Mi","Sol","La"][num]
	note_slot+=1
	bar_time=.603 if room.world.display.less_motion() else .486

var assist_box:Control
var solution_queue:=[]

func _confirm() -> void:
	if mode!="play" or game.done:return
	mode="help"
	assist_box=U.full(root,Color(.021,.091,.083,.47))
	assist_box.mouse_filter=Control.MOUSE_FILTER_STOP
	var panel:=U.box(assist_box,U.PAPER,18,16,17,U.LINE,6)
	U.place(panel,.5,.5,-225,-91,450,182)
	var column:=U.col(panel,12)
	U.label(column,"请同学接手" if kind=="visit" else "看看一种解法",19,U.IRIS,true)
	var text:="同学会从这里继续。完成后记一星，经过 35 分钟，参加者都有基本的活动收获。"
	if kind=="practice":text="会从当前步骤自动演示。试玩不推进时间，也不记录星数。"
	U.wrap(column,text,15,U.INK)
	var row:=U.row(column)
	U.grow(U.button(row,"我再试试",_decline,U.SOFT))
	U.grow(U.button(row,"请继续",_assist,U.IRIS))

func _decline() -> void:
	if mode!="help":return
	root.remove_child(assist_box)
	assist_box.queue_free()
	mode="play"

func _assist() -> void:
	if mode!="help":return
	_decline()
	mode="auto"
	assisted=true
	status.text="一起看看接下来怎么做"
	notes.text="轮到同学示范了。"
	detail.text=""
	gate=.354
	note_slot=-1
	grace=.0
	room.play.explicit.clear()
	solution_queue.clear()
	_clear_book()
	if event_id=="blooms":game.open.clear()
	hint_button.hide()
	if is_instance_valid(replay):replay.hide()
	demonstrate.hide()

func _one_step() -> void:
	if solution_queue.is_empty():solution_queue=game.hint().duplicate()
	if not solution_queue:
		if game.done:_end_round()
		return
	var i:int=solution_queue.pop_front()
	_press(i)
	gate=.418 if event_id=="music" else (.429 if event_id=="pages" else .309)

func _press(i:int) -> void:
	if mode not in ["play","auto"] or gate>0. or note_slot>=0 or game.done:return
	var previous:int=game.open[0] if game.open else -1
	var result:=game.press(i)
	if result=="":return
	room.play.explicit.clear()
	grace=.0
	room.play.sync(i,previous,result)
	notes.text=GUIDE[event_id]
	match event_id:
		"music":
			_beat(i)
			room.play.update_meter(-1,false)
			if result=="again":
				notes.text="没关系，再听听这一段。"
				_play_call(.799)
			elif result=="verse" and not assisted:
				notes.text="跟上了。听下一段。"
				_play_call(.915)
		"pages":
			h._tone("crystal" if result=="match" else "journal")
			hide_cards=.0
			if result=="miss":
				hide_cards=1.717 if room.world.display.less_motion() else 1.129
				notes.text="这两件不一样，记住它们的位置。"
			elif result=="match":notes.text="找到了一对。"
		"blooms":
			h._tone("handful" if result=="swap" else "tile_turn")
			if result=="pick":notes.text="选好了第 %d 盆。再点一盆交换，点原位取消。"%(i+1)
		"signal":h._tone("tile_turn")
	if game.done:_end_round()
	else:_progress()

func _end_round() -> void:
	if mode=="settling" or mode=="done" or not game.done:return
	mode="settling"
	var stars:=1 if assisted else game.rating()
	var detail_:="同学带着大家完成了这一轮。" if assisted else game.score_text()
	pending={"stars":stars,"detail":detail_,"unlocked":[]}
	if kind=="visit":
		var outcome:=t.club.settle(t,event_id,party,stars,detail_)
		if not outcome.ok:
			h.toast(outcome.message)
			_leave()
			return
		pending=outcome.record
		h.handle(outcome,false,false)
		h._save_now()
	else:h._tone("encore")
	status.text="★".repeat(stars)+"　"+Club.NIGHTS[event_id][0]
	detail.text=detail_
	notes.text="大家一起完成了。" if kind=="visit" else "试玩完成。"
	for button in [replay,demonstrate,hint_button]:
		if is_instance_valid(button):button.hide()
	gate=.843
	for actor in room.seats.values():actor.set_emotion("happy")

func _finish_screen() -> void:
	mode="done"
	room.company()
	var heading:String="今晚围桌" if kind=="visit" else "单人试玩"
	room.show_keepsake()
	_root_bar(heading,Club.NIGHTS[event_id][0]+"    "+"★".repeat(pending.stars))
	var panel:=U.box(content,U.PAPER,18,11,15,U.LINE,4)
	if kind=="practice":
		U.place(panel,.5,1.,-316,-117,632,96)
		var test:=U.row(panel,11)
		U.label(test,"试玩完成　·　未推进游戏时间",16,U.IRIS,true,true)
		U.button(test,"再玩一次",_new_round,U.IRIS,114,42)
		return
	U.place(panel,.5,1.,-414,-181,828,162)
	var box:=U.col(panel,7)
	var results:=U.row(box,8)
	for who in pending.crew:
		var change:Dictionary=pending.change[who]
		var line:=U.col(U.grow(U.box(results,U.MINT,9,6,9)),3)
		U.label(line,C.name_of(who)+"　信任 %+d"%change.trust,15,U.IRIS,true)
		U.label(line,"心情 %+d    压力 %+d"%[change.mood,change.stress],13,U.MUTED)
	var summary:String="活动已记入活动簿。"+C.clock(t.minute)+"　·　"+("晚饭已备好。" if t.pots>=t.required_meals() else "记得给今晚留一锅饭。")
	if pending.unlocked:
		var names:=PackedStringArray()
		for who in pending.unlocked:names.append(Club.LOANS[who][1])
		summary="可以添置新家具了　"+"、".join(names)
	U.wrap(box,summary,15,U.INK)
	var row:=U.row(box)
	U.grow(U.button(row,"看看活动簿",_history,U.SOFT))
	pose=U.button(row,"打招呼",room.wave,U.MINT,101,42,15)
	view_button=U.button(row,"远一点",_compose,U.MINT,97,42,15)
	shutter=U.button(row,"保存合照",_portrait,U.SUN,121,42,15)
	for b in [pose,view_button,shutter]:b.disabled=true
	if pending.unlocked:U.grow(U.button(row,"看新家具",_furnishings,U.SUN))
	U.grow(U.button(row,"回到镇上",_leave,U.IRIS))

func _compose() -> void:
	if busy:return
	frame=1-frame
	room.portrait(frame)
	view_button.text="远一点" if frame==0 else "近一点"

func _portrait() -> void:
	if busy or not room.grouped:return
	busy=true
	var visible:=root.visible
	root.hide()
	h.notices.hide()
	var notes_:={"town":t.star_name,"date":C.date(t.day)+"　"+C.clock(t.minute),
		"title":"放学后 · "+str(Club.NIGHTS[event_id][0]),"kind":"club","seed":t.sea.world_seed}
	await RenderingServer.frame_post_draw
	if not is_instance_valid(h) or not h.is_inside_tree() or not is_instance_valid(root):return
	var result:=Album.add(h.get_viewport().get_texture().get_image(),notes_)
	root.visible=visible
	if result.ok:h._tone("journal")
	count.text=result.message
	busy=false

func tick(dt:float) -> void:
	if mode=="closed":return
	room.tick(dt)
	if mode=="done" and is_instance_valid(shutter) and room.grouped and shutter.disabled:
		for button in [pose,view_button,shutter]:button.disabled=false
	if mode in ["room","help","done"]:return
	gate=maxf(.0,gate-dt)
	if mode=="settling":
		if gate<=0.:_finish_screen()
		return
	if mode=="auto":
		if gate<=0.:_one_step()
		return
	if note_slot>=0:_call(dt)
	if grace>0.:
		grace-=dt
		if grace<=0.:
			room.play.explicit.clear()
			notes.text=GUIDE[event_id]
	if hide_cards>0.:
		hide_cards-=dt
		if hide_cards<=0.:_clear_book()
	var hovered=h.get_viewport().gui_get_hovered_control()
	room.play.hover=room.play.pick(h.root.get_local_mouse_position()) if hovered==null and note_slot<0 and gate<=0 else -1

func _leave() -> void:
	if mode=="closed":return
	mode="closed"
	room.close()
	h.context.remove_child(root)
	root.queue_free()
	h._controller=null
	h.close()
	h._area_buttons()

func _history() -> void:
	_leave()
	h.visit_ui("club",{"tab":2})

func _furnishings() -> void:
	var spot:String=Club.LOANS[pending.unlocked.front()][0]
	_leave()
	h.visit_ui("club",{"tab":1,"spot":spot})

func cancel() -> void:
	if mode=="help":_decline();return
	if mode=="room" and focus!="":_wide();return
	_back()

func _back() -> void:
	if busy or mode=="closed":return
	_leave()
	h.visit_ui("club",back_to)

func event(e:InputEvent) -> void:
	if busy or mode=="closed":return
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode==KEY_ESCAPE:cancel()
		elif e.keycode==KEY_H and mode in ["room","done"]:root.visible=not root.visible
		elif e.keycode==KEY_P and mode=="done" and kind=="visit":_portrait()
		elif mode=="room":
			match e.keycode:
				KEY_LEFT:_cycle(-1)
				KEY_RIGHT:_cycle(1)
				KEY_R:_wide()
				KEY_1,KEY_2,KEY_3,KEY_4:_pick_corner(Club.NIGHTS.keys()[e.keycode-KEY_1])
				_:return
		elif mode=="play":
			match e.keycode:
				KEY_SPACE:
					if playing_notes():_again()
					else:_hint()
				KEY_1,KEY_2,KEY_3,KEY_4,KEY_5,KEY_6,KEY_7,KEY_8,KEY_9:_press(e.keycode-KEY_1)
				_:return
		else:return
	elif e is InputEventMouseButton and e.pressed and e.button_index==MOUSE_BUTTON_LEFT:
		if mode=="play":_press(room.play.pick(e.position))
		elif mode=="room" and focus=="":
			var loc:Vector3=h.land.ground(e.position,.716)
			for spot in Room.CORNERS:
				if loc.distance_to(Room.CORNERS[spot])<1.66:
					_pick_corner(spot)
					break
		else:return
	else:return
	h.get_viewport().set_input_as_handled()
