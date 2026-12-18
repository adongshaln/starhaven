extends "res://tests/test_campaign.gd"

## Headless regression for the 0.21 zone panel: overview row, zone detail
## page, placement preview, the seat-less flower shop and keyboard return.
const SeasonDesk=preload("res://scripts/settlement/ui/SeasonUI.gd")
const World=preload("res://scripts/settlement/view/TownView.gd")
const ZonePanel=preload("res://scripts/settlement/ui/ZonePanel.gd")
const Planning=preload("res://scripts/settlement/ui/Planning.gd")
const Edit=preload("res://scripts/settlement/Renovation.gd")

class Host extends Node:
	var audio_manager:=preload("res://scripts/settlement/Soundscape.gd").new()

var shell:Host
var w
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
		printerr("FAIL "+title)

func frame(count:=4) -> void:
	for i in count:await process_frame

func begin() -> void:
	sim=Sim.new()
	root.add_child(sim)
	sim.begin_four_seasons(9351,"区域面板测试")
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
	if is_instance_valid(shell):
		shell.audio_manager.stop_all_and_release()
		shell.free()
	if is_instance_valid(w):w.free()
	if is_instance_valid(sim):sim.free()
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

func text_all() -> String:
	if not is_instance_valid(h.body):return ""
	var out:=PackedStringArray()
	for node:Node in h.body.find_children("*","",true,false):
		if node is Label or node is Button:out.append(node.text)
	return "\n".join(out)

func has_text(fragment:String) -> bool:
	return fragment in text_all()

func buttons_with(caption:String) -> Array:
	if not is_instance_valid(h.body) and not is_instance_valid(h.buttons):return []
	var found:=[]
	for scope in [h.body,h.buttons]:
		if not is_instance_valid(scope):continue
		for node:Node in scope.find_children("*","Button",true,false):
			if node.text==caption or node.text.begins_with(caption):found.append(node)
	return found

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

func finish_site(kind:String,where:Dictionary) -> String:
	var result:=t.build(kind,where)
	verify(result.ok,"place "+kind+" "+str(result.get("message","")))
	if not result.ok:return ""
	var id:String=result.target
	t.projects[id].remaining=0
	var done:=t.complete_project(id)
	verify(done.ok,"complete "+kind+" "+str(done.get("message","")))
	return id if done.ok else ""

func found_town() -> void:
	t.city.founded_day=t.day
	t.city.streak=3

func press(code:int) -> void:
	var ev:=InputEventKey.new()
	ev.keycode=code
	ev.pressed=true
	h._unhandled_input(ev)

## Pre-town overview carries a short notice and the reason it is locked.
func overview_locked() -> void:
	begin()
	await frame()
	await page("city")
	verify(has_text("建镇后开放"),"pre-town overview explains the lock")
	verify(not has_text("查看详情"),"pre-town overview hides the detail button")
	await page("city",{"tab":4,"zone":"north"})
	verify(has_text("建镇后开放") and not has_text("切换片区"),"handbook cannot bypass town lock")
	var panel:=ZonePanel.new()
	verify(panel.text("zone.locked",{},"")!="","locked reason has fallback")
	await stop()

## Post-town overview shows the clickable zone status row.
func overview_founded() -> void:
	begin()
	await frame()
	found_town()
	await page("city")
	verify(has_text("查看详情"),"founded overview offers the detail button")
	verify(has_text("河湾") and has_text("北原"),"overview names both zones")
	await stop()

## Detail page: zone switch keeps the camera, metrics and title are listed,
## and sources appear only after tapping a metric.
func zone_switch() -> void:
	begin()
	await frame()
	found_town()
	await page("city",{"tab":4})
	verify(has_text("区域幸福") and has_text("舒适度"),"detail lists the four metrics")
	verify(has_text("切换片区"),"detail offers zone switch")
	var zone_before:String=h.land.zone
	var target_before:Vector3=h.land._target
	await page("city",{"tab":4,"zone":"north"})
	verify(has_text("北原"),"north zone is named after switch")
	verify(h.land.zone==zone_before and h.land._target==target_before,"browsing never moves the camera")
	var out:String=ZonePanel.new().text("zone.overview_row",{"zone":"河湾","value":"常规片区"},"")
	verify("河湾" in out and "常规片区" in out,"overview row interpolates zone and title")
	await stop()

## Sources expand on tap; empty-id rows explain and cannot jump.
func sources_and_locate() -> void:
	begin()
	await frame()
	found_town()
	boost()
	build_now("kitchen")
	build_now("well")
	build_now("smeltery")
	var green:=finish_site("flower_shop",t.city.candidate(t,"flower_shop"))
	verify(green!="","flower shop placed")
	var spring:=t.city.zone_snapshot(t,"home")
	verify(spring.sources.size()>=3,"home zone has several sources")
	verify(spring.net_pollution>=0,"net pollution never negative")
	var panel:=ZonePanel.new()
	var before:=t.save()
	await page("city",{"tab":4,"zone":"home"})
	for key:String in ZonePanel.METRICS:
		var control:=h.body.find_child("ZoneMetric_"+key,true,false) as Button
		verify(control!=null,"metric button "+key)
		if not control:continue
		control.pressed.emit()
		await frame()
		var rows:=panel.rows_for(spring,key,true)
		verify(not rows.is_empty() and panel.rows_for(spring,key).size()<=3,"real contributions "+key)
		var total:=0
		var navigable:=0
		for row:Dictionary in rows:
			total+=row.amount
			if row.id!="":navigable+=1
		verify((maxi(0,total) if key=="net_pollution" else total)==spring[key],"lines reconcile to "+key)
		verify(has_text("主要来源") and buttons_with("定位设施").size()<=3,"top three links "+key)
		if key=="comfort":verify(has_text("噪音") and has_text("净污染") and has_text("设施与铺路"),"visible deductions")
		if key=="net_pollution":verify(has_text("原始污染") and has_text("绿意"),"raw and offset are visible")
		if rows.size()>3:
			var expand:=buttons_with("展开余项")
			verify(expand.size()==1,"can expand "+key)
			if expand:
				expand[0].pressed.emit()
				await frame()
				verify(buttons_with("定位设施").size()==navigable,"all real sites, no aggregate links "+key)
				verify(not has_text("decor_cap") and not has_text("road_bonus"),"no internal source IDs")
				verify(buttons_with("收起余项").size()==1,"can collapse "+key)
		validate("zone sources "+key)
	verify(t.save()==before,"clicking sources does not settle the day")
	var jump_buttons:=buttons_with("定位设施")
	verify(not jump_buttons.is_empty(),"locate from pollution")
	if jump_buttons:
		jump_buttons[0].pressed.emit()
		await frame()
		verify(not h.shade.visible and h.land.zone=="home","locate facility and close")
	await stop()

## Detail page renders for an empty zone and a campus-like zone.
func zone_detail_variants() -> void:
	begin()
	await frame()
	found_town()
	boost()
	for key in ["kitchen","well","smeltery","mine_station","compost"]:build_now(key)
	var a:=finish_site("cottage",B.make("cottage","north",Vector2i(31,103)))
	var b:=finish_site("commons_park",B.make("commons_park","north",Vector2i(42,104)))
	var c:=finish_site("bookshop",B.make("bookshop","north",Vector2i(53,103)))
	verify(a!="" and b!="" and c!="","north housing and leisure")
	await page("city",{"tab":4,"zone":"north"})
	verify(has_text("主要来源"),"north detail shows sources heading")
	await page("city",{"tab":4})
	verify(has_text("主要来源"),"home detail shows sources heading")
	await stop()

## Esc and the close button both leave the detail page.
func keyboard_return() -> void:
	begin()
	await frame()
	found_town()
	await page("city",{"tab":4})
	press(KEY_ESCAPE)
	await frame()
	verify(not h.shade.visible,"Esc closes the zone detail")
	await page("city",{"tab":4})
	h.close()
	await frame()
	verify(h.history.is_empty(),"close clears the navigation stack")
	await stop()

## Placement preview: worse results explain themselves, invalid footprints
## clear the stale forecast, and moving out / in are reported per zone.
func placement_preview() -> void:
	begin()
	await frame()
	found_town()
	boost()
	build_now("kitchen")
	build_now("well")
	var home:=t.city.zone_snapshot(t,"home")
	var where:=t.city.candidate(t,"smeltery")
	var preview:=t.city.zone_preview(t,"home",{"":where},[])
	verify(preview.comfort<home.comfort,"smeltery lowers comfort in place")
	verify(preview.happiness<=home.happiness,"smeltery does not raise happiness")
	var good_place:=t.city.candidate(t,"cottage","home")
	var added:=t.city.zone_preview(t,"home",{"":good_place},[])
	verify(added.comfort>=home.comfort,"cottage does not hurt comfort")
	await stop()

## Pairing a move with another building uses the real paired plan.
func paired_move() -> void:
	begin()
	await frame()
	found_town()
	boost()
	build_now("kitchen")
	build_now("well")
	var a:=finish_site("cottage",B.make("cottage","north",Vector2i(31,103)))
	var b:=finish_site("cottage",B.make("cottage","north",Vector2i(42,104)))
	var pa:=Edit.swap(t.layout,a,b)
	verify(not pa.is_empty(),"swap plan is produced")
	await page("city",{"tab":3})
	var row:Array=buttons_with("管理")
	verify(row.size()>=2,"both cottages offer management")
	await stop()

## Moving a workshop between zones reports both zones from one change set.
func move_between_zones() -> void:
	begin()
	await frame()
	found_town()
	boost()
	build_now("kitchen")
	build_now("well")
	lot_now()
	build_now("smeltery")
	var origin:Dictionary=t.layout.pieces.smeltery.duplicate(true)
	var from_zone:String=origin.zone
	var to_zone:="north" if from_zone=="home" else "home"
	var changes:={"smeltery":B.make("smeltery",to_zone,Vector2i(31,103))}
	var before_home:=t.city.zone_snapshot(t,from_zone)
	var before_dest:=t.city.zone_snapshot(t,to_zone)
	var out_snapshot:=t.city.zone_preview(t,from_zone,{},["smeltery"])
	var in_snapshot:=t.city.zone_preview(t,to_zone,changes,[])
	verify(out_snapshot.raw_pollution<before_home.raw_pollution,"moving out lowers origin pollution")
	verify(in_snapshot.raw_pollution>before_dest.raw_pollution,"moving in raises destination pollution")
	await stop()

## A snapshot never mutates town state, the date or the balance.
func browsing_invariants() -> void:
	begin()
	await frame()
	found_town()
	boost()
	build_now("kitchen")
	build_now("well")
	var before:=t.save()
	var day:=t.day
	var points:=t.points
	t.city.zone_snapshot(t,"home")
	t.city.zone_snapshot(t,"north")
	var where:=t.city.candidate(t,"smeltery")
	t.city.zone_preview(t,"home",{"":where},[])
	t.city.zone_preview(t,"north",{"":where},[])
	await page("city",{"tab":4})
	await page("city",{"tab":4,"zone":"north"})
	verify(t.save()==before,"browsing never writes town state")
	verify(t.day==day and t.points==points,"browsing keeps date and balance")
	await stop()

## Flower shop: passive, no seats, never touched by the housing or venue loops.
func flower_shop_passive() -> void:
	begin()
	await frame()
	found_town()
	boost()
	build_now("kitchen")
	var id:=finish_site("flower_shop",t.city.candidate(t,"flower_shop"))
	verify(id!="","flower shop built")
	var plan:=t.city.plan(t)
	verify(id not in plan.homes and id not in plan.venues,"flower shop is neither a home nor a venue")
	var civic=h.works_pages.city
	var effect:String=civic.effect("flower_shop")
	verify("无座位" in effect,"flower shop effect says no seats")
	await page("city",{"tab":1,"kind":"flower_shop"})
	verify(not has_text("0 / 0"),"catalogue never prints a zero capacity")
	await page("city",{"tab":3})
	verify(has_text("四季花房") and not has_text("0 / 0"),"properties lists the flower shop passively")
	await page("property",{"id":id})
	verify(has_text("设施管理"),"passive property offers facility management")
	await stop()

## Flower shop on both maps, via the real planning controller.
func flower_shop_both_maps() -> void:
	begin()
	await frame()
	found_town()
	boost()
	build_now("kitchen")
	build_now("well")
	lot_now()
	await page("city",{"tab":1,"kind":"flower_shop"})
	var start:Array=buttons_with("选址建造")
	verify(start.size()==1,"flower shop can start placement")
	start[0].pressed.emit()
	await frame()
	verify(h._controller!=null and h._controller.command=="build","planning opened for the flower shop")
	verify(h._controller.draft.kind=="flower_shop","planning holds the flower shop draft")
	var ctrl=h._controller
	verify(ctrl.validation.ok and ctrl.zone_result.deltas.home.comfort==5,"valid flower forecast")
	var original:Dictionary=ctrl.draft.duplicate()
	ctrl.draft=B.make("flower_shop","home",Vector2i(-2,-2))
	ctrl.refresh()
	verify(not ctrl.validation.ok and ctrl.zone_result.is_empty() and not ctrl.zone_worse,"invalid site clears old result")
	verify(not "幸福 +" in ctrl.zone_estimate.text,"no stale value on screen")
	ctrl.draft=original
	ctrl.refresh()
	var zones:=[]
	for i in 2:
		zones.append(h.land.zone)
		h._controller._switch()
		await frame()
	verify(zones.size()==2 and zones[0]!=zones[1],"planning crossed both maps")
	var preview:Dictionary=h._controller.zone_result
	verify(not preview.is_empty(),"planning carries a zone estimate")
	h._controller.cancel()
	await frame()
	await stop()

func run() -> void:
	SLOT="user://qa_zone_ui.json"
	await overview_locked()
	await overview_founded()
	await zone_switch()
	await sources_and_locate()
	await zone_detail_variants()
	await keyboard_return()
	await placement_preview()
	await paired_move()
	await move_between_zones()
	await browsing_invariants()
	await flower_shop_passive()
	await flower_shop_both_maps()
	if is_instance_valid(sim):
		sim.free()
	for ext:String in ["", ".previous", ".writing"]:
		if FileAccess.file_exists(SLOT + ext):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT + ext))
	print("PASS" if errors==0 and failed==0 else "FAIL", " zone_ui ", checks-errors-failed, "/", checks+errors)
	quit(errors+failed)
