extends "res://tests/test_faculty.gd"
## Run in a disposable, freshly imported editor project. These fixtures are
## built exclusively from a new game and public game commands. Never copy a
## live save, include an editor path, alter a reward, or synthesize a licence.
const Archive=preload("res://scripts/settlement/SaveArchive.gd")
const TARGET:="res://assets/campaign/"
const CARDS:=["club","machine","shore","market","campus","lesson"]
var captured:={}

func _initialize():
	if not OS.has_feature("editor") or not OS.get_user_data_dir().get_file().begins_with("starhaven-"):
		printerr("Use the isolated profile created by verify.py --capture-terms.")
		quit(2)
		return
	if DirAccess.make_dir_recursive_absolute(TARGET)!=OK:
		quit(2)
		return
	campaign_file="user://qa_sampled_town.json"
	run.call_deferred()

func _take(card:String) -> void:
	if card in captured or errors>0:return
	var temp:="user://generated_"+card+".json"
	if not sim.save_to_file(temp):check(false,"capture "+card);return
	var data:=Archive.read(temp)
	if data.is_empty():check(false,"decode "+card);return
	data.erase("saved_msec")
	var encoded:=Archive.encode(data)
	check(not encoded.contains("user://") and not encoded.contains("/Users/") and not encoded.contains("file://"),"portable progress")
	if errors:return
	var path:=TARGET+card+".town"
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if not f:check(false,"write "+path);return
	f.store_string(encoded)
	f.close()
	check(Archive.good(path),"encoded "+card)
	captured[card]=path
	print("SAMPLE ",card," day ",t.day," ",t.minute," cash ",t.points," joy ",t.joy," score ",t.score," people ",t.staff.roster.size()," unread ",t.book.unread," bytes ",encoded.length())
	if card=="club":check(not t.club.invitation(t).is_empty(),"invitation exists")
	if card=="machine":check(t.staff.active_job(t.staff.roster[0]).get("job")=="reap","machine shift active")
	if card=="shore":check(t.sea.landed(),"shore landing")
	if card=="market":check(t.market.stalls.size()>=3 and t.market.open(t),"market in progress")
	if card=="campus":check(t.districts.all_done(),"all six stations")
	if card=="lesson":check(t.lessons.projects.has("营造"),"case review available")

func finish_story():
	super()
	if t.day==1 and t.minute>=1080:_take("club")

func until(hour:int):
	if t.day==9 and t.minute<540 and hour>=12:
		super(9)
		_take("machine")
	super(hour)
	if t.day==10 and hour==10:_take("shore")
	if t.day==76 and hour==14:_take("market")
	if t.day==195 and hour==12:_take("lesson")

func school_year():
	_take("campus")
	super()
	check(captured.has_all(CARDS),"captured all starting points")
