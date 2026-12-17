extends RefCounted
## Machine-local display and reading preferences are independent of save slots.
## Apply exposure after evaluating the day curve, never cumulatively.
const FILE:="user://starhaven_display.cfg"
const DEFAULT:={"quality":1,"exposure":2,"motion":0,"weather":1,"pace":1,"fps":0}
const OPTIONS:={"quality":["省电","均衡","精细"],"exposure":["柔暗","偏暗","标准","偏亮","明亮"],
	"weather":["隐藏","显示"],"motion":["标准","减弱"],"fps":["跟随屏幕","60","30"],
	"pace":["慢","标准","快","整句"]}
const QUALITY_HELP:=["降低三维分辨率，保留日照、树影和窗灯。","双倍抗锯齿和环境遮蔽。","原分辨率，四倍抗锯齿和环境遮蔽。"]
const SPEED:=[21.,37.,62.,0.]
const BRIGHTNESS:=[.775,.887,1.,1.13,1.264]
var values:Dictionary=DEFAULT.duplicate()

func index(key:String) -> int:
	return values.get(key,-1)

func set_pick(key:String,i:int) -> bool:
	if key not in OPTIONS or i<0 or i>=OPTIONS[key].size():return false
	values[key]=i
	return true

func reset() -> void:
	values=DEFAULT.duplicate()

func read_from(path:=FILE) -> bool:
	reset()
	var cfg:=ConfigFile.new()
	if not FileAccess.file_exists(path) or cfg.load(path)!=OK:return false
	for key:String in DEFAULT:
		var v=cfg.get_value("screen",key,DEFAULT[key])
		if v is int:set_pick(key,v)
	return true

func write_to(path:=FILE) -> bool:
	var cfg:=ConfigFile.new()
	for key:String in DEFAULT:cfg.set_value("screen",key,values[key])
	return cfg.save(path)==OK

func less_motion() -> bool:
	return values.motion==1

func instant_text() -> bool:
	return values.pace==3

# Cap only the 3D buffer on Retina. CanvasItem UI and type stay at
# native resolution. Recalculate on resize, never oscillate frame-to-frame.
static func render_scale(pixels:Vector2i,q:int) -> float:
	if q==2 or pixels.x<=0 or pixels.y<=0:return 1.
	var budget:=1280.*800. if q==0 else 1680.*1050.
	return clampf(sqrt(budget/float(pixels.x*pixels.y)),.36,.776 if q==0 else 1.)

func resize(main:Viewport) -> void:
	if DisplayServer.get_name()=="headless":return
	# On macOS the viewport texture can report an extra backing-scale
	# multiple. The window has the actual output pixel dimensions.
	var pixels:Vector2i=main.size if main is Window else Vector2i(main.get_texture().get_size())
	var wanted:=render_scale(pixels,index("quality"))
	if not is_equal_approx(main.scaling_3d_scale,wanted):main.scaling_3d_scale=wanted

func apply(w) -> void:
	var q:=index("quality")
	var main:Viewport=w.get_viewport()
	if DisplayServer.get_name()!="headless":
		main.msaa_3d=[Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X][q]
		main.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA if q==0 else Viewport.SCREEN_SPACE_AA_DISABLED
		resize(main)
		Engine.max_fps=[0,60,30][index("fps")]
	var env:Environment=w.camera.environment
	env.ssao_enabled=q>0
	env.glow_enabled=true
	w._last_time_sample=-500.
	w._update_light()

func sample(env:Environment) -> void:
	env.tonemap_exposure*=BRIGHTNESS[values.exposure]
	if less_motion():env.glow_intensity*=.731
