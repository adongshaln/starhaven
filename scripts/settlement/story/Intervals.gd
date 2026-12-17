extends RefCounted

## Short playable interactions. Only the three imported readings are attributed
## to the scenario draft. Rapport, time and duties are settled by the town.
const C=preload("res://scripts/settlement/Charter.gd")
const Lines=preload("res://scripts/settlement/story/FirstYearLines.gd")
const MOMENTS:={
	"arisu_maid":["冒险日志","class","read",720,1275,"第一页只有一粒麦子。老师，这里的第二页，请您也写一句。","收成的日期","大家的名字","在这一天，爱丽丝发现了可以留种的麦子！","那就要把没来田里的同伴也写上。她们也在这里呀。"],
	"hina_dress":["一整首曲子","parlor","tea",1080,1275,"……这首还存在手机里。老师，要一起听完吗？","把茶放到手边","把今天的闹钟关掉","嗯。趁它还热。","……谢谢。最后这一段，平常总是听不到。"],
	"ako_dress":["手账的颜色","class","read",660,1230,"蓝色是材料，黄色是工期。剩下这一叠，老师觉得该用在哪里？","记下谁替过班","记下自己的休息","一人一张。下次见到她们，我要当面说谢谢。","……给自己留一页？咳，我已经把这十分钟写进去了。"],
	"hoshino":["河边的午觉","river","watch",690,930,"这块石头刚刚晒暖。老师，旁边还空着一点哦。","陪她看会儿水","在树荫里等她醒来","看见了吧？刚才云在水里翻了个身。","……啊。老师也打了个盹呀。"],
	"shiroko_riding":["堤岸慢跑","river","stretch",360,1065,"嗯。这里的河道比地图上要弯一点。","沿河跑一小段","在桥头量一下步数","跟着我就好，前面有树荫。","我数到这儿。老师，下次换条路？"],
	"yuuka_pajama":["能看懂的账","class","read",600,1230,"这一笔是明天的种子钱。要是只写一个总数，很容易忘。","给种子钱画个圈","多留一列晚餐","这样一看，就知道还能添几块田了。","这列我来填吧。第一行就写今天。"],
	"noa_pajama":["小小的标本","class","read",660,1220,"这颗石头的颜色，放在灯下和拿到窗边看，完全不同呢。","写上拾到的时间","在纸上描下轮廓","这样，下回还可以去同一时间看看。","老师的笔迹也会留在这页上。"],
	"momoi_maid":["地图背面","class","paint",780,1230,"这个岔路要先绕一圈才能出去！老师，猜猜出口在哪边？","试试右边的暗道","先往出发点走","咦，怎么一下子就猜到了！","等等，这条路还真能从背面绕过去……"],
	"midori_maid":["叶脉的拓印","garden","paint",540,1050,"叶背这一边朝上，轻轻地涂就会显出来。","挑一片大叶子","把两片排在一起","看，这条细细的线一直伸到了尖上。","像两棵小小的树。可以把这张送给姐姐吗？"],
	"mika":["第一块蛋糕","parlor","tea",840,1215,"老师帮我看一下？这样切，每一块就都有果子了吧。","把第一块留给同桌","再拿一只盘子","那我去叫她，别让她知道是哪一块。","嗯，再小一块也可以分到嘛。"],
	"mari_idol":["花架下的风","garden","watch",435,1095,"风到这里，叶子碰在一起的声音就很清楚了。","一起安静听听","把窗户再打开一点","……好像连呼吸也慢下来了。","听，还有远处传过来的铃声。"],
	"kazusa_band":["回声","parlor","music",840,1220,"这边弹一下，尾音会晚一点才没掉。","再试一小节","用指尖打拍子","行啊，老师别嫌我一直重复同一段。","就这个速度。刚好。"],
	"aru_dress":["门牌上的星","class","read",585,1140,"看好了，老师。招牌就该亮到从街对面也能认出来！","把布递给她","退几步帮她看看","没错，最后这一颗星由我亲自来。","……真的看得见？那，今天就算大功告成。"],
	"kisaki":["茶与斜阳","river","tea",990,1170,"现在还烫。正好，等那片影子移过桌沿。","把杯盖揭开","等最后一点日光","嗯。茶香先出来了。","时候到了。老师，请。"]
}
const GREETING:={
	"arisu_maid":"爱丽丝在找一颗适合夹进日记里的小石子。老师，您看这颗怎么样？",
	"hina_dress":"……老师也在这里。要坐一会儿吗？",
	"ako_dress":"我已经把今天的事情写下了。……嗯，空白的那一行也要留着。",
	"hoshino":"呜嘿~ 老师也来借这块地方晒太阳呀？",
	"shiroko_riding":"嗯，今天换了一条回来的路。","yuuka_pajama":"我把零头也记下来了。老师，别忘了给自己留一点。",
	"noa_pajama":"今天的页脚，还能再添一件小事呢。","momoi_maid":"老师，你来得正好！帮我看看这个地方怎么绕过去？",
	"midori_maid":"我刚刚在纸角画了一片叶子。老师也喜欢这种颜色吗？","mika":"刚才数了两遍，幸好还多摆了一只小碟子。",
	"mari_idol":"老师，坐这边吧。这里安静些。","kazusa_band":"总算把那段记下来了。你要不要听听？",
	"aru_dress":"老师，正好！今天的成果，要从哪个地方说起呢？","kisaki":"老师，喝完这一杯再走也来得及。"
}

static func chat(t,id:String,how:String,bonus:int) -> void:
	var line:String=GREETING[id]
	var title:="歇一会儿"
	var act:="greet"
	if how=="thanks":
		line=Lines.VOICES.thanks.get(id,"谢谢老师。今天花的工夫，有人看见了呢。")
		title="今天辛苦了"
	elif how=="last_two":
		line=Lines.VOICES.last_two.get(id,"这锅刚够分，先给大家盛上吧。")
		title="锅里的两把麦子"
	elif how=="late":
		line=Lines.VOICES.late.get(id,"老师，天已经很晚了。剩下的明天再办吧。")
		title="留到明天"
		act="react"
	elif how=="quiet":
		line={"arisu_maid":"老师，可以先在这里存个档吗？爱丽丝想休息一下。",
			"hina_dress":"……有一点累。我想先坐在这里，什么也不做。",
			"ako_dress":"我想把下一班的时间先空出来。……是的，这次是给自己。",
			"hoshino":"老师，大叔今天想早点收工呢。可以在这儿歇一会儿吗？"}.get(id,"老师，想留一点时间给自己。")
		title="留个空档"
		act="react"
	var p:Dictionary=t.staff.pupils[id]
	var latest:Dictionary=p.hist.back() if not p.hist.is_empty() else {}
	var intro:=""
	if how=="thanks" and not latest.is_empty():
		for work:Dictionary in p.hist.slice(-2):
			if work.day==t.day and work.job!="rest":intro="今天的记录上写着「"+str(work.msg)+"」。我对"+C.name_of(id)+"说，今天辛苦了。"
	elif how=="last_two":intro="厨房刚用上最后两份小麦。锅沿浮起了一圈热气。"
	var pages:=[]
	if intro!="":pages.append(t.book._line("narrator",intro,"near"))
	pages.append(t.book._line(id,line,"talk",act,"happy" if how=="thanks" else ""))
	var summary:=C.name_of(id)+"和老师坐了一会儿。"+("信任 +%d。"%bonus if bonus>0 else "")
	var key:="moment/%s/%d"%[id,t.day]
	var room:="parlor" if how in ["late","last_two"] or t.minute>1080 or t.weather in ["rainy","snow"] else "river"
	t.book.log_scene("moment",t.day,pages,summary,key,{"who":id,"setting":room,"title":C.name_of(id)+" · "+title,"at":int(t.minute),"topic":how})
	# Preserve firsts and recent meetings without growing every daily chat forever.
	var history:=[]
	for record:Dictionary in t.book.records:
		if record.id=="moment" and record.props.get("who","")==id and record.completed:history.append(record)
	if history.size()>8:t.book.records.erase(history[1])

static func outing(t,id:String) -> void:
	var details:Array=MOMENTS[id]
	var key:="activity/"+id
	var question:Dictionary=t.book._choice([{"label":details[6],"id":"left","memory_tag":key+"/left"},
		{"label":details[7],"id":"right","memory_tag":key+"/right"}],"老师的回应",
		[t.book._line(id,details[8],"reply","greet","happy"),t.book._line(id,details[9],"reply","react","")])
	var pages:=[t.book._line(id,details[5],"hobby","greet"),question]
	var props:={"who":id,"setting":details[1],"title":details[0],"at":int(t.minute),"pose":details[2]}
	t.book.log_scene("outing",t.day,pages,C.name_of(id)+"和老师一起度过了半小时。"+C.STUDENTS[id][2]+"，这件事终于做到了。",key,props)

static func after_school(t,id:String) -> void:
	var pages:=[t.book._line("narrator","今天的下午班空着。我推开教室门，黑板边的粉笔只剩一小截。","school"),
		t.book._line(id,"老师，今天可以先不看课表吗？","hobby","react"),
		t.book._choice([{"label":"把课表合上。","id":"close","memory_tag":"ST13/close"},{"label":"把窗户打开一点。","id":"air","memory_tag":"ST13/air"}],
			"我们在最后一排坐下。",[t.book._line(id,"嗯。等下课铃响了再走吧。","reply","greet"),
			t.book._line("narrator","窗帘轻轻鼓起来。我们就这么坐了一会儿，谁都没提明天的安排。","wide")])]
	t.book.log_scene("ST13",t.day,pages,C.name_of(id)+"和老师一起在教室里坐了一会儿。","ST13",{"who":id,"setting":"class","at":int(t.minute)})
