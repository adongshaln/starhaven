extends RefCounted
## Each answer links to a working screen. Maintain the same navigation stack as
## the rest of the desk so the teacher can try an action and return to the page.
const U=preload("res://scripts/settlement/ui/Breeze.gd")
const C=preload("res://scripts/settlement/Charter.gd")
const TITLES:=["第一天","田地与粮食","建镇与用水","同学与班表","群岛与轮航","节庆与记录"]
const PAGES:=[
	[
		["打开老师的书包","按 Tab 或点右下角书包。校园、田园和小镇都在里面。用 Q 和 E 翻页，方向键挑选，回车打开。","ui_satchel","打开书包","satchel"],
		["先排上午班","8 时上工，中午交班。下午班从 14 时到 18 时。先看值日簿，按需要安排采木、采石和收田，留一个人下午休息。","duty_book","值日簿","duty",{"tab":0}],
		["没有小镇点数","第一畦已经熟了。收下三份麦子，送到水晶祭坛能得 39 点。留下 30 点建露天食堂，先别把晚餐也卖掉。","sample_wheat","去祭坛","altar"],
		["给今晚留两份粮","晚间 22 时开饭。一锅普通餐用两份同种作物，够四人吃。留两份胡萝卜做饭，另两份可以完成爱丽丝的心愿。","stockpot","看晚餐","kitchen"],
		["试种麦子和普通田","试种田浇透后很快成熟。普通作物看傍晚的水，午夜算一天。空格暂停，X 跳到下一时段。菜单打开时小镇不会走时。","watering_can","看田况","field"],
		["怎么追踪一封委托","按 H 打开公告栏，Q 和 E 切换分类，上下选信。接单后点「置顶到主画面」，缺少的物资和期限会显示在田边。取消置顶可以继续保留委托。","ui_letter","在办委托","tasks",{"tab":3}],
		["下一步做什么","每个阶段都有可追踪的目标。公告栏每天提供心愿，也能查看公共工程，确认交付进度和回信。","guest_board","看目标","tasks"]
	],
	[
		["泥地大田和预制田框","按 B 选「建造农田」。在天然泥地调节行列圈田，每四畦用一份木料。铺装、岩基和加固地面用预制田框，每畦填六份泥土。原地改造会保留作物。","ui_cropland","建造农田","farmland"],
		["圈田时怎么试喷","选址时按 V 再拖动，或按住 Shift 拉框，松手预览。G 看地质，R 旋转，H 看基础喷头范围。青色畦能浇透，橙色畦要调整。确认圈田不含喷头。","spray4","去圈田","farmland"],
		["同一片地有石板","选址时按 M 逐畦配框。天然泥地用围栏，遇到硬地的畦才填土。取用旧框或补购泥土要主动选择。按 H 看喷头能否覆盖。","ui_loam","建造农田","farmland"],
		["泥土不够怎么办","按 B 选建造农田，再选挖矿取土。两站后按 3 走岔路，带六份泥土和两份石料回镇。也可以花十二点订一袋，或开垦一片北原。","ui_loam","看看泥土","farmland",{"step":"buy"}],
		["田区一览和扩种","按 6 后打开田区一览。按缺水或可收筛选，Q、E 换页。河湾新开的田按地段单独编号，和菜园、温室共用井水。","ui_plot","田区一览","farms"],
		["巡田和逐畦照料","按 6 开关巡田，点标记或右键查田况。老师每次只照料一畦，整片田可交给同学或喷灌。Q 和 E 切换田区。","ui_can","看田况","field"],
		["七件工具怎么换","点左下角手套，或按 1 到 5 快选随手、浇水、播种、收获和查看。整地能搬动设施，堆肥能养地。","ui_glove","工具袋","tools"],
		["种子能不能跨季","每季 14 天。播种看季节，已经长在田里的作物能留下。温室可以跨季播种，玻璃顶会挡雨。夏天或温室的番茄能再收一茬。","seed_sack","种子册","seeds"],
		["缺水会怎样","傍晚 18 时检查水分。干着的田会少长一天。提前浇水或安排浇水班，借收工预估看看下午还有几畦需要照料。","watering_can","看预估","outlook"],
		["青豆、堆肥和休耕","连种同类作物消耗更多肥力。收青豆能养地，空畦休耕一整天也有帮助。田框能搬走，地里的肥力和前作留在原处。","sample_bean","去田里","field"],
		["为什么今天卖价变低","每种作物前 12 份按当天行情出售。再多就要打折。幸福达到 60 的早晨有加成，品质和当日偏好也会提高报价。","grain_scale","看报价","altar"],
		["照料果树","修井后按 O 进果苗铺。果树需要天然土层，长成后每年结果。同种开花树在 6 米内同日浇水可以授粉。落叶树冬天休眠，蜜橘仍需浇水。","peach_tree","四季果园","grove"],
		["把水果留到明年","收下第一批果实后可建林间果坊。每三份同种果实配一份木料，做果酱、罐头、果干或蜜橘露。果坊产品能跨年保存。","fruit_house","去果坊","preserves"],
		["库满与预留","预留挡住误献祭，做饭仍然能用。粮仓满了先清点库存，可交委托、做饭或出售。开工中的班次也会占仓位。","barn","看库存","altar"]
	],
	[
		["看地图找同学和设施","按 M 打开当前区域的实景导览。点地标就能前往。来到北原后再按 M，可以点选 24 片地块。","ui_atlas","看地图","map",{"tour":0}],
		["住房与镇务","按 F3 查看镇务。食堂启用后能建小屋和公园。为每个人安排正式床位和步行可达的娱乐座位，保持供水和晚餐，连续达标三晚即可建镇。","cottage","打开镇务","city"],
		["两区环境与选址","正式建镇后，镇务总览的本区状态可点开查看河湾与北原的幸福、舒适、噪音和净污染。点指标查看来源，点定位前往建筑。选址时面板会显示两区的预计变化，落点不合格会先提示地质或入口原因。","flower_shop","查看区域","city",{"tab":4}],
		["怎样缩短步行时间","镇务里打开分配住房，选「看路线」。同一区域内石板路每格 1 分钟，普通路 2 分钟。雨雪天公园只开两席，座位不够时可添书屋。","commons_park","分配住房","city",{"tab":2}],
		["在哪里落地","按 B 选图纸。预览会检查每格地质、坡差、入口和通路。R 旋转，方向键微调，G 看地质，N 看夜景。确认前都能取消。","foundation","建设","build"],
		["整理祭坛旁的小路","按 B 选地块整理，再选铺装。在俯视图框选几块石板，松开核对后收纳。收纳室能整组放回，也能只恢复一小段。","tile0","地块整理","outline",{"section":2}],
		["重排河湾","右键点田或设施可搬迁、收纳和拆除。祭坛固定，旁边的空田能挪走。正在用的设施先等收工，有作物的田可预约末收后退耕。","arch","看收纳","stored"],
		["开垦北原","修好井后从南边选地。每片最多 16 畦。可以连片建田、预留田埂或只整地。只整地省下围栏木料，收工后自己圈田。点击沙盘上的田畦，回车看田况。","field_cart","去北原","north"],
		["会堂之后的六站","按 N。每种地貌可建一座实习站，先开垦再选址。对应专业 2 级的学生实习一班便能开通进阶服务。收纳会暂停服务，重新放置保留首班记录。","river_wheel","查看六站","districts"],
		["从水壶到喷头","老师每次手浇一畦，也可以安排同学手浇。井、渠和喷头接通后，清晨自动供水。首次献祭后能下浅矿，建冶炼房再挖铁。每四份铜矿或铁矿加一份煤能冶炼一锭。","smeltery","看矿道","mines"],
		["为什么有水还要人浇","水源和喷头缺一不可。安装小喷头要铜铁各一锭，由水利 2 级的同学完成。次晨起喷灌，干旱时也要看渠的容量。","spray4","看供水","irrigation"]
	],
	[
		["一张驾照只给一人","机械基础课取得两点经验，花 120 点练习。实考三题答对两题通过，补考免费。建好农机棚，在冶炼房花 900 点制造拖拉机。机播和机收都要由持证同学排班。","tractor","去研修","academy"],
		["把农务交给大家","完成「谁来接班」后按 K。选田区和同学后看收工推演，点分工核对压力。下午两点后签的是下一期，当晚也可以取消。","field_journal","农务簿","office"],
		["同学想换班","重活连排会增加压力，尤其是没吃上晚饭时。安排同学顶班，或答应休息。集体停工时去长桌谈条件，再落实餐食和休班。","bench","看近况","updates"],
		["五级公开课","按 I 先试课。会堂建成后，由五级同学带一位学员上课。教学委托需要答完两题，再从次日起独立工作一次。机械和航务的主讲人另需持证。","lesson_motor","查看课程","lessons"],
		["同行与晚间活动","按 Y 跟着同学巡田，左右换人，H 隐藏界面。每天 18:00 至 21:20 按 U，邀两至四位同学围桌 35 分钟。随时可以单人试试，也能在活动室预览和摆放家具。","club_book","去活动室","club"],
		["邀请新同学","按 F2 招募，在「待邀请」中邀请新同学。建好食堂可多邀两人。宿舍和正式建镇都能增加出勤名额。","tea_corner","同学录","pupils"],
		["一起学和一起做","有机耕经验的同学可以带教。搭档关系达到 60 并完成两种配合后，能一次预排两位同学的互补工作。","study_desk","实习簿","practicum",{"tab":1}]
	],
	[
		["第一次出航","北原开好一块地就能修旧码头。近海要一名同学、两份同种原粮。远行再找持领航证的人，带足面包。先看天气和留守班。","boat","去码头","sea"],
		["找不到下一座岛","每片海先测出三座岛，修复其中一处设施才能看到其余三座。改装船只去更远的海。潮滩会随季节更换。","tide_pole","看记录","isles"],
		["把荒岛变成驻点","建好会堂，接下「第二个家」，装上物资，亲自到已修复的岛上交割。签约后能开井种田，在当地建分岛仓。","outpost","公共委托","tasks",{"tab":2}],
		["哪条船先走","建集货站，指定持证的领航员，也可选候补。清晨 6 时先看老师的预约，轮航再按到期先后等同一条船。未达起运量就留仓。","cargo","补给设置","shipping"],
		["第二座岛和群岛灯塔","从第一座分岛仓运回两批货，即可申请新地契。会堂的海图室能看驻点实况。六种地貌的分岛仓都带回货物，可建灯塔。","island_light","联岛议事","council"]
	],
	[
		["今天赚了多少点","账本记录点数收支、用水和每天的收成。查看「往日」可以对比七天的变化。「数值影响」能查幸福和建设门槛。","ui_coin","翻账本","ledger"],
		["每周的小工程","修通东岸便道或建好会堂后，每季第 1、8 日发布周工程。完成后拿到图纸，摆进小镇才会生效。同种设施的收益只算一次。","quay_crane","周工程","programs"],
		["种植历","按 C 设定最多六步轮作，随手播种会按每一畦的进度选种。推演能对比补水和只靠喷灌降雨的收成。自动派工需在农务簿选按种植历并确认。","lesson_farm","看种植历","rotation"],
		["商廊订单","商廊落成后，赶集日以外每天接一份。开工才按品级取货，预留量保留。收工后逐笔入账，商贸等级和集市声望提高报价。","lesson_trade","看订单","orders"],
		["河湾集市","每季第 6、13 日开市。按 V 备货。可以亲自去河边接待，或提前给一位同学排下午值摊。未售货物原样退回。","counter_1","去摆摊","market"],
		["过节之前","每季第 14 天办展会。留意展品和参与同学，没拿到的图纸明年可以再试。建设达到 50 后能同时承接两项公共工程。","four_winds","日历","calendar"],
		["回到那一天","故事里按 L 回顾前文，按 J 翻镇志。回放不重复结算奖励。按 P 为小镇留影，还可以去实习簿找实作纪念照。","photo_stand","看镇志","history"],
		["改造前留一份副本","按 Esc 打开游戏菜单，可另存副本。标题页也能把上一次的进度或最近三天的每日留档复制成一座独立小镇。","duty_book","开副本","snapshot"],
		["看不清或移动太快","调整三维亮度和画质，隐藏雨雪花瓣，或让剧情整句出现。阅读时 A 切换自动播放，遇到选择会停下来等老师。","lantern","画面设置","picture"]
	]
]

const ALIASES:={
	"staff":"班表 工作 排班 派工 罢工","academy":"驾照 培训 考试 拖拉机","tasks":"委托 公告栏 心愿",
	"field":"耕种 农田 田畦 水壶","rotation":"种植历 农历 轮作 日历 播种 换茬","market":"摆摊 买卖 市场",
	"altar":"祭坛 钱 赚钱 预留 出售 收入","kitchen":"料理 做饭 晚饭 饥饿","districts":"场站 实习 课程",
	"build":"地质 搬家 拆除 占地 建设 选址","irrigation":"自动化 喷灌 喷头 洒水器 浇水","mines":"采矿 冶炼 矿石 金属",
	"snapshot":"存档 读档 回档 分支 保存","help":"快捷键 书包","history":"对话 回顾 回忆 故事","ledger":"钱 收入 幸福度 建设值",
	"tools":"查看 随手 农具 工具 换工具","calendar":"节日 日历 换季 预报 时间","map":"地图 河湾 地名 前往",
	"pupils":"邀请 招募 图鉴 同学 角色 信任 好感度","sea":"出海 航行 船 码头","club":"社团 桌游 活动室"}
var desk
var search:LineEdit
var count:Label
var page_no:=0
var matches:=[]
var reset:Button
var query:=""
var card:PanelContainer
var topics:Array[Button]=[]
var selected:=0
var contents:ScrollContainer

static func find_entries(words:String,section:int) -> Array:
	var tokens:=words.strip_edges().replace("　"," ").to_lower().split(" ",false)
	var found:=[]
	for i in PAGES.size():
		if tokens.is_empty() and i!=section:continue
		for entry:Array in PAGES[i]:
			var lead:=str(entry[0]).to_lower()
			var text:String=(lead+" "+entry[1]+" "+entry[3]+" "+TITLES[i]+" "+str(ALIASES.get(entry[4],""))).to_lower()
			var rank:=0
			for token in tokens:
				if token not in text:
					rank=-1
					break
				if token in lead:rank+=3
				elif token in entry[1]:rank+=1
			if rank>=0:found.append({"group":i,"entry":entry,"rank":rank,"idx":found.size()})
	if not tokens.is_empty():
		found.sort_custom(func(a,b):return a.rank>b.rank if a.rank!=b.rank else a.idx<b.idx)
	return found

func render(h,args:Dictionary) -> void:
	desk=h
	page_no=clampi(int(args.get("tab",0)),0,PAGES.size()-1)
	h.panel_page("老师的手册","经营指引　·　F1",948,682)
	h.page_keys=key
	for i in TITLES.size():h.tab(TITLES[i],h.visit_ui.bind("help",{"tab":i},false),page_no==i)
	var header:=U.row(h.content,10)
	h.content.move_child(header,h.scroll_area.get_index())
	header.add_child(h.miniatures.card("ui_lens",44,true))
	search=LineEdit.new()
	search.name="HandbookSearch"
	search.placeholder_text="查找所有章节，例如  轮作、驾照、喷头"
	search.max_length=36
	search.text=args.get("query","")
	search.custom_minimum_size=Vector2(317,42)
	search.add_theme_font_size_override("font_size",16)
	header.add_child(search)
	U.grow(search)
	count=U.label(header,"",14,U.MUTED,true)
	reset=U.button(header,"清除",_clear,U.SOFT,69,38,15)
	var hint:=U.keycap(header,"/")
	hint.tooltip_text="按斜杠键查找"
	search.text_changed.connect(_search)
	search.text_submitted.connect(_submit)
	_search(search.text,int(args.get("index",0)))
	h.footer("查看今日提醒",h.visit_ui.bind("duty",{"tab":0}),U.MINT)
	h.footer("操作指南",h.visit_ui.bind("options",{"tab":2}),U.SOFT)
	h.footer("返回",h.back,U.SOFT)

func _clear() -> void:
	search.text=""
	_search("")
	search.grab_focus()

func _submit(value:String) -> void:
	# An IME may commit its final characters with the same Enter key.
	if value.strip_edges()!=query:_search(value)
	if matches.is_empty() or query.is_empty():return
	var data:Array=matches[selected].entry
	desk.visit_ui(data[4],data[5] if data.size()>5 else {})

func _search(words:String,index:=0) -> void:
	topics.clear()
	query=words.strip_edges()
	desk.here.args.query=words
	desk.scroll_area.scroll_vertical=0
	U.remove_all(desk.body)
	matches=find_entries(words,page_no)
	count.text=("全书 " if query!="" else "本章 ")+str(matches.size())+" 条"
	reset.visible=query!=""
	if matches.is_empty():
		desk.inline_item(desk.body,"没有找到相符的条目","可以缩短关键词，或试试「浇水」「班表」「建设」「出海」。","ui_lens",U.MINT,91)
		return
	var layout:=U.row(desk.body,19)
	contents=U.scroll(layout,370)
	contents.custom_minimum_size.x=342
	contents.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	var links:=U.col(contents,6,true)
	for i in matches.size():
		var result:Dictionary=matches[i]
		var entry:Array=result.entry
		var b:=U.button(links,entry[0],_read.bind(i),U.SOFT,0,44,15)
		b.alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.tooltip_text=TITLES[result.group]+"  ·  "+str(entry[0])
		b.clip_text=true
		topics.append(b)
	card=U.box(layout,U.SOFT,22,16,22)
	U.grow(card)
	_read(clampi(index,0,matches.size()-1))

func _read(index:int) -> void:
	if index<0 or index>=matches.size():return
	selected=index
	desk.here.args.index=index
	for i in topics.size():
		U.paint(topics[i],U.IRIS if i==index else U.SOFT,15,15)
	contents.ensure_control_visible.call_deferred(topics[index])
	U.remove_all(card)
	var data:Array=matches[index].entry
	var col:=U.col(card,11)
	var head:=U.row(col,8)
	U.tag(head,TITLES[matches[index].group],U.PAPER,U.IRIS,14)
	U.spacer(head)
	U.label(head,"%d / %d"%[index+1,matches.size()],15,U.MUTED,true)
	var art:TextureRect=desk.miniatures.card(data[2],100,true)
	art.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	col.add_child(art)
	U.label(col,data[0],21,U.INK,true)
	U.wrap(col,data[1],16,U.INK)
	U.grow(U.spacer(col,1,1),true)
	var bar:=U.row(col,7)
	U.button(bar,"‹",_read.bind(index-1),U.PAPER,50,43,22).disabled=index==0
	U.button(bar,"›",_read.bind(index+1),U.PAPER,50,43,22).disabled=index==matches.size()-1
	var args:Dictionary=data[5] if data.size()>5 else {}
	U.grow(U.button(bar,data[3],desk.visit_ui.bind(data[4],args),U.IRIS,0,43,16))
	U.appear(card,.12)

func key(code:int) -> bool:
	if not search.has_focus() and not matches.is_empty() and code in [KEY_UP,KEY_DOWN]:
		_read(clampi(selected+(1 if code==KEY_DOWN else -1),0,matches.size()-1))
		return true
	if code==KEY_SLASH and not search.has_focus():
		search.grab_focus()
		search.select_all()
		return true
	if code==KEY_ESCAPE and query!="":
		_clear()
		return true
	return false
