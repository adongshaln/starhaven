extends SceneTree

## Import + headless coverage. All samples use a disposable, never saved town.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const SeasonDesk=preload("res://scripts/settlement/ui/SeasonUI.gd")
const World=preload("res://scripts/settlement/view/TownView.gd")
const Sim=preload("res://scripts/sim/LifeSimEngine.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const Terms=preload("res://scripts/settlement/Terms.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const Rail=preload("res://scripts/settlement/ui/AmountRail.gd")
const Dots=preload("res://scripts/settlement/ui/PageDots.gd")
const Chapter=preload("res://scripts/settlement/ui/Chapter.gd")
const Bag=preload("res://scripts/settlement/ui/Satchel.gd")
const River=preload("res://scripts/settlement/ui/RiverHUD.gd")
const Inventory=preload("res://scripts/settlement/ui/Storeroom.gd")
class Host extends Node:
	var audio_manager:=preload("res://scripts/settlement/Soundscape.gd").new()

var shell:Host
var sim:Sim
var w:World
var t:Town
var h:SeasonDesk
var failed:=0
var checks:=0
var touched:=[]
var screens:=0

func _initialize() -> void:
	run.call_deferred()

func verify(value:bool,title:String) -> void:
	checks+=1
	if not value:
		failed+=1
		printerr("FAIL ",title)

func frame(count:=4) -> void:
	for i in count:await process_frame

func controls() -> void:
	var rail:=Rail.new()
	root.add_child(rail)
	rail.changed.connect(func(amount:int):touched.append(amount))
	rail.setup(0,4,17)
	rail.set_amount(-4)
	for code in [KEY_LEFT,KEY_RIGHT,KEY_END,KEY_END,KEY_DOWN,KEY_HOME]:
		var ev:=InputEventKey.new()
		ev.keycode=code
		ev.pressed=true
		rail._gui_input(ev)
	verify(touched==[1,4,3,0],"slider limits, silent updates and keyboard increments")
	rail.setup(1,1,4)
	rail._apply_x(0.)
	verify(touched.size()==4,"single available amount")
	rail.free()
	var dots:=Dots.new()
	root.add_child(dots)
	dots.setup(3,-1,true)
	var dims:=dots.custom_minimum_size
	dots.select(10)
	verify(dims==dots.custom_minimum_size and dots._current==2,"stable paging dots")
	dots.free()
	var keys:={}
	for shelf:Array in Bag.SLOTS:
		verify(shelf.size()==12,"twelve slots per section")
		for slot:Array in shelf:
			verify(slot[0] not in keys and slot[0] in U.Copy.PAGES,"unique route "+slot[0])
			keys[slot[0]]=1
			verify(ResourceLoader.exists(w.art.asset_path(slot[1])),"icon "+slot[1])
	for chapter:Array in Chapter.SHELVES:
		for route:String in chapter:
			verify(not route.begins_with("ui_") and ResourceLoader.exists(w.art.asset_path(Chapter.icon(route))),"chapter "+route)
	for id:String in C.ITEMS:
		verify(id in Inventory.Notes.NOTES and ResourceLoader.exists(w.art.asset_path(Inventory.art(id))),"supply "+id)
	for id:String in C.WEATHER:
		verify(ResourceLoader.exists(w.art.asset_path("ui_"+id)),"weather "+id)
	for id:String in River.TOOLS.values():
		verify(ResourceLoader.exists(w.art.asset_path(id)),"hand tool "+id)

func begin(chapter:="") -> void:
	sim=Sim.new()
	root.add_child(sim)
	if chapter.is_empty():sim.begin_four_seasons(838293,"海风轻轻吹过的河湾小镇")
	else:verify(sim.load_from_file(Terms.file(chapter)),"sample "+chapter)
	t=sim.township

	t.book.unread.clear()
	t.book.current.clear()
	t.flags.term_hide=true
	w=World.new()
	root.add_child(w)
	w.setup(sim,null)
	shell=Host.new()
	root.add_child(shell)
	shell.audio_manager.auto_load_settings=false
	shell.add_child(shell.audio_manager)
	h=SeasonDesk.new()
	shell.add_child(h)
	h.setup(sim,w)
	h.speed=0.
	h.notices.hide()

func stop() -> void:
	shell.audio_manager.stop_all_and_release()
	shell.free()
	w.free()
	sim.free()
	await frame(3)

func validate(label:String) -> void:
	screens+=1
	if not h.shade.visible or not is_instance_valid(h.modal_panel):
		verify(false,"no modal "+label)
		return
	var bounds:=Rect2(Vector2.ZERO,h.root.size).grow(2.)
	var rect:=h.modal_panel.get_global_rect()
	verify(bounds.encloses(rect),"%s   sheet %s in %s"%[label,rect,bounds])
	if is_instance_valid(h.scroll_area) and is_instance_valid(h.body):
		var delta:=h.body.size.x-h.scroll_area.size.x
		verify(delta<=1.,"horizontal clipping %s   %.1f px"%[label,delta])
		verify(h.scroll_area.size.y>=60,"missing scroll area "+label)

func page(id:String,args:Dictionary={}) -> void:
	h.close()
	h.visit_ui(id,args)
	await frame()
	validate(id+" "+str(args).left(64))

func new_garden() -> void:
	await page("farmland")
	verify(t.items.loam==C.START_LOAM,"loam on first entry")
	var before:=[t.day,t.minute,t.points,t.items.duplicate(true),t.farm.save(),t.layout.save(),t.staff.orders.duplicate(true)]
	await page("outline",{"group":"garden"})
	var register:=h.works_pages.register
	verify(register.section==1 and register.selected.empty.size()==6,"starting group has six available slots")
	await frame(6)
	var camera_target:=w._target
	var survey:=register.inset
	for id:String in register.selected.ids:
		var cell:=Town.Board.bounds(t.layout.pieces[id]).get_center()
		verify(survey.at(survey.screen(cell))==id,"survey points to "+id)
	register._selected_area(["plot3","plot4"])
	await frame()
	validate("review selected plots")
	verify(register.live_sheet.ok and register.ordered.size()==2,"do not auto-commit")
	h.back()
	await frame()
	register._category(2)
	await frame(7)
	validate("paving")
	verify(register.selected.ids.size()==180 and w._target==camera_target,"map does not move the camera")
	survey=register.inset
	for id:String in register.selected.ids:
		var cell:=Town.Board.bounds(t.layout.pieces[id]).position
		verify(survey.at(survey.screen(cell))==id,"exact tile "+id)
	var keys:Array=register.selected.ids.duplicate()
	register._ask("all")
	await frame()
	validate("check all roads")
	verify(register.ordered==keys and register.live_sheet.meters==45.,"batch estimate")
	await page("north")
	var atlas:=h.works_pages.atlas
	verify(atlas.grid_buttons.size()==24,"24 northern parcels")
	atlas._map_key(KEY_UP)
	atlas._map_key(KEY_ENTER)
	await frame()
	validate("northern site without the well")
	verify(h.mode=="lot" and atlas.focus==6 and atlas.accept.disabled,"directional atlas navigation")
	atlas._lot_key(KEY_RIGHT)
	await frame()
	validate("spaced sample")
	verify(atlas.method=="spaced" and atlas.details.sites.size()==16,"actual spaced model addresses")
	atlas._lot_key(KEY_RIGHT)
	await frame()
	validate("blank sample")
	verify(atlas.method=="blank" and atlas.cost.wood==2 and not atlas.details.sites,"discount reserved for manual clearing")
	await page("farmland",{"step":"convert"})
	await page("farmland",{"step":"buy"})
	await page("farms")
	var listing:=h.farm_pages.directory
	verify(listing.counts==[1,1,0,1,1,1] and listing.active[0].dry_id=="plot2","new farm filters")
	listing.key(KEY_RIGHT)
	listing.key(KEY_RIGHT)
	await frame()
	validate("no northern beds yet")
	verify(listing.active.is_empty(),"north stays empty until unlocked")
	await page("farms",{"tab":5,"group":"garden"})
	verify(listing.active.size()==1,"empty filter finds the starting garden")
	if not listing.active.is_empty():
		var entry:Dictionary=listing.active[0]
		var id:String=entry.empty_id
		verify(entry.sowable>0 and id in t.farm.plots,"empty filter has a valid target")
		if id in t.farm.plots:
			verify(t.farm.plots[id].crop=="" and not t.farm.plots[id].locked and not t.staff.field_locked(id),"target is an available empty bed")
		var field_button:Button
		for node in h.body.find_children("*","Button",true,false):
			if node.text=="田况":
				field_button=node
				break
		verify(is_instance_valid(field_button),"empty-filter card exposes field details")
		if is_instance_valid(field_button):
			field_button.pressed.emit()
			await frame()
			validate("field details from the empty filter")
			verify(h.farm_pages.fields.current==id,"field details prefer an empty bed to a dry crop")
	verify([t.day,t.minute,t.points,t.items,t.farm.save(),t.layout.save(),t.staff.orders]==before,"empty filter and navigation leave the town untouched")
	await page("irrigation")
	var supply:=h.farm_pages.supply
	verify(supply.hand==["plot2"] and supply.labels.plot1=="待收" and supply.labels.plot4=="空畦","water forecast distinguishes trials, empty beds and actual jobs")
	supply.key(KEY_RIGHT)
	await frame()
	validate("no sprinkler equipment")
	supply.key(KEY_RIGHT)
	await frame()
	validate("inspect all costs")
	verify(supply._destination("spray8")=="" and supply._destination("spray4")=="garden","filter compatible areas")
	await page("mines",{"route":"soil"})
	verify(h.mines.estimate.minutes==75 and h.mines.trip.disabled and h.mines.estimate.items.loam==6,"early route previews despite locked mine")
	h.mines.key(KEY_E)
	await frame()
	verify(h.mines.vein=="iron" and t.mine.is_empty(),"inspect iron without departure")
	h.mines.key(KEY_RIGHT)
	await frame()
	h.mines.key(KEY_Q)
	await frame()
	validate("two-batch furnace")
	verify(h.mines.lots==2 and h.mines.tab==1,"forge count and recipe preview")
	await page("field",{"priority":"dry"})
	var book:=h.farm_pages.fields
	verify(book.current=="plot2","lead with a planted dry bed")
	book._preset("只选缺水")
	await frame()
	validate("jump to one dry bed")
	verify(book.current=="plot2" and not t.farm.plots.plot2.wet,"inspection stays on a single bed and spends no water")
	verify(not book.key(KEY_SPACE) and not book.key(KEY_R),"removed group commands cannot start work")
	await page("duty",{"tab":1})
	h.duty._all(false)
	verify(h.duty.approve.disabled and h.duty.report.text.contains("0 班"),"empty suggestion cannot be submitted")
	h.duty._choose(0)
	verify(not h.duty.approve.disabled and h.duty.report.text.contains("1 人"),"count only enabled students")
	await page("duty",{"tab":0})
	await page("morning")
	await page("rest")
	await page("kitchen")
	h.close()
	h.action_kind="water"
	h.river.lens.toggle()
	await frame()
	verify(h.river.lens.active and h.river.lens.sites.size()==6 and h.river.lens.counts.slice(0,3)==[1,1,3],"actual occupancy in field mode")
	h.river.lens._choose(0)
	verify(h.river.lens.focus=="plot2","dry filter")
	h._click("plot2")
	await frame()
	verify(h.mode=="field" and not t.farm.plots.plot2.wet,"inspection never waters a crop")
	h.close()
	h.river.lens.stop()
	verify(h.action_kind=="water","restore held tool")
	h.action_kind="smart"
	h.works_pages.yard._locate(true)
	await frame(6)
	var ruler=h._controller
	verify(h.mode=="planning" and ruler.confirm.disabled and ruler.validation.survey_ok,"reserve a real extra parcel even when missing materials")
	ruler._look_ahead()
	await frame()
	verify(ruler.validation.taps.covered.size()==2 and ruler.estimate.visible,"preview small sprinkler takeoffs before buying")
	ruler._look_ahead()
	verify(ruler.measurements.position.y>=0,"survey card fits on the first frame")
	ruler._resize_field(0,1)
	ruler.rotate()
	verify(ruler.draft.cols==3 and ruler.ruler.labels[1].text=="18 格","rotated plot ruler")
	ruler._change_type()
	await frame()
	verify(ruler.draft.kind=="soil" and ruler.summary_cost().loam==6,"switch to raised frame")
	ruler.cancel()
	var after:=[t.day,t.minute,t.points,t.items.duplicate(true),t.farm.save(),t.layout.save(),t.staff.orders.duplicate(true)]
	verify(before==after,"inspecting is free, including cancel and a dry-bed filter")
	verify(t.retrofit_fields("garden").ok,"retrofit with growing plants")
	await frame()
	w.update_layout()
	verify(w.gear.has_node("FieldPerimeter"),"real fences in scene")
	var gatekeeper=w.farm_gates
	verify(not gatekeeper.leaves.is_empty(),"rendered gate leaves")
	if not gatekeeper.leaves.is_empty():
		var gate:Dictionary=gatekeeper.leaves[0]
		gatekeeper.detect(PackedVector3Array(),Vector3.INF)
		gatekeeper.animate(0.,true)
		var closed:=w.Rails.transform(gate)
		gatekeeper.detect(PackedVector3Array([gate.center]),Vector3.INF)
		gatekeeper.animate(.15,false)
		verify(is_equal_approx(gate.amount,.5),"moving gate opens halfway in 0.15 s")
		gatekeeper.animate(-2.,false)
		verify(is_equal_approx(gate.amount,.5),"negative elapsed time")
		gatekeeper.animate(.15,false)
		var opened:=w.Rails.transform(gate)
		var hinge:=Vector3(-.5,0.,0.)
		verify((closed*hinge).distance_to(opened*hinge)<.001 and closed.origin.distance_to(opened.origin)>.2,"hinge stays fixed")
		gatekeeper.detect(PackedVector3Array(),Vector3.INF)
		gatekeeper.animate(.25,false)
		verify(is_equal_approx(gate.amount,.5),"moving gate closes in 0.5 s")
		gatekeeper.animate(.0,true)
		verify(gate.amount==.0,"reduced motion")
	var wet:Node3D=w._bed_nodes.plot0
	var valid_soil:=false
	for mesh:MeshInstance3D in wet.find_children("*","MeshInstance3D",true,false):
		for i in mesh.mesh.get_surface_count():
			var mat=mesh.get_active_material(i)
			if mat is StandardMaterial3D and mat.resource_name=="WetLoam":valid_soil=mat.vertex_color_use_as_albedo
	verify(valid_soil,"wet earth uses vertex pigment")
	t.flags.offered=1
	t.points=120
	verify(t.build("kitchen").ok,"real kitchen")
	t.farm.deposit("carrot",3)
	t.items.bread=1
	await page("kitchen",{"guide":"carrot"})
	var panel:=h.farm_pages.supper
	panel.key(KEY_RIGHT)
	panel.key(KEY_LEFT)
	verify(panel.selected=="carrot" and not panel.rich.disabled and not panel.ordinary.disabled and t.farm.quantity("carrot")==3,"no cooking until confirmed")
	await page("tasks",{"tab":1})
	verify(h.journal_pages.notices.index==0 and not t.tasks.accepted,"reading does not sign")
	h.journal_pages._accept("W01")
	await frame()
	validate("commission")
	verify("W01" in t.tasks.accepted and h.mode=="request","accepted once")
	h.journal_pages._pin("W01")
	h.close()
	h.refresh()
	verify(h.pinned.code=="W01" and h.stage_label.text.contains("置顶"),"deadline visible on HUD")
	h._follow()
	await frame()
	verify(h.mode=="request","bookmark reopens the request")
	h.journal_pages._contribute("W01",false,false)
	await frame()
	h.refresh()
	verify(h.pinned.code=="" and t.farm.quantity("carrot")==1,"completed request clears HUD and charges once")
	await page("tasks",{"tab":4})
	verify(h.journal_pages.notices.entries.size()==1,"one personal reply")

func run() -> void:
	root.size=Vector2i(1280,800)
	begin()
	await frame()
	controls()
	await new_garden()
	h.close()
	for who:String in C.STUDENTS:
		if who not in t.staff.roster:
			sim.ensure_student_resident(who)
			t.staff.enroll(who)
	t.layout.set_piece("dorm",t.layout.candidate("dorm"))
	t.built.dorm=1
	t.modules.beds=4
	verify(t.city.plan(t).homes.dorm.people.size()==10,"full dorm")
	await page("city",{"tab":2,"who":t.staff.roster.back()})
	# The flower shop belongs in facility management but supplies no seats.
	var shop:=t.layout.uid()
	t.layout.set_piece(shop,t.city.candidate(t,"flower_shop"))
	await page("property",{"id":shop})
	await page("city",{"tab":3})
	var listed:=false
	for caption:Label in h.body.find_children("*","Label",true,false):
		if caption.text.begins_with(C.name_of("flower_shop")):listed=true
	verify(listed and not t.city.plan(t).venues.has(shop),"passive facility is listed without a seat allocation")
	await stop()
	begin()
	await frame()
	await page("satchel")
	verify(h.satchel.section==0,"start in school")
	h.satchel.key(KEY_E)
	h.satchel.key(KEY_RIGHT)
	h.satchel.key(KEY_ENTER)
	await frame()
	verify(h.mode=="tools","pocket to tools")
	h.back()
	await frame()
	verify(h.mode=="satchel" and h.satchel.section==1 and h.satchel.selected==1,"back to selected tool")
	h.satchel.key(KEY_5)
	verify(h.mode=="satchel","unbound key does not consume an action")
	await page("tools")
	h.farm_pages.picker.key(KEY_5)
	verify(h.mode=="" and h.action_kind=="look","key 5 means inspect everywhere")
	await page("seeds")
	var picker:=h.farm_pages.picker
	verify("pumpkin" not in picker.tray.ids,"default list shows suitable seeds")
	picker._toggle_seeds(true)
	await frame()
	verify("pumpkin" in picker.tray.ids,"catalog also offers a complete list")
	picker.tray.choose("pumpkin")
	verify(picker.tray.current=="pumpkin" and picker.accept.disabled,"unavailable seed remains inspectable")
	await page("build")
	for tab in [0,1,2,3]:await page("city",{"tab":tab})
	await page("city",{"tab":2,"who":t.staff.roster[0]})
	for kind in C.BLOCKS:await page("city",{"tab":1,"kind":kind})
	await page("build")
	verify(h.works_pages.catalogue.primary.disabled,"no construction before first offering")
	await page("pupils")
	verify(t.invite_capacity()==4,"starting capacity")
	await page("pupils",{"invite":true})
	await page("calendar")
	var date:=t.day
	var minute:=t.minute
	h.journal_pages.almanac.key(KEY_RIGHT)
	verify(t.day==date and t.minute==minute,"viewing dates has no cost")
	verify(h.journal_pages.almanac._weather(t.day+2)=="","no forecast leaked")
	t.farm.deposit("wheat",14)
	t.farm.deposit("wheat",3,1)
	t.farm.deposit("wheat",6,2)
	await page("altar")
	await page("altar",{"items":true})
	await page("sale",{"crop":"wheat","reserve":true})
	h.farm_pages.offering._adjust(6)
	verify(t.farm.available("wheat")==23,"preview only")
	h.farm_pages.offering._submit()
	await frame()
	verify(t.farm.available("wheat")==17,"reserve on confirmation")
	await page("sale",{"crop":"wheat"})
	var sale:=h.farm_pages.offering
	sale._adjust(10)
	sale._quality()
	var actual:=int(t.farm.quote("wheat",10,true).payment)
	verify(t.points==0 and sale.accept.text.contains(str(actual)),"preview is based on inventory quote")
	sale._submit()
	verify(t.points==actual and t.farm.quantity("wheat")==13,"payment matches")
	await walk("")
	await stop()
	begin("campus")
	await frame()
	await walk("campus")
	await construction()
	await stop()
	print("PASS" if failed==0 else "FAIL"," Breeze UI　",checks," checks　",screens," pages　",failed," errors")
	quit(0 if not failed else 1)

func construction() -> void:
	var stock:=[t.day,t.minute,t.points,t.items.wood,t.items.stone,t.items.loam]
	verify(t.reclaim(3,0,true,true).ok,"available D1 in chapter")
	const TARGET="field:3"
	await page("projects",{"focus":TARGET})
	await page("lot",{"lot":3})
	await page("staff",{"job":"construct","target":TARGET})
	for who:String in t.staff.roster.slice(0,2):
		var edit:={"id":who,"day":t.day,"half":0,"job":"construct","target":TARGET}
		h.visit_ui("shift",edit)
		await frame()
		validate("two builders "+who)
		h.school_pages._assign(who,t.day,0,edit)
		await frame()
		validate("return after assigning "+who)
		var open:bool=who==t.staff.roster[0]
		verify(h.mode=="staff" and h.here.args.get("target","")==(TARGET if open else ""),"keep target until staffed")
	await page("projects",{"focus":TARGET})
	await page("lot",{"lot":3})
	verify(t.cancel_project(TARGET).ok,"both reservations cancellable")
	verify(t.staff.orders.is_empty() and stock==[t.day,t.minute,t.points,t.items.wood,t.items.stone,t.items.loam],"refund before work")

func walk(chapter:String) -> void:
	var clock:=[t.day,t.minute,t.points,t.joy,t.score,t.farm.count(),t.farm.selected,t.staff.orders.duplicate(true)]
	for i in Bag.SLOTS.size():
		await page("satchel",{"tab":i})
		for slot:Array in Bag.SLOTS[i]:
			var route:String=slot[0]
			if route in ["camera","follow"]:continue
			await page(route)
			if chapter!="":await tabs(route)
	for route in ["farms","farmland","morning","rest","stored","decor","outline","academy","practicum","log","outlook","mines","festivals","orders","audio","picture","snapshot","routine","updates","preserves","programs","jukebox"]:
		await page(route)
		if chapter!="" and route not in ["stored","decor","outline"]:await tabs(route)
	if chapter=="campus":
		await page("lot",{"lot":0})
		var display:=h.works_pages.atlas.details
		verify(display.sites.size()==t.farm.members("n0").size(),"current northern model")
		for id:String in display.sites:
			verify(display.sites[id]==t.layout.pieces[id],"actual layout "+id)
		var atlas:=h.works_pages.atlas
		var original_angle:=display.yaw
		for angle in [-1.93,-.44,.0,1.41,3.47,5.17]:
			display.yaw=angle
			display._shot()
			for id:String in display.sites:
				verify(display.at(display.center(id))==id,"rotation preserves "+id)
		verify(display.at(Vector2(-1,1))=="","margin is not a bed")
		display.bed_picked.emit("n0_9")
		await frame()
		validate("bed ten")
		verify(display.chosen=="n0_9" and atlas.legend.text.contains("10 号畦"),"selected model details")
		atlas._lot_key(KEY_RIGHT)
		verify(display.chosen=="n0_10","cycle to next plot")
		atlas._lot_key(KEY_ENTER)
		await frame()
		validate("from sample to form")
		verify(h.farm_pages.fields.current=="n0_10","form follows physical selection")
		var sheet:=h.farm_pages.fields
		verify(not sheet.key(KEY_R) and sheet.current=="n0_10","field UI preserves the bed, without row work")
		h.back()
		await frame()
		validate("back to the rotated model")
		verify(atlas.details.chosen=="n0_10" and not is_equal_approx(atlas.details.yaw,original_angle),"back to the same plot and angle")
		for i in 5:await page("outline",{"section":i})
		await page("farms",{"group":"n9"})
		var directory:=h.farm_pages.directory
		verify(directory.page==1 and directory.active.size()==12,"focus late-game second page")
		directory.key(KEY_Q)
		await frame()
		validate("previous six farms")
		verify(directory.page==0,"page navigation")
		var original:=t.office.save()
		await page("office",{"focus":"n9"})
		var office:=h.office_pages
		verify(office.order.size()==12 and office.page==1 and office.focus=="n9","office focuses occupied farms")
		office._edit({"scope":2})
		await frame()
		verify(office.order.size()==10 and office.focus=="n9","north filter")
		office._each("rotate")
		await frame()
		office._edit({"scope":1})
		await frame()
		office._each("")
		await frame()
		verify(office.cfg.groups.size()==10 and office.cfg.groups.n9.mode=="rotate","all actions respect scope")
		office.key(KEY_RIGHT)
		await frame()
		validate("choose volunteers")
		office.key(KEY_E)
		await frame()
		validate("second crew page")
		office._set_option("days",7)
		office.key(KEY_RIGHT)
		await frame()
		validate("shift forecast")
		verify(office.notes.ok and office.tab==2,"preview data")
		office.key(KEY_E)
		await frame()
		validate("tomorrow's forecast")
		if office.notes.ok and office.notes.days[0].duties:
			office._open_detail(office.notes.days[0].duties[0])
			await frame()
			validate("shift details")
			h.back()
			await frame()
			verify(office.tab==2 and office.cfg.groups.size()==10,"forecast editing preserves selections")
		verify(t.office.save()==original,"opening the office cannot book or change shifts")
		await page("irrigation",{"group":"n0"})
		await tabs("irrigation")
		await page("irrigation",{"group":"glass"})
		await tabs("irrigation")
	for who in [t.staff.roster.front(),t.staff.roster.back()]:
		for route in ["student","bond","wellbeing"]:
			await page(route,{"id":who})
		var next:=t.staff.next_slot(t)
		await page("shift",{"id":who,"day":next.x,"half":next.y})
		await tabs("shift")
	for filter_by in [1,2]:
		await page("staff",{"visible":filter_by})
	for index in 4:
		await page("altar",{"items":true,"type":index})
	for index in 3:await page("build",{"tab":index})
	h.close()
	verify(clock==[t.day,t.minute,t.points,t.joy,t.score,t.farm.count(),t.farm.selected,t.staff.orders],"inspecting pages did not spend points, change a shift or advance time "+chapter)

func tabs(origin:String) -> void:
	if not is_instance_valid(h.tabs) or not h.tabs.is_visible_in_tree():return
	var count:=h.tabs.get_child_count()
	for i in count:
		if not is_instance_valid(h.tabs) or not h.tabs.is_visible_in_tree() or h.mode!=origin or h.tabs.get_child_count()!=count:return
		var button:=h.tabs.get_child(i) as Button
		if button==null or button.disabled:continue
		var header:=button.text
		button.pressed.emit()
		await frame()
		validate(origin+"/"+header)
