extends RefCounted

## Record a snapshot at the point a fact is settled, not when its page is read.
## Playback can only write the reader's position and memories, never the economy.
const ScriptText = preload("res://scripts/settlement/story/FirstYearLines.gd")
const Week = preload("res://scripts/settlement/story/FirstWeek.gd")
const TEXT = ScriptText.EVENTS
const SPOKEN = ScriptText.VOICES
const ORIGINAL := {
	"slot:scout_headcount":"hina_dress","slot:quartermaster":"ako_dress",
	"slot:camp_caretaker":"hoshino","slot:field_spotter":"arisu_maid"
}
const KEYS := {
	"ST01":Week.Text.PROLOGUE_TITLE, "ST02":"第一束麦穗", "ST03":"再添一双筷子",
	"ST04":"两条北路", "ST05":"想学的那件事", "ST06":"三张排程表与第一枚印章",
	"ST07":"田埂上的接力", "ST08":"潮声里的留守日报", "ST09":"海图小记",
	"ST10":"星穗丰收祭","ST11":"第一车矿","ST12":"清晨的四畦",
	"ST13":"留一个下午","ST14":"长桌会议",
}
var records: Array = []
var unread: Array = []
## Player-initiated chapters are kept out of the queue that pauses the clock.
## Rebuilt from records on load, never stored as a second source of truth.
var pending_main:Array=[]
var pending_side:Array=[]
var tags: Dictionary = {}
var leads: Dictionary = {}
var last_main_day := -1
var current: Dictionary = {}
var playhead := 0
var replay := false

func _line(id: String, text: String, cue := "", action := "", emote := "") -> Dictionary:
	return {"speaker":id, "text":text, "cue":cue, "action":action,"emote":emote}

func _choice(options: Array, question := "老师的回应", replies: Array = []) -> Dictionary:
	return {"speaker":"teacher","text":question,"choices":options.duplicate(true),"replies":replies}

func has(key: String) -> bool:
	for event in records:
		if event.key==key: return true
	return false

func log_scene(id: String, day: int, pages: Array, summary: String, key := "", props: Dictionary = {}, play := true) -> bool:
	if key.is_empty(): key=id
	if has(key) or pages.is_empty(): return false
	var entry := {"id":id,"day":day,"key":key,"title":KEYS.get(id,props.get("title",id)),
			"pages":pages.duplicate(true),"summary":summary,"props":props.duplicate(true),
			"choice":"","completed":not play,"skipped":false}
	if props.has("week"):entry.title=props.title
	records.append(entry)
	if play:_queue(entry)
	return true

func _queue(entry:Dictionary) -> void:
	if not entry.props.get("journal_only",false):unread.append(entry.key)
	elif Week.channel(entry)=="side":pending_side.append(entry.key)
	else:pending_main.append(entry.key)

func note(key: String, day: int, title: String, message: String) -> void:
	log_scene("letter",day,[_line("letter",message)],message,key,{"title":title},false)

func opening(day: int) -> void:
	log_scene("ST01",day,_opening_pages(),TEXT.ST01.recap)

func _opening_pages() -> Array:
	var pages := []
	for beat: Dictionary in TEXT.ST01.beats:
		if beat.has("choices"):
			var answers := []
			for option: Dictionary in beat.choices:
				answers.append(_line(ORIGINAL.get(option.reply_speaker,""),option.reply_text,"",
					option.get("reply_action",""),option.get("reply_emote","")))
			pages.append(_choice(beat.choices,beat.prompt,answers))
		elif beat.speaker=="silence":
			pages.append(_line("silence","", "pulse"))
		else:
			var who: String = ORIGINAL.get(beat.speaker,beat.speaker)
			var cue: String = beat.get("camera","")
			var page_data:=_line(who,beat.text,cue,beat.get("action",""),beat.get("emote",""))
			page_data.prop=beat.get("prop","")
			page_data.sound=beat.get("sfx","")
			pages.append(page_data)
	return pages

func _voice(key: String, id: String, fallback: String) -> String:
	return SPOKEN[key].get(id,fallback)

func exam(day: int, data: Dictionary) -> void:
	var student: String = data.who
	var names: Dictionary = data.names
	var first: String = data.first
	var companion: String = data.companion
	var label: String = names[student]
	var rank := int(data.rank)
	var branch := "fail_first" if not data.passed else ("pass_second_holder" if rank==2 else ("pass_retake" if data.retake else "pass_first"))
	var key := "ST06/%s/%s" % [student,branch]
	if rank>=3 and data.passed:
		note(key,day,"新司机 · "+label,label+"通过了农机排程考核，已经可以独立接单。")
		return
	var text: Dictionary=TEXT.ST06
	var pages := []
	var recap: String = text.recap["pass" if data.passed else "fail"].replace("{examinee.name}",label)
	var cue := "classroom"
	if branch=="fail_first":
		var topic: String = data.topic
		recap = "%s 完成了试考，已把「%s」夹进复习本。下次补考免费。" % [label,topic]
		pages.append(_line("narrator","三张排程表摊在桌上。我用铅笔轻轻圈出了出错的地方。\n这次答对 %d 题，还要再看看「%s」。" % [data.score,topic],cue))
		var reaction := _voice("fail",student,"……原来是这里。").replace("{failed_topic_phrase}",topic)
		if student=="arisu_maid" and not data.first_correct:
			reaction="……判定失败了吗。爱丽丝想再看看第一张表。"
		if student=="hina_dress" and data.score==0:
			reaction="……对不起，老师。这几张表我得再理一遍。"
		pages += [_line(student,reaction,"","react","sweat"),_choice(text.choices[branch]),
			_line("narrator","错题折好夹进册子。下一个空班可以免费补考，也可以选一班老师辅导，先休息多久由她决定。"),
			_line(student,_voice("try_again",student,"等我把这张表看懂，想再考一次。"),"","greet")]
	elif branch=="pass_retake":
		pages.append(_line("narrator","桌角还压着那张折了角的旧草稿。上次绊住脚步的那一格，这次干干净净地绕开了。\n印章落下，驾驶资格生效。",cue))
		pages.append(_line(student,_voice("retake",student,"这次终于通过了。"),"stamp","cheer","happy"))
		pages.append(_choice(text.choices[branch],"老师的回应",[
			_line(student,"谢谢老师。这一次总算没有白费。","","greet"),
			_line(student,_voice("draft",student,"留着吧。"))]))
	else:
		var result := ("一整班逐格演练收尾，三道排程题都理清了。" if data.assisted else "连作顺序、收工时间窗、单车不重派。\n排程考核通过了。")
		pages.append(_line("narrator", result+" 农机驾驶资格正式记入「"+label+"」名下。",cue))
		if rank==2:
			recap = text.recap.second.replace("{examinee.name}",label)
			pages.append(_line(student,_voice("second",student,"终于有两个人能轮流值班了。").replace("{first_holder.name}",names.get(first,"前辈")),"stamp","cheer","happy"))
			if data.present and first!=student and first!="":
				pages.append(_line(first,_voice("rotation",first,"现在可以换班了。"),"guest","greet"))
			else:
				pages.append(_line("letter",text.letter+"\n—— "+names.get(first,"同学"),"letter"))
			pages.append(_choice(text.choices[branch]))
		else:
			pages.append(_line(student,_voice("pass",student,"老师，我通过了！"),"stamp","cheer","sparkle"))
			pages.append(_line(student,_voice("bought" if data.tractor else "before_buy",student,"以后可以接机耕任务了。")))
			if companion!="" and companion!=student:
				pages.append(_line(companion,_voice("congrats",companion,"恭喜你，辛苦啦。"),"guest","greet"))
			else:
				pages.append(_line("narrator","还没等我收起笔，才发现桌角有一杯给她留的热茶。","tea"))
			pages.append(_choice(text.choices[branch],"老师的回应",[
				_line(student,_voice("rest",student,"谢谢老师，我去歇一会儿。")),
				_line(student,_voice("promise",student,"约好了。"))]))
	var props := data.duplicate(true)
	props.branch=branch
	log_scene("ST06",day,pages,recap,key,props)

func homecoming(day: int, data: Dictionary) -> void:
	var who: String=data.who
	var author: String=data.keeper
	var branch: String=data.branch
	var group: String={"blocked":"blocked","no_shifts":"quiet","normal_harvest":"normal"}[branch]
	var text: Dictionary=TEXT.ST08
	var recap: String = text.recap.replace("{voyager.name}",data.names[who]).replace("{keeper.name}",data.names.get(author,"留守记录簿"))
	var start := _voice("return",who,"离家一天，惦记的还是那片田。")
	start=start.replace("这八个小时","这大半天").replace("离岸后不能隔海微调","没法亲自到田边")
	var pages := [_line("narrator","傍晚，树梢和屋顶重新从潮雾里露出来。风里有了河湾的味道。","return"),
		_line(who,start,"","react"),_line("report",data.report,"paper")]
	if author!="" and author!=who:
		var post := _voice(group+"_post",author,"明天的事等你们回来一起定。")
		if not data.supper and post.contains("汤"): post="靠岸慢慢走，大家等着你们回来呢。"
		if not data.get("harvest",false) and author=="arisu_maid" and group=="normal":
			post="留守任务完成，等老师和同伴回来汇报！"
		pages.append(_line("letter",post+"\n—— "+data.names.get(author,"值日生")))
	pages.append(_line(who,_voice(group+"_reply",who,"真想快点回去看看。"),"","greet"))
	pages.append(_choice(text.choices[branch]))
	if group=="normal":
		var end := _voice("home",who,"回去吧。")
		if not data.supper and (end.contains("汤") or end.contains("热饭")): end="靠岸啦，回去看看大家吧。"
		pages.append(_line(who,end,"arrival","cheer","happy"))
	log_scene("ST08",day,pages,recap+"\n"+data.report,"ST08",data)

func discovery(day: int, data: Dictionary) -> void:
	var category: String = data.category
	var text: Dictionary=TEXT.ST09
	var key: String=text.clues[category]
	leads[key] = {"island":data.island,"name":data.name,"text":text[category],"day":day}
	log_scene("ST09",day,_island_pages(data),text.recap.replace("{island_name}",data.name),"ST09",data)

func _island_pages(data: Dictionary) -> Array:
	var who: String=data.who
	var category: String=data.category
	var text: Dictionary=TEXT.ST09
	var pages := [_line("narrator","最后一根木榫敲紧，"+data.name+"上的第一处旧设施重新运转起来。","island"),
		_line(who,_voice(category,who,data.benefit),"","greet"),
		_line("narrator",text[category],"clue","react","question"),
		_line(who,_voice(category+"_question",who,"海图边角添了行小字，下次登岛刚好对照。")),
		_choice(text.choices.common),
		_line(who,_voice("farewell",who,"记下来了，该回家了。"),"","greet")]
	return pages

func get_entry(key: String) -> Dictionary:
	for e in records:
		if e.key==key: return e
	return {}

func begin(key := "") -> bool:
	if not current.is_empty(): return false
	if key=="" and not unread.is_empty(): key=unread[0]
	var entry := get_entry(key)
	if entry.is_empty(): return false
	Week.prepare(self,entry)
	replay=entry.completed
	current=entry.duplicate(true) if replay else entry
	if replay and current.has("reply_index"):
		current.pages.remove_at(int(current.reply_index))
	playhead=0 if replay else clampi(int(entry.get("bookmark",0)),0,entry.pages.size()-1)
	return true

func page() -> Dictionary:
	if current.is_empty(): return {}
	return current.pages[playhead]

func next(answer := -1, skip := false) -> bool:
	if current.is_empty(): return false
	var beat := page()
	if not skip:
		if beat.has("choices"):
			if answer<0 or answer>=beat.choices.size(): return false
			var option: Dictionary = beat.choices[answer]
			if not replay:
				tags[option.memory_tag]=true
				current.choice=option.id
				current.choice_text=option.label
			# Store the answer page as a checkpoint. Replays use a private copy.
			if answer < beat.replies.size():
				current.reply_index=playhead+1
				current.pages.insert(playhead+1,beat.replies[answer])
		playhead+=1
		if playhead < current.pages.size():
			if not replay: current.bookmark=playhead
			return false
	if not replay:
		current.completed=true
		current.skipped=skip
		unread.erase(current.key)
		pending_main.erase(current.key)
		pending_side.erase(current.key)
	current={}
	playhead=0
	replay=false
	return true

func save() -> Dictionary:
	return {"active":current.get("key","") if not replay else "","records":records.duplicate(true),"unread":unread.duplicate(),"tags":tags.duplicate(),
			"leads":leads.duplicate(true),"last_main_day":last_main_day}

## Saved pages include dialogue. Refresh only the old edition, using the
## original cast, island and choice, without re-running game events.
func _refresh_legacy_text(entry: Dictionary) -> void:
	var summary:=str(entry.summary)
	if entry.key=="task/P01" and summary.begins_with("小路穿过了河堤"):
		entry.summary=preload("res://scripts/settlement/Commissions.gd").NOTES.P01[4]
		if entry.pages.front() is Dictionary:entry.pages.front().text=entry.summary
		return
	var pages:Array
	if entry.key=="ST01" and summary.begins_with("白光过后，熟悉的"):
		pages=_opening_pages()
		entry.title=KEYS.ST01
		entry.summary=TEXT.ST01.recap
	elif entry.key=="ST09" and summary.contains("旧构件旁") and entry.props is Dictionary:
		var scene:Dictionary=entry.props
		for field in ["who","name","category","benefit"]:
			if not scene.get(field) is String:return
		if not TEXT.ST09.clues.has(scene.category):return
		pages=_island_pages(scene)
		entry.summary=TEXT.ST09.recap.replace("{island_name}",scene.name)
		entry.title=KEYS.ST09
	else:
		return
	# Preserve the page count for resumes saved just after a choice.
	for i in pages.size():
		var prompt:Dictionary=pages[i]
		if not prompt.has("choices"):continue
		for j in prompt.choices.size():
			var option:Dictionary=prompt.choices[j]
			if option.id!=entry.choice:continue
			entry.choice_text=option.label
			if entry.has("reply_index") and j<prompt.replies.size():
				entry.reply_index=i+1
				pages.insert(i+1,prompt.replies[j])
			break
		break
	entry.pages=pages

func restore(raw: Dictionary) -> void:
	current={}
	playhead=0
	replay=false
	records.clear()
	unread.clear()
	pending_main.clear()
	pending_side.clear()
	tags=raw.get("tags",{}).duplicate() if raw.get("tags") is Dictionary else {}
	leads=raw.get("leads",{}).duplicate(true) if raw.get("leads") is Dictionary else {}
	for kind in TEXT.ST09.clues:
		var clue:String=TEXT.ST09.clues[kind]
		if leads.get(clue) is Dictionary and str(leads[clue].get("text","")).contains("祭坛"):
			leads[clue].text=TEXT.ST09[kind]
	last_main_day=int(raw.get("last_main_day",-1))
	if not raw.get("records") is Array: return
	for r in raw.records:
		if not r is Dictionary or not r.get("pages") is Array or r.pages.is_empty() or not r.get("key") is String: continue
		if not r.has_all(["id","day","title","summary","props","choice","completed"]): continue
		if has(r.key) or not r.props is Dictionary: continue
		var entry:Dictionary=r.duplicate(true)
		_refresh_legacy_text(entry)
		records.append(entry)
		if not r.completed:_queue(entry)
	var active_key:String=str(raw.get("active",""))
	if active_key!="" and (active_key in unread or active_key in pending_main or active_key in pending_side):begin(active_key)
