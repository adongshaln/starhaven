extends Control

## Labels follow the projected tile edges rather than the visible mesh. Wide
## windmill blades and covered doors can extend beyond the actual foundation.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
var labels:=[]
var anchors:=[]
var avoid:=[]
var placed:Array[Rect2]=[]

func setup(parent:Node) -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for i in 3:
		var pane:=U.box(self,U.GLASS if i<2 else U.SUN,11,4,17,Color(U.CLOUD,.76),3)
		pane.mouse_filter=Control.MOUSE_FILTER_IGNORE
		labels.append(U.label(pane,"",14,U.CLOUD if i<2 else U.INK,true))
		pane.hide()

func measure(draft:Dictionary) -> void:
	var centered:=B.position(draft)+Vector3.UP*.22
	var dims:=B.footprint(draft)
	anchors=[centered-Vector3.BACK*dims.y*.25,centered+Vector3.RIGHT*dims.x*.25]
	labels[0].text=str(dims.x)+" 格"
	labels[1].text=str(dims.y)+" 格"
	if B.has_door(draft.kind):
		var approach:=B.apron(draft)
		if not approach.is_empty():
			var mark:=Vector3.ZERO
			for cell:Vector2i in approach:mark+=B.world(cell)
			mark/=approach.size()
			anchors.append(mark+Vector3.UP*.18)
			labels[2].text="入口"
	for text:Label in labels:text.get_parent().reset_size()

func origin(cell:Vector2i) -> void:
	anchors.append(B.world(cell)+Vector3.UP*.31)
	labels[2].text="起点"
	labels[2].get_parent().reset_size()

func project(camera:Camera3D) -> void:
	if anchors.size()<2:return
	var viewport_box:=Rect2(8,8,size.x-16,size.y-16)
	placed.clear()
	for i in labels.size():
		var patch:=labels[i].get_parent() as PanelContainer
		if i>=anchors.size() or camera.is_position_behind(anchors[i]):
			patch.hide()
			continue
		var point:=camera.unproject_position(anchors[i])
		var direction:=Vector2.UP if i==0 else Vector2.RIGHT
		if i==2:direction=(point-camera.unproject_position(Vector3(anchors[0].x,.22,anchors[1].z))).normalized()
		var center:=point+direction*(24.+15.*absf(direction.x))
		var rect:=Rect2((center-patch.size*.5).round(),patch.size)
		var fits:=viewport_box.encloses(rect)
		if fits:
			for obstacle:Control in avoid:
				if obstacle.visible and obstacle.get_global_rect().grow(7.).intersects(rect):
					fits=false
					break
		if fits:
			for prev in placed:
				if prev.intersects(rect):
					fits=false
					break
		patch.visible=fits
		if fits:
			patch.position=rect.position
			placed.append(rect.grow(4.))
