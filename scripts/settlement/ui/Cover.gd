extends RefCounted

## A live view of a demonstration town. No real save is opened until the
## corresponding action is clicked. Lettering is typeset at the window scale.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const Shelf=preload("res://scripts/settlement/SaveShelf.gd")
var h
var line:Label
var display_font:FontVariation
var badge:TextureRect
var season_title:Label
var season_icon:TextureRect
var hero:Control
var dim:Control

func backdrop(title) -> void:
	h=title
	dim=U.full(h.ui)
	var shader:=Shader.new()
	shader.code="""
shader_type canvas_item;
void fragment(){
	float left=1.-smoothstep(.045,.574,UV.x);
	float edge=smoothstep(.73,1.1,UV.y);
	float top=1.-smoothstep(-.1,.22,UV.y);
	vec3 sky=mix(vec3(.175,.236,.443),vec3(.25,.404,.599),1.-UV.y);
	float weight=.53*left+.17*edge+.16*top;
	COLOR=vec4(sky,min(.75,weight));
}
"""
	var mat:=ShaderMaterial.new()
	mat.shader=shader
	dim.material=mat

func _wordmark(target:Node) -> void:
	display_font=U.heavy_font(850,.27)
	badge=h.miniatures.card("ui_emblem",153,true)
	target.add_child(badge)
	U.place(badge,.5,.0,-76,-2,153,153)
	for layer in 3:
		for i in 3:
			var gold:=Color("#FFDD64") if i==0 else Color("#FFFEF1")
			var fg:Color=[U.KEY,Color("#21375D"),gold][layer]
			var item:=U.label(target,"星穗镇"[i],116,fg,true)
			item.add_theme_font_override("font",display_font)
			item.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			var base:=111. if i==1 else 117.
			var rise:float=[5.,2.,0.][layer]
			U.place(item,.5,.0,122.*(i-1)-72.,base+rise,144,144)
			item.pivot_offset=Vector2(72,72)
			item.rotation_degrees=[-7.,1.,6.][i]
			item.add_theme_constant_override("outline_size",[16,11,0][layer])
			item.add_theme_color_override("font_outline_color",[Color("#F4FDFF"),U.KEY,fg][layer])
			if layer==0:
				item.add_theme_constant_override("shadow_offset_y",6)
				item.add_theme_constant_override("shadow_outline_size",18)
				item.add_theme_color_override("font_shadow_color",Color(U.DARK,.376))
	var strip:=U.shape(target,U.IRIS,20,U.PAPER,6)
	U.place(strip,.5,.0,-138,267,276,39)
	var ribbon:=U.centered(strip,"S T A R H A V E N     ·     四 季 篇",15,U.CLOUD,true)
	ribbon.add_theme_font_override("font",U.bold())
	line=U.centered(target,"",18,U.PAPER)
	U.shade_text(line,5,.64,2)
	U.place(line,.5,.0,-230,318,460,38)

func _primary(words:String,cb:Callable) -> void:
	var go:=U.hit(hero,words,cb,354,78,40,.045)
	U.place(go,.5,.0,-177,390,354,78)
	var under:=U.shape(go,Color("#B77239"),40,U.PAPER,9)
	var style:=U.frame(Color("#BE7C34"),0,0,40,U.PAPER,9)
	style.set_border_width_all(4)
	under.add_theme_stylebox_override("panel",style)
	var face:=U.shape(go,U.SUN,38)
	U.middle(face,346,66,0.,-2.)
	var chip:=U.shape(face,Color("#FFEEA2"),27)
	U.middle(chip,48,48,134,0)
	U.centered(chip,"›",32,Color("#85552C"),true)
	var model:TextureRect=h.miniatures.card("ui_satchel",88,true)
	go.add_child(model)
	U.middle(model,88,88,-138,-6)
	var text:=U.centered(go,words,24,Color("#54371E"))
	text.add_theme_font_override("font",U.title_font())
	text.offset_bottom=-5
	text.offset_left=17

func _quick(container:Node,txt:String,asset:String,cb:Callable,px:=75) -> Button:
	var button:=U.hit(container,txt,cb,px+24,px+34,29,.076)
	var icon:TextureRect=h.miniatures.card(asset,px,true)
	button.add_child(icon)
	U.middle(icon,px,px,0,-14.)
	var label:=U.centered(button,txt,16 if px>=60 else 14,U.PAPER)
	U.place(label,.5,1.,-.5*(px+24),-29,px+24,26)
	U.shade_text(label,5,.8,2)
	return button

func main() -> void:
	hero=U.full(h.menu)
	h.splash=hero
	U.place(hero,.222,.5,-228,-336,456,671)
	_wordmark(hero)
	var menu:=U.row(hero,14)
	menu.alignment=BoxContainer.ALIGNMENT_CENTER
	U.place(menu,.5,.0,-240,496 if h.saves.is_empty() else 531,480,104)
	if h.saves.is_empty():
		_primary("开始新学期",h._new_game)
		if not h.classic.is_empty():_quick(menu,"从旧农园迁入","ui_boat",h._new_game.bind(true),74)
		if not h.damaged.is_empty():_quick(menu,"检查存档","ui_journal",h._slots,65)
	else:
		_primary("继续经营",h._play.bind(h.saves[0]))
		var last:Dictionary=h.saves[0]
		var sub:=U.centered(hero,last.name+"    ·    "+Shelf.date(last),16,U.PAPER)
		U.place(sub,.5,.0,-223,476,446,39)
		sub.clip_text=true
		U.shade_text(sub,4,.8,2)
		_quick(menu,"选择存档" if h.damaged.is_empty() else "检查存档","ui_journal",h._slots)
		_quick(menu,"开一座新镇","ui_cottage",h._new_game)
	_quick(menu,"四季选章","ui_album",h._terms)
	_quick(menu,"轻松农园","ui_basket",h._classic)
	var links:=U.row(h.menu,9)
	U.place(links,1.,.0,-294,19,264,80)
	links.alignment=BoxContainer.ALIGNMENT_END
	_quick(links,"制作手记","ui_letter",h._credits,53)
	_quick(links,"画面设置","ui_gear",h._settings,53)
	_quick(links,"退出游戏","ui_moon",h._quit,53)
	var credit:=U.label(h.menu,"四季篇    v"+str(ProjectSettings.get_setting("application/config/version","")),13,U.PAPER,true)
	U.place(credit,0.,1.,33,-48,300,29)
	U.shade_text(credit,3,.68,1)
	climate()
	U.appear(hero,.288)
	if not U.reduced:
		hero.pivot_offset=Vector2(228,344)
		hero.scale=Vector2(.943,.943)
		hero.create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK).tween_property(hero,"scale",Vector2.ONE,.435)

func climate() -> void:
	h.light_label=U.hit(h.menu,"",h._cycle_weather,239,66,32)
	U.place(h.light_label,1.,1.,-275,-96,239,66)
	var bg:=U.shape(h.light_label,Color(U.PAPER,.969),29,U.PAPER,6)
	U.middle(bg,217,51,5.,1.)
	season_icon=h.miniatures.card("ui_sakura",70,true)
	h.light_label.add_child(season_icon)
	U.middle(season_icon,70,70,-89,-5)
	season_title=U.centered(h.light_label,"",16,U.INK)
	season_title.offset_left=52
	switch_season()

func switch_season() -> void:
	var i:int=h.weather_index
	var summary:String=["春日  ·  风吹麦浪","夏夜  ·  河灯初上","秋日  ·  层林尽染","冬日  ·  小雪落下"][i]
	h.light_label.text=summary
	season_title.text=summary+"   ›"
	h.miniatures.set_icon(season_icon,["ui_sakura","ui_moon","ui_wind","ui_snow"][i],true)
	if is_instance_valid(line):
		line.text=U.Copy.WELCOME[i]
		U.appear(line,.31)

func tick(phase:float) -> void:
	if h.page=="menu" and is_instance_valid(badge):
		badge.position.y=-2.+sin(phase*1.75)*3.
		badge.pivot_offset=badge.size*.5
		badge.rotation=sin(phase*1.2)*.026
