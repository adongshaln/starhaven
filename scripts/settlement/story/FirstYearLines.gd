extends RefCounted

## Generated from the authors’ scene and voice cues by tools/settlement/import_story.py.
const EVENTS := {
	"ST01": {
		"recap": "陌生的河湾清晨，帐篷外生着火，摆碗时闹了点小乌龙，田头已有一畦熟麦。",
		"missing_context": {
			"delivery": "mailbox",
			"title": "第一天的备忘",
			"senders": [
				"hina",
				"ako"
			],
			"text": "便条：河湾早晚风硬，帐篷角给你压了石头。壶里温水别放凉，你的碗扣在最左边。"
		},
		"beats": [
			{
				"id": "st01_b01",
				"speaker": "narrator",
				"camera": "bridge_to_camp",
				"sfx": "breeze",
				"text": "早晨八点，我在陌生的河湾醒来。帐篷外火堆还暖着，水雾散开后能看见近处的田埂。"
			},
			{
				"id": "st01_b02",
				"speaker": "slot:scout_headcount",
				"action": "greet",
				"text": "醒了？水刚烧热，等会儿就能喝。周围我都转过一圈，眼下还算安稳。"
			},
			{
				"id": "st01_b03",
				"speaker": "slot:quartermaster",
				"prop": "open_book",
				"emote": "sweat",
				"text": "碗我洗净摆好啦！老师、日奈、星野、爱丽丝……四只正好，趁热倒水吧。"
			},
			{
				"id": "st01_b04",
				"speaker": "slot:camp_caretaker",
				"action": "react",
				"text": "亚子，你又把自己数漏啦。手边不还扣着第五只碗吗，大叔替你翻过来？"
			},
			{
				"id": "st01_b05",
				"speaker": "silence",
				"camera": "altar_to_plot0",
				"sfx": "event_chime",
				"stage_note": "晶体轻微脉动一次，镜头平稳滑向第 0 畦成熟小麦。"
			},
			{
				"id": "st01_b06",
				"speaker": "slot:field_spotter",
				"action": "greet",
				"emote": "sparkle",
				"text": "快看田头！有一畦麦子全熟透了，金灿灿的，风一吹哗啦哗啦直晃！"
			},
			{
				"id": "st01_b07",
				"speaker": "slot:quartermaster",
				"text": "咳、那只碗我自己摆就行！既然田头有熟麦，咱们赶紧过去瞧瞧情况。"
			},
			{
				"id": "st01_b08",
				"type": "choice",
				"prompt": "眼下先顾哪一头？",
				"choices": [
					{
						"id": "choice_meal_first",
						"label": "先把熟麦收了吧",
						"reply_speaker": "slot:camp_caretaker",
						"reply_emote": "happy",
						"reply_text": "正合我意，大叔先去提筐。趁露水刚散把麦收了，省得起风掉粒。",
						"memory_tag": "st01_focus_livelihood"
					},
					{
						"id": "choice_both_tracks",
						"label": "提醒亚子给自己留一份",
						"reply_speaker": "slot:scout_headcount",
						"reply_action": "react",
						"reply_text": "放心，我刚替她把那只碗摆正了。你一开口，她倒是乖乖倒上热水了。",
						"memory_tag": "st01_focus_mystery_and_food"
					}
				]
			},
			{
				"id": "st01_b09",
				"speaker": "slot:field_spotter",
				"camera": "plot0_focus",
				"action": "cheer",
				"text": "镰刀我拿过来啦！田头那畦麦子，第一把就交给老师亲手割吧！"
			}
		]
	},
	"ST06": {
		"recap": {
			"pass": "{examinee.name} 在学园教室通过了三张排程考核，农机驾驶资格正式生效。",
			"fail": "{examinee.name} 完成了首次农机排程试考，暂差一题。错题已留档，下一空班可免费补考。",
			"second": "{examinee.name} 成为全镇第二位农机持证人，本岛机耕与外岛轮换终于有了回旋余地。"
		},
		"choices": {
			"pass_first": [
				{
					"id": "rest_next_shift",
					"label": "这两天上课辛苦了，下一班先留着缓缓气吧。",
					"memory_tag": "st06_encouraged_rest"
				},
				{
					"id": "watch_first_run",
					"label": "等你第一次下地作业时，我陪你在田埂边看头一趟。",
					"memory_tag": "st06_promised_watch"
				}
			],
			"fail_first": [
				{
					"id": "affirm_process",
					"label": "基础课和判断思路你已经走通了，差这一步不算白费。",
					"memory_tag": "st06_affirmed_effort"
				},
				{
					"id": "review_together",
					"label": "这张错题先留着，下次我们照着卡住的地方过一遍。",
					"memory_tag": "st06_offered_review"
				}
			],
			"pass_retake": [
				{
					"id": "congrats_retake",
					"label": "辛苦了，恭喜拿证。",
					"memory_tag": "st06_retake_praise"
				},
				{
					"id": "keep_draft",
					"label": "那张旧草稿要留作纪念吗？",
					"memory_tag": "st06_kept_draft"
				}
			],
			"pass_second_holder": [
				{
					"id": "rotation_ready",
					"label": "这下排班和出海都能轮换开了。",
					"memory_tag": "st06_dual_rotation"
				},
				{
					"id": "share_notes",
					"label": "等两人都有空，一起核对一下转弯笔记吧。",
					"memory_tag": "st06_shared_notes"
				}
			]
		},
		"missing_context": {
			"delivery": "profile_note_only",
			"text": "已核验农机驾驶资格，可按班表合法接单。"
		},
		"letter": "听说今天轮到你考。要是过了，桌上那本转弯笔记归你用——等我这班回来，下回换我安心把北原托付给你，我也好跟着老师去看看外面的海。"
	},
	"ST08": {
		"recap": "首次近海返航途中，老师与 {voyager.name} 读到了 {keeper.name} 署名的第一份本岛日报。走出河谷以后，大家头一次从另一端看见了留守在家的那一天。",
		"choices": {
			"normal_harvest": [
				{
					"id": "thank_keepers",
					"label": "靠岸后，记得当面谢谢今天守家的人。",
					"memory_tag": "st08_thanked_home"
				},
				{
					"id": "thank_voyager",
					"label": "这也多亏今天有你在船上，我们才能放心走出来。",
					"memory_tag": "st08_thanked_voyager"
				}
			],
			"blocked": [
				{
					"id": "check_and_adjust",
					"label": "回去先看一眼田况，明天再调班。",
					"memory_tag": "st08_pragmatic_fix"
				},
				{
					"id": "praise_honesty",
					"label": "能把问题留住不硬撑，已经做得很好了。",
					"memory_tag": "st08_praised_pacing"
				}
			],
			"no_shifts": [
				{
					"id": "start_fresh_tomorrow",
					"label": "大家歇好了就行，明天一起开工。",
					"memory_tag": "st08_accepted_rest"
				}
			]
		},
		"missing_context": {
			"delivery": "mailbox",
			"title": "首航那天的留守记录",
			"senders": [
				"keeper"
			],
			"text": "老师，把首航那天的留守日报补放进信箱了。离岸的时候家里的收成与班况都在上面，以后每次出海，我们都会按同样格式记好。"
		}
	},
	"ST09": {
		"recap": "{island_name}初修完工，海图添了笔小见闻。",
		"choices": {
			"common": [
				{
					"id": "mark_chart",
					"label": "先在海图做个记号",
					"memory_tag": "st09_focus_revisit_clue"
				},
				{
					"id": "pack_results",
					"label": "先把货物装上船",
					"memory_tag": "st09_focus_bring_home"
				}
			]
		},
		"missing_context": {
			"delivery": "journal_backfill",
			"text": "海图补记：初修那日的小见闻已记在边角，下回出海正好接着看。"
		},
		"clues": {
			"water": "clue_old_tidemark_star_pin",
			"transport": "clue_salt_worn_route_number",
			"materials": "clue_beacon_heartstone_shard"
		},
		"water": "水槽刚蓄满雨水，几只小鸟便排队扑腾洗澡。",
		"transport": "泊位刚钉稳，两只小螃蟹便横着抢先上岸。",
		"materials": "灯座刚点亮，第一位客人是只绕着飞的飞蛾。"
	}
}

const VOICES := {
	"pass": {
		"ako_dress": "……通过了？第二题那个换茬窗口我差点多扣了半个班……咳，也就是说，以后那片大地终于不用全靠大家拿脚走遍了。",
		"hina_dress": "……嗯，过了。以后北原的麦子，不用再让所有人从早弯腰到天黑了。",
		"hoshino": "呜嘿~ 真让大叔把这几张密密麻麻的格子啃下来了。看来平时晒太阳没白晒，脑子还挺灵光的嘛。",
		"arisu_maid": "邦邦卡邦！勇者爱丽丝成功转职「农机驾驶员」！北原十六畦的大连招，以后就交给我吧！"
	},
	"bought": {
		"ako_dress": "车已经在机棚里停好了。只要班表批下来，明天上午就能开第一趟。",
		"hina_dress": "棚里那台车，终于等到能开动它的人了。",
		"hoshino": "机棚里那位大块头等了这么久，明天总算能带它去地里活动筋骨咯。",
		"arisu_maid": "机棚里的铁皮坐骑已经在待机了！爱丽丝现在就想去检查一下启动钥匙！"
	},
	"before_buy": {
		"ako_dress": "虽然机器的预算还没凑齐，但资格先拿到手，等车到位就能立刻排班，一点工期都不会浪费。",
		"hina_dress": "证我先好好收着。等点数够了把车买回来，随时可以开工。",
		"hoshino": "证先揣进兜里暖着。等以后攒够点数迎回车子，大叔就能直接上岗咯。",
		"arisu_maid": "虽然坐骑还没解锁，但技能书已经先学到手了！等攒够点数就能立刻出击！"
	},
	"congrats": {
		"hoshino": "恭喜咱们镇第一位持证司机诞生呀——茶还温着，趁热润润嗓子？",
		"ako_dress": "太好了……咳，编号我已经记进总表了。今天确实辛苦你了。",
		"hina_dress": "辛苦了。以后排班会轻松很多。",
		"arisu_maid": "哇，拿到第一张金灿灿的徽章了！爱丽丝也要记进镇里的冒险日志！"
	},
	"rest": {
		"ako_dress": "才、才没有累到那种程度……不过既然老师都这么说，我就去泡杯茶整理下笔记。",
		"hina_dress": "……嗯，那我听老师的。去听完一首曲子再回田边。",
		"hoshino": "哦呀，老师最懂大叔了。那我就不客气地去晒半班太阳啦。",
		"arisu_maid": "了解！先在据点回复体力值，下一轮才能打出满分操作！"
	},
	"promise": {
		"ako_dress": "一言为定。到时候我会把每一条垄线都跑得笔直，请老师好好看着。",
		"hina_dress": "……好。你在田边看着，我心里会踏实很多。",
		"hoshino": "那老师可别在田埂边看困了哦，大叔我会稳稳开过去的。",
		"arisu_maid": "好耶！有老师当副驾驶兼观察员，首航——不对，首耕一定大成功！"
	},
	"fail": {
		"ako_dress": "……是我疏忽了。{failed_topic_phrase}，这么基础的排班逻辑我怎么会漏掉……",
		"hina_dress": "……离过线还差一题。抱歉，老师，白占了这几班课程的时间。",
		"hoshino": "哎呀，大叔果然在最后几格看花眼了。{failed_topic_phrase}……这下没蒙混过关呢。",
		"arisu_maid": "……判定失败了吗。可是爱丽丝明明已经答对了第一张表……"
	},
	"try_again": {
		"ako_dress": "……谢谢你没催我。这张错题我带回去再演练一遍，下一回一定把每个时间点扣死。",
		"hina_dress": "嗯……刚才卡住的地方，现在看明白了。等空出班次，我想再试一次。",
		"hoshino": "既然补考不要再花点数，那大叔可就厚着脸皮再来一趟咯。下回绝不看串行。",
		"arisu_maid": "原来刚才的机关在这里！存档点已经记下了——老师，下一次空班，爱丽丝一定能过关！"
	},
	"retake": {
		"ako_dress": "呼……这一次，一分钟的余量都没漏。上次多亏老师没把我撤下来。",
		"hina_dress": "……过关了。原来沉下心再走一遍，并没有上次想的那么难。",
		"hoshino": "呜嘿~ 补考一次拿下！看来老办法还是有用的，跌过一跤的地方最记牢嘛。",
		"arisu_maid": "二周目攻略成功！把上次失败的经验值全都派上用场啦！"
	},
	"draft": {
		"ako_dress": "留着，以后带新人时正好当反面教材。",
		"hina_dress": "……嗯，留着吧。提醒自己以后别急。",
		"hoshino": "收进抽屉里，改天翻出来当个下饭笑话嘛。",
		"arisu_maid": "当然要留！这是勇者第一次卡关又赢回来的证明！"
	},
	"second": {
		"ako_dress": "这样镇里就有两位持证人了。哪怕一个人临时轮休或出外勤，北原的班表也不会停摆。",
		"hina_dress": "……以后就不用总让 {first_holder.name} 一个人守着整片北原了。",
		"hoshino": "好了，这下镇里有了双保险，谁想请假或者出海，都不用提心吊胆咯。",
		"arisu_maid": "双人驾驶员小队集结完毕！以后可以轮流开机器，也能分头去探新地图啦！"
	},
	"rotation": {
		"hina_dress": "辛苦了。……以后要是出海，家里这片地就拜托你照看一天了。",
		"ako_dress": "这是我整理好的田埂转弯记录，收好吧。……嗯，有你接班，我也终于能腾出一两天去看看外岛的工程了。",
		"hoshino": "哎呀，可算等到接班人啦。下次老师开船的时候，大叔我也能举手报名去吹海风咯。",
		"arisu_maid": "交接仪式完成！以后爱丽丝出海探险的时候，本岛的主基地就拜托你守护啦！"
	},
	"return": {
		"hina_dress": "……离港整整一天了。老师，刚才在岛上还没顾得上想，现在快靠岸了，反倒有点挂念北原那片麦子。",
		"ako_dress": "按时间算，家里下午班应该刚收工。……老师，离岸后不能隔海微调，也不知道今天的班表跑顺了没有。",
		"hoshino": "主岛的灯亮起来咯。说起来，这还是咱们头一回一整天都不在家呢——也不知道留守的孩子们顺不顺利。",
		"arisu_maid": "远征小队即将返回主城！不过老师……我们离开的这八个小时，家里那片田会不会悄悄出什么突发事件呀？"
	},
	"normal_post": {
		"hoshino": "锅里给大伙留了温汤，你们船靠稳了慢慢走回来，不急。",
		"hina_dress": "田埂和门窗我都顺路巡过一遍了。回来早点歇着。",
		"ako_dress": "账目和余粮数全对得上，一粒没差。明天的表等你们回来再一块核。",
		"arisu_maid": "本岛守城任务完美通关！麦子排得整整齐齐，正在等老师和同伴凯旋！"
	},
	"normal_reply": {
		"hina_dress": "……真好。原来就算我们不在，家里也能稳稳当当过完一整天。",
		"ako_dress": "一笔不差……看来我之前把每件事都攥在手里不放，反倒是小看大家了。",
		"hoshino": "呜嘿~ 看来咱们已经不是第一天那个离了老师就转不动的小营地啦。",
		"arisu_maid": "原来不用老师一直站在田边，大家也学会自己接力了！主岛的等级好像悄悄升了一级！"
	},
	"home": {
		"hoshino": "好嘞，船缆扣紧——回家吃热饭，顺便把今天在岛上看到的稀罕事讲给她们听吧。",
		"hina_dress": "……靠岸了。走吧，别让家里温着的汤凉了。",
		"ako_dress": "系缆完毕。回营地把今天的航行记录和留守账本合在一起，才算完整收工。",
		"arisu_maid": "主岛港口着陆成功！快回去把今天的远征战利品展示给大家看吧！"
	},
	"blocked_post": {
		"hina_dress": "作物留在田里不会坏，别着急。明天腾出一班就能接上。",
		"ako_dress": "卡住的环节我已经在表上标红了，明早先解这一处就顺了。",
		"hoshino": "卡壳的地方大叔先替你们记着了。出海够累了，回来先吃饭，明天再修嘛。",
		"arisu_maid": "虽然触发了一点小卡关，但田里的麦子都安安全全的！明天一早就能补救！"
	},
	"blocked_reply": {
		"ako_dress": "……果然，把人手往海上分一班，家里紧绷的地方立刻就显出来了。不过她们把原因写得很清楚，也没硬撑着过劳。",
		"hina_dress": "幸好她们如实记下来了，没硬扛。明天回来先把缺口补上就好。",
		"hoshino": "知道哪儿卡住了就不算坏事嘛，总比闷着头瞎猜强。",
		"arisu_maid": "收到前线战报！还好作物没掉血，明天回来我们一起把这道机关解开！"
	},
	"quiet_post": {
		"hoshino": "难得家里安安静静歇了一整天，连风吹草动的声音都听得见。桌上留了温水，回来慢慢歇。",
		"hina_dress": "今天大家都有好好休息。田里的事不差这一天，明天精神足了再开工。",
		"ako_dress": "今日排班表为空——虽然我总觉得空着有点手痒，但大家确实补足了精力。明日随时可复工。",
		"arisu_maid": "今日是全体休整回蓝日！大家把体力条都存满了，随时等老师发布新任务！"
	},
	"quiet_reply": {
		"hina_dress": "……原来就算谁也没赶工，家里也不会乱掉。听上去反倒挺让人安心的。",
		"ako_dress": "偶尔给全镇留一天空白……嗯，作为出海日的缓冲，似乎也不错。",
		"hoshino": "家里在歇着，我们在海上吹风，听上去像全镇一起放了个小假呢。",
		"arisu_maid": "今天是探险小队出门、留守组回血的完美分工！"
	},
	"farewell": {
		"hina_dress": "收拾好了，下次顺路再来看。",
		"ako_dress": "趁潮稳回船吧，下回再来核对。",
		"hoshino": "走咯，下回再来看这些熟客。",
		"arisu_maid": "小发现记好啦，下次再来玩！"
	},
	"last_two": {
		"hina_dress": "够煮一锅清汤了。先把热乎的分给大家，明天一早我再去看看田边的水。",
		"ako_dress": "库存只剩两份，明天早班必须优先补种。……别盯着我看，锅已经架好了，先坐下吃吧。",
		"hoshino": "两份麦子也能熬出香味嘛。大叔再往里切点嫩菜叶，今晚保准不让大家饿着睡。",
		"arisu_maid": "收到补给警报！不过只要锅里冒着热气，勇者小队的血条就能撑到天亮！"
	},
	"thanks": {
		"hina_dress": "……谢谢老师。只是做了该做的事。不过听你这么说，肩膀好像轻了一点。",
		"ako_dress": "这、这都在计划误差范围内！……咳，既然老师都认可了，那我把今天的做法记进手册里。",
		"hoshino": "呜嘿~ 被老师这么认真地夸，大叔我都有点不好意思啦。那明天午休能多赖五分钟吗？",
		"arisu_maid": "叮咚！收到老师的高评价！爱丽丝的干劲槽好像一下子涨到一百二十了！"
	},
	"late": {
		"hina_dress": "灯已经暗下来了，老师。田里的麦子不会连夜跑掉，先去睡一会儿吧。",
		"ako_dress": "已经过了二十二点，再算下去明天早上效率会掉三成。账本我先收起来了，去休息。",
		"hoshino": "河风凉下来咯，老师。剩下的事留给明天的太阳和明天的我们吧。",
		"arisu_maid": "系统提示：长时间不存档会导致疲劳值上升哦！老师，今天先在营地安心保存进度吧！"
	},
	"water": {
		"hina_dress": "这座岛淡水全靠蓄住雨水，难怪旧槽都修在背风的岩壁下。这份蓄水箱的构造带回主岛，连离河最远的林缘地雨后也能存住水了。",
		"ako_dress": "结构比我想的简单，带回本岛马上就能照着做。下次雨后回访，这里蓄满的水还能直接拉一箱回去。",
		"hoshino": "把天上落下来的水一点不糟蹋地攒住……这座岛过日子的方式还真有意思。回主岛以后，林子边那几块干地可算有救咯。",
		"arisu_maid": "集水器重启成功！获得新道具「蓄水箱图纸」——以后连主岛最远的旱地，也能在下雨天自动补满水条啦！"
	},
	"water_question": {
		"hina_dress": "轻点走，别惊着它们。",
		"ako_dress": "总算没白修。",
		"hoshino": "呜嘿，成小鸟澡堂啦。",
		"arisu_maid": "发现隐藏画面！是小鸟的回复泉！"
	},
	"transport": {
		"ako_dress": "泊位清通了，浮标也挂稳了。以后小件物资不必每次全靠我们亲手搬回主岛，下回来还能顺着岸线再扩出第二处泊位。",
		"hina_dress": "湾里的礁石绕开了，船靠这里稳得多。以后往返运货，省下来的力气能留给地里。",
		"hoshino": "这下小船总算有正经歇脚的地方了。下回再过来，说不定能把岛另一头也连上。",
		"arisu_maid": "新传送点——不对，新寄运泊位开通啦！以后可以把外岛的特产稳稳送回星穗镇，下次还能继续扩建这里！"
	},
	"transport_question": {
		"ako_dress": "才修好就占道，真不客气。",
		"hina_dress": "看脚下，别踩着了。",
		"hoshino": "算人家先帮咱们验货嘛。",
		"arisu_maid": "首位登岸的新玩家出现了！"
	},
	"materials": {
		"hoshino": "航标一亮，这段绕来绕去的雾岸立刻好认多了。以后来回不用提心吊胆，下回顺着林道往里走，还能替家里多捎些好木料和苗木。",
		"ako_dress": "航时能省下一截，林道边堆好的木石也做好标记了。主岛下一轮扩建的材料，总算多了条稳定来源。",
		"hina_dress": "雾里的岸线终于看清了。以后就算阴天返航，也能顺着这盏灯找回航道。",
		"arisu_maid": "雾区迷宫点亮灯塔啦！航线变短了，而且林道里还有好多可以带回主岛盖房子的好木料！"
	},
	"materials_question": {
		"hoshino": "大叔我都想借这灯打个盹了。",
		"ako_dress": "够亮就行，返航能省不少心。",
		"hina_dress": "光很稳，起风也能看清。",
		"arisu_maid": "新地标点亮啦！连飞蛾都赶来报到！"
	}
}
