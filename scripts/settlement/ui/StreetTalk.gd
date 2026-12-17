extends Control

const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const S=preload("res://scripts/settlement/School.gd")
const Actor=preload("res://scripts/settlement/view/FarmActor.gd")
var desk
var speech:PanelContainer
var author:Label
var voice:Label
var highlight:Label
var bubbles:Dictionary={}
var last_layout:=""
var on_screen:=false
var status_ticks:=0.
var prev_key:=""
var anchored:=[]
var nameplates:Dictionary={}

func setup(host) -> void:
	desk=host
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	speech=U.box(self,Color(U.PAPER,.96),15,9,19,U.LINE,5)
	speech.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var row:=U.row(speech,8)
	author=U.label(row,"",14,U.IRIS,true)
	voice=U.label(row,"",14,U.INK)
	speech.hide()

func _refresh(role:String,student:Actor,job:String,warning:bool) -> void:
	if not nameplates.has(role):
		var panel:=U.box(self,U.GLASS,10,4,15,Color(U.PAPER,.22),2)
		panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var phrase:=U.label(panel,"",13,U.PAPER,true)
		nameplates[role]=[panel,phrase]
	var pair:Array=nameplates[role]
	var chip:PanelContainer=pair[0]
	var tag:Label=pair[1]
	var value:=C.name_of(role)+"  ·  "+job
	if tag.text!=value:
		tag.text=value
		tag.add_theme_color_override("font_color",U.SUN if warning else U.PAPER)
		chip.reset_size()
	var point:Vector2=desk.land.camera.unproject_position(student.get_bubble_anchor_world_pos())
	var rect:=Rect2((point-Vector2(chip.size.x*.5,chip.size.y+6)).round(),chip.size)
	chip.position=rect.position
	chip.visible=_clear_position(rect)
	if chip.visible:anchored.append(rect)

func _clear_position(rect:Rect2) -> bool:
	if not Rect2(12,72,size.x-24,size.y-218).encloses(rect):return false
	if desk.objective.visible and desk.objective.get_global_rect().grow(6.).intersects(rect):return false
	if desk.alert_button.visible and desk.alert_button.get_global_rect().grow(4.).intersects(rect):return false
	if desk.notices.visible and desk.notices.get_global_rect().grow(4.).intersects(rect):return false
	for other:Rect2 in anchored:
		if other.grow(4).intersects(rect):return false
	return true

func refresh() -> void:
	if not desk or not is_instance_valid(desk.land):return
	visible=desk.mode=="" and desk.land.zone in ["home","north"] and not desk.river.lens.active
	if not visible:return
	speech.hide()
	anchored.clear()
	for chip in nameplates.values():chip[0].hide()
	var world=desk.land
	var focused:=""
	for who:String in world.students:
		var actor:Actor=world.students[who]
		if not is_instance_valid(actor) or not actor.visible:continue
		if actor.voice_timer<=0. or actor.keyphrase.is_empty() or not desk.t.ambient_talk:continue
		var key:=who+actor.keyphrase
		if key!=prev_key:
			prev_key=key
			author.text=C.name_of(who)
			voice.text=actor.keyphrase
			speech.reset_size()
			U.appear(speech)
		var point:Vector2=world.camera.unproject_position(actor.get_bubble_anchor_world_pos())
		var rect:=Rect2((point-Vector2(speech.size.x*.5,speech.size.y+12)).round(),speech.size)
		if not _clear_position(rect):continue
		anchored.append(rect)
		speech.position=rect.position
		speech.show()
		speech.modulate.a=minf(1.,actor.voice_timer/.241)
		focused=who
		break
	if not desk.t.signs or world.camera.size>29.:return
	for who:String in world.students:
		var actor:Actor=world.students[who]
		if not is_instance_valid(actor) or not actor.visible or who==focused:continue
		var work:Dictionary=desk.t.staff.active_job(who)
		var subject:String=S.job_name(work.job) if not work.is_empty() else ""
		if desk.t.staff.pupils[who].stop:subject="休整"
		elif who in desk.t.staff.requests:subject="想换班"
		elif work.is_empty() or work.job=="rest":continue
		_refresh(who,actor,subject,desk.t.staff.pupils[who].warn)
