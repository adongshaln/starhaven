extends CanvasLayer

## A single transition lives across scene changes. Hold the old frame until
## covered, then uncover only after the destination has drawn a complete frame.
const Brand=preload("res://assets/branding/launch.png")
const Prefs=preload("res://scripts/settlement/view/VisualPrefs.gd")
var veil:ColorRect
var badge:TextureRect
var line:ColorRect
var tween:Tween
var active:=false
var reduced:=false
var phase:=0.
var generation:=0

func _ready() -> void:
	layer=120
	veil=ColorRect.new()
	veil.color=Color("#173857")
	veil.mouse_filter=Control.MOUSE_FILTER_STOP
	add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	badge=TextureRect.new()
	badge.texture=Brand
	badge.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	badge.mouse_filter=Control.MOUSE_FILTER_IGNORE
	veil.add_child(badge)
	badge.set_anchors_preset(Control.PRESET_CENTER)
	badge.size=Vector2(144,144)
	badge.pivot_offset=badge.size*.5
	var rail:=ColorRect.new()
	rail.color=Color("#36566F")
	veil.add_child(rail)
	rail.set_anchors_preset(Control.PRESET_CENTER)
	rail.offset_left=-72
	rail.offset_top=88
	rail.size=Vector2(144,4)
	line=ColorRect.new()
	line.color=Color("#FFDA77")
	rail.add_child(line)
	line.size=Vector2(47,4)
	hide()
	set_process(false)

func cover(instant:=false) -> void:
	generation+=1
	var prefs:=Prefs.new()
	prefs.read_from()
	reduced=prefs.less_motion()
	if tween and tween.is_valid():tween.kill()
	active=true
	phase=0.
	_process(0.)
	set_process(not reduced)
	veil.modulate.a=1. if instant else 0.
	show()
	if not instant:
		tween=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(veil,"modulate:a",1.,.085 if reduced else .22)
		await tween.finished
	await RenderingServer.frame_post_draw
	await get_tree().process_frame

func reveal() -> void:
	var token:=generation
	await RenderingServer.frame_post_draw
	if token!=generation:return
	tween=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(veil,"modulate:a",0.,.1 if reduced else .26)
	await tween.finished
	if token!=generation:return
	active=false
	hide()
	set_process(false)

func _process(delta:float) -> void:
	phase+=minf(.032,delta)*4.4
	badge.offset_left=-72.
	badge.offset_top=-86.+(0. if reduced else 4.*sin(phase))
	badge.size=Vector2(144,144)
	badge.rotation=0. if reduced else .046*sin(phase)
	line.size.x=144. if reduced else 47.
	line.position.x=0. if reduced else 48.5*(1.-cos(phase))

func _input(event:InputEvent) -> void:
	if active and (event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventJoypadButton):
		get_viewport().set_input_as_handled()
