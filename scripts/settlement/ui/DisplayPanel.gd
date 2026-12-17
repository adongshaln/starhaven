extends RefCounted
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const Prefs=preload("res://scripts/settlement/view/VisualPrefs.gd")
const LABELS:={"quality":"画面品质","exposure":"场景亮度","fps":"帧率上限","weather":"雨雪花瓣","motion":"动态效果","pace":"剧情语速"}
var prefs:Prefs
var w
var host:Control
var notice:=""
var narrow:=false

func render(parent:Control,land,compact:=false) -> void:
	host=U.col(parent,10)
	w=land
	prefs=land.display
	narrow=compact
	_draw()

func _draw() -> void:
	U.remove_all(host)
	for key in LABELS:
		var line:=U.row(host,4)
		U.size_of(U.label(line,LABELS[key],15,U.IRIS,true),79)
		for i in Prefs.OPTIONS[key].size():
			var chosen:bool=prefs.index(key)==i
			var button:=U.button(line,Prefs.OPTIONS[key][i],_choose.bind(key,i),U.IRIS if chosen else U.SOFT,0,37,14 if narrow else 15)
			if narrow:
				for state in ["normal","hover","pressed","disabled","focus"]:
					var style:=button.get_theme_stylebox(state).duplicate()
					style.content_margin_left=4.
					style.content_margin_right=4.
					button.add_theme_stylebox_override(state,style)
			U.grow(button)
		if key=="quality":U.wrap(host,Prefs.QUALITY_HELP[prefs.index("quality")],14,U.MUTED)
	var summary:=U.col(U.box(host,U.MINT,12,10,11),5)
	U.wrap(summary,"减弱动态会固定标题镜头、缩减转场、关闭拍照闪光并降低光晕。隐藏粒子不影响天气和作物。",14,U.IRIS)
	var actions:=U.row(host,8)
	U.label(actions,notice if notice!="" else "在这台设备上共用，调整后立即生效。",14,U.MUTED if notice=="" else U.DANGER,false,true).clip_text=true
	U.button(actions,"恢复默认",_reset,U.SOFT,93,36,14)

func _choose(key:String,i:int) -> void:
	if prefs.set_pick(key,i):_apply()

func _reset() -> void:
	prefs.reset()
	_apply()

func _apply() -> void:
	prefs.apply(w)
	U.reduced=prefs.less_motion()
	notice="" if prefs.write_to() else "保存失败，此次运行仍有效。"
	_draw()
