extends Node
## Installed by build_macos.py only in a disposable export. Real mouse events
## exercise the exported PCK, scenes, resources and persistence across restarts.
const Steps=preload("res://scripts/settlement/FirstSteps.gd")
const Shelf=preload("res://scripts/settlement/SaveShelf.gd")
var out:String
var phase:String
var tree:SceneTree
var issues:int=0

func _ready() -> void:
	tree=get_tree()
	out=OS.get_environment("STARHAVEN_CHECK_OUT")
	phase=OS.get_environment("STARHAVEN_PHASE")
	# Run only with a dedicated user folder for this build.
	if phase not in ["new","resume","chapters"] or out=="" or not OS.get_user_data_dir().get_file().begins_with("starhaven-check-"):
		push_error("Unsafe release test configuration")
		tree.quit(3)
		return
	journey.call_deferred()

func frames(n:int) -> void:
	for frame in n:await tree.process_frame

func arrive(path:String) -> bool:
	for i in 900:
		if tree.current_scene and tree.current_scene.scene_file_path==path and not tree.current_scene.arriving and not get_node("/root/ResidentShelf").passage.active:
			await frames(15)
			await tree.create_timer(.56).timeout
			return true
		await tree.process_frame
	return false

func capture(tag:String) -> void:
	await frames(10)
	await RenderingServer.frame_post_draw
	if tree.root.get_texture().get_image().save_png(out.path_join(tag+".png"))!=OK:fail("screenshot "+tag)
	print("CHECK screenshot ",tag)

func fail(msg:String) -> void:
	issues+=1
	push_error("CHECK "+msg)
	tree.quit(2)

func button(label:String) -> Button:
	if tree.current_scene:
		for b:Node in tree.current_scene.find_children("*","Button",true,false):
			if b.is_visible_in_tree() and b.text.strip_edges().begins_with(label) and not b.disabled:return b
	return null

func click(label:String) -> void:
	var b:=button(label)
	for i in 45:
		if b!=null:break
		await tree.process_frame
		b=button(label)
	if b==null:
		await capture("missing")
		fail("button "+label)
		return
	# A newly opened modal has not always passed through container layout.
	# Wait for that layout before measuring the center of a newly added button.
	await frames(2)
	if not is_instance_valid(b) or not b.is_visible_in_tree():
		fail("button replaced "+label)
		return
	var parent:=b.get_parent()
	while parent:
		if parent is ScrollContainer:
			parent.ensure_control_visible(b)
			await frames(5)
		parent=parent.get_parent()
	var point:=b.get_global_rect().get_center()
	var motion:=InputEventMouseMotion.new()
	motion.position=point
	motion.global_position=point
	tree.root.push_input(motion,true)
	for pressed in [true,false]:
		var e:=InputEventMouseButton.new()
		e.position=point
		e.global_position=point
		e.pressed=pressed
		e.button_index=MOUSE_BUTTON_LEFT
		e.button_mask=MOUSE_BUTTON_MASK_LEFT if pressed else 0
		tree.root.push_input(e,true)
	print("CHECK clicked ",label," ",point)
	await frames(9)

func settle_travel(h) -> void:
	for i in 480:
		if not h._scene_task and h._deferred_view.is_empty() and not get_node("/root/ResidentShelf").passage.active:return
		await tree.process_frame
	fail("travel did not settle")

func key(code:int) -> void:
	for down in [true,false]:
		var e:=InputEventKey.new()
		e.keycode=code
		e.pressed=down
		tree.root.push_input(e,true)
	await frames(9)

func book_tour(t,h) -> void:
	var before:=[t.day,t.minute,t.points,t.joy,t.farm.selected,t.farm.count(),t.staff.orders.duplicate(true)]
	await key(KEY_TAB)
	await key(KEY_E)
	if h.mode!="satchel" or h.satchel.section!=1:fail("school bag switching");return
	await capture("pack_satchel")
	await click("种子名录")
	await click("全部 20 种")
	await click("南瓜")
	if h.mode!="seeds" or not h.farm_pages.picker.accept.disabled:fail("seed eligibility");return
	await click("胡萝卜")
	await capture("pack_seeds")
	await key(KEY_ESCAPE)
	if h.mode!="satchel" or h.satchel.selected!=2 or h.satchel.section!=1:fail("lost the selected seed tile");return
	await click("工具袋")
	await capture("pack_tools")
	await key(KEY_5)
	if h.action_kind!="look" or h.mode!="":fail("inspect hotkey");return
	await key(KEY_1)
	await key(KEY_6)
	if not h.river.lens.active or h.river.lens.sites.size()!=6:fail("field lens");return
	await capture("pack_lens")
	await click("田区一览")
	if h.mode!="farms" or h.farm_pages.directory.counts!=[1,1,0,1,1,1]:fail("field filters");return
	await click("缺水")
	await capture("pack_areas")
	await click("喷灌")
	if h.mode!="irrigation" or h.farm_pages.supply.hand!=["plot2"]:fail("forecast needs");return
	await capture("pack_water")
	await click("安装与升级")
	await capture("pack_install")
	await click("关闭")
	await click("缺水")
	await click("田况本")
	if h.mode!="field" or h.current_plot!="plot2":fail("field pin to dry plot");return
	await capture("pack_field")
	await click("缺水")
	if h.mode!="field" or h.current_plot!="plot2":fail("find a single dry bed");return
	await click("关闭")
	await key(KEY_6)
	if h.river.lens.active or t.farm.plots.plot2.wet:fail("inspection watered a bed");return
	await key(KEY_F)
	await click("木石与加工品")
	await click("铜锭")
	await capture("pack_stock")
	await click("关闭")
	await key(KEY_M)
	if h.mode!="map":fail("live atlas");return
	if h.atlas.step!=0:fail("missing first map lesson");return
	await capture("pack_atlas")
	await click("下一步")
	await click("下一步")
	if h.atlas.selected!="north" or h.atlas._north_open():fail("locked destination");return
	await capture("pack_map_lock")
	await click("完成")
	await click("引水井")
	if h.mode!="build" or h.here.args.get("focus")!="well":fail("map unlock shortcut");return
	await key(KEY_ESCAPE)
	if h.mode!="map" or h.atlas.selected!="north" or h.atlas.step!=-1:fail("map return state");return
	await key(KEY_H)
	if h.atlas.markers.visible:fail("map labels");return
	await key(KEY_M)
	await key(KEY_B)
	if h.mode!="build":fail("catalogue");return
	await capture("pack_build")
	await check_plaza(t,h)
	if issues:return
	await key(KEY_B)
	await click("建造农田")
	await capture("pack_farmland")
	await click("选址圈田")
	if h.mode!="planning" or not h._controller.confirm.disabled or not h._controller.validation.survey_ok:fail("starter site and missing wood");return
	var proposal:Dictionary=h._controller.draft.duplicate()
	await click("找另一处空地")
	if proposal==h._controller.draft:fail("no second feasible site");return
	await click("还原")
	await key(KEY_H)
	if h._controller.validation.taps.covered.size()!=2:fail("small sprinkler reach");return
	await tree.create_timer(.51).timeout
	await capture("pack_extra_site")
	await key(KEY_H)
	await key(KEY_G)
	await tree.create_timer(.41).timeout
	await capture("pack_blocked_field")
	await key(KEY_ESCAPE)
	if t.items.loam!=12 or t.layout.pieces.plot0.get("earth",false):fail("changed garden during preview");return
	await key(KEY_G)
	await tree.create_timer(.48).timeout
	await capture("pack_people")
	await click("关闭")
	await key(KEY_T)
	await capture("pack_duty")
	await click("需关照")
	await click("关闭")
	await click("群岛历")
	if h.mode!="calendar":fail("calendar shortcut");return
	await capture("pack_calendar")
	await click("关闭")
	await key(KEY_L)
	await click("数值影响")
	await capture("pack_effects")
	await click("关闭")
	if h.mode!="" or before!=[t.day,t.minute,t.points,t.joy,t.farm.selected,t.farm.count(),t.staff.orders]:
		fail("browsing changed time, farm or shifts")
		return
	print("PASS navigation and inventory previews")

func recruitment(t,h) -> void:
	const Registry=preload("res://scripts/settlement/StudentRegistry.gd")
	const Ceremony=preload("res://scripts/settlement/ui/GachaStage.gd")
	var embedded:=0
	for id:String in Registry.get_all_ids():
		var path:String=Registry.get_entry(id).glb_path
		if path.contains("/characters_all/"):
			var file:=FileAccess.open(path,FileAccess.READ)
			if not file or file.get_32()!=0x46546c67:fail("unreadable GLB "+id);return
			embedded+=1
		elif not ResourceLoader.exists(path):fail("missing scene "+id);return
	if Registry.count()<281 or embedded<265:fail("incomplete student catalog");return
	print("CHECK catalog ",Registry.count()," including ",embedded," embedded GLBs")
	const Book=preload("res://scripts/settlement/ui/PreviewBook.gd")
	if Book.picture("ui_atlas")==null or Book.picture("student/ba_seia")==null:fail("missing model previews");return
	var old:Array=t.staff.roster.duplicate()
	var before:int=t.gacha.pyroxene
	await key(KEY_F2)
	var ui=h.recruit_pages
	if h.mode!="recruit" or not is_instance_valid(ui._bgm_player) or not ui._bgm_player.playing:fail("recruit music");return
	var shelf:=get_node("/root/ResidentShelf")
	for i in 300:
		if not shelf.task:break
		await tree.process_frame
	if not shelf.failed.is_empty():fail("background character load");return
	await capture("pack_recruit")
	await click("✦ 十连招募")
	var stage=ui._active_stage
	if not is_instance_valid(stage):fail("ceremony");return
	for art:String in [Ceremony.ART_BG_BLUE,Ceremony.ART_BG_PINK,Ceremony.ART_GUIDE_BLUE,Ceremony.ART_GUIDE_PINK]:
		if stage._load_art(art)==null:fail("missing art "+art);return
	await tree.create_timer(.65).timeout
	await capture("pack_invitation")
	await click("跳过演出")
	await tree.create_timer(1.7).timeout
	if t.gacha.total_pulls!=10 or t.gacha.pyroxene!=before-1200 or t.staff.roster!=old:fail("pull changed the roster or price");return
	await capture("pack_draws")
	await click("查看待邀请")
	if ui.opts.get("filter")!="waiting":fail("pending filter");return
	await capture("pack_waiting")
	await click("邀请入镇")
	if t.staff.roster.size()!=old.size()+1 or t.staff_limit()!=4:fail("admission limits");return
	var admitted:String=t.staff.roster.back()
	if not t.gacha.has_owned(admitted) or t.resident(admitted)==null:fail("missing resident");return
	await capture("pack_student")
	await click("关闭")
	var actor=h.land.students.get(admitted)
	if not is_instance_valid(actor) or actor.loaded_mesh_count<1:fail("missing town model "+admitted);return
	print("CHECK admitted ",admitted," meshes ",actor.loaded_mesh_count)
	await capture("pack_enrolled")

func journey() -> void:
	if not await arrive(Shelf.TITLE):fail("title");return
	var title=tree.current_scene
	var audio=title.sound
	if not audio.get_active_bgm_player().playing or audio.get_active_bgm_player().stream==null:fail("missing music");return
	for song:String in audio.TITLES:
		if not audio.preload_track_stream(song):fail("missing "+song);return
	for effect:String in audio.SOUNDS:
		if not audio.get_ui_chime_stream(effect):fail("missing "+effect);return
	if phase=="chapters":
		await selection(title)
		return
	if phase=="new":
		if not title.saves.is_empty():fail("test profile not empty");return
		await capture("pack_title")
		await click("制作手记")
		await click("素材与许可")
		await click("音乐与环境声")
		if not title.notice_text.text.contains("Kistol"):fail("music attribution");return
		await click("Godot")
		if title.notice_text.text!=Engine.get_license_text():fail("engine notice");return
		await click("回制作手记")
		await click("回到河湾")
		await click("画面设置")
		await click("均衡")
		await click("整句")
		await capture("pack_display")
		await click("完成")
		await click("开始新学期")
		title.town_name.text="风向镇"
		title.code.text="838293"
		await click("前往河湾")
	else:
		if title.saves.size()!=1:fail("missing profile");return
		if title.view.display.index("quality")!=1 or not title.view.display.instant_text():fail("settings lost");return
		await click("继续经营")
	if not await arrive(Shelf.MAIN):fail("main");return
	var town=tree.current_scene.sim_engine.township
	var h=tree.current_scene.valley_hud
	if town.star_name!="风向镇" or town.sea.world_seed!=838293:fail("wrong save slot");return
	if phase=="new":
		await capture("pack_prologue")
		await click("跳过")
		await tree.create_timer(.67).timeout
		await book_tour(town,h)
		if issues>0:return
		await click("开工前")
		await tree.create_timer(.27).timeout
		await click("清空")
		if button("采用这份轮值")!=null or not town.staff.orders.is_empty():fail("empty proposal");return
		await click("全选")
		await capture("pack_shift_plan")
		await click("采用这份轮值")
		await tree.create_timer(.29).timeout
		for i in 20:
			if h.mode=="morning" or town.day==2:break
			var advice:=Steps.advice(town)
			if advice.is_empty() or h.mode!="":fail("guide interrupted");return
			await click(advice.title)
			match advice.action:
				"field_action":
					if i==0:await capture("pack_coach")
					await click("照料这一畦")
				"sale":
					await capture("pack_sacrifice")
					await click("确认献祭")
				"build_at":
					await capture("pack_place")
					await click("确认建造")
				"bell":pass
				"rest":
					await capture("pack_rest")
					await click("休息到清晨")
				"tasks":
					await capture("pack_notices")
					await click("接下")
					await click("置顶到主画面")
					await capture("pack_request")
					await click("关闭")
					await capture("pack_bookmark")
					await click("第一份配菜")
					await click("完成心愿")
					if h.pinned.code!="":fail("fulfilled request still pinned");return
				"kitchen":
					await capture("pack_supper")
					await click("下锅")
				_:fail(advice.action);return
			if h.mode!="" and h.mode!="morning":await click("关闭")
			if i==5:await capture("pack_home")
		await capture("pack_dawn")
	if town.day!=2 or town.points!=48 or town.farm.ready_count()!=4 or town.joy!=43 or not town.active("kitchen"):
		fail("unexpected farm "+str([town.day,town.points,town.farm.ready_count(),town.joy]));return
	if h.mode!="":await click("关闭")
	if phase=="new":
		await recruitment(town,h)
		if issues>0:return
		await key(KEY_B)
		await click("建造农田")
		await click("原地改造")
		await click("确认改造")
		await tree.create_timer(.67).timeout
		if not town.layout.pieces.plot0.get("earth",false) or town.items.loam!=12 or town.farm.ready_count()!=4:fail("retrofit kept neither crops nor soil");return
		if h.land.farm_gates.leaves.is_empty():fail("missing gates");return
		await capture("pack_earth")
		await click("菜单")
		await capture("pack_options")
		await click("立即保存")
		await click("保存并回标题")
		if not await arrive(Shelf.TITLE):fail("return to title");return
		if tree.current_scene.saves.size()!=1:fail("new slot count");return
		await capture("pack_slots")
	else:
		if not town.layout.pieces.plot0.get("earth",false) or town.items.loam!=12 or h.land.farm_gates.leaves.is_empty():fail("earth, gates or loam missing on relaunch");return
		if town.gacha.total_pulls!=10 or town.staff.roster.size()!=5:fail("recruit save lost");return
		var id:String=town.staff.roster.back()
		if not town.gacha.has_owned(id) or town.resident(id)==null:fail("lost admitted student");return
		await capture("pack_resume")
		await click("菜单")
		await click("经营手册")
		await click("群岛与轮航")
		await capture("pack_handbook")
		await click("第二座岛和群岛灯塔")
		await click("联岛议事")
		if h.mode!="council":fail("manual routing");return
		await click("关闭")
		await extra_land(town,h)
		if issues==0:await after_school(town,h)
		if issues==0:await orchard_to_market(town,h)
		if issues==0:await campus(town,h)
		if issues==0:await evening(town,h)
		if issues==0:await northern_fields(town,h)
		if issues==0:await evening_farm(town,h)
		if issues==0:await neighbourhood(town,h)
	if issues==0:
		var f:=FileAccess.open(out.path_join(phase+".ok"),FileAccess.WRITE)
		f.store_string("PASS "+phase+" · 2 days, 48 points, joy 43, 4 ripe plots")
		f.close()
		print("PASS ",phase)
	if phase=="new":
		await click("退出游戏")
	else:
		tree.root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)

# Separate endgame fixture, only after the ordinary restart has passed.
func extra_land(t,h) -> void:
	var wood:int=t.items.wood
	if wood<1:fail("gathering did not supply a fence");return
	await key(KEY_B)
	await click("建造农田")
	await click("选址圈田")
	if h.mode!="planning" or h._controller.confirm.disabled:fail("second plot on starter map");return
	await click("确认圈田")
	await tree.create_timer(.58).timeout
	var added:Array=t.farm.members("hill")
	if t.items.wood!=wood-1 or added.size()!=2 or t.farm.members("garden").size()!=6:fail("independent home districts");return
	await capture("pack_extended")
	await key(KEY_6)
	await click("田区一览")
	if h.farm_pages.directory.active.size()!=2:fail("second farm in guide");return
	await capture("pack_two_farms")
	await click("关闭")
	await key(KEY_6)
	print("PASS extra land alongside the original garden")

func after_school(t,h) -> void:
	t.guided=false
	t.staff.pupils.hina_dress.pilot=true
	t.staff.pupils.arisu_maid.pilot=true
	t.points=10000
	t.farm.deposit("wheat",72)
	for id in ["pier","barn","hall","hub","observatory"]:
		t.layout.set_piece(id,t.layout.candidate(id))
		t.built[id]=1
	t.sea.outfitting=2
	t.sea.trips=6
	for i in 9:
		var d=t.sea.islands["isle_%02d"%i]
		d.repaired=1;d.seen=1;d.deed=true;d.cargo=2;d.outpost=true
		d.warehouse[d.stock]=28
		t.sea.district(d.id)
	t.tasks.check(t)
	t.book.unread.clear()
	h._pause_for_story=false
	t.tasks.council.landed(t,"isle_00",true)
	t.tasks.council.landed(t,"isle_01",true)
	if not t.sea.schedule(t,"isle_00","hina_dress",4,"materials",1).ok:fail("schedule");return
	if not t.sea.schedule(t,"isle_01","arisu_maid",1,"materials",2).ok:fail("schedule 2");return
	h.visit_ui("council")
	await tree.create_timer(.3).timeout
	await capture("pack_council")
	await click("海图室")
	if h.mode!="chart_room" or h._controller.room.centers.size()!=6:
		await capture("pack_chart_problem")
		fail("chart room mode "+h.mode+" available "+str(t.sea.options().size()))
		return
	await capture("pack_relief")
	await click("逐岛查看")
	await tree.create_timer(.65).timeout
	await capture("pack_port")
	await click("补给设置")
	await click("设为候补")
	await click("查看轮航顺序")
	await click("发船预报")
	await capture("pack_routes")
	await click("关闭")
	print("PASS late campaign")

func orchard_to_market(t,h) -> void:
	t.sea.service.lines.clear()
	t.sea.service.first=""
	for id in ["well","market_hall","fruit_house"]:
		t.layout.set_piece(id,t.layout.candidate(id))
		t.built[id]=t.day
	if not t.layout.clearings.has(0):t.layout.clearings.append(0)
	t.layout.reindex()
	t.items.wood=30
	t.items.bread=8
	t.staff.learn(t,"hoshino","料理",10,false)
	t.book.unread.clear()
	h._pause_for_story=false
	h.next_summary=false
	h.place_area("north")
	await frames(12)
	h.visit_ui("grove",{"tab":1})
	await capture("pack_saplings")
	await click("选址栽树")
	await click("确认栽下")
	if t.orchard.trees.size()!=1:fail("orchard site");return
	var id:String=t.orchard.trees.keys()[0]
	var data:Dictionary=t.orchard.trees[id]
	data.age=3;data.growth=3;data.ripe=4;data.grade=2
	t.orchard.rev+=1
	h.visit_ui("grove")
	await click("近看")
	await tree.create_timer(.63).timeout
	await capture("pack_grove")
	await click("摘果")
	if t.farm.grade_count("cherry",2)!=4:fail("pick cherries");return
	await click("巡园簿")
	await click("林间果坊")
	await click("特优优先")
	await capture("pack_preserves")
	await click("立即投料")
	await click("关闭")
	t.skip_to(720)
	if t.items.cherry_jam!=3:fail("preserve yield");return
	h.visit_ui("preserves",{"tab":3})
	await click("去小灶")
	await capture("pack_roll")
	await click("直接出锅")
	await tree.create_timer(.67).timeout
	if not "jam_roll" in t.dining.learned:fail("fruit kitchen");return
	await click("再做一道")
	await click("返回食堂")
	h.close()
	while t.day<6:t.skip_to(360)
	t.farm.deposit("bean",8,1)
	t.farm.deposit("cherry",7,2)
	for order in [[0,"wheat",7,0,1],[1,"bean",7,1,1],[2,"cherry",6,2,0],[3,"cherry_jam",2,0,1]]:
		if not t.market.consign(t,order[0],order[1],order[2],order[3],order[4]).ok:fail("shelf");return
	t.skip_to(840)
	h._pause_for_story=false;h.next_summary=false
	t.book.unread.clear()
	h.visit_ui("market")
	await click("进入集市")
	await tree.create_timer(.44).timeout
	await capture("pack_market")
	var before:int=t.points
	await click("成交")
	await tree.create_timer(.79).timeout
	if t.market.success!=1 or t.points<=before:fail("checkout");return
	await click("账单")
	await click("关闭")
	print("PASS crops and trade")

func campus(t,h) -> void:
	const B=preload("res://scripts/settlement/SiteBoard.gd")
	const C=preload("res://scripts/settlement/Charter.gd")
	h.close()
	t.skip_to(360)
	t.book.unread.clear()
	h._pause_for_story=false
	h.next_summary=false
	t.items.wood=48;t.items.bronze=8;t.items.stone=24
	t.staff.learn(t,"hina_dress","水利",6,false)
	for i in 24:
		if i!=3 and not t.layout.clearings.has(i):t.layout.clearings.append(i)
	t.farm.unlock("n2")
	for i in 16:
		t.layout.pieces[B.field_id(2,i)]=B.make("soil","north",B.field_loc(2,i))
	for index in range(1,6):
		var id:String=C.STATIONS[index]
		t.layout.pieces[id]=B.station_site(id,[2,1,8,10,18,21][index])
		t.built[id]=t.day
	t.layout.reindex()
	h.place_area("north")
	await frames(10)
	h.visit_ui("build")
	await click("更多")
	await click("北原六站")
	await click("河湾")
	await click("C1")
	await capture("pack_campus")
	await click("选址建造")
	if h.mode!="planning":fail("planning mode");return
	await capture("pack_deed")
	await click("确认立项")
	if not t.projects.has("river_wheel"):fail("waterwheel contract");return
	h.close()
	for who:String in C.BASE_CREW:
		if not t.staff.assign(t,who,t.day,0,{"job":"construct","target":"river_wheel"}).ok:
			fail("campus am")
			return
	t.skip_to(720)
	if not t.active("river_wheel"):fail("construction");return
	h.visit_ui("districts",{"id":"river_wheel"})
	await capture("pack_cohort")
	await click("选用")
	await click("安排北原实习")
	h.close()
	t.skip_to(925)
	var land=h.land
	land._set_shot(land.pos("river_wheel")+Vector3(0,1.384,.67),7.61,.553,-.314,true)
	await tree.create_timer(.795).timeout
	await capture("pack_apprentice")
	var pupil=land.students.get("hina_dress")
	if not is_instance_valid(pupil) or pupil.carried!="water_pail" or pupil.position.distance_to(land.pos("river_wheel"))>4.:
		fail("hands-on class")
		return
	t.skip_to(1080)
	if not t.districts.trained(t,"river_wheel"):fail("missing first class");return
	h.visit_ui("districts",{"id":"river_wheel"})
	await capture("pack_commission")
	for i in range(1,6):
		var id:String=C.STATIONS[i]
		if not is_instance_valid(land.sites.get(id)) or not land.sites[id].has_node("StationMotion"):fail("station mesh "+id);return
	h.close()
	print("PASS six-station placement and practice")

func evening(t,h) -> void:
	const Album=preload("res://scripts/settlement/Album.gd")
	h.place_area("home")
	h.speed=0.
	t.skip_to(360)
	t.skip_to(1080)
	t.book.unread.clear()
	h.next_summary=false
	h._pause_for_story=false
	await frames(15)
	var offer:Dictionary=t.club.invitation(t)
	var stand=h.land.invitation_stand
	if not offer or not is_instance_valid(stand) or not h.invitation_strip.visible:
		fail("evening invitation")
		return
	h.land._set_shot(stand.global_position+Vector3(.745,.65,.35),6.33,.548,-.438,true)
	await tree.create_timer(1.57).timeout
	if not stand.active or not is_instance_valid(stand.emblem):fail("host at the door");return
	await capture("pack_invite")
	await click(h.invite_button.text.strip_edges())
	if h.mode!="club" or h.here.args.crew!=offer.crew:fail("invite roster");return
	await click("故事配对")
	await click("开始聚会")
	if h.mode!="club_table":fail("evening table");return
	await tree.create_timer(.57).timeout
	await capture("pack_cards")
	await click("请同学完成")
	await click("请继续")
	for i in 1350:
		if button("保存合照")!=null:break
		await tree.process_frame
	if t.club.count!=1 or t.club.best.get("pages")!=1 or t.minute!=1115 or button("保存合照")==null:
		fail("activity not settled")
		return
	await tree.create_timer(.47).timeout
	await capture("pack_club")
	await click("保存合照")
	var entries:=Album.contents(t.sea.world_seed)
	if entries.is_empty() or not entries[0].title.contains("故事配对") or Album.texture(entries[0].stem)==null:
		fail("group photograph")
		return
	await click("看看活动簿")
	if h.mode!="club" or t.club.records.size()!=1:fail("activity history");return
	await click("关闭")
	print("PASS evening invitation, table, group photograph and history")

func point_draft(screen:Vector2,down:bool) -> void:
	var tap:=InputEventMouseButton.new()
	tap.position=screen
	tap.global_position=screen
	tap.button_index=MOUSE_BUTTON_LEFT
	tap.pressed=down
	tap.button_mask=MOUSE_BUTTON_MASK_LEFT if down else 0
	tree.root.push_input(tap,true)

func check_plaza(t,h) -> void:
	const Board=preload("res://scripts/settlement/SiteBoard.gd")
	var original:Dictionary=t.layout.pieces.duplicate(true)
	var location:Vector3=h.land._target
	await click("地块整理")
	await capture("pack_register")
	await click("农田")
	await frames(10)
	var book=h.works_pages.register
	var thumb=book.inset
	var pos:Vector2=thumb.global_position+thumb.screen(Board.bounds(t.layout.pieces.plot5).get_center())
	point_draft(pos,true)
	point_draft(pos,false)
	await frames(10)
	if book.member!="plot5" or h.land._target!=location:fail("register picked a wrong bed");return
	await capture("pack_survey")
	await click("铺装")
	await frames(10)
	thumb=book.inset
	var first:Vector2=thumb.global_position+thumb.screen(Vector2i(-7,-6))
	var last:Vector2=thumb.global_position+thumb.screen(Vector2i(-4,-4))
	point_draft(first,true)
	var stroke:=InputEventMouseMotion.new()
	stroke.position=last
	stroke.global_position=last
	stroke.button_mask=MOUSE_BUTTON_MASK_LEFT
	tree.root.push_input(stroke,true)
	await capture("pack_stroke")
	point_draft(last,false)
	await frames(10)
	if book.ordered.size()!=12:fail("twelve paving tiles");return
	await click("确认收纳")
	if t.layout.stored.size()!=12 or t.layout.pieces.altar!=original.altar:fail("moved the altar");return
	await click("收纳 12")
	await capture("pack_stored")
	await click("整组放回")
	await click("确认原址放回")
	if t.layout.pieces!=original or not t.layout.stored.is_empty():fail("didn't restore original paving");return
	await click("关闭")
	print("PASS atlas survey and altar paving")

func northern_fields(t,h) -> void:
	const Board=preload("res://scripts/settlement/SiteBoard.gd")
	h.close()
	h.place_area("north","lot/3")
	t.items.stone=maxi(t.items.stone,20)
	t.items.wood=maxi(t.items.wood,28)
	var estimate:Dictionary=t.lot_cost(true)
	var wood:int=t.items.wood
	var before:int=t.items.loam
	h.visit_ui("north")
	await capture("pack_north")
	await click("白桦林 D1")
	await click("预留田埂")
	await key(KEY_R)
	await capture("pack_paths")
	await click("只整地")
	await capture("pack_blank")
	await click("开垦立项")
	if not t.projects.has("field:3") or not t.projects["field:3"].prepare_only or wood-t.items.wood!=estimate.wood:fail("clear only");return
	h.close()
	t.projects["field:3"].remaining=0
	if not t.complete_project("field:3").ok or not t.farm.members("n3").is_empty() or t.items.loam!=before+6:fail("blank clearing settlement");return
	var stock:int=t.items.wood
	var fill:int=t.items.loam
	h.visit_ui("lot",{"lot":3})
	await click("选址圈田")
	await key(KEY_R)
	await tree.create_timer(.57).timeout
	if h.mode!="planning" or h._controller.confirm.disabled or h._controller.validation.count!=480:fail("4 by 4 field");return
	await key(KEY_V)
	await tree.create_timer(.49).timeout
	var rect:=Board.bounds(h._controller.draft)
	var first:Vector2=h.land.camera.unproject_position(Board.world(rect.position))
	var last:Vector2=h.land.camera.unproject_position(Board.world(rect.end-Vector2i.ONE))
	point_draft(first,true)
	var motion:=InputEventMouseMotion.new()
	motion.button_mask=MOUSE_BUTTON_MASK_LEFT
	motion.position=first.lerp(last,.379)
	motion.global_position=motion.position
	tree.root.push_input(motion,true)
	await frames(5)
	if not h._controller.confirm.disabled or h._controller.validation.total!=4:fail("dragging must not spend resources");return
	await capture("pack_drag")
	point_draft(last,false)
	await frames(5)
	if h._controller.confirm.disabled or Board.bounds(h._controller.draft)!=rect:fail("snap rotated drag");return
	await capture("pack_plan_16")
	await key(KEY_H)
	if h._controller.validation.taps.covered.size()!=16:fail("small sprinkler reach after rotation");return
	await key(KEY_LEFT)
	await key(KEY_LEFT)
	if h._controller.validation.taps.covered.size()!=12:fail("physical irrigation range");return
	await capture("pack_partial_coverage")
	await key(KEY_RIGHT)
	await key(KEY_RIGHT)
	await capture("pack_full_coverage")
	await click("确认圈田")
	var plots:Array=t.farm.members("n3")
	if plots.size()!=16 or t.items.wood!=stock-4 or t.items.loam!=fill:fail("whole field billing");return
	for i in plots.size():
		var f:Dictionary=t.farm.plots[plots[i]]
		f.crop=["wheat","carrot","corn","wheat"][floori(i/4.)]
		f.wet=i in [1,2,5,9,10,11,14]
		f.days=2
		f.age=2 if i<4 else 1
		f.ready=i<4
	t.farm.rev+=1
	var center:Vector3=h.land.pos(plots[0]).lerp(h.land.pos(plots[15]),.5)
	h.land._set_shot(center+Vector3.UP*.31,17.8,.83,-.28,true)
	h.notices.hide()
	await capture("pack_field_16")
	h.visit_ui("lot",{"lot":3})
	if h.works_pages.atlas.details.sites.size()!=16:fail("preview of actual beds");return
	await capture("pack_lot_model")
	var sample=h.works_pages.atlas.details
	var view:Vector2=sample.global_position+sample.center(plots[9])
	point_draft(view,true)
	point_draft(view,false)
	await frames(6)
	if sample.chosen!=plots[9]:fail("3D click selected the wrong bed");return
	await capture("pack_selected_bed")
	await key(KEY_ENTER)
	if h.mode!="field" or h.farm_pages.fields.current!=plots[9]:fail("3D bed address");return
	await capture("pack_selected_field")
	await key(KEY_R)
	if h.mode!="field" or h.farm_pages.fields.current!=plots[9]:fail("field remains on one bed");return
	await key(KEY_ESCAPE)
	if h.mode!="lot" or h.works_pages.atlas.details.chosen!=plots[9]:fail("back to selected 3D bed");return
	await click("关闭")
	print("PASS north, empty clearing and 16-bed display")
	h.visit_ui("irrigation",{"group":"n3"})
	await capture("pack_dry_forecast")
	await click("关闭")
	h.visit_ui("farmland",{"group":"n4"})
	await click("放置预制田框")
	var where:Dictionary=h._controller.draft
	var tile:Vector2i=Board.bounds(where).get_center()
	if not t.decorate(Board.make("tile","north",tile)).ok:fail("pavement fixture");return
	h._controller.refresh()
	await tree.create_timer(.41).timeout
	await capture("pack_frame")
	await click("确认铺田框")
	if t.items.loam!=fill-6 or t.farm.members("n4").size()!=1:fail("frame material");return
	var id:String=t.farm.members("n4")[0]
	var floor_id:String=t.layout.item_at("north",tile,true)
	if not t.remove(id,false).ok or t.layout.item_at("north",tile)!=floor_id:fail("floor lost");return
	print("PASS earth, enclosed fields, paid frames and retained pavement")
	await mixed_fields(t,h)

func mixed_fields(t,h) -> void:
	const Board=preload("res://scripts/settlement/SiteBoard.gd")
	const Farm=preload("res://scripts/settlement/Cropland.gd")
	h.visit_ui("farmland",{"group":"n4"})
	await click("选址圈田")
	var area=h._controller
	var beds:=Farm.split(area.draft)
	if beds.size()!=16:fail("expected a vacant northern parcel");return
	t.items.loam=maxi(t.items.loam,12)
	for i in [1,2,5,6,9]:
		var p:=Board.bounds(beds[i]).get_center()
		if t.layout.item_at("north",p,true)=="":t.decorate(Board.make("tile","north",p))
	for i in [1,6]:
		var purchase:Dictionary=t.decorate(beds[i])
		if not purchase.ok:fail("prepare two existing frame fixtures");return
		if not t.remove(purchase.target,true).ok:fail("could not store a filled frame");return
	t.items.loam=11
	var wood:int=t.items.wood
	var cash:int=t.points
	area.refresh()
	await key(KEY_M)
	if area.validation.frames!=5 or area.validation.native!=11:fail("surface assignment");return
	await tree.create_timer(.39).timeout
	await capture("pack_mixed")
	await click("取用旧框")
	await click("补购泥土")
	await key(KEY_H)
	if not area.validation.ok or area.validation.price!={"cost":24,"wood":3,"loam":6}:fail("mixed supplies");return
	await capture("pack_mixed_bill")
	await click("建造 24 点")
	if t.items.loam!=5 or t.items.wood!=wood-3 or t.points!=cash-24 or t.farm.members("n4").size()!=16:fail("mixed accounting");return
	await tree.create_timer(.6).timeout
	await capture("pack_mixed_complete")
	print("PASS mixed farmland, stored frame reuse and purchase")

func evening_farm(t,h) -> void:
	h.close()
	h.place_area("home")
	h.speed=0.
	t.tasks.milestones["3"]=t.day
	t.book.unread.clear()
	h.next_summary=false
	h._pause_for_story=false
	await frames(8)
	h.visit_ui("office",{"focus":"n3"})
	await click("全部轮作")
	await click("3 天")
	await capture("pack_office")
	await click("选择同学")
	await tree.create_timer(.41).timeout
	await capture("pack_crew")
	await click("预估用工")
	if not h.office_pages.notes.get("ok",false):fail("cannot preview handover");return
	await capture("pack_handover")
	await click("确认共管")
	if t.office.status(t)!="queued":fail("schedule missing tonight");return
	await key(KEY_K)
	await click("取消下期共管")
	if t.office.status(t)!="off":fail("schedule survived cancellation");return
	var old:Dictionary=t.items.duplicate()
	var time:float=t.minute
	var visits:int=t.mine_uses
	h.visit_ui("farmland",{"group":"hill"})
	await click("挖矿取土")
	if h.mines.path!="soil" or h.mines.estimate.minutes!=75:fail("short supply route");return
	await capture("pack_mines")
	await click("亲自去")
	await settle_travel(h)
	await tree.create_timer(.55).timeout
	if h.land.zone!="mine":fail("enter mine");return
	await click("左侧矿簇")
	await tree.create_timer(.77).timeout
	await key(KEY_2)
	await tree.create_timer(.77).timeout
	await capture("pack_branch")
	await click("岔路")
	await tree.create_timer(.77).timeout
	if t.items.loam!=old.loam or t.mine.ore.get("loam",0)!=6:fail("cargo paid before leaving");return
	await capture("pack_loam")
	await click("带回小镇")
	await settle_travel(h)
	await tree.create_timer(.37).timeout
	if t.mine or t.mine_uses!=visits+1 or t.minute!=time+75 or t.items.loam!=old.loam+6 or t.items.stone!=old.stone+2 or t.items.copper!=old.copper+2:fail("short trip invoice");return
	h.visit_ui("mines",{"tab":1})
	await click("2 批")
	await capture("pack_forge")
	await click("关闭")
	print("PASS next-day delegation, cancellation and ore + soil trip")

func neighbourhood(t,h) -> void:
	h.place_area("home")
	h.speed=0.
	t.points=2600
	t.items.wood=60
	t.items.stone=40
	t.weather="sunny"
	await frames(10)
	await key(KEY_B)
	await click("镇务")
	if h.mode!="city":fail("town desk");return
	await click("新建住宅")
	await click("青瓦公寓")
	await capture("pack_homes")
	await click("选址建造")
	if h.mode!="planning" or h._controller.confirm.disabled:fail("housing plot");return
	await capture("pack_housing_plan")
	await click("确认立项")
	if h.mode!="projects":fail("housing contract");return
	var house:String=h.here.args.focus
	if not t.projects.has(house) or t.projects[house].at.kind!="apartments":fail("wrong site");return
	h.close()
	for kind in ["commons_park","cottage","bookshop"]:
		var project:Dictionary=t.build(kind)
		if not project.ok:fail("neighbourhood "+str(project.message));return
	for id in t.projects.keys():
		if t.projects[id].get("at",{}).get("kind","") not in t.C.BLOCKS:continue
		t.projects[id].remaining=0
		if not t.complete_project(id).ok:fail("neighbourhood handover");return
	h.land.update_layout()
	h.land.focus_id(house)
	await tree.create_timer(.67).timeout
	await key(KEY_F3)
	if h.mode!="city" or t.city.plan(t).housed<t.staff.roster.size():fail("occupancy");return
	await capture("pack_city")
	await click("分配住房")
	await capture("pack_rooms")
	await click("看路线")
	if h.mode!="map" or h.atlas.street.is_empty():fail("footpath trace");return
	await capture("pack_street")
	var quote:Dictionary=h.atlas.street
	var balance:int=t.points
	await click("铺设石板路")
	if quote.price<=0 or t.points!=balance-quote.price or h.atlas.street.minutes>=quote.minutes:fail("paving or travel time");return
	await click("返回分房")
	await click("分房")
	await click("搬入")
	if t.city.plan(t).address.get(t.staff.roster[0],"")==house:fail("rehouse");return
	await click("设施管理")
	await capture("pack_district")
	await click("关闭")
	print("PASS apartments, facilities, town desk, pedestrian directions and paving")
	await environment_panel(t,h)

func environment_panel(t,h) -> void:
	const Text=preload("res://scripts/settlement/ui/CityText.gd")
	const Book=preload("res://scripts/settlement/ui/PreviewBook.gd")
	if not Text.available("zone.panel_title") or not Text.available("block.bakery_effect"):
		fail("missing exported city catalog");return
	for key in ["bakery","flower_shop","apartments","student/arisu_maid"]:
		if Book.picture(key)==null:fail("missing baked "+key);return
	# Only this end-of-run isolated fixture accelerates the three-night unlock.
	t.city.founded_day=t.day
	t.city.streak=3
	h.notices.hide()
	await key(KEY_F3)
	await click("查看详情")
	if h.here.args.get("tab",0)!=4:fail("zone detail");return
	var before:Dictionary=t.save()
	await click("舒适度")
	await capture("pack_environment")
	await click("展开余项")
	if not h.here.args.get("expanded",false):fail("zone expand");return
	await click("切换片区")
	if h.land.zone!="home" or h.here.args.get("zone","")!="north" or before!=t.save():
		fail("zone switch changed the town or the camera map");return
	await click("新建花房")
	await click("选址建造")
	if h.mode!="planning" or h.land.zone!="north" or not h._controller.validation.ok:
		fail("flower placement in selected zone");return
	await tree.create_timer(.65).timeout
	await capture("pack_zone_preview")
	await click("取消")
	await settle_travel(h)
	print("PASS exported zone catalog, sources, zone selection and footprint preview")

func selection(title) -> void:
	const Terms=preload("res://scripts/settlement/Terms.gd")
	var slots:int=title.saves.size()
	if slots!=1:fail("expected original farm before browsing");return
	var source:String=title.saves[0].path
	var digest:=FileAccess.get_sha256(source)
	await click("四季选章")
	for i in 6:
		if i>0:await click("%02d"%(i+1))
		var code:String=Terms.LIST.keys()[i]
		for j in 80:
			if title.term_menu and title.term_menu.ready and title.term_menu.chosen==code:break
			await tree.process_frame
		if not title.term_menu or not title.term_menu.ready or title.term_menu.chosen!=code:
			fail("missing playable chapter "+code)
			return
		await tree.create_timer(.24).timeout
		await capture("pack_term_"+code)
		if title.term_menu.world.town.minute!=Terms.LIST[code].time[1]:fail("preview progressed time");return
	if Shelf.saves().size()!=slots:fail("preview wrote a save");return
	await click("从这天开始")
	if not await arrive(Shelf.MAIN):fail("enter sample");return
	var t=tree.current_scene.sim_engine.township
	var h=tree.current_scene.valley_hud
	if t.day!=195 or t.minute!=720 or h.mode!="term":fail("unexpected classroom date");return
	await click("回到教学委托")
	await click("回教室答题")
	await tree.create_timer(.43).timeout
	await capture("pack_open_lesson")
	for i in 2:
		if h.mode!="lesson_table" or h._controller.index!=i:fail("review form");return
		var answer:int=h._controller.current.right
		await click(str(answer+1)+" ")
		await click("下一题" if i==0 else "完成复盘")
	await click("回到教学委托")
	await click("安排实作")
	if h.mode!="shift" or h.here.args.day!=196:fail("exercise date");return
	await click("安排采木")
	if t.staff.entry("yuuka_pajama",196,0).get("job")!="wood":fail("missing assignment");return
	await click("关闭")
	t.skip_to(360)
	t.book.unread.clear()
	h._pause_for_story=false
	h.next_summary=false
	await frames(8)
	h.visit_ui("market")
	await click("平日订单")
	await click("选择同学")
	await capture("pack_commerce")
	await click("上午　体力")
	var clerk:Dictionary=t.counter.booking(t,196)
	if not clerk:fail("prepare goods");return
	await click("关闭")
	t.skip_to(540)
	t.book.unread.clear()
	h._pause_for_story=false
	await frames(8)
	var live:Dictionary=t.counter.booking(t,196)
	if not live.has("parcel"):fail("goods missing");return
	var balance:int=t.points
	var invoice:int=live.parcel.amount
	t.skip_to(720)
	h.visit_ui("lessons",{"skill":"营造"})
	await click("签发结业")
	await capture("pack_diploma")
	if not t.lessons.earned("营造","yuuka_pajama") or not t.flags.has("term_done"):fail("graduation");return
	if t.points!=balance+invoice or t.ledger.wholesale!=invoice:fail("wholesale income");return
	await click("关闭")
	if not tree.current_scene._commit_progress():fail("independent town");return
	if Shelf.saves().size()!=slots+1 or FileAccess.get_sha256(source)!=digest:fail("other save modified");return
	var stamp:=FileAccess.open(out.path_join("chapters.ok"),FileAccess.WRITE)
	stamp.store_string("PASS chapters · 6 previews, 1 new town, public class, wholesale and diploma")
	stamp.close()
	print("PASS teaching and wholesale, original farm intact")
	tree.root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
