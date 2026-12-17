extends RefCounted

## The short farm has four seed keys and player-controlled weather. Only its
## controls and rendering are shared with Four Seasons, not its progression.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const V=preload("res://scripts/sim/ValleyState.gd")
var h
var weather:TextureRect
var seed_faces:Dictionary={}
var seed_prices:Dictionary={}
var words:Dictionary={}
var meter:=[]

func attach(host) -> void:
	h=host
	var sky:=U.soft_edge(h.normal,Color(U.DARK,.53))
	sky.anchor_bottom=0.
	sky.offset_bottom=128
	var shadow:=U.soft_edge(h.normal,Color(U.DARK,.692))
	shadow.anchor_top=1.
	shadow.offset_top=-156
	shadow.flip_v=true
	_clock()
	_progress()
	_goal()
	_seeds()
	var actions:=U.row(h.normal,15)
	U.place(actions,1.,1.,-409,-109,383,88)
	actions.alignment=BoxContainer.ALIGNMENT_END
	h.store=_pin(actions,"祭坛","ui_altar",h._inventory,"F")
	_pin(actions,"建设","ui_hammer",h._builders,"B")
	h.crew=_pin(actions,"值日","ui_students",h._team,"G")
	_pin(actions,"全景","ui_pin",h.world.overview,"R")
	h.badge=U.label(h.normal,"",15,U.PAPER,true)
	U.place(h.badge,.5,1.,-302,-153,604,30)
	h.badge.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	U.shade_text(h.badge,5,.89)
	var social:=U.row(h.normal,17)
	U.place(social,.0,1.,29,-109,203,88)
	h.wish_button=_pin(social,"心愿","ui_letter",h._wishes,"H")
	h.work_button=_pin(social,"一起劳作","ui_register",h._work_plan,"T")

func _clock() -> void:
	var shelf:=U.row(h.normal,11)
	U.place(shelf,.0,.0,26,18,412,54)
	h.clock=U.button(shelf,"",h._day_menu,U.VOID,197,52,21)
	U.shade_text(h.clock,6,.77,2)
	h.clock.tooltip_text="今天的时间和休息安排"
	h.weather=U.hit(shelf,"天气",h._weather,116,60,24)
	weather=h.miniatures.card("ui_sunny",53,true)
	h.weather.add_child(weather)
	U.place(weather,.0,.5,2,-27,53,53)
	words[h.weather]=U.centered(h.weather,"",16,U.PAPER)
	words[h.weather].offset_left=51
	U.shade_text(words[h.weather],4,.8,2)
	h.weather.tooltip_text="切换天气，雨天会浇透所有田地。"
	h.fast=U.button(shelf,"1×",h._change_speed,U.SUN,56,38,16)

func _progress() -> void:
	var money:=U.row(h.normal,12)
	U.place(money,1.,0.,-522,14,495,65)
	money.alignment=BoxContainer.ALIGNMENT_END
	for item in [["小镇点数","ui_coin",114],["幸福度","ui_rosette",79],["建设值","ui_cottage",86]]:
		var view:=U.hit(money,"账本 · "+item[0],h._accounts,item[2],43,24)
		view.tooltip_text=item[0]+"　·　打开账本  L"
		var face:=U.shape(view,U.PAPER,21,U.CLOUD,4)
		face.offset_top=4
		face.offset_bottom=-4
		face.offset_left=8
		var icon:TextureRect=h.miniatures.card(item[1],48,true)
		view.add_child(icon)
		U.place(icon,0.,.5,-8,-24,48,48)
		var value:=U.centered(view,"",19,U.INK)
		value.offset_left=28
		value.add_theme_font_override("font",U.numbers())
		meter.append(value)
	U.button(money,"街区",h._street,U.PAPER,74,43,16)
	var settings:=U.hit(money,"菜单",h._farm_menu,56,56)
	settings.add_child(h.miniatures.card("ui_gear",56,true))
	settings.tooltip_text="轻松农园菜单"

func _goal() -> void:
	var front:=U.box(h.normal,Color(U.DARK,.783),14,9,24,Color(U.PAPER,.39),5)
	U.place(front,.0,.0,30,95,252,80)
	var column:=U.col(front,3)
	h.stage_label=U.label(column,"",14,U.SUN,true)
	h.task=U.button(column,"",h._follow,U.VOID,0,34,17)
	h.task.alignment=HORIZONTAL_ALIGNMENT_LEFT
	h.task.add_theme_stylebox_override("normal",U.frame(U.VOID,3,2,19))

func _seeds() -> void:
	var row:=U.row(h.normal,11)
	U.place(row,.5,1.,-307,-115,473,96)
	var index:=1
	for key:String in V.CROPS:
		var crop:Dictionary=V.CROPS[key]
		var btn:=U.hit(row,crop.name,h._choose.bind(key),102,99,24,.067)
		seed_faces[key]=U.shape(btn,U.PAPER,25,U.CLOUD,4)
		var icon:TextureRect=h.miniatures.card("sample_"+key,67,true)
		btn.add_child(icon)
		U.middle(icon,67,67,0,-18.)
		var hot:=U.keycap(btn,str(index))
		U.place(hot,.0,.0,3,3,27,27)
		var nameplate:=U.centered(btn,crop.name,14,U.INK)
		U.place(nameplate,.5,1.,-50,-42,100,21)
		var price:=U.centered(btn,"",13,U.CINNAMON)
		U.place(price,.5,1.,-50,-22,100,20)
		seed_prices[key]=price
		h.seed_buttons[key]=btn
		index+=1

func _pin(row:Node,name:String,id:String,action:Callable,key:String) -> Button:
	var b:=U.hit(row,name,action,81,87,27,.086)
	var image:TextureRect=h.miniatures.card(id,63,true)
	b.add_child(image)
	U.middle(image,63,63,.0,-9.)
	var label:=U.centered(b,name,15,U.PAPER)
	U.place(label,.5,1.,-47,-23,94,26)
	U.shade_text(label,5,.81,2)
	words[b]=label
	b.tooltip_text=name+"   "+key
	return b

func update() -> void:
	var game=h.game
	var state=h.state
	var mins:=int(game.game_minutes)
	h.clock.text="第 %d 天   %02d:%02d"%[game.current_day,floori(mins/60.0),mins%60]
	h.weather.text={"sunny":"晴朗","rainy":"细雨","cloudy":"多云","sakura":"落樱"}.get(game.current_weather,"晴朗")
	var asset:="ui_"+str(game.current_weather)
	if weather.get_meta("miniature")!=asset:h.miniatures.set_icon(weather,asset,true)
	words[h.weather].text=h.weather.text
	h.fast.text="%d×"%int(h.speed)
	var values:=[state.points,state.joy,state.construction()]
	for i in meter.size():meter[i].text=str(values[i])
	h.store.text="祭坛 "+str(state.inventory())
	h.wish_button.text="心愿 %d/2"%state.fulfilled.size()
	h.work_button.text="一起劳作" if state.help_in<=0 else "休息 %d 分"%ceili(state.help_in)
	h.work_button.disabled=state.help_in>0
	h.crew.text="值日 "+V.CREW[state.leader][0]
	for k in [h.crew,h.store,h.wish_button,h.work_button]:words[k].text=k.text
	h.stage_label.text="轻松农园　·　"+h.DAYS[state.chapter()]
	h.task.text=state.objective()+"   ›"
	for key:String in h.seed_buttons:
		var crop:Dictionary=V.CROPS[key]
		var locked:bool=crop.unlock!="" and crop.unlock not in state.built
		var label:String="免费" if key=="wheat" else "%d 点"%crop.cost
		if locked:label=V.PLANS[crop.unlock].name
		seed_prices[key].text=label
		var chosen:bool=key==h.seed_key
		var skin:=U.frame(U.CUSTARD if chosen else (U.SOFT if locked else U.PAPER),0,0,24,U.SUN if chosen else U.CLOUD,6)
		if chosen:skin.set_border_width_all(4)
		seed_faces[key].add_theme_stylebox_override("panel",skin)
		h.seed_buttons[key].tooltip_text="先建造"+label if locked else "%s  ·  %d 分钟成熟  ·  产量 %d"%[crop.name,crop.minutes,state.quantity(key)]
