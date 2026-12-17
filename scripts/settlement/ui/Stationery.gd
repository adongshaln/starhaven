extends Node2D

## Interior stationery is a non-interactive print layer. Kept out of containers'
## layout requests, with no textures or scene captures of another game's UI.
var tint:Color
var seam:Color
var headed:=true
var binding:=false
var depth:=6
var surface:Control
var band_height:=79.
var book:=false
var offset_page:=false
var edge_width:=3
var dark:=Color("#27375D")
var paper:=Color("#FFFEF9")
var glow:=Color("#F4F8FF")
var low:=Color("#CAD5F4")

func setup(host:Control,main:Color,detail:Color,heading:=true,holes:=false) -> void:
	tint=main
	seam=detail
	headed=heading
	binding=holes
	surface=host
	host.add_child(self)
	host.move_child(self,0)
	host.resized.connect(queue_redraw)

func _corner(fill:Color,r:int,edge:Color=Color.TRANSPARENT,stroke:=0,shadow:=0) -> StyleBoxFlat:
	var box:=StyleBoxFlat.new()
	box.bg_color=fill
	box.set_corner_radius_all(r)
	box.corner_detail=14
	box.set_border_width_all(stroke)
	box.border_color=edge
	if shadow>0:
		box.shadow_size=shadow
		box.shadow_color=Color(.071,.122,.294,.225)
		box.shadow_offset=Vector2(0,shadow*.6)
	return box

func _draw() -> void:
	var size:=surface.size
	if size.x<44 or size.y<44:return
	var area:=Rect2(Vector2.ZERO,size)
	var back:=_corner(low,33,Color(paper,.93),2,16)
	draw_style_box(back,Rect2(Vector2(0,depth),size))
	if offset_page:
		draw_set_transform(Vector2(.5*size.x,.5*size.y),-.031)
		draw_style_box(_corner(tint.lightened(.44),32,paper,3,10),Rect2(-size*.5,size))
		draw_set_transform(Vector2.ZERO)
	draw_style_box(_corner(paper,32,paper,2),area)
	if headed:
		var band:=_corner(tint,31)
		band.corner_radius_bottom_left=0
		band.corner_radius_bottom_right=0
		draw_style_box(band,Rect2(0,0,size.x,band_height))
		var top:=band_height-4.
		draw_rect(Rect2(0,top,size.x,4),Color(paper,.24))
		var x:=19.
		while x<size.x-22:
			draw_line(Vector2(x,top+4),Vector2(x+7,top),Color(paper,.87),5.,true)
			x+=19.
	else:
		# A folded-under page is visible along the outside edge.
		var lip:=_corner(Color(seam,.71),21)
		draw_style_box(lip,Rect2(size.x-25,19,9,size.y-38))
	if binding:
		for i in range(1,6):
			var y:=58.+(size.y-116.)*(i-1)*.25
			draw_circle(Vector2(16,y),6.5,Color(dark,.18),true,-1.,true)
			draw_circle(Vector2(16,y),4.7,dark,true,-1.,true)
			var loop:=Rect2(-6,y-4,24,8)
			draw_style_box(_corner(Color(dark,.33),4),Rect2(loop.position+Vector2(0,2),loop.size))
			draw_style_box(_corner(Color("#FACA69"),4,Color("#BC853A"),1),loop)
			draw_line(Vector2(-2,y-1),Vector2(13,y-1),Color("#FFECC2"),2.,true)
