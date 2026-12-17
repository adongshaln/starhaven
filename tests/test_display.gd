extends "res://tests/test_campaign.gd"
const Prefs=preload("res://scripts/settlement/view/VisualPrefs.gd")
const Notes=preload("res://scripts/settlement/ui/Notices.gd")
const Book=preload("res://scripts/settlement/ui/Handbook.gd")
const Art=preload("res://scripts/settlement/view/SeasonModels.gd")
const Light=preload("res://scripts/world/TownLighting.gd")
const PATH:="user://qa_display_config.cfg"

func presets():
	var prefs:=Prefs.new()
	for key:String in Prefs.OPTIONS:
		check(prefs.index(key)==Prefs.DEFAULT[key],"factory "+key)
		check(not prefs.set_pick(key,-1) and not prefs.set_pick(key,Prefs.OPTIONS[key].size()),"bounds "+key)
		for index in Prefs.OPTIONS[key].size():
			check(prefs.set_pick(key,index) and prefs.index(key)==index,"control "+key+" "+str(index))
	check(prefs.less_motion() and prefs.instant_text(),"accessibility")
	check(prefs.write_to(PATH),"save")
	var other:=Prefs.new()
	check(other.read_from(PATH) and other.values==prefs.values,"reload")
	for k in [["motion",false],["weather",-10],["fps","30"],["quality",{}],["exposure",8],["pace",1.2]]:
		var cfg:=ConfigFile.new()
		cfg.set_value("screen",k[0],k[1])
		cfg.save(PATH)
		check(other.read_from(PATH) and other.values==Prefs.DEFAULT,"invalid entry "+k[0])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	check(not other.read_from(PATH) and other.values==Prefs.DEFAULT,"missing file")
	var sky:=Light.new()
	var env:=Environment.new()
	for weather in C.WEATHER:
		for hour in [2,6,12,17,19,23]:
			var prev:=.0
			for i in Prefs.BRIGHTNESS.size():
				prefs.set_pick("exposure",i)
				sky.sample(hour,weather,env)
				prefs.sample(env)
				check(env.tonemap_exposure>prev,"increasing brightness "+weather)
				prev=env.tonemap_exposure
				sky.sample(hour,weather,env)
				prefs.sample(env)
				check(is_equal_approx(prev,env.tonemap_exposure),"no accumulated exposure")
	prefs.reset()
	check(not prefs.less_motion() and not prefs.instant_text(),"reset")

func notices():
	for i in Notes.TABS.size():
		check(Notes.read(i).length()>200,"offline text "+Notes.TABS[i])
	check(Notes.music().contains("Kistol") and Notes.music().contains("Ylmir"),"attribution table")
	check(Notes.parts().contains("Godot Engine") and Notes.terms().contains("Expat"),"built-in license")
	check(Notes.read(2)==Engine.get_license_text(),"matching runtime")
	var models:=Art.new()
	check(Book.PAGES.size()==Book.TITLES.size(),"manual tabs")
	var topics:={}
	for section:Array in Book.PAGES:
		for entry in section:
			check(entry.size()>=5 and entry[0] not in topics,"manual link "+entry[0])
			check(ResourceLoader.exists(models.asset_path(entry[2])),"manual 3D preview "+entry[2])
			topics[entry[0]]=true

func _letters(where:String,chars:Dictionary) -> void:
	for file in DirAccess.get_files_at(where):
		if not file.ends_with(".gd"):continue
		var source:=FileAccess.get_file_as_string(where.path_join(file))
		for i in source.length():
			var c:=source.unicode_at(i)
			if c>=0x20:chars[c]=true
	for folder in DirAccess.get_directories_at(where):
		if not folder.begins_with("."):_letters(where.path_join(folder),chars)

func glyphs():
	if OS.get_name()!="macOS" or "Arial Unicode MS" not in OS.get_system_fonts():return
	const U=preload("res://scripts/settlement/ui/Breeze.gd")
	var chars:={}
	_letters("res://scripts/settlement",chars)
	check(chars.size()>1000,"extracted in-game text")
	for font:Font in [U.theme().default_font,U.bold(),U.title_font()]:
		var missing:=""
		for c:int in chars:
			if not font.has_char(c):missing+=String.chr(c)
		check(missing=="","font coverage "+font.get_font_name()+" · "+missing)
	print("CHECK ",chars.size()," glyphs across 3 styles")

func run():
	glyphs()
	presets()
	notices()
	print("FAIL" if errors else "PASS"," display and notices ",tests-errors,"/",tests)
	quit(1 if errors else 0)
