extends RefCounted

const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const T=preload("res://scripts/settlement/Town.gd")
const GUIDE:=[
	["田间与镜头",[["左键","点一畦作业，批量耕作请排班"],["右键","点开详情，按住拖动镜头"],["WASD","或用方向键移动镜头，滚轮缩放"],["Q","E","转动视角"],["R","回到全景"],["1 – 5","随手、浇水、播种、收获、查看"]]],
	["管理与时间",[["Tab","老师的书包，Q 和 E 翻页"],["空格","暂停或继续"],["X","快进到下个时段"],["B","M","建设图纸、实景地图"],["F","L","祭坛和仓库、小镇账本"],["H","J","委托、镇志"],["F1","经营手册，按斜杠键查找"],["F2","招募、图鉴与邀请"]]],
	["同学与农务",[["T","G","班表、同学录"],["U","I","放学活动、公开课"],["Y","跟随一位同学，左右键换人"],["C","K","种植历、农务共管"],["O","V","果园、河湾集市"],["N","北原六站"],["P","取景留影"]]],
	["选址和阅读",[["R","G","选址旋转、切换地质"],["方向键","逐格调整落点"],["N","选址预览夜景"],["L","剧情回顾，滚轮向上也能打开"],["A","H","自动播放、隐藏台词"],["Esc","返回上一页或离开当前剧情"]]]
]
var h
var t:T

func render(host,args:Dictionary) -> void:
	h=host
	t=h.t
	var tab:=clampi(args.get("tab",0),0,2)
	h.panel_page("游戏菜单","小镇时间已暂停",800,620)
	for i in 3:h.tab(["我的小镇","提醒与显示","操作指南"][i],h.visit_ui.bind("options",{"tab":i},false),tab==i)
	match tab:
		0:_overview()
		1:_switches()
		2:_controls()
	h.footer("保存并回标题",h._to_title,U.SOFT)
	h.footer("继续经营",h.close)

func _overview() -> void:
	var summary:=U.row(U.box(h.body,U.LILAC,16,13,24),13)
	summary.add_child(h.miniatures.card("ui_cottage",103,true))
	var main:=U.col(summary,4,true)
	main.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	U.label(main,t.star_name,22,U.INK,true).clip_text=true
	U.label(main,C.date(t.day)+"    "+C.clock(t.minute)+"   "+C.WEATHER.get(t.weather,""),15,U.MUTED,true)
	h.saved_at=U.label(main,"群岛种子　"+str(t.sea.world_seed),14,U.IRIS)
	var saves:=U.col(summary,8)
	saves.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	U.button(saves,"立即保存",h._save_now,U.IRIS,151,43,16)
	U.button(saves,"另存副本",h.visit_ui.bind("snapshot"),U.PAPER,151,40)
	var destinations:=[["经营手册","ui_lens","help","F1"],["河湾值日簿","duty_book","duty",""],["画面与阅读","ui_gear","picture",""],["声音与唱片","ui_music","audio",""],["取景留影","ui_camera","camera","P"],["河湾相册","ui_album","album",""]]
	var icons:=GridContainer.new()
	h.body.add_child(icons)
	icons.columns=3
	icons.add_theme_constant_override("h_separation",11)
	icons.add_theme_constant_override("v_separation",9)
	for entry in destinations:
		var callback:Callable=h.take_portrait if entry[2]=="camera" else h.visit_ui.bind(entry[2])
		var b:=U.hit(icons,entry[0],callback,190,106,25)
		U.grow(b)
		var face:=U.shape(b,U.SOFT,23)
		var icon:TextureRect=h.miniatures.card(entry[1],71,true)
		b.add_child(icon)
		U.middle(icon,71,71,0,-12)
		var words:=U.centered(b,entry[0],16,U.INK)
		U.place(words,.5,1.,-85,-33,170,25)
		if entry[3]!="":
			var key:=U.keycap(b,entry[3])
			U.place(key,0.,0.,9,8,29,26)
	h.paragraph("小镇会自动保存。回标题前会再存一次，离开游戏后时间停止。")

func _switches() -> void:
	var controls:=[
		["晨报","日出时暂停，查看昨晚的收成、晚饭和今天的安排。","ui_almanac",t.pause_at_dawn,h._switch_morning],
		["值日提示","在田间跟随今日目标，也能随时打开值日簿。","ui_register",t.guided,h._switch_life.bind("guided")],
		["同学闲谈","显示同学路过时说的话。","ui_letter",t.ambient_talk,h._switch_life.bind("ambient_talk")],
		["工作标签","在同学上方显示正在做的工作。","ui_students",t.signs,h._switch_life.bind("signs")]]
	var app=h.get_parent()
	if app!=null and "audio_manager" in app:
		controls.append(["声音","同时关闭背景音乐、环境声和音效。","ui_music",not app.audio_manager.is_muted(),h._toggle_music])
	for entry in controls:
		var on:bool=entry[3]
		var row:HBoxContainer=h.inline_item(h.body,entry[0],entry[1],entry[2],U.SOFT,54)
		var b:=U.button(row,entry[0]+"　"+("开" if on else "关"),entry[4],U.TIDE if on else U.PAPER,135,41,15)
		if entry[0]=="声音":h.mute_button=b

func _controls() -> void:
	for section in GUIDE:
		h.section(section[0])
		for item in section[1]:
			var row:=U.row(h.body,8)
			var boxes:=U.row(row,7)
			U.size_of(boxes,141)
			for i in item.size()-1:U.keycap(boxes,item[i])
			U.wrap(row,item[-1],16,U.INK)
		U.line(h.body)
