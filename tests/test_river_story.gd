extends SceneTree

const Book=preload("res://scripts/settlement/story/Chronicle.gd")
const Terms=preload("res://scripts/settlement/Terms.gd")
const Tasks=preload("res://scripts/settlement/Commissions.gd")
var tests:=0
var errors:=0

func check(value:bool,label:String):
	tests+=1
	if not value:
		errors+=1
		printerr("FAIL ",label)

func opening(answer:int):
	var book:=Book.new()
	book.opening(1)
	check(book.begin(),"start prologue")
	check(book.page().text.contains("河湾"),"wake by the river")
	for i in 7:book.next()
	check(book.page().choices.size()==2,"two replies")
	var selected:Dictionary=book.page().choices[answer]
	var reply:Dictionary=book.page().replies[answer]
	book.next(answer)
	var snap:=book.save()
	var loaded:=Book.new()
	loaded.restore(snap)
	check(loaded.page()==reply,"resume on chosen reply")
	check(loaded.tags.has(selected.memory_tag),"preserve selected memory")
	loaded.next()
	check(loaded.page().text.contains("麦子"),"both paths return control at the wheat")
	loaded.next()
	var before:=loaded.save()
	check(loaded.begin("ST01"),"replay")
	for i in 7:loaded.next()
	loaded.next(1-answer)
	loaded.next(-1,true)
	check(loaded.save()==before,"replay does not replace the original answer")

func archived(id:String):
	var data:Dictionary=JSON.parse_string(FileAccess.get_file_as_string(Terms.file(id)))
	var raw:Dictionary=data.seasons.book
	var copy:=raw.duplicate(true)
	var book:=Book.new()
	book.restore(raw)
	var current:=book.get_entry("ST01")
	check(current.summary==Book.TEXT.ST01.recap,id+" current summary")
	check(current.pages[0].text==Book.TEXT.ST01.beats[0].text,id+" river opening")
	check(current.pages[3].text.contains("第五只碗"),id+" count five bowls")
	check(current.choice==raw.records[0].choice and raw.tags==book.tags,id+" remembered answer")
	check(current.pages.size()==raw.records[0].pages.size(),id+" page count")
	check(raw==copy,id+" input untouched")
	for note in book.records:
		if note.key=="task/P01":check(note.summary==Tasks.NOTES.P01[4] and note.pages[0].text==note.summary,id+" port receipt")
		if note.id=="ST09":
			check(note.title==Book.KEYS.ST09 and note.pages[2].text==Book.TEXT.ST09[note.props.category],id+" island entry")
			check(note.summary.contains(note.props.name),id+" actual name")
	for kind in Book.TEXT.ST09.clues:
		var key:String=Book.TEXT.ST09.clues[kind]
		if book.leads.has(key):check(book.leads[key].text==Book.TEXT.ST09[kind],id+" recorded island detail")
	var second:=Book.new()
	second.restore(book.save())
	check(second.save()==book.save(),id+" idempotent")
	# The legacy sample remembered the meal. Simulate a save right after
	# choosing the other answer, with the old reply already in the pages.
	var first:Dictionary=raw.records[0]
	first.choice=first.pages[7].choices[1].id
	first.completed=false
	first.bookmark=first.reply_index
	raw.active="ST01"
	second.restore(raw)
	check(second.page()==current.pages[7].replies[1],id+" original reply position")
	check(second.current.choice_text==current.pages[7].choices[1].label,id+" original choice ID")

func _initialize():
	opening(0)
	opening(1)
	var skipped:=Book.new()
	skipped.opening(1)
	skipped.begin()
	skipped.next(-1,true)
	check(skipped.tags.is_empty() and skipped.records[0].skipped,"skipping does not choose")
	for kind in Book.TEXT.ST09.clues:
		for who in Book.ORIGINAL.values():
			var book:=Book.new()
			book.discovery(13,{"category":kind,"who":who,"island":"test","name":"试航岛","benefit":"ok"})
			var item:=book.get_entry("ST09")
			check(item.pages[2].text==Book.TEXT.ST09[kind],kind+" observation")
			check(item.pages[3].text==Book.SPOKEN[kind+"_question"][who],who+" reaction")
			check(item.pages[4].choices.size()==2 and item.summary.contains("试航岛"),kind+" island choices")
	for id in Terms.LIST:archived(id)
	print("PASS" if not errors else "FAIL"," river story ",tests-errors,"/",tests)
	quit(int(errors>0))
