extends "res://tests/test_campaign.gd"

const Episodes=preload("res://scripts/settlement/Terms.gd")
const HealthUI=preload("res://scripts/settlement/ui/HealthPanel.gd")
const Guard=preload("res://scripts/settlement/SaveGuard.gd")

func archive_samples() -> void:
	for key:String in Episodes.LIST:
		start()
		var file:=Episodes.file(key)
		var raw:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(file))
		check(raw.version==3 and raw.seasons.version==3,"original "+key)
		check(Guard.file(raw) and sim.load_from_file(file),"open legacy "+key)
		t=sim.township
		check(t.save().version==4 and t.city.health.latest.is_empty(),"no invented illness "+key)
		var points:=t.points
		var before:Variant=JSON.parse_string(JSON.stringify(t.book.save()))
		save_load()
		var disk:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(SLOT))
		check(disk.version==3 and disk.seasons.version==4,"outer reader retained "+key)
		check(t.points==points and before==JSON.parse_string(JSON.stringify(t.book.save())),"economy and record preserved "+key)

func boundaries() -> void:
	start()
	jump(22)
	var legacy:=t.save()
	legacy.version=3
	legacy.city.erase("health")
	legacy.staff.erase("wake_day")
	check(Town.valid(legacy),"legacy 22:00")
	t.restore(sim,legacy)
	check(t.city.health.latest.is_empty(),"no retrospective capture")
	save_load()
	jump(6)
	for id in t.staff.roster:
		check(t.city.health.debt_of(id)==0 and t.city.health.report(id).is_empty(),"first legacy dawn "+id)
	jump(22)
	var night:=t.city.health.save()
	check(night.latest.size()==4,"first new capture")
	save_load()
	check(night==t.city.health.save(),"same reports at 22:00")
	jump(2)
	save_load()
	jump(6)
	check(HealthUI.warning(t).is_empty(),"no alarm after one night")
	for who:String in t.staff.roster:check(t.city.health.debt_of(who)==1,"debt from one night")
	save_load()
	var saved:=t.city.health.save()
	var staff:=t.staff.save()
	t.staff.wake(t)
	check(t.city.health.save()==saved and t.staff.save()==staff,"same-day wake is idempotent after load")
	for day in range(4,7):
		jump(6)
		if day==4:check(HealthUI.warning(t).get("tired",0)==4,"advance warning before sick leave")
		if HealthUI.warning(t).get("sick",0)>0:break
	var patients:=[]
	for who:String in t.staff.roster:
		if t.city.health.is_sick(who):patients.append(who)
	check(not patients.is_empty(),"illness without a residence")
	if patients.is_empty():return
	var p:String=patients[0]
	var remaining:=t.city.health.sick_days(p)
	save_load()
	check(t.city.health.sick_days(p)==remaining and not HealthUI.roster(t,p).contains("{"),"rest days restored")
	bad(t.staff.assign(t,p,t.day,0,{"job":"wood"}),"cannot work after reload")
	var corrupt:=t.save()
	corrupt.city.health.latest[p].settled="true"
	check(not Town.valid(corrupt),"damaged report rejected")
	jump(6)
	check(t.city.health.sick_days(p)==remaining-1,"one dawn consumes one sick day")

func run():
	SLOT="user://qa_health_migration.json"
	archive_samples()
	boundaries()
	if FileAccess.file_exists(SLOT):DirAccess.remove_absolute(ProjectSettings.globalize_path(SLOT))
	sim.free()
	print("PASS" if errors==0 else "FAIL"," health migration ",tests-errors,"/",tests)
	quit(errors)
