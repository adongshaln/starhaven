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
	"aru_dress":["门牌上的星","class","read",585,1140,"哼哼，这新招牌隔老远就认得出！歪了一点也是大人的格调。","把布递给她","退几步帮她看看","没错，最后这一颗星由我亲自来。","……真的看得见？那，今天就算大功告成。"],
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

## Named stories take precedence. Other students bring a hobby from the
## registry or an activity linked to their preferred job. Keep the selection
## stable so the invitation always describes the scene that opens.
const HOBBIES:={
	"跑":["堤岸接力","river","stretch",420,1035,"老师，桥头到这棵树刚好一百步。要试试不用表计时吗？","用脚步打拍子","在树下击掌交接","最后十步，我们踩在同一个拍子上了。","轮到老师了。我陪你跑回来。"],
	"阅读":["缺了一页的书","class","read",540,1230,"这一页被人折成了纸船，结局只剩下半行。老师猜，船到哪里去了？","顺流入海","在桥下等人","那就画一片海，夹在最后一页。","你看，纸背上真的写着一个地址。"],
	"音乐":["风里的节拍","parlor","music",600,1230,"我想把檐下风铃的声音记下来，偏偏风一停，就差最后一拍。","用茶匙敲一下","留一拍空白","对，就是这个音。老师再敲一次。","……听。下一阵风接上了。"],
	"绘画":["云的底色","garden","paint",480,1050,"画纸上只剩一小角，老师，最后这一笔画什么？","画上麦穗的影子","留一块白云","看，一下就有风了。","等明天，再画它飘到哪里去了。"],
	"茶":["两只茶杯","parlor","tea",570,1170,"同一壶茶，倒进这两只杯子里，香气好像有些不一样。","先试薄瓷杯","捧起粗陶杯","嗯，细细的，像剥开的橘子皮。","把手也暖热了。下回天冷就用这只。"]
}
const WORKSHOPS:={
	"农艺":["种子信封","garden","watch",450,1050,"这几粒麦子是我从最长的穗子上挑下来的。信封上该写点什么呢？","写下收获的日子","画出田边的树","等下一季发芽，我们就能算出它睡了多久。","好，一眼就能认出它从哪儿来。"],
	"水利":["浮叶小船","river","watch",420,1050,"两片叶子从同一个地方出发，怎么一片总在石头旁边打转？","把树枝挪开","蹲下看看水纹","开船了！这回我们跟到桥下吧。","原来水面下还有一级小台阶。画进图里吧。"],
	"营造":["长凳的高度","garden","paint",480,1070,"图上的长凳刚好坐两个人。旁边再留一点地方，好吗？","留给装菜的篮子","留给路过的同学","对，篮子底下垫块木板，菜叶就不会沾泥了。","那就再添一截，坐三个人也不挤。"],
	"机械":["转得最久的风车","class","read",480,1190,"两只纸风车，一只转得快，一只停得慢。老师觉得差在哪儿？","看看转轴","把两只交换位置","这里垫了颗小珠子。再找一颗，两只就都能转了。","原来门缝里也有风！这次算平手。"],
	"矿务":["会发亮的石头","class","read",540,1190,"这块石头在河边亮得像星星，拿回来却变灰了。","在表面滴一点水","举到窗边慢慢转","又亮起来了。把这滴水也画在旁边吧。","这条细线里藏着一整片星星。老师也看见了吗？"],
	"料理":["面包的最后一角","parlor","tea",480,1200,"最脆的一角总会剩在盘里。大家都想把它留给别人。","掰成两半","切成小块放进汤里","咔嚓。原来两个人一起咬，声音这么响。","这样每个人碗里都有一颗小星星了。"],
	"航务":["纸上的航线","river","watch",450,1050,"老师，水面上有两座桥。一座是真的，另一座只有风停时才看得见。","把倒影也画进去","在桥下标个记号","这张留给我们看，给船上用的我再画一张。","就写「返航时，记得抬头」。我会在这里招手。"],
	"商贸":["没有标价的摊位","class","paint",510,1160,"如果摆一个只交换故事的小摊，老师会带什么来？","第一粒小麦的来历","今天路上听到的笑话","那我把它写在招牌背面，当作开张的纪念。","等、等一下，让我笑完再记。"]
}

static func moment_of(id:String) -> Array:
	if MOMENTS.has(id):return MOMENTS[id]
	var hobby:String=C.Registry.get_entry(id).get("hobby","")
	for word:String in HOBBIES:
		if hobby.contains(word):return HOBBIES[word]
	return WORKSHOPS[C.student_interest(id)]

static func greeting(t,id:String) -> String:
	if id in GREETING:return GREETING[id]
	if t.staff.pupils[id].outing>0:
		return "老师，还记得「%s」吗？那天的事我写进日记了。"%moment_of(id)[0]
	if t.weather in ["rainy","snow"]:return "老师，进来躲一会儿吧。我刚把靠窗的椅子擦干。"
	return {
		"农艺":"刚翻过的土还有一点凉。老师，等会儿一起去看新芽吧。",
		"水利":"昨晚水又涨了一指。我在桥墩上做了个记号。",
		"营造":"老师，等大家坐齐了，咱们量一量需要多长的桌子吧。",
		"机械":"工具箱里多了一枚小螺丝……得弄清楚它原来在哪儿。",
		"矿务":"老师看，这两块石头敲起来，声音竟然差了这么多。",
		"料理":"我在试着把麦子炒香。闻到了吗？",
		"航务":"风转向了。河面上的叶子全贴着这边走呢。",
		"商贸":"我在记大家想要的东西。老师也写一件吧。"
	}[C.student_interest(id)]

static func chat(t,id:String,how:String,bonus:int) -> void:
	var line:String=greeting(t,id)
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
	var details:Array=moment_of(id)
	var key:="activity/"+id
	var question:Dictionary=t.book._choice([{"label":details[6],"id":"left","memory_tag":key+"/left"},
		{"label":details[7],"id":"right","memory_tag":key+"/right"}],"老师的回应",
		[t.book._line(id,details[8],"reply","greet","happy"),t.book._line(id,details[9],"reply","react","")])
	var pages:=[t.book._line(id,details[5],"hobby","greet"),question]
	var props:={"who":id,"setting":details[1],"title":details[0],"at":int(t.minute),"pose":details[2]}
	t.book.log_scene("outing",t.day,pages,C.name_of(id)+"和老师一起度过了半小时，留下了「"+str(details[0])+"」的回忆。",key,props)

static func after_school(t,id:String) -> void:
	var pages:=[t.book._line("narrator","今天的下午班空着。我推开教室门，黑板边的粉笔只剩一小截。","school"),
		t.book._line(id,"老师，今天可以先不看课表吗？","hobby","react"),
		t.book._choice([{"label":"把课表合上。","id":"close","memory_tag":"ST13/close"},{"label":"把窗户打开一点。","id":"air","memory_tag":"ST13/air"}],
			"我们在最后一排坐下。",[t.book._line(id,"嗯。等下课铃响了再走吧。","reply","greet"),
			t.book._line("narrator","窗帘轻轻鼓起来。我们就这么坐了一会儿，谁都没提明天的安排。","wide")])]
	t.book.log_scene("ST13",t.day,pages,C.name_of(id)+"和老师一起在教室里坐了一会儿。","ST13",{"who":id,"setting":"class","at":int(t.minute)})
