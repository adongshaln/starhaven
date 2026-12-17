extends "res://scripts/settlement/ui/Desk.gd"

const FestivalPages=preload("res://scripts/settlement/ui/FestivalPages.gd")
var social_pages:=preload("res://scripts/settlement/ui/AfterPages.gd").new()
var station_register:=preload("res://scripts/settlement/ui/DistrictPages.gd").new()
var album:=preload("res://scripts/settlement/ui/AlbumPages.gd").new()
var lesson_pages:=preload("res://scripts/settlement/ui/LessonPages.gd").new()
var crop_pages:=preload("res://scripts/settlement/ui/CropPages.gd").new()
var orders_pages:=preload("res://scripts/settlement/ui/CounterPages.gd").new()
var market_pages:=preload("res://scripts/settlement/ui/MarketPages.gd").new()
var preserving:=preload("res://scripts/settlement/ui/FruitPages.gd").new()
var groves:=preload("res://scripts/settlement/ui/GrovePages.gd").new()
var islands:=preload("res://scripts/settlement/ui/CouncilPages.gd").new()
var office_pages:=preload("res://scripts/settlement/ui/FarmOfficePages.gd").new()
var practicum:=preload("res://scripts/settlement/ui/PracticumPages.gd").new()
var duty:=preload("res://scripts/settlement/ui/DutyBook.gd").new()
var festival_pages:=FestivalPages.new()
const FarmPages=preload("res://scripts/settlement/ui/FarmPages.gd")
var farm_pages:=FarmPages.new()
const WorksPages=preload("res://scripts/settlement/ui/WorksPages.gd")
var works_pages:=WorksPages.new()
var pause_book:=preload("res://scripts/settlement/ui/PauseBook.gd").new()
var picture:=preload("res://scripts/settlement/ui/DisplayPanel.gd").new()
var mixer:=preload("res://scripts/settlement/ui/SoundPages.gd").new()
const CarePages=preload("res://scripts/settlement/ui/CarePages.gd")
var care_pages:=CarePages.new()
var bond_pages:=preload("res://scripts/settlement/ui/BondPages.gd").new()
const SchoolPages=preload("res://scripts/settlement/ui/SchoolPages.gd")
var school_pages:=SchoolPages.new()
const JournalPages=preload("res://scripts/settlement/ui/JournalPages.gd")
var journal_pages:=JournalPages.new()
const SeaPages=preload("res://scripts/settlement/ui/SeaPages.gd")
var voyages:=SeaPages.new()
var mines:=preload("res://scripts/settlement/ui/MinePages.gd").new()
var recruit_pages:=preload("res://scripts/settlement/ui/RecruitPages.gd").new()

func make_page(which:String,args:Dictionary) -> void:
	if which=="recruit":
		recruit_pages.render(self,args)
		return
	recruit_pages.stop_bgm(false)
	if which=="term":
		_term_page()
		return
	if which=="club":
		social_pages.render(self,args)
		return
	if which=="districts":
		station_register.render(self,args)
		return
	if which=="lessons":
		lesson_pages.render(self,args)
		return
	if which=="rotation":
		crop_pages.render(self,args)
		return
	if which=="orders":
		orders_pages.render(self,args)
		return
	if which in ["market","market_stock"]:
		market_pages.render(self,which,args)
		return
	if which=="preserves":
		preserving.render(self,args)
		return
	if which=="grove":
		groves.render(self,args)
		return
	if which=="council":
		islands.render(self,args)
		return
	if which=="office":
		office_pages.render(self,args)
		return
	if which=="album":
		album.render(self,args)
		return
	if which in ["practicum","cooperate"]:
		practicum.render(self,which,args)
		return
	if which=="reopen":
		duty.reopen(self)
		return
	if which=="duty":
		duty.render(self,args)
		return
	if which in FestivalPages.KEYS:
		festival_pages.render(self,which,args)
		return
	if which in FarmPages.KEYS:
		farm_pages.render(self,which,args)
		return
	if which in WorksPages.KEYS:
		works_pages.render(self,which,args)
		return
	if which=="bond":
		bond_pages.render(self,args)
		return
	if which in CarePages.KEYS:
		school_pages.h=self
		school_pages.t=t
		school_pages.s=t.staff
		care_pages.render(self,which,args)
		return
	if which in SchoolPages.KEYS:
		school_pages.render(self,which,args)
		return
	if which in JournalPages.KEYS:
		journal_pages.render(self,which,args)
		return
	if which in SeaPages.KEYS:
		voyages.render(self,which,args)
		return
	match which:
		"mines":mines.menu(self,args)
		"options":_settings()
		"picture":
			panel_page("画面与阅读","四季篇",661,616)
			picture.render(body,land)
			footer("完成",back)
		"snapshot":_save_copy()
		"audio","jukebox":mixer.render(self,which)
		_:
			panel_page("镇务手册","",520,310)
			paragraph(t.tasks.goal(t)[1])
			footer("返回河湾",close)

func _term_page() -> void:
	var key:=t.Terms.pending(t)
	if key=="":
		panel_page("四季选章","已经可以自由经营",550,276)
		paragraph("这座镇已经有了独立存档。随时可以回标题选择另一章。")
		footer("继续经营",close)
		return
	var page:Dictionary=t.Terms.LIST[key]
	panel_page(page.title,"四季选章   ·   "+C.date(t.day)+"  "+C.clock(t.minute),691,435)
	inline_item(body,page.goal,page.blurb,page.asset,U.MINT,102)
	section("接下来")
	paragraph(page.how,U.INK)
	paragraph("这份进度单独保存为「"+t.star_name+"」。完成后可以继续经营，收起提示不会丢失进度。")
	footer("收起提示",_hide_term,U.SOFT)
	footer("先去看看",close,U.MINT)
	footer(page.action,_begin_term.bind(key))

func _hide_term() -> void:
	if handle(t.Terms.hide(t),true):_save_now()

func _begin_term(key:String) -> void:
	close()
	match key:
		"club":_open_invitation()
		"machine":accompany("arisu_maid")
		"shore":visit_ui("isle_work" if t.sea.landed() else "sea")
		"market":
			if t.market.open(t):open_stalls()
			else:visit_ui("market")
		"campus":visit_ui("districts",{"id":"river_wheel"})
		"lesson":visit_ui("lessons",{"skill":"营造","tab":1})

func _settings() -> void:
	pause_book.render(self,here.args)

func _save_copy() -> void:
	panel_page("另存一座小镇",C.date(t.day),566,420)
	var card:=block(body,U.MINT)
	U.label(card,t.star_name+"    "+C.clock(t.minute),18,U.IRIS,true)
	U.label(card,"%d 点　幸福 %d　建设 %d"%( [t.points,t.joy,t.score] ),15,U.INK)
	paragraph("副本会保留现在的田地、班表、剧情选择和岛屿。你仍留在原来的小镇，日后可从标题页选择副本。")
	var edit:=LineEdit.new()
	edit.max_length=12
	edit.text=t.star_name.left(9)+"·副本"
	edit.placeholder_text="给副本起个名字"
	edit.add_theme_stylebox_override("normal",U.frame(U.SOFT,13,8,9,U.LINE))
	edit.add_theme_stylebox_override("focus",U.frame(U.VOID,13,8,9,U.TIDE))
	edit.add_theme_font_size_override("font_size",17)
	edit.add_theme_color_override("font_color",U.INK)
	edit.add_theme_color_override("caret_color",U.INK)
	edit.add_theme_color_override("selection_color",U.IRIS)
	edit.add_theme_color_override("font_selected_color",U.PAPER)
	edit.custom_minimum_size.y=45
	edit.select_all_on_focus=true
	body.add_child(edit)
	var result:=U.label(body,"",14,U.DANGER)
	footer("取消",back,U.SOFT)
	footer("保存独立副本",_write_copy.bind(edit,result),U.IRIS)

func _write_copy(edit:LineEdit,result:Label) -> void:
	var title:=edit.text.strip_edges()
	if title=="":result.text="给副本起个名字吧。";return
	var host:=get_parent()
	if host==null or not host.has_method("save_independent_town") or not host.save_independent_town(title):
		result.text="未能保存，请检查磁盘空间和写入权限。"
		return
	back()
	toast("已另存「"+title+"」　·　仍在原镇经营")

func _switch_life(key:String) -> void:
	t.set(key,not t.get(key))
	t.pulse("setting")
	redraw()

func _switch_morning() -> void:
	t.pause_at_dawn=not t.pause_at_dawn
	next_summary=false
	t.pulse("setting")
	redraw()

func _toggle_music() -> void:
	get_parent().audio_manager.toggle_mute()
	redraw()

func _to_title() -> void:
	title_requested.emit()

func _area_buttons() -> void:
	super()
	if land.zone=="mine":mines.show_area(self)
	elif land.zone in ["map","aboard","island"]:voyages.show_area(self)

func tick(delta:float) -> void:
	if mode in ["audio","jukebox"]:mixer.update()
	super(delta)
	if land.zone=="mine" and mode=="":mines.refresh(delta)
	elif land.zone in ["map","aboard","island"] and mode=="":voyages.tick()

func close() -> void:
	recruit_pages.cleanup_all(false)
	super()

func _exit_tree() -> void:
	recruit_pages.cleanup_all(true)

func _unhandled_input(e:InputEvent) -> void:
	if recruit_pages._active_stage!=null and is_instance_valid(recruit_pages._active_stage):
		return
	if land!=null and land.zone=="mine" and mode=="":
		mines.input(e)
		return
	if land!=null and land.zone in ["map","aboard","island"] and mode=="":
		voyages.input(e)
		return
	super(e)
