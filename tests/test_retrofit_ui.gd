extends SceneTree

## Headless UI regression suite for mixed-ground per-plot retrofit & 3D diorama.
const SeasonDesk=preload("res://scripts/settlement/ui/SeasonUI.gd")
const World=preload("res://scripts/settlement/view/TownView.gd")
const Sim=preload("res://scripts/sim/LifeSimEngine.gd")
const Town=preload("res://scripts/settlement/Town.gd")
const B=preload("res://scripts/settlement/SiteBoard.gd")
const Farm=preload("res://scripts/settlement/Cropland.gd")
const Rails=preload("res://scripts/settlement/view/FarmRails.gd")

class Host extends Node:
	var audio_manager:=preload("res://scripts/settlement/Soundscape.gd").new()

var shell:Host
var sim:Sim
var w:World
var t:Town
var h:SeasonDesk
var failed:=0
var checks:=0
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

func begin() -> void:
	sim=Sim.new()
	root.add_child(sim)
	sim.begin_four_seasons(91731,"混合地面改造测试")
	t=sim.township
	sim.valley_active=true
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

func _mouse_btn(disp,pos:Vector2,pressed:bool,dbl:=false) -> void:
	var ev:=InputEventMouseButton.new()
	ev.button_index=MOUSE_BUTTON_LEFT
	ev.position=pos
	ev.pressed=pressed
	ev.double_click=dbl
	ev.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
	disp._gui_input(ev)

func click_diorama(disp,pos:Vector2) -> void:
	_mouse_btn(disp,pos,true,false)
	_mouse_btn(disp,pos,false,false)

func double_click_diorama(disp,pos:Vector2) -> void:
	# Authentic 4-event OS double-click sequence: press1 -> release1 -> press2(double_click=true) -> release2
	_mouse_btn(disp,pos,true,false)
	_mouse_btn(disp,pos,false,false)
	_mouse_btn(disp,pos,true,true)
	_mouse_btn(disp,pos,false,false)

func drag_diorama(disp,from_pos:Vector2,delta:Vector2) -> void:
	_mouse_btn(disp,from_pos,true,false)
	var mv:=InputEventMouseMotion.new()
	mv.position=from_pos+delta
	mv.relative=delta
	mv.button_mask=MOUSE_BUTTON_MASK_LEFT
	disp._gui_input(mv)
	_mouse_btn(disp,from_pos+delta,false,false)

func page(id:String,args:Dictionary={}) -> void:
	h.close()
	h.visit_ui(id,args)
	await frame()
	validate(id+" "+str(args).left(64))

func boost() -> void:
	t.flags.offered=1
	t.flags.copper=1
	t.harvests=1
	t.joy=82
	t.points=100000
	for k in t.items:t.items[k]=500

func build_now(key:String) -> void:
	verify(t.build(key).ok,"build "+key)
	if key in t.projects:
		t.projects[key].remaining=0
		verify(t.complete_project(key).ok,"complete "+key)

func test_garden_mixed() -> void:
	begin()
	await frame()
	t.points=100
	# Remove empty plot3, pave one cell under it, and move the raised frame back.
	var p3_site:Dictionary=t.layout.pieces.plot3.duplicate(true)
	var p3_pos:=B.bounds(p3_site).position
	verify(t.remove("plot3").ok,"remove empty plot3")
	verify(t.decorate(B.make("tile",B.HOME,p3_pos)).ok,"pave under plot3")
	verify(t.move("plot3",p3_site).ok,"restore raised frame plot3 over paving")
	await page("farmland",{"group":"garden"})
	var buttons:=h.body.find_children("*","Button",true,false)
	var convert_btn:Button=null
	for b:Button in buttons:
		if b.text=="原地改造":convert_btn=b
	verify(convert_btn!=null and not convert_btn.disabled,"main farmland enables mixed retrofit")
	var labels:=h.body.find_children("*","Label",true,false)
	var has_kept_note:=false
	for l:Label in labels:
		if l.text.contains("另有 1 畦保留预制框"):has_kept_note=true
	verify(has_kept_note,"main farmland mentions kept frames")

	await page("farmland",{"group":"garden","step":"convert"})
	var yard=h.works_pages.yard
	verify(yard.retrofit_plan_data.ok,"plan ok on mixed garden")
	verify(yard.retrofit_plan_data.ready.size()==5 and yard.retrofit_plan_data.kept==["plot3"],"plan identifies 5 ready and plot3 kept")
	verify(yard.retrofit_selected==["plot0","plot1","plot2","plot4","plot5"],"ready beds checked by default")

	var disp=yard.retrofit_display
	verify(disp.sites.size()==6,"diorama shows all 6 garden beds")
	verify(disp.materials.get("plot0","")=="field_wet","plot0 previewed as wet earth")
	verify(disp.materials.get("plot3","")=="soil","plot3 kept as dry prefab frame")
	verify(disp.crops.get("plot0","")=="wheat","plot0 wheat crop rendered")
	verify(disp.crops.get("plot1","")=="carrot_young","plot1 carrot crop rendered")
	verify(disp.crops.get("plot2","")=="sprout","plot2 sprout rendered")
	verify(disp.fence_count>0 and disp.gate_count>0,"after view spawns real fences and gates")
	verify(disp.paving_count>0,"paving tiles around/under beds rendered")
	verify(yard.retrofit_stats.text.contains("改后围栏"),"stats label shows after perspective")
	verify(yard.retrofit_confirm_btn.text.begins_with("确认改造") and yard.retrofit_confirm_btn.text.contains("5"),"confirm button prefix and count")
	verify(not yard.retrofit_confirm_btn.disabled,"confirm enabled when 5 selected")

	# 3D hit-testing across all garden beds
	for id:String in disp.sites:
		verify(disp.at(disp.center(id))==id,"diorama raypick matches "+id)

	# Preserve camera yaw/pitch when toggling between compare views
	disp.yaw=1.18
	disp.pitch=0.52
	disp._shot()
	yard._set_retrofit_compare("current")
	await frame(2)
	verify(yard.retrofit_compare=="current","switched to current view")
	verify(is_equal_approx(disp.yaw,1.18) and is_equal_approx(disp.pitch,0.52),"current toggle preserves camera angle")
	verify(disp.fence_count==0 and disp.gate_count==0,"current view has no fences yet")
	verify(disp.materials.get("plot0","")=="watered","current view shows plot0 as prefab frame")
	verify(yard.retrofit_stats.text.contains("对比现场"),"stats label shows current perspective")
	for id:String in disp.sites:
		verify(disp.at(disp.center(id))==id,"rotated raypick still matches "+id)

	yard._set_retrofit_compare("after")
	await frame(2)
	verify(is_equal_approx(disp.yaw,1.18) and is_equal_approx(disp.pitch,0.52),"after toggle preserves camera angle")
	verify(disp.fence_count>0 and disp.materials.get("plot0","")=="field_wet","after view restored")

	# Regression for 0.17 double-click view reset bug with real InputEvents:
	# Clear -> click plot0 -> drag across diorama (must not toggle) -> double-click plot1 / plot0 / plot3 / margin (must keep selected==["plot0"])
	yard._select_all_retrofit(false)
	await frame(2)
	verify(yard.retrofit_selected.is_empty(),"cleared selection before real input regression")
	click_diorama(disp,disp.center("plot0"))
	await frame(2)
	verify(yard.retrofit_selected==["plot0"],"real single click selects plot0")

	var before_yaw:float=disp.yaw
	var before_pitch:float=disp.pitch
	drag_diorama(disp,disp.center("plot1"),Vector2(28.,12.))
	await frame(2)
	verify(not is_equal_approx(disp.yaw,before_yaw) or not is_equal_approx(disp.pitch,before_pitch),"real drag rotates diorama")
	verify(yard.retrofit_selected==["plot0"],"real drag never changes selection")

	# Double-click ANOTHER ready bed (plot1): camera resets to default, selection MUST remain ["plot0"]!
	double_click_diorama(disp,disp.center("plot1"))
	await frame(2)
	verify(is_equal_approx(disp.yaw,-0.42) and is_equal_approx(disp.pitch,0.73),"double-click on another bed resets camera")
	verify(yard.retrofit_selected==["plot0"],"double-click on another bed preserves single selection")

	# Double-click the SAME selected bed (plot0): camera resets cleanly, selection stays ["plot0"]!
	drag_diorama(disp,disp.center("plot2"),Vector2(-24.,-10.))
	await frame(2)
	double_click_diorama(disp,disp.center("plot0"))
	await frame(2)
	verify(is_equal_approx(disp.yaw,-0.42) and is_equal_approx(disp.pitch,0.73),"double-click on selected bed resets camera")
	verify(yard.retrofit_selected==["plot0"],"double-click on selected bed preserves selection")

	# Double-click kept bed (plot3) and empty margin
	drag_diorama(disp,disp.center("plot4"),Vector2(20.,8.))
	await frame(2)
	double_click_diorama(disp,disp.center("plot3"))
	await frame(2)
	verify(is_equal_approx(disp.yaw,-0.42) and is_equal_approx(disp.pitch,0.73),"double-click on kept bed resets camera")
	verify(yard.retrofit_selected==["plot0"],"double-click on kept bed preserves selection")
	double_click_diorama(disp,Vector2(4.,4.))
	await frame(2)
	verify(yard.retrofit_selected==["plot0"],"double-click on empty margin preserves selection")

	# Re-select all ready, then test single real click toggle on plot0 & kept plot3
	yard._select_all_retrofit(true)
	await frame(2)
	click_diorama(disp,disp.center("plot0"))
	await frame(2)
	verify("plot0" not in yard.retrofit_selected and yard.retrofit_selected.size()==4,"picking ready bed toggles it off")
	verify(disp.chosen=="plot0" and disp.pin.visible,"pin marks picked bed")
	verify(disp.materials.get("plot0","")=="watered","unchecked plot0 shows as frame in after preview")
	verify(yard.retrofit_focus.text.contains("第 1 号畦"),"focus label shows bed 1 status")
	verify(yard.retrofit_summary.text.contains("4 / 5"),"summary reflects 4/5 selected")
	verify(yard.retrofit_confirm_btn.text.contains("4"),"confirm button reflects 4 beds")

	click_diorama(disp,disp.center("plot3"))
	await frame(2)
	verify("plot3" not in yard.retrofit_selected,"kept bed cannot be selected")
	verify(disp.chosen=="plot3" and yard.retrofit_focus.text.contains("第 4 号畦") and yard.retrofit_focus.text.contains("石板铺装"),"focus label shows kept reason for plot3")

	# Check copy polish: natural state text, Chinese punctuation, no [] / ； / ： / module counts
	verify(not yard.retrofit_bed_buttons["plot1"].text.contains("[") and not yard.retrofit_bed_buttons["plot1"].text.contains("]"),"no square brackets on bed toggle text")
	verify(yard.retrofit_bed_buttons["plot1"].text.contains("拆框围栏") and yard.retrofit_bed_buttons["plot0"].text.contains("保留预制"),"natural status labels on bed buttons")
	for l:Node in h.modal_panel.find_children("*","Label",true,false):
		var txt:String=(l as Label).text
		verify(not txt.contains("；") and not txt.contains("："),"no semicolons or colons in retrofit label: "+txt)
	verify(not yard.retrofit_stats.text.contains("围栏 ") and not yard.retrofit_stats.text.contains("门 "),"stats omit internal fence/gate counts")

	# Clear all and select all
	yard._select_all_retrofit(false)
	await frame(2)
	verify(yard.retrofit_selected.is_empty() and yard.retrofit_confirm_btn.disabled,"empty selection disables confirm")
	verify(disp.fence_count==0 and disp.gate_count==0,"zero selected means zero fences in preview")

	# Single-bed selection works!
	yard._toggle_retrofit_bed("plot0")
	await frame(2)
	verify(yard.retrofit_selected==["plot0"] and not yard.retrofit_confirm_btn.disabled,"single-bed retrofit allowed in UI")
	verify(disp.fence_count>0 and disp.gate_count>0,"single bed produces fence perimeter")

	# Restore all ready, then test stale ground detection on _convert()
	yard._select_all_retrofit(true)
	await frame(2)
	var p4_pos:=B.bounds(t.layout.pieces.plot4).position
	t.layout.set_piece(t.layout.uid(),B.make("tile",B.HOME,p4_pos))
	yard._convert()
	await frame()
	verify(not t.layout.pieces.plot0.get("earth",false) and not t.layout.pieces.plot4.get("earth",false),"stale convert aborts atomically")
	verify(h.notices.visible,"stale convert shows warning toast")
	verify(h.mode=="farmland" and h.here.args.get("step","")=="convert","stale convert refreshes modal")
	validate("refreshed stale convert modal")
	verify(yard.retrofit_plan_data.kept==["plot3","plot4"],"refreshed plan includes plot4 in kept")
	verify("plot4" not in yard.retrofit_selected and yard.retrofit_selected.size()==4,"refreshed selection drops newly paved plot4")

	# Uncheck plot5 so only 3 beds are retrofitted (plot0, plot1, plot2)
	yard._toggle_retrofit_bed("plot5")
	await frame(2)
	verify(yard.retrofit_selected==["plot0","plot1","plot2"],"3 beds selected for partial retrofit")
	yard._convert()
	await frame()
	verify(h.mode=="","successful convert closes modal")
	verify(t.layout.pieces.plot0.get("earth",false) and t.layout.pieces.plot1.get("earth",false) and t.layout.pieces.plot2.get("earth",false),"selected beds became earth")
	verify(not t.layout.pieces.plot3.get("earth",false) and not t.layout.pieces.plot4.get("earth",false) and not t.layout.pieces.plot5.get("earth",false),"unselected and kept beds stayed frames")
	verify(t.farm.plots.plot0.crop=="wheat" and t.farm.plots.plot0.ready,"crops preserved after partial UI retrofit")
	verify(w.gear.has_node("FieldPerimeter") and not w.farm_gates.leaves.is_empty(),"world scene spawned real fences and gates")

	# Reopen when only 1 convertible bed (plot5) remains alongside earth & kept beds!
	await page("farmland",{"group":"garden","step":"convert"})
	verify(yard.retrofit_plan_data.ok and yard.retrofit_plan_data.ready==["plot5"],"1 remaining bed can still open convert UI")
	verify(yard.retrofit_plan_data.earth.size()==3 and yard.retrofit_plan_data.kept.size()==2,"plan classifies earth, kept, and 1 ready")
	validate("single remaining ready bed convert modal")
	yard._convert()
	await frame()
	verify(t.layout.pieces.plot5.get("earth",false),"single remaining bed retrofitted")

	# Reopen when no ready beds remain -> clean fallback message
	await page("farmland",{"group":"garden","step":"convert"})
	verify(not yard.retrofit_plan_data.ok,"no ready beds left")
	await stop()

func test_north_and_bank_diorama() -> void:
	begin()
	await frame()
	boost()
	build_now("kitchen")
	build_now("well")
	verify(t.reclaim(0,0,false,true).ok,"reclaim lot 0")
	t.projects["field:0"].remaining=0
	verify(t.complete_project("field:0").ok,"complete lot 0")
	# Pave 5 slots [1, 4, 5, 8, 12] before planting 16 framed beds in n0 -> exact 11 earth / 5 prefab test!
	var draft:=Farm.draft(B.NORTH,Farm.north_origin(0,0),4,4,0)
	var planned:=Farm.split(draft)
	for slot in [1,4,5,8,12]:
		verify(t.decorate(B.make("tile",B.NORTH,B.bounds(planned[slot]).position)).ok,"pave north slot "+str(slot))
	draft.method=Farm.FRAMES
	verify(t.decorate(draft).ok,"plant 16 framed beds in n0")

	await page("farmland",{"group":"n0","step":"convert"})
	var yard=h.works_pages.yard
	verify(yard.retrofit_plan_data.ok,"n0 mixed plan ok")
	verify(yard.retrofit_plan_data.kept.size()==5 and yard.retrofit_plan_data.ready.size()==11,"n0 classifies 5 kept and 11 ready")
	verify(yard.retrofit_display.sites.size()==16,"n0 diorama displays all 16 beds")
	verify(yard.retrofit_display.fence_count>0 and yard.retrofit_display.gate_count>0,"n0 diorama displays fences and gates")
	for id:String in yard.retrofit_display.sites:
		verify(yard.retrofit_display.at(yard.retrofit_display.center(id))==id,"n0 raypick matches "+id)

	# Verify 11 earth / 5 prefab copy and strict single-line fit at 1280x800!
	verify(yard.retrofit_stats.text=="改后围栏　露地 11 畦　预制 5 畦","exact 11 earth / 5 prefab stats copy")
	verify(yard.retrofit_stats.get_line_count()==1,"11 earth / 5 prefab stays strictly on 1 line at 1280x800")

	# Lock slot 0 with an active staff shift ("count": 1) so n0 classifies 5 kept, 1 busy, 10 ready
	var busy_id:String=t.farm.members("n0")[0]
	verify(t.staff.assign(t,t.staff.roster[0],t.day,0,{"job":"sow","group":"n0","count":1,"crop":"wheat"}).ok,"assign busy plot in n0")
	sim.jump_to_hour(8.1)
	await page("farmland",{"group":"n0","step":"convert"})
	verify(yard.retrofit_plan_data.kept.size()==5 and yard.retrofit_plan_data.busy==[busy_id] and yard.retrofit_plan_data.ready.size()==10,"n0 classifies 5 kept, 1 busy, 10 ready")
	click_diorama(yard.retrofit_display,yard.retrofit_display.center(busy_id))
	await frame(2)
	verify(busy_id not in yard.retrofit_selected,"busy bed cannot be toggled on")
	verify(yard.retrofit_focus.text.contains("第 1 号畦"),"busy bed focus message shown")

	# Also test a B.BANKS group located via FarmSurvey
	var SurveyScript:=preload("res://scripts/settlement/FarmSurvey.gd")
	var SoilScript:=preload("res://scripts/settlement/SoilLedger.gd")
	var bank_draft:Dictionary=SurveyScript.new().find(t,Farm.draft("home",Vector2i(-21,-3)),"garden",true)
	verify(not bank_draft.is_empty(),"found free bank parcel")
	if not bank_draft.is_empty():
		var bank_beds:=Farm.split(bank_draft)
		var b1:=t.decorate(B.make("soil",B.HOME,Vector2i(bank_beds[0].x,bank_beds[0].y),bank_beds[0].turn))
		var b2:=t.decorate(B.make("soil",B.HOME,Vector2i(bank_beds[1].x,bank_beds[1].y),bank_beds[1].turn))
		verify(b1.ok and b2.ok,"place bank beds")
		var bank_group:String=SoilScript.region(t.layout.pieces[b1.target])
		await page("farmland",{"group":bank_group,"step":"convert"})
		verify(yard.retrofit_plan_data.ok and yard.retrofit_display.sites.size()==2,"bank group supported in convert UI")
		for id:String in yard.retrofit_display.sites:
			verify(yard.retrofit_display.at(yard.retrofit_display.center(id))==id,"bank raypick matches "+id)
	await stop()

func run() -> void:
	root.size=Vector2i(1280,800)
	await test_garden_mixed()
	await test_north_and_bank_diorama()
	print("PASS" if failed==0 else "FAIL"," Retrofit UI　",checks," checks　",screens," pages　",failed," errors")
	quit(0 if not failed else 1)
